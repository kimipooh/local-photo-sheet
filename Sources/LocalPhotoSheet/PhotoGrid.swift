import AppKit
import PhotoSheetCore
import SwiftUI

/// サムネイルの一覧。選択はPickerModelが持ち、画面外に出たセルの再利用に影響されない。
struct PhotoGrid: NSViewRepresentable {
    @ObservedObject var model: PickerModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        layout.sectionInset = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        layout.itemSize = PhotoCell.size(for: model.thumbnailSize)

        let collection = PhotoCollectionView()
        collection.model = model
        collection.collectionViewLayout = layout
        collection.isSelectable = false
        collection.register(PhotoItem.self, forItemWithIdentifier: PhotoItem.identifier)
        collection.dataSource = context.coordinator
        collection.delegate = context.coordinator
        collection.setAccessibilityLabel(L10n.string("写真の一覧"))

        let scroll = NSScrollView()
        scroll.documentView = collection
        scroll.hasVerticalScroller = true
        context.coordinator.collection = collection
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) { context.coordinator.update() }

    @MainActor
    final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        private let model: PickerModel
        weak var collection: NSCollectionView?
        private var shownListing = -1
        private var shownSize = 0.0
        private var resizeAnchor: (item: Int, origin: CGFloat)?

        init(model: PickerModel) { self.model = model }

        func update() {
            guard let collection else { return }
            if shownListing != model.listingID {
                shownListing = model.listingID
                shownSize = model.thumbnailSize
                resizeAnchor = nil
                (collection.collectionViewLayout as? NSCollectionViewFlowLayout)?.itemSize =
                    PhotoCell.size(for: model.thumbnailSize)
                collection.reloadData()
                collection.scroll(.zero)
                return
            }
            if shownSize != model.thumbnailSize {
                shownSize = model.thumbnailSize
                resize(collection)
            }
            for item in collection.visibleItems() {
                if let path = collection.indexPath(for: item) { configure(item, path.item) }
            }
        }

        /// 大きさを変えても、左上に見えていた写真が見え続けるようにする。
        private func resize(_ collection: NSCollectionView) {
            guard let layout = collection.collectionViewLayout as? NSCollectionViewFlowLayout else { return }
            let visible = collection.visibleRect
            var anchor = 0
            if let last = resizeAnchor, last.origin == visible.minY {
                anchor = last.item
            } else if visible.minY > layout.sectionInset.top {
                anchor = layout.layoutAttributesForElements(in: visible)
                    .filter { $0.frame.midY > visible.minY }
                    .compactMap { $0.indexPath?.item }.min() ?? 0
            }
            layout.itemSize = PhotoCell.size(for: model.thumbnailSize)
            layout.invalidateLayout()
            collection.layoutSubtreeIfNeeded()
            if anchor > 0 {
                collection.scrollToItems(at: [IndexPath(item: anchor, section: 0)], scrollPosition: .top)
                collection.layoutSubtreeIfNeeded()
            }
            resizeAnchor = (anchor, collection.visibleRect.minY)
        }

        private func configure(_ item: NSCollectionViewItem, _ index: Int) {
            (item.view as? PhotoCell)?.show(index, of: model)
        }

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
            model.selection.items.count
        }

        func collectionView(_ collectionView: NSCollectionView,
                            itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: PhotoItem.identifier, for: indexPath)
            configure(item, indexPath.item)
            return item
        }

        func collectionView(_ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem,
                            forRepresentedObjectAt indexPath: IndexPath) {
            (item.view as? PhotoCell)?.cancelRequest()
        }
    }
}

final class PhotoCollectionView: NSCollectionView {
    weak var model: PickerModel?
    override func selectAll(_ sender: Any?) { model?.selectAll() }
}

final class PhotoItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("photo")
    override func loadView() { view = PhotoCell() }

    override func prepareForReuse() {
        super.prepareForReuse()
        (view as? PhotoCell)?.reset()
    }
}

/// 1枚分のサムネイル、ファイル名、選択状態。
final class PhotoCell: NSView {
    private static let padding: CGFloat = 8
    private static let nameHeight: CGFloat = 20

    static func size(for thumbnail: Double) -> NSSize {
        NSSize(width: thumbnail + padding * 2, height: thumbnail + padding * 2 + nameHeight)
    }

    private let imageView = NSImageView()
    private let nameField = NSTextField(labelWithString: "")
    private let badge = NSTextField(labelWithString: "")
    private weak var model: PickerModel?
    private(set) var index = -1
    private(set) var url: URL?
    private var listingID = -1
    private var request: Operation?
    private var requestedPixels: CGFloat = 0
    private var isChosen = false

    /// 表示中の縮小画像の元ファイル。別の写真の画像が出ていないことの確認に使う。
    private(set) var imageURL: URL?

    override init(frame: NSRect) {
        super.init(frame: frame)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.unregisterDraggedTypes()
        nameField.alignment = .center
        nameField.lineBreakMode = .byTruncatingMiddle
        nameField.font = .systemFont(ofSize: 12)
        badge.font = .boldSystemFont(ofSize: 13)
        badge.alignment = .center
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 5
        for view in [imageView, nameField, badge] {
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // クリックは画像や文字の上でもセル全体で受ける。
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func layout() {
        super.layout()
        let p = Self.padding
        let side = bounds.width - p * 2
        imageView.frame = NSRect(x: p, y: p, width: side, height: side)
        nameField.frame = NSRect(x: p, y: p + side + 3, width: side, height: Self.nameHeight - 2)
        let size = badge.intrinsicContentSize
        badge.frame = NSRect(x: p + 4, y: p + 4, width: min(side - 8, size.width + 10), height: size.height + 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 8, yRadius: 8)
        if isChosen {
            NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 4
        } else {
            NSColor.separatorColor.setStroke()
        }
        path.stroke()
    }

    // MARK: 表示

    func show(_ newIndex: Int, of model: PickerModel) {
        guard model.selection.items.indices.contains(newIndex) else { return reset() }
        let newURL = model.selection.items[newIndex]
        if url != newURL || listingID != model.listingID { reset() }
        self.model = model
        index = newIndex
        url = newURL
        listingID = model.listingID

        let selection = model.selection
        let isPlaced = selection.placed.contains(newIndex)
        let isUnreadable = selection.unreadable.contains(newIndex)
        isChosen = selection.selected.contains(newIndex)
        nameField.stringValue = newURL.lastPathComponent
        toolTip = newURL.lastPathComponent
        imageView.alphaValue = isPlaced ? 0.4 : 1

        let state: String
        if isPlaced {
            state = L10n.string("配置済み")
        } else if isUnreadable {
            state = L10n.string("読み込めません")
        } else if isChosen {
            state = selection.slotNumber(for: newIndex).map { "✓ \($0)" } ?? "✓"
        } else {
            state = ""
        }
        badge.stringValue = state
        badge.isHidden = state.isEmpty
        badge.textColor = .white
        badge.layer?.backgroundColor = (isChosen ? NSColor.controlAccentColor : .darkGray).cgColor
        setAccessibilityLabel(isPlaced || isUnreadable
            ? L10n.string("\(newURL.lastPathComponent)、\(state)") : newURL.lastPathComponent)
        setAccessibilityValue(NSNumber(value: isChosen))
        setAccessibilityEnabled(model.isInteractive && selection.canSelect(newIndex))

        if isUnreadable { showUnreadable() } else { loadImage(from: model.thumbnails, side: model.thumbnailSize) }
        needsLayout = true
        needsDisplay = true
    }

    private func loadImage(from store: ThumbnailStore, side: Double) {
        guard let url else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let cached = store.cached(url, points: side, scale: scale)
        if let cached { setImage(cached.image, url) }
        if cached?.isExact == true { return cancelRequest() }
        let pixels = side * scale
        if request != nil, requestedPixels == pixels { return }
        cancelRequest()
        requestedPixels = pixels
        let listing = listingID
        request = store.request(url, points: side, scale: scale) { [weak self] result in
            // 待っている間にセルが別の写真へ使い回されていたら表示しない。
            guard let self, self.url == url, self.listingID == listing else { return }
            self.request = nil
            switch result {
            case .image(let image): self.setImage(image, url)
            case .unreadable: self.model?.markUnreadable(self.index, listingID: listing)
            }
        }
    }

    private func setImage(_ image: CGImage, _ url: URL) {
        imageView.image = NSImage(cgImage: image, size: .zero)
        imageURL = url
    }

    private func showUnreadable() {
        cancelRequest()
        imageURL = nil
        imageView.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        imageView.alphaValue = 0.4
    }

    func cancelRequest() {
        request?.cancel()
        request = nil
    }

    func reset() {
        cancelRequest()
        url = nil
        imageURL = nil
        index = -1
        listingID = -1
        isChosen = false
        imageView.image = nil
    }

    // MARK: 操作

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(enclosingScrollView?.documentView)
        model?.click(index, extending: event.modifierFlags.contains(.shift))
    }

    override func accessibilityPerformPress() -> Bool {
        guard let model, model.isInteractive, model.selection.canSelect(index) else { return false }
        model.click(index, extending: false)
        return true
    }
}
