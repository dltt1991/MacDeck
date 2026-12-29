#pragma once
#import <UIKit/UIKit.h>

// Monochrome line icons drawn on a 24-point grid, including on iOS 12.
typedef NS_ENUM(NSInteger,DeckGlyph){
 DGScreen,DGTouch,DGPad,DGLock,DGImage,DGKeyboard,DGPulse,DGDown,DGUp,
 DGAuto,DGBolt,DGTune,DGHigh,DGFull,DGScroll,DGReverse,DGZoom,DGReset,DGHelp,DGCheck
};
static UIImage *deckGlyph(DeckGlyph icon){
 static NSMutableDictionary *images;
 if(!images)images=[NSMutableDictionary dictionary];
 if(images[@(icon)])return images[@(icon)];
 UIGraphicsBeginImageContextWithOptions(CGSizeMake(24,24),NO,0);
 UIBezierPath *p=[UIBezierPath bezierPath];
 void (^move)(CGFloat,CGFloat)=^(CGFloat x,CGFloat y){[p moveToPoint:CGPointMake(x,y)];};
 void (^line)(CGFloat,CGFloat)=^(CGFloat x,CGFloat y){[p addLineToPoint:CGPointMake(x,y)];};
 void (^box)(CGFloat,CGFloat,CGFloat,CGFloat,CGFloat)=^(CGFloat x,CGFloat y,CGFloat w,CGFloat h,CGFloat r){
  [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x,y,w,h) cornerRadius:r]];
 };
 void (^circle)(CGFloat,CGFloat,CGFloat)=^(CGFloat x,CGFloat y,CGFloat r){
  [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-r,y-r,2*r,2*r)]];
 };
 p.lineCapStyle=kCGLineCapRound;p.lineJoinStyle=kCGLineJoinRound;p.lineWidth=1.8;
 [UIColor.blackColor setStroke];
 switch(icon){
  case DGScreen:
   box(2,3.5,20,14,2.5);move(8,21);line(16,21);move(12,17.5);line(12,21);break;
  case DGTouch:
   move(4,9);[p addCurveToPoint:CGPointMake(16,9) controlPoint1:CGPointMake(2,-.2) controlPoint2:CGPointMake(18,-.2)];
   move(12,11);line(12,7.5);[p addCurveToPoint:CGPointMake(8,7.5) controlPoint1:CGPointMake(12,5) controlPoint2:CGPointMake(8,5)];
   line(8,15);line(5.6,13.5);[p addQuadCurveToPoint:CGPointMake(3.8,16) controlPoint:CGPointMake(2.7,13.3)];
   line(9,21.5);line(18,21.5);line(20,15);[p addQuadCurveToPoint:CGPointMake(18,12.5) controlPoint:CGPointMake(20.4,13)];
   line(12,11);break;
  case DGPad:
   box(2,4,20,16,3);move(2,15.5);line(22,15.5);move(12,15.5);line(12,20);break;
  case DGLock:
   box(4.5,10,15,11,2.5);move(7.5,10);line(7.5,7);
   [p addArcWithCenter:CGPointMake(12,7) radius:4.5 startAngle:M_PI endAngle:2*M_PI clockwise:YES];
   line(16.5,10);move(12,14.5);line(12,16.5);break;
  case DGImage:
   box(2,3.5,20,17,3);circle(8,9,1.5);move(3,18);line(8,13.5);line(11,16);line(16,10.5);line(22,16);break;
  case DGKeyboard:
   box(1.5,5,21,14,2.5);p.lineWidth=1.65;
   for(int i=0;i<5;i++)for(int j=0;j<2;j++){move(5+i*3.5,8.8+3.3*j);line(5.25+i*3.5,8.8+3.3*j);}
   move(8,15.5);line(16,15.5);break;
  case DGPulse:
   box(2,3,20,18,4);move(5,12.5);line(8,12.5);line(10.5,7.5);line(14,16.5);line(16,12.5);line(19,12.5);break;
  case DGDown:case DGUp:{
   CGFloat d=icon==DGDown?3:-3;move(5,12-d);line(12,12+d);line(19,12-d);p.lineWidth=2.3;break;
  }
  case DGAuto:
   move(3,19);line(14,8);line(16.5,10.5);line(5.5,21.5);[p closePath];
   move(11.5,10.5);line(14,13);move(7,3);line(7,8);move(4.5,5.5);line(9.5,5.5);
   move(19,2);line(19,6);move(17,4);line(21,4);move(19,15);line(19,20);move(16.5,17.5);line(21.5,17.5);break;
  case DGBolt:
   move(14,2);line(4,14);line(11,14);line(10,22);line(20,10);line(13,10);[p closePath];break;
  case DGTune:case DGScroll:
   for(int i=0;i<2;i++){
    CGFloat y=i?16:8,x=i?15:9;
    move(3,y);line(x-2.5,y);circle(x,y,2.5);move(x+2.5,y);line(21,y);
   }break;
  case DGHigh:
   box(1.5,4,21,16,3);p.lineWidth=1.6;
   move(5,9);line(5,15);move(9.5,9);line(9.5,15);move(5,12);line(9.5,12);
   move(13.5,9);line(13.5,15);line(15.5,15);[p addCurveToPoint:CGPointMake(15.5,9) controlPoint1:CGPointMake(20,15) controlPoint2:CGPointMake(20,9)];[p closePath];break;
  case DGFull:
   for(int i=-1;i<=1;i+=2)for(int j=-1;j<=1;j+=2){
    move(12+i*4,12+j*9);line(12+i*9,12+j*9);line(12+i*9,12+j*4);
   }box(8,8,8,8,1.5);break;
  case DGReverse:
   move(7,20);line(7,4);move(3,8);line(7,4);line(11,8);
   move(17,4);line(17,20);move(13,16);line(17,20);line(21,16);break;
  case DGZoom:
   circle(10.5,10.5,7.5);move(16,16);line(21,21);move(7.5,10.5);line(13.5,10.5);move(10.5,7.5);line(10.5,13.5);break;
  case DGReset:
   move(3,4);line(3,10);line(9,10);
   [p moveToPoint:CGPointMake(3.7,9)];[p addArcWithCenter:CGPointMake(12,12) radius:8.5 startAngle:3.5 endAngle:9 clockwise:YES];break;
  case DGHelp:
   circle(12,12,9.5);move(9,9);[p addCurveToPoint:CGPointMake(14,12) controlPoint1:CGPointMake(9,4.5) controlPoint2:CGPointMake(18,6.5)];
   [p addQuadCurveToPoint:CGPointMake(12,14.5) controlPoint:CGPointMake(12,13)];move(12,17.5);line(12,17.6);break;
  case DGCheck:move(5,12);line(10,17);line(19,7);p.lineWidth=3;break;
 }
 [p stroke];
 UIImage *image=[UIGraphicsGetImageFromCurrentImageContext() imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
 UIGraphicsEndImageContext();images[@(icon)]=image;return image;
}
static UIImageView *deckMark(DeckGlyph glyph,CGRect rect,UIColor *tint){
 UIImageView *mark=[[UIImageView alloc]initWithImage:deckGlyph(glyph)];
 mark.frame=rect;mark.tintColor=tint;mark.contentMode=UIViewContentModeScaleAspectFit;
 return mark;
}
