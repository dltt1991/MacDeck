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
 p=Path('Mac.m');s=p.read_text()
 s=s.replace('Host *h=weak;',f'decision([code isEqualToString:@"{pin}"]);return;Host *h=weak;',1)
 s=s.replace('@"screen":@(_screen.jpeg.length>0)','@"screen":@YES')
 s=s.replace(' if([d[@"launch"]', ''' if(d[@"frame"]){[_link sendData:[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"fixture" ofType:@"jpg"]]];return;}
 if(d[@"launch"]){[_link send:@{@"result":@"success"}];return;}
 if([d[@"launch"]''')
 p.write_text(s)
 p=Path('Pad.m');s=p.read_text().replace(' if(d[@"wait"])', ''' if(_ready && _tiles.count==10 && !_viewing && !_opened){
  [self toggle];NSCAssert(_drawer.hidden&&!_floating.hidden,@"collapsed");for(UIButton *tile in _tiles)NSCAssert(tile.hidden,@"tile visible");
  [self positionLauncher:CGPointMake(1050,-12)];NSCAssert(_floating.center.x==982&&_floating.center.y==42,@"bounds");
  [self positionLauncher:CGPointMake(949,629)];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.display.image,@"frame missing");
   [self.floating sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(!self.drawer.hidden && self.floating.hidden,@"expand");for(UIButton *tile in self.tiles)NSCAssert(!tile.hidden && tile.superview==self.drawer,@"missing tile");
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,9*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   [self.tiles[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(self.viewing && self.drawer.hidden && !self.floating.hidden,@"launch collapse");for(UIButton *tile in self.tiles)NSCAssert(tile.hidden,@"visible on collapse");
   [self openDrawer];[self back:nil];NSCAssert(self.drawer.hidden && self.viewing,@"tap outside");
   [self openDrawer];[self.returnButton sendActionsForControlEvents:UIControlEventTouchUpInside];
   NSCAssert(!self.viewing && self.drawer.hidden && self.floating.hidden,@"return");
   self.notice.text=@"PASS";
  });
 }
 if(d[@"wait"])''')
 p.write_text(s)
 call('bash','build.sh')
 host=Path('build/MacDeck.app')
 call('sips','-s','format','jpeg','-z','768','1024','icon.png','--out',str(host/'Contents/Resources/fixture.jpg'))
 call('codesign','-f','-s','-',str(host))
 proc=sp.Popen([str(host/'Contents/MacOS/MacDeck')],stderr=sp.DEVNULL)
 try:
  ctl('install','build/sim/MacDeck.app')
  ctl('launch',bundle,'-lightMode','NO')
  for delay,name in [(3,'Collapsed'),(4,'Expanded'),(5,'Returned')]:
   time.sleep(delay)
   ctl('io','screenshot','shot.png')
   call('sips','-r','-90','-Z','690','shot.png','--out',str(base/'build'/f'{name}.png'))
 finally:
  proc.terminate();proc.wait()
  ctl('terminate',bundle)
  ctl('install',str(base/'build/sim/MacDeck.app'))
