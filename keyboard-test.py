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
 p=Path('Mac.m');s=p.read_text().replace('@"display":@(_screen.sourceID)','@"display":@77').replace('@"touchOK":@([self touchAllowed])','@"touchOK":@YES').replace('@"motion":@YES','@"motion":@NO')
 s=s.replace(' if(d[@"insert"]||d[@"key"]){',""" if(d[@"touch"]||d[@"keyboardRequest"]){
  if([d[@"keyboardProbe"] boolValue]||d[@"keyboardRequest"]){
   [_link send:@{@"keyboard":@YES,@"token":d[@"seq"],@"display":d[@"display"],@"generation":d[@"generation"]}];
   fprintf(stderr,"TEST OPEN\\n");
  }
  return;
 }
 if(d[@"keyboardEnd"]){fprintf(stderr,"TEST CLOSE\\n");return;}
 if(d[@"insert"]||d[@"key"]){
  NSString *kind=[d[@"insert"] isEqual:@"你好"]?@"ZH":[d[@"insert"] isEqual:@"Ab"]?@"EN":[d[@"insert"] isEqual:@"\\n"]?@"ENTER":[d[@"key"] isEqual:@"delete"]?@"DELETE":@"UNEXPECTED";
  fprintf(stderr,"TEST %s\\n",kind.UTF8String);return;
 }
 if(d[@"insert"]||d[@"key"]){""")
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
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert([self canTouch],@"touch");
   [self sendTouch:@"tap" point:CGPointMake(420,300) delta:CGPointZero];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.editor.isFirstResponder,@"keyboard");
   [self.editor setMarkedText:@"nihao" selectedRange:NSMakeRange(5,0)];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.editor.markedTextRange,@"marked");
   [self.editor insertText:@"你好"];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(!self.coveredHeight||CGRectGetMaxY(self.board.frame)<=self.view.bounds.size.height-self.coveredHeight+1,@"keyboard overlap");
   [self.editor insertText:@"Ab"];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   [self.editor deleteBackward];[self.editor insertText:@"\\n"];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,7*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   [self openDrawer];NSCAssert(!self.editor.isFirstResponder,@"hide on drawer");
   [self.keyboardButton sendActionsForControlEvents:UIControlEventTouchUpInside];
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   NSCAssert(self.editor.isFirstResponder,@"manual keyboard");
   [self toggle];NSCAssert(!self.editor.isFirstResponder,@"closed");
  });
 }
 if(d[@"wait"])''')
 p.write_text(s)
 os.environ['MAC_SIGN']='-';call('bash','build.sh')
 host=Path('build/MacDeck.app')
 call('sips','-s','format','jpeg','-z','768','1024','icon.png','--out',str(host/'Contents/Resources/fixture.jpg'))
 call('codesign','-f','-s','-',str(host))
 proc=sp.Popen([str(host/'Contents/MacOS/MacDeck')],stderr=open(base/"build/typing.log","w"))
 try:
  ctl('install','build/sim/MacDeck.app')
  ctl('launch',bundle,'-lightMode','NO')
  for _ in range(170):
   if 'TEST ZH' in (base/'build/typing.log').read_text():break
   time.sleep(.1)
  for delay,name in [(0,'Keyboard'),(6,'KeyboardDone')]:
   time.sleep(delay)
   ctl('io','screenshot','shot.png')
   call('sips','-Z','690','shot.png','--out',str(base/'build'/f'{name}.png'))
 finally:
  proc.terminate();proc.wait()
  sp.run(['xcrun','simctl','terminate',sim,bundle])
  ctl('install',str(base/'build/sim/MacDeck.app'))

 events=[l for l in (base/'build/typing.log').read_text().splitlines() if l.startswith('TEST ')]
 assert events==['TEST OPEN','TEST ZH','TEST EN','TEST DELETE','TEST ENTER','TEST CLOSE','TEST OPEN','TEST CLOSE'],events
 print("PASS keyboard focus, Chinese composition, English, delete, return, manual and dismissal")
