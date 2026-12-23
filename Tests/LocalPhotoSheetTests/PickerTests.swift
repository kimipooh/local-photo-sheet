import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import LocalPhotoSheet
@testable import PhotoSheetCore

/// 用紙のウインドウに選択画面を開き、実際のクリックで操作する。
@MainActor
final class PickerTests: XCTestCase {
    private var folder: URL!
    private var window: NSWindow!
    private var model: SheetModel!

    override func setUp() async throws {
        _ = NSApplication.shared
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 900),
                          styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        model = SheetModel()
        model.window = window
        window.orderFront(nil)
    }

    override func tearDown() async throws {
        model.pickerWindow?.close()
        window.close()
        try FileManager.default.removeItem(at: folder)
    }

    // MARK: 補助

    /// 1.png から番号順に、縦長（向き情報つき）と横長を交互に作る。
    private func makeImages(_ count: Int, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for n in 1...count {
            let c = CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            c.setFillColor(NSColor(hue: CGFloat(n % 12) / 12, saturation: 0.6, brightness: 0.9, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
            let d = CGImageDestinationCreateWithURL(
                folder.appendingPathComponent("\(n).jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(d, c.makeImage()!,
                                       [kCGImagePropertyOrientation: n % 2 == 0 ? 6 : 1] as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(d))
        }
    }

    private func wait(_ message: String, line: UInt = #line, until condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), message, line: line)
    }

    private func open(_ folder: URL) async throws -> (PickerWindow, PickerModel) {
        model.openPicker(folder)
        let sheet = try XCTUnwrap(model.pickerWindow)
        let picker = sheet.pickerModel
        await wait("一覧の表示") { picker.phase != .loading && (picker.selection.items.isEmpty || !self.cells(sheet).isEmpty) }
        return (sheet, picker)
    }

    private func collection(_ sheet: NSWindow) -> NSCollectionView? {
        func find(_ view: NSView) -> NSCollectionView? {
            view as? NSCollectionView ?? view.subviews.lazy.compactMap(find).first
        }
        return sheet.contentView.flatMap(find)
    }

    private func cells(_ sheet: NSWindow) -> [PhotoCell] {
        (collection(sheet)?.visibleItems() ?? []).compactMap { $0.view as? PhotoCell }
    }

    /// 番号の写真を画面に出し、その中央を修飾キーつきでクリックする。
    private func click(_ index: Int, in sheet: PickerWindow, _ flags: NSEvent.ModifierFlags = []) async throws {
        let grid = try XCTUnwrap(collection(sheet))
        let frame = try XCTUnwrap(grid.layoutAttributesForItem(at: IndexPath(item: index, section: 0))).frame
        grid.scrollToVisible(frame)
        await wait("セル\(index)の表示") { self.cells(sheet).contains { $0.index == index } }
        let point = grid.convert(NSPoint(x: frame.midX, y: frame.midY), to: nil)
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        // テストは前面のアプリにならないため、sendEventでは最初のクリックが前面化に使われる。
        // 当たり判定で受け手を求め、直接渡す。
        let content = try XCTUnwrap(sheet.contentView)
        let target = content.hitTest(content.superview?.convert(point, from: nil) ?? point)
        XCTAssertEqual((target as? PhotoCell)?.index, index, "クリック位置のセル")
        target?.mouseDown(with: event)
    }

    private var names: [String] { model.photos.map(\.name) }

    // MARK: 操作

    func testSelectAllAndAddEight() async throws {
        try makeImages(8, in: folder)
        let (sheet, picker) = try await open(folder)
        XCTAssertFalse(model.canOutput)
        XCTAssertTrue(sheet.styleMask.contains(.resizable))
        XCTAssertTrue(try XCTUnwrap(sheet.firstResponder).tryToPerform(#selector(NSResponder.selectAll(_:)), with: nil))
        XCTAssertEqual(picker.selection.selected.count, 8)
        picker.confirm()
        await wait("追加") { !self.model.isPicking }
        XCTAssertEqual(names, (1...8).map { "\($0).jpg" })
        XCTAssertFalse(sheet.isVisible)
        for (i, photo) in model.photos.enumerated() {
            XCTAssertEqual(photo.pixelSize.width < photo.pixelSize.height, (i + 1) % 2 == 0, photo.name)
        }
        let data = try PDFExporter.data(for: SheetDocument(preset: model.preset, mode: .fit, photos: model.photos))
        XCTAssertEqual(CGPDFDocument(CGDataProvider(data: data as CFData)!)?.numberOfPages, 1)
    }

    func testClicksRangeResizeAndScrollKeepSelection() async throws {
        try makeImages(60, in: folder)
        let (sheet, picker) = try await open(folder)
        try await click(1, in: sheet)
        try await click(4, in: sheet, .command)
        try await click(40, in: sheet)
        XCTAssertEqual(picker.selection.selected, [1, 4, 40])
        for size in [120.0, 300, 480, 200] {
            picker.thumbnailSize = size
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(picker.selection.selected, [1, 4, 40])
        try await click(43, in: sheet, .shift)
        XCTAssertEqual(picker.selection.selected, [1, 4, 40, 41, 42, 43])
        try await click(4, in: sheet)
        picker.confirm()
        await wait("追加") { !self.model.isPicking }
        XCTAssertEqual(names, ["2.jpg", "41.jpg", "42.jpg", "43.jpg", "44.jpg"])
    }

    /// 2枚配置済みから、超過 → 解除 → 6枚追加。既存の2枚は動かない。
    func testFillRemainingSlotsAfterExcess() async throws {
        try makeImages(12, in: folder)
        model.add([5, 1].map { folder.appendingPathComponent("\($0).jpg") })
        await wait("直接追加") { self.model.photos.count == 2 && !self.model.isLoading }
        let (sheet, picker) = try await open(folder)
        XCTAssertEqual(picker.selection.placed, [0, 4])
        try await click(0, in: sheet)
        XCTAssertTrue(picker.selection.selected.isEmpty)
        picker.selectAll()
        XCTAssertEqual(picker.selection.selected.count, 10)
        XCTAssertFalse(picker.canAdd)
        picker.confirm()
        XCTAssertFalse(picker.isAdding)
        for i in [1, 2, 3, 11] { try await click(i, in: sheet) }
        XCTAssertTrue(picker.canAdd)
        picker.confirm()
        await wait("追加") { !self.model.isPicking }
        XCTAssertEqual(names, ["1.jpg", "5.jpg", "6.jpg", "7.jpg", "8.jpg", "9.jpg", "10.jpg", "11.jpg"])
    }

    func testCancelAndCloseLeaveSheetUnchanged() async throws {
        try makeImages(4, in: folder)
        model.add([folder.appendingPathComponent("3.jpg")])
        await wait("直接追加") { self.model.photos.count == 1 && !self.model.isLoading }
        let before = model.photos.map(\.id)
        for close in [false, true] {
            let (sheet, picker) = try await open(folder)
            picker.selectAll()
            if close { sheet.performClose(nil) } else { picker.confirm(); picker.cancel() }
            XCTAssertFalse(model.isPicking)
            XCTAssertFalse(sheet.isVisible)
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(model.photos.map(\.id), before)
        }
    }

    /// 写真をクリックした後（一覧に入力先がある状態）でも、Escで取り消せること。
    func testEscapeCancelsAfterClick() async throws {
        try makeImages(4, in: folder)
        let (sheet, picker) = try await open(folder)
        try await click(1, in: sheet)
        XCTAssertEqual(picker.selection.selected, [1])
        sheet.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: sheet.windowNumber, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)))
        await wait("取り消し") { !self.model.isPicking }
        XCTAssertTrue(model.photos.isEmpty)
    }

    func testClosingOwnerClosesPicker() async throws {
        try makeImages(2, in: folder)
        let (sheet, picker) = try await open(folder)
        picker.selectAll()
        window.close()
        XCTAssertFalse(sheet.isVisible)
        XCTAssertFalse(model.isPicking)
        XCTAssertTrue(model.photos.isEmpty)
    }

    /// ズームで画面いっぱいまで広がり、選択が残ること。
    func testWindowCanBeEnlarged() async throws {
        try makeImages(6, in: folder)
        let (sheet, picker) = try await open(folder)
        picker.selectAll()
        let area = try XCTUnwrap(sheet.screen ?? NSScreen.main).visibleFrame
        XCTAssertTrue(area.contains(sheet.frame))
        sheet.setFrame(area, display: true)
        XCTAssertEqual(sheet.frame.size, area.size)
        XCTAssertNil(sheet.sheetParent)
        XCTAssertEqual(picker.selection.selected.count, 6)
    }

    // MARK: フォルダと読み込み失敗

    func testUnreadableFilesKeepOtherSelection() async throws {
        try makeImages(3, in: folder)
        try Data("broken".utf8).write(to: folder.appendingPathComponent("2.jpg"))
        let (_, picker) = try await open(folder)
        picker.selectAll()
        await wait("読めない画像の検出") { picker.selection.unreadable == [1] }
        XCTAssertEqual(picker.selection.selected, [0, 2])

        // 一覧の表示後に読めなくなった場合は、1枚も追加せず、残りの選択を保つ。
        await wait("縮小画像") { picker.selection.items.indices.filter { $0 != 1 }.allSatisfy {
            picker.thumbnails.cached(picker.selection.items[$0], points: 200, scale: 1) != nil } }
        try Data("broken".utf8).write(to: folder.appendingPathComponent("3.jpg"))
        let dismiss = Timer(timeInterval: 0.05, repeats: true) { _ in
            MainActor.assumeIsolated { if NSApp.modalWindow != nil { NSApp.abortModal() } }
        }
        RunLoop.main.add(dismiss, forMode: .common)
        defer { dismiss.invalidate() }
        picker.confirm()
        await wait("失敗の検出") { picker.selection.unreadable == [1, 2] && !picker.isAdding }
        XCTAssertTrue(model.photos.isEmpty)
        XCTAssertTrue(model.isPicking)
        XCTAssertEqual(picker.selection.selected, [0])

        // 開けないフォルダへの変更でも、元の一覧と選択を保つ。
        picker.load(folder.appendingPathComponent("ない"))
        await wait("元の一覧へ戻る") { picker.phase == .ready }
        XCTAssertEqual(picker.folder, folder)
        XCTAssertEqual(picker.selection.selected, [0])
    }

    func testFolderChangeClearsSelectionAndHandlesEmptyFolder() async throws {
        let a = folder.appendingPathComponent("a"), empty = folder.appendingPathComponent("empty")
        try makeImages(3, in: a)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let (_, picker) = try await open(a)
        picker.selectAll()
        picker.load(empty)
        await wait("空のフォルダ") { picker.phase == .ready }
        XCTAssertTrue(picker.selection.items.isEmpty)
        XCTAssertTrue(picker.selection.selected.isEmpty)
        XCTAssertFalse(picker.canAdd)
    }

    /// 同じファイル名を持つ別フォルダへ続けて切り替え、大きく送っても、各セルが自分の写真を出すこと。
    func testCellsNeverShowAnotherPhoto() async throws {
        let a = folder.appendingPathComponent("a"), b = folder.appendingPathComponent("b")
        try makeImages(80, in: a)
        try makeImages(80, in: b)
        let (sheet, picker) = try await open(a)
        let grid = try XCTUnwrap(collection(sheet))
        for step in 0..<40 {
            if step % 10 == 5 { picker.load(step % 20 == 5 ? b : a) }
            grid.scroll(NSPoint(x: 0, y: CGFloat((step * 1777) % 3000)))
            try await Task.sleep(for: .milliseconds(10))
            for cell in cells(sheet) where cell.imageURL != nil { XCTAssertEqual(cell.imageURL, cell.url) }
        }
        await wait("全セルの表示") { self.cells(sheet).allSatisfy { $0.imageURL != nil && $0.imageURL == $0.url } }
        XCTAssertEqual(cells(sheet).first?.url?.deletingLastPathComponent().lastPathComponent, "a")
    }
}
