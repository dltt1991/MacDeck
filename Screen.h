#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreImage/CoreImage.h>
// Runtime-only private virtual display interfaces. Fail closed on unsupported systems.
@protocol VD
-(id)initWithDescriptor:(id)d;
-(id)initWithWidth:(unsigned)w height:(unsigned)h refreshRate:(double)r;
-(BOOL)applySettings:(id)s;
-(CGDirectDisplayID)displayID;
@end
@interface Screen:NSObject<SCStreamOutput,SCStreamDelegate>
@property id<VD> monitor;
@property CGDirectDisplayID primaryID;
@property BOOL changing;
@property(readonly) CGDirectDisplayID sourceID;
@property(atomic) SCStream *stream;
@property(atomic) NSData *jpeg;
@property(atomic) NSData *preview;
@property BOOL previewBusy;
@property SCStreamConfiguration *captureConfig;
@property BOOL cursorHidden,cursorChanging;
@property CIContext *ctx;
@property NSUInteger generation;
@property(atomic) BOOL motionActive;
@property id latestBuffer;
@property NSUInteger serial;
@property NSUInteger jpegSerial;
@property double changedAt;
@property dispatch_queue_t frames;
-(void)makeStill:(CVPixelBufferRef)buf stream:(SCStream*)s serial:(NSUInteger)serial;
@property NSInteger preset;
@property NSUInteger captureWidth;
@property NSUInteger captureHeight;
@property NSString *frameSize;
@property(copy) void (^note)(NSString *);
@end
@implementation Screen
-(CGDirectDisplayID)sourceID{return _primaryID?:_monitor.displayID;}
-(void)stop{[self stopCapture];_monitor=nil;_changing=NO;}
-(void)stopCapture{
 _captureConfig=nil;_cursorHidden=_cursorChanging=NO;
 ++_generation;SCStream *s=self.stream;self.stream=nil;[s stopCaptureWithCompletionHandler:nil];self.jpeg=nil;self.preview=nil;self.previewBusy=NO;self.latestBuffer=nil;self.frameSize=nil;self.motionActive=NO;self.jpegSerial=0;self.serial=0;_primaryID=0;
}
-(void)selectPrimary:(BOOL)primary{
 [self stopCapture];_changing=YES;
 if(primary){
  _primaryID=CGMainDisplayID();
  CGRect r=CGDisplayBounds(_primaryID);
  if(!_primaryID||CGRectIsEmpty(r)||_primaryID==_monitor.displayID){[self fail:@"主屏不可用"];return;}
  CGFloat scale=2048/MAX(r.size.width,r.size.height);
  _captureWidth=2*lround(r.size.width*scale/2);_captureHeight=2*lround(r.size.height*scale/2);
 }else{
  _captureWidth=_preset==2?1024:2048;_captureHeight=_captureWidth*3/4;
 }
 _note(primary?@"正在切换到主屏…":@"正在返回副屏…");
 NSUInteger token=_generation;
 [self findDisplay:token retries:6];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  if(self.generation==token&&!self.jpeg)[self fail:@"切屏超时"];
 });
}
-(void)fail:(NSString*)reason{if(_primaryID&&_monitor){[self selectPrimary:NO];return;}[self stop];_note(reason);}
-(void)start{

 @try{
  id desc=[NSClassFromString(@"CGVirtualDisplayDescriptor") new];
  [desc setValue:@"MacDeck iPad" forKey:@"name"];
  [desc setValue:dispatch_get_main_queue() forKey:@"queue"];
  [desc setValue:@2048 forKey:@"maxPixelsWide"];[desc setValue:@1536 forKey:@"maxPixelsHigh"];
  [desc setValue:@1234 forKey:@"vendorID"];[desc setValue:@221 forKey:@"productID"];[desc setValue:@3108 forKey:@"serialNum"];
  [desc setValue:[NSValue valueWithSize:NSMakeSize(160,120)] forKey:@"sizeInMillimeters"];
  _monitor=[(id<VD>)[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:desc];
  id mode=[(id<VD>)[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1024 height:768 refreshRate:60];
  id settings=[NSClassFromString(@"CGVirtualDisplaySettings") new];
  if(!mode||!_monitor){[self fail:@"系统不支持虚拟显示器"];return;}
  [settings setValue:@1 forKey:@"hiDPI"];
  [settings setValue:@[mode] forKey:@"modes"];
  if(![_monitor applySettings:settings]){[self fail:@"分辨率设置失败"];return;}
 }@catch(NSException *e){[self fail:@"当前系统的虚拟显示接口不兼容"];return;}
 _note(@"正在创建扩展屏…");
 NSUInteger generation=++_generation;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  if(self.generation==generation&&!self.jpeg.length)[self fail:@"副屏未收到画面，请检查录屏权限后重试"];
 });
 [self selectMode:generation retries:8];
}
// A 1024-point desktop can be backed by either 1024 or 2048 pixels.
-(void)selectMode:(NSUInteger)generation retries:(int)retries{
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/3),dispatch_get_main_queue(),^{
  if(self.generation!=generation||!self.monitor)return;
  CGDirectDisplayID target=self.monitor.displayID;
  NSUInteger logical=self.preset==1?2048:1024;
  NSUInteger pixels=self.preset==2?1024:2048;
  BOOL matched=NO;
  if(CGDisplayIsActive(target)&&target!=CGMainDisplayID()&&!CGDisplayIsInMirrorSet(target)){
   CGDisplayModeRef current=CGDisplayCopyDisplayMode(target);
   if(current){
    matched=CGDisplayModeGetWidth(current)==logical&&CGDisplayModeGetPixelWidth(current)==pixels&&CGDisplayModeGetPixelHeight(current)==pixels*3/4;
    CGDisplayModeRelease(current);
   }
   if(!matched && retries>0){
    NSDictionary *opts=@{(__bridge NSString*)kCGDisplayShowDuplicateLowResolutionModes:@YES};
    NSArray *modes=CFBridgingRelease(CGDisplayCopyAllDisplayModes(target,(__bridge CFDictionaryRef)opts));
    for(id value in modes){
     CGDisplayModeRef m=(__bridge CGDisplayModeRef)value;
     if(CGDisplayModeGetWidth(m)==logical && CGDisplayModeGetPixelWidth(m)==pixels && CGDisplayModeGetPixelHeight(m)==pixels*3/4){
      CGDisplaySetDisplayMode(target,m,NULL);break;
     }
    }
   }
  }
  if(!matched){
   if(retries>0)[self selectMode:generation retries:retries-1];
   else [self fail:@"无法启用所选分辨率，请换一种显示模式"];
   return;
  }
  self.captureWidth=pixels;self.captureHeight=pixels*3/4;
  [self findDisplay:generation retries:8];
 });
}
-(void)findDisplay:(NSUInteger)generation retries:(int)retries{
 CGDirectDisplayID target=self.sourceID;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,_changing&&retries==6?0:NSEC_PER_SEC/2),dispatch_get_main_queue(),^{
  if(generation!=self.generation)return;
  [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *c,NSError *err){
   mainAsync(^{
    if(generation!=self.generation||!self.monitor||self.sourceID!=target)return;
    for(SCDisplay *d in c.displays)if(d.displayID==target&&CGDisplayIsActive(target)&&((target==CGMainDisplayID())==(self.primaryID!=0))&&!CGDisplayIsInMirrorSet(target)){
     SCContentFilter *filter=[[SCContentFilter alloc]initWithDisplay:d excludingWindows:@[]];
     SCStreamConfiguration *cfg=[SCStreamConfiguration new];cfg.width=self.captureWidth;cfg.height=self.captureHeight;cfg.pixelFormat=kCVPixelFormatType_32BGRA;cfg.showsCursor=!self.cursorHidden;cfg.minimumFrameInterval=CMTimeMake(1,24);cfg.queueDepth=3;
     self.ctx=[CIContext contextWithOptions:nil];
     SCStream *s=[[SCStream alloc]initWithFilter:filter configuration:cfg delegate:self];
     self.captureConfig=cfg;self.stream=s;self.frames=dispatch_queue_create("deck.frames",0);
     if(![s addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:self.frames error:nil]){[self fail:@"无法读取副屏"];return;}
     [s startCaptureWithCompletionHandler:^(NSError *e){mainAsync(^{if(self.stream==s){if(e)[self fail:e.localizedDescription];else if(!self.jpeg)self.note(@"正在等待第一帧…");}});}];return;
    }
    if(!err&&retries>0){[self findDisplay:generation retries:retries-1];return;}
    [self fail:err.localizedDescription?:@"未找到独立副屏，请检查显示器设置"];
   });
  }];
 });
}
-(void)stream:(SCStream*)s didStopWithError:(NSError*)e{mainAsync(^{if(s==self.stream)[self fail:e.localizedDescription];});}
-(void)stream:(SCStream*)s didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)t{
 @autoreleasepool{
 CVPixelBufferRef buf=CMSampleBufferGetImageBuffer(sample);
 if(!buf||self.stream!=s)return;
 NSArray *meta=(__bridge NSArray*)CMSampleBufferGetSampleAttachmentsArray(sample,false);
 if([meta.firstObject[SCStreamFrameInfoStatus] integerValue]!=SCFrameStatusComplete)return;
 id retained=(__bridge id)buf;
 mainAsync(^{
  if(self.stream!=s)return;
  self.latestBuffer=retained;self.serial++;self.changedAt=NSProcessInfo.processInfo.systemUptime;
  if(!self.jpeg)[self requestStill];else if(!self.motionActive)[self requestPreview];
 });
 }
}
// Only change the captured stream. The macOS pointer itself stays visible.
-(void)useLocalCursor:(BOOL)hidden{
 _cursorHidden=hidden;
 SCStream *s=self.stream;
 if(!s||!_captureConfig||_cursorChanging||_captureConfig.showsCursor==!hidden)return;
 _cursorChanging=YES;
 _captureConfig.showsCursor=!hidden;
 [s updateConfiguration:_captureConfig completionHandler:^(NSError *err){
  mainAsync(^{
   if(s!=self.stream)return;
   self.cursorChanging=NO;
   if(err){self.captureConfig.showsCursor=hidden;self.note(@"指针显示切换失败，请重新开启副屏");return;}
   NSLog(@"MacDeck capture cursor %@",hidden?@"hidden":@"visible");
   self.preview=nil;
   if(self.cursorHidden!=hidden)[self useLocalCursor:self.cursorHidden];
  });
 }];
}
-(void)requestPreview{
 if(self.previewBusy||!self.latestBuffer||!self.stream)return;
 self.previewBusy=YES;
 id latest=self.latestBuffer;SCStream *stream=self.stream;
 dispatch_async(self.frames,^{@autoreleasepool{
  CIImage *image=[CIImage imageWithCVPixelBuffer:(__bridge CVPixelBufferRef)latest];
  CGFloat scale=896.0/CGRectGetWidth(image.extent);
  image=[image imageByApplyingTransform:CGAffineTransformMakeScale(scale,scale)];
  CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  NSData *data=[self.ctx JPEGRepresentationOfImage:image colorSpace:rgb options:@{(__bridge NSString*)kCGImageDestinationLossyCompressionQuality:@.51}];
  CGColorSpaceRelease(rgb);
  mainAsync(^{if(self.stream==stream){self.previewBusy=NO;if(data.length)self.preview=data;}});
 }});
}
-(void)requestStill{
 id latest=self.latestBuffer;SCStream *s=self.stream;
 if(!latest||!s)return;
 NSUInteger seq=self.serial;
 dispatch_async(self.frames,^{@autoreleasepool{
  if(self.stream==s)[self makeStill:(__bridge CVPixelBufferRef)latest stream:s serial:seq];
 }});
}
-(void)makeStill:(CVPixelBufferRef)buf stream:(SCStream*)s serial:(NSUInteger)serial{
 CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 CIImage *image=[CIImage imageWithCVPixelBuffer:buf];
 NSData *data=nil;
 // iPad 1.2 accepts a maximum of 3,000,000 bytes per message.
 for(NSNumber *quality in @[@0.95,@0.86,@0.76,@0.60,@0.42]){
  data=[self.ctx JPEGRepresentationOfImage:image colorSpace:rgb options:@{(__bridge NSString*)kCGImageDestinationLossyCompressionQuality:quality}];
  if(data.length&&data.length<=3000000)break;
 }
 CGColorSpaceRelease(rgb);
 if(!data.length||data.length>3000000)return;
 size_t w=CVPixelBufferGetWidth(buf),h=CVPixelBufferGetHeight(buf);
 mainAsync(^{
  if(self.stream!=s)return;
  if(!self.jpeg){
   CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
   NSDictionary *meta=src?CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src,0,NULL)):nil;
   if(src)CFRelease(src);
   if(w!=self.captureWidth||h!=self.captureHeight||[meta[(__bridge NSString*)kCGImagePropertyPixelWidth] unsignedIntegerValue]!=w||[meta[(__bridge NSString*)kCGImagePropertyPixelHeight] unsignedIntegerValue]!=h){
    [self fail:@"实际输出与所选分辨率不符，请重新开启"];return;
   }
   self.frameSize=[NSString stringWithFormat:@"%zu × %zu%@",w,h,!self.primaryID&&self.preset==0?@" HiDPI":@""];
   self.changing=NO;
   self.jpeg=data;
   self.note([(self.primaryID?@"主屏已就绪 · ":@"副屏已就绪 · ") stringByAppendingString:self.frameSize]);
  }
  self.jpeg=data;self.jpegSerial=serial;
 });
}
@end
