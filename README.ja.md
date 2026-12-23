# Local Photo Sheet

[English](README.md) | **日本語**

Local Photo Sheetは、A4縦1ページに写真を1〜16枚並べ、印刷またはPDF保存するmacOSアプリです。処理はすべてMacの中で行います。アプリが写真をアップロードすることはなく、元の画像ファイルも変更しません。

![サンプル写真8枚をA4用紙に2列×4行で並べたLocal Photo Sheetの画面](docs/images/main-ja.png)

## 動作条件

- Apple silicon（arm64）を搭載したMac。Intel Macには対応していません。
- macOS 14以降

## ダウンロード

[GitHub Releases](https://github.com/kimipooh/local-photo-sheet/releases)からアプリのZIPをダウンロードし、[セットアップガイド](docs/ja/setup.md)に沿って配置してください。

> **ご注意:** 初回起動時にmacOSがアプリをブロックする場合があります。[初めて起動する](docs/ja/setup.md#初めて起動する)をご覧ください。

## 主な機能

- サムネイルを見比べて複数の写真をまとめて選択。Finderからのドロップにも対応
- 1ページに1・2・4・6・8・9・12・16枚の8種類のレイアウト
- 写真全体を表示するか、枠いっぱいに表示して中央で切り抜くかを選択
- ドラッグで写真を並べ替え
- 配置を確かめながら印刷、またはA4縦1ページのPDFとして保存
- JPEG・HEIC・PNGに対応
- 日本語・英語の表示

## 詳しいガイド

- [セットアップ](docs/ja/setup.md): 入手、照合、配置、初回起動、更新
- [使い方](docs/ja/usage.md): 写真の選択、レイアウト、印刷、写真の扱い
- [開発者向け](docs/ja/development.md): ソースからのビルドとテスト
- [変更履歴（英語）](CHANGELOG.md)

## ライセンス

[MIT License](LICENSE)。Copyright (c) 2026 Kimiya Kitani
