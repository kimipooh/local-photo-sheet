import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct LocalPhotoSheetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = SheetModel()

    var body: some Scene {
        Window("Local Photo Sheet", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 720, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("写真を選ぶ…") { model.choosePhotos() }
                    .keyboardShortcut("o")
                    .disabled(!model.canAdd)
                Button("ファイルを追加…") { model.chooseFiles() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(!model.canAdd)
            }
            CommandGroup(replacing: .saveItem) {
                Button("PDF保存…") { model.savePDF() }
                    .keyboardShortcut("s")
                    .disabled(!model.canOutput)
            }
            CommandGroup(replacing: .printItem) {
                Button("プリント…") { model.printSheet() }
                    .keyboardShortcut("p")
                    .disabled(!model.canOutput)
            }
        }
    }
}
