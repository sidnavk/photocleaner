import Foundation

/// A group of photos that are either exact or near duplicates of each other.
struct DuplicateGroup: Identifiable {
    enum Kind {
        case exact        // same pixel hash
        case near         // similar visual content via Vision feature prints
    }

    let id: UUID
    let kind: Kind
    var assets: [MediaAsset]

    init(kind: Kind, assets: [MediaAsset]) {
        self.id = UUID()
        self.kind = kind
        self.assets = assets
    }

    /// The asset the app suggests keeping (newest by creation date).
    var suggestedKeep: MediaAsset? {
        assets.max(by: { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) })
    }

    /// Estimated wasted bytes if all but the newest are deleted.
    var reclaimableBytes: Int64 {
        let toRemove = assets.filter { $0.id != suggestedKeep?.id }
        return toRemove.reduce(0) { $0 + $1.fileSize }
    }

    var kindLabel: String {
        switch kind {
        case .exact: return "Exact Duplicate"
        case .near:  return "Similar Photo"
        }
    }
}
