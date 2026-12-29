from pathlib import Path
import tempfile,shutil,subprocess as sp,time,secrets,os
base=Path.cwd()
sim=os.getenv('SIMULATOR_ID','booted')
bundle='local.guotao.macdeckmini2'
def call(*args):
 sp.run(args,check=True)
def ctl(*args):call('xcrun','simctl',args[0],sim,*args[1:])
with tempfile.TemporaryDirectory() as tmp:
 os.chdir(tmp)
 for f in ['Mac.m','DeckStyle.h','DeckPointer.h','DeckTyping.h','DeckLauncher.h','DeckPicker.h','DeckGlyphs.h','Motion.h','Player.h','Screen.h','Pad.m','Link.h','Pad.plist','Mac.plist','icon.png','build.sh','decoder-build.sh']:shutil.copy2(base/f,f)
 call('bash',str(base/'decoder-build.sh'))
 Path('build').mkdir(exist_ok=True)
 shutil.copytree(base/'build/decoder','build/decoder')
 service='deck'+secrets.token_hex(5)
 pin=secrets.randbelow(900000)+100000
 for f in ['Link.h','Mac.plist','Pad.plist']:
  p=Path(f);p.write_text(p.read_text().replace('macdeck-v1',service).replace('local.guotao.macdeck.host','local.guotao.'+service).replace('arc4random_uniform(1000000)',str(pin)))
 p=Path("Screen.h");p.write_text(p.read_text().replace("if(!latest||!s)return;","if(!latest)return;"))
 # Simulate a system decoder rejecting full-size video; verify real CPU playback.
 p=Path("Player.h")
 p.write_text(p.read_text().replace('if(self.forceSoftware||','if(CMVideoFormatDescriptionGetDimensions(_format).width==2048||self.forceSoftware||'))
 p=Path('Mac.m');s=p.read_text()
 s=s.replace('@"display":@(_screen.sourceID)','@"display":@77').replace('@"touchOK":@([self touchAllowed])','@"touchOK":@YES')
 s=s.replace('_motion=next;', '_motion=next;fprintf(stderr,"LEVEL %d %d %d\\n",level,w,h);')
 s=s.replace(' if(d[@"dropCarry"]){' ,' if(d[@"dropCarry"]){fprintf(stderr,"command dropCarry\\n");')
 s=s.replace(' if(d[@"showMain"]){' ,' if(d[@"showMain"]){_screen.generation++;[self tick];return;} if(d[@"showMain"]){')
 s=s.replace('@"layout":layout,@"primary":@(_screen.primaryID!=0)','@"layout":(_screen.generation%2?@[@0,@0,@1470,@956,@-1024,@0,@1024,@768]:@[@-1024,@0,@1024,@768,@0,@0,@1470,@956]),@"primary":@(_screen.generation%2)')
 s=s.replace(' if(d[@"touch"]){' ,' if(d[@"touch"]){if([d[@"touch"] isEqual:@"scroll"]||[d[@"touch"] isEqual:@"coast"])fprintf(stderr,"SCROLL %ld %ld\\n",(long)[d[@"dx"] integerValue],(long)[d[@"dy"] integerValue]);fprintf(stderr,"TOUCH %s %.3f %.3f\\n",[d[@"touch"] UTF8String],[d[@"x"] doubleValue],[d[@"y"] doubleValue]);return;')
 s=s.replace('Host *h=weak;',f'decision([code isEqualToString:@"{pin}"]);return;Host *h=weak;',1)
 s=s.replace('@"screen":@(_screen.jpeg.length>0)','@"screen":@YES')
 s=s.replace(' if([d[@"launch"]', ''' if(d[@"frame"]){[_link sendData:[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"fixture" ofType:@"jpg"]]];return;}
 if(d[@"launch"]){[_link send:@{@"result":@"success"}];return;}
 if([d[@"launch"]''')
 s=s.replace('if(!_screen.latestBuffer||!_screen.monitor)return;', '''_screen.captureWidth=2048;_screen.captureHeight=1536;_screen.frames=dispatch_queue_create("teststill",0);_screen.ctx=[CIContext contextWithOptions:nil];
 _screen.jpeg=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"fixture" ofType:@"jpg"]];
 _screen.frameSize=@"2048 × 1536";
 for(int i=0;i<110;i++){
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,i*NSEC_PER_SEC/24),dispatch_get_main_queue(),^{
    CVPixelBufferRef buf=NULL;
    CVPixelBufferCreate(NULL,2048,1536,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)@{(__bridge NSString*)kCVPixelBufferIOSurfacePropertiesKey:@{}},&buf);
    CVPixelBufferLockBaseAddress(buf,0);
    uint8_t *pixels=CVPixelBufferGetBaseAddress(buf);
    size_t row=CVPixelBufferGetBytesPerRow(buf);
    memset(pixels,0,row*1536);
    for(int j=0;j<1536;j++){
     memset(pixels+row*j+4*(i*15),255,4*125);
     memset(pixels+row*j+4*1880,255,4*40);
    }
    CVPixelBufferUnlockBaseAddress(buf,0);
    self.screen.latestBuffer=(__bridge id)buf;CVPixelBufferRelease(buf);
    self.screen.serial++;self.screen.changedAt=NSProcessInfo.processInfo.systemUptime;
  });
 }''').replace('if(!_online||!_screen.monitor||now>','if(!_online||now>').replace('if(!h||!h.online||!h.screen.monitor)return;', 'if(!h||!h.online)return;').replace('return i&&CGDisplayIsActive(i)','return YES;return i&&CGDisplayIsActive(i)').replace('_acks++;','_acks++;fprintf(stderr,"ACK\\n");')
 s=s.replace('if(d[@"motionStop"])','fprintf(stderr,"command %s\\n",[[d.allKeys firstObject] UTF8String]);if(d[@"motionStop"])').replace('if(_inFlight>=2','fprintf(stderr,"inflight %ld busy %d frame %ld encoded %ld jpeg %ld\\n",_inFlight,_motion.busy,_screen.serial,_encoded,_screen.jpegSerial);if(_inFlight>=2').replace('[_link sendData:_screen.jpeg];','fprintf(stderr,"still sent\\n");[_link sendData:_screen.jpeg];').replace('[_pump invalidate];','fprintf(stderr,"stop motion\\n");[_pump invalidate];')
 p.write_text(s)
 p=Path('Pad.m');s=p.read_text().replace('@interface Deck:UIViewController','''@interface GestureFixture:NSObject
@property UIGestureRecognizerState state;
@property NSUInteger numberOfTouches;
@property CGPoint point,delta,velocity,origin,center;
@property CGFloat scale;
@end
@implementation GestureFixture
-(CGPoint)locationInView:(UIView*)v{return _point;}
-(CGPoint)velocityInView:(UIView*)v{return _velocity;}
-(CGPoint)translationInView:(UIView*)v{return _delta;}
-(void)setTranslation:(CGPoint)d inView:(UIView*)v{_delta=d;}
@end
@interface Deck:UIViewController''').replace(' if(d[@"wait"])', ''' if(_ready && _tiles.count==10 && !_viewing && !_opened){
  [self toggle];NSCAssert(_drawer.hidden&&!_floating.hidden,@"collapsed");for(UIButton *tile in _tiles)NSCAssert(tile.hidden,@"tile visible");
  [self positionLauncher:CGPointMake(1050,-12)];NSCAssert(_floating.center.x==982&&_floating.center.y==42,@"bounds");
  [self positionLauncher:CGPointMake(949,629)];
  for(int k=0;k<3;k++){
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(k+1)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    [self openDrawer];
    NSCAssert(self.qualityButton.enabled,@"quality support");
    [self.qualityButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSInteger choice=k==0?1:k==1?3:4;
    for(UIButton *row in self.menuCard.subviews)if([row isKindOfClass:UIButton.class]&&row.tag==choice){
     [row sendActionsForControlEvents:UIControlEventTouchUpInside];break;
    }
    NSCAssert(self.qualityMode==choice&&!self.menuCard,@"choose quality");
    [self closeDrawer];
   });
  }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.gotVideo && self.player.layer.status==AVQueuedSampleBufferRenderingStatusRendering,@"video missing");
   NSCAssert([self canTouch]&&self.inputMode==1&&self.localCursor,@"trackpad default");
   self.inputMode=0;[self refreshCursor];
   NSCAssert(self.hideRemote&&!self.localCursor&&self.arrow.hidden,@"direct hides both arrows");
   [self sendTouch:@"tap" point:CGPointMake(512,384) delta:CGPointZero];
   self.inputMode=1;[self refreshCursor];
   NSCAssert(self.localCursor&&!self.arrow.hidden,@"trackpad cursor");
   for(int mode=0;mode<2;mode++){
    self.theme.selectedSegmentIndex=mode;[self applyTheme];
    NSCAssert(!self.arrow.opaque&&CGColorGetAlpha(self.arrow.backgroundColor.CGColor)==0,@"transparent cursor");
    uint8_t pixels[32][26][4]={0};
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(pixels,26,32,8,26*4,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    [self.arrow.layer renderInContext:context];
    NSCAssert(pixels[0][25][3]==0&&pixels[31][25][3]==0&&pixels[16][9][3]>200,@"only the arrow is opaque");
    CGContextRelease(context);CGColorSpaceRelease(space);
   }
   self.lastMoveSent=NSProcessInfo.processInfo.systemUptime;
   [self advanceCursor:CGPointMake(100,80) final:NO];
   NSCAssert(self.arrow.frame.origin.x==645&&self.arrow.frame.origin.y==490,@"tip follows without waiting for network");
   [self advanceCursor:CGPointZero final:YES];
   [self sendTouch:@"tap" point:self.padCursor delta:CGPointZero];
   GestureFixture *g=[GestureFixture new];
   g.state=UIGestureRecognizerStateBegan;g.numberOfTouches=1;g.point=CGPointMake(120,120);
   [self hold:(id)g];NSCAssert(self.dragging,@"press starts drag");
   g.state=UIGestureRecognizerStateChanged;g.point=CGPointMake(160,120);
   [self hold:(id)g];NSCAssert(self.padCursor.x==701,@"relative window drag");
   g.state=UIGestureRecognizerStateEnded;g.numberOfTouches=0;[self hold:(id)g];
   NSCAssert(!self.dragging,@"released");
   DeckSecondaryTap *secondary=nil;
   for(UIGestureRecognizer *recognizer in self.display.gestureRecognizers)
    if([recognizer isKindOfClass:DeckSecondaryTap.class])secondary=(DeckSecondaryTap*)recognizer;
   NSCAssert(secondary.numberOfTouchesRequired==2,@"two-finger tap registered");
   GestureFixture *other=[GestureFixture new];other.point=CGPointMake(352,264);
   [secondary recordContacts:(id)[NSSet setWithObjects:g,other,nil]];
   [self twoTap:secondary]; // trackpad uses the arrow
   self.inputMode=0;[self refreshCursor];
   other.point=CGPointMake(600,400);
   [secondary recordContacts:(id)[NSSet setWithObject:other]];
   [self twoTap:secondary]; // direct uses the original midpoint
   [secondary recordContacts:(id)[NSSet setWithObjects:other,g,[GestureFixture new],nil]];
   [self twoTap:secondary]; // a third contact must suppress the context menu
   self.inputMode=1;[self refreshCursor];
   NSCAssert(self.scrollSpeed==.5&&self.reverseScroll,@"reverse half-speed default");
   g.state=UIGestureRecognizerStateBegan;g.numberOfTouches=2;g.delta=CGPointMake(0,-20);[self pan:(id)g];
   g.state=UIGestureRecognizerStateEnded;g.numberOfTouches=0;[self pan:(id)g];
   for(int mode=1;mode>=0;mode--){
    self.inputMode=mode;[self refreshCursor];
    self.scrollSpeed=2;self.reverseScroll=YES;
    g.velocity=CGPointMake(100,-200);
    g.state=UIGestureRecognizerStateBegan;g.numberOfTouches=2;g.delta=CGPointMake(5,-12);[self pan:(id)g];
    g.state=UIGestureRecognizerStateEnded;g.numberOfTouches=0;[self pan:(id)g];
    g.velocity=CGPointZero;
    for(NSValue *d in @[[NSValue valueWithCGPoint:CGPointMake(0,-55)],[NSValue valueWithCGPoint:CGPointMake(0,55)],[NSValue valueWithCGPoint:CGPointMake(-55,0)],[NSValue valueWithCGPoint:CGPointMake(55,0)]]){
    g.state=UIGestureRecognizerStateBegan;g.numberOfTouches=3;g.delta=d.CGPointValue;[self pan:(id)g];
    g.state=UIGestureRecognizerStateChanged;g.delta=d.CGPointValue;[self pan:(id)g];
    g.numberOfTouches=2;[self pan:(id)g];
    g.numberOfTouches=1;[self pan:(id)g];
    g.state=UIGestureRecognizerStateEnded;g.numberOfTouches=0;[self pan:(id)g];
    [self screenTap:(id)g];
   }
   }
   self.scrollSpeed=.25;self.reverseScroll=NO;
   for(int j=0;j<4;j++){
    self.lastGesture=0;
    g.state=j?UIGestureRecognizerStateChanged:UIGestureRecognizerStateBegan;
    g.numberOfTouches=2;g.delta=CGPointMake(0,1);[self pan:(id)g];
   }
   g.state=UIGestureRecognizerStateEnded;g.numberOfTouches=0;[self pan:(id)g];
   NSCAssert(deckPinchIntent(14,3)==1&&deckPinchIntent(-15,2)==1,@"pinch direction");
   NSCAssert(deckPinchIntent(3,15)==-1&&deckPinchIntent(4,4)==0,@"scroll or tap");
   GestureFixture *zoom=[GestureFixture new];
   zoom.origin=zoom.center=CGPointMake(256,192);
   for(int mode=0;mode<=1;mode++){
    self.inputMode=mode;[self refreshCursor];
    self.localZoom=NO;
    zoom.state=UIGestureRecognizerStateBegan;zoom.scale=1.02;[self pinch:(id)zoom];
    zoom.state=UIGestureRecognizerStateChanged;zoom.scale=1.3;[self pinch:(id)zoom];
    self.lastZoomStep=0;zoom.scale=1.29;[self pinch:(id)zoom];
    zoom.scale=.9;[self pinch:(id)zoom];
    zoom.state=UIGestureRecognizerStateEnded;[self pinch:(id)zoom];
    NSCAssert(!self.pinching&&self.viewZoom==1,@"remote zoom only");
    self.localZoom=YES;
    zoom.state=UIGestureRecognizerStateBegan;zoom.scale=2;[self pinch:(id)zoom];
    CGPoint anchor=[self.display convertPoint:zoom.origin fromView:self.board];
    CGPoint point=[self.display convertPoint:CGPointMake(512,384) fromView:self.board];
    NSCAssert(self.viewZoom==2&&!self.zoomBadge.hidden&&hypot(anchor.x-256,anchor.y-192)<.01,@"pinch anchor");
    NSCAssert(hypot(point.x-384,point.y-288)<.01,@"inverse mapping");
    if(mode==1){
     CGPoint tip=[self.display convertPoint:self.padCursor toView:self.board];
     NSCAssert(hypot(tip.x-self.arrow.frame.origin.x-2,tip.y-self.arrow.frame.origin.y-2)<.01,@"zoomed arrow");
    }
    zoom.state=UIGestureRecognizerStateChanged;zoom.scale=8;[self pinch:(id)zoom];
    NSCAssert(self.viewZoom==4,@"maximum");
    zoom.state=UIGestureRecognizerStateEnded;[self pinch:(id)zoom];
    zoom.delta=CGPointMake(3000,-3000);[self moveZoom:(id)zoom];
    NSCAssert(CGRectContainsRect(self.display.frame,self.board.bounds),@"bounded pan");
    [self.zoomBadge sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(self.viewZoom==1&&CGAffineTransformIsIdentity(self.display.transform)&&self.zoomBadge.hidden,@"restore");
   }
   self.localZoom=NO;
   self.scrollSpeed=1;
   self.inputMode=2;
   zoom.state=UIGestureRecognizerStateBegan;[self pinch:(id)zoom];NSCAssert(!self.pinching,@"lock prevents zoom hotkeys");[self refreshCursor];
   NSCAssert(!self.hideRemote&&self.arrow.hidden,@"view only restores captured cursor");
   [self sendTouch:@"right" point:CGPointMake(512,384) delta:CGPointZero];
   self.inputMode=0;[self refreshCursor];
   NSCAssert(self.hideRemote&&self.arrow.hidden,@"return to direct");
   [self.floating sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(![self canTouch],@"drawer blocks direct touch");
   NSCAssert(self.swapButton.hidden && !self.drawer.hidden && self.floating.hidden,@"expand");for(UIButton *tile in self.tiles)NSCAssert(!tile.hidden && tile.superview==self.drawer,@"missing tile");
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   [self.inputButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.menuCard && ![self canTouch],@"input popup");
   self.zoomChoice.selectedSegmentIndex=1;[self.zoomChoice sendActionsForControlEvents:UIControlEventValueChanged];
   NSCAssert(self.localZoom&&[NSUserDefaults.standardUserDefaults boolForKey:@"localPinchZoom"],@"local zoom saved");
   self.speedSlider.value=1.5;[self.speedSlider sendActionsForControlEvents:UIControlEventValueChanged];
   self.reverseSwitch.on=NO;[self.reverseSwitch sendActionsForControlEvents:UIControlEventValueChanged];
   NSDictionary *saved=[NSUserDefaults.standardUserDefaults dictionaryForKey:@"scrollOptions"];
   NSCAssert([saved[@"speed"] doubleValue]==1.5&&[saved[@"reverse"] isEqual:@NO],@"saved scroll options");
   for(UIButton *row in self.menuCard.subviews)if([row isKindOfClass:UIButton.class]&&row.tag==1){
    [row sendActionsForControlEvents:UIControlEventTouchUpInside];break;
   }
   NSCAssert(self.inputMode==1&&!self.menuCard,@"input option");
   [self.inputButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.zoomChoice.selectedSegmentIndex==1,@"zoom choice");
   self.zoomChoice.selectedSegmentIndex=0;[self.zoomChoice sendActionsForControlEvents:UIControlEventValueChanged];
   NSCAssert(!self.localZoom,@"app zoom");
   NSCAssert(self.speedSlider.value==1.5&&!self.reverseSwitch.on,@"reopen options");
   [(UIButton*)[self.menuCard viewWithTag:620] sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.scrollSpeed==.5&&self.reverseScroll,@"reset scroll options");
   for(UIButton *row in self.menuCard.subviews)if([row isKindOfClass:UIButton.class]&&row.tag==0){
    [row sendActionsForControlEvents:UIControlEventTouchUpInside];break;
   }
   NSCAssert(self.inputMode==0&&!self.menuCard,@"direct restored");
   [self.qualityButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.menuCard && self.qualityInfo.text.length && ![self canTouch],@"quality popup");
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   [self.menuBackdrop sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(!self.menuCard&&!self.drawer.hidden,@"outside dismisses only popup");
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,9*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.display.image && self.player.layer.hidden,@"still missing");[self.tiles[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.viewing && self.drawer.hidden && !self.floating.hidden,@"launch collapse");for(UIButton *tile in self.tiles)NSCAssert(tile.hidden,@"visible on collapse");
   [self openDrawer];[self back:nil];NSCAssert(self.drawer.hidden && self.viewing,@"tap outside");
   NSCAssert(!self.swapButton.hidden && CGRectGetMaxX(self.swapButton.frame)==1024,@"right edge");
   [self positionLauncher:CGPointMake(982,384)];
   NSCAssert(!CGRectIntersectsRect(self.swapButton.frame,self.floating.frame),@"no overlap");
   [self positionLauncher:CGPointMake(949,629)];
   [self.swapButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.switching && ![self canTouch],@"switch guard");
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,11*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(!self.swapButton.hidden && self.swapButton.frame.origin.x==0 && self.primary && [self canTouch],@"main");
   [self sendTouch:@"tap" point:CGPointMake(512,5) delta:CGPointZero];
   [self sendTouch:@"tap" point:CGPointMake(512,384) delta:CGPointZero];
   self.inputMode=1;[self refreshCursor];
   [self advanceCursor:CGPointMake(-420,0) final:YES];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,13*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(!self.primary && [self canTouch],@"return across edge");
   GestureFixture *h=[GestureFixture new];h.numberOfTouches=1;h.point=CGPointMake(400,300);
   h.state=UIGestureRecognizerStateBegan;[self hold:(id)h];
   h.point=CGPointMake(460,300);h.state=UIGestureRecognizerStateChanged;[self hold:(id)h];
   NSCAssert(self.switching && self.dragging && self.carrySeq,@"trackpad handoff");
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    NSCAssert(self.primary && self.dragging && [self canTouch],@"still held on main");
    h.point=CGPointMake(500,300);[self hold:(id)h];
    h.numberOfTouches=0;h.state=UIGestureRecognizerStateEnded;[self hold:(id)h];
    NSCAssert(!self.dragging && self.padCursor.x>270,@"move then release");
    self.inputMode=0;[self refreshCursor];
    h.numberOfTouches=1;h.state=UIGestureRecognizerStateBegan;
    h.point=CGPointMake(2,300);h.delta=CGPointMake(-45,0);[self pan:(id)h];
    NSCAssert(self.switching && self.dragging && self.carrySeq,@"direct handoff");
    h.numberOfTouches=0;h.state=UIGestureRecognizerStateEnded;[self pan:(id)h];
    NSCAssert(!self.dragging && !self.carrySeq,@"release during transition");
   });
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,17*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(!self.primary && [self canTouch],@"back on secondary");
   NSCAssert(self.qualityMode==4 && [self.player.decoderName isEqual:@"软件解码"],@"native CPU playback");
   [self fallback];NSCAssert(self.qualityMode==3&&self.retryAt,@"native fallback");
   self.qualityMode=0;[self qualityChanged];
   [self openDrawer];[self.returnButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(!self.viewing && self.drawer.hidden && self.floating.hidden,@"return");
   self.notice.text=@"PASS";
  });
 }
 if(d[@"wait"])''')
 p.write_text(s)
 os.environ['MAC_SIGN']='-';call('bash','build.sh')
 host=Path('build/MacDeck.app')
 call('sips','-s','format','jpeg','-z','768','1024','icon.png','--out',str(host/'Contents/Resources/fixture.jpg'))
 call('codesign','-f','-s','-',str(host))
 proc=sp.Popen([str(host/'Contents/MacOS/MacDeck')],stderr=open(base/"build/test-encoder.log","w"))
 try:
  ctl('install','build/sim/MacDeck.app')
  ctl('launch',bundle,'-lightMode','NO','-inputMode','0','-streamQuality','0','-inputMode17','1')
  for delay,name in [(3,"Video"),(4,"Still"),(13,"Completed")]:
   time.sleep(delay)
   ctl('io','screenshot','shot.png')
   call('sips','-r','-90','-Z','690','shot.png','--out',str(base/'build'/f'{name}.png'))
 finally:
  proc.terminate();proc.wait()
  ctl('terminate',bundle)
  ctl('install',str(base/'build/sim/MacDeck.app'))
 events=[line for line in (base/'build/test-encoder.log').read_text().splitlines() if line.startswith('TOUCH ')]
 assert events[:3]==['TOUCH tap 0.500 0.500','TOUCH move 0.632 0.641','TOUCH tap 0.632 0.641'],events
 i=events.index("TOUCH move 0.988 0.622")+1
 assert [x.split()[1] for x in events[i:] if not x.startswith("TOUCH drag ")]==["down","up","down"],events
 assert "command dropCarry" in (base/"build/test-encoder.log").read_text()
 events=events[:i]
 actions=[line.split()[1] for line in events[3:-3] if not line.startswith('TOUCH drag ')]
 swipes=['overview','tap','appWindows','tap','nextSpace','tap','previousSpace','tap']
 assert actions==['down','up','right','right','scroll']+(['scroll','coast']+swipes)*2+['scroll']*4+['zoomIn','zoomOut']*2,events
 assert [e for e in events if e.startswith('TOUCH right')]==['TOUCH right 0.685 0.641','TOUCH right 0.250 0.250'],events
 assert 'TOUCH overview 0.156 0.156' in events,events
 assert [e for e in events if e.startswith('TOUCH zoomIn')]==['TOUCH zoomIn 0.250 0.250','TOUCH zoomIn 0.685 0.641'],events
 scroll=[line for line in (base/'build/test-encoder.log').read_text().splitlines() if line.startswith('SCROLL ')]
 assert scroll[:5]==['SCROLL 0 10']+['SCROLL -10 24','SCROLL -200 400']*2,scroll
 assert sum(int(line.split()[-1]) for line in scroll[5:])==1,scroll
 assert events[-3:]==['TOUCH move 0.500 0.500','TOUCH tap 0.500 0.500','TOUCH move 0.988 0.622'],events

 log=(base/'build/test-encoder.log').read_text()
 levels=[line for line in log.splitlines() if line.startswith("LEVEL ")]
 assert levels[:4]==["LEVEL 2 1280 960","LEVEL 1 960 720","LEVEL 3 1600 1200","LEVEL 4 2048 1536"],levels
 print("PASS app/local pinch zoom, pan, reset, coordinates, quality, playback, still, both three-finger modes, two-finger context menu, reverse half-speed, sensitivity, inertia and settings",levels[:4])
