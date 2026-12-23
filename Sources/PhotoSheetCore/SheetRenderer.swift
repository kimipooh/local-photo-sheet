import CoreGraphics
import ImageIO

public enum FitMode: String, CaseIterable, Identifiable, Sendable {
    case fit, fill
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .fit: return L10n.string("写真全体を表示")
        case .fill: return L10n.string("枠いっぱい（中央で切り抜き）")
        }
    }
}

/// 描画する1枚分の画像。ピクセルは保存されたままの向きで、orientationで正立させる。
public struct SheetImage {
    public let image: CGImage
    public let orientation: CGImagePropertyOrientation

    public init(image: CGImage, orientation: CGImagePropertyOrientation) {
        self.image = image
        self.orientation = orientation
    }

    public var displaySize: CGSize {
        orientation.displaySize(width: image.width, height: image.height)
    }
}

extension CGImagePropertyOrientation {
    var swapsAxes: Bool {
        switch self {
        case .leftMirrored, .right, .rightMirrored, .left: return true
        default: return false
        }
    }

    func displaySize(width: Int, height: Int) -> CGSize {
        swapsAxes ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// 保存時の画像の単位正方形を、正立した画像の単位正方形へ写す（左下原点）。
    var unitTransform: CGAffineTransform {
        switch self {
        case .up: return .identity
        case .upMirrored: return CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 1, ty: 0)
        case .down: return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 1, ty: 1)
        case .downMirrored: return CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 1)
        case .leftMirrored: return CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: 1, ty: 1)
        case .right: return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 1)
        case .rightMirrored: return CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case .left: return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1, ty: 0)
        }
    }
}

/// プレビュー・PDF・印刷が共有する唯一の描画処理。
public enum SheetRenderer {
    /// 画像を枠の中央に置く矩形。fillでは枠からはみ出し、描画時に切り抜かれる。
    public static func placement(of size: CGSize, in slot: CGRect, mode: FitMode) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let sx = slot.width / size.width
        let sy = slot.height / size.height
        let scale = mode == .fit ? min(sx, sy) : max(sx, sy)
        let w = size.width * scale
        let h = size.height * scale
        return CGRect(x: slot.midX - w / 2, y: slot.midY - h / 2, width: w, height: h)
    }

    /// 左下原点・ポイント単位の用紙座標に写真だけを描く。
    /// 画像は1枚ずつ取り出し、描き終えたら解放する。
    public static func draw(in context: CGContext, preset: SheetPreset, mode: FitMode,
                            count: Int, image: (Int) -> SheetImage?) {
        for index in 0..<min(count, preset.capacity) {
            autoreleasepool {
                guard let item = image(index) else { return }
                let slot = preset.slotRect(index)
                let rect = placement(of: item.displaySize, in: slot, mode: mode)
                context.saveGState()
                context.clip(to: slot)
                context.interpolationQuality = .high
                context.translateBy(x: rect.minX, y: rect.minY)
                context.scaleBy(x: rect.width, y: rect.height)
                context.concatenate(item.orientation.unitTransform)
                context.draw(item.image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                context.restoreGState()
            }
        }
    }
}
