import Photos
import Vision
import UIKit

/// Detects exact duplicates (MD5 hash) and near-duplicates (Vision feature prints).
final class DuplicateDetector {

    private let libraryService: PhotoLibraryService
    private let printCache = FeaturePrintCache()

    // Near-duplicate similarity threshold (lower = stricter).
    // 0.10 is a good balance: catches burst shots & slight recompositions.
    private let nearDuplicateThreshold: Float = 0.10

    init(libraryService: PhotoLibraryService) {
        self.libraryService = libraryService
    }

    // MARK: - Public API

    typealias ProgressHandler = (Double, String) -> Void

    /// Finds duplicate groups among `assets`.
    /// - Parameter includeNear: when true also runs the Vision-based similar-photo
    ///   scan (slower). Default is false — exact duplicates only.
    func findDuplicates(
        in assets: [PHAsset],
        includeNear: Bool = false,
        progress: ProgressHandler? = nil
    ) async -> [DuplicateGroup] {
        guard !assets.isEmpty else { return [] }

        let photoAssets = assets.filter { $0.mediaType == .image }
        let videoAssets = assets.filter { $0.mediaType == .video }

        progress?(0, "Scanning for duplicates…")

        if !includeNear {
            // Exact only — hash both photos and videos
            let photoGroups = await findExactDuplicates(in: photoAssets) { p in
                progress?(p * 0.7, "Checking duplicate photos…")
            }
            let videoGroups = await findExactDuplicates(in: videoAssets) { p in
                progress?(0.7 + p * 0.3, "Checking duplicate videos…")
            }
            progress?(1.0, "Done")
            return photoGroups + videoGroups
        }

        // Step 1 – exact duplicates via MD5 for photos + videos (40 % of progress)
        let photoExact = await findExactDuplicates(in: photoAssets) { p in
            progress?(p * 0.30, "Checking duplicate photos…")
        }
        let videoExact = await findExactDuplicates(in: videoAssets) { p in
            progress?(0.30 + p * 0.10, "Checking duplicate videos…")
        }
        let exactGroups = photoExact + videoExact

        // Step 2 – near-duplicates via Vision feature prints (remaining 60 %)
        // Only for photos — Vision feature prints don't work for videos.
        // Exclude assets already captured in an exact-duplicate group.
        let exactIDs = Set(exactGroups.flatMap { $0.assets.map(\.id) })
        let remaining = photoAssets.filter { !exactIDs.contains($0.localIdentifier) }

        let nearGroups = await findNearDuplicates(in: remaining) { p in
            progress?(0.40 + p * 0.60, "Checking similar photos…")
        }

        progress?(1.0, "Done")
        return exactGroups + nearGroups
    }

    // MARK: - Exact Duplicates

    private func findExactDuplicates(
        in assets: [PHAsset],
        progress: (Double) -> Void
    ) async -> [DuplicateGroup] {

        // Phase 1: group by pixel dimensions — these are always prefetched on
        // PHAsset and need zero I/O. Only photos with the same dimensions can
        // be exact duplicates, so this cuts hashing to a small candidate set.
        var metaGroups: [String: [PHAsset]] = [:]
        for asset in assets {
            let key = "\(asset.pixelWidth)x\(asset.pixelHeight)"
            metaGroups[key, default: []].append(asset)
        }

        let candidateAssets = metaGroups.values.filter { $0.count > 1 }.flatMap { $0 }
        let total = Double(candidateAssets.count)
        guard total > 0 else { progress(1.0); return [] }

        // Hash in parallel batches of 20 via TaskGroup
        var hashMap: [String: [PHAsset]] = [:]
        let batchSize = 20
        var processed = 0.0

        for batch in candidateAssets.chunked(into: batchSize) {
            let results: [(PHAsset, String)] = await withTaskGroup(
                of: (PHAsset, String)?.self
            ) { group in
                for asset in batch {
                    group.addTask {
                        guard let hash = await self.libraryService.md5Hash(for: asset) else { return nil }
                        return (asset, hash)
                    }
                }
                var collected: [(PHAsset, String)] = []
                for await result in group {
                    if let r = result { collected.append(r) }
                }
                return collected
            }
            for (asset, hash) in results {
                hashMap[hash, default: []].append(asset)
            }
            processed += Double(batch.count)
            progress(processed / total)
        }

        return hashMap.values
            .filter { $0.count > 1 }
            .map { phAssets in
                let wrapped = phAssets.map { MediaAsset(phAsset: $0) }
                return DuplicateGroup(kind: .exact, assets: wrapped)
            }
    }

    // MARK: - Near Duplicates

    private func findNearDuplicates(
        in assets: [PHAsset],
        progress: (Double) -> Void
    ) async -> [DuplicateGroup] {

        guard !assets.isEmpty else { return [] }

        // Progress allocation:
        //   0.00 – 0.80  feature print generation (the real bottleneck)
        //   0.80 – 0.85  VP-Tree construction
        //   0.85 – 1.00  neighbour search + clustering

        // Generate feature prints in batches to bound memory usage
        var prints: [(PHAsset, VNFeaturePrintObservation)] = []
        let batchSize = 50
        let totalBatches = (assets.count + batchSize - 1) / batchSize

        for (batchIdx, batch) in assets.chunked(into: batchSize).enumerated() {
            await withTaskGroup(of: (PHAsset, VNFeaturePrintObservation)?.self) { group in
                for asset in batch {
                    group.addTask {
                        // Return cached print if the asset hasn't changed
                        if let cached = self.printCache.observation(
                            for: asset.localIdentifier,
                            modifiedAt: asset.modificationDate
                        ) {
                            return (asset, cached)
                        }
                        guard let image = await self.libraryService.analysisImage(for: asset),
                              let cgImage = image.cgImage,
                              let fp = Self.featurePrint(for: cgImage) else { return nil }
                        self.printCache.store(fp, for: asset.localIdentifier,
                                              modifiedAt: asset.modificationDate)
                        return (asset, fp)
                    }
                }
                for await result in group {
                    if let (asset, fp) = result {
                        prints.append((asset, fp))
                    }
                }
            }
            let batchProgress = Double(batchIdx + 1) / Double(totalBatches)
            progress(batchProgress * 0.80)
        }
        printCache.persist() // flush cache to disk after computing new prints

        progress(0.80)

        // --- VP-Tree range search: O(n log n) instead of O(n²) ---
        let tree = VPTree(points: prints, threshold: nearDuplicateThreshold)

        progress(0.85) // tree built

        let n = prints.count
        var parent = Array(0..<n)
        var rank = Array(repeating: 0, count: n)

        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let ra = find(a), rb = find(b)
            if ra == rb { return }
            if rank[ra] < rank[rb] { parent[ra] = rb }
            else if rank[ra] > rank[rb] { parent[rb] = ra }
            else { parent[rb] = ra; rank[ra] += 1 }
        }

        for i in 0..<n {
            let neighbours = tree.findNeighbours(of: i)
            for j in neighbours where j > i {
                union(i, j)
            }
            if i % 20 == 0 {
                progress(0.85 + 0.15 * Double(i) / Double(max(n, 1)))
            }
        }

        // Collect clusters with >1 member
        var clusters: [Int: [MediaAsset]] = [:]
        for (idx, (asset, _)) in prints.enumerated() {
            let root = find(idx)
            clusters[root, default: []].append(MediaAsset(phAsset: asset))
        }

        return clusters.values
            .filter { $0.count > 1 }
            .map { DuplicateGroup(kind: .near, assets: $0) }
    }

    // MARK: - Vision helper

    private static func featurePrint(for cgImage: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
        return request.results?.first as? VNFeaturePrintObservation
    }
}

// MARK: - Array chunking

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

// MARK: - Vantage-Point Tree

/// A VP-Tree built over Vision feature prints for efficient range queries.
///
/// Instead of O(n²) all-pairs comparisons, the VP-Tree partitions the metric
/// space recursively. Each node picks a "vantage point" and splits remaining
/// items into those closer vs farther than the median distance. Range queries
/// prune entire subtrees that can't contain matches, giving O(n log n) average.
private final class VPTree {

    typealias Point = (PHAsset, VNFeaturePrintObservation)

    private let points: [Point]
    private let threshold: Float
    private var root: Node?

    private final class Node {
        let index: Int          // index into `points`
        let median: Float       // median distance to vantage point
        var left: Node?         // items with dist ≤ median
        var right: Node?        // items with dist > median
        init(index: Int, median: Float) {
            self.index = index
            self.median = median
        }
    }

    init(points: [Point], threshold: Float) {
        self.points = points
        self.threshold = threshold
        var indices = Array(0..<points.count)
        self.root = build(&indices, 0, indices.count)
    }

    /// Returns indices of all points within `threshold` distance of `queryIndex`.
    func findNeighbours(of queryIndex: Int) -> [Int] {
        var results: [Int] = []
        search(node: root, queryIndex: queryIndex, results: &results)
        return results
    }

    // MARK: - Build

    private func build(_ indices: inout [Int], _ lo: Int, _ hi: Int) -> Node? {
        guard lo < hi else { return nil }
        if hi - lo == 1 { return Node(index: indices[lo], median: 0) }

        // Pick the first element as the vantage point
        let vpIdx = lo
        let vp = indices[vpIdx]

        // Compute distances from VP to all other points in range
        var dists: [(idx: Int, dist: Float)] = []
        for i in (lo + 1)..<hi {
            let d = distance(vp, indices[i])
            dists.append((indices[i], d))
        }

        // Find median distance
        dists.sort { $0.dist < $1.dist }
        let medianPos = dists.count / 2
        let median = dists.isEmpty ? Float(0) : dists[medianPos].dist

        // Partition: items ≤ median go left, > median go right
        let leftItems  = dists.prefix(medianPos + 1).map(\.idx)
        let rightItems = dists.suffix(from: medianPos + 1).map(\.idx)

        let node = Node(index: vp, median: median)

        // Rebuild index array for left subtree
        var leftIndices = leftItems
        node.left = build(&leftIndices, 0, leftIndices.count)

        var rightIndices = rightItems
        node.right = build(&rightIndices, 0, rightIndices.count)

        return node
    }

    // MARK: - Search

    private func search(node: Node?, queryIndex: Int, results: inout [Int]) {
        guard let node else { return }

        let dist = distance(queryIndex, node.index)

        // If within threshold, it's a neighbour (skip self)
        if dist < threshold && node.index != queryIndex {
            results.append(node.index)
        }

        // Prune subtrees using the triangle inequality:
        // - Left subtree has points with distance ≤ median from vp
        // - Right subtree has points with distance > median from vp

        // If dist - threshold ≤ median, left subtree may contain matches
        if dist - threshold <= node.median {
            search(node: node.left, queryIndex: queryIndex, results: &results)
        }

        // If dist + threshold > median, right subtree may contain matches
        if dist + threshold > node.median {
            search(node: node.right, queryIndex: queryIndex, results: &results)
        }
    }

    // MARK: - Distance

    private func distance(_ i: Int, _ j: Int) -> Float {
        var dist: Float = 0
        try? points[i].1.computeDistance(&dist, to: points[j].1)
        return dist
    }
}
