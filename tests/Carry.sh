set -eu
sed '/^int main()/,$d' Mac.m |sed 's/CGDisplayBounds(/mockBounds(/g;s/CGDisplayIsActive(target)/YES/g;s/CGDisplayIsInMirrorSet(target)/NO/g;s/@interface Host:NSObject/static CGRect mockBounds(CGDirectDisplayID d){return d==55?CGRectMake(-1024,0,1024,768):CGRectMake(0,0,1470,956);}\
@interface Host:NSObject/' >build/carry.m
cat >>build/carry.m <<'OBJC'
@interface VirtualMock:NSObject
@end
@implementation VirtualMock
-(CGDirectDisplayID)displayID{return 55;}
-(NSArray*)connectedPeers{return @[@1];}
@end
@interface CaptureMock:Screen
@end
@implementation CaptureMock
-(void)selectPrimary:(BOOL)main{self.generation++;self.primaryID=main?CGMainDisplayID():0;}
@end
@interface HostMock:Host
@end
@implementation HostMock
-(void)tick{}
-(BOOL)touchAllowed{return YES;}
-(BOOL)validDisplay{return YES;}
@end
OBJC
sed -n '/^@interface Probe/,/^int main()/{ /^int main()/!p; }' tests/PointerTests.m >>build/carry.m
cat >>build/carry.m <<'OBJC'
int main(){@autoreleasepool{
 Host *h=[HostMock new];Probe *p=[Probe new];h.pointer=p;h.online=h.confirmed=YES;
 h.lastReceipt=NSProcessInfo.processInfo.systemUptime;h.link=[Link new];h.link.session=(id)[VirtualMock new];
 h.screen=[CaptureMock new];h.screen.monitor=(id)[VirtualMock new];h.screen.jpeg=[@"x" dataUsingEncoding:NSUTF8StringEncoding];
 for(int i=0;i<2;i++){
 NSNumber *a=@(h.screen.sourceID),*gen=@(h.screen.generation);
 [h receive:@{@"touch":@"down",@"display":a,@"generation":gen,@"seq":@(10*i+1),@"x":@.5,@"y":@.5}];
 assert(p.held);
 [h receive:@{@"showMain":@(!i),@"carry":@(10*i+3),@"display":a,@"generation":gen,@"x":@.22,@"y":@.5}];
 assert(p.held&&p.leftDowns==i+1&&p.type==kCGEventLeftMouseDragged&&(i?p.position.x<0:p.position.x>0));
 [h receive:@{@"touch":@"drag",@"seq":@(10*i+2),@"display":a,@"generation":gen,@"x":@.4,@"y":@.5}];
 [h receive:@{@"localCursor":@YES,@"display":@(h.screen.sourceID),@"generation":@(h.screen.generation)}];
 assert(p.held);
 if(i)[h receive:@{@"dropCarry":@13}];
 else [h receive:@{@"touch":@"up",@"seq":@4,@"display":@(h.screen.sourceID),@"generation":@(h.screen.generation),@"x":@.3,@"y":@.5}];
 assert(!p.held&&p.type==kCGEventLeftMouseUp);
 }
 puts("PASS host drag across displays, stale motion, release on new display, release in transit");
}}
OBJC
eval "$(grep '^clang .*Mac.m' build.sh |sed 's@ Mac.m @ -I. build/carry.m @;s@ -o .*@ -o build/carry@')"
build/carry
