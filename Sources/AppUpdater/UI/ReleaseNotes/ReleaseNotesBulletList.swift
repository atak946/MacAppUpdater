import AppUpdaterCore
import os
import SwiftUI

/// Demo inspector `.notes`: the release's main points as a dotted list. Points about security fixes
/// get a red dot (`li.sec`) and CVE ids are set in monospace (`code`).
struct ReleaseNotesBulletList: View {
    let notes: ReleaseNotes?
    let loader: any ReleaseNotesLoading

    static let limit = 6

    private enum Phase: Equatable {
        case loading
        case loaded([String])
        case failed
    }

    @State private var phase: Phase = .loading
    private static let logger = Logger(subsystem: "com.macappupdater", category: "ReleaseNotesBulletList")
    private static let securityWords = ["security", "vulnerab", "exploit", "cve-"]

    var body: some View {
        content
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.Palette.textSecondary)
            .task(id: notes) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Loading release notes…")
            }
        case .loaded(let lines) where !lines.isEmpty:
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in bullet(line) }
            }
        case .loaded:
            Text(notes == nil
                 ? String(localized: "This source doesn't publish release notes.")
                 : String(localized: "The developer didn't publish notes for this version."))
        case .failed:
            Text("Release notes unavailable")
        }
    }

    private func bullet(_ line: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Self.isSecurity(line) ? Theme.Palette.danger : Theme.Palette.textTertiary)
                .frame(width: 4, height: 4)
                .padding(.top, 7)
            Text(Self.styled(line))
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func isSecurity(_ line: String) -> Bool {
        let lower = line.lowercased()
        return securityWords.contains { lower.contains($0) }
    }

    /// CVE ids in 11 pt monospace and the label colour, the rest as plain text.
    static func styled(_ line: String) -> AttributedString {
        var text = AttributedString(line)
        guard let regex = try? Regex(#"CVE-\d{4}-\d+"#).ignoresCase() else { return text }
        for match in line.matches(of: regex) {
            guard let lower = AttributedString.Index(match.range.lowerBound, within: text),
                  let upper = AttributedString.Index(match.range.upperBound, within: text) else { continue }
            text[lower..<upper].swiftUI.font = .system(size: 11, design: .monospaced)
            text[lower..<upper].swiftUI.foregroundColor = Theme.Palette.textPrimary
        }
        return text
    }

    private func load() async {
        guard let notes else {
            phase = .loaded([])
            return
        }
        phase = .loading
        do {
            let content = try await loader.load(notes)
            phase = .loaded(ReleaseNotesSummary.highlights(from: content, limit: Self.limit))
        } catch is CancellationError {
            return
        } catch {
            Self.logger.error("Release notes list failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed
        }
    }
}
