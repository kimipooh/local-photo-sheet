# 開発者向け

[English](../en/development.md) | **日本語** | [READMEへ戻る](../../README.ja.md)

## 必要なもの

- Apple siliconを搭載したMac（macOS 14以降）
- Xcode（Swift 5.10以降）

外部ライブラリは使っていません。

## ビルド

```sh
scripts/build-app.sh
```

アプリは `~/Library/Caches/local-photo-sheet-build/` に、検証済みのZIPは `dist/` に作られます。中間生成物がクラウドストレージで同期されないよう、リポジトリの外に置いています。場所は環境変数 `BUILD_ROOT` で変えられます。スクリプトは、ビルドした場所のパスを含むデバッグ情報を配布用のアプリから取り除いてアドホック署名を付け、ビルド結果がarm64でなければ停止します。

設定を変えずに、言語を指定してビルドしたアプリを開くには、次を実行します。

```sh
open -n ~/Library/Caches/local-photo-sheet-build/"Local Photo Sheet.app" --args -AppleLanguages "(ja)"
```

## テスト

```sh
B=~/Library/Caches/local-photo-sheet-build/dev
swift test --scratch-path "$B"
```

`sheet-tool` で、番号付きのテスト画像と試し刷り用のPDFを作れます。

```sh
swift run --scratch-path "$B" sheet-tool make-images dist/test-images      # 末尾に枚数を付けると9枚以上も作れます
swift run --scratch-path "$B" sheet-tool make-pdf fit dist/trial-fit.pdf dist/test-images/*
swift run --scratch-path "$B" sheet-tool make-pdf fill:16 dist/trial-16.pdf dist/test-images/*      # fit・fillの後に1ページの枚数を指定
```

## 構成

- `Sources/PhotoSheetCore`: 配置計算、読み込み、選択の判定、描画、PDF・印刷出力。プレビューと出力は同じ `SheetRenderer` を使います。`ThumbnailStore` の縮小画像は選択画面専用です。
- `Sources/LocalPhotoSheet`: 画面と操作。
- `Sources/sheet-tool`: 上記の開発用コマンド。
- `Resources/*.lproj`: 画面の文言。日本語の原文がキーで、英語の単数・複数は `Localizable.stringsdict` に置きます。過不足は `LocalizationTests` で確かめます。
- `Resources/AppIcon.svg`: アイコンの原稿。編集したら `scripts/make-icon.sh` で `AppIcon.icns` を作り直します。

用紙寸法・余白・間隔・行列数は `SheetPreset` にまとめ、選べるレイアウトは `SheetPreset.all` に並べています。

アイコンと、スクリーンショットに写っているサンプル画像は、このプロジェクトのために作成したもので、同じ[MIT License](../../LICENSE)で配布します。

## 配布物の作成

1. `Resources/Info.plist` の `CFBundleShortVersionString` と `CFBundleVersion` を更新し、`CHANGELOG.md` に変更点を書きます。
2. すべてコミットしてから、次を実行します。

   ```sh
   scripts/archive-release.sh
   ```

   未コミットの変更があると停止します。アプリをビルドしてZIPを検証し、`SHA256SUMS` と一緒に `releases/v<版>/` へ保管します。`releases/` はGitの管理対象外です。保管済みの版は上書きしません。
3. ビルドに使ったコミットに、タグ `v<版>` を付けます。対応するコミットは `releases/README.md` に記録されます。
4. そのタグのGitHubリリースに、同じフォルダのアプリZIPと `SHA256SUMS` を添付します。
