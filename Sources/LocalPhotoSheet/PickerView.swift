import PhotoSheetCore
import SwiftUI

/// 選択画面のウインドウ。端のドラッグやズームボタンで広げられるよう、シートではなく通常のウインドウにする。
final class PickerWindow: NSWindow {
    let pickerModel: PickerModel
    private var isClosing = false

    init(model: PickerModel) {
        pickerModel = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 720),
                   styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        title = L10n.string("写真を選ぶ")
        let host = NSHostingView(rootView: PickerView(model: model))
        host.sizingOptions = [.minSize]
        contentView = host
    }

    // 閉じる操作は取り消しとして扱う。
    override func close() {
        guard !isClosing else { return }
        isClosing = true
        pickerModel.cancel()
        parent?.removeChildWindow(self)
        super.close()
    }

    /// 用紙のウインドウの中央に、画面からはみ出さない大きさで出す。
    func show(over owner: NSWindow) {
        if let area = (owner.screen ?? NSScreen.main)?.visibleFrame {
            var rect = frame
            rect.size.width = min(rect.width, area.width)
            rect.size.height = min(rect.height, area.height)
            rect.origin.x = min(max(owner.frame.midX - rect.width / 2, area.minX), area.maxX - rect.width)
            rect.origin.y = min(max(owner.frame.midY - rect.height / 2, area.minY), area.maxY - rect.height)
            setFrame(rect, display: false)
        }
        owner.addChildWindow(self, ordered: .above)
        // 用紙のウインドウが閉じられたら、選択画面だけが残らないよう一緒に閉じる。
        NotificationCenter.default.addObserver(
            self, selector: #selector(close), name: NSWindow.willCloseNotification, object: owner)
        makeKeyAndOrderFront(nil)
    }

    // 「すべてを選択」は、この画面のどこに入力先があっても写真に対して働く。
    override func selectAll(_ sender: Any?) { pickerModel.selectAll() }
}

struct PickerView: View {
    @ObservedObject var model: PickerModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("フォルダを変更…") { model.changeFolder() }
                    .disabled(model.isAdding)
                    .help("フォルダを変えると、まだ追加していない選択は解除されます")
                Text(model.folder.lastPathComponent)
                    .fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                    .help(model.folder.path)
                Spacer()
                Image(systemName: "photo").imageScale(.small).foregroundStyle(.secondary)
                Slider(value: $model.thumbnailSize, in: PickerModel.thumbnailSizes) { Text("表示サイズ") }
                    .labelsHidden()
                    .frame(width: 160)
                    .help("サムネイルの大きさ")
                Image(systemName: "photo").imageScale(.large).foregroundStyle(.secondary)
                Button("すべて選択") { model.selectAll() }
                    .disabled(!model.isInteractive || !model.selection.hasSelectable)
                    .help("このフォルダの追加できる写真をすべて選びます（⌘A）")
                Button("選択解除") { model.clearSelection() }
                    .disabled(!model.isInteractive || model.selection.selected.isEmpty)
            }
            .padding(10)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    // 幅が足りなければ文字を縮め、それでも足りなければ選択の案内だけを出す。
                    ViewThatFits(in: .horizontal) {
                        status
                        status.font(.system(size: 10.5))
                        guidance
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    Text("一覧の表示順に追加します。チェックの番号は、写真が入る枠の番号です。Shift＋クリックで範囲を選べます。")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if model.isAdding { ProgressView().controlSize(.small) }
                Button("キャンセル") { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.string("選択した\(model.selection.selected.count)枚を追加")) { model.confirm() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canAdd)
            }
            .padding(10)
        }
        .frame(minWidth: 820, minHeight: 480)
    }

    private var status: some View {
        HStack(spacing: 0) {
            Text(model.selection.summary)
            guidance
        }
    }

    private var guidance: some View {
        Text(model.selection.guidance)
            .fontWeight(model.selection.excess > 0 ? .bold : .regular)
            .foregroundStyle(model.selection.excess > 0 ? Color.red : Color.primary)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .failed(let reason):
            ContentUnavailableView("フォルダを開けませんでした", systemImage: "exclamationmark.triangle",
                                   description: Text(reason + "\n" + L10n.string("「フォルダを変更…」から選び直してください。")))
        case .ready where model.selection.items.isEmpty:
            ContentUnavailableView("追加できる画像がありません", systemImage: "photo.on.rectangle",
                                   description: Text("このフォルダの直下にJPEG・HEIC・PNGの画像はありません。\n「フォルダを変更…」から選び直してください。"))
        default:
            PhotoGrid(model: model)
                .overlay { if model.phase == .loading { ProgressView("フォルダを読み込み中…") } }
        }
    }
}
