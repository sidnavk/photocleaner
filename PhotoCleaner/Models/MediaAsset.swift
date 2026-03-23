import Photos
import UIKit

/// Wrapper around PHAsset with computed metadata used throughout the app.
struct MediaAsset: Identifiable, Hashable {
    let id: String
    let phAsset: PHAsset
    let fileSize: Int64          // bytes, 0 if unknown
    let blurScore: Float         // 0 (blurry) – 1 (sharp); -1 = not computed
    let isScreenshot: Bool

    init(phAsset: PHAsset, fileSize: Int64 = 0, blurScore: Float = -1, isScreenshot: Bool = false) {
        self.id = phAsset.localIdentifier
        self.phAsset = phAsset
        self.fileSize = fileSize
        self.blurScore = blurScore
        self.isScreenshot = isScreenshot
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var mediaType: PHAssetMediaType { phAsset.mediaType }
    var creationDate: Date? { phAsset.creationDate }
    var pixelWidth: Int { phAsset.pixelWidth }
    var pixelHeight: Int { phAsset.pixelHeight }

    static func == (lhs: MediaAsset, rhs: MediaAsset) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
