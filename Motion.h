#import <VideoToolbox/VideoToolbox.h>
// Profile 0 means automatic. ACK time includes delivery and the iPad enqueue.
typedef struct {
 int level,good,bad;
 double changed;
} DeckQuality;
static int deckAdapt(DeckQuality *q,int manual,double now,double rtt,BOOL pressure){
 if(manual>=1&&manual<=4)return manual;
 if(!q->level)*q=(DeckQuality){2,0,0,now};
 if(!isfinite(rtt)||rtt<0)return q->level;
 if(pressure||rtt>.125){
  q->good=0;q->bad+=pressure||rtt>.28?3:1;
  if(q->bad>=4&&q->level>1&&now-q->changed>1)
   *q=(DeckQuality){q->level-1,0,0,now};
 }else{
  q->bad=0;
  if(rtt<.060)q->good++;else q->good=0;
  if(q->good>=36&&q->level<3&&now-q->changed>=4)
   *q=(DeckQuality){q->level+1,0,0,now};
 }
 return q->level;
}
static int deckWidth(int level){return level==4?2048:level==3?1600:level==1?960:1280;}
static int deckRate(int level){return level==4?14000000:level==3?8500000:level==1?1800000:4500000;}
// The reliable channel carries AVCC samples in decoder order. Each packet
// starts with 'V', then two big-endian 16-bit SPS/PPS lengths and both sets.
static NSData *motionPacket(CMSampleBufferRef sample) {
 CMFormatDescriptionRef format=CMSampleBufferGetFormatDescription(sample);
 CMBlockBufferRef block=CMSampleBufferGetDataBuffer(sample);
 if(!format||!block)return nil;
 const uint8_t *sets[2];size_t sizes[2];int prefix=0;
 for(int i=0;i<2;i++){
  if(CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format,i,&sets[i],&sizes[i],NULL,&prefix)||prefix!=4||sizes[i]>65535)return nil;
 }
 uint8_t header[]={'V',sizes[0]>>8,sizes[0]&255,sizes[1]>>8,sizes[1]&255};
 NSMutableData *msg=[NSMutableData dataWithBytes:header length:5];
 for(int i=0;i<2;i++)[msg appendBytes:sets[i] length:sizes[i]];
 size_t pos=msg.length,len=CMBlockBufferGetDataLength(block);
 if(len==0||pos+len>3000000)return nil;
 [msg increaseLengthBy:len];
 if(CMBlockBufferCopyDataBytes(block,0,len,(uint8_t *)msg.mutableBytes+pos))return nil;
 return msg;
}
@interface Motion:NSObject {
 VTCompressionSessionRef _encoder;
}
@property BOOL failed;
@property BOOL forceIDR;
@property BOOL busy;
@property int64_t index;
@property int fps;
@property CIContext *context;
@property(copy) void (^output)(NSData *);
@end
@implementation Motion
-(instancetype)initWithWidth:(int)width height:(int)height rate:(int)rate fps:(int)fps {
 if(!(self=[super init]))return nil;
 _fps=fps;
 NSDictionary *input=@{(__bridge NSString *)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
 (__bridge NSString *)kCVPixelBufferWidthKey:@(width),(__bridge NSString *)kCVPixelBufferHeightKey:@(height),
 (__bridge NSString *)kCVPixelBufferIOSurfacePropertiesKey:@{}};
 if(VTCompressionSessionCreate(NULL,width,height,kCMVideoCodecType_H264,NULL,(__bridge CFDictionaryRef)input,NULL,NULL,NULL,&_encoder))return nil;
 NSDictionary *config=@{(__bridge NSString *)kVTCompressionPropertyKey_RealTime:@YES,
 (__bridge NSString *)kVTCompressionPropertyKey_AllowFrameReordering:@NO,
 (__bridge NSString *)kVTCompressionPropertyKey_ProfileLevel:(__bridge NSString *)kVTProfileLevel_H264_Main_AutoLevel,
 (__bridge NSString *)kVTCompressionPropertyKey_ExpectedFrameRate:@(fps),
 (__bridge NSString *)kVTCompressionPropertyKey_MaxKeyFrameInterval:@(2*fps),
 (__bridge NSString *)kVTCompressionPropertyKey_AverageBitRate:@(rate)};
 if(VTSessionSetProperties(_encoder,(__bridge CFDictionaryRef)config)||VTCompressionSessionPrepareToEncodeFrames(_encoder))return nil;
 _context=[CIContext contextWithOptions:nil];_forceIDR=YES;return self;
}
-(void)submit:(CVPixelBufferRef)source {
 if(self.busy||!source||self.failed)return;
 CVPixelBufferPoolRef pool=VTCompressionSessionGetPixelBufferPool(_encoder);
 CVPixelBufferRef dst=NULL;
 if(!pool||CVPixelBufferPoolCreatePixelBuffer(NULL,pool,&dst)){self.failed=YES;return;}
 CGFloat scale=(CGFloat)CVPixelBufferGetWidth(dst)/CVPixelBufferGetWidth(source);
 CIImage *scaled=[[CIImage imageWithCVPixelBuffer:source] imageByApplyingTransform:CGAffineTransformMakeScale(scale,(CGFloat)CVPixelBufferGetHeight(dst)/CVPixelBufferGetHeight(source))];
 [_context render:scaled toCVPixelBuffer:dst];
 NSDictionary *opts=_forceIDR?@{(__bridge NSString *)kVTEncodeFrameOptionKey_ForceKeyFrame:@YES}:nil;
 _forceIDR=NO;self.busy=YES;
 __weak Motion *weak=self;
 OSStatus result=VTCompressionSessionEncodeFrameWithOutputHandler(_encoder,dst,CMTimeMake(++_index,_fps),CMTimeMake(1,_fps),(__bridge CFDictionaryRef)opts,NULL,^(OSStatus status,VTEncodeInfoFlags flags,CMSampleBufferRef sample){
  @autoreleasepool{
   NSData *packet=(!status&&sample)?motionPacket(sample):nil;
   dispatch_async(dispatch_get_main_queue(),^{
    Motion *owner=weak;if(!owner)return;
    owner.busy=NO;
    if(!packet)owner.failed=YES;
    else if(owner.output)owner.output(packet);
   });
  }
 });
 CVPixelBufferRelease(dst);
 if(result){self.busy=NO;self.failed=YES;}
}
-(void)dealloc{if(_encoder){VTCompressionSessionInvalidate(_encoder);CFRelease(_encoder);}}
@end
