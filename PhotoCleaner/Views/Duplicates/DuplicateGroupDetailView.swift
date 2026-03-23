import SwiftUI
import Photos

/// Shows all assets in a duplicate group with selectable thumbnails.
/// The "suggested keep" is pre-selected; others are pre-marked for deletion.
struct DuplicateGroupDetailView: View {
    let group: DuplicateGroup

    @EnvironmentObject var orchestrator: ScanOrchestrator
    @Environment(\.dismiss) private var dismiss

    @State private var selectedForDeletion: Set<String>
    @State private var showDeleteConfirmation = false
    @State private var previewAsset: MediaAsset?

    init(group: DuplicateGroup) {
        self.group = group
        let keepID = group.suggestedKeep?.id
        let preSelected = Set(group.assets.filter { $0.id != keepID }.map(\.id))
        _selectedForDeletion = State(initialValue: preSelected)
    }

    // Adaptive: ~110pt minimum per cell — scales from 3 cols on iPhone to more on iPad
    private let columns = [
        GridItem(.adaptive(minimum: 110))
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(group.assets) { asset in
                        let isSelected = selectedForDeletion.contains(asset.id)
                        let isKeep = asset.id == group.suggestedKeep?.id

                        GeometryReader { geo in
                            ZStack(alignment: .topTrailing) {
                                AssetThumbnailView(asset: asset, size: geo.size)
                                    .clipped()
                                    .overlay {
                                        if isSelected { Color.red.opacity(0.35) }
                                    }
                                    .overlay(alignment: .bottom) {
                                        if isKeep {
                                            Text("Keep")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(.green, in: Capsule())
                                                .foregroundStyle(.white)
                                                .padding(6)
                                        }
                                    }

                                // Tapping the circle toggles selection directly
                                Button { toggle(asset.id) } label: {
                                    Image(systemName: isSelected ? "xmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? .red : .white)
                                        .font(.title3)
                                        .shadow(radius: 2)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .contentShape(Rectangle())
                        .onTapGesture { previewAsset = asset }
                        .onLongPressGesture { toggle(asset.id) }
                    }
                }
                .padding(4)
            }

            deleteBar
        }
        .navigationTitle(group.kindLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Select all duplicates") { selectAllExceptKeep() }
                    Button("Deselect all") { selectedForDeletion.removeAll() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        // Confirmation dialog lives here — on the active screen
        .confirmationDialog(
            "Delete \(selectedForDeletion.count) photo\(selectedForDeletion.count == 1 ? "" : "s")?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                let toDelete = group.assets.filter { selectedForDeletion.contains($0.id) }
                Task {
                    try? await orchestrator.delete(assets: toDelete)
                    await MainActor.run { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove the selected photos from your library.")
        }
        .fullScreenCover(item: $previewAsset) { asset in
            AssetPreviewView(asset: asset)
        }
    }

    private var deleteBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text("\(selectedForDeletion.count) selected")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    showDeleteConfirmation = true   // present dialog on THIS screen
                } label: {
                    Label("Delete Selected", systemImage: "trash")
                        .font(.subheadline.bold())
                }
                .disabled(selectedForDeletion.isEmpty)
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial)
        }
    }

    private func toggle(_ id: String) {
        if selectedForDeletion.contains(id) {
            selectedForDeletion.remove(id)
        } else {
            selectedForDeletion.insert(id)
        }
    }

    private func selectAllExceptKeep() {
        let keepID = group.suggestedKeep?.id
        selectedForDeletion = Set(group.assets.filter { $0.id != keepID }.map(\.id))
    }
}
