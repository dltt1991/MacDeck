#import <AVFoundation/AVFoundation.h>
#import <VideoToolbox/VideoToolbox.h>
#import <wels/codec_api.h>

// Decode in order off the UI thread. Never use the main queue to wait for a decoder.
@interface Player:NSObject{
 CMVideoFormatDescriptionRef _format;
 VTDecompressionSessionRef _vt;
 ISVCDecoder *_cpu;
 dispatch_queue_t _queue;
 NSData *_params;
 NSString *_path;
 BOOL _software,_waitingIDR;
 int64_t _sequence;
}
@property AVSampleBufferDisplayLayer *layer;
@property NSString *decoderName;
@property BOOL forceSoftware;
@property NSInteger pending;
@end
@implementation Player
-(instancetype)init{
 if((self=[super init])){
  _queue=dispatch_queue_create("deck.decode",DISPATCH_QUEUE_SERIAL);
  _layer=[AVSampleBufferDisplayLayer layer];_layer.videoGravity=AVLayerVideoGravityResizeAspect;
 }
 return self;
}
-(void)releaseCodecs{
 if(_vt){VTDecompressionSessionInvalidate(_vt);CFRelease(_vt);_vt=NULL;}
 if(_cpu){(*_cpu)->Uninitialize(_cpu);WelsDestroyDecoder(_cpu);_cpu=NULL;}
 if(_format){CFRelease(_format);_format=NULL;}
}
-(void)dealloc{[self releaseCodecs];}
-(BOOL)openSystem{
 if(self.forceSoftware||!VTIsHardwareDecodeSupported(kCMVideoCodecType_H264))return NO;
 NSDictionary *spec=nil;
 if(@available(iOS 17.0,*)){
  spec=@{(__bridge NSString*)kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder:@YES};
 }
 NSDictionary *attrs=@{(__bridge NSString*)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
                       (__bridge NSString*)kCVPixelBufferIOSurfacePropertiesKey:@{}};
 if(VTDecompressionSessionCreate(NULL,_format,(__bridge CFDictionaryRef)spec,(__bridge CFDictionaryRef)attrs,NULL,&_vt))return NO;
 _path=spec?@"硬件解码":@"系统解码";
 return YES;
}
-(id)systemFrame:(const uint8_t*)src length:(size_t)len{
 CMBlockBufferRef block=NULL;CMSampleBufferRef sample=NULL;
 if(CMBlockBufferCreateWithMemoryBlock(NULL,NULL,len,NULL,NULL,0,len,0,&block))return nil;
 OSStatus err=CMBlockBufferReplaceDataBytes(src,block,0,len);
 CMSampleTimingInfo timing={CMTimeMake(1,24),CMTimeMake(_sequence,24),kCMTimeInvalid};
 if(!err)err=CMSampleBufferCreateReady(NULL,block,_format,1,1,&timing,1,&len,&sample);
 CFRelease(block);
 if(err||!sample)return nil;
 __block id image=nil;
 err=VTDecompressionSessionDecodeFrameWithOutputHandler(_vt,sample,0,NULL,^(OSStatus status,VTDecodeInfoFlags flags,CVImageBufferRef pixel,CMTime pts,CMTime duration){
  if(!status&&pixel)image=(__bridge id)pixel;
 });
 CFRelease(sample);
 return err?nil:image;
}
// Convert length-prefixed AVCC to Annex B. OpenH264 owns its I420 planes until the next call.
-(id)cpuFrame:(NSData*)data sps:(size_t)a pps:(size_t)b key:(BOOL)key{
 if(!_cpu){
  if(!key||WelsCreateDecoder(&_cpu)||!_cpu)return nil;
  SDecodingParam cfg={0};cfg.sVideoProperty.eVideoBsType=VIDEO_BITSTREAM_AVC;
  cfg.eEcActiveIdc=ERROR_CON_DISABLE;
  if((*_cpu)->Initialize(_cpu,&cfg))return nil;
 }
 const uint8_t *src=data.bytes;
 uint8_t prefix[4]={0,0,0,1};
 NSMutableData *au=[NSMutableData dataWithCapacity:data.length+8];
 if(key){
  [au appendBytes:prefix length:4];[au appendBytes:src+5 length:a];
  [au appendBytes:prefix length:4];[au appendBytes:src+5+a length:b];
 }
 for(size_t pos=5+a+b;pos<data.length;){
  uint32_t n;memcpy(&n,src+pos,4);n=ntohl(n);pos+=4;
  [au appendBytes:prefix length:4];[au appendBytes:src+pos length:n];pos+=n;
 }
 SBufferInfo info={0};unsigned char *planes[3]={0};
 DECODING_STATE status=(*_cpu)->DecodeFrameNoDelay(_cpu,au.bytes,(int)au.length,planes,&info);
 // MacDeck disables frame reordering. Drain a buffered Main-profile picture immediately.
 if(status==dsErrorFree&&!info.iBufferStatus){
  int eos=1;(*_cpu)->SetOption(_cpu,DECODER_OPTION_END_OF_STREAM,&eos);
  status=(*_cpu)->FlushFrame(_cpu,planes,&info);
  eos=0;(*_cpu)->SetOption(_cpu,DECODER_OPTION_END_OF_STREAM,&eos);
 }
 if(status!=dsErrorFree||info.iBufferStatus!=1){NSLog(@"DeckCPU status %d buffer %d",status,info.iBufferStatus);return nil;}
 int w=info.UsrData.sSystemBuffer.iWidth,h=info.UsrData.sSystemBuffer.iHeight;
 int sy=info.UsrData.sSystemBuffer.iStride[0],sc=info.UsrData.sSystemBuffer.iStride[1];
 if(w<2||h<2||w>2048||h>2048||(w&1)||(h&1)||sy<w||sc<w/2||!planes[0]||!planes[1]||!planes[2])return nil;
 CVPixelBufferRef pixel=NULL;
 NSDictionary *attrs=@{(__bridge NSString*)kCVPixelBufferIOSurfacePropertiesKey:@{}};
 if(CVPixelBufferCreate(NULL,w,h,kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,(__bridge CFDictionaryRef)attrs,&pixel))return nil;
 if(CVPixelBufferLockBaseAddress(pixel,0)){CFRelease(pixel);return nil;}
 uint8_t *y=CVPixelBufferGetBaseAddressOfPlane(pixel,0),*uv=CVPixelBufferGetBaseAddressOfPlane(pixel,1);
 size_t dy=CVPixelBufferGetBytesPerRowOfPlane(pixel,0),dc=CVPixelBufferGetBytesPerRowOfPlane(pixel,1);
 for(int i=0;i<h;i++)memcpy(y+i*dy,planes[0]+i*sy,w);
 for(int i=0;i<h/2;i++){
  uint8_t *dst=uv+i*dc,*u=planes[1]+i*sc,*v=planes[2]+i*sc;
  for(int j=0;j<w/2;j++){dst[j*2]=u[j];dst[j*2+1]=v[j];}
 }
 CVPixelBufferUnlockBaseAddress(pixel,0);
 _path=@"软件解码";
 return CFBridgingRelease(pixel);
}
-(id)decode:(NSData*)data{
 if(data.length<10||data.length>3000000)return nil;
 const uint8_t *b=data.bytes;
 size_t sizes[2]={b[1]*256u+b[2],b[3]*256u+b[4]};
 size_t offset=5+sizes[0]+sizes[1];
 if(b[0]!='V'||!sizes[0]||!sizes[1]||offset+4>=data.length)return nil;
 BOOL key=NO;
 for(size_t pos=offset;pos<data.length;){
  if(data.length-pos<5)return nil;
  uint32_t n;memcpy(&n,b+pos,4);n=ntohl(n);pos+=4;
  if(!n||n>data.length-pos)return nil;
  if((b[pos]&31)==5)key=YES;
  pos+=n;
 }
 if(_waitingIDR&&!key)return nil;
 NSData *params=[data subdataWithRange:NSMakeRange(0,offset)];
 if(![_params isEqualToData:params]){
  [self releaseCodecs];_params=params;
  const uint8_t *sets[2]={b+5,b+5+sizes[0]};
  if(CMVideoFormatDescriptionCreateFromH264ParameterSets(NULL,2,sets,sizes,4,&_format))return nil;
  CMVideoDimensions dim=CMVideoFormatDescriptionGetDimensions(_format);
  if(dim.width<2||dim.height<2||dim.width>2048||dim.height>2048)return nil;
  _software=![self openSystem];
 }
 _sequence++;
 id image=nil;
 if(!_software){
  image=[self systemFrame:b+offset length:data.length-offset];
  if(!image){[self releaseCodecs];_software=YES;}
 }
 if(_software){
  if(!_cpu&&!key){_waitingIDR=YES;return nil;}
  _waitingIDR=NO;
  image=[self cpuFrame:data sps:sizes[0] pps:sizes[1] key:key];
 }
 if(!image)return nil;
 CVPixelBufferRef pixel=(__bridge CVPixelBufferRef)image;
 CMVideoFormatDescriptionRef fmt=NULL;CMSampleBufferRef sample=NULL;
 if(CMVideoFormatDescriptionCreateForImageBuffer(NULL,pixel,&fmt))return nil;
 CMSampleTimingInfo timing={CMTimeMake(1,24),CMTimeMake(_sequence,24),kCMTimeInvalid};
 OSStatus err=CMSampleBufferCreateReadyWithImageBuffer(NULL,pixel,fmt,&timing,&sample);
 CFRelease(fmt);if(err||!sample)return nil;
 CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(sample,true);
 CFDictionarySetValue((CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments,0),kCMSampleAttachmentKey_DisplayImmediately,kCFBooleanTrue);
 return CFBridgingRelease(sample);
}
-(void)play:(NSData*)data completion:(void(^)(BOOL,BOOL))completion{
 _pending++;
 dispatch_async(_queue,^{@autoreleasepool{
  id sample=[self decode:data];NSString *name=self->_path;BOOL needKey=self->_waitingIDR;
  dispatch_async(dispatch_get_main_queue(),^{
   self.pending--;
   if(sample){
    if(![self.decoderName isEqual:name])[self.layer flush];
    self.decoderName=name;[self.layer enqueueSampleBuffer:(__bridge CMSampleBufferRef)sample];
   }
   if(!sample||self.layer.status==AVQueuedSampleBufferRenderingStatusFailed)NSLog(@"DeckFrame sample %d key %d layer %ld",!!sample,needKey,(long)self.layer.status);
   completion(sample&&self.layer.status!=AVQueuedSampleBufferRenderingStatusFailed,needKey);
  });
 }});
}
@end
