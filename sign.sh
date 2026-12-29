#!/bin/bash
set -eu
cd "$(dirname "$0")"
team=$(python3 - <<'PY'
import glob,os,plistlib,subprocess
teams=set()
for f in glob.glob(os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*")):
 p=plistlib.loads(subprocess.check_output(['security','cms','-D','-i',f]))
 if p.get("LocalProvision"):teams.add(p["TeamIdentifier"][0])
assert len(teams)==1
print(teams.pop())
PY
)
device=$(idevice_id -l | head -1)
test "$(ideviceinfo -u "$device" -k ProductType)" = iPad4,4
xcodebuild -project MacDeck.xcodeproj -scheme MacDeck -configuration Release -destination "${1:-platform=iOS,id=$device}" -allowProvisioningUpdates -allowProvisioningDeviceRegistration -derivedDataPath build/Xcode DEVELOPMENT_TEAM="$team" build
