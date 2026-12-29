#import <AVFoundation/AVFoundation.h>
@interface Player:NSObject{
 CMVideoFormatDescriptionRef _format;
}
@property AVSampleBufferDisplayLayer *layer;
@property NSData *parameters;
@property int64_t sequence;
@end
@implementation Player
-(instancetype)init{
 if((self=[super init])){
  _layer=[AVSampleBufferDisplayLayer layer];_layer.videoGravity=AVLayerVideoGravityResizeAspect;
 }
 return self;
}
-(BOOL)play:(NSData*)data{
 if(data.length<10||_layer.status==AVQueuedSampleBufferRenderingStatusFailed)return NO;
 const uint8_t *b=data.bytes;
 size_t sizes[2]={b[1]*256u+b[2],b[3]*256u+b[4]};
 size_t offset=5+sizes[0]+sizes[1];
 if(b[0]!='V'||!sizes[0]||!sizes[1]||offset+4>=data.length)return NO;
 NSData *params=[data subdataWithRange:NSMakeRange(0,offset)];
 if(![_parameters isEqualToData:params]){
  const uint8_t *sets[2]={b+5,b+5+sizes[0]};
  CMVideoFormatDescriptionRef fmt=NULL;
  if(CMVideoFormatDescriptionCreateFromH264ParameterSets(NULL,2,sets,sizes,4,&fmt))return NO;
  if(_format){CFRelease(_format);[_layer flush];}
  _format=fmt;_parameters=params;
 }
 size_t len=data.length-offset;
 CMBlockBufferRef buffer=NULL;CMSampleBufferRef sample=NULL;
 if(CMBlockBufferCreateWithMemoryBlock(NULL,NULL,len,NULL,NULL,0,len,0,&buffer))return NO;
 CMSampleTimingInfo timing={CMTimeMake(1,24),CMTimeMake(++_sequence,24),kCMTimeInvalid};
 OSStatus err=CMBlockBufferReplaceDataBytes(b+offset,buffer,0,len);
 if(!err)err=CMSampleBufferCreateReady(NULL,buffer,_format,1,1,&timing,1,&len,&sample);
 CFRelease(buffer);
 if(err||!sample)return NO;
 CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(sample,true);
 CFDictionarySetValue((CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments,0),kCMSampleAttachmentKey_DisplayImmediately,kCFBooleanTrue);
 [_layer enqueueSampleBuffer:sample];CFRelease(sample);
 return _layer.status!=AVQueuedSampleBufferRenderingStatusFailed;
}
-(void)dealloc{if(_format)CFRelease(_format);}
@end
