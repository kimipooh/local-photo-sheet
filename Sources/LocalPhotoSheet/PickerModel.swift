import AppKit
import PhotoSheetCore

/// 選択画面の状態。確定するまで用紙には触れない。
@MainActor
final class PickerModel: ObservableObject {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    static let thumbnailSizes: ClosedRange<Double> = 120...480

    @Published private(set) var folder: URL
    @Published private(set) var phase = Phase.loading
    @Published private(set) var selection: PhotoSelection
    @Published private(set) var isAdding = false
    @Published var thumbnailSize = 200.0

    /// 一覧を読み直すたびに変わる番号。古い一覧からの操作と結果を捨てるために使う。
    private(set) var listingID = 0
    private(set) var thumbnails = ThumbnailStore()

    private let capacity: Int
    private let placedKeys: [String]
    private let onFinish: ([Photo]?) -> Void
    private var listingRequest = 0
    private var isFinished = false

    /// onFinishには、確定時は読み込んだ写真、取り消し時はnilを渡す。
    init(folder: URL, capacity: Int, placedKeys: [String], onFinish: @escaping ([Photo]?) -> Void) {
        self.folder = folder
        self.capacity = capacity
        self.placedKeys = placedKeys
        self.onFinish = onFinish
        selection = PhotoSelection(items: [], capacity: capacity, placedKeys: placedKeys)
        load(folder)
    }

    var isInteractive: Bool { phase == .ready && !isAdding }
    var canAdd: Bool { isInteractive && selection.canAdd }

    // MARK: フォルダ

    static func askFolder(message: String, startingAt folder: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.directoryURL = folder
        panel.message = message
        panel.prompt = L10n.string("このフォルダを開く")
        return panel.runModal() == .OK ? panel.url : nil
    }

    func changeFolder() {
        guard !isAdding else { return }
        let count = selection.selected.count
        let message = count > 0
            ? L10n.string("フォルダを開くと、まだ追加していない\(count)枚の選択は解除されます")
            : L10n.string("写真の入ったフォルダを選んでください")
        if let url = Self.askFolder(message: message, startingAt: folder) { load(url) }
    }

    func load(_ newFolder: URL) {
        listingRequest += 1
        let request = listingRequest
        let previous = phase
        phase = .loading
        let (capacity, placedKeys) = (capacity, placedKeys)
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result {
                    PhotoSelection(items: try PhotoFolder.photos(in: newFolder),
                                   capacity: capacity, placedKeys: placedKeys)
                }
            }.value
            guard request == listingRequest, !isFinished else { return }
            switch result {
            case .success(let listing):
                folder = newFolder
                thumbnails = ThumbnailStore()
                listingID += 1
                selection = listing
                phase = .ready
            case .failure(let error):
                // 開けなかったときは、直前の一覧と選択をそのまま残す。
                if listingID > 0 {
                    phase = previous == .loading ? .ready : previous
                    alert(L10n.string("フォルダを開けませんでした"),
                          L10n.string("「\(newFolder.lastPathComponent)」を読み込めません。元のフォルダと選択はそのままです。")
                            + "\n\n" + error.localizedDescription)
                } else {
                    folder = newFolder
                    phase = .failed(error.localizedDescription)
                }
            }
        }
    }

    // MARK: 選択

    func click(_ index: Int, extending: Bool) {
        guard isInteractive else { return }
        if extending { selection.extend(to: index) } else { selection.toggle(index) }
    }

    func selectAll() {
        guard isInteractive else { return }
        selection.selectAll()
    }

    func clearSelection() {
        guard isInteractive else { return }
        selection.clear()
    }

    func markUnreadable(_ index: Int, listingID: Int) {
        guard listingID == self.listingID, !selection.unreadable.contains(index) else { return }
        selection.markUnreadable(index)
    }

    // MARK: 確定・取り消し

    func confirm() {
        guard canAdd else { return }
        isAdding = true
        let urls = selection.selectedURLs
        Task {
            let result = await Task.detached(priority: .userInitiated) { PhotoLoader.load(urls) }.value
            guard !isFinished else { return }
            isAdding = false
            guard result.failedNames.isEmpty else {
                for index in selection.items.indices
                where result.failedNames.contains(selection.items[index].lastPathComponent) {
                    selection.markUnreadable(index)
                }
                alert(L10n.string("読み込めない画像があります"),
                      L10n.string("まだ1枚も追加していません。次の画像だけ選択を解除しました。残りの選択を確かめて、もう一度追加してください。")
                        + "\n\n" + result.failedNames.map { L10n.string("・\($0)") }.joined(separator: "\n"))
                return
            }
            finish(result.photos)
        }
    }

    func cancel() { finish(nil) }

    private func finish(_ photos: [Photo]?) {
        guard !isFinished else { return }
        isFinished = true
        onFinish(photos)
    }

    private func alert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
