import CoreGraphics
import Foundation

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

    private static func a4Portrait(columns: Int, rows: Int) -> SheetPreset {
        SheetPreset(
            id: "a4-portrait-\(columns)x\(rows)", name: "\(columns * rows)枚（\(columns)列 × \(rows)行）",
            paperMM: CGSize(width: 210, height: 297),
            columns: columns, rows: rows, marginMM: 5, gapMM: 3)
    }

    /// 既定のレイアウト（8枚）。
    public static let a4Portrait2x4 = a4Portrait(columns: 2, rows: 4)

    /// 画面で選べるレイアウト（枚数の少ない順）。
    public static let all: [SheetPreset] = [
        a4Portrait(columns: 1, rows: 1), a4Portrait(columns: 1, rows: 2),
        a4Portrait(columns: 2, rows: 2), a4Portrait(columns: 2, rows: 3),
        a4Portrait2x4, a4Portrait(columns: 3, rows: 3),
        a4Portrait(columns: 3, rows: 4), a4Portrait(columns: 4, rows: 4),
    ]

    public var capacity: Int { columns * rows }

    public var slotSizeMM: CGSize {
        CGSize(
            width: (paperMM.width - marginMM * 2 - gapMM * CGFloat(columns - 1)) / CGFloat(columns),
            height: (paperMM.height - marginMM * 2 - gapMM * CGFloat(rows - 1)) / CGFloat(rows))
    }

    /// 画面に出す枠の寸法。小数第1位に丸めるため、配置計算には使わない。
    public var slotSizeLabel: String {
        func text(_ mm: CGFloat) -> String {
            let rounded = String(format: "%.1f", mm)
            return rounded.hasSuffix(".0") ? String(rounded.dropLast(2)) : rounded
        }
        return "\(text(slotSizeMM.width)) × \(text(slotSizeMM.height)) mm"
    }

    /// 配置済みの写真が入りきらず、このレイアウトへ切り替えられないときの案内。入るならnil。
    public func switchRefusal(photoCount: Int) -> String? {
        guard photoCount > capacity else { return nil }
        return "写真が\(photoCount)枚あります。\(capacity)枚レイアウトにするには、"
            + "先に\(photoCount - capacity)枚取り除いてください。"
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
