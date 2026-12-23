import AppKit
import PhotoSheetCore

@MainActor
final class SheetModel: ObservableObject {
    @Published private(set) var photos: [Photo] = []
    @Published var mode: FitMode = .fit
    @Published var selection: Photo.ID?
    @Published private(set) var isLoading = false
    let preset = SheetPreset.a4Portrait2x4

    var remaining: Int { preset.capacity - photos.count }
    var canOutput: Bool { !photos.isEmpty && !isLoading }

    // MARK: 追加・並べ替え・削除

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = Photo.supportedTypes
        panel.message = "写真を選んでください（あと\(remaining)枚追加できます）"
        panel.prompt = "追加"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func add(_ urls: [URL]) {
        guard !urls.isEmpty, !isLoading else { return }
        isLoading = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { PhotoLoader.load(urls) }.value
            isLoading = false
            accept(result)
        }
    }

    private func accept(_ result: LoadResult) {
        if !result.failedNames.isEmpty {
            alert("読み込めない画像があります",
                  "JPEG・HEIC・PNGの画像か、ファイルが壊れていないかを確認してください。\n\n"
                    + Self.list(result.failedNames))
        }
        guard result.photos.count > remaining else {
            photos += result.photos
            return
        }
        guard remaining > 0 else {
            alert("これ以上追加できません",
                  "1ページに入るのは\(preset.capacity)枚までです。追加できるのはあと0枚です。写真を削除してから追加してください。")
            return
        }
        let head = Array(result.photos.prefix(remaining))
        let answer = alert(
            "追加できるのはあと\(remaining)枚です",
            "\(result.photos.count)枚が選ばれています。ファイル名順で先頭の\(remaining)枚だけを追加しますか？\n\n"
                + Self.list(head.map(\.name)),
            buttons: ["先頭の\(remaining)枚を追加", "追加しない"])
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
        let answer = alert("すべての写真を消去しますか？",
                           "配置だけを消去します。元の画像ファイルは変更しません。",
                           buttons: ["全消去", "キャンセル"])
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
        panel.nameFieldStringValue = "写真シート.pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try PDFExporter.write(document, to: url)
        } catch {
            alert("PDFを保存できませんでした", error.localizedDescription)
        }
    }

    func printSheet() {
        guard canOutput else { return }
        let failed = document.undecodableNames()
        guard failed.isEmpty else {
            alert("プリントできませんでした", SheetOutputError.undecodable(failed).localizedDescription)
            return
        }
        let operation = SheetPrinting.makeOperation(
            for: document, info: SheetPrinting.makePrintInfo(for: preset))
        operation.printPanel = SheetPrintPanel(preset: preset)
        operation.showsPrintPanel = true
        operation.run()
    }

    // MARK: 通知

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
        let head = names.prefix(limit).map { "・" + $0 }.joined(separator: "\n")
        return names.count > limit ? head + "\nほか\(names.count - limit)件" : head
    }
}
