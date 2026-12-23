import AppKit
import PhotoSheetCore

/// 用紙のプレビュー。写真はSheetRendererで描き、空き枠や選択表示だけを画面上で重ねる。
final class SheetPreviewView: NSView {
    private let model: SheetModel
    private var dragSource: Int?
    private var dragPoint: NSPoint?
    private var mouseDownPoint: NSPoint = .zero
    private var isFileDropTarget = false

    init(model: SheetModel) {
        self.model = model
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L10n.string("用紙のプレビュー"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { model.window = window }
    }

    // MARK: 座標

    private var scale: CGFloat {
        let paper = model.preset.paperSize
        return max(0.05, min((bounds.width - 40) / paper.width, (bounds.height - 40) / paper.height))
    }

    private var pageRect: CGRect {
        let paper = model.preset.paperSize
        let size = CGSize(width: paper.width * scale, height: paper.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    func viewRect(ofSlot index: Int) -> CGRect {
        let r = model.preset.slotRect(index)
        return CGRect(x: pageRect.minX + r.minX * scale, y: pageRect.minY + r.minY * scale,
                      width: r.width * scale, height: r.height * scale)
    }

    private func slot(at point: NSPoint) -> Int? {
        (0..<model.preset.capacity).first { viewRect(ofSlot: $0).contains(point) }
    }

    // MARK: 描画

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 6,
                          color: NSColor.black.withAlphaComponent(0.35).cgColor)
        context.setFillColor(.white)
        context.fill(pageRect)
        context.restoreGState()

        let photos = model.photos
        context.saveGState()
        context.translateBy(x: pageRect.minX, y: pageRect.minY)
        context.scaleBy(x: scale, y: scale)
        SheetRenderer.draw(in: context, preset: model.preset, mode: model.mode,
                           count: photos.count) { photos[$0].preview }
        context.restoreGState()

        for index in photos.count..<max(photos.count, model.preset.capacity) { drawEmptySlot(index) }
        if let index = model.selectedIndex {
            stroke(viewRect(ofSlot: index), color: .controlAccentColor, width: 3)
        }
        drawDrag()
        if isFileDropTarget {
            stroke(pageRect.insetBy(dx: -4, dy: -4), color: .controlAccentColor, width: 4)
        }
    }

    private func drawEmptySlot(_ index: Int) {
        let rect = viewRect(ofSlot: index)
        let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        path.setLineDash([5, 4], count: 2, phase: 0)
        NSColor(white: 0.7, alpha: 1).setStroke()
        path.stroke()
        let text = NSAttributedString(string: "\(index + 1)", attributes: [
            .font: NSFont.systemFont(ofSize: max(12, rect.height * 0.2), weight: .light),
            .foregroundColor: NSColor(white: 0.7, alpha: 1),
        ])
        let size = text.size()
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    private func drawDrag() {
        guard let source = dragSource, let point = dragPoint, model.photos.indices.contains(source)
        else { return }
        if let target = slot(at: point), target != source {
            let rect = viewRect(ofSlot: target)
            NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
            rect.fill(using: .sourceOver)
            stroke(rect, color: .controlAccentColor, width: 3)
        }
        let label = NSAttributedString(string: " \(model.photos[source].name) ", attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.controlAccentColor,
        ])
        label.draw(at: NSPoint(x: point.x + 10, y: point.y - 8))
    }

    private func stroke(_ rect: CGRect, color: NSColor, width: CGFloat) {
        let path = NSBezierPath(rect: rect)
        path.lineWidth = width
        color.setStroke()
        path.stroke()
    }

    // MARK: 選択・入れ替え・削除

    // 選択画面を開いている間は、空き枠の数が変わる操作を受け付けない。
    override func mouseDown(with event: NSEvent) {
        guard !model.isPicking else { return NSSound.beep() }
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        mouseDownPoint = point
        if let index = slot(at: point), model.photos.indices.contains(index) {
            model.selection = model.photos[index].id
            dragSource = index
        } else {
            model.selection = nil
            dragSource = nil
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragSource != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragPoint == nil, hypot(point.x - mouseDownPoint.x, point.y - mouseDownPoint.y) < 4 { return }
        dragPoint = point
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragSource = nil
            dragPoint = nil
            needsDisplay = true
        }
        guard let source = dragSource, dragPoint != nil,
              let target = slot(at: convert(event.locationInWindow, from: nil)) else { return }
        // 空き枠へ落とした場合は最後へ移す（途中に空き枠は作らない）。
        if target < model.photos.count { model.swap(source, target) } else { model.moveToEnd(source) }
    }

    override func keyDown(with event: NSEvent) {
        guard !model.isPicking else { return NSSound.beep() }
        switch event.specialKey {
        case .delete?, .deleteForward?, .backspace?: model.removeSelected()
        default: super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard !model.isPicking, let index = slot(at: convert(event.locationInWindow, from: nil)),
              model.photos.indices.contains(index) else { return nil }
        model.selection = model.photos[index].id
        let menu = NSMenu()
        let title = menu.addItem(withTitle: model.photos[index].name, action: nil, keyEquivalent: "")
        title.isEnabled = false
        let item = menu.addItem(withTitle: L10n.string("削除"), action: #selector(removeFromMenu), keyEquivalent: "")
        item.target = self
        return menu
    }

    @objc private func removeFromMenu() { model.removeSelected() }

    // MARK: Finderからのドロップ

    private func fileURLs(_ sender: NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard model.canAdd, !fileURLs(sender).isEmpty else { return [] }
        isFileDropTarget = true
        needsDisplay = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isFileDropTarget = false
        needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isFileDropTarget = false
        needsDisplay = true
        let urls = fileURLs(sender)
        guard !urls.isEmpty else { return false }
        // ドロップ処理を先に終え、Finder側を待たせない。
        DispatchQueue.main.async { [model] in model.add(urls) }
        return true
    }
}
