import SwiftUI
import UIKit
import Photos
import PhotosUI

struct HomeView: View {
    @EnvironmentObject var orchestrator: ScanOrchestrator
    @State private var showingLimitedPicker = false

    // Period selection
    @State private var yearGroups: [YearGroup] = []
    @State private var selectedMonths: Set<YearMonth> = []
    @State private var isLoadingPeriods = true

    // Scan options
    @State private var includeNearDuplicates = false

    // Navigation
    @State private var navigateToResults = false

    private var isScanning: Bool {
        orchestrator.phase != .idle && orchestrator.phase != .done
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 20) {
                        headerSection
                        periodSection
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }

                // Fixed bottom: options toggle + scan button
                bottomBar
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("PhotoCleaner")
            .navigationBarTitleDisplayMode(.large)
            .sheet(isPresented: $showingLimitedPicker) {
                LimitedPickerRepresentable()
            }
            .navigationDestination(isPresented: $navigateToResults) {
                ResultsView()
            }
        }
        .overlay {
            if isScanning && !orchestrator.hasResults {
                ScanProgressView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: isScanning)
        .onChange(of: orchestrator.hasResults) { _, hasResults in
            if hasResults { navigateToResults = true }
        }
        .task { await loadPeriods() }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 6) {
            if orchestrator.totalAssets > 0 {
                Text("\(orchestrator.totalAssets) items in library")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
                limitedBanner
            }
        }
        .padding(.top, 8)
    }

    private var limitedBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("Limited access — some photos may be excluded.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Change") { showingLimitedPicker = true }
                .font(.caption.bold())
        }
        .padding(12)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Period picker

    private var periodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Select Period")
                .font(.headline)

            if isLoadingPeriods {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(yearGroups) { group in
                    YearSectionView(group: group, selectedMonths: $selectedMonths)
                }
            }
        }
    }

    // MARK: - Fixed bottom bar (options + scan button)

    private var bottomBar: some View {
        VStack(spacing: 12) {
            Divider()

            Toggle(isOn: $includeNearDuplicates) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Find Similar Photos")
                        .font(.subheadline.weight(.medium))
                    Text("Detects visually similar shots. Slower.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)

            Button {
                navigateToResults = false
                Task { await orchestrator.startScan(
                    filteringTo: selectedMonths,
                    includeNearDuplicates: includeNearDuplicates
                )}
            } label: {
                Text(scanLabel)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .disabled(selectedMonths.isEmpty || isScanning)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial)
    }

    private var scanLabel: String {
        guard !selectedMonths.isEmpty else { return "Select a period to scan" }
        let n = selectedMonths.count
        return "Scan \(n) month\(n == 1 ? "" : "s")"
    }

    // MARK: - Period helpers

    private func loadPeriods() async {
        yearGroups = await orchestrator.fetchAvailablePeriods()
        isLoadingPeriods = false
    }
}

// MARK: - Limited picker bridge

private struct LimitedPickerRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        UIViewController()
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        guard uiViewController.isViewLoaded, uiViewController.view.window != nil else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: uiViewController)
    }
}
