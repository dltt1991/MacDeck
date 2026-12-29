#import <ApplicationServices/ApplicationServices.h>

// CGDisplayBounds uses global logical coordinates, including negative origins.
static CGPoint deckPoint(CGRect bounds,double x,double y){
 return CGPointMake(bounds.origin.x+MIN(bounds.size.width-1,floor(x*bounds.size.width)),
                    bounds.origin.y+MIN(bounds.size.height-1,floor(y*bounds.size.height)));
}
static BOOL deckNumber(id n,double low,double high){
 return [n isKindOfClass:NSNumber.class]&&isfinite([n doubleValue])&&[n doubleValue]>=low&&[n doubleValue]<=high;
}
@interface DeckPointer:NSObject
@property BOOL held;
@property CGPoint last,clickPoint;
@property double lastDrag,lastClick;
@property NSInteger clicks;
@property NSTimer *momentum;
@property CGPoint speed;
@property double lastStep;
@property BOOL natural;
@property double lastSystemGesture,lastZoom;
@end
@implementation DeckPointer
-(void)post:(CGEventRef)event{
 if(event){CGEventPost(kCGHIDEventTap,event);CFRelease(event);}
}
-(void)mouse:(CGEventType)type at:(CGPoint)p{
 BOOL right=type==kCGEventRightMouseDown||type==kCGEventRightMouseUp;
 CGEventRef e=CGEventCreateMouseEvent(NULL,type,p,right?kCGMouseButtonRight:kCGMouseButtonLeft);
 if(!e)return;
 // A remote left click must never inherit Control from a desktop shortcut.
 CGEventSetFlags(e,CGEventGetFlags(e)&~(CGEventFlags)kCGEventFlagMaskControl);
 if(type!=kCGEventMouseMoved)CGEventSetIntegerValueField(e,kCGMouseEventClickState,right?1:MAX(1,_clicks));
 [self post:e];
}
-(void)releaseDrag{
 if(_held)[self mouse:kCGEventLeftMouseUp at:_last];
 _held=NO;
}
-(void)stopScroll{
 [_momentum invalidate];_momentum=nil;
}
-(void)reset{[self stopScroll];[self releaseDrag];_lastClick=0;_clicks=0;}
-(void)scrollAt:(CGPoint)p dx:(CGFloat)dx dy:(CGFloat)dy{
 int sign=_natural?1:-1;
 int y=(int)round(dy)*sign,x=(int)round(dx)*sign;
 if(!x&&!y)return;
 CGEventRef e=CGEventCreateScrollWheelEvent(NULL,kCGScrollEventUnitPixel,2,y,x);
 if(e){CGEventSetLocation(e,p);[self post:e];}
}
-(void)coast:(CGPoint)v at:(CGPoint)p{
 if(hypot(v.x,v.y)<170)return;
 _speed=v;_lastStep=NSProcessInfo.processInfo.systemUptime;
 __weak DeckPointer *weak=self;
 _momentum=[NSTimer scheduledTimerWithTimeInterval:1./60 repeats:YES block:^(NSTimer *timer){
  DeckPointer *owner=weak;
  if(!owner){[timer invalidate];return;}
  double t=NSProcessInfo.processInfo.systemUptime,dt=t-owner.lastStep;
  owner.lastStep=t;
  CGPoint speed=owner.speed;
  if(dt>.1||hypot(speed.x,speed.y)<34){[owner stopScroll];return;}
  [owner scrollAt:p dx:speed.x*dt dy:speed.y*dt];
  double fade=exp(-7.5*dt);owner.speed=CGPointMake(speed.x*fade,speed.y*fade);
 }];
}
// Fixed system actions only. Never accept keyboard events or key codes from the network.
-(void)zoomIn:(BOOL)enlarge at:(CGPoint)p{
 double now=NSProcessInfo.processInfo.systemUptime;
 if(_held||now-_lastZoom<.06)return;
 _lastZoom=now;[self reset];
 // Command–equal and Command–minus are application zoom shortcuts.
 CGKeyCode code=enlarge?24:27;
 CGEventRef down=CGEventCreateKeyboardEvent(NULL,code,true),up=CGEventCreateKeyboardEvent(NULL,code,false);
 if(!down||!up){if(down)CFRelease(down);if(up)CFRelease(up);return;}
 [self mouse:kCGEventMouseMoved at:p];
 CGEventSetFlags(down,kCGEventFlagMaskCommand);CGEventSetFlags(up,0);
 [self post:down];[self post:up];
}
-(void)systemGesture:(NSString*)op at:(CGPoint)p{
 CGKeyCode key;
 if([op isEqual:@"overview"])key=126;
 else if([op isEqual:@"appWindows"])key=125;
 else if([op isEqual:@"nextSpace"])key=124;
 else if([op isEqual:@"previousSpace"])key=123;
 else return;
 double now=NSProcessInfo.processInfo.systemUptime;
 if(now-_lastSystemGesture<.35)return;
 _lastSystemGesture=now;
 [self reset];[self mouse:kCGEventMouseMoved at:p];
 CGEventRef down=CGEventCreateKeyboardEvent(NULL,key,true),up=CGEventCreateKeyboardEvent(NULL,key,false);
 if(!down||!up){if(down)CFRelease(down);if(up)CFRelease(up);return;}
 CGEventFlags flags=kCGEventFlagMaskControl|kCGEventFlagMaskNumericPad|kCGEventFlagMaskSecondaryFn;
 // Control is synthetic and only applies to the arrow press. End the
 // shortcut with no modifiers so the next tap cannot become Control-click.
 CGEventSetFlags(down,flags);
 CGEventSetFlags(up,0);
 [self post:down];[self post:up];
}
-(void)watchdog{
 if(_held&&NSProcessInfo.processInfo.systemUptime-_lastDrag>1.5)[self reset];
}
-(void)handle:(NSDictionary*)d bounds:(CGRect)bounds{
 NSString *op=d[@"touch"];
 if(![op isKindOfClass:NSString.class]||bounds.size.width<2||bounds.size.height<2)return;
 if([op isEqual:@"cancel"]){[self reset];return;}
 if(!deckNumber(d[@"x"],0,1)||!deckNumber(d[@"y"],0,1))return;
 CGPoint p=deckPoint(bounds,[d[@"x"] doubleValue],[d[@"y"] doubleValue]);
 double now=NSProcessInfo.processInfo.systemUptime;
 [self stopScroll];
 if([op isEqual:@"zoomIn"]||[op isEqual:@"zoomOut"]){
  [self zoomIn:[op isEqual:@"zoomIn"] at:p];return;
 }
 if([op isEqual:@"overview"]||[op isEqual:@"appWindows"]||[op isEqual:@"nextSpace"]||[op isEqual:@"previousSpace"]){
  [self systemGesture:op at:p];return;
 }
 if([op isEqual:@"drag"]||[op isEqual:@"up"]){
  if(!_held)return;
  if([op isEqual:@"up"]&&!CGPointEqualToPoint(p,_last))[self mouse:kCGEventLeftMouseDragged at:p];
  _last=p;_lastDrag=now;
  if([op isEqual:@"up"])[self releaseDrag];else [self mouse:kCGEventLeftMouseDragged at:p];
  return;
 }
 if([op isEqual:@"scroll"]||[op isEqual:@"coast"]){
  BOOL coast=[op isEqual:@"coast"];
  double limit=coast?2400:240;
  if(!deckNumber(d[@"dx"],-limit,limit)||!deckNumber(d[@"dy"],-limit,limit))return;
  [self reset];
  id setting=[NSUserDefaults.standardUserDefaults objectForKey:@"com.apple.swipescrolldirection"];
  _natural=!setting||[setting boolValue];
  CGPoint delta=CGPointMake([d[@"dx"] doubleValue],[d[@"dy"] doubleValue]);
  if(coast)[self coast:delta at:p];
  else{[self mouse:kCGEventMouseMoved at:p];[self scrollAt:p dx:delta.x dy:delta.y];}
  return;
 }
 if([op isEqual:@"move"]){[self reset];[self mouse:kCGEventMouseMoved at:p];return;}
 BOOL tap=[op isEqual:@"tap"],right=[op isEqual:@"right"];
 if(!tap&&!right&&![op isEqual:@"down"])return;
 [self releaseDrag];[self mouse:kCGEventMouseMoved at:p];
 _clicks=tap&&_lastClick>0&&now-_lastClick<[NSEvent doubleClickInterval]&&hypot(p.x-_clickPoint.x,p.y-_clickPoint.y)<6?MIN(3,_clicks+1):1;
 _lastClick=tap?now:0;_clickPoint=p;
 [self mouse:right?kCGEventRightMouseDown:kCGEventLeftMouseDown at:p];
 if(tap||right)[self mouse:right?kCGEventRightMouseUp:kCGEventLeftMouseUp at:p];
 else{_held=YES;_last=p;_lastDrag=now;}
}
@end
