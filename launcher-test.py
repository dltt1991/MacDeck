from pathlib import Path
import tempfile,shutil,subprocess as sp,time,secrets,os
base=Path.cwd()
sim=os.getenv('SIMULATOR_ID','booted')
bundle='local.guotao.macdeckmini2'
def call(*args):
 sp.run(args,check=True)
def ctl(*args):call('xcrun','simctl',args[0],sim,*args[1:])
with tempfile.TemporaryDirectory() as tmp:
 os.chdir(tmp)
 for f in ['Mac.m','DeckStyle.h','DeckPointer.h','DeckTyping.h','DeckLauncher.h','DeckPicker.h','DeckGlyphs.h','Motion.h','Player.h','Screen.h','Pad.m','Link.h','Pad.plist','Mac.plist','icon.png','build.sh','decoder-build.sh']:shutil.copy2(base/f,f)
 call('bash',str(base/'decoder-build.sh'))
 Path('build').mkdir(exist_ok=True)
 shutil.copytree(base/'build/decoder','build/decoder')
 service='deck'+secrets.token_hex(5)
 pin=secrets.randbelow(900000)+100000
 for f in ['Link.h','Mac.plist','Pad.plist']:
  p=Path(f);p.write_text(p.read_text().replace('macdeck-v1',service).replace('local.guotao.macdeck.host','local.guotao.'+service).replace('arc4random_uniform(1000000)',str(pin)))
 # Ephemeral host identity and defaults. Never open a real application.
 p=Path('Mac.m');s=p.read_text().replace('Host *h=weak;',f'decision([code isEqualToString:@"{pin}"]);return;Host *h=weak;',1)
 s=s.replace('@"screen":@(_screen.jpeg.length>0)','@"screen":@YES').replace('@"motion":@YES','@"motion":@NO')
 s=s.replace(' if([d[@"launch"]', ''' if(d[@"frame"]){[_link send:@{@"wait":@1}];return;}
 if(d[@"test"]){fprintf(stderr,"STEP %s\\n",[d[@"test"] UTF8String]);return;}
 if(d[@"launch"]){fprintf(stderr,"UNEXPECTED LAUNCH\\n");return;}
 if([d[@"launch"]''')
 p.write_text(s)
 p=Path('Pad.m');s=p.read_text().replace('@interface Deck:UIViewController','''
@interface TestPress:UILongPressGestureRecognizer
@property UIGestureRecognizerState phase;
@property UIView *tile;
@property CGPoint location;
@end
@implementation TestPress
-(UIGestureRecognizerState)state{return _phase;}
-(UIView*)view{return _tile;}
-(CGPoint)locationInView:(UIView*)view{return _location;}
@end
@interface Deck:UIViewController''')
 s=s.replace('-(void)poll{','''
-(void)pressFrom:(NSInteger)from to:(NSInteger)dest{
 TestPress *press=[TestPress new];press.tile=_tiles[from];
 press.location=[press.tile.superview convertPoint:press.tile.center toView:_board];
 press.phase=UIGestureRecognizerStateBegan;[self tilePress:press];
 NSCAssert(_lifted==press.tile&&_picker&&!_picker.userInteractionEnabled,@"pickup");
 if(from!=dest){
  press.location=dest<0?CGPointMake(220,150):[_tiles[dest].superview convertPoint:_tiles[dest].center toView:_board];
  press.phase=UIGestureRecognizerStateChanged;[self tilePress:press];
 }
 press.phase=UIGestureRecognizerStateEnded;[self tilePress:press];
 NSCAssert(!_lifted&&!_ghost,@"release");
}
-(void)checkLauncher{
 static int stage;static double after;static NSString *first,*second;
 double now=NSProcessInfo.processInfo.systemUptime;
 if(!_connected||!_ready||_tiles.count!=10||_savingSlots||now<after)return;
 switch(stage){
 case 0:
  first=_tiles[0].accessibilityLabel;second=_tiles[1].accessibilityLabel;
  [self pressFrom:0 to:-1];NSCAssert(!_picker&&!_savingSlots,@"off-grid drop");
  [self pressFrom:0 to:1];break;
 case 1:
  NSCAssert([_tiles[1].accessibilityLabel isEqual:first]&&[_tiles[0].accessibilityLabel isEqual:second],@"swap");
  [self pressFrom:1 to:1];NSCAssert(_picker.userInteractionEnabled&&!_picker.table,@"edit menu");
  [_link send:@{@"test":@"Menu"}];after=now+2;break;
 case 2:[_picker removeSlot];break;
 case 3:
  NSCAssert([_tiles[1] viewWithTag:803],@"empty stays");
  [self pressFrom:0 to:1];break;
 case 4:
  NSCAssert([_tiles[0] viewWithTag:803]&&[_tiles[1].accessibilityLabel isEqual:second],@"move");
  [_link send:@{@"test":@"Empty"}];after=now+2;break;
 case 5:[_tiles[0] sendActionsForControlEvents:UIControlEventTouchUpInside];break;
 case 6:
  if(!_picker.items)return;
  [_picker.filter becomeFirstResponder];_picker.filter.text=@"finder";[_picker refresh];NSCAssert(_picker.matches.count,@"Finder");
  [_link send:@{@"test":@"Search"}];after=now+4;break;
 case 7:
  [_picker tableView:_picker.table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];break;
 case 8:
  NSCAssert([_tiles[0].accessibilityLabel isEqual:first],@"add");
  _theme.selectedSegmentIndex=0;[self applyTheme];
  [self toggle];[self openDrawer];after=now+.5;break;
 case 9:
  [self pressFrom:1 to:0];break;
 case 10:
  NSCAssert([_tiles[0].accessibilityLabel isEqual:second]&&_tiles[0].superview==_drawer,@"drawer swap");
  [self pressFrom:0 to:0];[_picker choose];break;
 case 11:
  if(!_picker.items)return;
  NSCAssert(_picker.items.count,@"list");[_link send:@{@"test":@"Picker"}];after=now+2;break;
 case 12:
  [_picker tableView:_picker.table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];break;
 case 13:
  NSCAssert(![_tiles[0].accessibilityLabel isEqual:second]&&![_tiles[0] viewWithTag:803],@"replace");
  [self pressFrom:0 to:0];[_picker removeSlot];break;
 case 14:
  NSCAssert(!_drawer.hidden&&[_tiles[0] viewWithTag:803],@"drawer empty");
  [_link send:@{@"test":@"Drawer"}];after=now+2;break;
 case 15:
  [self closeDrawer];for(UIButton *b in _tiles)NSCAssert(b.hidden,@"collapse");
  [_link send:@{@"test":@"PASS"}];break;
 default:return;
 }
 stage++;
}
-(void)poll{
 [self checkLauncher];''')
 p.write_text(s)
 os.environ['MAC_SIGN']='-';call('bash','build.sh')
 log=base/'build/launcher.log'
 proc=sp.Popen(['build/MacDeck.app/Contents/MacOS/MacDeck'],stderr=open(log,'w'))
 try:
  ctl('install','build/sim/MacDeck.app')
  ctl('launch',bundle,'-lightMode','NO')
  for step in ['Menu','Empty','Search','Picker','Drawer','PASS']:
   for _ in range(180):
    events=log.read_text(errors='replace')
    assert 'UNEXPECTED LAUNCH' not in events
    if 'STEP '+step in events:break
    time.sleep(.1)
   else:raise RuntimeError('No '+step)
   if step!='PASS':
    time.sleep(2.6 if step=='Search' else .35)
    ctl('io','screenshot','shot.png')
    call('sips','-r','-90','-Z','700','shot.png','--out',str(base/'build'/('Launcher'+step+'.png')))
  print("PASS dashboard and drawer: drag, cancel, held menu, deletion, empty slot, search, add, replace")
 finally:
  proc.terminate();proc.wait()
  sp.run(['xcrun','simctl','terminate',sim,bundle])
  ctl('install',str(base/'build/sim/MacDeck.app'))
