// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "LocalPhotoSheet",
    platforms: [.macOS(.v14)],
    targets: [
        // 配置計算・画像読み込み・描画・PDF/印刷出力（UI非依存）
        .target(name: "PhotoSheetCore"),
        // macOSアプリ本体
        .executableTarget(name: "LocalPhotoSheet", dependencies: ["PhotoSheetCore"]),
        // テスト画像と試し刷り用PDFを作る開発用コマンド
        .executableTarget(name: "sheet-tool", dependencies: ["PhotoSheetCore"]),
        .testTarget(name: "PhotoSheetCoreTests", dependencies: ["PhotoSheetCore"]),
        // 選択画面へマウス操作を送り、用紙への追加までを確かめる
        .testTarget(name: "LocalPhotoSheetTests", dependencies: ["LocalPhotoSheet", "PhotoSheetCore"]),
    ]
)
