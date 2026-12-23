import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoSheetCore

final class PhotoSelectionTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func selection(_ count: Int, placed: [Int] = [], elsewhere: Int = 0) -> PhotoSelection {
        let items = (0..<count).map { URL(fileURLWithPath: "/photos/\($0 + 1).jpg") }
        return PhotoSelection(items: items, capacity: 8,
                              placedKeys: placed.map { Photo.fileKey(items[$0]) }
                                + (0..<elsewhere).map { "/elsewhere/\($0).jpg" })
    }

    @discardableResult
    private func save(_ name: String, _ type: UTType, width: Int = 60, height: Int = 30, orientation: Int = 1) -> URL {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let url = folder.appendingPathComponent(name)
        let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(d))
        return url
    }

    // MARK: 選択

    func testToggleKeepsDisplayOrder() {
        var s = selection(10)
        for i in [7, 1, 4] { s.toggle(i) }
        XCTAssertEqual(s.selectedURLs.map(\.lastPathComponent), ["2.jpg", "5.jpg", "8.jpg"])
        XCTAssertEqual([1, 4, 7].map { s.slotNumber(for: $0) }, [1, 2, 3])
        s.toggle(4)
        XCTAssertEqual(s.selected, [1, 7])
        XCTAssertNil(s.slotNumber(for: 4))
    }

    func testRangeUsesLastAnchorAndKeepsEarlierSelection() {
        var s = selection(20)
        s.toggle(0)
        s.toggle(5)
        s.extend(to: 9)
        XCTAssertEqual(s.selected, [0, 5, 6, 7, 8, 9])
        s.extend(to: 3) // 同じ基点から取り直す
        XCTAssertEqual(s.selected, [0, 3, 4, 5])
        s.clear()
        s.extend(to: 4) // 基点がなければ1枚だけ選ぶ
        XCTAssertEqual(s.selected, [4])
    }

    func testPlacedPhotosAreExcluded() {
        var s = selection(8, placed: [0, 3])
        s.toggle(0)
        XCTAssertTrue(s.selected.isEmpty)
        s.toggle(1)
        s.extend(to: 5)
        XCTAssertEqual(s.selected, [1, 2, 4, 5])
        s.selectAll()
        XCTAssertEqual(s.selected, [1, 2, 4, 5, 6, 7])
        XCTAssertTrue(s.canAdd)
        XCTAssertEqual(s.slotNumber(for: 1), 3)
        XCTAssertEqual(s.slotNumber(for: 7), 8)
    }

    func testExcessIsKeptAndRecoverable() {
        var s = selection(12, placed: [0, 1])
        s.selectAll()
        XCTAssertEqual(s.selected.count, 10)
        XCTAssertFalse(s.canAdd)
        XCTAssertNil(s.slotNumber(for: 2))
        XCTAssertEqual(s.guidance, "10枚選択中です。空きは6枠です。あと4枚解除してください")
        for i in 2...5 { s.toggle(i) }
        XCTAssertTrue(s.canAdd)
        XCTAssertEqual(s.slotNumber(for: 6), 3)
    }

    func testStatusText() {
        var s = selection(32, elsewhere: 2)
        for i in 0..<4 { s.toggle(i) }
        XCTAssertEqual(s.summary + s.guidance, "写真32枚 ｜ 配置済み2/8枚 ｜ 選択中4枚 ｜ あと2枚選べます")
        s.clear()
        XCTAssertFalse(s.canAdd)
    }

    func testUnreadableIsDroppedWithoutLosingOthers() {
        var s = selection(5)
        s.selectAll()
        s.markUnreadable(2)
        XCTAssertEqual(s.selected, [0, 1, 3, 4])
        s.selectAll()
        s.toggle(2)
        XCTAssertEqual(s.selected, [0, 1, 3, 4])
    }

    // MARK: 一覧

    func testFolderListsOnlyDirectSupportedImages() throws {
        save("写真10.jpg", .jpeg)
        save("写真2.HEIC", .heic)
        save("写真1.png", .png)
        save("動画.gif", .gif)
        save(".隠し.jpg", .jpeg)
        try Data("x".utf8).write(to: folder.appendingPathComponent("メモ.txt"))
        let sub = folder.appendingPathComponent("下の階層.jpg")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        XCTAssertEqual(try PhotoFolder.photos(in: folder).map(\.lastPathComponent),
                       ["写真1.png", "写真2.HEIC", "写真10.jpg"])
        XCTAssertEqual(try PhotoFolder.photos(in: sub), [])
        XCTAssertThrowsError(try PhotoFolder.photos(in: folder.appendingPathComponent("ない")))
    }

    func testSameFileIsRecognizedThroughLinkedFolder() throws {
        let photos = folder.appendingPathComponent("photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        let photo = try XCTUnwrap(Photo(url: save("photos/a.png", .png)))
        save("photos/b.png", .png)
        let link = folder.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: photos)
        let s = PhotoSelection(items: try PhotoFolder.photos(in: link), capacity: 8, placedKeys: [photo.fileKey])
        XCTAssertEqual(s.items.count, 2)
        XCTAssertEqual(s.placed, [0])
        XCTAssertEqual(Photo.fileKey(link.appendingPathComponent("a.png")), photo.fileKey)
    }

    // MARK: 縮小画像

    func testThumbnailIsUprightAndLimited() throws {
        let url = save("縦.jpg", .jpeg, width: 3000, height: 2000, orientation: 6)
        let image = try XCTUnwrap(ThumbnailStore.makeThumbnail(url, maxPixel: 512))
        XCTAssertEqual(image.height, 512)
        XCTAssertEqual(Double(image.width), 512 * 2 / 3, accuracy: 1)
        XCTAssertEqual(ThumbnailStore.pixelSize(for: 120, scale: 2), 256)
        XCTAssertEqual(ThumbnailStore.pixelSize(for: 480, scale: 3), 1024)
    }

    func testStoreReportsUnreadableAndDropsCancelledRequests() throws {
        let good = save("a.png", .png)
        let broken = folder.appendingPathComponent("b.jpg")
        try Data("broken".utf8).write(to: broken)
        let store = ThumbnailStore()
        let loaded = expectation(description: "読み込み"), failed = expectation(description: "失敗")
        let cancelled = expectation(description: "取り消し")
        cancelled.isInverted = true
        _ = store.request(good, points: 100, scale: 1) { if case .image = $0 { loaded.fulfill() } }
        _ = store.request(broken, points: 100, scale: 1) { if case .unreadable = $0 { failed.fulfill() } }
        store.request(good, points: 400, scale: 1) { _ in cancelled.fulfill() }.cancel()
        wait(for: [loaded, failed], timeout: 5)
        wait(for: [cancelled], timeout: 0.3)
        XCTAssertEqual(store.cached(good, points: 100, scale: 1)?.isExact, true)
        XCTAssertNil(store.cached(broken, points: 100, scale: 1))
    }
}
