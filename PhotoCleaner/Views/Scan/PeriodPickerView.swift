import SwiftUI

struct PeriodPickerView: View {
    let onScan: (Set<YearMonth>, Bool) -> Void   // (periods, includeNearDuplicates)

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var orchestrator: ScanOrchestrator

    @State private var yearGroups: [YearGroup] = []
    @State private var selected: Set<YearMonth> = []
    @State private var expanded: Set<Int> = []
    @State private var includeNearDuplicates = false
    @State private var isLoading = true

    private var canScan: Bool { !selected.isEmpty }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading library…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    list
                }
            }
            .navigationTitle("Choose Period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
            .safeAreaInset(edge: .bottom) { scanBar }
        }
        .task { await loadPeriods() }
    }

    // MARK: - List

    private var list: some View {
        List {
            // Instruction
            Section {
                Text("Pick one or more years or months to scan.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            // Years / months
            Section("Library") {
                ForEach(yearGroups) { group in
                    yearRow(group)
                }
            }

            // Scan options
            Section {
                Toggle(isOn: $includeNearDuplicates) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Find Similar Photos")
                            .font(.body)
                        Text("Also detects visually similar shots (burst photos, recompositions). Slower.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Options")
            } footer: {
                Text("Exact duplicates are always detected using file hashing.")
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Year row

    @ViewBuilder
    private func yearRow(_ group: YearGroup) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                toggleYear(group)
            }
        } label: {
            HStack(spacing: 10) {
                selectionCircle(
                    isSelected: allSelected(group),
                    isPartial: partiallySelected(group)
                )
                Text(String(group.year))
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(group.photoCount) photos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: expanded.contains(group.year) ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)

        if expanded.contains(group.year) {
            ForEach(Array(group.activeMonths.reversed())) { ym in
                Button { toggleMonth(ym) } label: {
                    HStack(spacing: 10) {
                        selectionCircle(isSelected: selected.contains(ym), isPartial: false)
                            .padding(.leading, 24)
                        Text(ym.monthAbbrev)
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Bottom scan bar

    private var scanBar: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                dismiss()
                onScan(selected, includeNearDuplicates)
            } label: {
                Label(scanLabel, systemImage: "magnifyingglass")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .disabled(!canScan)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial)
        }
    }

    private var scanLabel: String {
        if selected.isEmpty { return "Select a period to scan" }
        return "Scan \(selected.count) month\(selected.count == 1 ? "" : "s")"
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(selected.isEmpty ? "Select All" : "Deselect All") {
                if selected.isEmpty {
                    selected = Set(yearGroups.flatMap(\.activeMonths))
                } else {
                    selected.removeAll()
                }
            }
            .font(.subheadline)
        }
    }

    // MARK: - Helpers

    private func loadPeriods() async {
        yearGroups = await orchestrator.fetchAvailablePeriods()
        isLoading = false
    }

    private func allSelected(_ group: YearGroup) -> Bool {
        group.activeMonths.allSatisfy { selected.contains($0) }
    }

    private func partiallySelected(_ group: YearGroup) -> Bool {
        !allSelected(group) && group.activeMonths.contains(where: { selected.contains($0) })
    }

    private func toggleYear(_ group: YearGroup) {
        if allSelected(group) {
            group.activeMonths.forEach { selected.remove($0) }
        } else {
            group.activeMonths.forEach { selected.insert($0) }
        }
        if expanded.contains(group.year) {
            expanded.remove(group.year)
        } else {
            expanded.insert(group.year)
        }
    }

    private func toggleMonth(_ ym: YearMonth) {
        if selected.contains(ym) { selected.remove(ym) } else { selected.insert(ym) }
    }

    @ViewBuilder
    private func selectionCircle(isSelected: Bool, isPartial: Bool) -> some View {
        ZStack {
            Circle()
                .fill(isSelected ? Color.indigo : Color(.systemGray5))
                .frame(width: 22, height: 22)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            } else if isPartial {
                Circle()
                    .fill(Color.indigo.opacity(0.5))
                    .frame(width: 10, height: 10)
            }
        }
    }
}
