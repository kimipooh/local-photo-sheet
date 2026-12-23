import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoSheetCore

final class SheetTests: XCTestCase {
    private let preset = SheetPreset.a4Portrait2x4
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    // MARK: 補助

    private struct RGB: Equatable { var r: UInt8, g: UInt8, b: UInt8 }

    private func bitmap(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    }

    /// 左上原点のピクセル。
    private func pixel(_ c: CGContext, _ x: Int, _ y: Int) -> RGB {
        let p = c.data!.assumingMemoryBound(to: UInt8.self) + (y * c.width + x) * 4
        return RGB(r: p[0], g: p[1], b: p[2])
    }

    /// 四隅の色がすべて異なる画像（左上:赤 右上:緑 左下:青 右下:黒）。
    private func quadrants(_ w: Int, _ h: Int) -> CGImage {
        let c = bitmap(w, h)
        let colors: [(CGColor, CGRect)] = [
            (CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), CGRect(x: 0, y: h / 2, width: w / 2, height: h / 2)),
            (CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1), CGRect(x: w / 2, y: h / 2, width: w / 2, height: h / 2)),
            (CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), CGRect(x: 0, y: 0, width: w / 2, height: h / 2)),
            (CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1), CGRect(x: w / 2, y: 0, width: w / 2, height: h / 2)),
        ]
        for (color, rect) in colors { c.setFillColor(color); c.fill(rect) }
        return c.makeImage()!
    }

    @discardableResult
    private func save(_ image: CGImage, _ name: String, _ type: UTType, orientation: Int = 1) -> URL {
        let url = folder.appendingPathComponent(name)
        let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, image, [
            kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 1.0,
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(d))
        return url
    }

    private func dominant(_ p: RGB) -> String {
        switch (p.r > 128, p.g > 128, p.b > 128) {
        case (true, false, false): return "R"
        case (false, true, false): return "G"
        case (false, false, true): return "B"
        case (false, false, false): return "K"
        case (true, true, true): return "W"
        default: return "?"
        }
    }

    private func corners(_ c: CGContext) -> String {
        let x = c.width / 4, y = c.height / 4
        return [(x, y), (c.width - x, y), (x, c.height - y), (c.width - x, c.height - y)]
            .map { dominant(pixel(c, $0.0, $0.1)) }.joined()
    }

    /// PDFを1 mm = 10 pxで描く。
    private func rasterize(_ data: Data) throws -> CGContext {
        let doc = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        XCTAssertEqual(doc.numberOfPages, 1)
        let page = try XCTUnwrap(doc.page(at: 1))
        let c = bitmap(2100, 2970)
        c.setFillColor(.white)
        c.fill(CGRect(x: 0, y: 0, width: 2100, height: 2970))
        c.scaleBy(x: 254.0 / 72, y: 254.0 / 72)
        c.drawPDFPage(page)
        return c
    }

    /// 白以外の画素の範囲（左上原点・px）。枠の周囲1.4 mmまで調べ、はみ出しも検出する。
    private func inkBounds(_ c: CGContext, around slot: CGRect) -> CGRect {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        let area = CGRect(x: slot.minX * 10, y: slot.minY * 10, width: slot.width * 10, height: slot.height * 10)
            .insetBy(dx: -14, dy: -14).integral
        for y in Int(area.minY)..<Int(area.maxY) {
            for x in Int(area.minX)..<Int(area.maxX) {
                let p = pixel(c, x, y)
                if min(p.r, p.g, p.b) < 128 {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    private func assertRect(_ a: CGRect, _ b: CGRect, accuracy: CGFloat, _ message: String,
                            line: UInt = #line) {
        XCTAssertEqual(a.minX, b.minX, accuracy: accuracy, message, line: line)
        XCTAssertEqual(a.minY, b.minY, accuracy: accuracy, message, line: line)
        XCTAssertEqual(a.maxX, b.maxX, accuracy: accuracy, message, line: line)
        XCTAssertEqual(a.maxY, b.maxY, accuracy: accuracy, message, line: line)
    }

    private func document(_ mode: FitMode) -> SheetDocument {
        let sizes = [(600, 400), (400, 600), (500, 500), (800, 450), (450, 800), (600, 450), (450, 600), (1000, 400)]
        let urls = sizes.enumerated().map { save(quadrants($1.0, $1.1), "p\($0 + 1).png", .png) }
        return SheetDocument(preset: preset, mode: mode, photos: PhotoLoader.load(urls).photos)
    }

    /// 出力PDFの各枠について、寸法・位置・上下左右を確かめる。
    private func check(_ data: Data, _ doc: SheetDocument, accuracy: CGFloat) throws {
        let c = try rasterize(data)
        for i in 0..<8 {
            let slot = preset.slotRectMM(i)
            var expected = SheetRenderer.placement(of: doc.photos[i].pixelSize, in: slot, mode: doc.mode)
                .intersection(slot)
            let mid = CGPoint(x: expected.midX * 10, y: expected.midY * 10)
            expected = CGRect(x: expected.minX * 10, y: expected.minY * 10,
                              width: expected.width * 10, height: expected.height * 10)
            assertRect(inkBounds(c, around: slot), expected, accuracy: accuracy, "枠\(i + 1)")
            let colors = [(-50, -50), (50, -50), (-50, 50), (50, 50)]
                .map { dominant(pixel(c, Int(mid.x) + $0.0, Int(mid.y) + $0.1)) }.joined()
            XCTAssertEqual(colors, "RGBK", "枠\(i + 1)の向き")
        }
    }

    // MARK: 配置

    func testPresetGeometry() {
        XCTAssertEqual(preset.capacity, 8)
        XCTAssertEqual(preset.slotSizeMM.width, 98.5, accuracy: 1e-9)
        XCTAssertEqual(preset.slotSizeMM.height, 69.5, accuracy: 1e-9)
        let origins = (0..<8).map { preset.slotRectMM($0).origin }
        XCTAssertEqual(origins.map(\.x), [5, 106.5, 5, 106.5, 5, 106.5, 5, 106.5])
        XCTAssertEqual(origins.map(\.y), [5, 5, 77.5, 77.5, 150, 150, 222.5, 222.5])
        XCTAssertEqual(preset.slotRectMM(7).maxX, 205, accuracy: 1e-9)
        XCTAssertEqual(preset.slotRectMM(7).maxY, 292, accuracy: 1e-9)
    }

    func testOtherPresetNeedsNoCodeChange() throws {
        let other = SheetPreset(id: "t", name: "t", paperMM: CGSize(width: 100, height: 150),
                                columns: 3, rows: 1, marginMM: 4, gapMM: 1)
        XCTAssertEqual(other.capacity, 3)
        XCTAssertEqual(other.slotRectMM(2).maxX, 96, accuracy: 1e-9)
        let doc = SheetDocument(preset: other, mode: .fill, photos: document(.fill).photos)
        let pdf = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: try PDFExporter.data(for: doc) as CFData)!))
        XCTAssertEqual(pdf.page(at: 1)!.getBoxRect(.mediaBox).width, Units.points(mm: 100), accuracy: 0.01)
    }

    // MARK: 読み込み

    func testNaturalOrderFormatsAndFailures() throws {
        let image = quadrants(40, 20)
        let urls = [
            save(image, "写真10.jpg", .jpeg), save(image, "写真2.heic", .heic), save(image, "写真1.png", .png),
            save(image, "gif.gif", .gif),
        ]
        let broken = folder.appendingPathComponent("壊れた.jpg")
        try Data("not an image".utf8).write(to: broken)

        let result = PhotoLoader.load(urls + [broken, folder.appendingPathComponent("ない.jpg")])
        XCTAssertEqual(result.photos.map(\.name), ["写真1.png", "写真2.heic", "写真10.jpg"])
        XCTAssertEqual(Set(result.failedNames), ["gif.gif", "壊れた.jpg", "ない.jpg"])
    }

    /// 8種類の向きすべてで、ImageIO自身の正立処理と同じ結果になること。
    func testAllOrientationsMatchImageIO() throws {
        for (type, ext) in [(UTType.jpeg, "jpg"), (.heic, "heic"), (.png, "png")] {
            for o in 1...8 {
                let url = save(quadrants(320, 160), "o\(o).\(ext)", type, orientation: o)
                let photo = try XCTUnwrap(Photo(url: url))
                let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
                let reference = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 320,
                ] as CFDictionary)!
                XCTAssertEqual(photo.pixelSize, CGSize(width: reference.width, height: reference.height), "\(ext) \(o)")

                let expected = bitmap(reference.width, reference.height)
                expected.draw(reference, in: CGRect(x: 0, y: 0, width: reference.width, height: reference.height))
                for item in [photo.preview, try XCTUnwrap(photo.fullImage())] {
                    let actual = bitmap(reference.width, reference.height)
                    actual.scaleBy(x: CGFloat(reference.width), y: CGFloat(reference.height))
                    actual.concatenate(item.orientation.unitTransform)
                    actual.draw(item.image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                    XCTAssertEqual(corners(actual), corners(expected), "\(ext) \(o)")
                }
            }
        }
    }

    // MARK: PDFと印刷

    func testPDFFit() throws {
        let doc = document(.fit)
        let data = try PDFExporter.data(for: doc)
        let box = CGPDFDocument(CGDataProvider(data: data as CFData)!)!.page(at: 1)!.getBoxRect(.mediaBox)
        XCTAssertEqual(Units.mm(points: box.width), 210, accuracy: 0.01)
        XCTAssertEqual(Units.mm(points: box.height), 297, accuracy: 0.01)
        try check(data, doc, accuracy: 1.5)
    }

    func testPDFFill() throws {
        let doc = document(.fill)
        try check(try PDFExporter.data(for: doc), doc, accuracy: 1.5)
    }

    /// 印刷処理の出力をファイルへ保存し、1ページ・等倍・同じ位置であること。
    func testPrintOperationMatchesPDF() throws {
        for mode in FitMode.allCases {
            let doc = document(mode)
            let url = folder.appendingPathComponent("print-\(mode.rawValue).pdf")
            let info = SheetPrinting.makePrintInfo(for: preset)
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
            let operation = SheetPrinting.makeOperation(for: doc, info: info)
            operation.showsPrintPanel = false
            operation.showsProgressPanel = false
            XCTAssertTrue(operation.run())
            try check(try Data(contentsOf: url), doc, accuracy: 2)
        }
    }

    func testPrintableAreaWarning() {
        let a4 = CGSize(width: 595, height: 842)
        let epson = CGRect(x: 8.5, y: 8.5, width: 578.3, height: 824.9) // EW-M754T A4 フチあり
        XCTAssertNil(SheetPrinting.warning(preset: preset, paperSize: a4, imageable: epson, scale: 1))
        let wide = CGRect(x: 18, y: 18, width: 559, height: 788)
        XCTAssertTrue(SheetPrinting.warning(preset: preset, paperSize: a4, imageable: wide, scale: 1)!.contains("はみ出し"))
        XCTAssertTrue(SheetPrinting.warning(preset: preset, paperSize: CGSize(width: 842, height: 595),
                                            imageable: epson, scale: 1)!.contains("用紙"))
        XCTAssertTrue(SheetPrinting.warning(preset: preset, paperSize: a4, imageable: epson, scale: 0.9)!.contains("倍率"))
    }
}
