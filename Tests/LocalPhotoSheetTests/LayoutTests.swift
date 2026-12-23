import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import LocalPhotoSheet
@testable import PhotoSheetCore

/// 案内が出た回数を数え、先頭のボタンで閉じる。
@MainActor
private final class AlertDismisser {
    private(set) var count = 0
    private weak var last: NSWindow?

    func check() {
        guard let window = NSApp.modalWindow else { return }
        if window !== last { count += 1 }
        last = window
        NSApp.stopModal(withCode: .alertFirstButtonReturn)
        // stopModalは次のイベントを処理するまで効かないため、空のイベントを送る。
        if let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
                                          windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) {
            NSApp.postEvent(event, atStart: false)
        }
    }
}

/// レイアウトの切り替えと、枠数に応じた配置・上限。
@MainActor
final class LayoutTests: XCTestCase {
    private var folder: URL!
    private var window: NSWindow!
    private var model: SheetModel!
    private var dismiss: Timer!
    private var dismisser: AlertDismisser!
    private var alerts: Int { dismisser.count }

    override func setUp() async throws {
        _ = NSApplication.shared
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 440),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        model = SheetModel()
        model.window = window
        // 案内は数えたうえで、既定のボタン（先頭）で閉じる。
        let dismisser = AlertDismisser()
        self.dismisser = dismisser
        dismiss = Timer(timeInterval: 0.05, repeats: true) { _ in MainActor.assumeIsolated { dismisser.check() } }
        RunLoop.main.add(dismiss, forMode: .common)
    }

    override func tearDown() async throws {
        dismiss.invalidate()
        model.pickerWindow?.close()
        window.close()
        try FileManager.default.removeItem(at: folder)
    }

    private func makeImages(_ range: ClosedRange<Int>) throws -> [URL] {
        try range.map { n in
            let c = CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            let url = folder.appendingPathComponent("\(n).png")
            let d = try XCTUnwrap(CGImageDestinationCreateWithURL(
                url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(d, c.makeImage()!, nil)
            XCTAssertTrue(CGImageDestinationFinalize(d))
            return url
        }
    }

    private func add(_ urls: [URL]) async {
        model.add(urls)
        for _ in 0..<500 where model.isLoading { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.isLoading)
    }

    private func layout(_ count: Int) throws -> SheetPreset {
        try XCTUnwrap(SheetPreset.all.first { $0.capacity == count })
    }

    private var names: [String] { model.photos.map { String($0.name.dropLast(4)) } }

    func testSwitchKeepsOrderAndRefusesWhenTooSmall() async throws {
        XCTAssertEqual(model.preset.capacity, 8)
        await add(try makeImages(1...4))
        model.swap(0, 3)
        model.moveToEnd(1)
        model.mode = .fill
        let order = ["4", "3", "1", "2"]
        XCTAssertEqual(names, order)

        model.selectLayout(try layout(4).id)
        XCTAssertEqual(model.preset.capacity, 4)
        XCTAssertEqual(names, order)
        XCTAssertEqual(alerts, 0)

        model.selectLayout(try layout(2).id)
        XCTAssertEqual(alerts, 1)
        XCTAssertEqual(model.preset.capacity, 4)
        XCTAssertEqual(names, order)

        model.selectLayout(try layout(4).id)
        XCTAssertEqual(alerts, 1)
        XCTAssertEqual(names, order)
        XCTAssertEqual(model.mode, .fill)
    }

    func testCapacityFollowsLayoutAndSurvivesClear() async throws {
        let urls = try makeImages(1...20)
        model.selectLayout(try layout(16).id)
        await add(Array(urls[0..<9]))
        XCTAssertEqual(names, (1...9).map(String.init))
        XCTAssertEqual(alerts, 0)

        // 残り7枠へ11枚。案内のうえ、先頭の7枚だけが入る。
        await add(Array(urls[9..<20]))
        XCTAssertEqual(alerts, 1)
        XCTAssertEqual(names, (1...16).map(String.init))

        model.clear()
        XCTAssertTrue(model.photos.isEmpty)
        XCTAssertEqual(model.preset.capacity, 16)
    }

    func testPickerUsesLayoutCapacityAndBlocksSwitch() async throws {
        _ = try makeImages(1...17)
        model.selectLayout(try layout(16).id)
        model.openPicker(folder)
        let picker = try XCTUnwrap(model.pickerWindow).pickerModel
        for _ in 0..<500 where picker.phase == .loading { try await Task.sleep(for: .milliseconds(10)) }
        picker.selectAll()
        XCTAssertEqual(picker.selection.excess, 1)
        XCTAssertFalse(picker.canAdd)

        model.selectLayout(try layout(4).id)
        XCTAssertEqual(model.preset.capacity, 16)

        picker.click(16, extending: false)
        XCTAssertTrue(picker.canAdd)
        picker.confirm()
        for _ in 0..<500 where model.isPicking { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(names, (1...16).map(String.init))
    }

    /// 最小のウインドウに近い大きさでも、16枠のプレビューで選択と入れ替えができること。
    func testPreviewSwapsInSixteenSlots() async throws {
        model.selectLayout(try layout(16).id)
        await add(try makeImages(1...16))
        let view = SheetPreviewView(model: model)
        view.frame = NSRect(x: 0, y: 0, width: 700, height: 440)
        window.contentView = view

        func send(_ type: NSEvent.EventType, _ slot: Int) throws -> NSEvent {
            let rect = view.viewRect(ofSlot: slot)
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: view.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        view.mouseDown(with: try send(.leftMouseDown, 3))
        XCTAssertEqual(model.selectedIndex, 3)
        view.mouseDragged(with: try send(.leftMouseDragged, 12))
        view.mouseUp(with: try send(.leftMouseUp, 12))
        XCTAssertEqual(names[3], "13")
        XCTAssertEqual(names[12], "4")
        XCTAssertEqual(model.selectedIndex, 12)
    }
}
