import Foundation
import Vision

/// Persists VNFeaturePrintObservation to disk so near-duplicate scans can
/// skip recomputing prints for photos that haven't changed since the last run.
final class FeaturePrintCache {

    private struct Entry: Codable {
        let modificationDate: Date
        let data: Data          // NSKeyedArchiver-encoded VNFeaturePrintObservation
    }

    private var entries: [String: Entry] = [:]
    private let fileURL: URL
    private var dirty = false

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        fileURL = caches.appendingPathComponent("PhotoCleaner_FeaturePrints.plist")
        load()
    }

    // MARK: - Public

    /// Returns a cached observation if the asset hasn't been modified since it was stored.
    func observation(for localIdentifier: String, modifiedAt: Date?) -> VNFeaturePrintObservation? {
        guard let entry = entries[localIdentifier] else { return nil }
        // Invalidate if the asset was modified after we cached it
        if let modifiedAt, modifiedAt > entry.modificationDate { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(
            ofClass: VNFeaturePrintObservation.self, from: entry.data
        )
    }

    /// Stores a freshly computed observation for future scans.
    func store(_ observation: VNFeaturePrintObservation,
               for localIdentifier: String,
               modifiedAt: Date?) {
        guard let data = try? NSKeyedArchiver.archivedData(
            withRootObject: observation, requiringSecureCoding: true
        ) else { return }
        entries[localIdentifier] = Entry(
            modificationDate: modifiedAt ?? Date(), data: data
        )
        dirty = true
    }

    /// Flushes any pending writes to disk. Call after a scan completes.
    func persist() {
        guard dirty,
              let data = try? PropertyListEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
        dirty = false
    }

    // MARK: - Private

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? PropertyListDecoder().decode(
                [String: Entry].self, from: data
              ) else { return }
        entries = decoded
    }
}
