import SwiftUI

/// `.page-head p`: "**41 updates** in the last 30 days, 126 since August. **2 failed** and are still waiting for you."
struct HistorySummary {
    let content: HistoryPageContent

    var text: Text {
        guard !content.entries.isEmpty else {
            return Text("Every update, failure and rollback App Updater makes is recorded here.")
        }
        let count = content.inPeriod.count
        let lead = (count == 1 ? Text("1 update") : Text("\(count) updates"))
            .foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
        var text = lead + Text(verbatim: " ") + Text(range)
        let waiting = content.waitingFailures.count
        if waiting > 0 {
            text = text + Text(verbatim: " ")
                + Text("\(waiting) failed").foregroundStyle(Theme.Palette.danger).fontWeight(.medium)
                + Text(" and are still waiting for you.")
        }
        return text
    }

    /// "in the last 30 days, 126 since August." or, for all time, "since August."
    private var range: String {
        let since = sinceText
        let total = content.entries.count
        switch content.period {
        case .allTime: return String(localized: "since \(since).")
        case .lastWeek: return String(localized: "in the last 7 days, \(total) since \(since).")
        case .lastMonth: return String(localized: "in the last 30 days, \(total) since \(since).")
        case .lastYear: return String(localized: "in the last 12 months, \(total) since \(since).")
        }
    }

    private var sinceText: String {
        guard let first = content.firstRecorded else { return "" }
        if Calendar.current.isDate(first, equalTo: .now, toGranularity: .year) {
            return first.formatted(.dateTime.month(.wide))
        }
        return first.formatted(.dateTime.month(.wide).year())
    }
}

/// `.empty`: no history at all, or nothing matches the search and filters.
struct HistoryEmptyView: View {
    enum Kind {
        case noHistory
        case noMatch(search: String, period: HistoryPeriod)
    }

    let kind: Kind
    let onAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Palette.sunken))
                .padding(.bottom, 6)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
                .fixedSize(horizontal: false, vertical: true)
            if let onAction {
                Button(actionTitle, action: onAction).buttonStyle(.secondary).padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: isNoHistory ? 96 : 56, leading: 24, bottom: 60, trailing: 24))
    }

    private var isNoHistory: Bool {
        if case .noHistory = kind { return true }
        return false
    }

    private var symbol: String { isNoHistory ? "clock.arrow.circlepath" : "magnifyingglass" }

    private var title: String {
        switch kind {
        case .noHistory:
            return String(localized: "No history yet")
        case .noMatch(let search, _):
            let query = search.trimmingCharacters(in: .whitespaces)
            return query.isEmpty ? String(localized: "No matching events") : String(localized: "No events match “\(query)”")
        }
    }

    private var message: String {
        switch kind {
        case .noHistory:
            return String(localized: "Installed updates and rollbacks will appear here, grouped by day.")
        case .noMatch(_, let period):
            return period == .allTime
                ? String(localized: "Try an app name, bundle identifier or version, or another filter.")
                : String(localized: "Try an app name, bundle identifier or version — or look further back than \(period.title.lowercased()).")
        }
    }

    private var actionTitle: String {
        isNoHistory ? String(localized: "Go to Updates") : String(localized: "Search All Time")
    }
}
