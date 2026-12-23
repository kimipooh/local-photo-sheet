import AppKit
import PhotoSheetCore

@MainActor
final class SheetModel: ObservableObject {
    @Published private(set) var photos: [Photo] = []
    @Published var mode: FitMode = .fit
    @Published var selection: Photo.ID?
    @Published private(set) var isLoading = false
    /// 選択画面を開いている間は、用紙側の操作を止める。
    @Published private(set) var isPicking = false
    /// 用紙のウインドウと、その上に開いている選択画面。
    weak var window: NSWindow?
    private(set) weak var pickerWindow: PickerWindow?
    @Published private(set) var preset = SheetPreset.a4Portrait2x4

    var remaining: Int { preset.capacity - photos.count }
    var canAdd: Bool { !isLoading && !isPicking }
    var canOutput: Bool { !photos.isEmpty && canAdd }

    // MARK: レイアウト

    /// 写真は並び順の配列で持つため、枠数を変えるだけで左上から順に詰まる。
    /// 入りきらないときは何も変えずに案内する。
    func selectLayout(_ id: SheetPreset.ID) {
        guard canAdd, id != preset.id, let next = SheetPreset.all.first(where: { $0.id == id }) else { return }
        if let refusal = next.switchRefusal(photoCount: photos.count) {
            alert(L10n.string("レイアウトを変更できません"), refusal)
            // 選択欄の表示を、変更前のレイアウトへ戻す。
            objectWillChange.send()
            return
        }
        preset = next
    }

    // MARK: 追加・並べ替え・削除

    func choosePhotos() {
        guard canAdd else { return }
        guard remaining > 0 else { return alertFull() }
        guard let folder = PickerModel.askFolder(
            message: L10n.string("写真の入ったフォルダを選んでください（あと\(remaining)枚追加できます）"))
        else { return }
        openPicker(folder)
    }

    /// フォルダの写真を一覧する画面を開く。確定したときだけ、配置の末尾へまとめて追加する。
    func openPicker(_ folder: URL) {
        guard canAdd, let window else { return }
        let picker = PickerModel(folder: folder, capacity: preset.capacity,
                                 placedKeys: photos.map(\.fileKey)) { [weak self] added in
            guard let self else { return }
            self.isPicking = false
            self.pickerWindow?.close()
            self.window?.makeKeyAndOrderFront(nil)
            if let added, added.count <= self.remaining { self.photos += added }
        }
        let content = PickerWindow(model: picker)
        pickerWindow = content
        isPicking = true
        content.show(over: window)
    }

    func chooseFiles() {
        guard canAdd else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = Photo.supportedTypes
        panel.message = L10n.string("写真を選んでください（あと\(remaining)枚追加できます）")
        panel.prompt = L10n.string("追加")
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func add(_ urls: [URL]) {
        guard !urls.isEmpty, canAdd else { return }
        isLoading = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { PhotoLoader.load(urls) }.value
            isLoading = false
            accept(result)
        }
    }

    private func accept(_ result: LoadResult) {
        if !result.failedNames.isEmpty {
            alert(L10n.string("読み込めない画像があります"),
                  L10n.string("JPEG・HEIC・PNGの画像か、ファイルが壊れていないかを確認してください。")
                    + "\n\n" + Self.list(result.failedNames))
        }
        guard result.photos.count > remaining else {
            photos += result.photos
            return
        }
        guard remaining > 0 else {
            alertFull()
            return
        }
        let head = Array(result.photos.prefix(remaining))
        let answer = alert(
            L10n.string("追加できるのはあと\(remaining)枚です"),
            L10n.string("\(result.photos.count)枚が選ばれています。ファイル名順で先頭の\(remaining)枚だけを追加しますか？")
                + "\n\n" + Self.list(head.map(\.name)),
            buttons: [L10n.string("先頭の\(remaining)枚を追加"), L10n.string("追加しない")])
        if answer == .alertFirstButtonReturn { photos += head }
    }

    func swap(_ a: Int, _ b: Int) {
        guard a != b, photos.indices.contains(a), photos.indices.contains(b) else { return }
        photos.swapAt(a, b)
    }

    func moveToEnd(_ index: Int) {
        guard photos.indices.contains(index) else { return }
        photos.append(photos.remove(at: index))
    }

    func remove(at index: Int) {
        guard photos.indices.contains(index) else { return }
        if photos[index].id == selection { selection = nil }
        photos.remove(at: index)
    }

    var selectedIndex: Int? { photos.firstIndex { $0.id == selection } }

    func removeSelected() {
        if let index = selectedIndex { remove(at: index) }
    }

    func clear() {
        let answer = alert(L10n.string("すべての写真を消去しますか？"),
                           L10n.string("配置だけを消去します。元の画像ファイルは変更しません。"),
                           buttons: [L10n.string("全消去"), L10n.string("キャンセル")])
        guard answer == .alertFirstButtonReturn else { return }
        photos = []
        selection = nil
    }

    // MARK: 出力

    private var document: SheetDocument { SheetDocument(preset: preset, mode: mode, photos: photos) }

    func savePDF() {
        guard canOutput else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = L10n.string("写真シート.pdf")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try PDFExporter.write(document, to: url)
        } catch {
            alert(L10n.string("PDFを保存できませんでした"), error.localizedDescription)
        }
    }

    func printSheet() {
        guard canOutput else { return }
        let failed = document.undecodableNames()
        guard failed.isEmpty else {
            alert(L10n.string("プリントできませんでした"), SheetOutputError.undecodable(failed).localizedDescription)
            return
        }
        let operation = SheetPrinting.makeOperation(
            for: document, info: SheetPrinting.makePrintInfo(for: preset))
        operation.printPanel = SheetPrintPanel(preset: preset)
        operation.showsPrintPanel = true
        operation.run()
    }

    // MARK: 通知

    private func alertFull() {
        alert(L10n.string("これ以上追加できません"),
              L10n.string("1ページに入るのは\(preset.capacity)枚までです。追加できるのはあと0枚です。写真を削除してから追加してください。"))
    }

    @discardableResult
    private func alert(_ title: String, _ text: String, buttons: [String] = ["OK"]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal()
    }

    /// 長い一覧は画面に収まるよう件数で補う。
    private static func list(_ names: [String]) -> String {
        let limit = 15
        let head = names.prefix(limit).map { L10n.string("・\($0)") }.joined(separator: "\n")
        return names.count > limit ? head + "\n" + L10n.string("ほか\(names.count - limit)件") : head
    }
}
