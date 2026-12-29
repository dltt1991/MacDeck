#import <ApplicationServices/ApplicationServices.h>

// Only ask for focus metadata. Never read the field's contents or the clipboard.
static id deckAX(AXUIElementRef element,CFStringRef name){
 CFTypeRef value=NULL;
 if(!element||AXUIElementCopyAttributeValue(element,name,&value)!=kAXErrorSuccess)return nil;
 return CFBridgingRelease(value);
}
static id deckFocus(pid_t pid){
 AXUIElementRef app=AXUIElementCreateApplication(pid);
 AXUIElementSetMessagingTimeout(app,.12);
 id value=deckAX(app,kAXFocusedUIElementAttribute);
 CFRelease(app);
 if(!value||CFGetTypeID((__bridge CFTypeRef)value)!=AXUIElementGetTypeID())return nil;
 AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)value,.12);
 return value;
}
static BOOL deckEditable(id value,CGPoint point,BOOL manual){
 if(!value)return manual;
 AXUIElementRef field=(__bridge AXUIElementRef)value;
 if([deckAX(field,kAXSubroleAttribute) isEqual:@"AXSecureTextField"])return NO;
 if(manual)return YES;
 NSString *role=deckAX(field,kAXRoleAttribute);
 if([deckAX(field,kAXEnabledAttribute) isEqual:@NO])return NO;
 BOOL ordinary=[@[@"AXTextField",@"AXTextArea",@"AXComboBox",@"AXSearchField"] containsObject:role?:@""];
 Boolean writable=false;
 AXUIElementIsAttributeSettable(field,kAXValueAttribute,&writable);
 if(!ordinary&&![deckAX(field,CFSTR("AXEditable")) isEqual:@YES]&&
    !(writable&&deckAX(field,kAXSelectedTextRangeAttribute)))return NO;
 id pos=deckAX(field,kAXPositionAttribute),size=deckAX(field,kAXSizeAttribute);
 CGRect r=CGRectZero;
 if(pos&&size&&CFGetTypeID((__bridge CFTypeRef)pos)==AXValueGetTypeID()&&CFGetTypeID((__bridge CFTypeRef)size)==AXValueGetTypeID()&&
    AXValueGetValue((__bridge AXValueRef)pos,kAXValueCGPointType,&r.origin)&&
    AXValueGetValue((__bridge AXValueRef)size,kAXValueCGSizeType,&r.size)&&!CGRectIsEmpty(r))
  return CGRectContainsPoint(CGRectInset(r,-6,-6),point);
 return YES;
}
// WeChat 4.x can draw the entire conversation in one window with no AX editor.
// Use global display points (including negative origins), never video pixels.
static BOOL deckComposerPoint(CGRect window,CGPoint point,BOOL iBeam){
 if(window.size.width<640||window.size.height<440||!CGRectContainsPoint(window,point))return NO;
 CGFloat left=point.x-window.origin.x,right=CGRectGetMaxX(window)-point.x;
 CGFloat bottom=CGRectGetMaxY(window)-point.y;
 if(left<MIN(360,MAX(280,window.size.width*.32))||right<12||bottom<10)return NO;
 if(right<130&&bottom<50)return NO; // send button
 // A text cursor also identifies a vertically expanded composer.
 return bottom<=(iBeam?MIN(300,window.size.height*.45):MIN(115,window.size.height*.20));
}
static BOOL deckDrawnContainer(id field){
 if(!field)return YES;
 AXUIElementRef el=(__bridge AXUIElementRef)field;
 if([deckAX(el,kAXSubroleAttribute) isEqual:@"AXSecureTextField"]||
    [deckAX(el,kAXEnabledAttribute) isEqual:@NO])return NO;
 NSString *role=deckAX(el,kAXRoleAttribute);
 return [@[@"AXWindow",@"AXGroup",@"AXUnknown",@"AXApplication"] containsObject:role?:@""];
}
// Pin fallback typing to the same front window even when AX reports nil focus.
static CGWindowID deckFrontWindow(pid_t pid,CGRect *bounds){
 NSArray *windows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID));
 for(NSDictionary *w in windows){
  if([w[(id)kCGWindowOwnerPID] intValue]!=pid||[w[(id)kCGWindowLayer] intValue]!=0||
     [w[(id)kCGWindowAlpha] doubleValue]<=0)continue;
  NSDictionary *rect=w[(id)kCGWindowBounds];
  if(!rect||!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)rect,bounds))return 0;
  return [w[(id)kCGWindowNumber] unsignedIntValue];
 }
 return 0;
}
static void deckKey(pid_t pid,CGKeyCode key,NSString *text){
 UniChar chars[20];
 if(text.length>20)return;
 if(text)[text getCharacters:chars range:NSMakeRange(0,text.length)];
 CGEventRef down=CGEventCreateKeyboardEvent(NULL,key,true),up=CGEventCreateKeyboardEvent(NULL,key,false);
 if(down&&up){
  CGEventSetFlags(down,0);CGEventSetFlags(up,0);
  if(text){CGEventKeyboardSetUnicodeString(down,text.length,chars);CGEventKeyboardSetUnicodeString(up,text.length,chars);}
  CGEventPostToPid(pid,down);CGEventPostToPid(pid,up);
 }
 if(down)CFRelease(down);if(up)CFRelease(up);
}
static void deckType(pid_t pid,NSString *text,NSString *key){
 if(key){
  NSNumber *code=@{@"delete":@51,@"return":@36,@"left":@123,@"right":@124,@"tab":@48}[key];
  if(code)deckKey(pid,code.unsignedShortValue,nil);
  return;
 }
 for(NSUInteger i=0;i<text.length;){
  unichar ch=[text characterAtIndex:i];
  if(ch<32||ch==127){
   if(ch==10||ch==13)deckKey(pid,36,nil);
   else if(ch==9)deckKey(pid,48,nil);
   i++;if(ch==13&&i<text.length&&[text characterAtIndex:i]==10)i++;
   continue;
  }
  NSUInteger j=i;
  while(j<text.length&&j-i<20){
   ch=[text characterAtIndex:j];
   if(ch<32||ch==127)break;
   if(CFStringIsSurrogateHighCharacter(ch)&&j-i==19)break;
   j++;
  }
  deckKey(pid,0,[text substringWithRange:NSMakeRange(i,j-i)]);i=j;
 }
}
