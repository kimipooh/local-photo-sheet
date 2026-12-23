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
                Picker("表示方法", selection: $model.mode) {
                    ForEach(FitMode.allCases) { Text($0.label).tag($0) }
                }
                .fixedSize()
                Spacer()
                Button("PDF保存…") { model.savePDF() }
                    .disabled(!model.canOutput)
                Button("プリント…") { model.printSheet() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canOutput)
            }
            .padding(10)
            Divider()
            SheetPreview(model: model)
            Divider()
            HStack(spacing: 10) {
                Text("\(model.photos.count) / \(model.preset.capacity) 枚")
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
        model.photos.isEmpty ? "写真をここへドロップできます" : "ドラッグで入れ替え"
    }
}

struct SheetPreview: NSViewRepresentable {
    @ObservedObject var model: SheetModel

    func makeNSView(context: Context) -> SheetPreviewView { SheetPreviewView(model: model) }
    func updateNSView(_ view: SheetPreviewView, context: Context) { view.needsDisplay = true }
}
