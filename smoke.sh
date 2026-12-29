#!/bin/bash
set -eu
cd "$(dirname "$0")"
dir=$(mktemp -d)
bash decoder-build.sh
mkdir "$dir/build"
cp -R build/decoder "$dir/build/"
cp -p decoder-build.sh icon.png DeckStyle.h DeckPointer.h DeckTyping.h DeckLauncher.h DeckPicker.h DeckGlyphs.h Mac.m Motion.h Player.h Screen.h Pad.m Pad.plist Mac.plist Link.h build.sh "$dir"
cd "$dir"
sed -i '' "s/local.guotao.macdeck.host/local.guotao.macdeck.test$RANDOM/" Mac.plist
service=decktest$RANDOM
pin=$(jot -r 1 100000 999999)
sed -i '' "s/macdeck-v1/$service/g" *.plist Link.h
sed -i '' "s/arc4random_uniform(1000000)/$pin/" Link.h
sed -i '' '/^ \[self applyTheme\];/a\
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{self.theme.selectedSegmentIndex=0;[self.theme sendActionsForControlEvents:UIControlEventValueChanged];});
' Pad.m
MAC_SIGN=- bash build.sh
open -n "$dir/build/MacDeck.app"
xcrun simctl install booted build/sim/MacDeck.app
xcrun simctl launch booted local.guotao.macdeckmini2 -lightMode NO
echo "$dir"
