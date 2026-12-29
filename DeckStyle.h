#pragma once
// Semantic colors and graph geometry are shared by AppKit and UIKit.
typedef enum { Canvas,Surface,Edge,Ink,Muted,Cyan,Iris,Control,Accent,OnAccent,Grid } DeckTone;
static BOOL lightMode;
#if TARGET_OS_OSX
#define DeckColor NSColor
#else
#define DeckColor UIColor
#endif
static DeckColor *tone(DeckTone key){
 static const int dark[]={0x090f1d,0x111c30,0x233650,0xf1f6ff,0x9bafca,0x43e6cf,0x99aaff,0x20314c,0x55ebd5,0x052923,0x203049};
 static const int light[]={0xeff4fb,0xffffff,0xd5e1ef,0x102443,0x526989,0x007e76,0x4858ca,0xe1ebf8,0x006e68,0xffffff,0xe6edf7};
 int c=(lightMode?light:dark)[key];
 return [DeckColor colorWithRed:(c>>16)/255. green:(c>>8&255)/255. blue:(c&255)/255. alpha:1];
}
static void drawHistory(CGContextRef ctx,CGSize size,NSArray *samples,DeckTone key){
 CGFloat w=size.width-10,h=size.height-10;
 CGContextSaveGState(ctx);
 CGContextTranslateCTM(ctx,5,5);
 CGContextSetStrokeColorWithColor(ctx,tone(Grid).CGColor);
 CGContextSetLineWidth(ctx,1);
 for(int i=0;i<=4;i++){CGContextMoveToPoint(ctx,0,h*i/4);CGContextAddLineToPoint(ctx,w,h*i/4);}
 for(int i=0;i<=6;i++){CGContextMoveToPoint(ctx,w*i/6,0);CGContextAddLineToPoint(ctx,w*i/6,h);}
 CGContextStrokePath(ctx);
 if(samples.count){
  CGFloat start=w*(60-samples.count)/59,y=0;
  CGMutablePathRef path=CGPathCreateMutable();
  for(NSUInteger i=0;i<samples.count;i++){
   y=h*(1-MIN(100,MAX(0,[samples[i] doubleValue]))/100);
   if(i)CGPathAddLineToPoint(path,NULL,start+w*i/59,y);
   else CGPathMoveToPoint(path,NULL,start,y);
  }
  DeckColor *ink=tone(key);
  CGContextSetLineJoin(ctx,kCGLineJoinRound);
  CGContextSetStrokeColorWithColor(ctx,ink.CGColor);CGContextSetLineWidth(ctx,2);
  CGContextAddPath(ctx,path);CGContextStrokePath(ctx);
  CGPathAddLineToPoint(path,NULL,w,h);CGPathAddLineToPoint(path,NULL,start,h);
  CGContextSaveGState(ctx);CGContextAddPath(ctx,path);CGContextClip(ctx);
  NSArray *colors=@[(__bridge id)[ink colorWithAlphaComponent:.29].CGColor,(__bridge id)[ink colorWithAlphaComponent:.015].CGColor];
  CGGradientRef gradient=CGGradientCreateWithColors(NULL,(__bridge CFArrayRef)colors,NULL);
  CGContextDrawLinearGradient(ctx,gradient,CGPointZero,CGPointMake(0,h),0);
  CGGradientRelease(gradient);CGContextRestoreGState(ctx);CGPathRelease(path);
  CGContextSetFillColorWithColor(ctx,ink.CGColor);
  CGContextFillEllipseInRect(ctx,CGRectMake(w-3,y-3,6,6));
 }
 CGContextRestoreGState(ctx);
}
static NSString *speedText(double r){
 return r>=1024?[NSString stringWithFormat:@"%.1f MB/s",r/1024]:[NSString stringWithFormat:@"%.0f KB/s",r];
}
