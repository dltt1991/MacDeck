#import "DeckLauncher.h"
int main(){@autoreleasepool{
 NSString *suite=[@"test.MacDeck." stringByAppendingString:NSUUID.UUID.UUIDString];
 NSUserDefaults *prefs=[[NSUserDefaults alloc]initWithSuiteName:suite];
 DeckLauncher *model=[[DeckLauncher alloc]initWithDefaults:prefs];
 NSArray *orig=[model.slots copy];
 assert(orig.count==10&&[orig[0] length]);
 assert(([model edit:@{@"editSlot":@0,@"swap":@1,@"launcher":model.revision}]));
 assert([model.slots[0] isEqual:orig[1]]&&[model.slots[1] isEqual:orig[0]]);
 model=[[DeckLauncher alloc]initWithDefaults:prefs];
 assert([model.slots[1] isEqual:orig[0]]);
 assert((![model edit:@{@"editSlot":@0,@"swap":@10,@"launcher":model.revision}]));
 assert(([model edit:@{@"editSlot":@1,@"swap":@0,@"launcher":model.revision}]));
 NSDictionary *first=model.snapshot;
 assert([first[@"apps"] count]==10);
 assert((![model edit:@{@"editSlot":@0.5,@"remove":@YES,@"launcher":model.revision}]));
 assert((![model edit:@{@"editSlot":@10,@"remove":@YES,@"launcher":model.revision}]));
 assert(([model edit:@{@"editSlot":@0,@"remove":@YES,@"launcher":model.revision}]));
 assert((![model edit:@{@"editSlot":@1,@"remove":@YES,@"launcher":first[@"launcher"]}]));
 assert([model.snapshot[@"apps"][0][@"empty"] boolValue]&&[model.slots[1] isEqual:orig[1]]);
 model=[[DeckLauncher alloc]initWithDefaults:prefs];
 assert(!model.slots[0].length&&[model.slots[1] isEqual:orig[1]]);
 assert(([model edit:@{@"editSlot":@1,@"swap":@0,@"launcher":model.revision}]));
 assert(!model.slots[1].length&&[model.slots[0] isEqual:orig[1]]);
 assert(([model edit:@{@"editSlot":@0,@"swap":@1,@"launcher":model.revision}]));
 __block NSDictionary *result=nil;NSDate *start=NSDate.date;
 NSString *token=NSUUID.UUID.UUIDString;
 [model loadList:token completion:^(NSDictionary *d){result=d;}];
 while(!result&&-start.timeIntervalSinceNow<25)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
 NSUInteger idx=[model.choices indexOfObject:orig[0]];
 assert(result&&idx!=NSNotFound&&[result[@"choices"] count]==model.choices.count);
 NSUInteger bytes=[NSJSONSerialization dataWithJSONObject:result options:0 error:nil].length;
 printf("Catalog %lu apps, %lu bytes, %.2fs\n",model.choices.count,bytes,-start.timeIntervalSinceNow);
 assert(bytes<3000000&&!result[@"choices"][idx][@"path"]);
 for(id bad in @[@YES,@(-1),@(model.choices.count),@"/Applications/Unknown.app"])
  assert((![model edit:@{@"editSlot":@0,@"choice":bad,@"appList":token,@"launcher":model.revision}]));
 assert(([model edit:@{@"editSlot":@0,@"choice":@(idx),@"appList":token,@"launcher":model.revision}]));
 assert([model.slots isEqual:orig]);
 assert((![model edit:@{@"editSlot":@1,@"choice":@(idx),@"appList":token,@"launcher":model.revision}]));
 model.choices=@[orig[0]];model.listID=token;
 assert((![model edit:@{@"editSlot":@1,@"choice":@0,@"appList":token,@"launcher":model.revision}]));
 for(int i=0;i<10;i++)if(model.slots[i].length)assert(([model edit:@{@"editSlot":@(i),@"remove":@YES,@"launcher":model.revision}]));
 model=[[DeckLauncher alloc]initWithDefaults:prefs];
 for(NSDictionary *item in model.snapshot[@"apps"])assert([item[@"empty"] boolValue]);
 [prefs removePersistentDomainForName:suite];
 puts("PASS ten fixed slots, swap, move to empty, deletion, reload, app catalog, restore, stale edits, invalid inputs, all empty");
}}
