#pragma once
#import <Cocoa/Cocoa.h>

// Only the Mac resolves filesystem paths. The iPad edits a numbered slot
// using an index from the most recent list in this paired session.
static NSArray<NSString *> *deckDefaultApps(void){
 return @[@"/System/Library/CoreServices/Finder.app",@"/System/Applications/Utilities/Terminal.app",
          @"/Applications/Visual Studio Code.app",@"/Applications/Google Chrome.app",
          @"/Applications/WeChat.app",@"/Applications/ChatGPT.app",@"/Applications/Xcode.app",
          @"/System/Applications/Utilities/Activity Monitor.app",@"/Applications/Termius.app",
          @"/Applications/Obsidian.app"];
}
static BOOL deckAppIndex(id value,NSUInteger count){
 return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID()
  &&[value unsignedIntegerValue]<count&&[value doubleValue]==[value unsignedIntegerValue];
}
static BOOL deckInstalled(NSString *path){
 if(![path isKindOfClass:NSString.class]||![path.pathExtension.lowercaseString isEqual:@"app"])return NO;
 NSBundle *bundle=[NSBundle bundleWithPath:path];
 return bundle.executablePath.length&&[NSFileManager.defaultManager isExecutableFileAtPath:bundle.executablePath];
}
static NSString *deckAppName(NSString *path){
 NSString *name=[NSFileManager.defaultManager displayNameAtPath:path];
 return [name.pathExtension.lowercaseString isEqual:@"app"]?name.stringByDeletingPathExtension:name;
}
static NSString *deckIcon(NSString *path,NSInteger size){
 NSImage *img=[NSWorkspace.sharedWorkspace iconForFile:path];
 CGImageRef cg=[img CGImageForProposedRect:NULL context:nil hints:nil];
 if(!cg)return @"";
 NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:NULL pixelsWide:size pixelsHigh:size bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
 CGContextDrawImage([NSGraphicsContext graphicsContextWithBitmapImageRep:rep].CGContext,CGRectMake(0,0,size,size),cg);
 return [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] base64EncodedStringWithOptions:0]?:@"";
}
static NSArray *deckAvailableApps(NSArray *slots){
 NSFileManager *fm=NSFileManager.defaultManager;
 NSMutableOrderedSet *paths=[NSMutableOrderedSet orderedSetWithArray:deckDefaultApps()];
 NSArray *roots=@[@"/Applications",@"/System/Applications",[@"~/Applications" stringByExpandingTildeInPath]];
 for(NSString *root in roots){
  NSDirectoryEnumerator *files=[fm enumeratorAtURL:[NSURL fileURLWithPath:root]
   includingPropertiesForKeys:@[NSURLIsSymbolicLinkKey] options:NSDirectoryEnumerationSkipsHiddenFiles|NSDirectoryEnumerationSkipsPackageDescendants errorHandler:nil];
  for(NSURL *url in files){
   if(files.level>=3)[files skipDescendants];
   if(![url.pathExtension.lowercaseString isEqual:@"app"])continue;
   [files skipDescendants];
   NSNumber *alias=nil;[url getResourceValue:&alias forKey:NSURLIsSymbolicLinkKey error:nil];
   if(!alias.boolValue)[paths addObject:url.path];
  }
 }
 [paths removeObjectsInArray:slots];
 [paths removeObject:NSBundle.mainBundle.bundlePath];
 NSMutableArray *choices=[NSMutableArray array];
 for(NSString *path in paths)@autoreleasepool{
  if(!deckInstalled(path))continue;
  [choices addObject:@{@"path":path,@"name":deckAppName(path),@"alias":path.lastPathComponent.stringByDeletingPathExtension}];
 }
 [choices sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
  return [a[@"name"] localizedStandardCompare:b[@"name"]];
 }];
 return choices;
}
@interface DeckLauncher:NSObject
@property NSUserDefaults *defaults;
@property NSMutableArray<NSString*> *slots;
@property NSString *revision,*listID;
@property NSArray<NSString*> *choices;
@end
@implementation DeckLauncher
-(instancetype)initWithDefaults:(NSUserDefaults*)defaults{
 if((self=[super init])){
  _defaults=defaults;
  NSArray *saved=[defaults stringArrayForKey:@"launcherSlots"];
  _slots=[NSMutableArray array];
  for(NSString *path in saved.count==10?saved:deckDefaultApps()){
   if(deckInstalled(path))[_slots addObject:path];
   else if(saved.count==10)[_slots addObject:@""];
  }
  while(_slots.count<10)[_slots addObject:@""];
  _revision=NSUUID.UUID.UUIDString;
 }
 return self;
}
-(NSDictionary*)snapshot{
 NSMutableArray *items=[NSMutableArray array];
 for(NSUInteger i=0;i<_slots.count;i++){
  NSString *path=_slots[i];
  if(!deckInstalled(path)){
   _slots[i]=@"";
   [items addObject:@{@"empty":@YES,@"name":@"添加应用",@"icon":@""}];
  }else [items addObject:@{@"name":deckAppName(path),@"icon":deckIcon(path,96)}];
 }
 return @{@"apps":items,@"launcher":_revision};
}
-(void)loadList:(NSString*)identifier completion:(void(^)(NSDictionary*))completion{
 if(![identifier isKindOfClass:NSString.class]||identifier.length!=36||[_listID isEqual:identifier])return;
 _listID=[identifier copy];_choices=nil;
 NSArray *slots=[_slots copy];
 NSString *revision=_revision;
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
  NSArray *available=deckAvailableApps(slots);
  NSMutableArray *items=[NSMutableArray array];
  NSUInteger bytes=0;
  for(NSDictionary *item in available)@autoreleasepool{
   if(![self.listID isEqual:identifier])return;
   NSString *icon=bytes<1800000?deckIcon(item[@"path"],48):@"";
   bytes+=icon.length;
   [items addObject:@{@"id":@(items.count),@"name":item[@"name"],@"alias":item[@"alias"],@"icon":icon}];
  }
  dispatch_async(dispatch_get_main_queue(),^{
   if(![self.listID isEqual:identifier]||![self.revision isEqual:revision])return;
   self.choices=[available valueForKey:@"path"];
   completion(@{@"appList":identifier,@"choices":items});
  });
 });
}
-(BOOL)edit:(NSDictionary*)d{
 if(![_revision isEqual:d[@"launcher"]]||!deckAppIndex(d[@"editSlot"],10))return NO;
 NSUInteger slot=[d[@"editSlot"] unsignedIntegerValue];
 NSString *path=@"";
 if(d[@"swap"]){
  if(!deckAppIndex(d[@"swap"],10)||!_slots[slot].length||d[@"remove"]||d[@"choice"])return NO;
  NSUInteger destination=[d[@"swap"] unsignedIntegerValue];
  if(destination==slot)return NO;
  [_slots exchangeObjectAtIndex:slot withObjectAtIndex:destination];
 }else if([d[@"remove"] isEqual:@YES]){
  if(d[@"choice"]||!_slots[slot].length)return NO;
 }else{
  if(![_listID isEqual:d[@"appList"]]||!deckAppIndex(d[@"choice"],_choices.count))return NO;
  path=_choices[[d[@"choice"] unsignedIntegerValue]];
  if(!deckInstalled(path)||[_slots containsObject:path])return NO;
 }
 if(!d[@"swap"])_slots[slot]=path;
 [_defaults setObject:_slots forKey:@"launcherSlots"];
 _revision=NSUUID.UUID.UUIDString;_choices=nil;_listID=nil;
 return YES;
}
@end
