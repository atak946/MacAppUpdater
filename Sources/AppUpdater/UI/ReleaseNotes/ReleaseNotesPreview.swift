import AppKit
import AppUpdaterCore
import os
import SwiftUI

/// Demo `.pop`: glass card under a hovered update row with the version, its release date, the first
/// three points of the notes and a link to the full release notes.
struct ReleaseNotesPreview: View {
    let update: AvailableUpdate
    let releaseDate: String?
    let loader: any ReleaseNotesLoading

    static let width: CGFloat = 320
    /// Horizontal offset of the arrow's center from the card's leading edge (`left: 36px` + 6).
    static let arrowCenter: CGFloat = 42

    private enum Phase: Equatable {
        case loading
        case loaded([String])
        case failed
    }

    @State private var phase: Phase = .loading
    private static let logger = Logger(subsystem: "com.macappupdater", category: "ReleaseNotesPreview")

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.bottom, 8)
            points
            footer
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
        .frame(width: Self.width, alignment: .leading)
        .background(shape.fill(Theme.Palette.glass))
        .background(.ultraThinMaterial, in: shape)
        .overlay(shape.strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
        .overlay(alignment: .topLeading) { arrow }
        .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12)
        .shadow(color: .black.opacity(0.06), radius: 3, y: 2)
        .task(id: update.id) { await load() }
        .accessibilityElement(children: .combine)
    }

    /// `.pop::before`: the tip of a 12 pt square turned 45°, poking out of the top edge.
    private var arrow: some View {
        PreviewArrow()
            .fill(Theme.Palette.glass)
            .background(.ultraThinMaterial, in: PreviewArrow())
            .overlay(PreviewArrow(isOpen: true).stroke(Theme.Palette.floatingLine, lineWidth: 0.5))
            .frame(width: 16, height: 8)
            .offset(x: Self.arrowCenter - 8, y: -8)
            .allowsHitTesting(false)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: "\(update.app.name) \(update.newVersion)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let releaseDate {
                Text(releaseDate)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var points: some View {
        switch phase {
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Loading release notes…")
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.Palette.textSecondary)
        case .loaded(let lines) where !lines.isEmpty:
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in bullet(line) }
            }
        case .loaded, .failed:
            Text(phase == .failed
                 ? String(localized: "Release notes unavailable")
                 : String(localized: "The developer didn't publish notes for this version."))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    /// `.pop li`: 12.5 pt secondary text at 1.5 line height with a tertiary marker.
    private func bullet(_ line: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: "•").foregroundStyle(Theme.Palette.textTertiary)
            Text(verbatim: line)
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12.5))
    }

    /// `.pop footer`: key hint on the left, "Full release notes" link on the right.
    private var footer: some View {
        HStack(spacing: 4) {
            Kbd(keys: "space")
            Text("Quick Look")
            Spacer(minLength: 8)
            if let url = fullNotesURL {
                Button(String(localized: "Full release notes")) { NSWorkspace.shared.open(url) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.Palette.brand)
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.top, 9)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .padding(.top, 10)
    }

    private var fullNotesURL: URL? {
        if let url = update.releaseNotesURL { return url }
        if case .remote(let url) = update.releaseNotes { return url }
        return nil
    }

    private func load() async {
        guard let notes = update.releaseNotes else {
            phase = .loaded([])
            return
        }
        phase = .loading
        do {
            let content = try await loader.load(notes)
            phase = .loaded(ReleaseNotesSummary.highlights(from: content))
        } catch is CancellationError {
            return
        } catch {
            Self.logger.error("Release notes preview failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed
        }
    }
}

/// Upward triangle; `isOpen` leaves out the base so only the two slanted edges get stroked.
private struct PreviewArrow: Shape {
    var isOpen = false

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        if !isOpen { path.closeSubpath() }
        return path
    }
}
