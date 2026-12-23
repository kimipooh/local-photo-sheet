import AppKit
import PhotoSheetCore

/// 標準の印刷ダイアログ。選択中のプリンタ・用紙に問題があれば警告を表示し、
/// プリントを押した後にも、続けるかどうかを確かめる。
final class SheetPrintPanel: NSPrintPanel {
    private let preset: SheetPreset

    init(preset: SheetPreset) {
        self.preset = preset
        super.init()
        // 倍率・向き・ページ範囲は配置が崩れるため出さない。
        options = [.showsCopies, .showsPaperSize, .showsPreview]
        addAccessoryController(PrintCheckController(preset: preset))
    }

    override func runModal(with printInfo: NSPrintInfo) -> Int {
        while true {
            let result = super.runModal(with: printInfo)
            guard result == NSApplication.ModalResponse.OK.rawValue,
                  let warning = SheetPrinting.warning(preset: preset, info: printInfo)
            else { return result }

            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.string("このままプリントしますか？")
            alert.informativeText = warning
            alert.addButton(withTitle: L10n.string("設定に戻る"))
            alert.addButton(withTitle: L10n.string("このままプリント"))
            alert.addButton(withTitle: L10n.string("キャンセル"))
            switch alert.runModal() {
            case .alertFirstButtonReturn: continue
            case .alertSecondButtonReturn: return result
            default: return NSApplication.ModalResponse.cancel.rawValue
            }
        }
    }
}

private final class PrintCheckController: NSViewController, NSPrintPanelAccessorizing {
    private let preset: SheetPreset
    private let label = NSTextField(wrappingLabelWithString: "")
    private var timer: Timer?

    init(preset: SheetPreset) {
        self.preset = preset
        super.init(nibName: nil, bundle: nil)
        title = L10n.string("配置の確認")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        label.preferredMaxLayoutWidth = 320
        label.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 76))
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            label.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -8),
        ])
        view = container
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refresh()
        // プリンタの変更は必ずしもKVOで通知されないため、表示中は定期的に確かめる。
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        timer?.invalidate()
        timer = nil
    }

    private var message: (text: String, isWarning: Bool) {
        guard let info = representedObject as? NSPrintInfo else { return ("", false) }
        if let warning = SheetPrinting.warning(preset: preset, info: info) { return ("⚠️ " + warning, true) }
        return (L10n.string("写真の枠は印刷可能領域に収まっています（倍率100%）。"), false)
    }

    private func refresh() {
        let message = self.message
        guard label.stringValue != message.text else { return }
        label.stringValue = message.text
        label.textColor = message.isWarning ? .systemRed : .secondaryLabelColor
    }

    func localizedSummaryItems() -> [[NSPrintPanel.AccessorySummaryKey: String]] {
        [[.itemName: L10n.string("配置の確認"), .itemDescription: message.text]]
    }
}
