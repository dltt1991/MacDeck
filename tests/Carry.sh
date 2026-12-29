set -eu
sed '/^int main()/,$d' Mac.m |sed 's/CGDisplayBounds(/mockBounds(/g;s/CGDisplayIsActive(target)/YES/g;s/CGDisplayIsInMirrorSet(target)/NO/g;s/@interface Host:NSObject/static CGRect mockBounds(CGDirectDisplayID d){return d==55?CGRectMake(-1024,0,1024,768):CGRectMake(0,0,1470,956);}\
@interface Host:NSObject/' >build/carry.m
cat >>build/carry.m <<'OBJC'
@interface VirtualMock:NSObject
@end
@implementation VirtualMock
-(CGDirectDisplayID)displayID{return 55;}
-(NSArray*)connectedPeers{return @[@1];}
@end
@interface CaptureMock:Screen
@end
@implementation CaptureMock
-(void)selectPrimary:(BOOL)main{self.generation++;self.primaryID=main?CGMainDisplayID():0;}
@end
@interface MockLink:Link
@end
@implementation MockLink
-(void)sendData:(NSData*)packet{}
@end
@interface HostMock:Host
@end
@implementation HostMock
-(void)tick{}
-(BOOL)touchAllowed{return YES;}
-(BOOL)validDisplay{return YES;}
@end
OBJC
sed -n '/^@interface Probe/,/^int main()/{ /^int main()/!p; }' tests/PointerTests.m >>build/carry.m
cat >>build/carry.m <<'OBJC'
int main(){@autoreleasepool{
 Host *h=[HostMock new];Probe *p=[Probe new];h.pointer=p;h.online=h.confirmed=YES;
 h.lastReceipt=NSProcessInfo.processInfo.systemUptime;h.link=[MockLink new];h.link.session=(id)[VirtualMock new];
 h.screen=[CaptureMock new];h.screen.monitor=(id)[VirtualMock new];h.screen.jpeg=[@"x" dataUsingEncoding:NSUTF8StringEncoding];
 for(int i=0;i<2;i++){
 NSNumber *a=@(h.screen.sourceID),*gen=@(h.screen.generation);
 [h receive:@{@"touch":@"down",@"display":a,@"generation":gen,@"seq":@(10*i+1),@"x":@.5,@"y":@.5}];
 assert(p.held);
 [h receive:@{@"showMain":@(!i),@"carry":@(10*i+3),@"display":a,@"generation":gen,@"x":@.22,@"y":@.5}];
 assert(p.held&&p.leftDowns==i+1&&p.type==kCGEventLeftMouseDragged&&(i?p.position.x<0:p.position.x>0));
 [h receive:@{@"touch":@"drag",@"seq":@(10*i+2),@"display":a,@"generation":gen,@"x":@.4,@"y":@.5}];
 [h receive:@{@"localCursor":@YES,@"display":@(h.screen.sourceID),@"generation":@(h.screen.generation)}];
 assert(p.held);
 if(i)[h receive:@{@"dropCarry":@13}];
 else [h receive:@{@"touch":@"up",@"seq":@4,@"display":@(h.screen.sourceID),@"generation":@(h.screen.generation),@"x":@.3,@"y":@.5}];
 assert(!p.held&&p.type==kCGEventLeftMouseUp);
 }
 h.motion=[Motion new];h.segmented=YES;h.currentLevel=h.quality=2;
 h.activeUntil=NSProcessInfo.processInfo.systemUptime+8;
 h.screen.jpeg=[NSMutableData dataWithLength:32768];h.screen.serial=h.screen.jpegSerial=h.encoded=4;
 h.lastInput=0;[h pumpFrame];NSUInteger first=h.transferID;
 assert(h.stillParts && h.partOffset==24576 && h.stillSent==0);
 [h receive:@{@"touch":@"tap",@"seq":@30,@"display":@(h.screen.sourceID),@"generation":@(h.screen.generation),@"x":@.5,@"y":@.5}];
 assert(!h.stillParts);h.lastInput=0;[h pumpFrame];
 assert(h.stillParts && h.transferID!=first);
 [h receive:@{@"stillAck":@(first),@"offset":@8192}];assert(h.partAck==0);
 [h receive:@{@"stillAck":@(h.transferID),@"offset":@8192}];assert(h.partOffset==32768);
 [h receive:@{@"stillAck":@(h.transferID),@"offset":@32768}];assert(!h.stillParts&&h.stillSent==4);
 puts("PASS interrupted still retry and stale ACK rejection");
 puts("PASS host drag across displays, stale motion, release on new display, release in transit");
}}
OBJC
eval "$(grep '^clang .*Mac.m' build.sh |sed 's@ Mac.m @ -I. build/carry.m @;s@ -o .*@ -o build/carry@')"
build/carry
