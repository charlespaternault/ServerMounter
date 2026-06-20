#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

swiftc -O -o /tmp/gen_app_icon scripts/generate_app_icon.swift -framework AppKit
/tmp/gen_app_icon ServeurBar/Assets.xcassets/AppIcon.appiconset

xcodebuild \
  -project ServeurBar.xcodeproj \
  -scheme ServerMounter \
  -configuration Release \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=NO \
  build

mkdir -p build
rm -rf build/ServerMounter.app
cp -R ~/Library/Developer/Xcode/DerivedData/ServeurBar-*/Build/Products/Release/ServerMounter.app build/

echo "Application compilée : $(pwd)/build/ServerMounter.app"
