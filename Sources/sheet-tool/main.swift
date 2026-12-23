import AppKit
import ImageIO
import PhotoSheetCore
import UniformTypeIdentifiers

// 開発用コマンド:
//   sheet-tool make-images <出力フォルダ> [枚数（既定8）]
//   sheet-tool make-pdf <fit|fill>[:枚数（既定8）] <出力PDF> <画像>...

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

struct Sample {
    let number: Int
    let width: Int
    let height: Int
    let type: UTType
    let orientation: CGImagePropertyOrientation
    let ext: String
}

/// 正立した状態で「番号・上・下・左・右・外枠」が読める画像を描く。
func makeUpright(_ s: Sample) -> CGImage {
    let w = CGFloat(s.width), h = CGFloat(s.height), unit = min(w, h)
    let context = CGContext(data: nil, width: s.width, height: s.height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let hue = CGFloat((s.number - 1) % 8) / 8
    context.setFillColor(NSColor(hue: hue, saturation: 0.25, brightness: 1, alpha: 1).cgColor)
    context.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let line = unit * 0.02
    context.setStrokeColor(NSColor(hue: hue, saturation: 0.9, brightness: 0.6, alpha: 1).cgColor)
    context.setLineWidth(line)
    context.stroke(CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: line / 2, dy: line / 2))
    // 縦横比の歪みが分かるように正円を描く。
    context.strokeEllipse(in: CGRect(x: w / 2 - unit * 0.3, y: h / 2 - unit * 0.3,
                                     width: unit * 0.6, height: unit * 0.6))

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    func text(_ string: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        let a = NSAttributedString(string: string, attributes: [
            .font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: NSColor.black,
        ])
        let b = a.size()
        a.draw(at: NSPoint(x: x - b.width / 2, y: y - b.height / 2))
    }
    text("\(s.number)", unit * 0.4, w / 2, h / 2)
    text("▲上", unit * 0.1, w / 2, h - unit * 0.1)
    text("下", unit * 0.1, w / 2, unit * 0.1)
    text("左", unit * 0.1, unit * 0.09, h / 2)
    text("右", unit * 0.1, w - unit * 0.09, h / 2)
    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()!
}

/// 正立画像を、指定の向き情報を付けると正立に戻る並びで保存する。
func write(_ s: Sample, to url: URL) {
    let upright = makeUpright(s)
    // カメラと同じ保存状態を作る回転角（反時計回り）。描画側の変換表は使わない。
    let angle: CGFloat
    switch s.orientation {
    case .up: angle = 0
    case .right: angle = .pi / 2
    case .down: angle = .pi
    case .left: angle = -.pi / 2
    default: fail("未対応の向き")
    }
    let swaps = s.orientation == .right || s.orientation == .left
    let w = swaps ? s.height : s.width, h = swaps ? s.width : s.height
    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.translateBy(x: CGFloat(w) / 2, y: CGFloat(h) / 2)
    context.rotate(by: angle)
    context.draw(upright, in: CGRect(x: -CGFloat(s.width) / 2, y: -CGFloat(s.height) / 2,
                                     width: CGFloat(s.width), height: CGFloat(s.height)))
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, s.type.identifier as CFString, 1, nil)
    else { fail("書き込めません: \(url.path)") }
    CGImageDestinationAddImage(destination, context.makeImage()!, [
        kCGImagePropertyOrientation: s.orientation.rawValue,
        kCGImageDestinationLossyCompressionQuality: 0.92,
    ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fail("書き込めません: \(url.path)") }
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "make-images" where args.count == 2 || args.count == 3:
    guard let count = args.count == 3 ? Int(args[2]) : 8, count > 0 else { fail("枚数は1以上の整数です") }
    let folder = URL(fileURLWithPath: args[1], isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let samples: [Sample] = [
        Sample(number: 1, width: 3000, height: 2000, type: .jpeg, orientation: .up, ext: "jpg"),
        Sample(number: 2, width: 2000, height: 3000, type: .jpeg, orientation: .right, ext: "jpg"),
        Sample(number: 3, width: 2400, height: 2400, type: .png, orientation: .up, ext: "png"),
        Sample(number: 4, width: 3200, height: 1800, type: .heic, orientation: .up, ext: "heic"),
        Sample(number: 5, width: 1800, height: 3200, type: .heic, orientation: .right, ext: "heic"),
        Sample(number: 6, width: 3000, height: 2250, type: .jpeg, orientation: .down, ext: "jpg"),
        Sample(number: 7, width: 2250, height: 3000, type: .jpeg, orientation: .left, ext: "jpg"),
        Sample(number: 8, width: 4000, height: 1600, type: .png, orientation: .up, ext: "png"),
    ]
    // 9枚目以降は、番号だけを変えて同じ8種類を繰り返す。
    for number in 1...count {
        let s = samples[(number - 1) % samples.count]
        write(Sample(number: number, width: s.width, height: s.height, type: s.type,
                     orientation: s.orientation, ext: s.ext),
              to: folder.appendingPathComponent("test-\(number).\(s.ext)"))
    }
case "make-pdf" where args.count >= 4:
    let option = args[1].split(separator: ":", omittingEmptySubsequences: false)
    guard let mode = FitMode(rawValue: String(option[0])) else { fail("表示方法は fit か fill です") }
    let slots = option.count == 1 ? "8" : String(option[1])
    guard option.count <= 2, let preset = SheetPreset.all.first(where: { String($0.capacity) == slots })
    else { fail("枚数は " + SheetPreset.all.map { String($0.capacity) }.joined(separator: "・") + " のいずれかです") }
    let result = PhotoLoader.load(args.dropFirst(3).map { URL(fileURLWithPath: $0) })
    guard result.failedNames.isEmpty else { fail("読み込めません: " + result.failedNames.joined(separator: ", ")) }
    guard result.photos.count <= preset.capacity else { fail("画像は\(preset.capacity)枚までです") }
    try PDFExporter.write(SheetDocument(preset: preset, mode: mode, photos: result.photos),
                          to: URL(fileURLWithPath: args[2]))
default:
    fail("使い方: sheet-tool make-images <フォルダ> [枚数] | make-pdf <fit|fill>[:枚数] <出力PDF> <画像>...")
}
