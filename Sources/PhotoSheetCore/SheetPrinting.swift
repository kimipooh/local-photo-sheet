import AppKit

/// 用紙1枚分のビュー。常に1ページだけを、用紙の左上に等倍で出す。
public final class SheetPrintView: NSView {
    private let document: SheetDocument

    public init(document: SheetDocument, paperSize: CGSize) {
        self.document = document
        super.init(frame: CGRect(origin: .zero, size: paperSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: 1)
        return true
    }

    public override func rectForPage(_ page: Int) -> NSRect { bounds }

    /// 既定の実装は、余白0でも印刷可能領域の角に合わせてビューをずらす。
    /// 配置は用紙の角を基準に計算しているため、用紙の左上に固定する。
    public override func locationOfPrintRect(_ rect: NSRect) -> NSPoint {
        let paper = NSPrintOperation.current?.printInfo.paperSize ?? bounds.size
        return NSPoint(x: 0, y: paper.height - rect.height)
    }

    public override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        // ドライバの用紙サイズはポイント未満で丸められるため、用紙の上端に合わせる。
        context.translateBy(x: 0, y: bounds.height - document.preset.paperSize.height)
        document.draw(in: context)
        context.restoreGState()
    }
}

public enum SheetPrinting {
    /// 丸め誤差の許容値（約0.35 mm）。
    static let tolerance: CGFloat = 1

    public static func makePrintInfo(for preset: SheetPreset, base: NSPrintInfo = .shared) -> NSPrintInfo {
        let info = base.copy() as! NSPrintInfo
        info.orientation = .portrait
        info.paperSize = preset.paperSize
        // 余白は配置計算に含まれているので、印刷側では加えない。
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        info.scalingFactor = 1
        return info
    }

    public static func makeOperation(for document: SheetDocument, info: NSPrintInfo) -> NSPrintOperation {
        let view = SheetPrintView(document: document, paperSize: info.paperSize)
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = "Local Photo Sheet"
        return operation
    }

    /// 選択中のプリンタ・用紙で問題があれば、その説明を返す。
    public static func warning(preset: SheetPreset, info: NSPrintInfo) -> String? {
        warning(preset: preset, paperSize: info.paperSize, imageable: info.imageablePageBounds,
                scale: info.scalingFactor)
    }

    static func warning(preset: SheetPreset, paperSize: CGSize, imageable: CGRect,
                        scale: CGFloat) -> String? {
        let expected = preset.paperSize
        if abs(paperSize.width - expected.width) > tolerance * 2
            || abs(paperSize.height - expected.height) > tolerance * 2 {
            let actual = String(format: "%.0f×%.0f", Units.mm(points: paperSize.width), Units.mm(points: paperSize.height))
            let needed = String(format: "%.0f×%.0f", preset.paperMM.width, preset.paperMM.height)
            return L10n.string("選択中の用紙（\(actual) mm）は \(needed) mm の縦ではありません。用紙サイズと向きを変更してください。")
        }
        if abs(scale - 1) > 0.001 {
            return L10n.string("倍率が100%ではありません。写真の大きさと位置が変わります。")
        }
        let content = preset.contentRect.offsetBy(dx: 0, dy: paperSize.height - expected.height)
        if !imageable.insetBy(dx: -tolerance, dy: -tolerance).contains(content) {
            let sides: [(String, CGFloat)] = [
                (L10n.string("左"), imageable.minX - content.minX), (L10n.string("右"), content.maxX - imageable.maxX),
                (L10n.string("上"), content.maxY - imageable.maxY), (L10n.string("下"), imageable.minY - content.minY),
            ]
            let list = sides.filter { $0.1 > tolerance }
                .map { String(format: "%@ %.1f mm", $0.0, Units.mm(points: $0.1)) }
                .joined(separator: L10n.string("、"))
            return L10n.string("このプリンタの印刷可能領域から写真の枠がはみ出し、端が欠けることがあります（\(list)）。")
        }
        return nil
    }
}
