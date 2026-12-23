import CoreGraphics

public enum Units {
    public static func points(mm: CGFloat) -> CGFloat { mm * 72 / 25.4 }
    public static func mm(points: CGFloat) -> CGFloat { points * 25.4 / 72 }
}

/// 用紙寸法・行列数・余白・間隔の定義。枠位置と容量はここから計算する。
/// 別レイアウトは、この値を追加するだけで描画・読み込み・出力に反映される。
public struct SheetPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let paperMM: CGSize
    public let columns: Int
    public let rows: Int
    public let marginMM: CGFloat
    public let gapMM: CGFloat

    public init(id: String, name: String, paperMM: CGSize, columns: Int, rows: Int,
                marginMM: CGFloat, gapMM: CGFloat) {
        precondition(columns > 0 && rows > 0)
        self.id = id
        self.name = name
        self.paperMM = paperMM
        self.columns = columns
        self.rows = rows
        self.marginMM = marginMM
        self.gapMM = gapMM
    }

    public static let a4Portrait2x4 = SheetPreset(
        id: "a4-portrait-2x4", name: "A4縦 2列×4行",
        paperMM: CGSize(width: 210, height: 297),
        columns: 2, rows: 4, marginMM: 5, gapMM: 3)

    public static let all: [SheetPreset] = [.a4Portrait2x4]

    public var capacity: Int { columns * rows }

    public var slotSizeMM: CGSize {
        CGSize(
            width: (paperMM.width - marginMM * 2 - gapMM * CGFloat(columns - 1)) / CGFloat(columns),
            height: (paperMM.height - marginMM * 2 - gapMM * CGFloat(rows - 1)) / CGFloat(rows))
    }

    /// 左上原点・mm単位の枠。左上から右へ、次の段へ進む。
    public func slotRectMM(_ index: Int) -> CGRect {
        precondition((0..<capacity).contains(index))
        let size = slotSizeMM
        return CGRect(
            x: marginMM + CGFloat(index % columns) * (size.width + gapMM),
            y: marginMM + CGFloat(index / columns) * (size.height + gapMM),
            width: size.width, height: size.height)
    }

    /// ポイント単位の用紙サイズ。
    public var paperSize: CGSize {
        CGSize(width: Units.points(mm: paperMM.width), height: Units.points(mm: paperMM.height))
    }

    /// 左下原点・ポイント単位の枠（Quartzの座標系）。
    public func slotRect(_ index: Int) -> CGRect {
        let r = slotRectMM(index)
        return CGRect(
            x: Units.points(mm: r.minX), y: Units.points(mm: paperMM.height - r.maxY),
            width: Units.points(mm: r.width), height: Units.points(mm: r.height))
    }

    /// 左下原点・ポイント単位の、全枠を囲む範囲。
    public var contentRect: CGRect {
        (0..<capacity).map(slotRect).reduce(CGRect.null) { $0.union($1) }
    }
}
