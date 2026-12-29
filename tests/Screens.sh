set -eu
{
echo '#import <Cocoa/Cocoa.h>'
sed -n '/^static CGRect deckScreen/,/^\/\/ Keep a full touch/{ /^@interface/!p; }' Pad.m
cat <<'OBJC'
int main(){@autoreleasepool{
 NSArray *a=@[@-1024,@0,@1024,@768,@0,@0,@1470,@956];
 NSArray *b=@[@0,@0,@1470,@956,@-1024,@0,@1024,@768];
 CGRect board=CGRectMake(0,0,1024,768),v=deckViewport(board,b);
 CGPoint p;
 assert(CGRectEqualToRect(board,deckViewport(board,a)));
 assert(fabs(v.origin.y-51)<1&&fabs(CGRectGetMidY(v)-384)<.001);
 assert(deckCross(a,board,CGPointMake(1030,540),&p)&&fabs(p.y*956-540)<.001&&p.x>0);
 assert(deckCross(b,v,CGPointMake(-3,v.origin.y+p.y*v.size.height),&p)&&fabs(p.y*768-540)<.001&&p.x<1);
 assert(!deckCross(b,v,CGPointMake(-3,700),&p));
 assert(!deckCross(a,board,CGPointMake(-1,400),&p));
 NSArray *above=@[@0,@0,@1024,@768,@100,@-800,@1280,@800];
 assert(deckCross(above,board,CGPointMake(420,-1),&p)&&p.x==.25&&p.y<1);
 assert(!deckCross(above,board,CGPointMake(20,-1),&p));
 NSArray *below=@[@0,@0,@1024,@768,@0,@768,@1024,@768];
 assert(deckCross(below,board,CGPointMake(512,770),&p)&&p.x==.5&&p.y>0);
 assert(!deckCross(nil,board,CGPointMake(512,770),&p));
 puts("screen geometry OK");
}}
OBJC
} | clang -x objective-c -fobjc-arc -framework Cocoa - -o build/screens-test
build/screens-test
