import glob,os,plistlib,subprocess,sys,datetime,pathlib
device=subprocess.check_output(['idevice_id','-l']).decode().splitlines()[0]
for f in sorted(glob.glob(os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*")),key=os.path.getmtime,reverse=True):
 p=plistlib.loads(subprocess.check_output(['security','cms','-D','-i',f]))
 ent=p['Entitlements']
 if not ent['application-identifier'].endswith('.local.guotao.macdeckmini2'):continue
 print('MacDeck profile expires',p['ExpirationDate'],'UTC, devices:',len(p['ProvisionedDevices']),'iPad included:',device in p['ProvisionedDevices'])
 if device not in p['ProvisionedDevices'] or p['ExpirationDate']<datetime.datetime.utcnow():continue
 pathlib.Path('build/Payload/MacDeck.app/embedded.mobileprovision').write_bytes(pathlib.Path(f).read_bytes())
 plistlib.dump({k:v for k,v in ent.items() if k in ('application-identifier','get-task-allow','com.apple.developer.team-identifier')},open('build/ent.plist','wb'))
 sys.exit(0)
sys.exit(1)
