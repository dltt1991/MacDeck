#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ "${PAD_ONLY:-0}" != 1 ]]; then
mac=build/MacDeck.app/Contents
pad=build/Payload/MacDeck.app
sim=build/sim/MacDeck.app
mkdir -p "$mac/MacOS" "$pad" "$sim"
mkdir -p build/MacDeck.iconset "$mac/Resources"
for n in 16 32 128 256 512; do
 sips -z "$n" "$n" icon.png --out "build/MacDeck.iconset/icon_${n}x${n}.png" >/dev/null
 sips -z "$((2*n))" "$((2*n))" icon.png --out "build/MacDeck.iconset/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns build/MacDeck.iconset -o "$mac/Resources/MacDeck.icns"
cp Mac.plist "$mac/Info.plist"
clang -fobjc-arc -O2 -Wno-deprecated-declarations Mac.m -framework Cocoa -framework ApplicationServices -framework VideoToolbox -framework ScreenCaptureKit -framework CoreMedia -framework CoreVideo -framework CoreImage -framework ImageIO -framework MultipeerConnectivity -o "$mac/MacOS/MacDeck"
codesign --force --sign "${MAC_SIGN:-Apple Development}" build/MacDeck.app
if [[ "${MAC_ONLY:-0}" == 1 ]]; then exit 0; fi
fi
pad=build/Payload/MacDeck.app
sim=build/sim/MacDeck.app
mkdir -p "$pad" "$sim"
bash decoder-build.sh
for dest in "$pad" "$sim";do
 # Xcode 27 links CoreMedia through an unbundled Swift overlay below iOS 12.2.
 sdk=iphoneos;target=arm64-apple-ios12.2
 if [[ "$dest" == "$sim" ]];then sdk=iphonesimulator;target=arm64-apple-ios15.0-simulator;fi
 sips -z 76 76 icon.png --out "$dest/Deck76.png" >/dev/null
 sips -z 152 152 icon.png --out "$dest/Deck76@2x.png" >/dev/null
 cp build/decoder/OpenH264-LICENSE.txt "$dest/"
 cp Pad.plist "$dest/Info.plist"
 xcrun -sdk "$sdk" clang -target "$target" -fobjc-arc -O2 -Wno-deprecated-declarations -Werror=unguarded-availability -framework CoreGraphics -framework AVFoundation -framework CoreMedia -framework UIKit -framework Foundation -framework QuartzCore -framework MultipeerConnectivity -Ibuild/decoder -framework VideoToolbox -framework CoreVideo Pad.m "build/decoder/$sdk.a" -lc++ -o "$dest/MacDeck"
 if [[ "$sdk" == iphoneos ]]; then
  deps=$(xcrun otool -L "$dest/MacDeck")
  if [[ "$deps" == *"@rpath/"* || "$deps" == *libswift* || "$deps" != *"/CoreMedia.framework/CoreMedia "* ]]; then
   echo "Unexpected iOS runtime dependencies" >&2
   echo "$deps" >&2
   exit 1
  fi
 fi
 codesign --force --sign - "$dest"
done
(cd build && zip -X -q -r MacDeck.ipa Payload)
