import PhotoSheetCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: SheetModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("写真を選ぶ…") { model.choosePhotos() }
                    .disabled(!model.canAdd)
                    .help("フォルダの写真をサムネイルで見比べて選びます")
                Button("ファイルを追加…") { model.chooseFiles() }
                    .disabled(!model.canAdd)
                    .help("画像ファイルを直接指定して追加します")
                Spacer()
                Button("PDF保存…") { model.savePDF() }
                    .disabled(!model.canOutput)
                Button("プリント…") { model.printSheet() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canOutput)
            }
            .padding([.horizontal, .top], 10)
            HStack(spacing: 10) {
                Picker("レイアウト", selection: Binding(get: { model.preset.id }, set: { model.selectLayout($0) })) {
                    ForEach(SheetPreset.all) { Text($0.name).tag($0.id) }
                }
                .fixedSize()
                .disabled(!model.canAdd)
                .help("A4縦1ページに並べる枚数を選びます")
                Text(L10n.string("写真1枠 \(model.preset.slotSizeLabel)"))
                    .monospacedDigit()
                    .lineLimit(1)
                    .help("枠の幅 × 高さです。「写真全体を表示」では、縦横比を保って枠内に収めるため、写真は枠より小さくなることがあります")
                Spacer()
                Picker("表示方法", selection: $model.mode) {
                    ForEach(FitMode.allCases) { Text($0.label).tag($0) }
                }
                .fixedSize()
                .help("「枠いっぱい」では、写真の中央を残して、はみ出す部分を切り抜きます")
            }
            .padding(10)
            Divider()
            SheetPreview(model: model)
            Divider()
            HStack(spacing: 10) {
                Text(L10n.string("\(model.photos.count) / \(model.preset.capacity) 枚"))
                    .monospacedDigit()
                if model.isLoading {
                    ProgressView().controlSize(.small)
                    Text("読み込み中…")
                } else {
                    Text(hint).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("選択を削除") { model.removeSelected() }
                    .disabled(model.selectedIndex == nil || !model.canAdd)
                Button("全消去") { model.clear() }
                    .disabled(model.photos.isEmpty || !model.canAdd)
            }
            .padding(10)
        }
        .frame(minWidth: 700, minHeight: 560)
    }

    private var hint: String {
        model.photos.isEmpty ? L10n.string("写真をここへドロップできます") : L10n.string("ドラッグで入れ替え")
    }
}

struct SheetPreview: NSViewRepresentable {
    @ObservedObject var model: SheetModel

    func makeNSView(context: Context) -> SheetPreviewView { SheetPreviewView(model: model) }
    func updateNSView(_ view: SheetPreviewView, context: Context) { view.needsDisplay = true }
}
