#import <Cocoa/Cocoa.h>
static NSMutableString *sent;
static NSMutableArray *keys;
static int ups,downs;
static void recordEvent(pid_t pid,CGEventRef event){
 assert(pid==1234&&CGEventGetFlags(event)==0);
 if(CGEventGetType(event)==kCGEventKeyUp){ups++;return;}
 downs++;
 UniChar chars[20];UniCharCount length=0;
 CGEventKeyboardGetUnicodeString(event,20,&length,chars);
 int code=(int)CGEventGetIntegerValueField(event,kCGKeyboardEventKeycode);
 if(!code){
  assert(length&&!CFStringIsSurrogateHighCharacter(chars[length-1]));
  [sent appendString:[NSString stringWithCharacters:chars length:length]];
 }else [keys addObject:@(code)];
}
static AXError attribute(AXUIElementRef el,CFStringRef name,CFTypeRef *out){
 id value=[(__bridge NSDictionary*)el objectForKey:(__bridge NSString*)name];
 if(!value)return kAXErrorAttributeUnsupported;
 *out=CFBridgingRetain(value);return kAXErrorSuccess;
}
static AXError settable(AXUIElementRef el,CFStringRef name,Boolean *result){*result=false;return kAXErrorSuccess;}
#define AXUIElementCopyAttributeValue attribute
#define AXUIElementIsAttributeSettable settable
#define CGEventPostToPid recordEvent
#import "DeckTyping.h"
int main(){@autoreleasepool{
 sent=[NSMutableString string];keys=[NSMutableArray array];
 NSString *txt=@"1234567890123456789😀你好 hello";
 deckType(1234,txt,nil);assert([sent isEqual:txt]);
 deckType(1234,@"\r\n\t",nil);
 for(NSString *key in @[@"delete",@"left",@"right",@"return",@"unknown"])deckType(1234,nil,key);
 NSArray *codes=@[@36,@48,@51,@123,@124,@36];assert([keys isEqual:codes]&&ups==downs);
 assert(!deckEditable(nil,CGPointZero,NO)&&deckEditable(nil,CGPointZero,YES));
 CGPoint pt=CGPointMake(-500,40);CGSize size=CGSizeMake(280,37);
 NSMutableDictionary *field=[@{@"AXPosition":CFBridgingRelease(AXValueCreate(kAXValueCGPointType,&pt)),@"AXSize":CFBridgingRelease(AXValueCreate(kAXValueCGSizeType,&size)),@"AXRole":@"AXTextField"} mutableCopy];
 assert(deckEditable(field,CGPointMake(-400,60),NO)&&!deckEditable(field,CGPointZero,NO));
 field[@"AXSubrole"]=@"AXSecureTextField";
 assert(!deckEditable(field,pt,NO)&&!deckEditable(field,pt,YES));
 assert(!deckEditable(@{@"AXRole":@"AXButton"},pt,NO));
 assert(deckEditable(@{@"AXRole":@"AXTextArea"},pt,NO));
 assert(deckDrawnContainer(nil)&&deckDrawnContainer(@{@"AXRole":@"AXWindow"}));
 assert(!deckDrawnContainer(field)&&!deckDrawnContainer(@{@"AXRole":@"AXButton"}));
 assert(!deckDrawnContainer(@{@"AXRole":@"AXGroup",@"AXEnabled":@NO}));
 assert(!deckDrawnContainer(@{@"AXRole":@"AXGroup",@"AXSubrole":@"AXSecureTextField"}));
 // WeChat drawn composer in a full window on the Mac and a left-hand iPad.
 for(NSValue *rect in @[[NSValue valueWithRect:NSMakeRect(0,33,1470,864)],
                        [NSValue valueWithRect:NSMakeRect(-1024,25,1024,710)]]){
  CGRect win=rect.rectValue;
  CGFloat x=CGRectGetMidX(win),bottom=CGRectGetMaxY(win);
  assert(deckComposerPoint(win,CGPointMake(x,bottom-80),NO));
  assert(!deckComposerPoint(win,CGPointMake(win.origin.x+195,bottom-70),NO));
  assert(!deckComposerPoint(win,CGPointMake(x,bottom-320),NO));
  assert(!deckComposerPoint(win,CGPointMake(CGRectGetMaxX(win)-44,bottom-25),NO));
  assert(!deckComposerPoint(win,CGPointMake(x,bottom+10),YES));
  assert(deckComposerPoint(win,CGPointMake(x,bottom-175),YES));
 }
 assert(!deckComposerPoint(CGRectMake(0,0,440,420),CGPointMake(340,340),NO));
 puts("PASS Unicode, surrogate boundaries, key pairs, key filtering, focus guards, WeChat window geometry");
}}
