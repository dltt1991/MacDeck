#import <Cocoa/Cocoa.h>
#import "Link.h"
@interface BrowserStub:NSObject
@property int invites;
@property MCPeerID *chosen;
@end
@implementation BrowserStub
-(void)invitePeer:(MCPeerID*)peer toSession:(MCSession*)s withContext:(NSData*)ctx timeout:(NSTimeInterval)t{
 assert(ctx.length==6);_invites++;_chosen=peer;
}
-(void)stopBrowsingForPeers{}
-(void)setDelegate:(id)obj{}
@end
static void spin(double t){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:t]];}
int main(){@autoreleasepool{
 MCPeerID *old=[[MCPeerID alloc]initWithDisplayName:@"MacDeck · Mac"];
 MCPeerID *recent=[[MCPeerID alloc]initWithDisplayName:@"MacDeck · Mac"];
 MCPeerID *gone=[[MCPeerID alloc]initWithDisplayName:@"MacDeck · Mac"];
 BrowserStub *stub=[BrowserStub new];
 Link *link=[Link new];link.browser=(id)stub;
 link.status=^(NSString *s,BOOL on){assert(!on);};
 [link browser:(id)stub foundPeer:old withDiscoveryInfo:@{@"video":@"1"}];
 spin(.1);assert(!stub.invites);
 [link browser:(id)stub foundPeer:recent withDiscoveryInfo:@{@"video":@"1",@"boot":@"1798550000234"}];
 [link browser:(id)stub foundPeer:gone withDiscoveryInfo:@{@"boot":@"1798550000334"}];
 [link browser:(id)stub lostPeer:gone];
 [link browser:(id)stub foundPeer:old withDiscoveryInfo:@{@"boot":@"1798550000111"}];
 spin(1.7);assert(stub.invites==1&&[stub.chosen isEqual:recent]);
 [link invalidateBrowser];
 [link browser:(id)stub foundPeer:old withDiscoveryInfo:nil];spin(.1);assert(!link.pending);
 link.browser=(id)stub;
 [link browser:(id)stub foundPeer:recent withDiscoveryInfo:nil];spin(.1);
 [link invalidateBrowser];spin(1.7);assert(stub.invites==1);
 puts("PASS stale Bonjour peers, newest host, removed peer, duplicate and cancelled discovery");
}}
