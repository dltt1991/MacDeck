#import <CoreImage/CoreImage.h>
#import <Cocoa/Cocoa.h>
#import "Motion.h"
#import "Player.h"
int main(){@autoreleasepool{
 for(int w=960;w<=2048;w=(w==960?1280:w==1280?1600:w==1600?2048:3000)){
 int h=w*3/4;
 Player *hw=[Player new],*cpu=[Player new];cpu.forceSoftware=YES;
 Motion *m=[[Motion alloc]initWithWidth:w height:h rate:5000000 fps:24];assert(m);
 CVPixelBufferRef buf=NULL;
 CVPixelBufferCreate(NULL,w,h,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)@{(__bridge NSString*)kCVPixelBufferIOSurfacePropertiesKey:@{}},&buf);
 __block int count=0;
 m.output=^(NSData *packet){
 for(Player *p in @[hw,cpu]){
 id sample=[p decode:packet];
 if(!sample){fprintf(stderr,"no frame %d %d forceCPU %d\n",w,count,p.forceSoftware);exit(1);}
 CVPixelBufferRef pix=CMSampleBufferGetImageBuffer((__bridge CMSampleBufferRef)sample);
 assert(CVPixelBufferGetWidth(pix)==w&&CVPixelBufferGetHeight(pix)==h);
 if(p.forceSoftware)assert([[p valueForKey:@"path"] isEqual:@"软件解码"]);
 CVPixelBufferLockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 int luma=*((uint8_t*)CVPixelBufferGetBaseAddressOfPlane(pix,0));
 CVPixelBufferUnlockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 assert(abs(luma-(16+count*40*219/255))<12);
 if(count==0)printf("%d %s\n",w,[[p valueForKey:@"path"] UTF8String]);
 }
 count++;
 };
 for(int i=0;i<5;i++){
 CVPixelBufferLockBaseAddress(buf,0);memset(CVPixelBufferGetBaseAddress(buf),i*40,CVPixelBufferGetBytesPerRow(buf)*h);CVPixelBufferUnlockBaseAddress(buf,0);
 [m submit:buf];
 while(!m.failed&&m.busy)[[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
 assert(count==i+1);
 }
 CVPixelBufferRelease(buf);
 }
}}
