#!/bin/bash
# Local Photo Sheet.app をビルドし、dist/ に検証済みZIPを作る。
# 中間生成物と展開状態の .app は、同期ストレージの外（BUILD_ROOT）に置く。
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD_ROOT="${BUILD_ROOT:-$HOME/Library/Caches/local-photo-sheet-build}"
APP="$BUILD_ROOT/Local Photo Sheet.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
ZIP="dist/Local-Photo-Sheet-$VERSION-macos.zip"

mkdir -p "$BUILD_ROOT" dist
swift build -c release --product LocalPhotoSheet --scratch-path "$BUILD_ROOT/spm" ${SWIFT_BUILD_FLAGS:-}
BIN="$(swift build -c release --scratch-path "$BUILD_ROOT/spm" ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"

ARCHS="$(lipo -archs "$BIN/LocalPhotoSheet")"
[ "$ARCHS" = arm64 ] || { echo "エラー: 配布対象はarm64だけです（ビルド結果: $ARCHS）" >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/LocalPhotoSheet" "$APP/Contents/MacOS/"
# デバッグ情報にはビルドした場所のパスが入るため、配布用のコピーからだけ取り除く。
strip -S "$APP/Contents/MacOS/LocalPhotoSheet"
cp Resources/Info.plist "$APP/Contents/"
plutil -lint -s Resources/*.lproj/*
cp -R Resources/ja.lproj Resources/en.lproj Resources/AppIcon.icns LICENSE "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
if LC_ALL=C grep -rqaF -e "$HOME/" -e "$BUILD_ROOT/" "$APP"; then
  echo "エラー: アプリにビルド環境のパスが残っています" >&2; exit 1
fi
codesign --force --sign - "$APP"

# ZIPを展開して署名を確かめてから、既存のZIPと置き換える。
CHECK="$(mktemp -d "$BUILD_ROOT/check.XXXXXX")"
trap 'rm -rf "$CHECK"' EXIT
ditto -c -k --sequesterRsrc --keepParent "$APP" "$CHECK/app.zip"
ditto -x -k "$CHECK/app.zip" "$CHECK/out"
codesign --verify --strict "$CHECK/out/Local Photo Sheet.app"
diff -r "$APP" "$CHECK/out/Local Photo Sheet.app"
mv -f "$CHECK/app.zip" "$ZIP"

echo "App: $APP"
echo "ZIP: $PWD/$ZIP"
