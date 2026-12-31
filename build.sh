#!/bin/sh
# On a Mac with Xcode: sh build.sh -> out/Vencord.ipa (unsigned; a sideloading tool signs it).   sh build.sh test -> out/sim/Vencord.app, with the test steps
set -eu
cd "$(dirname "$0")"
if [ "${1:-}" = test ]; then SDK=iphonesimulator; TRIPLE=arm64-apple-ios16.4-simulator; DIR=out/sim; X="-D TEST Steps.swift"; else SDK=iphoneos; TRIPLE=arm64-apple-ios16.4; DIR=out/Payload; X=""; fi
A=$DIR/Vencord.app; rm -rf "$DIR"; mkdir -p "$A"
for f in browser.js browser.css; do [ -s out/$f ] || curl -fsSL -o out/$f https://github.com/Vendicated/Vencord/releases/download/devbuild/$f; done
head -1 out/browser.js | grep '^// Vencord '
xcrun -sdk $SDK swiftc -Osize -swift-version 5 -parse-as-library -module-name Vencord -target $TRIPLE $X Main.swift -Xlinker -dead_strip -o "$A/Vencord"
strip -x "$A/Vencord"; cp Info.plist LICENSE before.js after.js out/browser.js out/browser.css icon/*.png "$A/"
[ $SDK = iphoneos ] || plutil -replace CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$A/Info.plist"
plutil -convert binary1 "$A/Info.plist"; codesign -f -s - "$A"
[ $SDK = iphonesimulator ] || (cd out && rm -f Vencord.ipa && zip -qry9 Vencord.ipa Payload && ls -l Vencord.ipa)
