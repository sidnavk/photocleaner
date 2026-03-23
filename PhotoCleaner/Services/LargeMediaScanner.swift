import Photos

/// Finds photos and videos that exceed configurable file-size thresholds.
final class LargeMediaScanner {

    /// Threshold for photos (default 10 MB).
    let photoThreshold: Int64

    /// Threshold for videos (default 100 MB).
    let videoThreshold: Int64

    private let libraryService: PhotoLibraryService

    init(
        libraryService: PhotoLibraryService,
        photoThreshold: Int64 = 10 * 1_024 * 1_024,
        videoThreshold: Int64 = 100 * 1_024 * 1_024
    ) {
        self.libraryService = libraryService
        self.photoThreshold = photoThreshold
        self.videoThreshold = videoThreshold
    }

    typealias ProgressHandler = (Double, String) -> Void

    /// Returns assets whose file size exceeds the appropriate threshold.
    /// Uses batched parallelism to speed up file-size lookups.
    func findLargeFiles(in assets: [PHAsset], progress: ProgressHandler? = nil) async -> [MediaAsset] {
        var results: [MediaAsset] = []
        let total = Double(assets.count)
        let batchSize = 20
        var processed = 0.0

        for batch in assets.chunked(into: batchSize) {
            let batchResults: [MediaAsset] = await withTaskGroup(of: MediaAsset?.self) { group in
                for asset in batch {
                    group.addTask {
                        let size = await self.libraryService.fileSize(for: asset)
                        let threshold = asset.mediaType == .video ? self.videoThreshold : self.photoThreshold
                        guard size >= threshold else { return nil }
                        return MediaAsset(phAsset: asset, fileSize: size)
                    }
                }
                var collected: [MediaAsset] = []
                for await result in group {
                    if let r = result { collected.append(r) }
                }
                return collected
            }
            results.append(contentsOf: batchResults)
            processed += Double(batch.count)
            progress?(processed / max(total, 1), "Checking file sizes…")
        }

        // Sort largest first
        return results.sorted { $0.fileSize > $1.fileSize }
    }
}
