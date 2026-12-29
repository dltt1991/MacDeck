#import <Cocoa/Cocoa.h>
#import "DeckPointer.h"
@interface Probe:DeckPointer
@property int count;
@property CGEventType type;
@property CGPoint position;
@property int clicksSeen,deltaY,key;
@property CGEventFlags flags,downFlags,mouseFlags;
@property int leftDowns,rightDowns;
@end
@implementation Probe
-(void)post:(CGEventRef)e{
 _count++;_type=CGEventGetType(e);_position=CGEventGetLocation(e);
 _clicksSeen=(int)CGEventGetIntegerValueField(e,kCGMouseEventClickState);
 if(_type==kCGEventScrollWheel)_deltaY=(int)CGEventGetIntegerValueField(e,kCGScrollWheelEventPointDeltaAxis1);
 if(_type==kCGEventKeyDown)_downFlags=CGEventGetFlags(e);
 if(_type==kCGEventLeftMouseDown){_leftDowns++;_mouseFlags=CGEventGetFlags(e);}
 if(_type==kCGEventRightMouseDown)_rightDowns++;
 if(_type==kCGEventKeyUp){_key=(int)CGEventGetIntegerValueField(e,kCGKeyboardEventKeycode);_flags=CGEventGetFlags(e);}
 CFRelease(e);
}
@end
int main(){@autoreleasepool{
 CGRect r=CGRectMake(-1024,-60,1024,768);
 assert(CGPointEqualToPoint(deckPoint(r,1,1),CGPointMake(-1,707)));
 assert(CGPointEqualToPoint(deckPoint(r,0,0),CGPointMake(-1024,-60)));
 assert(CGPointEqualToPoint(deckPoint(CGRectMake(1470,10,2048,1536),.5,.5),CGPointMake(2494,778)));
 Probe *p=[Probe new];
 void (^act)(NSString*)=^(NSString *op){[p handle:@{@"touch":op,@"x":@.5,@"y":@.5,@"dx":@1,@"dy":@7} bounds:r];};
 act(@"tap");assert(p.count==3&&p.type==kCGEventLeftMouseUp&&p.position.x==-512&&p.position.y==324);
 act(@"tap");assert(p.clicksSeen==2);
 act(@"right");assert(p.type==kCGEventRightMouseUp);
 act(@"down");act(@"drag");assert(p.held&&p.type==kCGEventLeftMouseDragged);
 int downs=p.leftDowns;
 [p handle:@{@"touch":@"drag",@"x":@.22,@"y":@.5} bounds:CGRectMake(0,0,1470,956)];
 assert(p.held&&p.leftDowns==downs&&p.position.x==323&&p.type==kCGEventLeftMouseDragged);
 act(@"drag");assert(p.held&&p.leftDowns==downs&&p.position.x==-512);
 act(@"cancel");assert(!p.held&&p.type==kCGEventLeftMouseUp);
 act(@"down");p.lastDrag-=2;[p watchdog];assert(!p.held&&p.type==kCGEventLeftMouseUp);
 act(@"scroll");assert(p.type==kCGEventScrollWheel&&p.position.x==-512);
 assert(p.deltaY==(p.natural?7:-7));
 [p handle:@{@"touch":@"scroll",@"x":@.5,@"y":@.5,@"dx":@0,@"dy":@(-7)} bounds:r];
 assert(p.deltaY==(p.natural?-7:7));
 [p handle:@{@"touch":@"coast",@"x":@.5,@"y":@.5,@"dx":@0,@"dy":@800} bounds:r];
 assert(p.momentum.valid);[p.momentum fire];[p reset];assert(!p.momentum);
 NSDictionary *keys=@{@"overview":@126,@"appWindows":@125,@"nextSpace":@124,@"previousSpace":@123};
 for(NSString *action in keys){
  int before=p.count;p.lastSystemGesture=0;act(action);act(action);
  assert(p.count==before+3&&p.type==kCGEventKeyUp&&p.key==[keys[action] intValue]&&(p.downFlags&kCGEventFlagMaskControl));
  if(p.flags&kCGEventFlagMaskControl){
   fprintf(stderr,"FAIL: %s left Control set on key-up\n",action.UTF8String);return 1;
  }
  int left=p.leftDowns,right=p.rightDowns;
  act(@"tap");assert(p.leftDowns==left+1&&p.rightDowns==right&&p.type==kCGEventLeftMouseUp);
  assert(!((p.mouseFlags|p.flags)&kCGEventFlagMaskControl));
  act(@"right");assert(p.rightDowns==right+1&&p.type==kCGEventRightMouseUp);
 }
 for(NSString *action in @[@"zoomIn",@"zoomOut"]){
  int before=p.count;p.lastZoom=0;act(action);act(action);
  assert(p.count==before+3&&p.type==kCGEventKeyUp&&p.key==([action isEqual:@"zoomIn"]?24:27));
  assert(p.downFlags==kCGEventFlagMaskCommand&&p.flags==0);
  act(@"tap");assert(p.type==kCGEventLeftMouseUp&&!(p.mouseFlags&kCGEventFlagMaskCommand));
 }
 int n=p.count;
 [p handle:@{@"touch":@"tap",@"x":@1.01,@"y":@0} bounds:r];
 act(@"unknown");act(@"drag");assert(n==p.count);
 puts("PASS boundaries, negative origin, HiDPI, double click, right click, drag/cancel, watchdog, scroll direction, inertia cancel, zoom shortcuts, four desktop gestures followed by left/right taps, duplicate guard, rejected commands");
}}
