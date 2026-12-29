#import <Cocoa/Cocoa.h>
#import <CoreImage/CoreImage.h>
#import "Motion.h"
int main(void){
 DeckQuality q={2,0,0,0};
 for(int i=0;i<48;i++)assert(deckAdapt(&q,0,i/24.,.025,NO)==2);
 assert(deckAdapt(&q,0,4.1,.03,NO)==3);
 assert(deckAdapt(&q,0,5.5,.35,NO)==3);
 assert(deckAdapt(&q,0,5.6,.04,NO)==3);
 for(int i=0;i<4;i++)deckAdapt(&q,0,6+.14*i,.14,NO);
 assert(q.level==2);
 for(int i=0;i<5;i++)assert(deckAdapt(&q,0,6.6+i*.05,.03,YES)==2);
 assert(deckAdapt(&q,0,8,.02,YES)==1);
 for(int i=0;i<120;i++)assert(deckAdapt(&q,3,9+i,.25,YES)==3);
 assert(q.level==1);
 for(int i=0;i<36;i++)deckAdapt(&q,0,130+i*.05,.04,NO);
 assert(q.level==2);
 for(int i=0;i<100;i++)deckAdapt(&q,0,132+i*.05,.08,NO);
 assert(q.level==2);
 assert(deckWidth(4)==2048&&deckRate(4)==14000000&&deckAdapt(&q,4,140,.2,YES)==4);
 assert(deckWidth(3)==1600&&deckRate(3)==8500000);
 puts("PASS network slowdown, decoder pressure, recovery, jitter, manual mode");
}
