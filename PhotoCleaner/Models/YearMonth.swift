import Foundation

/// Identifies a single calendar month. Used as Set keys for selection —
/// Hashable/Equatable are intentionally based only on year+month, not count.
struct YearMonth: Hashable, Comparable, Identifiable {
    let year: Int
    let month: Int   // 1 – 12

    var id: String { "\(year)-\(month)" }

    static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        lhs.year == rhs.year ? lhs.month < rhs.month : lhs.year < rhs.year
    }

    var monthAbbrev: String {
        var c = DateComponents(); c.year = year; c.month = month; c.day = 1
        guard let d = Calendar.current.date(from: c) else { return "" }
        return d.formatted(.dateTime.month(.abbreviated))
    }
}

/// All 12 months for a year with per-month photo counts (0 for empty months).
struct YearGroup: Identifiable {
    let year: Int
    let monthCounts: [Int: Int]   // month 1–12 → photo count

    var id: Int { year }

    var photoCount: Int { monthCounts.values.reduce(0, +) }

    /// Only months that actually have photos, sorted ascending.
    var activeMonths: [YearMonth] {
        monthCounts.keys
            .filter { (monthCounts[$0] ?? 0) > 0 }
            .sorted()
            .map { YearMonth(year: year, month: $0) }
    }
}
