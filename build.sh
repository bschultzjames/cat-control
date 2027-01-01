#!/bin/zsh
# Builds "Cat Control.app" using only the Command Line Tools.
set -e
cd "${0:A:h}"
A="build/Cat Control.app/Contents"
rm -rf build; mkdir -p "$A/MacOS" "$A/Resources" build/obj
clang -c -O2 -mmacosx-version-min=14.4 -Wno-deprecated-declarations Sources/scarlett.c -o build/obj/scarlett.o
clang -c -O2 -fobjc-arc -mmacosx-version-min=14.4 Sources/engine.m -o build/obj/engine.o
clang -c -O2 -fobjc-arc -mmacosx-version-min=14.4 -Wno-deprecated-declarations Sources/plugin.m -o build/obj/plugin.o
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macosx14.4 -import-objc-header Sources/AppBridge.h \
  Sources/*.swift build/obj/*.o -framework IOKit -framework CoreAudio -framework SwiftUI -framework ServiceManagement -framework AVFoundation -framework AudioToolbox -framework CoreAudioKit \
  -o "$A/MacOS/CatControl"
cp Info.plist "$A/"; cp LICENSE Resources/amp-cat.png Resources/amp-cat-asleep.png "$A/Resources/"
I=build/obj/icon.iconset; mkdir -p $I
for n in 16 32 128 256 512; do
  sips -z $n $n Resources/icon.png --out $I/icon_${n}x$n.png >/dev/null
  sips -z $((n*2)) $((n*2)) Resources/icon.png --out $I/icon_${n}x$n@2x.png >/dev/null
done
iconutil -c icns $I -o "$A/Resources/icon.icns"
# A local certificate keeps macOS permissions between builds. Without one, sign ad hoc and macOS asks again each time.
ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"Cat Apps Local Signing"/ { print $2; exit }')
codesign --force --sign "${ID:--}" "build/Cat Control.app"
echo "Built build/Cat Control.app"
