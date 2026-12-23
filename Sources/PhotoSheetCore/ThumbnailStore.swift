import CoreGraphics
import Foundation
import ImageIO

/// 選択画面専用の縮小画像。フォルダごとに1つ作り、出力には使わない。
public final class ThumbnailStore: @unchecked Sendable {
    public enum Result {
        case image(CGImage)
        case unreadable
    }

    /// 縮小画像の長辺。表示サイズの細かな変化ごとに作り直さないよう段階にする。
    static let sizes = [256, 512, 1024]

    private let queue = OperationQueue()
    private let cache = NSCache<NSString, CGImage>()

    public init() {
        queue.maxConcurrentOperationCount = max(2, ProcessInfo.processInfo.activeProcessorCount / 2)
        queue.qualityOfService = .userInitiated
        cache.totalCostLimit = 300 * 1024 * 1024
    }

    deinit { queue.cancelAllOperations() }

    static func pixelSize(for points: CGFloat, scale: CGFloat) -> Int {
        sizes.first { CGFloat($0) >= points * scale } ?? sizes.last!
    }

    private func key(_ url: URL, _ size: Int) -> NSString { "\(size):\(url.path)" as NSString }

    /// 生成済みの縮小画像。必要な大きさがなければ、別の大きさを仮表示用に返す。
    public func cached(_ url: URL, points: CGFloat, scale: CGFloat) -> (image: CGImage, isExact: Bool)? {
        let size = Self.pixelSize(for: points, scale: scale)
        if let image = cache.object(forKey: key(url, size)) { return (image, true) }
        return Self.sizes.reversed().lazy.compactMap { self.cache.object(forKey: self.key(url, $0)) }
            .first.map { ($0, false) }
    }

    /// 非同期に生成し、メインキューで結果を返す。取り消した要求の結果は返さない。
    public func request(_ url: URL, points: CGFloat, scale: CGFloat,
                        completion: @escaping (Result) -> Void) -> Operation {
        let size = Self.pixelSize(for: points, scale: scale)
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak operation] in
            guard let operation, !operation.isCancelled else { return }
            let image = autoreleasepool { Self.makeThumbnail(url, maxPixel: size) }
            if let self, let image {
                self.cache.setObject(image, forKey: self.key(url, size), cost: image.bytesPerRow * image.height)
            }
            DispatchQueue.main.async {
                guard !operation.isCancelled else { return }
                completion(image.map(Result.image) ?? .unreadable)
            }
        }
        queue.addOperation(operation)
        return operation
    }

    /// 向きを反映して正立させた縮小画像。元画像を全画素のまま保持しない。
    static func makeThumbnail(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary)
    }
}
