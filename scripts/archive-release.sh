#!/bin/bash
# GitHub Releases用のZIPを releases/ に版ごとに保管する（Git管理外。公開はしない）。
#   scripts/archive-release.sh                 現在の版をビルドして保管する
#   scripts/archive-release.sh ZIP [コミット欄]  既存のZIPをそのまま保管する
# 保管済みの版は上書きしない。RELEASES_DIR で保管先を変えられる。
set -euo pipefail
export LC_ALL=en_US.UTF-8
cd "$(dirname "$0")/.."

APP_NAME="Local Photo Sheet.app"
BUNDLE_ID="local.photo-sheet"
RELEASES="${RELEASES_DIR:-releases}"

die() { echo "エラー: $*" >&2; exit 1; }
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1"; }
zip_name() { echo "Local-Photo-Sheet-$1-macos.zip"; }
# 保管済みの版のチェックサムを照合する
verify() { (cd "$RELEASES/v$1" && shasum -a 256 -c SHA256SUMS >/dev/null 2>&1); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/lps-release.XXXXXX")"
STAGE=""
trap 'rm -rf "$WORK" ${STAGE:+"$STAGE"}' EXIT

if [ $# -eq 0 ]; then
  VERSION="$(plist Resources/Info.plist CFBundleShortVersionString)"
  ZIP="dist/$(zip_name "$VERSION")"
  if [ -e "$RELEASES/v$VERSION" ]; then
    # 再ビルドするとdist/のZIPが置き換わるため、保管済みの版はビルドしない。
    verify "$VERSION" || die "保管済みの v${VERSION} がチェックサムと一致しません"
    ZIP="$RELEASES/v$VERSION/$(zip_name "$VERSION")"
    ORIGIN=""; COMMIT=""
  else
    CHANGES="$(git status --porcelain)"
    [ -z "$CHANGES" ] || die "未コミットの変更があります。対応コミットを記録できるよう、先にコミットしてください"
    COMMIT="$(git rev-parse --short=12 HEAD)"
    scripts/build-app.sh
    ORIGIN="scripts/archive-release.sh でビルド"
  fi
else
  ZIP="$1"
  COMMIT="${2:-未確認}"
  ORIGIN="既存のZIP（$(basename "$ZIP")、$(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$ZIP") 作成）をコピー"
fi

# ZIPの整合性と中身を確かめる
[ -f "$ZIP" ] || die "ZIPがありません: $ZIP"
unzip -tq "$ZIP" >/dev/null || die "ZIPが壊れています: $ZIP"
ditto -x -k "$ZIP" "$WORK/new"
[ "$(ls -A "$WORK/new")" = "$APP_NAME" ] || die "ZIPの直下が ${APP_NAME} だけではありません: $ZIP"
INFO="$WORK/new/$APP_NAME/Contents/Info.plist"
[ "$(plist "$INFO" CFBundleIdentifier)" = "$BUNDLE_ID" ] || die "識別子が ${BUNDLE_ID} ではありません: $ZIP"
codesign --verify --deep --strict "$WORK/new/$APP_NAME" || die "署名を検証できません: $ZIP"
VERSION="$(plist "$INFO" CFBundleShortVersionString)"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "版番号の形式が不正です: $VERSION"
NAME="$(zip_name "$VERSION")"
[ "$(basename "$ZIP")" = "$NAME" ] || die "ZIP名と中の版（${VERSION}）が一致しません: $ZIP"

# 保管する。既にある版は照合だけ行う
DEST="$RELEASES/v$VERSION"
mkdir -p "$RELEASES"
if [ -e "$DEST" ]; then
  verify "$VERSION" || die "保管済みの v${VERSION} がチェックサムと一致しません"
  if ! cmp -s "$ZIP" "$DEST/$NAME"; then
    ditto -x -k "$DEST/$NAME" "$WORK/old"
    echo "保管済み（old）と今回（new）の .app の差異:" >&2
    (cd "$WORK" && diff -rq old new >&2) && echo "  .app の内容は同じ（ZIPのバイト列だけが違う）" >&2
    die "v${VERSION} は別のZIPで保管済みです。上書きしません"
  fi
  echo "保管済み: v${VERSION}（同一のZIP。変更なし）"
else
  STAGE="$(mktemp -d "$RELEASES/.stage.XXXXXX")"
  cp -p "$ZIP" "$STAGE/$NAME"
  cmp "$ZIP" "$STAGE/$NAME"
  (cd "$STAGE" && shasum -a 256 "$NAME" > SHA256SUMS)
  chmod 755 "$STAGE"
  mv "$STAGE" "$DEST"
  STAGE=""
  verify "$VERSION" || die "保管した v${VERSION} がチェックサムと一致しません"
  echo "保管: v${VERSION}"
fi

# 最新版は、照合に成功した保管済みの版のうち最も新しいもの
LATEST=""
for v in $(ls "$RELEASES" | sed -n 's/^v\([0-9][0-9.]*\)$/\1/p' | sort -V); do
  if verify "$v"; then LATEST="$v"; else echo "警告: v${v} を照合できません" >&2; fi
done
if [ -f "$RELEASES/LATEST.txt" ]; then
  CURRENT="$(sed -n '1s/^v\([0-9.]*\)\/.*/\1/p' "$RELEASES/LATEST.txt")"
  [ "$(printf '%s\n' "$CURRENT" "$LATEST" | sort -V | tail -1)" = "$LATEST" ] ||
    die "LATEST.txt の v${CURRENT} を照合できません。最新版の参照は変更しません"
fi

# 一覧を更新する。既存の行は残すので、コミット欄と公開状況は手で直してよい
README="$RELEASES/README.md"
if [ -f "$README" ]; then grep '^| v[0-9]' "$README" > "$WORK/rows" || true; else : > "$WORK/rows"; fi
if ! grep -qF "| v$VERSION |" "$WORK/rows"; then
  echo "| v$VERSION | [ZIP](v$VERSION/$NAME)・[SHA256SUMS](v$VERSION/SHA256SUMS) | ${ORIGIN:-未確認} | ${COMMIT:-未確認} | 未公開 |" >> "$WORK/rows"
fi
{
  echo "# Local Photo Sheet リリース保管"
  echo
  echo "最新のローカル版: [$(zip_name "$LATEST")](v$LATEST/$(zip_name "$LATEST"))"
  echo
  echo "| 版 | ファイル | 由来 | 対応コミット | GitHub公開 |"
  echo "|---|---|---|---|---|"
  sort -t '|' -k2,2Vr "$WORK/rows"
  echo
  echo "この一覧は \`scripts/archive-release.sh\` が更新します。各行の「対応コミット」と「GitHub公開」は手で直せます。表の外の記述は更新時に置き換わります。"
} > "$WORK/README.md"
replace() { cmp -s "$1" "$2" || { cp "$1" "$2.tmp" && mv -f "$2.tmp" "$2"; }; }
replace "$WORK/README.md" "$README"
echo "v$LATEST/$(zip_name "$LATEST")" > "$WORK/LATEST.txt"
replace "$WORK/LATEST.txt" "$RELEASES/LATEST.txt"

ABS="$(cd "$RELEASES" && pwd)"
echo "ZIP: $ABS/v$VERSION/$NAME"
echo "SHA256SUMS: $ABS/v$VERSION/SHA256SUMS"
echo "最新版: v$LATEST"
