import SwiftUI
import Photos

/// Lists all duplicate groups. Each row shows thumbnails and lets the user
/// drill into a group to select which copies to delete.
struct DuplicatesView: View {
    @EnvironmentObject var orchestrator: ScanOrchestrator

    var body: some View {
        Group {
            if orchestrator.duplicateGroups.isEmpty {
                EmptyStateView(
                    icon: "doc.on.doc",
                    title: "No Duplicates Found",
                    subtitle: "Your library looks clean!"
                )
            } else {
                listContent
            }
        }
        .navigationTitle("Duplicates")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var listContent: some View {
        List {
            Section {
                Text("\(orchestrator.duplicateGroups.count) groups")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            ForEach(orchestrator.duplicateGroups) { group in
                NavigationLink {
                    DuplicateGroupDetailView(group: group)
                } label: {
                    DuplicateGroupRow(group: group)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        }
        .listStyle(.plain)
    }

}

// MARK: - Row

struct DuplicateGroupRow: View {
    let group: DuplicateGroup

    var body: some View {
        HStack(spacing: 12) {
            // Show at most 2 thumbnails so text always has room
            HStack(spacing: 4) {
                ForEach(group.assets.prefix(2)) { asset in
                    AssetThumbnailView(asset: asset, size: CGSize(width: 56, height: 56))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if group.assets.count > 2 {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.secondary.opacity(0.15))
                            .frame(width: 56, height: 56)
                        Text("+\(group.assets.count - 2)")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Label(group.kindLabel, systemImage: group.kind == .exact ? "equal.circle.fill" : "sparkles")
                    .font(.caption.bold())
                    .foregroundStyle(group.kind == .exact ? .orange : .indigo)
                    .lineLimit(1)
                Text("\(group.assets.count) copies")
                    .font(.subheadline)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
