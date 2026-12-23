import XCTest
@testable import PhotoSheetCore

/// Resources の訳文ファイルを直接読み、キーの過不足・引数・英語の単複を確かめる。
final class LocalizationTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    override func tearDown() { L10n.source = .app }

    private func use(_ language: String) throws {
        let folder = Self.root.appendingPathComponent("Resources/\(language).lproj")
        L10n.source = .init(bundle: try XCTUnwrap(Bundle(url: folder)), locale: Locale(identifier: language))
    }

    private func table(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Resources/\(path)"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    /// 引数の番号と型。番号のないものは出てくる順に数える。
    private func arguments(_ format: String) throws -> [Int: String] {
        let regex = try NSRegularExpression(pattern: #"%(?:(\d+)\$)?(#@\w+@|lld|@)"#)
        var result: [Int: String] = [:]
        for (order, match) in regex.matches(in: format, range: NSRange(format.startIndex..., in: format)).enumerated() {
            let number = Range(match.range(at: 1), in: format).flatMap { Int(format[$0]) } ?? order + 1
            let type = String(format[try XCTUnwrap(Range(match.range(at: 2), in: format))])
            result[number] = type.hasPrefix("#@") ? "lld" : type
        }
        return result
    }

    // MARK: 訳文ファイル

    func testKeysAndArgumentsMatch() throws {
        let ja = try table("ja.lproj/Localizable.strings"), en = try table("en.lproj/Localizable.strings")
        let plurals = try table("en.lproj/Localizable.stringsdict")
        XCTAssertTrue(Set(en.keys).isDisjoint(with: plurals.keys))
        XCTAssertEqual(Set(ja.keys), Set(en.keys).union(plurals.keys))
        for (key, value) in ja { XCTAssertEqual(value as? String, key) }
        for (key, value) in en {
            let text = try XCTUnwrap(value as? String)
            XCTAssertEqual(try arguments(text), try arguments(key), key)
            XCTAssertNil(text.range(of: "[ぁ-んァ-ヶ一-龥]", options: .regularExpression), text)
        }
        for (key, value) in plurals {
            let entry = try XCTUnwrap(value as? [String: Any])
            let format = try XCTUnwrap(entry["NSStringLocalizedFormatKey"] as? String)
            XCTAssertEqual(try arguments(format), try arguments(key), key)
            for (name, rule) in entry where name != "NSStringLocalizedFormatKey" {
                XCTAssertTrue(format.contains("#@\(name)@"), key)
                let rule = try XCTUnwrap(rule as? [String: String])
                XCTAssertEqual(rule["NSStringFormatValueTypeKey"], "lld", key)
                XCTAssertNotNil(rule["one"], key)
                XCTAssertNotNil(rule["other"], key)
            }
        }
    }

    /// ソースに書かれた日本語の文字列が、すべて訳文ファイルにあること。使われていない訳も残さない。
    func testEverySourceStringHasKey() throws {
        let keys = Set(try table("ja.lproj/Localizable.strings").keys)
        let literal = try NSRegularExpression(pattern: #""((?:\\\((?:[^()]|\([^()]*\))*\)|\\.|[^"\\])*)""#)
        let marker = "\u{1}"
        func normalized(_ key: String) -> String {
            key.replacingOccurrences(of: "%lld", with: marker).replacingOccurrences(of: "%@", with: marker)
        }
        let known = Set(keys.map(normalized))
        var used: Set<String> = []
        for folder in ["LocalPhotoSheet", "PhotoSheetCore"] {
            let path = Self.root.appendingPathComponent("Sources/\(folder)")
            for file in try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)
            where file.pathExtension == "swift" {
                for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map(String.init)
                where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    for match in literal.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                        let text = String(line[Range(match.range(at: 1), in: line)!])
                            .replacingOccurrences(of: #"\\\((?:[^()]|\([^()]*\))*\)"#, with: marker,
                                                  options: .regularExpression)
                            .replacingOccurrences(of: "\\n", with: "\n")
                        guard text.range(of: "[ぁ-んァ-ヶ一-龥、・]", options: .regularExpression) != nil
                                || known.contains(text) else { continue }
                        XCTAssertTrue(known.contains(text), "\(file.lastPathComponent): \(text)")
                        used.insert(text)
                    }
                }
            }
        }
        XCTAssertEqual(known.subtracting(used), [])
    }

    // MARK: 英語の文

    private func status(selected: Int, capacity: Int, placed: Int = 0) -> PhotoSelection {
        let items = (0..<max(selected, 1)).map { URL(fileURLWithPath: "/photos/\($0).jpg") }
        var selection = PhotoSelection(items: items, capacity: capacity, placedKeys: (0..<placed).map { "/x/\($0)" })
        for index in 0..<selected { selection.toggle(index) }
        return selection
    }

    func testEnglishCounts() throws {
        try use("en")
        XCTAssertEqual(SheetPreset.all[0].name, "1 photo (1 column × 1 row)")
        XCTAssertEqual(SheetPreset.all[1].name, "2 photos (1 column × 2 rows)")
        XCTAssertEqual(SheetPreset.a4Portrait2x4.name, "8 photos (2 columns × 4 rows)")
        for (count, text) in [(0, "Add 0 Photos"), (1, "Add 1 Photo"), (4, "Add 4 Photos")] {
            XCTAssertEqual(L10n.string("選択した\(count)枚を追加"), text)
        }
        for (count, text) in [(0, "0 more photos"), (1, "1 more photo"), (6, "6 more photos")] {
            XCTAssertEqual(L10n.string("写真を選んでください（あと\(count)枚追加できます）"), "Choose photos. You can add \(text).")
        }
        XCTAssertEqual(L10n.string("先頭の\(1)枚を追加"), "Add First Photo")
        XCTAssertEqual(L10n.string("先頭の\(3)枚を追加"), "Add First 3 Photos")

        XCTAssertEqual(status(selected: 10, capacity: 8, placed: 2).guidance,
                       "You selected 10 photos, but only 6 slots are available. Deselect 4 photos to continue.")
        XCTAssertEqual(status(selected: 2, capacity: 1).guidance,
                       "You selected 2 photos, but only 1 slot is available. Deselect 1 photo to continue.")
        XCTAssertEqual(status(selected: 1, capacity: 8, placed: 8).guidance,
                       "You selected 1 photo, but only 0 slots are available. Deselect 1 photo to continue.")
        XCTAssertEqual(status(selected: 0, capacity: 8, placed: 2).guidance, "0 selected | 6 more available")

        var one = status(selected: 0, capacity: 8, placed: 2)
        XCTAssertEqual(one.summary, "1 photo | 2 of 8 on sheet | ")
        one.markUnreadable(0)
        XCTAssertEqual(one.summary, "1 photo (1 unreadable) | 2 of 8 on sheet | ")
        XCTAssertEqual(SheetPreset.all[2].switchRefusal(photoCount: 5),
                       "The sheet has 5 photos. To use the 4-photo layout, remove 1 photo first.")
    }

    func testEnglishPrintWarnings() throws {
        try use("en")
        let preset = SheetPreset.a4Portrait2x4, a4 = CGSize(width: 595, height: 842)
        let area = CGRect(x: 8.5, y: 8.5, width: 578.3, height: 824.9)
        func warning(_ paper: CGSize, _ imageable: CGRect, _ scale: CGFloat) -> String? {
            SheetPrinting.warning(preset: preset, paperSize: paper, imageable: imageable, scale: scale)
        }
        XCTAssertNil(warning(a4, area, 1))
        XCTAssertEqual(warning(CGSize(width: 612, height: 792), area, 1),
                       "The selected paper (216×279 mm) isn’t 210×297 mm portrait. Change the paper size and orientation.")
        XCTAssertEqual(warning(a4, area, 0.9), "The scale isn’t 100%. Photo sizes and positions will change.")
        let narrow = try XCTUnwrap(warning(a4, CGRect(x: 18, y: 8.5, width: 559, height: 824.9), 1))
        XCTAssertTrue(narrow.hasSuffix("(left 1.3 mm, right 1.4 mm)."), narrow)
        XCTAssertEqual(L10n.string("写真の枠は印刷可能領域に収まっています（倍率100%）。"),
                       "All photo frames are within the printable area (100% scale).")
    }

    /// 日本語の訳文ファイルを引いても、これまでの文と変わらないこと。
    func testJapaneseIsUnchanged() throws {
        try use("ja")
        XCTAssertEqual(SheetPreset.a4Portrait2x4.name, "8枚（2列 × 4行）")
        XCTAssertEqual(status(selected: 10, capacity: 8, placed: 2).guidance,
                       "10枚選択中です。空きは6枠です。あと4枚解除してください")
        XCTAssertEqual(L10n.string("倍率が100%ではありません。写真の大きさと位置が変わります。"),
                       "倍率が100%ではありません。写真の大きさと位置が変わります。")
    }
}
