import Photos
import UIKit
import CryptoKit

/// Fetches assets from the user's photo library and resolves metadata.
final class PhotoLibraryService {

    // MARK: - Fetch

    /// Returns all photo + video assets, sorted oldest-first.
    func fetchAllAssets() async throws -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.includeAssetSourceTypes = [.typeUserLibrary, .typeCloudShared, .typeiTunesSynced]

        let result = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }

    // MARK: - File size

    /// Resolves the on-disk byte size of a PHAsset via its primary resource.
    /// Uses `fileSize` from resource values when available (no I/O).
    /// Falls back to streaming data only when the value isn't pre-populated.
    func fileSize(for asset: PHAsset) async -> Int64 {
        let resources = PHAssetResource.assetResources(for: asset)
        let primary = resources.first(where: { $0.type == .photo || $0.type == .video })
                    ?? resources.first
        guard let resource = primary else { return 0 }

        // Try the fast path: fileSize is available in-memory for most resources.
        // Using value(forKey:) on a background queue avoids main-thread metadata prefetches.
        let quickSize: Int64? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let size = resource.value(forKey: "fileSize") as? Int64
                continuation.resume(returning: size)
            }
        }
        if let size = quickSize, size > 0 {
            return size
        }

        // Fallback: stream data and accumulate byte count
        return await withCheckedContinuation { continuation in
            var totalBytes: Int64 = 0
            let opts = PHAssetResourceRequestOptions()
            opts.isNetworkAccessAllowed = false
            PHAssetResourceManager.default().requestData(for: resource, options: opts) { data in
                totalBytes += Int64(data.count)
            } completionHandler: { _ in
                continuation.resume(returning: totalBytes)
            }
        }
    }

    // MARK: - Available periods

    /// Returns years/months that have at least one photo or video, sorted newest-first.
    /// Pure metadata enumeration — no image data is loaded.
    func fetchAvailablePeriods() async -> [YearGroup] {
        let options = PHFetchOptions()
        let result = PHAsset.fetchAssets(with: options)

        var counts: [Int: [Int: Int]] = [:]   // year → month → count
        result.enumerateObjects { asset, _, _ in
            guard let date = asset.creationDate else { return }
            let c = Calendar.current.dateComponents([.year, .month], from: date)
            guard let y = c.year, let m = c.month else { return }
            counts[y, default: [:]][m, default: 0] += 1
        }

        return counts.map { year, monthCounts in
            YearGroup(year: year, monthCounts: monthCounts)
        }.sorted { $0.year > $1.year }
    }

    // MARK: - Thumbnail

    /// Loads a square thumbnail for display or analysis.
    func thumbnail(for asset: PHAsset, size: CGSize = CGSize(width: 300, height: 300)) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .fastFormat
            opts.resizeMode = .fast
            opts.isSynchronous = false
            opts.isNetworkAccessAllowed = false

            // PHImageManager may call the handler twice (degraded + full).
            // Guard to avoid resuming the continuation more than once.
            var resumed = false
            let lock = NSLock()

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: size,
                contentMode: .aspectFill,
                options: opts
            ) { image, info in
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume {
                    continuation.resume(returning: image)
                }
            }
        }
    }

    /// Loads a downscaled image suitable for Vision / Core Image analysis.
    /// 299×299 is the sweet-spot for Vision feature-print models — 65 % fewer
    /// pixels than 512×512 with no meaningful accuracy loss.
    func analysisImage(for asset: PHAsset) async -> UIImage? {
        await thumbnail(for: asset, size: CGSize(width: 299, height: 299))
    }

    /// Loads a higher-quality image for blur detection.
    /// Uses 512×512 with `.highQualityFormat` delivery and `.exact` resize
    /// so the Laplacian filter sees real edge detail instead of resize artifacts.
    func blurAnalysisImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat   // single callback, no degraded
            opts.resizeMode = .exact
            opts.isSynchronous = false
            opts.isNetworkAccessAllowed = false

            var resumed = false
            let lock = NSLock()

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 512, height: 512),
                contentMode: .aspectFill,
                options: opts
            ) { image, _ in
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume {
                    continuation.resume(returning: image)
                }
            }
        }
    }


    // MARK: - MD5 hash

    /// Returns MD5 hex digest of the asset's original resource data (for exact-duplicate detection).
    func md5Hash(for asset: PHAsset) async -> String? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .photo || $0.type == .video }) else {
            return nil
        }

        var hasher = Insecure.MD5()
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = false

        return await withCheckedContinuation { continuation in
            PHAssetResourceManager.default().requestData(for: resource, options: opts) { chunk in
                hasher.update(data: chunk)
            } completionHandler: { error in
                guard error == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                let digest = hasher.finalize()
                let hex = digest.map { String(format: "%02x", $0) }.joined()
                continuation.resume(returning: hex)
            }
        }
    }
}
