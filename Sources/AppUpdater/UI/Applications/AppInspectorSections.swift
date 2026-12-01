import AppKit
import AppUpdaterCore
import SwiftUI

/// `.insp-h`: 12 pt bold section title with a hairline above and an optional trailing link.
struct AppInspectorSectionHead<Trailing: View>: View {
    let title: String
    var count: Int?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            if let count {
                Text(verbatim: "\(count)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textTertiary)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

extension AppInspectorSectionHead where Trailing == EmptyView {
    init(title: String, count: Int? = nil) {
        self.init(title: title, count: count) { EmptyView() }
    }
}

/// `.toggle`: 26 × 15 switch.
struct AppSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn ? Theme.Palette.brand : Color(white: 0.5, opacity: 0.32))
                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.3), radius: 0.75, y: 0.5)
                    .frame(width: 12, height: 12)
                    .padding(1.5)
            }
            .frame(width: 26, height: 15)
            .animation(.easeOut(duration: 0.15), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// `.insp-badge` under the hero, one per list status.
struct AppStatusBadge: View {
    let status: AppListStatus
    let newVersion: String?
    let updaterName: String?
    /// One of the update's CVEs is in CISA's exploited-vulnerability catalog.
    var isExploited = false

    var body: some View {
        switch status {
        case .update:
            DemoBadge(title: String(localized: "\(newVersion ?? "") available"), symbol: status.symbol, tint: Theme.Palette.brand)
        case .security:
            DemoBadge(
                title: isExploited ? String(localized: "Actively exploited") : String(localized: "Security update"),
                symbol: status.symbol, tint: Theme.Palette.danger
            )
        case .managed:
            DemoBadge(title: String(localized: "Managed by \(updaterName ?? "")"), symbol: status.symbol, tint: Theme.Palette.textSecondary, isMuted: true)
        case .upToDate:
            DemoBadge(title: status.title, symbol: status.symbol, tint: Theme.Palette.success)
        case .failed:
            DemoBadge(title: status.title, symbol: status.symbol, tint: Theme.Palette.warning)
        case .unknown:
            DemoBadge(title: String(localized: "No update source"), symbol: status.symbol, tint: Theme.Palette.textSecondary, isMuted: true)
        case .ignored, .appStore, .notChecked:
            DemoBadge(title: status.title, symbol: status.symbol, tint: Theme.Palette.textSecondary, isMuted: true)
        }
    }
}

/// `.org`: the organization's configuration profile excludes this app.
struct AppOrganizationNotice: View {
    let appName: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "building.2")
                .font(.system(size: 12))
                .frame(width: 15)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 0) {
                Text("Managed by your organization")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("A configuration profile excludes \(appName) from updates and turns off beta channels.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
        .padding(.bottom, 12)
    }
}

/// `.wcard`: one warning with its severity dot, explanation and what to do.
struct AppWarningCard: View {
    let warning: AppWarning

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            DemoSeverityDot(tint: tint, isRing: warning.severity == .info)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(warning.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                Text(warning.explanation)
                    .font(.system(size: 11.5))
                    .lineSpacing(1.5)
                    .foregroundStyle(Theme.Palette.textSecondary)
                Text(warning.suggestedAction)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .padding(.top, 3)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 10, leading: 11, bottom: 11, trailing: 12))
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5))
        .padding(.bottom, 8)
    }

    private var tint: Color {
        switch warning.severity {
        case .critical: Theme.Palette.danger
        case .warning: Theme.Palette.warning
        case .info: Theme.Palette.textTertiary
        }
    }
}

/// `.notes`: the release notes' list items as small bullets; security items get a red dot.
struct AppReleaseHighlights: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(ReleaseNoteHighlights.isSecurity(item) ? Theme.Palette.danger : Theme.Palette.textTertiary)
                        .frame(width: 4, height: 4)
                        .padding(.top, 7)
                        .padding(.leading, 1)
                    Text(item)
                        .font(.system(size: 12.5))
                        .lineSpacing(2.5)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.bottom, 7)
    }
}

/// Pulls short bullet points out of inline release notes for the inspector.
enum ReleaseNoteHighlights {
    static let maxItems = 4
    private static let maxLength = 180

    static func extract(from notes: ReleaseNotes?) -> [String] {
        switch notes {
        case .html(let html)?: return listItems(inHTML: html)
        case .markdown(let text)?: return listItems(inMarkdown: text)
        case .remote?, nil: return []
        }
    }

    static func isSecurity(_ item: String) -> Bool {
        item.range(of: "CVE-", options: .caseInsensitive) != nil
            || item.range(of: "security", options: .caseInsensitive) != nil
    }

    private static func listItems(inHTML html: String) -> [String] {
        let pattern = "<li[^>]*>(.*?)</li>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }
        let range = NSRange(html.startIndex..., in: html)
        let items = regex.matches(in: html, range: range).compactMap { match -> String? in
            guard let inner = Range(match.range(at: 1), in: html) else { return nil }
            return clean(stripTags(String(html[inner])))
        }
        if !items.isEmpty { return Array(items.prefix(maxItems)) }
        return paragraphs(stripTags(html))
    }

    private static func listItems(inMarkdown text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let bullets = lines.compactMap { line -> String? in
            guard let marker = ["- ", "* ", "+ ", "• "].first(where: { line.hasPrefix($0) }) else { return nil }
            return clean(String(line.dropFirst(marker.count)))
        }
        if !bullets.isEmpty { return Array(bullets.prefix(maxItems)) }
        return paragraphs(text)
    }

    /// Plain paragraphs when the notes have no list: non-heading lines.
    private static func paragraphs(_ text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            .compactMap(clean)
        return Array(lines.prefix(3))
    }

    private static func stripTags(_ html: String) -> String {
        html.replacingOccurrences(of: "<br\\s*/?>|</p>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    private static func clean(_ text: String) -> String? {
        let plain = text
            .replacingOccurrences(of: "\\*\\*|__|`", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        guard !plain.isEmpty else { return nil }
        return plain.count > maxLength ? String(plain.prefix(maxLength - 1)) + "…" : plain
    }
}

enum AppVendorName {
    /// "© 2026 Raycast Technologies Inc. All rights reserved." → "Raycast Technologies Inc."
    static func from(copyright: String?) -> String? {
        guard var text = copyright else { return nil }
        for token in ["Copyright", "(c)", "(C)", "©", "All rights reserved.", "All Rights Reserved.", "All rights reserved"] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        text = text.replacingOccurrences(of: "\\b(19|20)\\d{2}(\\s*[-–]\\s*(19|20)\\d{2})?,?", with: "", options: .regularExpression)
        let trimmed = text.trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters).subtracting(CharacterSet(charactersIn: ".")))
        return trimmed.isEmpty ? nil : trimmed
    }
}
