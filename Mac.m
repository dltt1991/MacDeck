#import <Cocoa/Cocoa.h>
#import <mach/mach.h>
#import <ifaddrs.h>
#import <net/if.h>
#import "Link.h"
#import "Screen.h"
#import "Motion.h"
#import "DeckStyle.h"
#import "DeckPointer.h"
#import "DeckTyping.h"

@interface History:NSView
@property NSMutableArray *values;
@property DeckTone series;
@end
@implementation History
-(BOOL)isFlipped{return YES;}
-(void)add:(double)x{
 if(!_values)_values=[NSMutableArray array];
 [_values addObject:@(x)];if(_values.count>60)[_values removeObjectAtIndex:0];
 self.needsDisplay=YES;
}
-(void)drawRect:(NSRect)rect{
 drawHistory(NSGraphicsContext.currentContext.CGContext,self.bounds.size,_values,_series);
}
@end

@interface DeckButton:NSButton
@property BOOL primary;
@end
@implementation DeckButton
-(void)drawRect:(NSRect)rect{
 NSColor *fill=tone(_primary?Accent:Control);
 if(self.highlighted)fill=[fill blendedColorWithFraction:.18 ofColor:tone(Ink)];
 [fill setFill];[[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:10 yRadius:10] fill];
 NSColor *ink=tone(_primary?OnAccent:Ink);
 NSDictionary *attrs=@{NSForegroundColorAttributeName:self.enabled?ink:tone(Muted),NSFontAttributeName:[NSFont systemFontOfSize:14 weight:NSFontWeightSemibold]};
 NSSize size=[self.title sizeWithAttributes:attrs];
 [self.title drawAtPoint:NSMakePoint((NSWidth(self.bounds)-size.width)/2,(NSHeight(self.bounds)-size.height)/2) withAttributes:attrs];
}
@end

static NSDictionary *metrics(void){
 static natural_t last[CPU_STATE_MAX];static double prevIn,prevOut,prevTime;
 host_cpu_load_info_data_t cpu={0};mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
 host_t h=mach_host_self();
 host_statistics(h,HOST_CPU_LOAD_INFO,(host_info_t)&cpu,&n);
 double all=0,busy=0;
 for(int i=0;i<CPU_STATE_MAX;i++){natural_t d=cpu.cpu_ticks[i]-last[i];last[i]=cpu.cpu_ticks[i];all+=d;if(i!=CPU_STATE_IDLE)busy+=d;}
 vm_statistics64_data_t vm={0};n=HOST_VM_INFO64_COUNT;
 host_statistics64(h,HOST_VM_INFO64,(host_info64_t)&vm,&n);
 mach_port_deallocate(mach_task_self(),h);
 double mem=(vm.internal_page_count-vm.purgeable_count+vm.wire_count+vm.compressor_page_count)*(double)vm_page_size;
 double total=NSProcessInfo.processInfo.physicalMemory;
 struct ifaddrs *list=NULL;double in=0,out=0;
 if(getifaddrs(&list)==0){
  for(struct ifaddrs *p=list;p;p=p->ifa_next)if(p->ifa_addr&&p->ifa_addr->sa_family==AF_LINK&&p->ifa_data&&!strncmp(p->ifa_name,"en",2)){
   struct if_data *x=p->ifa_data;in+=x->ifi_ibytes;out+=x->ifi_obytes;
  }
  freeifaddrs(list);
 }
 double now=NSProcessInfo.processInfo.systemUptime,dt=MAX(.01,now-prevTime);
 double down=prevTime?MAX(0,in-prevIn)/dt:0,up=prevTime?MAX(0,out-prevOut)/dt:0;
 prevTime=now;prevIn=in;prevOut=out;
 NSDictionary *fs=[NSFileManager.defaultManager attributesOfFileSystemForPath:NSHomeDirectory() error:nil];
 return @{@"cpu":@(busy*100/MAX(1,all)),@"mem":@(mem/1073741824),@"total":@(total/1073741824),@"free":@([fs[NSFileSystemFreeSize] doubleValue]/1e9),@"down":@(down/1024),@"up":@(up/1024)};
}
@interface Host:NSObject<NSApplicationDelegate>
@property NSWindow *window;
@property NSButton *allowPair,*denyPair;
@property(copy) void (^decision)(BOOL);
@property NSTimer *pairTimer;
@property NSTextField *state,*detail,*stats,*cpu,*ram,*disk,*net;
@property History *cpuChart,*ramChart;
@property Link *link;
@property Screen *screen;
@property BOOL followDrag,physicalDown,dragFromHere;
@property NSUInteger carrySeq;
@property NSMutableArray<NSURL*> *apps;
@property NSButton *toggle;
@property BOOL online,touchLocked,confirmed;
@property BOOL segmented;
@property NSUInteger partOffset,partAck,partSerial,moveSeq;
@property double lastInput,lastFallback,lastPosition;
@property NSData *stillParts;
@property BOOL askedForTouch;
@property DeckPointer *pointer;
@property dispatch_queue_t typingQueue;
@property NSUInteger focusEpoch;
@property NSNumber *typingToken;
@property pid_t typingPID;
@property id typingField;
@property CGWindowID typingWindow;
@property DeckButton *touchAccess;
@property double connectedAt,lastReceipt;
@property NSButton *permission;
@property DeckButton *day,*night;
@property BOOL authorized,checking;
@property BOOL sentFrame;
@property NSPopUpButton *resolution;
@property NSData *lastFrame;
@property double lastSend;
@property Motion *motion;
@property DeckQuality adaptive;
@property int quality,currentLevel,videoWidth,videoHeight;
@property double sentFirst,sentSecond,lastEncodedAt;
@property NSUInteger transferID;
@property NSUInteger encoded,stillRequested,stillSent;
@property NSInteger inFlight,acks;
@property double activeUntil,reportTime,lastAck;
@property NSTimer *pump;
@property id motionActivity;
@end
@implementation Host
-(NSTextField*)label:(NSString*)s frame:(NSRect)frame size:(CGFloat)size color:(DeckTone)key{
 NSTextField *l=[NSTextField labelWithString:s];l.frame=frame;l.tag=key;
 l.font=[NSFont systemFontOfSize:size weight:NSFontWeightMedium];l.textColor=tone(key);
 [_window.contentView addSubview:l];return l;
}
-(void)panel:(NSRect)frame{
 NSBox *box=[[NSBox alloc]initWithFrame:frame];box.boxType=NSBoxCustom;
 box.titlePosition=NSNoTitle;box.borderWidth=1;box.cornerRadius=15;
 [_window.contentView addSubview:box];
}
-(DeckButton*)button:(NSString*)s frame:(NSRect)frame action:(SEL)a primary:(BOOL)primary{
 DeckButton *b=[[DeckButton alloc]initWithFrame:frame];b.title=s;b.target=self;b.action=a;
 b.bordered=NO;b.primary=primary;b.focusRingType=NSFocusRingTypeExterior;
 [_window.contentView addSubview:b];return b;
}
-(void)applicationDidFinishLaunching:(NSNotification*)notification{
 for(NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier]){
 if(app.processIdentifier!=NSProcessInfo.processInfo.processIdentifier && app.processIdentifier<NSProcessInfo.processInfo.processIdentifier){[app activateWithOptions:NSApplicationActivateIgnoringOtherApps];[NSApp terminate:nil];return;}
 }
 _window=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,600,616) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
 _window.title=@"MacDeck  1.10.2";_window.titleVisibility=NSWindowTitleHidden;_window.titlebarAppearsTransparent=YES;
 [_window center];[_window makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
 NSImageView *mark=[[NSImageView alloc]initWithFrame:NSMakeRect(24,558,42,42)];
 mark.image=NSApp.applicationIconImage;mark.imageScaling=NSImageScaleProportionallyUpOrDown;
 mark.wantsLayer=YES;mark.layer.cornerRadius=11;mark.layer.masksToBounds=YES;[_window.contentView addSubview:mark];
 [self label:@"MacDeck" frame:NSMakeRect(78,559,140,37) size:27 color:Ink].font=[NSFont boldSystemFontOfSize:27];
 [self label:@"局域网控制台" frame:NSMakeRect(216,566,140,21) size:14 color:Muted];
 lightMode=[NSUserDefaults.standardUserDefaults boolForKey:@"light"];
 _day=[self button:@"亮色" frame:NSMakeRect(438,562,66,34) action:@selector(selectTheme:) primary:lightMode];
 _night=[self button:@"暗色" frame:NSMakeRect(510,562,66,34) action:@selector(selectTheme:) primary:!lightMode];
 [self panel:NSMakeRect(24,464,552,77)];
 _state=[self label:@"等待 iPad 连接" frame:NSMakeRect(42,504,518,24) size:16 color:Cyan];
 _stats=[self label:@"在同一局域网打开 iPad 上的 MacDeck，核对配对码后允许连接。" frame:NSMakeRect(42,476,518,21) size:13 color:Muted];
 for(int i=0;i<2;i++){
  CGFloat x=24+i*282;
  [self panel:NSMakeRect(x,286,270,164)];
  [self label:i?@"内存  /  RAM":@"处理器  /  CPU" frame:NSMakeRect(x+16,414,140,21) size:13 color:Muted];
  [self label:@"最近 60 秒" frame:NSMakeRect(x+162,414,92,21) size:12 color:Muted].alignment=NSTextAlignmentRight;
  NSTextField *v=[self label:@"—" frame:NSMakeRect(x+16,369,244,43) size:30 color:i?Iris:Cyan];
  v.font=[NSFont monospacedDigitSystemFontOfSize:30 weight:NSFontWeightSemibold];
  History *graph=[[History alloc]initWithFrame:NSMakeRect(x+12,297,246,69)];
  graph.series=i?Iris:Cyan;[_window.contentView addSubview:graph];
  if(i){_ram=v;_ramChart=graph;}else{_cpu=v;_cpuChart=graph;}
 }
 [self panel:NSMakeRect(24,215,325,57)];
 [self panel:NSMakeRect(361,215,215,57)];
 [self label:@"网络速率" frame:NSMakeRect(40,231,65,22) size:13 color:Muted];
 [self label:@"可用磁盘" frame:NSMakeRect(377,231,65,22) size:13 color:Muted];
 _net=[self label:@"—" frame:NSMakeRect(107,231,226,22) size:14 color:Ink];
 _disk=[self label:@"—" frame:NSMakeRect(443,231,117,22) size:14 color:Ink];
 _net.alignment=_disk.alignment=NSTextAlignmentRight;
 [self panel:NSMakeRect(24,80,552,121)];
 _detail=[self label:@"扩展屏已关闭" frame:NSMakeRect(41,85,260,44) size:13 color:Muted];
 _detail.maximumNumberOfLines=3;_detail.lineBreakMode=NSLineBreakByWordWrapping;
 _permission=[self button:@"录屏授权" frame:NSMakeRect(312,102,116,34) action:@selector(authorize) primary:NO];
 _pointer=[DeckPointer new];_touchLocked=[NSUserDefaults.standardUserDefaults boolForKey:@"touchLocked"];
 _touchAccess=[self button:@"触控授权" frame:NSMakeRect(436,102,121,34) action:@selector(toggleTouch) primary:NO];
 _touchAccess.toolTip=@"允许已配对的 iPad 操作主屏和副屏上的鼠标。可随时锁定触控。";
 [self label:@"副屏模式" frame:NSMakeRect(41,158,94,24) size:15 color:Ink];
 _resolution=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(134,154,425,32) pullsDown:NO];
 [_resolution addItemsWithTitles:@[@"高清  ·  2048 × 1536  ·  Retina 原字号",@"更多空间  ·  2048 × 1536  ·  小字号",@"省流量  ·  1024 × 768"]];
 [_resolution selectItemAtIndex:MIN(2,MAX(0,[NSUserDefaults.standardUserDefaults integerForKey:@"resolution"]))];
 _resolution.target=self;_resolution.action=@selector(resolutionChanged);
 _resolution.toolTip=@"更改模式会重建虚拟显示器，可能需要在 iPad 重新进入副屏。";
 [_window.contentView addSubview:_resolution];
 [self refreshAccess];
 _toggle=[self button:@"开启扩展屏" frame:NSMakeRect(24,22,246,43) action:@selector(toggleDisplay) primary:YES];
 [self button:@"断开连接" frame:NSMakeRect(282,22,166,43) action:@selector(disconnect) primary:NO];
 [self button:@"退出" frame:NSMakeRect(460,22,116,43) action:@selector(quit) primary:NO];
 _apps=[NSMutableArray array];
 for(NSString *path in @[@"/System/Library/CoreServices/Finder.app",@"/System/Applications/Utilities/Terminal.app",@"/Applications/Visual Studio Code.app",@"/Applications/Google Chrome.app",@"/Applications/WeChat.app",@"/Applications/ChatGPT.app",@"/Applications/Xcode.app",@"/System/Applications/Utilities/Activity Monitor.app",@"/Applications/Termius.app",@"/Applications/Obsidian.app"]){
 if([NSFileManager.defaultManager fileExistsAtPath:path])[_apps addObject:[NSURL fileURLWithPath:path]];
 }
 _typingQueue=dispatch_queue_create("deck.focus",DISPATCH_QUEUE_SERIAL);_screen=[Screen new];_link=[Link new];__weak Host *weak=self;
 _screen.note=^(NSString *s){if(!weak.screen.monitor)[weak.pointer reset];weak.detail.stringValue=s;if(weak.screen.jpeg&&weak.online)[weak tick];weak.toggle.title=weak.screen.monitor?@"关闭扩展屏":@"开启扩展屏";};
 _denyPair=[self button:@"拒绝" frame:NSMakeRect(342,484,84,38) action:@selector(denyRequest) primary:NO];
 _allowPair=[self button:@"允许连接" frame:NSMakeRect(436,484,122,38) action:@selector(allowRequest) primary:YES];
 _denyPair.hidden=_allowPair.hidden=YES;
 [self changeTheme];
 _link.approve=^(NSString *name,NSString *code,void(^decision)(BOOL)){
  Host *h=weak;
  if(!h){decision(NO);return;}
  [h denyRequest];
  h.decision=decision;
  void (^activeDecision)(BOOL)=h.decision;
  h.stats.stringValue=@"允许共享屏幕、触控、键盘输入和启动应用";h.allowPair.hidden=h.denyPair.hidden=NO;
  h.state.stringValue=[NSString stringWithFormat:@"核对 iPad 配对码    %@",code];
  NSWindow *w=h.window;
  if(w.miniaturized)[w deminiaturize:nil];
  for(NSScreen *screen in NSScreen.screens){
   if([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]!=CGMainDisplayID())continue;
   NSRect r=screen.visibleFrame;
   if(!NSContainsRect(r,w.frame))[w setFrameOrigin:NSMakePoint(NSMidX(r)-NSWidth(w.frame)/2,NSMidY(r)-NSHeight(w.frame)/2)];
   break;
  }
  [NSApp activateIgnoringOtherApps:YES];[w makeKeyAndOrderFront:nil];
  h.allowPair.enabled=NO;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,650*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   if(weak.decision==activeDecision)weak.allowPair.enabled=YES;
  });
  h.pairTimer=[NSTimer scheduledTimerWithTimeInterval:60 repeats:NO block:^(NSTimer *timer){
   [weak finishPair:NO message:@"配对超时 · 请在 iPad 点「重新搜索」"];
  }];
 };
 _link.status=^(NSString *s,BOOL on){[weak endTyping];[weak.screen useLocalCursor:NO];weak.online=on;weak.quality=0;weak.adaptive=(DeckQuality){0};weak.moveSeq=0;weak.segmented=NO;weak.confirmed=NO;weak.connectedAt=NSProcessInfo.processInfo.systemUptime;if(!weak.decision){weak.state.stringValue=on?@"●  已连接  ·  iPad":s;weak.stats.stringValue=on?@"正在同步监控数据…":@"请在 iPad 上点「重新搜索」以连接。";}if(on){[weak tick];[weak sendApps];}else [weak stop];};
 _link.message=^(NSDictionary *d){[weak receive:d];};
 [_link start:@"MacDeck · Mac" host:YES];
 [self tick];[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}
-(void)finishPair:(BOOL)allow message:(NSString*)message{
 void (^reply)(BOOL)=_decision;
 if(!reply)return;
 _decision=nil;[_pairTimer invalidate];_pairTimer=nil;
 _stats.stringValue=allow?@"正在建立加密连接…":@"请在 iPad 上点「重新搜索」以连接。";_allowPair.hidden=_denyPair.hidden=YES;
 _state.stringValue=message;
 reply(allow);
}
-(void)denyRequest{[self finishPair:NO message:@"已拒绝 · 请在 iPad 点「重新搜索」"];}
-(void)allowRequest{
 if(!_decision||!_allowPair.enabled)return;
 [_pointer reset];[self stopMotion];_lastFrame=nil;_online=NO;
 [self finishPair:YES message:@"正在连接 iPad…"];
}
-(void)selectTheme:(NSButton*)sender{
 lightMode=sender==_day;[self changeTheme];
}
-(void)changeTheme{
 BOOL light=lightMode;
 _day.primary=light;_night.primary=!light;
 _day.state=light?NSControlStateValueOn:NSControlStateValueOff;
 _night.state=light?NSControlStateValueOff:NSControlStateValueOn;
 _window.backgroundColor=tone(Canvas);
 _window.contentView.wantsLayer=YES;
 _window.contentView.layer.backgroundColor=tone(Canvas).CGColor;
 for(NSView *view in _window.contentView.subviews){
  if([view isKindOfClass:NSBox.class]){NSBox *box=(NSBox*)view;box.fillColor=tone(Surface);box.borderColor=tone(Edge);}
  if([view isKindOfClass:NSTextField.class]){NSTextField *f=(NSTextField*)view;f.textColor=tone((DeckTone)f.tag);}
  view.needsDisplay=YES;
 }
 NSApp.appearance=[NSAppearance appearanceNamed:light?NSAppearanceNameAqua:NSAppearanceNameDarkAqua];
 [NSUserDefaults.standardUserDefaults setBool:light forKey:@"light"];
}
-(BOOL)touchAllowed{
 return !_touchLocked&&CGPreflightPostEventAccess();
}
-(void)toggleTouch{
 if(!CGPreflightPostEventAccess()){
  // Keep the system consent panel in front. Navigate to Settings only on a separate click.
  if(!_askedForTouch){
   _askedForTouch=YES;
   [NSApp activateIgnoringOtherApps:YES];
   [_window makeKeyAndOrderFront:nil];
   NSDictionary *options=@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
   AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
   if(!_online&&!_decision)_stats.stringValue=@"请在系统提示中确认。若没有提示，点下方「打开权限设置」。";
  }else{
   [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
  }
 }else{
  [self endTyping];_touchLocked=!_touchLocked;
  [NSUserDefaults.standardUserDefaults setBool:_touchLocked forKey:@"touchLocked"];
  [_pointer reset];
 }
 [self updateTouch];
}
-(void)updateTouch{
 BOOL access=CGPreflightPostEventAccess();
 if(access&&_askedForTouch){
  _askedForTouch=NO;
  if(!_online&&!_decision)_stats.stringValue=@"触控已授权 · 请打开 iPad 上的 MacDeck";
 }
 _touchAccess.title=!access?(_askedForTouch?@"打开权限设置":@"触控授权"):(_touchLocked?@"启用触控":@"锁定触控");
 if(!access||_touchLocked||![self validDisplay]){[_pointer reset];[_screen useLocalCursor:NO];}
 [_pointer watchdog];
}
-(void)refreshAccess{
 _authorized=CGPreflightScreenCaptureAccess();
 _permission.title=_authorized?@"已允许录屏":@"录屏授权";
 _permission.enabled=!_authorized;
 if(!_screen.monitor)_detail.stringValue=_authorized?@"扩展屏已关闭":@"扩展屏需要录屏权限。请点右侧「录屏授权」。";
}
-(void)applicationDidBecomeActive:(NSNotification*)n{if(_permission&&!_screen.monitor)[self refreshAccess];}
-(void)authorize{
 if(!CGPreflightScreenCaptureAccess()&&!CGRequestScreenCaptureAccess()){
  [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"]];
  _detail.stringValue=@"请允许 MacDeck 录屏，退出并重新打开后再试。";
 }else [self refreshAccess];
}
-(void)sendApps{
 NSMutableArray *items=[NSMutableArray array];
 for(NSURL *url in _apps){
 NSImage *img=[NSWorkspace.sharedWorkspace iconForFile:url.path];CGImageRef cg=[img CGImageForProposedRect:NULL context:nil hints:nil];
 NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:NULL pixelsWide:96 pixelsHigh:96 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
 CGContextDrawImage([NSGraphicsContext graphicsContextWithBitmapImageRep:rep].CGContext,CGRectMake(0,0,96,96),cg);
 NSString *icon=[[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] base64EncodedStringWithOptions:0];
 [items addObject:@{@"name":url.lastPathComponent.stringByDeletingPathExtension,@"icon":icon?:@""}];
 }
 [_link send:@{@"apps":items}];
}
-(void)stopMotion{
 if(_motionActivity){[NSProcessInfo.processInfo endActivity:_motionActivity];_motionActivity=nil;}
 _stillParts=nil;_partOffset=_partAck=0;[_pump invalidate];_pump=nil;_motion=nil;_screen.motionActive=NO;
 _inFlight=0;_encoded=_stillRequested=_stillSent=0;_acks=0;_activeUntil=0;
}
// Change encoders only after the old queue drains. The first new frame is an IDR.
-(BOOL)configureVideo:(int)level{
 double width=_screen.captureWidth,height=_screen.captureHeight;
 if(width<=0||height<=0)return NO;
 double scale=MIN(1,deckWidth(level)/MAX(width,height));
 int w=MAX(2,2*lround(width*scale/2)),h=MAX(2,2*lround(height*scale/2));
 Motion *next=[[Motion alloc]initWithWidth:w height:h rate:deckRate(level) fps:level==4?12:24];
 if(!next)return NO;
 _motion=next;_currentLevel=level;_videoWidth=w;_videoHeight=h;
 _encoded=_stillSent=0;_stillParts=nil;
 __weak Host *weak=self;
 NSUInteger streamToken=_screen.generation;
 _motion.output=^(NSData *packet){
  Host *h=weak;
  if(!h||!h.online||!h.screen.monitor)return;
  if(streamToken!=h.screen.generation)return;
  if(![h validDisplay]){[h stop];return;}
  double sent=NSProcessInfo.processInfo.systemUptime;
  if(!h.inFlight)h.sentFirst=sent;else h.sentSecond=sent;
  [h.link sendData:packet];h.inFlight++;
 };
 return YES;
}
-(void)startMotion{
 [self stopMotion];
 if(!_screen.latestBuffer||!_screen.monitor)return;
 if(!_adaptive.level)_adaptive=(DeckQuality){2,0,0,NSProcessInfo.processInfo.systemUptime};
 if(![self configureVideo:(_quality?:_adaptive.level)]){[_link send:@{@"fallback":@YES}];return;}
 _motionActivity=[NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"MacDeck 无线副屏视频"];
 _screen.motionActive=YES;
 double t=NSProcessInfo.processInfo.systemUptime;
 _activeUntil=t+8;_lastAck=_reportTime=t;
 _pump=[NSTimer timerWithTimeInterval:1.0/24 target:self selector:@selector(pumpFrame) userInfo:nil repeats:YES];
 [NSRunLoop.mainRunLoop addTimer:_pump forMode:NSRunLoopCommonModes];
 [self pumpFrame];
}
-(BOOL)validDisplay{
 CGDirectDisplayID i=_screen.sourceID;
 return i&&CGDisplayIsActive(i)&&!CGDisplayIsInMirrorSet(i)&&((i==CGMainDisplayID())==(_screen.primaryID!=0))&&_screen.monitor.displayID!=CGMainDisplayID();
}
-(void)notifyFallback{
 double now=NSProcessInfo.processInfo.systemUptime;
 if(now-_lastFallback<2)return;
 _lastFallback=now;[_screen requestPreview];[_link send:@{@"fallback":@YES}];
}
// Never put a full Retina JPEG ahead of interactive video. Acknowledgements
// limit outstanding still-image bytes even on a slow Wi-Fi link.
-(void)pumpStill{
 if(!_stillParts||_partSerial!=_screen.serial||!_motion)return;
 while(_partOffset<_stillParts.length&&_partOffset-_partAck<24576){
  NSUInteger len=MIN(8192,_stillParts.length-_partOffset);
  uint32_t fields[]={htonl((uint32_t)_transferID),htonl((uint32_t)_partOffset),htonl((uint32_t)_stillParts.length)};
  NSMutableData *packet=[NSMutableData dataWithBytes:"S" length:1];
  [packet appendBytes:fields length:sizeof(fields)];
  [packet appendBytes:((const uint8_t*)_stillParts.bytes)+_partOffset length:len];
  _partOffset+=len;[_link sendData:packet];
 }
}
// Follow a physical drag only when it started inside the streamed desktop.
-(BOOL)followPhysicalDrag{
 if(!_followDrag||!_confirmed||_pointer.held||!_screen.monitor||_screen.changing||![self validDisplay])return NO;
 if(!CGEventSourceButtonState(kCGEventSourceStateHIDSystemState,kCGMouseButtonLeft)){
  _physicalDown=_dragFromHere=NO;return NO;
 }
 CGEventRef event=CGEventCreate(NULL);if(!event)return NO;
 CGPoint p=CGEventGetLocation(event);CFRelease(event);
 if(!_physicalDown){
  _physicalDown=YES;_dragFromHere=CGRectContainsPoint(CGDisplayBounds(_screen.sourceID),p);return NO;
 }
 if(!_dragFromHere||NSProcessInfo.processInfo.systemUptime-_lastReceipt>7)return NO;
 BOOL main=!_screen.primaryID;
 CGDirectDisplayID target=main?CGMainDisplayID():_screen.monitor.displayID;
 CGRect b=CGDisplayBounds(target);
 if(!target||!CGDisplayIsActive(target)||CGDisplayIsInMirrorSet(target)||!CGRectContainsPoint(b,p))return NO;
 _dragFromHere=NO;[self stopMotion];_lastFrame=nil;
 [_link send:@{@"followed":@YES,@"x":@((p.x-b.origin.x)/b.size.width),@"y":@((p.y-b.origin.y)/b.size.height)}];
 [_screen selectPrimary:main];[self tick];return YES;
}
-(void)pumpFrame{
 double now=NSProcessInfo.processInfo.systemUptime;
 if(!_online||!_screen.monitor||now>_activeUntil){[self stopMotion];return;}
 if([self followPhysicalDrag])return;
 if(_motion.failed||(_inFlight&&now-_lastAck>5)){
  [self stopMotion];[self notifyFallback];return;
 }
 if(now-_reportTime>=1){
  if(_acks&&_stillSent!=_screen.serial)_detail.stringValue=[NSString stringWithFormat:@"%d × %d  ·  %.1f Mbps  ·  %.0f 帧/秒",_videoWidth,_videoHeight,deckRate(_currentLevel)/1e6,_acks/(now-_reportTime)];
  _acks=0;_reportTime=now;
 }
 // Discard old captures before encoding, never after encoding a dependent frame.
 int wanted=_quality?:_adaptive.level;
 if(wanted!=_currentLevel){
  if(_motion.busy||_inFlight)return;
  if(![self configureVideo:wanted]){[self stopMotion];[self notifyFallback];return;}
 }
 if(_inFlight>=2||_motion.busy)return;
 NSUInteger seq=_screen.serial;
 if(seq!=_encoded){
  if(_currentLevel==4&&now-_lastEncodedAt<.075)return;
  _lastEncodedAt=now;
  _stillParts=nil;
  if(!_inFlight)_lastAck=now;
  _encoded=seq;
  [_motion submit:(__bridge CVPixelBufferRef)_screen.latestBuffer];
 }else if(!_inFlight&&!_stillParts&&now-MAX(_screen.changedAt,_lastInput)>(_currentLevel==1?.9:.48)&&_stillSent!=seq){
  if(_screen.jpegSerial==seq){
   if(![self validDisplay]){[self stop];return;}
   if(_segmented){
    _transferID++;_partSerial=seq;_partOffset=_partAck=0;_stillParts=_screen.jpeg;[self pumpStill];
   }else {[_link sendData:_screen.jpeg];_stillSent=seq;}
  }else if(_stillRequested!=seq){_stillRequested=seq;[_screen requestStill];}
 }
}
-(void)endTyping{
 _focusEpoch++;_typingPID=0;_typingWindow=0;_typingField=nil;_typingToken=nil;
}
-(BOOL)inputAllowed:(NSDictionary*)d{
 return _online&&_confirmed&&_link.session.connectedPeers.count&&_screen.jpeg.length&&
  NSProcessInfo.processInfo.systemUptime-_lastReceipt<7&&[self touchAllowed]&&[self validDisplay]&&
  [d[@"display"] isEqual:@(_screen.sourceID)]&&[d[@"generation"] isEqual:@(_screen.generation)];
}
-(void)probeKeyboard:(NSDictionary*)d point:(CGPoint)point manual:(BOOL)manual{
 [self endTyping];
 NSNumber *token=d[@"seq"];
 if(!deckNumber(token,1,UINT32_MAX)||!_typingQueue)return;
 NSUInteger epoch=_focusEpoch;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(manual?0:110)*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(epoch!=self.focusEpoch||![self inputAllowed:d])return;
  NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;
  pid_t pid=front.processIdentifier;
  if(pid<=0)return;
  BOOL weChat=!manual&&[front.bundleIdentifier isEqual:@"com.tencent.xinWeChat"];
  NSCursor *cursor=weChat?NSCursor.currentSystemCursor:nil;
  BOOL iBeam=cursor&&([cursor isEqual:NSCursor.IBeamCursor]||
   [cursor.image.TIFFRepresentation isEqual:NSCursor.IBeamCursor.image.TIFFRepresentation]);
  dispatch_async(self.typingQueue,^{
   id field=deckFocus(pid);
   BOOL show=deckEditable(field,point,manual);
   CGWindowID window=0;
   if(weChat&&!show&&deckDrawnContainer(field)){
    CGRect frame=CGRectZero;
    window=deckFrontWindow(pid,&frame);
    show=window&&deckComposerPoint(frame,point,iBeam);
   }
   mainAsync(^{
    if(epoch!=self.focusEpoch||![self inputAllowed:d])return;
    BOOL accepted=show&&pid==NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if(accepted){self.typingPID=pid;self.typingWindow=window;self.typingField=field;self.typingToken=token;}
    [self.link send:@{@"keyboard":@(accepted),@"token":token,@"display":d[@"display"],@"generation":d[@"generation"]}];
   });
  });
 });
}
-(void)typePacket:(NSDictionary*)d{
 if(![self inputAllowed:d]||!_typingToken||![_typingToken isEqual:d[@"token"]])return;
 NSString *text=d[@"insert"],*key=d[@"key"];
 if(key?![key isKindOfClass:NSString.class]||key.length>12||text!=nil:
    ![text isKindOfClass:NSString.class]||!text.length||text.length>512)return;
 pid_t pid=_typingPID;CGWindowID window=_typingWindow;id target=_typingField;NSUInteger epoch=_focusEpoch;
 dispatch_async(_typingQueue,^{
  id current=deckFocus(pid);
  BOOL match=(!target&&!current)||(target&&current&&CFEqual((__bridge CFTypeRef)target,(__bridge CFTypeRef)current));
  if(match&&window){
   CGRect frame;
   match=deckFrontWindow(pid,&frame)==window;
  }
  if(match&&current&&[deckAX((__bridge AXUIElementRef)current,kAXSubroleAttribute) isEqual:@"AXSecureTextField"])match=NO;
  mainAsync(^{
   if(epoch!=self.focusEpoch||![self inputAllowed:d])return;
   if(!match||pid!=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier){
    [self.link send:@{@"keyboard":@NO,@"token":d[@"token"],@"display":d[@"display"],@"generation":d[@"generation"]}];
    [self endTyping];return;
   }
   self.lastInput=NSProcessInfo.processInfo.systemUptime;self.stillParts=nil;
   deckType(pid,text,key);
  });
 });
}
-(void)receive:(NSDictionary*)d{
 if(!_online||!_link.session.connectedPeers.count)return;
 if(d[@"insert"]||d[@"key"]){[self typePacket:d];return;}
 if(d[@"keyboardRequest"]){
  if([self inputAllowed:d])[self probeKeyboard:d point:CGPointZero manual:YES];
  return;
 }
 if(d[@"keyboardEnd"]){
  if([_typingToken isEqual:d[@"keyboardEnd"]]){
   NSUInteger epoch=_focusEpoch;
   dispatch_async(_typingQueue,^{mainAsync(^{if(epoch==self.focusEpoch)[self endTyping];});});
  }
  return;
 }
 if(d[@"dropCarry"]){
  if(_carrySeq&&[d[@"dropCarry"] isEqual:@(_carrySeq)]){[_pointer reset];_carrySeq=0;}
  return;
 }
 if(d[@"showMain"]){
  [self endTyping];
  BOOL main=[d[@"showMain"] isEqual:@YES];
  if(_screen.monitor&&main!=(_screen.primaryID!=0)&&(!main||(_confirmed&&NSProcessInfo.processInfo.systemUptime-_lastReceipt<7&&
      [d[@"display"] isEqual:@(_screen.sourceID)]&&[d[@"generation"] isEqual:@(_screen.generation)]&&[self validDisplay]))){
   CGDirectDisplayID target=main?CGMainDisplayID():_screen.monitor.displayID;
   BOOL carry=_pointer.held&&[self touchAllowed]&&_confirmed&&NSProcessInfo.processInfo.systemUptime-_lastReceipt<7&&
     [d[@"display"] isEqual:@(_screen.sourceID)]&&[d[@"generation"] isEqual:@(_screen.generation)]&&
     [self validDisplay]&&target&&CGDisplayIsActive(target)&&!CGDisplayIsInMirrorSet(target)&&
     deckNumber(d[@"carry"],_moveSeq+1,UINT32_MAX)&&deckNumber(d[@"x"],0,1)&&deckNumber(d[@"y"],0,1);
   _carrySeq=0;
   if(carry){
    _carrySeq=_moveSeq=[d[@"carry"] unsignedIntegerValue];
    [_pointer handle:@{@"touch":@"drag",@"x":d[@"x"],@"y":d[@"y"]} bounds:CGDisplayBounds(target)];
   }else [_pointer reset];
   [self stopMotion];_lastFrame=nil;
   [_screen selectPrimary:main];
  }
  [self tick];return;
 }
 if(d[@"localCursor"]){
  if(![d[@"localCursor"] boolValue])[_pointer reset];
  if([d[@"display"] isEqual:@(_screen.sourceID)]&&[d[@"generation"] isEqual:@(_screen.generation)]){
   [_screen useLocalCursor:[d[@"localCursor"] isEqual:@YES]&&[self touchAllowed]];
  }
  return;
 }
 if(d[@"stillAck"]){
  if(_stillParts&&[d[@"stillAck"] isEqual:@((uint32_t)_transferID)]&&deckNumber(d[@"offset"],_partAck,_partOffset)){
   _partAck=[d[@"offset"] unsignedIntegerValue];
   if(_partAck==_stillParts.length){
    _stillSent=_partSerial;_stillParts=nil;
    _detail.stringValue=[@"静止高清 · " stringByAppendingString:_screen.frameSize?:@""];
   }else [self pumpStill];
  }
  return;
 }
 if(d[@"touch"]){
  if(d[@"seq"]){
   if(!deckNumber(d[@"seq"],1,UINT32_MAX))return;
   NSUInteger n=[d[@"seq"] unsignedIntegerValue];
   BOOL transient=[d[@"touch"] isEqual:@"move"]||[d[@"touch"] isEqual:@"drag"];
   if(transient&&n<=_moveSeq)return;
   _moveSeq=MAX(n,_moveSeq);
  }
  // Pointer-only motion no longer changes the captured image.
  if(!_screen.cursorHidden||![d[@"touch"] isEqual:@"move"]){
   _lastInput=NSProcessInfo.processInfo.systemUptime;
   _stillParts=nil;
  }
  if([self touchAllowed]&&[self validDisplay]&&_screen.jpeg.length&&_confirmed&&NSProcessInfo.processInfo.systemUptime-_lastReceipt<7&&
     [d[@"display"] isEqual:@(_screen.sourceID)]&&[d[@"generation"] isEqual:@(_screen.generation)]){
   CGRect bounds=CGDisplayBounds(_screen.sourceID);
   [_pointer handle:d bounds:bounds];
   if([d[@"touch"] isEqual:@"tap"]&&[d[@"keyboardProbe"] isEqual:@YES]&&deckNumber(d[@"x"],0,1)&&deckNumber(d[@"y"],0,1)){
    [self probeKeyboard:d point:deckPoint(bounds,[d[@"x"] doubleValue],[d[@"y"] doubleValue]) manual:NO];
   }
  }else [_pointer reset];
  return;
 }
 if(d[@"receivedMetrics"]){
  _confirmed=YES;_lastReceipt=NSProcessInfo.processInfo.systemUptime;
  if(!_decision)_stats.stringValue=_screen.primaryID?@"正在共享 Mac 主屏":@"监控数据已同步 · 当前共享副屏";
  return;
 }
 if(d[@"motionStop"]){[_pointer reset];[self stopMotion];return;}
 if(d[@"quality"]&&deckNumber(d[@"quality"],0,4)){
  int selection=[d[@"quality"] intValue];
  if(_quality!=selection){_quality=selection;_adaptive=(DeckQuality){2,0,0,NSProcessInfo.processInfo.systemUptime};}
 }
 if(d[@"motionStart"]){_followDrag=[d[@"followDrag"] isEqual:@YES];_physicalDown=_dragFromHere=NO;_segmented=[d[@"parts"] isEqual:@YES];[self startMotion];return;}
 if(d[@"motionPing"]){if(_motion)_activeUntil=NSProcessInfo.processInfo.systemUptime+8;else [self notifyFallback];return;}
 if(d[@"ack"]){if(_inFlight>0){
  _inFlight--;_acks++;_lastAck=NSProcessInfo.processInfo.systemUptime;
  deckAdapt(&_adaptive,_quality,_lastAck,_lastAck-_sentFirst,[d[@"busy"] isEqual:@YES]);
  _sentFirst=_sentSecond;
 }return;}
 if([d[@"launch"] isKindOfClass:NSNumber.class]){
 NSUInteger i=[d[@"launch"] unsignedIntegerValue];if(i>=_apps.count)return;
 [NSWorkspace.sharedWorkspace openApplicationAtURL:_apps[i] configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:^(NSRunningApplication *app,NSError *e){mainAsync(^{[self.link send:@{@"result":e.localizedDescription?:app.localizedName?:@"已启动"}];});}];
 }
 if(d[@"frame"]&&_screen.monitor){
 if(_motion)[self stopMotion];
 NSData *jpg=_screen.preview;
 if(!jpg)[_screen requestPreview];
 if(![self validDisplay]){[self stop];return;}
 double now=NSProcessInfo.processInfo.systemUptime;
 if(!jpg||(now-_lastSend<2.0 && [_lastFrame isEqualToData:jpg])){[_link send:@{@"wait":@1}];return;}
 [_link sendData:jpg];_lastFrame=jpg;_lastSend=now;
 if(!_sentFrame){_sentFrame=YES;_detail.stringValue=[@"兼容模式 · " stringByAppendingString:_screen.frameSize?:@""];}
 }
}
-(void)tick{
 NSDictionary *m=metrics();
 double cpu=[m[@"cpu"] doubleValue],gb=[m[@"mem"] doubleValue],total=[m[@"total"] doubleValue];
 _cpu.stringValue=[NSString stringWithFormat:@"%.1f%%",cpu];
 _ram.stringValue=[NSString stringWithFormat:@"%.1f / %.0f GB",gb,total];
 _disk.stringValue=[NSString stringWithFormat:@"%.1f GB",[m[@"free"] doubleValue]];
 _net.stringValue=[NSString stringWithFormat:@"↓ %@    ↑ %@",speedText([m[@"down"] doubleValue]),speedText([m[@"up"] doubleValue])];
 [_cpuChart add:cpu];[_ramChart add:gb*100/MAX(1,total)];
 [self updateTouch];
 if(_online&&!_decision){
  double t=NSProcessInfo.processInfo.systemUptime;
  if(_confirmed&&t-_lastReceipt>7)_stats.stringValue=@"等待 iPad 刷新数据…";
  if(!_confirmed&&t-_connectedAt>7)_stats.stringValue=@"已发送监控数据，尚未收到 iPad 确认";
 }
 if(!_online)return;
 if(_screen.primaryID&&(!_confirmed||NSProcessInfo.processInfo.systemUptime-_lastReceipt>7||![self validDisplay])){
  [_pointer reset];[self stopMotion];[_screen selectPrimary:NO];
 }
 NSArray *layout=@[];
 CGDirectDisplayID a=_screen.sourceID,b=_screen.primaryID?_screen.monitor.displayID:CGMainDisplayID();
 if(a&&b&&a!=b&&CGDisplayIsActive(b)&&!CGDisplayIsInMirrorSet(b)&&[self validDisplay]){
  CGRect r=CGDisplayBounds(a),q=CGDisplayBounds(b);
  layout=@[@(r.origin.x),@(r.origin.y),@(r.size.width),@(r.size.height),@(q.origin.x),@(q.origin.y),@(q.size.width),@(q.size.height)];
 }
 [_link send:@{@"layout":layout,@"primary":@(_screen.primaryID!=0),@"changing":@(_screen.changing),@"display":@(_screen.sourceID),@"generation":@(_screen.generation),@"keyboardCapable":@YES,@"nativeVideo":@YES,@"captureW":@(_screen.captureWidth),@"captureH":@(_screen.captureHeight),@"videoLevel":@(_motion?_currentLevel:0),@"videoW":@(_videoWidth),@"videoH":@(_videoHeight),@"videoRate":@(deckRate(_currentLevel)),@"dragSwitch":@YES,@"cursorLayer":@YES,@"fastPointer":@YES,@"touchOK":@([self touchAllowed]),@"touchLocked":@(_touchLocked),@"m":m,@"screen":@(_screen.jpeg.length>0),@"screenNote":_detail.stringValue,@"starting":@(_screen.monitor!=nil),@"motion":@YES}];
}
-(void)resolutionChanged{
 [NSUserDefaults.standardUserDefaults setInteger:_resolution.indexOfSelectedItem forKey:@"resolution"];
 if(_screen.monitor){[self stop];[self toggleDisplay];}
}
-(void)toggleDisplay{
 if(_screen.monitor){[self stop];return;}
 if(_checking)return;
 _checking=YES;_toggle.enabled=NO;_detail.stringValue=@"正在核对屏幕录制权限…";
 [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *error){
  mainAsync(^{
   if(!self.checking)return;
   self.checking=NO;self.toggle.enabled=YES;
   if(!content||error){
    self.detail.stringValue=[NSString stringWithFormat:@"无法录屏（%@ %ld）。请检查「录屏授权」。",error.domain,(long)error.code];
    self.permission.enabled=YES;self.permission.title=@"录屏授权";return;
   }
   self.authorized=YES;self.permission.title=@"已允许录屏";self.permission.enabled=NO;self.sentFrame=NO;
   self.screen.preset=self.resolution.indexOfSelectedItem;[self.screen start];
  });
 }];
}
-(void)stop{[self endTyping];[_pointer reset];[self stopMotion];_lastFrame=nil;_checking=NO;_toggle.enabled=YES;[_screen stop];_screen.note(@"扩展屏已关闭");}
-(void)disconnect{[self denyRequest];[self stop];[_link.session disconnect];}
-(void)applicationWillTerminate:(NSNotification*)note{[_link.ad stopAdvertisingPeer];[_pointer reset];}
-(void)quit{[self disconnect];[NSApp terminate:nil];}
@end
int main(){@autoreleasepool{NSApplication *a=NSApplication.sharedApplication;Host *host=[Host new];a.delegate=host;[a setActivationPolicy:NSApplicationActivationPolicyRegular];[a run];}return 0;}
