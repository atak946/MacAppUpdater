import MaintenanceCore
import SwiftUI

/// Demo `.page-head` + `.counts`: title, a verdict naming the first urgent problem, then coloured counts
/// and the score.
struct SecurityHead: View {
    let model: SecurityModel
    let content: SecurityPageContent

    var body: some View {
        DemoPageHead(title: String(localized: "Security"), summary: verdict) {
            counts.padding(.top, 12)
        }
    }

    private var attentionCount: Int { content.urgent.count + content.recommended.count }

    private var checkedText: String {
        guard let date = model.report?.checkedAt else { return "" }
        return String(localized: "Checked \(date.formatted(.relative(presentation: .named)))")
    }

    private var verdict: Text {
        guard attentionCount > 0 else {
            let all = model.findings(in: .ok).count
            return Text("Your Mac is protected. ")
                + Text("All \(all) protections are on").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                + Text(verbatim: " · \(checkedText).")
        }
        let lead = attentionCount == 1
            ? Text("1 thing needs your attention")
            : Text("\(attentionCount) things need your attention")
        var text = lead.foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
        if let first = content.urgent.first {
            text = text + Text(verbatim: " — ")
                + Text(Self.clause(first.facts)).foregroundStyle(Theme.Palette.danger).fontWeight(.medium)
        }
        return text + Text(verbatim: ". \(checkedText).")
    }

    /// "The firewall is off." → "the firewall is off".
    private static func clause(_ sentence: String) -> String {
        let trimmed = sentence.hasSuffix(".") ? String(sentence.dropLast()) : sentence
        guard let first = trimmed.first else { return trimmed }
        return first.lowercased() + trimmed.dropFirst()
    }

    private var counts: some View {
        HStack(spacing: 16) {
            count(content.urgent.count, String(localized: "needs action"), Theme.Palette.danger)
            count(content.recommended.count, String(localized: "recommended"), Theme.Palette.warning)
            if !content.unknown.isEmpty {
                count(content.unknown.count, String(localized: "couldn't check"), Theme.Palette.textTertiary)
            }
            count(content.passing.count, String(localized: "on"), Theme.Palette.success, isAlwaysLoud: true)
            Spacer(minLength: 0)
            if let score = model.score {
                (Text("Score ") + Text("\(score)").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                    + Text(verbatim: " · \(SecurityRating.title(for: score))"))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .accessibilityLabel("Security score \(score)")
            }
        }
        .font(.system(size: 12).monospacedDigit())
        .foregroundStyle(Theme.Palette.textSecondary)
    }

    private func count(_ value: Int, _ label: String, _ tint: Color, isAlwaysLoud: Bool = false) -> some View {
        let isQuiet = value == 0 && !isAlwaysLoud
        return HStack(spacing: 6) {
            Circle().fill(isQuiet ? Theme.Palette.textTertiary.opacity(0.5) : tint).frame(width: 6, height: 6)
            Text(verbatim: "\(value) \(label)")
                .foregroundStyle(isQuiet ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
        }
        .fixedSize()
    }
}
