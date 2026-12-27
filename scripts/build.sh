#!/bin/bash
# アプリをビルドして dist/MacRenamer.app と DMG を作る。 使い方: scripts/build.sh [--app-only]
set -euo pipefail
cd "$(dirname "$0")/.."
VER=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
APP=dist/MacRenamer.app
swift build -c release --arch arm64 --product MacRenamer
BIN=$(swift build -c release --arch arm64 --show-bin-path)/MacRenamer
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
strip -S -x "$APP/Contents/MacOS/MacRenamer"   # ビルドした Mac のパスを含むデバッグ情報を除く
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/ja.lproj Resources/en.lproj "$APP/Contents/Resources/"   # 許可を求める画面の文言
if [ ! -f Resources/AppIcon.icns ] || [ scripts/icon.swift -nt Resources/AppIcon.icns ]; then
  swift scripts/icon.swift .build/AppIcon.iconset
  iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Developer ID があれば SIGN_ID で指定。既定はこの Mac 用のアドホック署名。
codesign --force --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict "$APP"
[ "${1:-}" = "--app-only" ] && exit 0
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/MacRenamer.app"; ln -s /Applications "$STAGE/Applications"
DMG="dist/MacRenamer-$VER-arm64.dmg"; rm -f "$DMG"
hdiutil create -volname "MacRenamer" -srcfolder "$STAGE" -fs HFS+ -format UDZO -quiet "$DMG"
hdiutil verify -quiet "$DMG"
echo "作成しました: $DMG"
