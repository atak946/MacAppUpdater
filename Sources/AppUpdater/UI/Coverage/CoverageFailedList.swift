import AppKit
import AppUpdaterCore
import SwiftUI

/// "Checks that failed": what an error means for each app, the readable error and the fixes.
struct CoverageFailedSection: View {
    let checks: [FailedCoverageCheck]
    let data: CoverageData
    let selection: CoverageSelection?
    let actions: CoverageActions
    let onSelect: (CoverageSelection) -> Void
    let onRetry: () -> Void

    /// The hovered row also hides the separator of the row below it.
    @State private var hoveredID: String?

    private func isHighlighted(_ id: String) -> Bool {
        id == hoveredID || selection == .failed(id)
    }

    var body: some View {
        CoverageSection(head: CoverageSectionHead(
            title: String(localized: "Checks that failed"), count: checks.count,
            hint: String(localized: "During the last check")
        )) {
            CoverageStateNote(
                symbol: "exclamationmark",
                tint: Theme.Palette.danger,
                meaning: String(localized: "A source returned an error. “Not updated” apps are skipped until a check succeeds."),
                remedy: String(localized: "Rate limits and timeouts are usually temporary. If an app keeps failing, map it to its GitHub repository.")
            ) {
                Button(action: onRetry) {
                    Label("Check Again", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
            }
            ForEach(Array(checks.enumerated()), id: \.element.id) { index, check in
                FailedCheckRow(
                    check: check,
                    icon: data.icon(for: check.app),
                    isSelected: selection == .failed(check.id),
                    showsSeparator: index > 0 && !isHighlighted(checks[index - 1].id),
                    actions: actions,
                    onRetry: onRetry,
                    onHoverChange: { hovering in
                        if hovering { hoveredID = check.id } else if hoveredID == check.id { hoveredID = nil }
                    }
                ) { onSelect(.failed(check.id)) }
                .id(CoverageSelection.failed(check.id))
            }
        }
    }
}

/// One "<source>: <message>" error split for display; the source falls back to nil when unknown.
struct CoverageCheckError: Hashable {
    let source: UpdateSourceKind?
    let message: String

    init(_ raw: String) {
        let parts = raw.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let kind = parts.count == 2 ? UpdateSourceKind(rawValue: parts[0]) : nil
        source = kind
        message = kind == nil ? raw : parts[1]
    }

    /// "Vendor feed: …" with the readable source name.
    var display: String {
        source.map { "\($0.coverageLabel): \(message)" } ?? message
    }
}

/// `.lrow.frow`: multi-line, top-aligned row with the status, each error and the fix.
private struct FailedCheckRow: View {
    let check: FailedCoverageCheck
    let icon: NSImage
    let isSelected: Bool
    let showsSeparator: Bool
    let actions: CoverageActions
    let onRetry: () -> Void
    let onHoverChange: (Bool) -> Void
    let onSelect: () -> Void

    @State private var isHovered = false

    private var isBlocked: Bool { check.fallbackSource == nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CoverageAppIcon(image: icon).padding(.top, 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(check.app.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                statusLine.padding(.top, 2)
                ForEach(check.errors, id: \.self) { raw in
                    errorLine(CoverageCheckError(raw)).padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            rowAction.frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 14))
        .frame(minHeight: 56)
        .background(isSelected ? Theme.Palette.selectionFill : isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) {
            if showsSeparator, !isSelected, !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 60)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { hovering in
            isHovered = hovering
            onHoverChange(hovering)
        }
        .animation(Theme.Motion.hover, value: isHovered)
        .contextMenu { menuItems }
    }

    /// Whether the app is still kept current, in its semantic color.
    private var statusLine: some View {
        let title = check.fallbackSource.map { String(localized: "Still updated via \($0.coverageLabel)") }
            ?? String(localized: "Not updated")
        return HStack(spacing: 5) {
            Image(systemName: isBlocked ? "xmark.circle" : "arrow.triangle.branch").font(.system(size: 10.5, weight: .semibold))
            Text(title)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(isBlocked ? Theme.Palette.danger : Theme.Palette.warning)
    }

    private func errorLine(_ error: CoverageCheckError) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let source = error.source {
                Text(source.coverageLabel)
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            Text(error.message)
                .foregroundStyle(Theme.Palette.textSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
    }

    /// Mapping is the lasting fix where nothing else matched; elsewhere details are offered on hover.
    @ViewBuilder
    private var rowAction: some View {
        if isBlocked {
            Button("Map to GitHub…") { actions.mapGitHubRepo(check.app) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .help(String(localized: "Check this app against the releases of a GitHub repository"))
        } else {
            let isVisible = isHovered || isSelected
            Button("Show Details", action: onSelect)
                .buttonStyle(.secondary)
                .controlSize(.small)
                .opacity(isVisible ? 1 : 0)
                .allowsHitTesting(isVisible)
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        Button("Check Again", systemImage: "arrow.clockwise", action: onRetry)
        Button("Map to GitHub…", systemImage: "chevron.left.forwardslash.chevron.right") { actions.mapGitHubRepo(check.app) }
        Button("Ignore", systemImage: "eye.slash") { actions.ignore(check.app) }
    }
}
