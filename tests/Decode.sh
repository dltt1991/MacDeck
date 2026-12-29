#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
bash decoder-build.sh macosx
clang -Wno-deprecated-declarations -I. -Ibuild/decoder -fobjc-arc -framework Cocoa -framework AVFoundation -framework CoreMedia -framework CoreImage -framework VideoToolbox -framework CoreVideo tests/DecoderTests.m build/decoder/macosx.a -lc++ -o build/decode && build/decode
