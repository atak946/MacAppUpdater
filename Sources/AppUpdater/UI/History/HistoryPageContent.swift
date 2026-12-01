import AppUpdaterCore
import Foundation

/// One day of the history list.
struct HistoryDay: Identifiable {
    let day: Date
    let entries: [UpdateHistoryEntry]
    var id: Date { day }
}

/// Updates on one day of the activity chart, split by outcome.
struct HistoryDayActivity: Identifiable {
    let day: Date
    let updated: Int
    let failed: Int
    let rolledBack: Int
    var id: Date { day }
    var total: Int { updated + failed + rolledBack }
}

/// What the History page shows for the current filters: the period, outcome and search applied to
/// every recorded entry, plus the counts the head, the activity card and the filter bar need.
struct HistoryPageContent {
    let entries: [UpdateHistoryEntry]
    let outcome: HistoryOutcomeFilter
    let period: HistoryPeriod
    let search: String
    var now: Date = .now
    var calendar: Calendar = .current

    private var cutoff: Date? { period.cutoff(from: now, calendar: calendar) }

    /// Every entry inside the period, newest first.
    var inPeriod: [UpdateHistoryEntry] {
        entries.filter { entry in cutoff.map { entry.date >= $0 } ?? true }.sorted { $0.date > $1.date }
    }

    /// The period with the search applied, before the outcome filter (the filter counts).
    var searched: [UpdateHistoryEntry] {
        SearchQuery(search).filter(inPeriod) { entry in
            [entry.appName, entry.bundleID, entry.fromVersion, entry.toVersion, entry.source?.displayName]
        }
    }

    /// The rows on screen.
    var visible: [UpdateHistoryEntry] { searched.filter(outcome.includes) }

    func count(_ filter: HistoryOutcomeFilter) -> Int { searched.count { filter.includes($0) } }

    var sections: [HistoryDay] {
        let grouped = Dictionary(grouping: visible) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { HistoryDay(day: $0.key, entries: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    /// Entries recorded before the period starts ("23 more events earlier").
    var olderCount: Int {
        guard let cutoff else { return 0 }
        return entries.count { $0.date < cutoff }
    }

    // MARK: Counts

    var updatedCount: Int { inPeriod.count { $0.outcome == .succeeded } }
    var failedCount: Int { inPeriod.count { Self.isFailure($0) } }
    var rolledBackCount: Int { inPeriod.count { $0.outcome == .rolledBack } }

    /// Everything downloaded in the period (installs and failed attempts that got that far).
    var downloadedBytes: Int64 { inPeriod.reduce(0) { $0 + ($1.downloadBytes ?? 0) } }

    /// Failures in the period not followed by a successful update of the same app.
    var waitingFailures: [UpdateHistoryEntry] {
        inPeriod.filter { entry in Self.isFailure(entry) && isStillWaiting(entry) }
    }

    func isStillWaiting(_ entry: UpdateHistoryEntry) -> Bool {
        guard Self.isFailure(entry) else { return false }
        return !entries.contains { later in
            later.bundleID == entry.bundleID && later.date > entry.date && later.outcome == .succeeded
        }
    }

    /// The oldest recorded event, for "126 since August".
    var firstRecorded: Date? { entries.map(\.date).min() }

    // MARK: Activity

    /// Bars per day: a week for "Last 7 days", otherwise the last 30 days.
    var activityDays: Int { period == .lastWeek ? 7 : 30 }

    var activity: [HistoryDayActivity] {
        let today = calendar.startOfDay(for: now)
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        return (0..<activityDays).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let items = grouped[day] ?? []
            return HistoryDayActivity(
                day: day,
                updated: items.count { $0.outcome == .succeeded },
                failed: items.count { Self.isFailure($0) },
                rolledBack: items.count { $0.outcome == .rolledBack }
            )
        }
    }

    /// Average events per day over the chart's days.
    var perDay: Double {
        Double(activity.reduce(0) { $0 + $1.total }) / Double(max(1, activityDays))
    }

    static func isFailure(_ entry: UpdateHistoryEntry) -> Bool {
        if case .failed = entry.outcome { return true }
        return false
    }
}

/// Day titles and times in the demo's style.
enum HistoryDates {
    /// "Today", "Yesterday", "Saturday, November 28" (with the year when it is not this year).
    static func title(for day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return longDate(day, now: now, calendar: calendar)
    }

    /// "Tuesday, December 1".
    static func longDate(_ day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, equalTo: now, toGranularity: .year) {
            return day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
        return day.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }

    /// 24-hour "09:40", like the demo's time column.
    static func time(_ date: Date) -> String {
        date.formatted(timeStyle)
    }

    /// "Today, 09:40", "Yesterday, 18:21", "November 28, 21:40".
    static func when(_ date: Date, calendar: Calendar = .current) -> String {
        let clock = time(date)
        if calendar.isDateInToday(date) { return String(localized: "Today, \(clock)") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday, \(clock)") }
        return "\(date.formatted(.dateTime.month(.wide).day())), \(clock)"
    }

    /// Chart axis: "Nov 2".
    static func short(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    private static var timeStyle: Date.VerbatimFormatStyle {
        Date.VerbatimFormatStyle(
            format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: .current, calendar: .current
        )
    }
}

/// Sizes and durations in the demo's style: "186 MB", "3.1 GB", "9 s", "6 min".
enum HistoryFormat {
    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(1, Int(seconds.rounded()))
        if total < 60 { return String(localized: "\(total) s") }
        let minutes = Int((Double(total) / 60).rounded())
        if minutes < 60 { return String(localized: "\(minutes) min") }
        return String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }

    /// "Sparkle · 14 MB"; the source alone when the size wasn't recorded.
    static func sourceAndSize(_ entry: UpdateHistoryEntry) -> String? {
        let parts = [entry.source?.coverageLabel, entry.downloadBytes.map(bytes)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
