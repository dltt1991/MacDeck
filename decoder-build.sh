#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
out="$PWD/build/decoder"
if [[ ${1:-} != macosx && -f "$out/iphoneos.a" && -f "$out/iphonesimulator.a" && "$out/iphoneos.a" -nt decoder-build.sh ]]; then exit 0; fi
archive=build/openh264.tgz
if [[ ! -f "$archive" ]]; then
 curl -fsSL --retry 2 https://codeload.github.com/cisco/openh264/tar.gz/refs/tags/v2.7.0 -o "$archive.tmp"
 mv "$archive.tmp" "$archive"
fi
echo "5178775c8b440073e70920e97d195efff721c0e56d0a78cc82c919e95d54924d  $archive" | shasum -a 256 -c -
mkdir -p "$out"
tar xzf "$archive" -C build openh264-2.7.0/codec openh264-2.7.0/LICENSE
cd build/openh264-2.7.0
cp LICENSE "$out/OpenH264-LICENSE.txt"
cp -R codec/api/wels "$out/"
sdks=(iphoneos iphonesimulator)
if [[ ${1:-} == macosx ]];then sdks=(macosx);fi
for sdk in "${sdks[@]}"; do
 target=arm64-apple-ios12.2
 if [[ $sdk == macosx ]];then target=arm64-apple-macos13;fi
 if [[ $sdk == iphonesimulator ]]; then target=arm64-apple-ios15.0-simulator;fi
 mkdir -p "$out/$sdk"
 export target
 export root="$(xcrun --sdk "$sdk" --show-sdk-path)"
 export obj="$out/$sdk"
 printf '%s\n' codec/common/src/*.cpp codec/decoder/{core,plus}/src/*.cpp codec/common/arm64/*neon.S codec/decoder/core/arm64/*neon.S | xargs -P 5 -n 1 bash -c '
 xcrun clang -target "$target" -isysroot "$root" -O3 -DNDEBUG -DHAVE_NEON_AARCH64 -DAPPLE_IOS -Icodec/common/arm64 -Icodec/api/wels -Icodec/common/inc -Icodec/decoder/core/inc -Icodec/decoder/plus/inc -c "$0" -o "$obj/${0##*/}.o"'
 xcrun libtool -static -o "$out/$sdk.a" "$obj"/*.o
done
