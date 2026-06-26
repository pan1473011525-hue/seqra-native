import Foundation
import AppKit

struct CanvasAssetService {
    let assetDirectoryURL: URL

    init(assetDirectoryURL: URL = AppBrand.supportDirectoryURL.appendingPathComponent("canvas-assets", isDirectory: true)) {
        self.assetDirectoryURL = assetDirectoryURL
    }

    func copyImage(from sourceURL: URL) throws -> String {
        try FileManager.default.createDirectory(at: assetDirectoryURL, withIntermediateDirectories: true)

        let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension.lowercased()
        let destinationURL = assetDirectoryURL.appendingPathComponent("\(UUID().uuidString).\(ext)")
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        return destinationURL.path
    }

    func fittedSize(for imagePath: String, maxSize: CGSize = CGSize(width: 360, height: 260)) -> CGSize {
        guard let image = NSImage(contentsOfFile: imagePath), image.size.width > 0, image.size.height > 0 else {
            return CGSize(width: 280, height: 180)
        }

        let scale = min(maxSize.width / image.size.width, maxSize.height / image.size.height, 1)
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }
}
