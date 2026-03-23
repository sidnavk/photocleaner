import Combine
import Photos
import UIKit

/// Coordinates all detectors, produces a unified scan result, and reports progress.
@MainActor
final class ScanOrchestrator: ObservableObject {

    // MARK: - State

    enum ScanPhase: String {
        case idle        = "Ready to scan"
        case fetching    = "Loading photo library…"
        case duplicates  = "Finding duplicates…"
        case blurry      = "Detecting blurry photos…"
        case screenshots = "Identifying screenshots…"
        case large       = "Finding large files…"
        case done        = "Scan complete"
    }

    @Published var phase: ScanPhase = .idle
    @Published var progress: Double = 0          // 0 – 1
    @Published var totalAssets: Int = 0

    // Results
    @Published var duplicateGroups: [DuplicateGroup] = []
    @Published var screenshots: [MediaAsset]     = []
    @Published var blurryPhotos: [MediaAsset]    = []
    @Published var largeFiles: [MediaAsset]      = []

    @Published var error: AppError?
    @Published var hasResults = false

    /// Throttled progress update — only updates if value changed by ≥1%
    private var lastReportedProgress: Double = -1
    private func updateProgress(_ value: Double) {
        guard abs(value - lastReportedProgress) >= 0.01 || value >= 1.0 else { return }
        lastReportedProgress = value
        self.progress = value
    }

    // MARK: - Services

    private let libraryService     = PhotoLibraryService()
    private let blurDetector       = BlurDetector()
    private let screenshotDetector = ScreenshotDetector()
    private lazy var duplicateDetector = DuplicateDetector(libraryService: libraryService)
    private lazy var largeScanner      = LargeMediaScanner(libraryService: libraryService)

    // MARK: - Scan

    /// Returns available year/month groups for the period picker.
    func fetchAvailablePeriods() async -> [YearGroup] {
        await libraryService.fetchAvailablePeriods()
    }

    /// Scan a specific set of months. Pass `includeNear: true` to also find similar photos.
    func startScan(filteringTo periods: Set<YearMonth>, includeNearDuplicates: Bool = false) async {
        resetResults()

        do {
            // 1. Fetch and filter assets (5 %)
            phase = .fetching
            let allAssets = try await libraryService.fetchAllAssets()
            totalAssets = allAssets.count

            let cal = Calendar.current
            let assets = allAssets.filter { asset in
                guard let date = asset.creationDate else { return false }
                let c = cal.dateComponents([.year, .month], from: date)
                guard let y = c.year, let m = c.month else { return false }
                return periods.contains(YearMonth(year: y, month: m))
            }
            progress = 0.05

            // 2. Screenshots — metadata only, fast (5 → 10 %)
            phase = .screenshots
            screenshots = findScreenshots(in: assets)
            progress = 0.10

            // 3. Duplicates (10 → 55 %)
            phase = .duplicates
            duplicateGroups = await duplicateDetector.findDuplicates(in: assets, includeNear: includeNearDuplicates) { [weak self] p, _ in
                Task { @MainActor [weak self] in
                    self?.updateProgress(0.10 + p * 0.45)
                }
            }
            // Show results immediately — yield so SwiftUI renders before blur scan starts
            hasResults = true
            await Task.yield()

            // 4. Blurry photos (55 → 85 %)
            phase = .blurry
            blurryPhotos = await findBlurryPhotos(in: assets.filter { $0.mediaType == .image }) { [weak self] p in
                Task { @MainActor [weak self] in
                    self?.updateProgress(0.55 + p * 0.30)
                }
            }

            // 5. Large files (85 → 100 %)
            phase = .large
            largeFiles = await largeScanner.findLargeFiles(in: assets) { [weak self] p, _ in
                Task { @MainActor [weak self] in
                    self?.updateProgress(0.85 + p * 0.15)
                }
            }

            progress = 1.0
            phase = .done

        } catch {
            self.error = .scanFailed(error.localizedDescription)
        }
    }

    // MARK: - Delete

    /// Deletes the given assets from the photo library (user must have already confirmed).
    func delete(assets: [MediaAsset]) async throws {
        let identifiers = assets.map { $0.phAsset.localIdentifier }
        let toDelete = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(toDelete)
            }
        } catch {
            throw AppError.deleteFailed(error.localizedDescription)
        }

        // Remove deleted assets from results
        let deletedIDs = Set(identifiers)
        removeDeleted(ids: deletedIDs)
    }

    // MARK: - Private helpers

    private func findScreenshots(in assets: [PHAsset]) -> [MediaAsset] {
        assets
            .filter { screenshotDetector.isScreenshot($0) }
            .map { MediaAsset(phAsset: $0, isScreenshot: true) }
    }

    private func findBlurryPhotos(
        in assets: [PHAsset],
        progress: @escaping (Double) -> Void
    ) async -> [MediaAsset] {
        // Run the CPU-heavy Core Image work off the main actor
        let detector = blurDetector
        let service = libraryService

        return await Task.detached(priority: .userInitiated) {
            var results: [MediaAsset] = []
            let total = Double(assets.count)

            for (idx, asset) in assets.enumerated() {
                if let img = await service.blurAnalysisImage(for: asset) {
                    let score = detector.sharpnessScore(for: img)
                    if score < detector.threshold {
                        results.append(MediaAsset(phAsset: asset, blurScore: score))
                    }
                }
                if idx % 20 == 0 {
                    progress(Double(idx) / total)
                }
            }
            return results
        }.value
    }

    private func resetResults() {
        duplicateGroups = []
        screenshots     = []
        blurryPhotos    = []
        largeFiles      = []
        error           = nil
        hasResults      = false
        progress        = 0
        lastReportedProgress = -1
        phase           = .idle
    }

    private func removeDeleted(ids: Set<String>) {
        duplicateGroups = duplicateGroups.compactMap { group in
            let remaining = group.assets.filter { !ids.contains($0.id) }
            guard remaining.count > 1 else { return nil }
            var g = group
            g.assets = remaining
            return g
        }
        screenshots  = screenshots.filter  { !ids.contains($0.id) }
        blurryPhotos = blurryPhotos.filter { !ids.contains($0.id) }
        largeFiles   = largeFiles.filter   { !ids.contains($0.id) }
    }
}
