# Local Photo Sheet

異なる写真8枚をA4縦1枚に2列×4行で並べ、PDF保存または印刷するmacOSアプリです。写真は外部へ送信せず、元の画像ファイルも変更しません。

- 対応環境: macOS 14以降（ビルドしたMacと同じCPU向け）
- 対応画像: JPEG・HEIC・PNG

## 使い方

1. `dist/Local-Photo-Sheet-0.1.0-macos.zip` を展開し、`Local Photo Sheet.app` をアプリケーションフォルダなどに置いて開きます。
2. 写真をFinderからドロップするか、「写真を追加…」で選びます。ファイル名の自然順に、左上から右へ並びます。
3. 必要に応じて並べ替えます。
   - 入れ替え: 写真を別の写真へドラッグ（空き枠へドラッグすると最後へ移動）
   - 削除: 写真を選んで Delete キー、「選択を削除」、または右クリック
4. 「表示方法」で、写真全体の表示か、枠いっぱい（中央で切り抜き）かを選びます。
5. 「PDF保存…」または「プリント…」を選びます。

8枚を超えて追加しようとすると、追加できる枚数を知らせ、先頭から入る分だけ追加するかを尋ねます。

## EW-M754Tでの試し刷り

1. A4用紙をセットし、「プリント…」を開きます。
2. プリンタに「EPSON EW-M754T Series」、用紙サイズに「A4」を選びます。「フチなし」は選びません。
3. 「メディアと品質」で、用紙の種類をセットした用紙に合わせます。
4. プレビューが1ページで、「配置の確認」に警告がないことを確かめて印刷します。
5. 定規で、用紙の端から枠まで5 mm、枠の間隔3 mm、1枠98.5×69.5 mmを確かめます。「枠いっぱい」で印刷すると測りやすくなります。給紙による1 mm前後のずれは起こりえます。

保存したPDFを「プレビュー」などから印刷するときは、倍率を100%にしてください。

## 再ビルド

Xcode（Swift 5.10以降）が必要です。

```sh
scripts/build-app.sh
```

アプリは `~/Library/Caches/local-photo-sheet-build/` に、検証済みのZIPは `dist/` に作られます。中間生成物を同期ストレージに置かないためです。場所は環境変数 `BUILD_ROOT` で変えられます。

テストと、テスト画像・試し刷り用PDFの生成:

```sh
B=~/Library/Caches/local-photo-sheet-build/dev
swift test --scratch-path "$B"
swift run --scratch-path "$B" sheet-tool make-images dist/test-images
swift run --scratch-path "$B" sheet-tool make-pdf fit dist/試し刷り-写真全体.pdf dist/test-images/*
```

## 構成

- `Sources/PhotoSheetCore`: 配置計算、読み込み、描画、PDF・印刷出力。プレビューと出力は同じ `SheetRenderer` を使います。
- `Sources/LocalPhotoSheet`: 画面と操作。
- `Sources/sheet-tool`: テスト画像とPDFを作る開発用コマンド。

用紙寸法・行列数・余白・間隔は `SheetPreset` にまとめています。枠の位置と容量はそこから計算されます。
