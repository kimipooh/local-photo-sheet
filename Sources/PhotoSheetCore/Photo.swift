import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 読み込んだ写真。元ファイルは読むだけで、以後は読み込んだデータを使う。
/// （追加後に元ファイルが移動・変更されても、プレビューと出力が食い違わない）
public final class Photo: Identifiable, @unchecked Sendable {
    public let id = UUID()
    public let name: String
    /// 追加時点の元ファイルの場所。同じファイルが配置済みかどうかの判定だけに使う。
    public let fileKey: String
    public let orientation: CGImagePropertyOrientation
    public let pixelSize: CGSize
    /// 画面表示専用の縮小画像。出力には使わない。
    public let preview: SheetImage
    private let data: Data

    public static let supportedTypes: [UTType] = [.jpeg, .heic, .png]
    private static let previewMaxPixel = 1400

    public init?(url: URL) {
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              Self.supportedTypes.contains(where: { type.conforms(to: $0) }),
              CGImageSourceGetStatus(source) == .statusComplete
        else { return nil }

        let index = CGImageSourceGetPrimaryImageIndex(source)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: false,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.previewMaxPixel,
        ]
        guard CGImageSourceGetStatusAtIndex(source, index) == .statusComplete,
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int
        else { return nil }

        let raw = (props[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        self.name = url.lastPathComponent
        self.fileKey = Self.fileKey(url)
        self.data = data
        self.orientation = CGImagePropertyOrientation(rawValue: raw) ?? .up
        self.pixelSize = orientation.displaySize(width: width, height: height)
        self.preview = SheetImage(image: thumbnail, orientation: orientation)
    }

    /// シンボリックリンクを解決したパス。別の経路で開いた同じファイルも一致させる。
    public static func fileKey(_ url: URL) -> String { url.resolvingSymlinksInPath().path }

    /// 出力用の元解像度の画像。呼び出しごとに展開し、保持しない。
    public func fullImage() -> SheetImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), options)
            .map { SheetImage(image: $0, orientation: orientation) }
    }
}

public struct LoadResult: Sendable {
    public var photos: [Photo] = []
    public var failedNames: [String] = []
}

public enum PhotoLoader {
    /// ファイル名の自然順（2.jpg < 10.jpg）に並べて読み込む。
    public static func load(_ urls: [URL]) -> LoadResult {
        var result = LoadResult()
        for url in naturalSorted(urls) {
            autoreleasepool {
                if let photo = Photo(url: url) {
                    result.photos.append(photo)
                } else {
                    result.failedNames.append(url.lastPathComponent)
                }
            }
        }
        return result
    }

    public static func naturalSorted(_ urls: [URL]) -> [URL] {
        urls.sorted {
            let order = $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
    }
}
