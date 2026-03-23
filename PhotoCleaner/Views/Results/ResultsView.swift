import SwiftUI

struct ResultsView: View {
    @EnvironmentObject var orchestrator: ScanOrchestrator

    private var isScanning: Bool {
        orchestrator.phase != .idle && orchestrator.phase != .done
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Compact progress banner while blur / large-file scans finish
                if isScanning {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(orchestrator.phase.rawValue)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Adaptive: ~160pt min — 2 cols on iPhone, 3–4 on iPad
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 160), spacing: 16)],
                    spacing: 16
                ) {
                    NavigationLink {
                        DuplicatesView()
                    } label: {
                        CategoryCard(
                            title: "Duplicates",
                            subtitle: "\(orchestrator.duplicateGroups.count) groups",
                            icon: "doc.on.doc.fill",
                            color: .orange,
                            count: orchestrator.duplicateGroups.reduce(0) { $0 + $1.assets.count }
                        )
                    }

                    NavigationLink {
                        CategoryGridView(title: "Screenshots",
                                         assets: orchestrator.screenshots,
                                         accentColor: .blue)
                    } label: {
                        CategoryCard(
                            title: "Screenshots",
                            subtitle: "\(orchestrator.screenshots.count) found",
                            icon: "camera.viewfinder",
                            color: .blue,
                            count: orchestrator.screenshots.count
                        )
                    }

                    NavigationLink {
                        CategoryGridView(title: "Blurry Photos",
                                         assets: orchestrator.blurryPhotos,
                                         accentColor: .purple)
                    } label: {
                        CategoryCard(
                            title: "Blurry",
                            subtitle: "\(orchestrator.blurryPhotos.count) found",
                            icon: "drop.triangle.fill",
                            color: .purple,
                            count: orchestrator.blurryPhotos.count
                        )
                    }

                    NavigationLink {
                        CategoryGridView(title: "Large Files",
                                         assets: orchestrator.largeFiles,
                                         accentColor: .red,
                                         showFileSize: true)
                    } label: {
                        CategoryCard(
                            title: "Large Files",
                            subtitle: "\(orchestrator.largeFiles.count) found",
                            icon: "internaldrive.fill",
                            color: .red,
                            count: orchestrator.largeFiles.count
                        )
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 16)
            .animation(.easeInOut(duration: 0.3), value: isScanning)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Results")
        .navigationBarTitleDisplayMode(.inline)
    }
}
