#import <MultipeerConnectivity/MultipeerConnectivity.h>
static NSString *const service=@"macdeck-v1";
static void mainAsync(dispatch_block_t b){dispatch_async(dispatch_get_main_queue(),b);}
@interface Link:NSObject <MCSessionDelegate,MCNearbyServiceAdvertiserDelegate,MCNearbyServiceBrowserDelegate>
@property MCSession *session;
@property MCNearbyServiceAdvertiser *ad;
@property MCNearbyServiceBrowser *browser;
@property MCPeerID *pending;
@property NSMutableDictionary<MCPeerID*,NSNumber*> *candidates;
@property NSObject *invitation;
@property(copy) void (^message)(NSDictionary *);
@property(copy) void (^frame)(NSData *);
@property(copy) void (^status)(NSString *,BOOL);
@property(copy) void (^approve)(NSString *,NSString *,void(^)(BOOL));
@property NSString *pin;
@property dispatch_queue_t positions;
@property NSDictionary *latestPosition;
@property BOOL sendingPosition;
@end
@implementation Link
-(void)start:(NSString *)name host:(BOOL)host{
 _positions=dispatch_queue_create("deck.pointer",dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_USER_INTERACTIVE,0));
 MCPeerID *me=[[MCPeerID alloc]initWithDisplayName:name];
 _session=[[MCSession alloc]initWithPeer:me securityIdentity:nil encryptionPreference:MCEncryptionRequired];
 _session.delegate=self;
 if(host){
  NSString *boot=[NSString stringWithFormat:@"%.0f",NSDate.date.timeIntervalSince1970*1000];
  _ad=[[MCNearbyServiceAdvertiser alloc]initWithPeer:me discoveryInfo:@{@"video":@"1",@"boot":boot} serviceType:service];
  _ad.delegate=self; [_ad startAdvertisingPeer];
 }else{
  _browser=[[MCNearbyServiceBrowser alloc]initWithPeer:me serviceType:service];
  _browser.delegate=self; [_browser startBrowsingForPeers];
 }
}
-(void)invalidateBrowser{
 _browser.delegate=nil;[_browser stopBrowsingForPeers];_browser=nil;_pending=nil;_candidates=nil;
 _session.delegate=nil;[_session disconnect];_session=nil;
}
-(void)sendData:(NSData*)d{
 NSArray *p=_session.connectedPeers;
 if(p.count && d) [_session sendData:d toPeers:p withMode:MCSessionSendDataReliable error:nil];
}
// Only replaceable pointer positions travel on the unordered channel.
-(void)sendPosition:(NSDictionary*)obj{
 // Keep a single replaceable sample while the system is busy writing.
 MCSession *session=_session;
 @synchronized(self){
  _latestPosition=obj;
  if(_sendingPosition)return;
  _sendingPosition=YES;
 }
 dispatch_async(_positions,^{
  while(YES){@autoreleasepool{
   NSDictionary *sample;
   @synchronized(self){
    sample=self.latestPosition;self.latestPosition=nil;
    if(!sample||self.session!=session){self.sendingPosition=NO;return;}
   }
   NSArray *peers=session.connectedPeers;
   NSData *data=[NSJSONSerialization dataWithJSONObject:sample options:0 error:nil];
   if(peers.count&&data.length&&data.length<900)[session sendData:data toPeers:peers withMode:MCSessionSendDataUnreliable error:nil];
  }}
 });
}
-(void)send:(NSDictionary*)obj{[self sendData:[NSJSONSerialization dataWithJSONObject:obj options:0 error:nil]];}
-(void)advertiser:(MCNearbyServiceAdvertiser*)a didReceiveInvitationFromPeer:(MCPeerID*)p withContext:(NSData*)data invitationHandler:(void(^)(BOOL,MCSession*))reply{
 mainAsync(^{
  NSString *code=data.length==6?[[NSString alloc]initWithData:data encoding:NSASCIIStringEncoding]:nil;
  if(!self.approve||!code||[code rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location!=NSNotFound){reply(NO,nil);return;}
  NSObject *ticket=[NSObject new];
  self.invitation=ticket;
  self.approve(p.displayName,code,^(BOOL ok){
   if(self.invitation!=ticket){reply(NO,nil);return;}
   self.invitation=nil;
   if(!ok){reply(NO,nil);return;}
   // Each approved search gets a separate encrypted session. Retire only after consent.
   MCSession *old=self.session;
   self.session=[[MCSession alloc]initWithPeer:old.myPeerID securityIdentity:nil encryptionPreference:MCEncryptionRequired];
   self.session.delegate=self;
   old.delegate=nil;
   [old disconnect];
   MCSession *current=self.session;
   reply(YES,current);
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,40*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    if(self.session==current&&!current.connectedPeers.count&&!self.invitation){
     [current disconnect];self.status(@"连接超时，请在 iPad 重新搜索",NO);
    }
   });
  });
 });
}
// A cached Bonjour record can still point to a dead port after a Mac restart.
// Collect one short batch before committing to an invitation and showing a PIN.
-(void)browser:(MCNearbyServiceBrowser*)b foundPeer:(MCPeerID*)p withDiscoveryInfo:(NSDictionary*)i{
 mainAsync(^{
  if(b!=self.browser||self.pending||self.session.connectedPeers.count)return;
  NSString *boot=i[@"boot"];
  long long rank=[i[@"video"] isEqual:@"1"]?1:0;
  if([boot isKindOfClass:NSString.class]&&boot.length==13&&
     [boot rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location==NSNotFound)
   rank=boot.longLongValue;
  BOOL first=!self.candidates;
  if(first)self.candidates=[NSMutableDictionary dictionary];
  self.candidates[p]=@(rank);
  if(!first)return;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   if(b!=self.browser)return;
   NSDictionary *batch=self.candidates;self.candidates=nil;
   if(self.pending||self.session.connectedPeers.count||!batch.count)return;
   MCPeerID *best=nil;
   for(MCPeerID *candidate in batch)
    if(!best||[batch[candidate] compare:batch[best]]==NSOrderedDescending)best=candidate;
   self.pending=best;
   self.pin=[NSString stringWithFormat:@"%06u",arc4random_uniform(1000000)];
   self.status([NSString stringWithFormat:@"%@   ·   请在 Mac 核对   %@",best.displayName,self.pin],NO);
   [b invitePeer:best toSession:self.session withContext:[self.pin dataUsingEncoding:NSASCIIStringEncoding] timeout:90];
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,91*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    if(b==self.browser&&self.pending==best){self.pending=nil;self.status(@"连接超时，请重新搜索",NO);}
   });
  });
 });
}
-(void)browser:(MCNearbyServiceBrowser*)b lostPeer:(MCPeerID*)p{
 mainAsync(^{
  if(b!=self.browser)return;
  [self.candidates removeObjectForKey:p];
  if([self.pending isEqual:p]&&!self.session.connectedPeers.count){
   self.pending=nil;self.status(@"Mac 已离线，正在重新搜索…",NO);
  }
 });
}
-(void)advertiser:(MCNearbyServiceAdvertiser*)a didNotStartAdvertisingPeer:(NSError*)e{mainAsync(^{self.status(e.localizedDescription,NO);});}
-(void)browser:(MCNearbyServiceBrowser*)b didNotStartBrowsingForPeers:(NSError*)e{mainAsync(^{self.status(e.localizedDescription,NO);});}
-(void)session:(MCSession*)s peer:(MCPeerID*)p didChangeState:(MCSessionState)state{
 mainAsync(^{
  if(s!=self.session||state==MCSessionStateConnecting)return;
  if(self.browser&&self.pending&&![self.pending isEqual:p])return;
  self.pending=nil;
  BOOL on=state==MCSessionStateConnected;
  self.status(on?p.displayName:@"连接已断开",on);
 });
}
-(void)session:(MCSession*)s didReceiveData:(NSData*)d fromPeer:(MCPeerID*)p{
 if(!d.length||d.length>3000000)return;
 if(((unsigned char*)d.bytes)[0]==255||((unsigned char*)d.bytes)[0]=='V'||((unsigned char*)d.bytes)[0]=='S'){if(self.frame)mainAsync(^{if(s==self.session)self.frame(d);});return;}
 id obj=[NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
 if([obj isKindOfClass:NSDictionary.class])mainAsync(^{if(s==self.session)self.message(obj);});
}
-(void)session:(MCSession*)s didReceiveStream:(NSInputStream*)st withName:(NSString*)n fromPeer:(MCPeerID*)p{}
-(void)session:(MCSession*)s didStartReceivingResourceWithName:(NSString*)n fromPeer:(MCPeerID*)p withProgress:(NSProgress*)pr{}
-(void)session:(MCSession*)s didFinishReceivingResourceWithName:(NSString*)n fromPeer:(MCPeerID*)p atURL:(NSURL*)u withError:(NSError*)e{}
@end
