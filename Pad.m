#import <UIKit/UIKit.h>
#import <UIKit/UIGestureRecognizerSubclass.h>
#import "Link.h"
#import "Player.h"
#import "DeckStyle.h"
#import "DeckPicker.h"
#import "DeckGlyphs.h"
static UIColor *color(int rgb){
 switch(rgb){
  case 0x09111e:return tone(Canvas);
  case 0x131f30:case 0x152337:return tone(Surface);
  case 0x203149:return tone(Control);
  case 0x60e3be:case 0x66e0c3:return tone(Cyan);
  case 0x86afff:return tone(Iris);
  case 0x93a8c4:case 0x95a8c4:return tone(Muted);
  default:return tone(Ink);
 }
}
static const CGFloat defaultScrollSpeed=.5;
static const BOOL defaultReverseScroll=YES;

// A two-finger tap can end with just one finger on the glass. Retain the
// original midpoint, leaving movement and timing recognition to UIKit.
@interface DeckSecondaryTap:UITapGestureRecognizer
@property CGPoint midpoint;
@property BOOL hasPair,extraContact;
@end
@implementation DeckSecondaryTap
-(void)recordContacts:(NSSet<UITouch*>*)contacts{
 if(contacts.count>2){_extraContact=YES;return;}
 if(contacts.count!=2||_hasPair)return;
 NSArray<UITouch*> *pair=contacts.allObjects;
 CGPoint a=[pair[0] locationInView:self.view],b=[pair[1] locationInView:self.view];
 _midpoint=CGPointMake((a.x+b.x)/2,(a.y+b.y)/2);_hasPair=YES;
}
-(void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
 [super touchesBegan:touches withEvent:event];
 [self recordContacts:[event touchesForGestureRecognizer:self]];
}
-(void)reset{
 [super reset];_hasPair=_extraContact=NO;
}
@end
// Resolve pinch versus parallel scrolling before the pan recognizer sends a
// wheel event. Measure in the board's fixed coordinates, even while zooming.
static NSInteger deckPinchIntent(CGFloat spread,CGFloat travel){
 if(fabs(spread)>=8&&fabs(spread)>travel*1.2)return 1;
 if(travel>=7)return -1;
 return 0;
}
@interface DeckPinch:UIGestureRecognizer
@property CGPoint origin,center;
@property CGFloat distance,scale;
@end
@implementation DeckPinch
-(void)sample:(UIEvent*)event began:(BOOL)began{
 NSArray<UITouch*> *contacts=[event touchesForGestureRecognizer:self].allObjects;
 BOOL active=self.state==UIGestureRecognizerStateBegan||self.state==UIGestureRecognizerStateChanged;
 if(contacts.count>2||!contacts.count){
  self.state=active?UIGestureRecognizerStateCancelled:UIGestureRecognizerStateFailed;return;
 }
 UIView *board=self.view.superview;
 CGPoint a=[contacts[0] locationInView:board];
 if(contacts.count==1){
  if(began)_origin=a;
  else if(hypot(a.x-_origin.x,a.y-_origin.y)>4)self.state=UIGestureRecognizerStateFailed;
  return;
 }
 CGPoint b=[contacts[1] locationInView:board];
 _center=CGPointMake((a.x+b.x)*.5,(a.y+b.y)*.5);
 CGFloat distance=hypot(a.x-b.x,a.y-b.y);
 if(began){
  if(distance<12){self.state=UIGestureRecognizerStateFailed;return;}
  _origin=_center;_distance=distance;_scale=1;return;
 }
 if(!_distance)return;
 _scale=MAX(.01,distance/_distance);
 if(active){self.state=UIGestureRecognizerStateChanged;return;}
 NSInteger intent=deckPinchIntent(distance-_distance,hypot(_center.x-_origin.x,_center.y-_origin.y));
 if(intent)self.state=intent>0?UIGestureRecognizerStateBegan:UIGestureRecognizerStateFailed;
}
-(void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[self sample:event began:YES];}
-(void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[self sample:event began:NO];}
-(void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
 self.state=self.state==UIGestureRecognizerStatePossible?UIGestureRecognizerStateFailed:UIGestureRecognizerStateEnded;
}
-(void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
 self.state=self.state==UIGestureRecognizerStatePossible?UIGestureRecognizerStateFailed:UIGestureRecognizerStateCancelled;
}
-(void)reset{[super reset];_distance=0;_scale=1;}
@end
@interface DeckPanel:UIView
@end
@implementation DeckPanel
@end
@interface Chart:UIView
@property NSMutableArray *values;
@property DeckTone series;
@end
@implementation Chart
-(void)add:(double)x{
 if(!_values)_values=[NSMutableArray array];[_values addObject:@(x)];if(_values.count>60)[_values removeObjectAtIndex:0];[self setNeedsDisplay];
}
-(void)drawRect:(CGRect)rect{
 drawHistory(UIGraphicsGetCurrentContext(),self.bounds.size,_values,_series);
}
@end
// Screen coordinates are logical Mac points. The iPad board is aspect-fit.
static CGRect deckScreen(NSArray *a,int n){
 return CGRectMake([a[n] doubleValue],[a[n+1] doubleValue],[a[n+2] doubleValue],[a[n+3] doubleValue]);
}
static CGRect deckViewport(CGRect board,NSArray *layout){
 if(layout.count!=8)return board;
 CGRect r=deckScreen(layout,0);
 if(CGRectIsEmpty(r))return board;
 CGFloat scale=MIN(board.size.width/r.size.width,board.size.height/r.size.height);
 CGFloat w=r.size.width*scale,h=r.size.height*scale;
 return CGRectMake(CGRectGetMidX(board)-w/2,CGRectGetMidY(board)-h/2,w,h);
}
static BOOL deckCross(NSArray *layout,CGRect v,CGPoint p,CGPoint *landing){
 if(layout.count!=8)return NO;
 CGRect a=deckScreen(layout,0),b=deckScreen(layout,4);
 if(CGRectIsEmpty(a)||CGRectIsEmpty(b))return NO;
 CGFloat x=a.origin.x+(p.x-v.origin.x)*a.size.width/v.size.width;
 CGFloat y=a.origin.y+(p.y-v.origin.y)*a.size.height/v.size.height;
 BOOL left=x<CGRectGetMinX(a)&&CGRectGetMinX(a)==CGRectGetMaxX(b);
 BOOL right=x>CGRectGetMaxX(a)&&CGRectGetMaxX(a)==CGRectGetMinX(b);
 BOOL up=y<CGRectGetMinY(a)&&CGRectGetMinY(a)==CGRectGetMaxY(b);
 BOOL down=y>CGRectGetMaxY(a)&&CGRectGetMaxY(a)==CGRectGetMinY(b);
 if((left||right)&&y>=MAX(a.origin.y,b.origin.y)&&y<MIN(CGRectGetMaxY(a),CGRectGetMaxY(b)))
  x=left?CGRectGetMaxX(b)-12:b.origin.x+12;
 else if((up||down)&&x>=MAX(a.origin.x,b.origin.x)&&x<MIN(CGRectGetMaxX(a),CGRectGetMaxX(b)))
  y=up?CGRectGetMaxY(b)-12:b.origin.y+12;
 else return NO;
 *landing=CGPointMake((x-b.origin.x)/b.size.width,(y-b.origin.y)/b.size.height);
 return YES;
}
// Keep a full touch target around a narrow, translucent edge tab.
@interface ScreenTab:UIButton
@property CGFloat direction;
@end
@implementation ScreenTab
-(void)setHighlighted:(BOOL)value{[super setHighlighted:value];[self setNeedsDisplay];}
-(void)drawRect:(CGRect)rect{
 CGContextRef ctx=UIGraphicsGetCurrentContext();
 CGContextTranslateCTM(ctx,CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
 CGContextRotateCTM(ctx,_direction);
 UIBezierPath *tab=[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-3,-32,32,64) cornerRadius:13];
 [[UIColor colorWithWhite:.04 alpha:self.highlighted?.58:.12] setFill];[tab fill];
 [[UIColor colorWithWhite:1 alpha:self.highlighted?.65:.17] setStroke];[tab stroke];
 UIBezierPath *arrow=[UIBezierPath bezierPath];
 [arrow moveToPoint:CGPointMake(7,-7)];[arrow addLineToPoint:CGPointMake(14,0)];[arrow addLineToPoint:CGPointMake(7,7)];
 arrow.lineWidth=2.5;arrow.lineCapStyle=kCGLineCapRound;arrow.lineJoinStyle=kCGLineJoinRound;
 [[UIColor colorWithWhite:1 alpha:self.highlighted?1:.38] setStroke];[arrow stroke];
}
@end
@interface DeckEditor:UITextView
@property(copy) void (^emptyDelete)(void);
@property(copy) void (^committed)(void);
@end
@implementation DeckEditor
-(void)deleteBackward{
 if(!self.markedTextRange&&!self.hasText){if(_emptyDelete)_emptyDelete();return;}
 [super deleteBackward];
}
-(void)unmarkText{[super unmarkText];if(_committed)_committed();}
@end
@interface Deck:UIViewController<UITextViewDelegate>
@property DeckEditor *editor;
@property UILabel *composition;
@property UIButton *keyboardButton;
@property NSNumber *keyboardProbe,*keyboardToken;
@property BOOL keyboardCapable;
@property CGFloat coveredHeight;
@property NSArray *layout;
@property BOOL primary,switching,landOnFrame;
@property BOOL supportsCarry,relativeDrag,passiveSwitch;
@property NSUInteger carrySeq;
@property CGPoint landing;
@property NSNumber *oldToken;
@property ScreenTab *swapButton;
@property UILabel *sourceLabel;
@property UIImageView *sourceMark;
@property NSString *qualitySummary;
@property Link *link;
@property UIView *board;
@property UILabel *status,*cpu,*mem,*network,*disk,*notice;
@property Chart *a,*b;
@property NSMutableArray<UIButton*> *tiles;
@property NSString *launcherVersion;
@property DeckPicker *picker;
@property UIButton *lifted;
@property UIView *ghost,*dropRing;
@property CGPoint tileStart;
@property BOOL tileMoved,savingSlots;
@property UIButton *switcher;
@property UIImageView *display;
@property Player *player;
@property BOOL supportsMotion;
@property double pingAt;
@property BOOL gotVideo;
@property BOOL viewing,ready,connected;
@property double requested,opened;
@property UISegmentedControl *theme;
@property UIButton *floating;
@property UIView *drawer;
@property NSInteger qualityMode,inputMode;
@property BOOL nativeVideo,requestedIDR;
@property double decodeStarted;
@property UIButton *qualityButton,*inputButton;
@property UIControl *menuBackdrop;
@property UIView *menuCard,*divider;
@property UILabel *qualityInfo,*touchHint;
@property NSArray<NSString*> *qualityChoices,*inputChoices;

@property UIButton *returnButton,*collapseButton;

@property NSString *screenNote;

@property UIView *finger,*arrow;
@property BOOL cursorCapable,localCursor,hideRemote;
@property double lastMoveSent;
@property NSNumber *targetDisplay,*targetGeneration;
@property BOOL touchOK,hostLocked,dragging,fastPointer;
@property NSUInteger inputSeq,retries;
@property uint32_t stillSerial;
@property NSMutableData *incoming;
@property double retryAt;
@property CGPoint padCursor,lastTouch;
@property double lastGesture,lastReceipt;
@property NSInteger panKind;
@property CGPoint holdPoint,scrollVelocity,scrollRemainder,threeDelta,threePoint;
@property CGFloat scrollSpeed;
@property BOOL reverseScroll;
@property BOOL localZoom,pinching;
@property CGFloat viewZoom,pinchBase,stepScale;
@property CGPoint pinchAnchor;
@property double lastZoomStep;
@property UIButton *zoomBadge;
@property UISegmentedControl *zoomChoice;

@property UISlider *speedSlider;
@property UISwitch *reverseSwitch;
@property UILabel *speedText;
@property double lastScroll;
@property BOOL threeSent;
@property UILabel *empty;
@end
@implementation Deck
-(UILabel*)text:(NSString*)s rect:(CGRect)r size:(int)size tint:(int)t{
 UILabel *l=[[UILabel alloc]initWithFrame:r];l.font=[UIFont systemFontOfSize:size weight:UIFontWeightSemibold];l.tag=t;l.textColor=color(t);l.text=s;l.adjustsFontSizeToFitWidth=YES;[_board addSubview:l];return l;
}
-(UIButton*)button:(NSString*)name rect:(CGRect)r action:(SEL)action{
 UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.frame=r;[b setTitle:name forState:UIControlStateNormal];b.backgroundColor=color(0x203149);b.layer.cornerRadius=12;b.titleLabel.font=[UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];[_board addSubview:b];return b;
}
-(void)panel:(CGRect)rect{
 UIView *v=[[DeckPanel alloc]initWithFrame:rect];v.backgroundColor=color(0x131f30);v.layer.cornerRadius=18;v.layer.borderWidth=1;[_board addSubview:v];
}
-(Chart*)chart:(int)x tint:(int)t{
 Chart *c=[[Chart alloc]initWithFrame:CGRectMake(x,214,426,101)];c.backgroundColor=UIColor.clearColor;c.series=t==0x60e3be?Cyan:Iris;[_board addSubview:c];return c;
}
-(void)styleButton:(UIButton*)b{
 b.backgroundColor=color([_tiles containsObject:b]?0x152337:0x203149);
 [b setTitleColor:color(0xf2f6ff) forState:UIControlStateNormal];
 if(b==_switcher){
  b.backgroundColor=tone(Accent);[b setTitleColor:tone(OnAccent) forState:UIControlStateNormal];
 }
 if([_tiles containsObject:b]){
  b.layer.cornerRadius=16;b.layer.borderWidth=1;b.layer.borderColor=tone(Edge).CGColor;
 }
 [b setTitleColor:[tone(Ink) colorWithAlphaComponent:.45] forState:UIControlStateHighlighted];
 for(UIView *child in b.subviews)if([child isKindOfClass:UILabel.class]&&child.tag>0)((UILabel*)child).textColor=color((int)child.tag);
}
-(void)applyTheme{
 lightMode=_theme.selectedSegmentIndex==0;
 [NSUserDefaults.standardUserDefaults setBool:lightMode forKey:@"lightMode"];
 self.view.backgroundColor=color(0x09111e);
 _theme.tintColor=tone(Accent);
 [_theme setTitleTextAttributes:@{NSForegroundColorAttributeName:color(0xf2f6ff),NSFontAttributeName:[UIFont boldSystemFontOfSize:16]} forState:UIControlStateNormal];
 [_theme setTitleTextAttributes:@{NSForegroundColorAttributeName:tone(OnAccent)} forState:UIControlStateSelected];
 if(@available(iOS 13.0,*))_theme.selectedSegmentTintColor=_theme.tintColor;
 for(UIView *v in _board.subviews){
  if([v isKindOfClass:DeckPanel.class]){v.backgroundColor=tone(Surface);v.layer.borderColor=tone(Edge).CGColor;}
  if([v isKindOfClass:UILabel.class])((UILabel*)v).textColor=color((int)v.tag);
  if(v!=_swapButton&&[v isKindOfClass:UIButton.class])[self styleButton:(UIButton*)v];
 }
 _drawer.backgroundColor=[color(0x09111e) colorWithAlphaComponent:.97];
 _sourceLabel.textColor=_sourceMark.tintColor=tone(Cyan);
 _keyboardButton.tintColor=_returnButton.tintColor=tone(Ink);_collapseButton.tintColor=tone(Muted);
 [self styleButton:_keyboardButton];[self styleButton:_returnButton];[self styleButton:_collapseButton];
 _floating.backgroundColor=[color(0x131f30) colorWithAlphaComponent:.88];
 _floating.layer.borderWidth=1;_floating.layer.borderColor=[color(0x95a8c4) colorWithAlphaComponent:.5].CGColor;
 for(int i=0;i<4;i++)[_floating viewWithTag:700+i].backgroundColor=color(0x60e3be);
 _divider.backgroundColor=tone(Edge);
 _returnButton.backgroundColor=UIColor.clearColor;
 _collapseButton.backgroundColor=tone(Surface);
 [self refreshChoices];
 _drawer.layer.borderWidth=1;_drawer.layer.borderColor=tone(Edge).CGColor;
 [self layoutTiles];[_a setNeedsDisplay];[_b setNeedsDisplay];
}
// The display and controls share the 1024 x 768 coordinate space.
-(void)makeOverlay{
 _drawer=[[UIView alloc]initWithFrame:CGRectMake(20,576,984,174)];
 _drawer.layer.cornerRadius=25;_drawer.layer.shadowOpacity=.24;
 _drawer.layer.shadowOffset=CGSizeMake(0,3);_drawer.layer.shadowRadius=14;
 _drawer.hidden=YES;[_board addSubview:_drawer];
 _sourceMark=deckMark(DGScreen,CGRectMake(26,22,26,26),tone(Cyan));[_drawer addSubview:_sourceMark];
 _sourceLabel=[self text:@"副屏" rect:CGRectMake(62,12,120,46) size:17 tint:0x60e3be];
 [_drawer addSubview:_sourceLabel];
 _swapButton=[[ScreenTab alloc]initWithFrame:CGRectZero];
 _swapButton.hidden=YES;_swapButton.opaque=NO;_swapButton.clipsToBounds=YES;
 _swapButton.backgroundColor=UIColor.clearColor;
 [_swapButton addTarget:self action:@selector(swapScreen) forControlEvents:UIControlEventTouchUpInside];
 [_board addSubview:_swapButton];
 _inputChoices=@[@"直接触控",@"触控板",@"锁定"];
 _qualityChoices=@[@"自动",@"流畅",@"均衡",@"高清",@"原画"];
 NSUserDefaults *settings=NSUserDefaults.standardUserDefaults;
 NSDictionary *scroll=[settings dictionaryForKey:@"scrollOptions"];
 _scrollSpeed=scroll[@"speed"]?MIN(3,MAX(.25,[scroll[@"speed"] doubleValue])):defaultScrollSpeed;
 _reverseScroll=scroll[@"reverse"]?[scroll[@"reverse"] boolValue]:defaultReverseScroll;
 NSNumber *mode=[settings objectForKey:@"inputMode17"];
 _inputMode=mode?MIN(2,MAX(0,mode.integerValue)):([settings integerForKey:@"inputMode"]==2?2:1);
 _qualityMode=MAX(0,MIN(4,[settings integerForKey:@"streamQuality"]));
 _inputButton=[self button:@"" rect:CGRectMake(284,12,166,46) action:@selector(showChoices:)];
 _qualityButton=[self button:@"" rect:CGRectMake(462,12,140,46) action:@selector(showChoices:)];
 [_drawer addSubview:_inputButton];[_drawer addSubview:_qualityButton];
 _divider=[[UIView alloc]initWithFrame:CGRectMake(20,70,944,1)];[_drawer addSubview:_divider];
 _menuBackdrop=[[UIControl alloc]initWithFrame:_board.bounds];
 [_menuBackdrop addTarget:self action:@selector(dismissChoices) forControlEvents:UIControlEventTouchUpInside];
 _menuBackdrop.hidden=YES;[_board insertSubview:_menuBackdrop belowSubview:_drawer];
 _localZoom=[settings boolForKey:@"localPinchZoom"];_viewZoom=1;
 _zoomBadge=[self button:@"" rect:CGRectMake(431,15,162,44) action:@selector(resetZoom)];
 _zoomBadge.hidden=YES;_zoomBadge.layer.cornerRadius=22;_zoomBadge.accessibilityHint=@"拖动平移，轻点还原画面";
 [_zoomBadge addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(moveZoom:)]];
 _padCursor=CGPointMake(512,384);
 // The tip, not the center of the arrow, is the click location.
 _arrow=[[UIView alloc]initWithFrame:CGRectMake(0,0,26,32)];
 _arrow.opaque=NO;_arrow.backgroundColor=UIColor.clearColor;
 _arrow.userInteractionEnabled=NO;_arrow.hidden=YES;
 UIBezierPath *path=[UIBezierPath bezierPath];[path moveToPoint:CGPointMake(2,2)];
 [path addLineToPoint:CGPointMake(3,24)];[path addLineToPoint:CGPointMake(9,18)];
 [path addLineToPoint:CGPointMake(14,29)];[path addLineToPoint:CGPointMake(19,27)];
 [path addLineToPoint:CGPointMake(14,16)];[path addLineToPoint:CGPointMake(23,16)];[path closePath];
 CAShapeLayer *shape=[CAShapeLayer layer];shape.path=path.CGPath;
 shape.fillColor=UIColor.blackColor.CGColor;shape.strokeColor=UIColor.whiteColor.CGColor;
 shape.lineWidth=1.8;shape.lineJoin=kCALineJoinRound;shape.shadowPath=path.CGPath;
 shape.shadowOpacity=.55;shape.shadowOffset=CGSizeMake(0,1);shape.shadowRadius=2;
 [_arrow.layer addSublayer:shape];[_board insertSubview:_arrow aboveSubview:_display];
 _board.clipsToBounds=YES;
 _finger=[[UIView alloc]initWithFrame:CGRectMake(0,0,28,28)];
 _finger.userInteractionEnabled=NO;_finger.hidden=YES;_finger.layer.cornerRadius=14;
 _finger.layer.borderColor=tone(Cyan).CGColor;_finger.layer.borderWidth=2.5;
 _finger.backgroundColor=[tone(Cyan) colorWithAlphaComponent:.24];
 [_board insertSubview:_finger aboveSubview:_display];
 _keyboardButton=[self glyphButton:DGKeyboard name:@"键盘" rect:CGRectMake(614,12,64,46) action:@selector(manualKeyboard)];
 [_drawer addSubview:_keyboardButton];
 _returnButton=[self glyphButton:DGPulse name:@"返回监控" rect:CGRectMake(838,12,56,46) action:@selector(toggle)];
 _collapseButton=[self glyphButton:DGDown name:@"收起" rect:CGRectMake(906,12,56,46) action:@selector(closeDrawer)];
 [_drawer addSubview:_returnButton];[_drawer addSubview:_collapseButton];
 _floating=[self button:@"" rect:CGRectMake(944,615,60,60) action:@selector(openDrawer)];
 _floating.layer.cornerRadius=30;_floating.layer.shadowOpacity=.3;
 _floating.layer.shadowOffset=CGSizeMake(0,2);_floating.layer.shadowRadius=6;
 _floating.accessibilityLabel=@"展开快速启动";_floating.accessibilityHint=@"拖动可调整位置";
 for(int i=0;i<4;i++){
  UIView *dot=[[UIView alloc]initWithFrame:CGRectMake(17+(i%2)*15,17+(i/2)*15,11,11)];
  dot.layer.cornerRadius=3;dot.userInteractionEnabled=NO;dot.tag=700+i;
  [_floating addSubview:dot];
 }
 UIPanGestureRecognizer *drag=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)];
 [_floating addGestureRecognizer:drag];_floating.hidden=YES;
 NSString *saved=[NSUserDefaults.standardUserDefaults stringForKey:@"launcherPosition"];
 if(saved.length)[self positionLauncher:CGPointFromString(saved)];
}
-(void)layoutScreenTab{
 _swapButton.hidden=!_viewing||!_drawer.hidden||_switching||_landOnFrame||_layout.count!=8;
 if(_swapButton.hidden)return;
 CGRect a=deckScreen(_layout,0),b=deckScreen(_layout,4);
 BOOL horizontal=CGRectGetMinX(b)>=CGRectGetMaxX(a)||CGRectGetMaxX(b)<=CGRectGetMinX(a);
 BOOL forward=horizontal?CGRectGetMidX(b)>CGRectGetMidX(a):CGRectGetMidY(b)>CGRectGetMidY(a);
 CGRect f=horizontal?CGRectMake(forward?978:0,346,46,76):CGRectMake(474,forward?722:0,76,46);
 if(CGRectIntersectsRect(CGRectInset(_floating.frame,-8,-8),f)){
  if(horizontal)f.origin.y-=112;else f.origin.x-=112;
 }
 _swapButton.frame=f;
 _swapButton.direction=horizontal?(forward?0:M_PI):(forward?M_PI_2:-M_PI_2);
 _swapButton.accessibilityLabel=_primary?@"切到副屏":@"切到主屏";
 [_swapButton setNeedsDisplay];
}
-(void)positionLauncher:(CGPoint)p{
 _floating.center=CGPointMake(MIN(982,MAX(42,p.x)),MIN(726,MAX(42,p.y)));[self layoutScreenTab];
}
-(void)drag:(UIPanGestureRecognizer*)g{
 CGPoint d=[g translationInView:_board],c=_floating.center;
 [self positionLauncher:CGPointMake(c.x+d.x,c.y+d.y)];[g setTranslation:CGPointZero inView:_board];
 if(g.state==UIGestureRecognizerStateEnded){
  [NSUserDefaults.standardUserDefaults setObject:NSStringFromCGPoint(_floating.center) forKey:@"launcherPosition"];
 }
}
-(UIButton*)glyphButton:(DeckGlyph)icon name:(NSString*)name rect:(CGRect)r action:(SEL)action{
 UIButton *button=[self button:@"" rect:r action:action];
 button.accessibilityLabel=name;button.tintColor=tone(Ink);
 [button setImage:deckGlyph(icon) forState:UIControlStateNormal];
 return button;
}
-(void)refreshChoices{
 for(UIButton *b in @[_inputButton,_qualityButton]){
  BOOL input=b==_inputButton;
  NSString *value=input?_inputChoices[_inputMode]:_qualityChoices[_qualityMode];
  BOOL active=_menuCard&&_menuCard.tag==(input?1:2);
  b.backgroundColor=active?[tone(Cyan) colorWithAlphaComponent:.1]:tone(Control);
  b.layer.borderWidth=1;b.layer.borderColor=tone(active?Cyan:Edge).CGColor;
  b.accessibilityLabel=input?@"交互方式":@"画质";b.accessibilityValue=value;
  [b setTitle:value forState:UIControlStateNormal];b.titleLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
  [b setTitleColor:tone(active?Cyan:Ink) forState:UIControlStateNormal];
  [[b viewWithTag:811] removeFromSuperview];[[b viewWithTag:812] removeFromSuperview];
  DeckGlyph icon=input?(_inputMode==0?DGTouch:(_inputMode==1?DGPad:DGLock)):DGImage;
  UIImageView *mark=deckMark(icon,CGRectMake(15,11,24,24),tone(input?Cyan:Iris));mark.tag=811;[b addSubview:mark];
  UIImageView *arrow=deckMark(active?DGDown:DGUp,CGRectMake(b.bounds.size.width-32,14,18,18),tone(active?Cyan:Muted));
  arrow.tag=812;[b addSubview:arrow];
 }
}
-(void)dismissChoices{
 [_menuCard removeFromSuperview];_menuCard=nil;_menuBackdrop.hidden=YES;
 _zoomChoice=nil;
 _speedSlider=nil;_reverseSwitch=nil;_speedText=nil;
 _qualityInfo=nil;_touchHint=nil;[self refreshChoices];
}
-(void)chooseOption:(UIButton*)row{
 if(_menuCard.tag==1){_inputMode=row.tag;[self modeChanged];}
 else if(_menuCard.tag==2){_qualityMode=row.tag;[self qualityChanged];}
 [self dismissChoices];
}
-(void)refreshZoomChoice{
 _zoomChoice.selectedSegmentIndex=_localZoom?1:0;
 _zoomChoice.accessibilityHint=_localZoom?@"1–4 倍 · 拖动倍率条平移，轻点还原":@"前台应用需支持 ⌘＋ / ⌘− 快捷键";
}
-(void)selectZoom:(UISegmentedControl*)control{
 _localZoom=control.selectedSegmentIndex==1;
 [NSUserDefaults.standardUserDefaults setBool:_localZoom forKey:@"localPinchZoom"];
 [self resetZoom];[self refreshZoomChoice];
}
-(void)addZoomControls{
 UIView *line=[[UIView alloc]initWithFrame:CGRectMake(20,275,336,1)];line.backgroundColor=tone(Edge);[_menuCard addSubview:line];
 [_menuCard addSubview:deckMark(DGZoom,CGRectMake(20,299,22,22),tone(Iris))];
 [_menuCard addSubview:[self text:@"双指缩放" rect:CGRectMake(52,290,85,40) size:16 tint:0xf2f6ff]];
 _zoomChoice=[[UISegmentedControl alloc]initWithItems:@[@"Mac 应用",@"iPad 画面"]];
 _zoomChoice.frame=CGRectMake(150,288,206,44);_zoomChoice.accessibilityLabel=@"双指缩放目标";
 _zoomChoice.tintColor=tone(Accent);
 if(@available(iOS 13.0,*))_zoomChoice.selectedSegmentTintColor=tone(Accent);
 [_zoomChoice setTitleTextAttributes:@{NSForegroundColorAttributeName:tone(Ink),NSFontAttributeName:[UIFont systemFontOfSize:14 weight:UIFontWeightMedium]} forState:UIControlStateNormal];
 [_zoomChoice setTitleTextAttributes:@{NSForegroundColorAttributeName:tone(OnAccent)} forState:UIControlStateSelected];
 [_zoomChoice addTarget:self action:@selector(selectZoom:) forControlEvents:UIControlEventValueChanged];[_menuCard addSubview:_zoomChoice];
 [self refreshZoomChoice];
}
-(void)setViewZoom:(CGFloat)scale center:(CGPoint)center{
 _viewZoom=MIN(4,MAX(1,scale));
 CGRect v=[self viewport],board=_board.bounds;
 CGFloat x=MAX(0,(v.size.width*_viewZoom-board.size.width)/2);
 CGFloat y=MAX(0,(v.size.height*_viewZoom-board.size.height)/2);
 CGFloat mx=CGRectGetMidX(board),my=CGRectGetMidY(board);
 _display.transform=CGAffineTransformMakeScale(_viewZoom,_viewZoom);
 _display.center=CGPointMake(MIN(mx+x,MAX(mx-x,center.x)),MIN(my+y,MAX(my-y,center.y)));
 _zoomBadge.hidden=_viewZoom<=1||!_viewing||!_drawer.hidden;
 [_zoomBadge setTitle:[NSString stringWithFormat:@"↔  %.0f%%  ·  还原",_viewZoom*100] forState:UIControlStateNormal];
 [self paintCursor];
}
-(void)resetZoom{
 _pinching=NO;
 [self setViewZoom:1 center:CGPointMake(512,384)];
}
-(void)moveZoom:(UIPanGestureRecognizer*)gesture{
 CGPoint delta=[gesture translationInView:_board];[gesture setTranslation:CGPointZero inView:_board];
 CGPoint center=_display.center;
 [self setViewZoom:_viewZoom center:CGPointMake(center.x+delta.x*_viewZoom,center.y+delta.y*_viewZoom)];
}
-(void)pinch:(DeckPinch*)g{
 if(g.state==UIGestureRecognizerStateCancelled||g.state==UIGestureRecognizerStateFailed||
    !_viewing||!_drawer.hidden||!_connected||!_ready||_switching||_landOnFrame||
    (!_localZoom&&![self canTouch])||_dragging||_carrySeq){_pinching=NO;return;}
 if(g.state==UIGestureRecognizerStateBegan){
  _pinching=YES;_pinchBase=_viewZoom;_stepScale=1;_lastZoomStep=0;
  _pinchAnchor=[_display convertPoint:g.origin fromView:_board];
  _finger.hidden=YES;
 }
 if(!_pinching)return;
 if(_localZoom){
  CGFloat z=MIN(4,MAX(1,_pinchBase*g.scale));
  CGPoint center=CGPointMake(g.center.x+(512-_pinchAnchor.x)*z,g.center.y+(384-_pinchAnchor.y)*z);
  [self setViewZoom:z center:center];
 }else{
  CGFloat ratio=g.scale/_stepScale;
  double now=NSProcessInfo.processInfo.systemUptime;
  if((ratio>1.12||ratio<1/1.12)&&now-_lastZoomStep>.085){
   _lastZoomStep=now;_stepScale=g.scale;
   [self sendTouch:ratio>1?@"zoomIn":@"zoomOut" point:_inputMode==1?_padCursor:[self bounded:_pinchAnchor] delta:CGPointZero];
  }
 }
 if(g.state==UIGestureRecognizerStateEnded)_pinching=NO;
}
-(void)refreshScrollControls{
 _speedSlider.value=_scrollSpeed;_reverseSwitch.on=_reverseScroll;
 _speedText.text=[NSString stringWithFormat:@"%.2f×",_scrollSpeed];
 _speedSlider.accessibilityValue=_speedText.text;
}
-(void)changeScroll:(UIControl*)control{
 if(control==_speedSlider)_scrollSpeed=round(_speedSlider.value*20)/20.;
 else if(control==_reverseSwitch)_reverseScroll=_reverseSwitch.on;
 else {_scrollSpeed=defaultScrollSpeed;_reverseScroll=defaultReverseScroll;}
 [self refreshScrollControls];
 [NSUserDefaults.standardUserDefaults setObject:@{@"speed":@(_scrollSpeed),@"reverse":@(_reverseScroll)} forKey:@"scrollOptions"];
}
-(void)addScrollControls{
 UIView *rule=[[UIView alloc]initWithFrame:CGRectMake(20,142,336,1)];
 rule.backgroundColor=tone(Edge);[_menuCard addSubview:rule];
 [_menuCard addSubview:deckMark(DGScroll,CGRectMake(20,158,22,22),tone(Iris))];
 [_menuCard addSubview:[self text:@"滚动灵敏度" rect:CGRectMake(52,153,135,32) size:16 tint:0xf2f6ff]];
 _speedText=[self text:@"" rect:CGRectMake(238,153,75,32) size:16 tint:0x60e3be];
 _speedText.textAlignment=NSTextAlignmentRight;_speedText.font=[UIFont monospacedDigitSystemFontOfSize:16 weight:UIFontWeightSemibold];[_menuCard addSubview:_speedText];
 UIButton *reset=[self glyphButton:DGReset name:@"恢复默认滚动设置" rect:CGRectMake(318,147,44,44) action:@selector(changeScroll:)];
 reset.tag=620;reset.tintColor=tone(Muted);reset.backgroundColor=UIColor.clearColor;[_menuCard addSubview:reset];
 _speedSlider=[[UISlider alloc]initWithFrame:CGRectMake(20,185,336,42)];
 _speedSlider.minimumValue=.25;_speedSlider.maximumValue=3;_speedSlider.minimumTrackTintColor=tone(Cyan);
 _speedSlider.maximumTrackTintColor=tone(Control);_speedSlider.accessibilityLabel=@"双指滚动灵敏度";
 [_speedSlider addTarget:self action:@selector(changeScroll:) forControlEvents:UIControlEventValueChanged];[_menuCard addSubview:_speedSlider];
 [_menuCard addSubview:deckMark(DGReverse,CGRectMake(20,235,22,22),tone(Iris))];
 [_menuCard addSubview:[self text:@"反向滚动" rect:CGRectMake(52,233,200,26) size:16 tint:0xf2f6ff]];
 _reverseSwitch=[[UISwitch alloc]initWithFrame:CGRectZero];_reverseSwitch.center=CGPointMake(330,246);
 _reverseSwitch.onTintColor=tone(Accent);_reverseSwitch.accessibilityLabel=@"反向滚动";
 _reverseSwitch.backgroundColor=tone(Control);_reverseSwitch.layer.cornerRadius=16;
 [_reverseSwitch addTarget:self action:@selector(changeScroll:) forControlEvents:UIControlEventValueChanged];[_menuCard addSubview:_reverseSwitch];
 [self refreshScrollControls];
}
-(void)showMenuHelp{
 BOOL input=_menuCard.tag==1;
 NSString *message=input?@"双指轻点打开右键菜单，同向滑动滚动，捏合缩放。三指上滑打开调度中心，下滑查看应用窗口，左右滑动切换桌面。\n\n滚动方向以 Mac 为基准。点回转箭头恢复 0.5 倍反向滚动。\n\nMac 应用需要支持 ⌘= 和 ⌘− 快捷键。iPad 画面支持 1–4 倍缩放，拖动倍率条平移，轻点还原。":@"自动跟随网络和解码负载。流畅优先降低延迟，均衡兼顾清晰度，高清优先显示细节。原画按采集分辨率传输，最高 12 帧/秒。";
 UIAlertController *help=[UIAlertController alertControllerWithTitle:input?@"手势与缩放":@"画质模式" message:message preferredStyle:UIAlertControllerStyleAlert];
 if(@available(iOS 13.0,*))help.overrideUserInterfaceStyle=lightMode?UIUserInterfaceStyleLight:UIUserInterfaceStyleDark;
 [help addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
 [self presentViewController:help animated:YES completion:nil];
}
-(void)showChoices:(UIButton*)sender{
 BOOL input=sender==_inputButton;
 NSInteger kind=input?1:2;
 BOOL close=_menuCard.tag==kind;
 [self dismissChoices];if(close||_drawer.hidden)return;
 NSArray *choices=input?_inputChoices:(_nativeVideo?_qualityChoices:[_qualityChoices subarrayWithRange:NSMakeRange(0,4)]);
 NSArray *notes=input?@[@"点按操作，双指轻点右键",@"滑动指针，长按拖动",@"仅查看画面"]:@[@"随网络和解码负载调整",@"优先降低延迟",@"兼顾清晰度和延迟",@"优先显示细节",@"采集分辨率，最高 12 帧每秒"];
 const DeckGlyph gestures[]={DGTouch,DGPad,DGLock},quality[]={DGAuto,DGBolt,DGTune,DGHigh,DGFull};
 NSInteger current=input?_inputMode:_qualityMode;
 CGFloat h=input?350:197,w=input?376:408;
 CGFloat x=_drawer.frame.origin.x+CGRectGetMidX(sender.frame)-w/2;
 _menuCard=[[UIView alloc]initWithFrame:CGRectMake(x,564-h,w,h)];
 _menuCard.tag=kind;_menuCard.layer.cornerRadius=20;_menuCard.backgroundColor=tone(Surface);
 _menuCard.layer.borderWidth=1;_menuCard.layer.borderColor=tone(Edge).CGColor;
 _menuCard.layer.shadowOpacity=.24;_menuCard.layer.shadowRadius=16;_menuCard.layer.shadowOffset=CGSizeMake(0,4);
 _menuBackdrop.hidden=NO;[_board addSubview:_menuCard];[self refreshChoices];
 UILabel *heading=[self text:input?@"交互方式":@"画质" rect:CGRectMake(20,8,120,36) size:17 tint:0xf2f6ff];
 [_menuCard addSubview:heading];
 UIButton *help=[self glyphButton:DGHelp name:@"使用帮助" rect:CGRectMake(w-54,3,44,44) action:@selector(showMenuHelp)];
 help.tag=621;help.tintColor=tone(Muted);help.backgroundColor=UIColor.clearColor;[_menuCard addSubview:help];
 CGFloat width=(w-32-8*(choices.count-1))/choices.count;
 for(NSInteger i=0;i<choices.count;i++){
  BOOL chosen=i==current;
  UIButton *row=[self button:@"" rect:CGRectMake(16+(width+8)*i,50,width,76) action:@selector(chooseOption:)];
  row.tag=i;row.accessibilityLabel=choices[i];row.accessibilityHint=notes[i];
  if(chosen)row.accessibilityTraits|=UIAccessibilityTraitSelected;
  row.backgroundColor=chosen?[tone(Cyan) colorWithAlphaComponent:.12]:tone(Canvas);
  if(chosen){row.layer.borderWidth=1.3;row.layer.borderColor=[tone(Cyan) colorWithAlphaComponent:.78].CGColor;
   [row addSubview:deckMark(DGCheck,CGRectMake(width-18,5,13,13),tone(Cyan))];}
  [_menuCard addSubview:row];
  [row addSubview:deckMark(input?gestures[i]:quality[i],CGRectMake((width-26)/2,11,26,26),tone(chosen?Cyan:Ink))];
  UILabel *title=[self text:choices[i] rect:CGRectMake(2,42,width-4,24) size:14 tint:0xf2f6ff];
  title.textAlignment=NSTextAlignmentCenter;title.textColor=tone(chosen?Cyan:Muted);[row addSubview:title];
 }
 if(input){
  _touchHint=[self text:@"" rect:CGRectMake(136,9,176,32) size:13 tint:0x95a8c4];
  _touchHint.textAlignment=NSTextAlignmentRight;[_menuCard addSubview:_touchHint];[self updateHint];
  [self addScrollControls];[self addZoomControls];
 }else{
  [_menuCard addSubview:deckMark(DGPulse,CGRectMake(22,150,22,22),tone(Iris))];
  _qualityInfo=[self text:_qualitySummary?:_qualityButton.accessibilityHint rect:CGRectMake(56,136,w-76,50) size:14 tint:0x95a8c4];
  _qualityInfo.numberOfLines=2;[_menuCard addSubview:_qualityInfo];
 }
 UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,heading);
}
-(void)layoutTiles{
 BOOL expanded=_viewing&&!_drawer.hidden;
 for(UIButton *b in _tiles){
  NSInteger i=b.tag;
  UIView *parent=expanded?_drawer:_board;
  b.hidden=_viewing&&!expanded;
  if(b.superview!=parent){
   if(expanded)[_drawer addSubview:b];else [_board insertSubview:b belowSubview:_display];
  }
  b.frame=expanded?CGRectMake(12+(10-_tiles.count)*48+i*96,77,96,88):CGRectMake(36+(i%5)*193,496+(i/5)*124,180,111);
  [self styleButton:b];
  if(expanded){b.backgroundColor=UIColor.clearColor;b.layer.borderWidth=0;}
  [b viewWithTag:801].frame=expanded?CGRectMake(22,3,52,52):CGRectMake(60,8,60,60);
  UILabel *name=(UILabel*)[b viewWithTag:802];
  name.text=expanded&&[b.accessibilityLabel isEqual:@"Visual Studio Code"]?@"VS Code":b.accessibilityLabel;
  name.frame=expanded?CGRectMake(3,58,90,23):CGRectMake(8,72,164,27);
  name.font=[UIFont systemFontOfSize:expanded?13:16 weight:UIFontWeightMedium];
  name.minimumScaleFactor=.78;name.textColor=expanded?tone(Muted):tone(Ink);
  UILabel *plus=(UILabel*)[b viewWithTag:803];
  if(plus){
   plus.frame=expanded?CGRectMake(27,9,42,42):CGRectMake(66,17,48,48);
   plus.textColor=name.textColor=tone(Cyan);plus.backgroundColor=[tone(Cyan) colorWithAlphaComponent:.11];
   if(!expanded){b.backgroundColor=[tone(Surface) colorWithAlphaComponent:.68];b.layer.borderColor=[tone(Cyan) colorWithAlphaComponent:.35].CGColor;}
  }
 }
}
-(void)openDrawer{[self hideKeyboard];
 if(!_viewing)return;
 [self cancelTouch];[self updateHint];_arrow.hidden=YES;_floating.hidden=YES;_zoomBadge.hidden=YES;_drawer.hidden=NO;[self layoutScreenTab];[self layoutTiles];
 _drawer.transform=CGAffineTransformMakeTranslation(0,32);_drawer.alpha=0;
 [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled()?0:.18 animations:^{
  self.drawer.transform=CGAffineTransformIdentity;self.drawer.alpha=1;
 }];
}
-(void)closeDrawer{
 [self hidePicker];[self cancelTileDrag];[self dismissChoices];_drawer.hidden=YES;_floating.hidden=!_viewing;_zoomBadge.hidden=!_viewing||_viewZoom<=1;[self layoutScreenTab];[self layoutTiles];[self refreshCursor];
}
-(void)makeEditor{
 _editor=[[DeckEditor alloc]initWithFrame:CGRectMake(-60,0,42,36)];
 _editor.delegate=self;_editor.autocorrectionType=UITextAutocorrectionTypeNo;
 _editor.autocapitalizationType=UITextAutocapitalizationTypeNone;
 _editor.spellCheckingType=UITextSpellCheckingTypeNo;
 _editor.smartQuotesType=UITextSmartQuotesTypeNo;_editor.smartDashesType=UITextSmartDashesTypeNo;
 _editor.smartInsertDeleteType=UITextSmartInsertDeleteTypeNo;
 _editor.accessibilityLabel=@"在 Mac 上输入";[self.view addSubview:_editor];
 __weak Deck *weak=self;
 _editor.emptyDelete=^{[weak sendInput:@"key" value:@"delete"];};
 _editor.committed=^{[weak scheduleCommit];};
 UIView *bar=[[UIView alloc]initWithFrame:CGRectMake(0,0,1024,48)];bar.autoresizingMask=UIViewAutoresizingFlexibleWidth;
 _composition=[[UILabel alloc]initWithFrame:CGRectMake(20,0,660,48)];
 _composition.autoresizingMask=UIViewAutoresizingFlexibleWidth;_composition.lineBreakMode=NSLineBreakByTruncatingHead;
 [bar addSubview:_composition];
 NSArray *titles=@[@"Tab",@"←",@"→",@"完成"];
 for(NSInteger i=0;i<4;i++){
  UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.frame=CGRectMake(694+i*80,2,74,44);
  b.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;b.tag=i;
  [b setTitle:titles[i] forState:UIControlStateNormal];
  b.titleLabel.font=[UIFont systemFontOfSize:i==1||i==2?23:17 weight:UIFontWeightSemibold];
  [b addTarget:self action:@selector(editorButton:) forControlEvents:UIControlEventTouchUpInside];
  [bar addSubview:b];
 }
 _editor.inputAccessoryView=bar;
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardFrame:) name:UIKeyboardWillChangeFrameNotification object:nil];
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardFrame:) name:UIKeyboardDidShowNotification object:nil];
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardFrame:) name:UIKeyboardWillHideNotification object:nil];
}
-(void)keyboardFrame:(NSNotification*)note{
 CGRect full=self.view.bounds;
 CGRect keyboard=[self.view convertRect:[note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromCoordinateSpace:self.view.window.screen.coordinateSpace];
 CGRect overlap=CGRectIntersection(full,keyboard);
 BOOL docked=!CGRectIsNull(overlap)&&overlap.size.width>full.size.width*.75&&CGRectGetMaxY(overlap)>=CGRectGetMaxY(full)-1;
 if(_picker){
  CGRect blocked=CGRectIsNull(overlap)||[note.name isEqual:UIKeyboardWillHideNotification]?
   CGRectZero:[self.view convertRect:overlap toView:_board];
  // A portrait keyboard service can report zero height or just its accessory strip to
  // a landscape-only scene. Reserve the corresponding edge in that case.
  if(@available(iOS 13.0,*)){
   if(![note.name isEqual:UIKeyboardWillHideNotification]&&full.size.width>full.size.height&&
      (keyboard.size.height==0||(fabs(keyboard.size.width-full.size.height)<1&&keyboard.size.height<100))){
    BOOL right=self.view.window.windowScene.interfaceOrientation==UIInterfaceOrientationLandscapeRight;
    blocked=CGRectMake(right?672:0,0,352,768);
   }
  }
  [_picker avoidKeyboard:blocked];
 }
 _coveredHeight=_keyboardToken&&docked&&![note.name isEqual:UIKeyboardWillHideNotification]?overlap.size.height:0;
 [self.view setNeedsLayout];
 [UIView animateWithDuration:[note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue] animations:^{[self.view layoutIfNeeded];}];
}
-(void)sendInput:(NSString*)kind value:(NSString*)value{
 if(!_keyboardToken||![self canTouch]||!value.length)return;
 [_link send:@{@"token":_keyboardToken,@"display":_targetDisplay,@"generation":_targetGeneration,kind:value}];
}
-(void)commitInput{
 if(!_keyboardToken||_editor.markedTextRange)return;
 NSString *text=_editor.text;
 if(!text.length)return;
 _editor.text=@"";_composition.text=@"正在输入到 Mac";
 for(NSUInteger pos=0;pos<text.length;){
  NSUInteger n=MIN(512,text.length-pos);
  if(pos+n<text.length&&CFStringIsSurrogateHighCharacter([text characterAtIndex:pos+n-1]))n--;
  [self sendInput:@"insert" value:[text substringWithRange:NSMakeRange(pos,n)]];pos+=n;
 }
}
-(void)scheduleCommit{
 NSNumber *token=_keyboardToken;
 mainAsync(^{if(token&&token==self.keyboardToken)[self commitInput];});
}
-(void)textViewDidChange:(UITextView*)view{
 _composition.text=view.markedTextRange?view.text:@"正在输入到 Mac";
 [self scheduleCommit];
}
-(void)editorButton:(UIButton*)button{
 if(button.tag==3){[self commitInput];[self hideKeyboard];return;}
 if(_editor.markedTextRange)return;
 [self commitInput];[self sendInput:@"key" value:@[@"tab",@"left",@"right"][button.tag]];
}
-(void)hideKeyboard{
 _keyboardProbe=nil;
 if(_keyboardToken&&_connected)[_link send:@{@"keyboardEnd":_keyboardToken}];
 _keyboardToken=nil;_editor.text=@"";_composition.text=nil;
 [_editor resignFirstResponder];_coveredHeight=0;[self.view setNeedsLayout];
}
-(void)textViewDidEndEditing:(UITextView*)textView{if(_keyboardToken)[self hideKeyboard];}
-(void)manualKeyboard{
 [self closeDrawer];if(![self canTouch])return;
 _keyboardProbe=@(++_inputSeq);
 [_link send:@{@"keyboardRequest":@YES,@"seq":_keyboardProbe,@"display":_targetDisplay,@"generation":_targetGeneration}];
}
-(void)keyboardReply:(NSDictionary*)d{
 if(![_targetDisplay isEqual:d[@"display"]]||![_targetGeneration isEqual:d[@"generation"]])return;
 if(![d[@"keyboard"] isEqual:@YES]){
  if([_keyboardProbe isEqual:d[@"token"]]||[_keyboardToken isEqual:d[@"token"]])[self hideKeyboard];
  return;
 }
 if(![_keyboardProbe isEqual:d[@"token"]]||![self canTouch]||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
 _keyboardToken=_keyboardProbe;_keyboardProbe=nil;
 _editor.keyboardAppearance=lightMode?UIKeyboardAppearanceLight:UIKeyboardAppearanceDark;
 _composition.text=@"正在输入到 Mac";_composition.textColor=tone(Muted);
 _editor.inputAccessoryView.backgroundColor=tone(Surface);
 for(UIButton *b in _editor.inputAccessoryView.subviews)if([b isKindOfClass:UIButton.class])
  [b setTitleColor:tone(b.tag==3?Cyan:Ink) forState:UIControlStateNormal];
 if(![_editor becomeFirstResponder])[self hideKeyboard];
}
-(void)viewDidLoad{
 [super viewDidLoad];self.view.backgroundColor=color(0x09111e);
 _board=[[UIView alloc]initWithFrame:CGRectMake(0,0,1024,768)];[self.view addSubview:_board];
 UIImageView *mark=[[UIImageView alloc]initWithImage:[UIImage imageNamed:@"Deck76"]];
 mark.frame=CGRectMake(36,26,50,50);mark.layer.cornerRadius=13;mark.clipsToBounds=YES;[_board addSubview:mark];
 [self text:@"MacDeck" rect:CGRectMake(99,23,151,54) size:31 tint:0xf2f6ff];
 _status=[self text:@"" rect:CGRectMake(252,27,288,48) size:17 tint:0x66e0c3];
 _theme=[[UISegmentedControl alloc]initWithItems:@[@"亮色",@"暗色"]];
 _theme.frame=CGRectMake(550,28,128,46);
 _theme.selectedSegmentIndex=[NSUserDefaults.standardUserDefaults boolForKey:@"lightMode"]?0:1;
 [_theme addTarget:self action:@selector(applyTheme) forControlEvents:UIControlEventValueChanged];
 [_board addSubview:_theme];
 [self button:@"重新搜索" rect:CGRectMake(692,27,130,51) action:@selector(search)];
 _switcher=[self button:@"扩展屏  ↗" rect:CGRectMake(836,27,152,51) action:@selector(toggle)];
 [self panel:CGRectMake(36,100,466,234)];[self panel:CGRectMake(522,100,466,234)];
 for(int i=0;i<2;i++){
  int x=59+486*i;
  [self text:i?@"内存  /  RAM":@"处理器  /  CPU" rect:CGRectMake(x,115,220,26) size:17 tint:0x95a8c4];
  [self text:@"最近 60 秒" rect:CGRectMake(x+272,115,148,26) size:15 tint:0x95a8c4].textAlignment=NSTextAlignmentRight;
 }
 _cpu=[self text:@"—" rect:CGRectMake(58,142,420,65) size:48 tint:0x60e3be];
 _mem=[self text:@"—" rect:CGRectMake(544,142,420,65) size:48 tint:0x86afff];
 _cpu.font=_mem.font=[UIFont monospacedDigitSystemFontOfSize:46 weight:UIFontWeightSemibold];
 _a=[self chart:56 tint:0x60e3be];_b=[self chart:542 tint:0x86afff];
 [self panel:CGRectMake(36,350,569,76)];[self panel:CGRectMake(621,350,367,76)];
 [self text:@"网络速率" rect:CGRectMake(59,365,90,46) size:17 tint:0x95a8c4];
 _network=[self text:@"—" rect:CGRectMake(156,365,424,46) size:21 tint:0xdbe6fe];
 _network.textAlignment=NSTextAlignmentRight;
 [self text:@"可用磁盘" rect:CGRectMake(644,365,96,46) size:17 tint:0x95a8c4];
 _disk=[self text:@"—" rect:CGRectMake(742,365,222,46) size:21 tint:0xdbe6fe];_disk.textAlignment=NSTextAlignmentRight;
 _disk.font=_network.font=[UIFont monospacedDigitSystemFontOfSize:21 weight:UIFontWeightSemibold];
 [self text:@"快速启动" rect:CGRectMake(38,442,200,43) size:23 tint:0xf2f6ff];
 _notice=[self text:@"" rect:CGRectMake(243,442,743,43) size:16 tint:0x93a8c4];_notice.textAlignment=NSTextAlignmentRight;
 _empty=[self text:@"连接 Mac 后，这里会显示可启动的应用" rect:CGRectMake(36,555,952,66) size:19 tint:0x95a8c4];
 _empty.textAlignment=NSTextAlignmentCenter;
 _tiles=[NSMutableArray array];_display=[[UIImageView alloc]initWithFrame:_board.bounds];_display.contentMode=UIViewContentModeScaleAspectFit;_display.backgroundColor=UIColor.blackColor;_display.hidden=YES;[_board addSubview:_display];
 _display.userInteractionEnabled=YES;
 _display.multipleTouchEnabled=YES;
 UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(screenTap:)];
 UILongPressGestureRecognizer *hold=[[UILongPressGestureRecognizer alloc]initWithTarget:self action:@selector(hold:)];
 hold.minimumPressDuration=.38;hold.allowableMovement=10;
 DeckSecondaryTap *secondary=[[DeckSecondaryTap alloc]initWithTarget:self action:@selector(twoTap:)];
 secondary.numberOfTouchesRequired=2;
 [_display addGestureRecognizer:secondary];
 UIPanGestureRecognizer *pan=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(pan:)];
 pan.maximumNumberOfTouches=3;
 DeckPinch *pinch=[[DeckPinch alloc]initWithTarget:self action:@selector(pinch:)];
 [_display addGestureRecognizer:pinch];
 [pan requireGestureRecognizerToFail:pinch];
 [tap requireGestureRecognizerToFail:secondary];
 [secondary requireGestureRecognizerToFail:pan];
 [_display addGestureRecognizer:tap];[_display addGestureRecognizer:hold];[_display addGestureRecognizer:pan];
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(suspended:) name:UIApplicationWillResignActiveNotification object:nil];
 [self makeOverlay];[self makeEditor];
 [self applyTheme];
 [self search];
 [NSTimer scheduledTimerWithTimeInterval:.1 target:self selector:@selector(poll) userInfo:nil repeats:YES];
}
-(UIInterfaceOrientationMask)supportedInterfaceOrientations{return UIInterfaceOrientationMaskLandscape;}
-(UIInterfaceOrientation)preferredInterfaceOrientationForPresentation{return UIInterfaceOrientationLandscapeRight;}
-(BOOL)prefersStatusBarHidden{return YES;}
-(void)viewDidLayoutSubviews{
 [super viewDidLayoutSubviews];CGSize s=self.view.bounds.size;s.height=MAX(120,s.height-_coveredHeight);CGFloat z=MIN(s.width/1024,s.height/768);
 _board.transform=CGAffineTransformMakeScale(z,z);_board.center=CGPointMake(s.width/2,s.height/2);
}
-(void)clear{[self resetZoom];[self hideKeyboard];_launcherVersion=nil;_savingSlots=NO;
 [self cancelTouch];_touchOK=NO;_targetDisplay=nil;_targetGeneration=nil;_lastReceipt=0;
 _carrySeq=0;_passiveSwitch=_switching=_landOnFrame=_primary=NO;_layout=nil;[self stopPlayer];_cursorCapable=NO;_fastPointer=NO;_supportsMotion=NO;self.connected=NO;_screenNote=nil;[_switcher setTitle:@"扩展屏  ↗" forState:UIControlStateNormal];_ready=NO;_viewing=NO;[self closeDrawer];_display.hidden=YES;_display.image=nil;
 for(UIView *v in _tiles)[v removeFromSuperview];[_tiles removeAllObjects];
 _empty.hidden=NO;_cpu.text=_mem.text=_network.text=_disk.text=@"—";_a.values=nil;_b.values=nil;[_a setNeedsDisplay];[_b setNeedsDisplay];
 UIApplication.sharedApplication.idleTimerDisabled=NO;
}
-(void)search{
 [self clear];[_link invalidateBrowser];_link=[Link new];
 _status.text=@"正在搜索附近的 Mac…";_notice.text=@"打开 Mac 端应用，并允许两端访问本地网络";
 __weak Deck *weak=self;__weak Link *source=_link;
 _link.status=^(NSString *s,BOOL on){
 if(weak.link!=source)return;
 weak.status.text=s;
 if(!on){[weak clear];weak.notice.text=@"请在 Mac 上确认，未连接时可点「重新搜索」";return;}
 weak.status.text=@"●  已连接  ·  Mac";weak.connected=YES;weak.notice.text=@"点击图标在 Mac 上打开应用";UIApplication.sharedApplication.idleTimerDisabled=YES;
 };
 _link.message=^(NSDictionary *d){if(weak.link==source)[weak receive:d];};
 _link.frame=^(NSData *data){if(weak.link==source&&weak.viewing){[weak receiveFrame:data];}};
 [_link start:@"MacDeck · iPad" host:NO];
}
-(void)stopPlayer{
 if(_player&&_connected&&!_carrySeq)[_link send:@{@"motionStop":@YES}];
 [_player.layer flushAndRemoveImage];[_player.layer removeFromSuperlayer];_player=nil;
 _requested=0;_gotVideo=NO;_incoming=nil;_retryAt=0;
}
-(void)qualityChanged{
 NSInteger mode=_qualityMode;
 [NSUserDefaults.standardUserDefaults setInteger:mode forKey:@"streamQuality"];
 if(_connected&&_viewing)[_link send:@{@"quality":@(mode)}];
}
-(void)beginVideo{
 _requestedIDR=NO;_player=[Player new];_player.layer.frame=_display.bounds;_player.layer.hidden=YES;
 [_display.layer addSublayer:_player.layer];
 _retryAt=0;_pingAt=_opened=_decodeStarted=NSProcessInfo.processInfo.systemUptime;
 [self requestVideo];
}
-(void)requestVideo{
 [_link send:@{@"motionStart":@YES,@"quality":@(_qualityMode),@"followDrag":@YES,@"parts":@YES}];
}
-(void)fallback{
 if(!_player)return;
 if(_qualityMode==4){
  [self stopPlayer];_qualityMode=3;[self qualityChanged];[self dismissChoices];
  _opened=NSProcessInfo.processInfo.systemUptime;_retryAt=_opened+.35;
  UILabel *message=[self text:@"原画播放失败，已切回高清" rect:CGRectMake(359,36,306,46) size:16 tint:0xf2f6ff];
  message.textAlignment=NSTextAlignmentCenter;message.backgroundColor=tone(Surface);
  message.layer.cornerRadius=14;message.clipsToBounds=YES;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{[message removeFromSuperview];});
  return;
 }
 [self stopPlayer];_opened=NSProcessInfo.processInfo.systemUptime;
 _retryAt=_opened+MIN(20,3+4*_retries);_retries++;
}
-(void)receiveStillPart:(NSData*)data{
 if(!_player||data.length<=13||data.length>8205)return;
 uint32_t fields[3];memcpy(fields,((const uint8_t*)data.bytes)+1,sizeof(fields));
 uint32_t seq=ntohl(fields[0]),pos=ntohl(fields[1]),total=ntohl(fields[2]);
 if(!total||total>3000000||pos+data.length-13>total)return;
 if(pos==0){_incoming=[NSMutableData dataWithCapacity:total];_stillSerial=seq;}
 if(!_incoming||seq!=_stillSerial||pos!=_incoming.length)return;
 [_incoming appendBytes:((const uint8_t*)data.bytes)+13 length:data.length-13];
 [_link send:@{@"stillAck":@(seq),@"offset":@(_incoming.length)}];
 if(_incoming.length==total){
  UIImage *still=[UIImage imageWithData:_incoming];_incoming=nil;
  if(still){_display.image=still;_player.layer.hidden=YES;[self landCursor];}
 }
}
-(CGRect)viewport{return deckViewport(_display.bounds,_layout);}
-(void)swapScreen{[self switchToOther:CGPointMake(.5,.5)];}
-(void)switchToOther:(CGPoint)landing{[self hideKeyboard];
 if(!_viewing||!_ready||_switching||_layout.count!=8)return;
 _passiveSwitch=NO;
 if(_dragging&&_supportsCarry){
  _carrySeq=++_inputSeq;
  // Land inside the destination so a release during capture still moves the window.
  CGRect a=deckScreen(_layout,0),b=deckScreen(_layout,4);
  if(CGRectGetMinX(b)>=CGRectGetMaxX(a))landing.x=.22;
  else if(CGRectGetMaxX(b)<=CGRectGetMinX(a))landing.x=.78;
  else landing.y=CGRectGetMidY(b)>CGRectGetMidY(a)?.22:.78;
 }else [self cancelTouch];
 [self stopPlayer];_display.image=nil;
 _landing=landing;_switching=YES;_oldToken=_targetGeneration;_landOnFrame=NO;
 _opened=NSProcessInfo.processInfo.systemUptime;
 [self closeDrawer];_arrow.hidden=YES;
 [_link send:@{@"showMain":@(!_primary),@"carry":@(_carrySeq),@"x":@(landing.x),@"y":@(landing.y),@"display":_targetDisplay,@"generation":_targetGeneration}];
}
-(void)landCursor{
 if(!_landOnFrame)return;
 _landOnFrame=NO;[self layoutScreenTab];[self refreshCursor];
 if(_passiveSwitch){_passiveSwitch=NO;return;}
 if(_carrySeq){
  _carrySeq=0;
  if(_dragging){_relativeDrag=YES;[self sendTouch:@"drag" point:_padCursor delta:CGPointZero];}
  return;
 }
 if([self canTouch])[self sendTouch:@"settle" point:_padCursor delta:CGPointZero];
}
-(void)receiveFrame:(NSData*)data{
 if(_switching||!data.length)return;
 if(((const uint8_t*)data.bytes)[0]=='S'){[self receiveStillPart:data];return;}
 if(((const uint8_t*)data.bytes)[0]=='V'){
  _incoming=nil;
  if(!_player)return;
  Player *current=_player;
  if(current.pending>=3){[self fallback];return;}
  if(!current.pending)_decodeStarted=NSProcessInfo.processInfo.systemUptime;
  BOOL busy=_gotVideo&&!current.layer.readyForMoreMediaData;
  [current play:data completion:^(BOOL ok,BOOL needKey){
   if(self.player!=current||self.switching||!self.viewing)return;
   if(needKey){
    if(!self.requestedIDR){self.requestedIDR=YES;[self requestVideo];}
    return;
   }
   self.requestedIDR=NO;
   if(!ok){[self fallback];return;}
   current.layer.hidden=NO;self.gotVideo=YES;self.retries=0;[self landCursor];
   self.decodeStarted=NSProcessInfo.processInfo.systemUptime;
   [self.link send:@{@"ack":@1,@"busy":@(busy)}];
  }];return;
 }
 UIImage *still=[UIImage imageWithData:data];
 if(still){_display.image=still;_player.layer.hidden=YES;[self landCursor];}
 _requested=0;
}
-(void)receive:(NSDictionary*)d{
 if(d[@"keyboard"]){[self keyboardReply:d];return;}
 if(d[@"followed"]&&_viewing&&!_switching){
  [self hideKeyboard];[self cancelTouch];_passiveSwitch=YES;_switching=YES;_oldToken=_targetGeneration;
  _landing=CGPointMake([d[@"x"] doubleValue],[d[@"y"] doubleValue]);
  _opened=NSProcessInfo.processInfo.systemUptime;[self stopPlayer];_display.image=nil;
 }
 if(d[@"fallback"]&&_player)[self fallback];
 NSDictionary *m=d[@"m"];
 if([m isKindOfClass:NSDictionary.class]){
 _nativeVideo=[d[@"nativeVideo"] boolValue];
 if(!_nativeVideo&&_qualityMode==4){_qualityMode=3;[self refreshChoices];}
 _qualityButton.enabled=d[@"videoLevel"]!=nil;
 _qualityButton.alpha=_qualityButton.enabled?1:.5;
 int level=[d[@"videoLevel"] intValue];
 if(level>=1&&level<=4){
  _qualityButton.accessibilityHint=[NSString stringWithFormat:@"动态 %@  ·  %d × %d  ·  目标 %.1f Mbps",_qualityChoices[level],[d[@"videoW"] intValue],[d[@"videoH"] intValue],[d[@"videoRate"] doubleValue]/1e6];
  if(_nativeVideo)_qualityButton.accessibilityHint=[_qualityButton.accessibilityHint stringByAppendingFormat:@"\n静止补帧  %d × %d  ·  %@",[d[@"captureW"] intValue],[d[@"captureH"] intValue],_player.decoderName?:@"准备解码"];
 }else _qualityButton.accessibilityHint=_qualityButton.enabled?(_player?@"视频连接中…":@"兼容画面"):@"请更新 Mac 端";
 _qualitySummary=level>=1&&level<=4?[NSString stringWithFormat:@"%d × %d   ·   %.1f Mbps   ·   %@",[d[@"videoW"] intValue],[d[@"videoH"] intValue],[d[@"videoRate"] doubleValue]/1e6,_qualityChoices[level]]:_qualityButton.accessibilityHint;
 if(_nativeVideo&&level>=1&&level<=4)_qualitySummary=[_qualitySummary stringByAppendingFormat:@"\n静态  %d × %d   ·   %@",[d[@"captureW"] intValue],[d[@"captureH"] intValue],_player.decoderName?:@"准备解码"];
 _qualityInfo.text=_qualitySummary;
 _keyboardCapable=[d[@"keyboardCapable"] boolValue];
 _keyboardButton.enabled=_keyboardCapable&&[d[@"touchOK"] boolValue]&&_inputMode!=2;
 _keyboardButton.alpha=_keyboardButton.enabled?1:.4;
 if((_keyboardToken||_keyboardProbe)&&(!_keyboardButton.enabled||![_targetDisplay isEqual:d[@"display"]]||![_targetGeneration isEqual:d[@"generation"]]))[self hideKeyboard];
 _supportsCarry=[d[@"dragSwitch"] boolValue];
 if((!_carrySeq&&(![_targetDisplay isEqual:d[@"display"]]||![_targetGeneration isEqual:d[@"generation"]]))||![d[@"touchOK"] boolValue])[self cancelTouch];
 BOOL changed=![_targetGeneration isEqual:d[@"generation"]];
 if(changed){_hideRemote=NO;[self resetZoom];}
 _layout=[d[@"layout"] isKindOfClass:NSArray.class]?d[@"layout"]:nil;
 _primary=[d[@"primary"] boolValue];
 _swapButton.enabled=_layout.count==8;
 _sourceLabel.text=_primary?@"主屏":@"副屏";
 _targetDisplay=d[@"display"];_targetGeneration=d[@"generation"];
 _cursorCapable=[d[@"cursorLayer"] boolValue];
 _fastPointer=[d[@"fastPointer"] boolValue];_touchOK=[d[@"touchOK"] boolValue];_hostLocked=[d[@"touchLocked"] boolValue];
 [self updateHint];[self refreshCursor];
 double cpu=[m[@"cpu"] doubleValue],gb=[m[@"mem"] doubleValue],total=[m[@"total"] doubleValue];
 _cpu.text=[NSString stringWithFormat:@"%.1f%%",cpu];_mem.text=[NSString stringWithFormat:@"%.1f / %.0f GB",gb,total];
 [_a add:cpu];[_b add:gb*100/MAX(1,total)];
 _network.text=[NSString stringWithFormat:@"↓  %@      ↑  %@",speedText([m[@"down"] doubleValue]),speedText([m[@"up"] doubleValue])];
 _disk.text=[NSString stringWithFormat:@"%.1f GB",[m[@"free"] doubleValue]];
 double now=NSProcessInfo.processInfo.systemUptime;
 if(!_lastReceipt||now-_lastReceipt>1.5){_lastReceipt=now;[_link send:@{@"receivedMetrics":@YES}];}
 _supportsMotion=[d[@"motion"] boolValue];_ready=[d[@"screen"] boolValue];
 if([d[@"screenNote"] isKindOfClass:NSString.class])_screenNote=d[@"screenNote"];
 [_switcher setTitle:_ready?@"进入副屏  ↗":([d[@"starting"] boolValue]?@"准备中…":@"扩展屏  ↗") forState:UIControlStateNormal];
 if(_viewing&&[d[@"changing"] boolValue]){
  if(!_switching){_oldToken=nil;_landing=CGPointMake(.5,.5);_switching=YES;_opened=now;[self stopPlayer];_display.image=nil;}
 }else if(_viewing&&_ready&&(_switching||changed)){
  if(_switching&&[_oldToken isEqual:_targetGeneration]&&now-_opened<2)return;
  CGPoint dest=_switching?_landing:CGPointMake(.5,.5);
  [self stopPlayer];_display.image=nil;_switching=NO;_landOnFrame=YES;
  CGRect v=[self viewport];_padCursor=CGPointMake(v.origin.x+v.size.width*dest.x,v.origin.y+v.size.height*dest.y);
  [self refreshCursor];[self beginVideo];
 }else if(!_ready&&_viewing){[self toggle];_notice.text=_screenNote?:@"副屏已关闭";}
 [self layoutScreenTab];
 }
 if(d[@"wait"])_requested=0;
 if([d[@"result"] isKindOfClass:NSString.class])_notice.text=d[@"result"];
 if([d[@"apps"] isKindOfClass:NSArray.class])[self showSlots:d];
 if(d[@"appList"])[_picker receive:d];
}
-(void)hidePicker{
 [_picker endEditing:YES];[_picker removeFromSuperview];_picker=nil;
}
-(void)editSlot:(NSInteger)slot action:(NSString*)action value:(NSNumber*)value{
 if(!_connected||!_launcherVersion||_savingSlots)return;
 NSMutableDictionary *edit=[@{@"editSlot":@(slot),@"launcher":_launcherVersion,action:value} mutableCopy];
 if([action isEqual:@"choice"])edit[@"appList"]=_picker.listID;
 _savingSlots=YES;[_link send:edit];
}
-(void)showPicker:(UIButton*)tile{
 if(!_connected||!_launcherVersion||_savingSlots||_picker)return;
 [self dismissChoices];
 BOOL empty=[tile viewWithTag:803]!=nil;
 _picker=[[DeckPicker alloc]initWithSlot:tile.tag name:empty?nil:tile.accessibilityLabel anchor:[tile convertRect:tile.bounds toView:_board]];
 __weak Deck *weak=self;
 _picker.action=^(NSString *action,NSNumber *value){
  Deck *owner=weak;
  if([action isEqual:@"list"]){
   [owner.link send:@{@"appList":owner.picker.listID}];return;
  }
  if(value)[owner editSlot:owner.picker.slot action:action value:value];
  [owner hidePicker];
 };
 [_board addSubview:_picker];
 if(empty)[_picker choose];
 UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,_picker.panel);
}
-(void)cancelTileDrag{
 _lifted.alpha=1;_lifted=nil;
 [_ghost removeFromSuperview];_ghost=nil;
 [_dropRing removeFromSuperview];_dropRing=nil;_tileMoved=NO;
}
-(UIButton*)slotAt:(CGPoint)point{
 for(UIButton *tile in _tiles){
  if(!tile.hidden&&CGRectContainsPoint([tile convertRect:tile.bounds toView:_board],point))return tile;
 }
 return nil;
}
-(void)tilePress:(UILongPressGestureRecognizer*)press{
 UIButton *tile=(UIButton*)press.view;
 CGPoint p=[press locationInView:_board];
 if(press.state==UIGestureRecognizerStateBegan){
  if(!_connected||_picker||_lifted||_savingSlots||!_launcherVersion)return;
  _lifted=tile;_tileStart=p;_tileMoved=NO;
  _ghost=[tile snapshotViewAfterScreenUpdates:NO];_ghost.userInteractionEnabled=NO;
  _ghost.frame=[tile convertRect:tile.bounds toView:_board];
  _ghost.layer.shadowColor=UIColor.blackColor.CGColor;_ghost.layer.shadowRadius=12;
  _ghost.layer.shadowOpacity=.45;_ghost.layer.shadowOffset=CGSizeMake(0,6);
  _ghost.transform=CGAffineTransformMakeScale(1.07,1.07);
  _dropRing=[UIView new];_dropRing.userInteractionEnabled=NO;
  _dropRing.layer.borderColor=tone(Cyan).CGColor;_dropRing.layer.borderWidth=2;
  _dropRing.layer.cornerRadius=16;_dropRing.backgroundColor=[tone(Cyan) colorWithAlphaComponent:.12];
  _dropRing.frame=[tile convertRect:tile.bounds toView:_board];
  [self showPicker:tile];_picker.userInteractionEnabled=NO;
  [_board addSubview:_dropRing];[_board addSubview:_ghost];tile.alpha=.25;
  return;
 }
 if(tile!=_lifted)return;
 if(!_tileMoved&&hypot(p.x-_tileStart.x,p.y-_tileStart.y)>10){
  _tileMoved=YES;[self hidePicker];
 }
 UIButton *target=[self slotAt:p];
 if(press.state==UIGestureRecognizerStateChanged){
  if(_tileMoved)_ghost.center=CGPointMake(p.x,p.y-22);
  _dropRing.hidden=!target;
  if(target)_dropRing.frame=[target convertRect:target.bounds toView:_board];
  return;
 }
 BOOL moved=_tileMoved;
 [self cancelTileDrag];
 if(press.state!=UIGestureRecognizerStateEnded){[self hidePicker];return;}
 if(!moved){_picker.userInteractionEnabled=YES;return;}
 if(!target||tile==target)return;
 [self editSlot:tile.tag action:@"swap" value:@(target.tag)];
 NSInteger from=tile.tag,to=target.tag;
 [_tiles exchangeObjectAtIndex:from withObjectAtIndex:to];tile.tag=to;target.tag=from;
 [UIView animateWithDuration:.16 animations:^{[self layoutTiles];}];
}
-(void)showSlots:(NSDictionary*)packet{
 [self cancelTileDrag];[self hidePicker];_savingSlots=NO;
 _launcherVersion=[packet[@"launcher"] isKindOfClass:NSString.class]?packet[@"launcher"]:nil;
 for(UIView *v in _tiles)[v removeFromSuperview];[_tiles removeAllObjects];
 _empty.hidden=[packet[@"apps"] count]>0;
 for(NSDictionary *item in packet[@"apps"]){
  NSUInteger i=_tiles.count;if(i>=10)break;
  if(![item isKindOfClass:NSDictionary.class]||![item[@"name"] isKindOfClass:NSString.class]||![item[@"icon"] isKindOfClass:NSString.class])break;
  UIButton *b=[self button:@"" rect:CGRectZero action:@selector(launch:)];
  [_board insertSubview:b belowSubview:_display];b.tag=i;b.accessibilityLabel=item[@"name"];
  if([item[@"empty"] isEqual:@YES]){
   UILabel *plus=[UILabel new];plus.tag=803;plus.text=@"+";plus.textAlignment=NSTextAlignmentCenter;
   plus.font=[UIFont systemFontOfSize:35 weight:UIFontWeightLight];plus.layer.cornerRadius=14;
   plus.clipsToBounds=YES;[b addSubview:plus];b.accessibilityHint=@"点按选择 Mac 应用";
  }else{
   UIImageView *icon=[UIImageView new];icon.tag=801;
   icon.image=[UIImage imageWithData:[[NSData alloc]initWithBase64EncodedString:item[@"icon"] options:0]];[b addSubview:icon];
   if(_launcherVersion){
    UILongPressGestureRecognizer *hold=[[UILongPressGestureRecognizer alloc]initWithTarget:self action:@selector(tilePress:)];
    hold.minimumPressDuration=.38;hold.cancelsTouchesInView=YES;[b addGestureRecognizer:hold];
    b.accessibilityHint=@"点按启动，长按编辑，拖动换位";
   }
  }
  UILabel *l=[self text:item[@"name"] rect:CGRectZero size:16 tint:0xe0eaff];l.tag=802;
  l.textAlignment=NSTextAlignmentCenter;[b addSubview:l];[_tiles addObject:b];
 }
 [self layoutTiles];
 if(_launcherVersion)_notice.text=@"轻点启动  ·  长按编辑  ·  拖动换位";
}
-(void)launch:(UIButton*)button{
 if(!_connected||_lifted||_picker||_savingSlots)return;
 if([button viewWithTag:803]){[self showPicker:button];return;}
 [_link send:_launcherVersion?@{@"launch":@(button.tag),@"launcher":_launcherVersion}:@{@"launch":@(button.tag)}];
 if(_viewing)[self closeDrawer];
}
-(void)poll{
 double t=NSProcessInfo.processInfo.systemUptime;
 if(_switching){if(t-_opened>10)[self toggle];return;}
 if(_dragging&&!_carrySeq&&t-_lastGesture>.45)[self sendTouch:@"drag" point:_lastTouch delta:CGPointZero];
 if(_viewing&&_ready&&_supportsMotion&&!_player&&_retryAt&&t>=_retryAt){[self beginVideo];return;}
 if(_viewing&&_player){
  BOOL stalled=(_player.pending||_requestedIDR)&&t-_decodeStarted>4;
  BOOL failed=_player.layer.status==AVQueuedSampleBufferRenderingStatusFailed;
  if((stalled||failed)&&!_player.forceSoftware&&![_player.decoderName isEqual:@"软件解码"]){
   [self stopPlayer];[self beginVideo];_player.forceSoftware=YES;return;
  }
  if(stalled||failed||(!_gotVideo&&t-_opened>5)){[self fallback];return;}
  if(t-_pingAt>.5){_pingAt=t;[_link send:@{@"motionPing":@YES}];}
  return;
 }
 if(_viewing&&!_display.image&&t-_opened>7){[self toggle];_notice.text=@"未收到画面，请检查 Mac 录屏权限和网络后重试";return;}
 if(_viewing&&t-_requested>1){_requested=t;[_link send:@{@"frame":@1}];}
}
-(void)updateHint{
 _inputButton.accessibilityHint=_hostLocked?@"Mac 已锁定触控":(!_touchOK?@"请在 Mac 点「触控授权」":(_inputMode==2?@"仅查看画面":(_inputMode==1?@"长按拖动 · 双指轻点右键":@"长按右键 · 双指滚动")));
 _touchHint.text=_touchOK?@"":_inputButton.accessibilityHint;
}
-(void)paintCursor{
 [UIView performWithoutAnimation:^{
  CGPoint tip=[self.display convertPoint:self.padCursor toView:self.board];
  self.arrow.center=CGPointMake(tip.x+11,tip.y+14);
  self.arrow.hidden=self.switching||self.landOnFrame||!self.localCursor||!self.drawer.hidden||!self.viewing;
 }];
}
-(void)refreshCursor{
 // Both input modes omit the recorded arrow. Only the trackpad draws its own.
 BOOL hide=_viewing&&_connected&&_cursorCapable&&_touchOK&&_inputMode!=2;
 _localCursor=hide&&_inputMode==1;
 if(_hideRemote!=hide){
  _hideRemote=hide;
  if(_connected&&_targetDisplay&&_targetGeneration)
   [_link send:@{@"localCursor":@(hide),@"display":_targetDisplay,@"generation":_targetGeneration}];
 }
 [self paintCursor];
}
-(void)followCursor{
 if(_viewZoom<=1){[self paintCursor];return;}
 CGPoint tip=[_display convertPoint:_padCursor toView:_board],center=_display.center;
 center.x+=MAX(16,MIN(1008,tip.x))-tip.x;
 center.y+=MAX(16,MIN(752,tip.y))-tip.y;
 [self setViewZoom:_viewZoom center:center];
}
-(void)advanceCursor:(CGPoint)delta final:(BOOL)final{
 // Local feedback runs for every pan update, even if no packet is due.
 CGPoint next=CGPointMake(_padCursor.x+delta.x*1.35,_padCursor.y+delta.y*1.35),landing;
 if(deckCross(_layout,[self viewport],next,&landing)){[self switchToOther:landing];return;}
 _padCursor=[self bounded:next];
 [self followCursor];
 double t=NSProcessInfo.processInfo.systemUptime;
 if(!final&&t-_lastMoveSent<.024)return;
 _lastMoveSent=t;
 [self sendTouch:final?@"settle":@"move" point:_padCursor delta:CGPointZero];
}
-(void)modeChanged{[self hideKeyboard];
 _keyboardButton.enabled=_keyboardCapable&&_touchOK&&_inputMode!=2;
 _keyboardButton.alpha=_keyboardButton.enabled?1:.4;
 [self cancelTouch];
 [NSUserDefaults.standardUserDefaults setInteger:_inputMode forKey:@"inputMode17"];
 [self updateHint];[self refreshCursor];
}
-(void)suspended:(NSNotification*)note{_pinching=NO;[self hidePicker];[self cancelTileDrag];[self hideKeyboard];[self cancelTouch];}
-(void)cancelTouch{
 _relativeDrag=NO;
 if(_carrySeq){[_link send:@{@"dropCarry":@(_carrySeq)}];_carrySeq=0;_passiveSwitch=YES;}
 else if(_dragging&&_targetDisplay&&_targetGeneration)[_link send:@{@"touch":@"cancel",@"seq":@(++_inputSeq),@"display":_targetDisplay,@"generation":_targetGeneration}];
 _dragging=NO;_panKind=0;_threeSent=NO;_scrollVelocity=CGPointZero;_finger.hidden=YES;
}
-(BOOL)canTouch{
 return !_switching&&_viewing&&_drawer.hidden&&_connected&&_ready&&(_gotVideo||_display.image)&&_touchOK&&_targetDisplay.unsignedIntValue&&_targetGeneration&&_inputMode!=2;
}
-(CGPoint)bounded:(CGPoint)p{
 CGRect v=[self viewport];
 return CGPointMake(MAX(v.origin.x,MIN(CGRectGetMaxX(v),p.x)),MAX(v.origin.y,MIN(CGRectGetMaxY(v),p.y)));
}
-(void)sendTouch:(NSString*)op point:(CGPoint)p delta:(CGPoint)delta{
 if(![self canTouch])return;
 CGRect v=[self viewport];
 if(_inputMode==0&&!CGPointEqualToPoint(p,[self bounded:p])&&![op isEqual:@"drag"]&&![op isEqual:@"up"])return;
 p=[self bounded:p];_lastTouch=p;_lastGesture=NSProcessInfo.processInfo.systemUptime;
 BOOL final=[op isEqual:@"settle"];
 if(final)op=@"move";
 CGFloat limit=[op isEqual:@"coast"]?2400:240;
 BOOL probe=_keyboardCapable&&[op isEqual:@"tap"];
 if(probe||[op isEqual:@"right"]||[op isEqual:@"down"])[self hideKeyboard];
 NSNumber *sequence=@(++_inputSeq);
 if(probe)_keyboardProbe=sequence;
 NSDictionary *event=@{@"seq":sequence,@"keyboardProbe":@(probe),@"touch":op,@"display":_targetDisplay,@"generation":_targetGeneration,
 @"x":@((p.x-v.origin.x)/v.size.width),@"y":@((p.y-v.origin.y)/v.size.height),
 @"dx":@(round(MIN(limit,MAX(-limit,delta.x)))),@"dy":@(round(MIN(limit,MAX(-limit,delta.y))))};
 if(!final&&_fastPointer&&([op isEqual:@"move"]||[op isEqual:@"drag"]))[_link sendPosition:event];
 else [_link send:event];
 if(_localCursor&&![op isEqual:@"tap"]&&![op isEqual:@"right"]){
  if(_dragging){_finger.center=[_display convertPoint:p toView:_board];_finger.hidden=NO;}
  else _finger.hidden=YES;
  return;
 }
 _finger.center=[_display convertPoint:p toView:_board];_finger.hidden=NO;
 double gesture=_lastGesture;
 __weak Deck *weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(weak.lastGesture==gesture&&!weak.dragging)weak.finger.hidden=YES;
 });
}
-(void)screenTap:(UITapGestureRecognizer*)g{
 if(!_drawer.hidden){[self closeDrawer];return;}
 if(_inputMode==2)return;
 if(!_touchOK){[self openDrawer];return;}
 CGPoint p=_inputMode==1?_padCursor:[g locationInView:_display];
 [self sendTouch:@"tap" point:p delta:CGPointZero];
}
-(void)twoTap:(DeckSecondaryTap*)g{
 if(_pinching||![self canTouch]||_dragging||g.extraContact)return;
 CGPoint p=_inputMode==1?_padCursor:(g.hasPair?g.midpoint:[g locationInView:_display]);
 [self sendTouch:@"right" point:p delta:CGPointZero];
}
-(BOOL)dragInTransit:(UIGestureRecognizer*)g{
 if(!_carrySeq)return NO;
 if(g.state==UIGestureRecognizerStateEnded||g.state==UIGestureRecognizerStateCancelled||g.state==UIGestureRecognizerStateFailed||g.numberOfTouches!=1)[self cancelTouch];
 else _holdPoint=[g locationInView:_display];
 return YES;
}
-(void)hold:(UILongPressGestureRecognizer*)g{
 if([self dragInTransit:g])return;
 if(![self canTouch]||g.state==UIGestureRecognizerStateCancelled||g.state==UIGestureRecognizerStateFailed){[self cancelTouch];return;}
 CGPoint p=[g locationInView:_display];
 if(_inputMode!=1){
  if(g.state==UIGestureRecognizerStateBegan&&g.numberOfTouches==1)[self sendTouch:@"right" point:p delta:CGPointZero];
  return;
 }
 if(g.state==UIGestureRecognizerStateBegan){
  _holdPoint=p;_dragging=YES;_panKind=0;
  [self sendTouch:@"down" point:_padCursor delta:CGPointZero];return;
 }
 if(!_dragging)return;
 BOOL end=g.state==UIGestureRecognizerStateEnded;
 if(!end&&g.numberOfTouches!=1){[self cancelTouch];return;}
 if(g.numberOfTouches==1){
  CGPoint next=CGPointMake(_padCursor.x+(p.x-_holdPoint.x)*1.35,_padCursor.y+(p.y-_holdPoint.y)*1.35),landing;
  if(!end&&_supportsCarry&&deckCross(_layout,[self viewport],next,&landing)){
   _holdPoint=p;[self switchToOther:landing];return;
  }
  _padCursor=[self bounded:next];
  _holdPoint=p;[self followCursor];
 }
 if(end){_dragging=NO;[self sendTouch:@"up" point:_padCursor delta:CGPointZero];}
 else if(NSProcessInfo.processInfo.systemUptime-_lastGesture>=.016)[self sendTouch:@"drag" point:_padCursor delta:CGPointZero];
}
-(void)threeFinger:(CGPoint)delta{
 if(_threeSent)return;
 _threeDelta=CGPointMake(_threeDelta.x+delta.x,_threeDelta.y+delta.y);
 CGFloat x=fabs(_threeDelta.x),y=fabs(_threeDelta.y);
 if(MAX(x,y)<46||MAX(x,y)<1.25*MIN(x,y))return;
 _threeSent=YES;
 NSString *op=x>y?(_threeDelta.x<0?@"nextSpace":@"previousSpace"):(_threeDelta.y<0?@"overview":@"appWindows");
 [self sendTouch:op point:_threePoint delta:CGPointZero];
}
-(void)pan:(UIPanGestureRecognizer*)g{
 if(_pinching)return;
 if([self dragInTransit:g]){[g setTranslation:CGPointZero inView:_display];return;}
 if(_switching||_landOnFrame){[g setTranslation:CGPointZero inView:_display];return;}
 if(![self canTouch]||g.state==UIGestureRecognizerStateCancelled||g.state==UIGestureRecognizerStateFailed){[self cancelTouch];return;}
 BOOL track=_inputMode==1;
 CGPoint p=[g locationInView:_display],delta=[g translationInView:_display];
 NSInteger fingers=g.numberOfTouches;
 if(_panKind>=2||fingers>=2)delta=[g translationInView:_board];
 if(g.state==UIGestureRecognizerStateBegan){
  _panKind=fingers;_threeSent=NO;_threeDelta=CGPointZero;_scrollVelocity=_scrollRemainder=CGPointZero;
  if(fingers==3)_threePoint=track?_padCursor:[self bounded:p];
  if(_panKind==1&&!track){
   if(!CGRectContainsPoint([self viewport],CGPointMake(p.x-delta.x,p.y-delta.y))){_panKind=0;return;}
   _relativeDrag=NO;_dragging=YES;[self sendTouch:@"down" point:CGPointMake(p.x-delta.x,p.y-delta.y) delta:CGPointZero];
  }
 }
 if(!track&&_dragging&&_panKind==1&&fingers<=1){
  CGPoint contact=p;
  if(_relativeDrag){
   CGPoint finger=p;
   p=fingers?CGPointMake(_padCursor.x+(p.x-_holdPoint.x),_padCursor.y+(p.y-_holdPoint.y)):_padCursor;
   _holdPoint=finger;_padCursor=[self bounded:p];
  }
  CGPoint landing,edge=p;
  CGRect v=[self viewport];
  if(p.x<=v.origin.x+4&&delta.x<0)edge.x=v.origin.x-1;
  if(p.x>=CGRectGetMaxX(v)-4&&delta.x>0)edge.x=CGRectGetMaxX(v)+1;
  if(p.y<=v.origin.y+4&&delta.y<0)edge.y=v.origin.y-1;
  if(p.y>=CGRectGetMaxY(v)-4&&delta.y>0)edge.y=CGRectGetMaxY(v)+1;
  if(deckCross(_layout,v,edge,&landing)){
   _holdPoint=contact;[self switchToOther:landing];
   if(g.state==UIGestureRecognizerStateEnded)[self cancelTouch];return;
  }
 }
 if(g.state==UIGestureRecognizerStateEnded){
  if(_dragging){_dragging=NO;[self sendTouch:@"up" point:p delta:CGPointZero];}
  if(track&&_panKind==1)[self advanceCursor:delta final:YES];
  if(_panKind==3)[self threeFinger:delta];
  if(_panKind==2&&NSProcessInfo.processInfo.systemUptime-_lastScroll<.09&&hypot(_scrollVelocity.x,_scrollVelocity.y)>170)
   [self sendTouch:@"coast" point:track?_padCursor:_lastTouch delta:_scrollVelocity];
  _panKind=0;return;
 }
 if(!_panKind)return;
 // When fingers lift one at a time, never turn a swipe into a click or pointer move.
 if(fingers<_panKind){[g setTranslation:CGPointZero inView:_display];return;}
 if(fingers>_panKind){
  if(_dragging){
   [self cancelTouch];
   if(fingers!=3)return;
  }
  _panKind=fingers;_scrollVelocity=_scrollRemainder=CGPointZero;
  if(fingers==3){_threePoint=track?_padCursor:[self bounded:p];_threeDelta=CGPointZero;_threeSent=NO;}
  [g setTranslation:CGPointZero inView:_display];return;
 }
 if(_panKind==3){
  [self threeFinger:delta];
  [g setTranslation:CGPointZero inView:_display];return;
 }
 if(track&&_panKind==1){
  [g setTranslation:CGPointZero inView:_display];[self advanceCursor:delta final:NO];return;
 }
 if(g.state==UIGestureRecognizerStateChanged&&NSProcessInfo.processInfo.systemUptime-_lastGesture<.016)return;
 [g setTranslation:CGPointZero inView:_display];
 if(_panKind==2){
  // Apply the same signed gain to the motion and its inertial tail. Keep
  // subpixel travel across updates so low sensitivity still scrolls smoothly.
  CGFloat scale=_reverseScroll?-_scrollSpeed:_scrollSpeed;
  CGPoint velocity=[g velocityInView:_board];
  _scrollVelocity=CGPointMake(velocity.x*scale,velocity.y*scale);_lastScroll=NSProcessInfo.processInfo.systemUptime;
  CGFloat dx=delta.x*scale+_scrollRemainder.x,dy=delta.y*scale+_scrollRemainder.y;
  _scrollRemainder=CGPointMake(dx-round(dx),dy-round(dy));
  [self sendTouch:@"scroll" point:track?_padCursor:p delta:CGPointMake(round(dx),round(dy))];
 }else [self sendTouch:@"drag" point:p delta:CGPointZero];
}

-(void)back:(UITapGestureRecognizer*)g{if(_viewing&&!_drawer.hidden)[self closeDrawer];}
-(void)toggle{[self hideKeyboard];
 if(!_viewing&&!_ready){
 NSString *msg=!_connected?@"请先连接 Mac":(!_screenNote.length||[_screenNote isEqual:@"扩展屏已关闭"]?@"请在 MacDeck 窗口点「开启扩展屏」。画面就绪后点「进入副屏」，点浮动按钮可打开快捷栏或返回监控。":[@"Mac 端提示 · " stringByAppendingString:_screenNote]);
 _notice.text=msg;
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"扩展屏" message:msg preferredStyle:UIAlertControllerStyleAlert];
 if(@available(iOS 13.0,*))alert.overrideUserInterfaceStyle=lightMode?UIUserInterfaceStyleLight:UIUserInterfaceStyleDark;
 [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
 [self presentViewController:alert animated:YES completion:nil];return;
 }
 [self cancelTouch];_opened=NSProcessInfo.processInfo.systemUptime;
 [self stopPlayer];
 if(_viewing&&(_primary||_switching))[_link send:@{@"showMain":@NO}];
 if(_primary||_switching)_padCursor=CGPointMake(512,384);
 _passiveSwitch=_switching=_landOnFrame=NO;
 [self resetZoom];_viewing=!_viewing;[self closeDrawer];_display.hidden=!_viewing;_display.image=nil;_requested=0;
 if(_viewing&&_supportsMotion){_retries=0;[self beginVideo];}
}
@end
static UIWindow *show(UIWindow *w){w.rootViewController=[Deck new];[w makeKeyAndVisible];return w;}
@interface Scene:UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation Scene
-(void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)sess options:(UISceneConnectionOptions*)opt API_AVAILABLE(ios(13.0)){
 self.window=show([[UIWindow alloc]initWithWindowScene:(UIWindowScene*)scene]);
 if(@available(iOS 16.0,*)){
  UIWindowSceneGeometryPreferencesIOS *landscape=[[UIWindowSceneGeometryPreferencesIOS alloc]initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscape];
  [(UIWindowScene*)scene requestGeometryUpdateWithPreferences:landscape errorHandler:nil];
 }
}
@end
@interface App:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation App
-(UIInterfaceOrientationMask)application:(UIApplication*)app supportedInterfaceOrientationsForWindow:(UIWindow*)window{return UIInterfaceOrientationMaskLandscape;}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{
 if(@available(iOS 13.0,*)){}else self.window=show([[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds]);
 return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,@"App");}}
