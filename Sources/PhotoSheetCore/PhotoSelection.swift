import Foundation
import UniformTypeIdentifiers

/// フォルダ直下の対応画像の一覧。
public enum PhotoFolder {
    /// ファイル名の自然順。下の階層と不可視ファイルは含めない。
    public static func photos(in folder: URL) throws -> [URL] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentTypeKey]
        let urls = try FileManager.default.contentsOfDirectory(
            at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles])
        return PhotoLoader.naturalSorted(urls.filter { url in
            guard let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: keys),
                  values.isRegularFile == true, let type = values.contentType else { return false }
            return Photo.supportedTypes.contains { type.conforms(to: $0) }
        })
    }
}

/// 選択画面の状態。空き枠を超えた選択も保持し、追加できるかどうかだけを判定する。
public struct PhotoSelection: Sendable {
    public let items: [URL]
    public let capacity: Int
    /// 用紙に配置済みの枚数（ほかのフォルダの写真も含む）。
    public let placedCount: Int
    /// この一覧のうち配置済みの写真。
    public let placed: Set<Int>
    public private(set) var unreadable: Set<Int> = []
    public private(set) var selected: Set<Int> = []

    /// 範囲選択の基点と、基点を決めた時点の選択。
    private var anchor: Int?
    private var base: Set<Int> = []

    public init(items: [URL], capacity: Int, placedKeys: [String]) {
        self.items = items
        self.capacity = capacity
        self.placedCount = placedKeys.count
        let keys = Set(placedKeys)
        self.placed = Set(items.indices.filter { keys.contains(Photo.fileKey(items[$0])) })
    }

    // MARK: 操作

    public func canSelect(_ index: Int) -> Bool {
        items.indices.contains(index) && !placed.contains(index) && !unreadable.contains(index)
    }

    public mutating func toggle(_ index: Int) {
        guard canSelect(index) else { return }
        if selected.remove(index) == nil { selected.insert(index) }
        anchor = index
        base = selected
    }

    /// 基点からの範囲を選ぶ。基点を決める前の選択は残し、続けて行うと範囲だけを取り直す。
    public mutating func extend(to index: Int) {
        guard canSelect(index) else { return }
        guard let anchor else { return toggle(index) }
        selected = base.union((min(anchor, index)...max(anchor, index)).filter(canSelect))
    }

    public mutating func selectAll() {
        selected = Set(items.indices.filter(canSelect))
        base = selected
    }

    public mutating func clear() {
        selected = []
        base = []
        anchor = nil
    }

    /// 読めないと分かった写真を選択対象から外す。
    public mutating func markUnreadable(_ index: Int) {
        guard items.indices.contains(index) else { return }
        unreadable.insert(index)
        selected.remove(index)
        base.remove(index)
    }

    // MARK: 判定と表示

    public var free: Int { max(0, capacity - placedCount) }
    public var excess: Int { max(0, selected.count - free) }
    public var canAdd: Bool { !selected.isEmpty && excess == 0 }
    public var hasSelectable: Bool { items.indices.contains(where: canSelect) }

    /// 追加する順（一覧の表示順）。
    public var selectedURLs: [URL] { selected.sorted().map { items[$0] } }

    /// 追加したときに入る枠の番号（1から）。超過中は何が入るか決まらないので返さない。
    public func slotNumber(for index: Int) -> Int? {
        guard excess == 0, selected.contains(index) else { return nil }
        return placedCount + selected.filter { $0 < index }.count + 1
    }

    public var summary: String {
        let failed = unreadable.isEmpty ? "" : L10n.string("（読めない画像\(unreadable.count)枚）")
        return L10n.string("写真\(items.count)枚\(failed) ｜ 配置済み\(placedCount)/\(capacity)枚 ｜ ")
    }

    public var guidance: String {
        excess > 0
            ? L10n.string("\(selected.count)枚選択中です。空きは\(free)枠です。あと\(excess)枚解除してください")
            : L10n.string("選択中\(selected.count)枚 ｜ あと\(free - selected.count)枚選べます")
    }
}
