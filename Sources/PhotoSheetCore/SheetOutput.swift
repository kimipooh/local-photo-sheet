import AppKit

/// 出力時点の内容。PDFと印刷はどちらもこれを同じ描画処理で出す。
public struct SheetDocument {
    public let preset: SheetPreset
    public let mode: FitMode
    public let photos: [Photo]

    public init(preset: SheetPreset, mode: FitMode, photos: [Photo]) {
        self.preset = preset
        self.mode = mode
        self.photos = photos
    }

    public func draw(in context: CGContext) {
        SheetRenderer.draw(in: context, preset: preset, mode: mode, count: photos.count) {
            photos[$0].fullImage()
        }
    }

    /// 元解像度で展開できない写真の名前。
    public func undecodableNames() -> [String] {
        photos.filter { $0.fullImage() == nil }.map(\.name)
    }
}

public enum SheetOutputError: LocalizedError {
    case undecodable([String])
    case pdfCreationFailed

    public var errorDescription: String? {
        switch self {
        case .undecodable(let names):
            return L10n.string("次の写真を元の解像度で読み込めませんでした。") + "\n" + names.joined(separator: "\n")
        case .pdfCreationFailed:
            return L10n.string("PDFを作成できませんでした。")
        }
    }
}

public enum PDFExporter {
    public static func data(for document: SheetDocument) throws -> Data {
        let failed = document.undecodableNames()
        guard failed.isEmpty else { throw SheetOutputError.undecodable(failed) }
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: document.preset.paperSize)
        let info = [kCGPDFContextCreator: "Local Photo Sheet"] as CFDictionary
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, info)
        else { throw SheetOutputError.pdfCreationFailed }
        context.beginPDFPage(nil)
        document.draw(in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    public static func write(_ document: SheetDocument, to url: URL) throws {
        try data(for: document).write(to: url, options: .atomic)
    }
}
