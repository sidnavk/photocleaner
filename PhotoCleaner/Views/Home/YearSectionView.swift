import SwiftUI

/// One card per year showing a 6-column month grid with photo counts.
struct YearSectionView: View {
    let group: YearGroup
    @Binding var selectedMonths: Set<YearMonth>

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    private var allSelected: Bool {
        group.activeMonths.allSatisfy { selectedMonths.contains($0) }
    }
    private var anySelected: Bool {
        group.activeMonths.contains { selectedMonths.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            yearHeader
            monthGrid
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Year header

    private var yearHeader: some View {
        Button { toggleYear() } label: {
            HStack(spacing: 12) {
                // Selection ring
                ZStack {
                    Circle()
                        .strokeBorder(
                            allSelected ? Color.indigo :
                            anySelected ? Color.indigo.opacity(0.5) :
                                          Color(.systemGray3),
                            lineWidth: 2
                        )
                        .frame(width: 26, height: 26)
                    if allSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.indigo)
                    } else if anySelected {
                        Circle()
                            .fill(Color.indigo.opacity(0.5))
                            .frame(width: 10, height: 10)
                    }
                }

                Text(String(group.year))
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Text(formatCount(group.photoCount))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Image(systemName: "photo.on.rectangle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Month grid

    private var monthGrid: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(1...12, id: \.self) { month in
                let count = group.monthCounts[month] ?? 0
                let ym    = YearMonth(year: group.year, month: month)
                let isSelected = selectedMonths.contains(ym)
                let hasPhotos  = count > 0

                Button {
                    if isSelected { selectedMonths.remove(ym) }
                    else          { selectedMonths.insert(ym) }
                } label: {
                    VStack(spacing: 3) {
                        Text(abbrev(month))
                            .font(.system(size: 11, weight: .semibold))
                        Text(hasPhotos ? formatCount(count) : "·")
                            .font(.system(size: 10))
                            .foregroundStyle(
                                isSelected ? .white.opacity(0.8) :
                                hasPhotos  ? .secondary :
                                             Color(.systemGray4)
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        isSelected ? Color.indigo :
                        hasPhotos  ? Color(.systemGray5) :
                                     Color(.systemGray6),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .foregroundStyle(
                        isSelected ? .white :
                        hasPhotos  ? .primary :
                                     Color(.systemGray3)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!hasPhotos)
            }
        }
    }

    // MARK: Helpers

    private func toggleYear() {
        if allSelected {
            group.activeMonths.forEach { selectedMonths.remove($0) }
        } else {
            group.activeMonths.forEach { selectedMonths.insert($0) }
        }
    }

    private func abbrev(_ month: Int) -> String {
        var c = DateComponents(); c.year = 2024; c.month = month; c.day = 1
        guard let d = Calendar.current.date(from: c) else { return "" }
        return d.formatted(.dateTime.month(.abbreviated))
    }

    private func formatCount(_ n: Int) -> String {
        n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }
}
