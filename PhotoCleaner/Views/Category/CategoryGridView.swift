import SwiftUI
import Photos

/// Generic photo grid used for Screenshots, Blurry, and Large Files.
struct CategoryGridView: View {
    let title: String
    var assets: [MediaAsset]
    let accentColor: Color
    var showFileSize: Bool = false

    @EnvironmentObject var orchestrator: ScanOrchestrator
    @State private var selectedIDs: Set<String> = []
    @State private var isSelecting = false
    @State private var showDeleteConfirmation = false
    @State private var previewAsset: MediaAsset?

    // Adaptive: ~110pt minimum per cell — gives 3 cols on iPhone, 5–7 on iPad
    private let columns = [
        GridItem(.adaptive(minimum: 110), spacing: 3)
    ]

    var body: some View {
        Group {
            if assets.isEmpty {
                EmptyStateView(
                    icon: "checkmark.seal.fill",
                    title: "All Clear",
                    subtitle: "No items found in this category."
                )
            } else {
                gridContent
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .confirmationDialog(
            "Delete \(selectedIDs.count) item\(selectedIDs.count == 1 ? "" : "s")?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                let toDelete = assets.filter { selectedIDs.contains($0.id) }
                Task { try? await orchestrator.delete(assets: toDelete) }
                isSelecting = false
                selectedIDs.removeAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deleted photos cannot be recovered from PhotoCleaner.")
        }
        .fullScreenCover(item: $previewAsset) { asset in
            AssetPreviewView(asset: asset)
        }
    }

    private var gridContent: some View {
        VStack(spacing: 0) {
            ScrollView {
                if isSelecting {
                    selectionBanner
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                }

                LazyVGrid(columns: columns, spacing: 3) {
                    ForEach(assets) { asset in
                        let isSelected = selectedIDs.contains(asset.id)

                        SelectableAssetView(
                            asset: asset,
                            isSelected: isSelected,
                            isSelecting: isSelecting,
                            showFileSize: showFileSize,
                            accentColor: accentColor
                        )
                        .onTapGesture {
                            if isSelecting {
                                toggleSelection(asset.id)
                            } else {
                                previewAsset = asset
                            }
                        }
                        .onLongPressGesture {
                            if !isSelecting {
                                isSelecting = true
                                selectedIDs.insert(asset.id)
                            }
                        }
                    }
                }
            }

            if isSelecting {
                deleteBar
            }
        }
    }

    private var selectionBanner: some View {
        HStack {
            Text("\(selectedIDs.count) of \(assets.count) selected")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Select All") {
                selectedIDs = Set(assets.map(\.id))
            }
            .font(.footnote.bold())
            .foregroundStyle(accentColor)
        }
    }

    private var deleteBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text("\(selectedIDs.count) selected")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.subheadline.bold())
                }
                .disabled(selectedIDs.isEmpty)
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(isSelecting ? "Cancel" : "Select") {
                isSelecting.toggle()
                if !isSelecting { selectedIDs.removeAll() }
            }
        }
    }

    private func toggleSelection(_ id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }
}
