import AppUpdaterCore
import SwiftUI

/// Demo `.insp-h` "What changed" + `.notes`: the recorded highlights of the installed release and
/// a link to its full notes.
struct HistoryReleaseNotesSection: View {
    let entry: UpdateHistoryEntry
    var openReleaseNotes: ((URL) -> Void)?

    private var highlights: [String] { entry.releaseHighlights ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if highlights.isEmpty {
                Text("The full notes for \(entry.toVersion) are on the developer’s page.")
                    .font(.system(size: 12.5))
                    .lineSpacing(4)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 14)
            } else {
                notes.padding(.bottom, 7)
            }
        }
    }

    private var header: some View {
        HStack {
            Text("What changed").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Spacer(minLength: 0)
            if let url = entry.releaseNotesURL, let openReleaseNotes {
                DemoLinkButton(title: String(localized: "Release notes")) { openReleaseNotes(url) }
                    .help(url.absoluteString)
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(highlights.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 0) {
                    Circle()
                        .fill(Theme.Palette.textTertiary)
                        .frame(width: 4, height: 4)
                        .padding(.leading, 1)
                        .padding(.top, 7.5)
                        .frame(width: 13, alignment: .leading)
                    Text(verbatim: line)
                        .font(.system(size: 12.5))
                        .lineSpacing(2.25)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
