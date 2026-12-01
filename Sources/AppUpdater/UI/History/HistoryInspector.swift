import AppKit
import AppUpdaterCore
import SwiftUI

/// History inspector (demo `.inspector`): what happened to the selected event, the error in full for a
/// failure, and the matching action — try again, skip the rolled-back version, show or revert the app.
struct HistoryInspector: View {
    let entry: UpdateHistoryEntry
    let isWaiting: Bool
    let actions: HistoryPageActions
    var onShowApp: ((UpdateHistoryEntry) -> Void)?

    @State private var didCopy = false

    private var isFailure: Bool { HistoryPageContent.isFailure(entry) }
    private var canShowApp: Bool { onShowApp != nil && actions.appURL(entry.bundleID) != nil }

    var body: some View {
        InspectorLayout {
            hero
            InspectorFacts(rows: facts)
            details
        } footer: {
            footerActions
            InspectorHints(hints: hints)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }

    // MARK: Hero and facts

    private var hero: some View {
        VStack(spacing: 0) {
            HistoryAppIcon(url: actions.appURL(entry.bundleID), size: 64).padding(.bottom, 10)
            Text(verbatim: entry.appName)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            VersionChangeText.text(
                from: entry.fromVersion, to: entry.toVersion,
                arrow: entry.outcome == .rolledBack ? .undo : .forward, arrowSpacing: 5
            )
            .font(.system(size: 12))
            .padding(.top, 1)
            badge.padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private var badge: some View {
        switch entry.outcome {
        case .failed: DemoBadge(title: String(localized: "Update failed"), symbol: "xmark.circle", tint: Theme.Palette.danger)
        case .rolledBack: DemoBadge(title: String(localized: "Rolled back"), symbol: "arrow.uturn.backward", tint: Theme.Palette.warning)
        case .succeeded: DemoBadge(title: String(localized: "Updated"), symbol: "checkmark", tint: Theme.Palette.success)
        }
    }

    private var facts: [InspectorFacts.Row] {
        var rows = [InspectorFacts.Row(label: String(localized: "When"), value: HistoryDates.when(entry.date))]
        let source = entry.source.map(\.coverageLabel) ?? "—"
        switch entry.outcome {
        case .failed:
            rows.append(.init(label: String(localized: "Source"), value: source))
            rows.append(contentsOf: downloadRow)
            rows.append(.init(label: String(localized: "Installed now"), value: installedNow))
        case .rolledBack:
            rows.append(.init(label: String(localized: "Restored"), value: String(localized: "\(entry.toVersion) from backup")))
            rows.append(.init(label: String(localized: "Removed"), value: entry.fromVersion))
            rows.append(.init(label: String(localized: "Backup"), value: String(localized: "Used and deleted")))
        case .succeeded:
            rows.append(.init(label: String(localized: "Source"), value: source))
            rows.append(contentsOf: downloadRow)
            if let duration = entry.duration {
                rows.append(.init(label: String(localized: "Took"), value: HistoryFormat.duration(duration)))
            }
            rows.append(.init(label: String(localized: "Backup"), value: backupText))
        }
        return rows
    }

    private var downloadRow: [InspectorFacts.Row] {
        guard let bytes = entry.downloadBytes else { return [] }
        return [.init(label: String(localized: "Download"), value: HistoryFormat.bytes(bytes))]
    }

    private var installedNow: String {
        guard let version = actions.installedVersion(entry.bundleID) else { return String(localized: "Not installed") }
        return version == entry.fromVersion ? String(localized: "\(version) · unchanged") : version
    }

    private var backupText: String {
        guard let backup = actions.backup(entry) else { return "—" }
        let until = backup.createdAt.addingTimeInterval(actions.backupRetention)
        return String(localized: "\(backup.version) · until \(until.formatted(.dateTime.month(.abbreviated).day()))")
    }

    // MARK: Details

    @ViewBuilder
    private var details: some View {
        switch entry.outcome {
        case .failed(let message):
            errorHeader(message)
            Text(verbatim: message)
                .font(.system(size: 11, design: .monospaced))
                .lineSpacing(4)
                .foregroundStyle(Theme.Palette.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
                .padding(.bottom, 14)
            paragraph(
                Text("The update didn’t install. ")
                    + Text(verbatim: "\(entry.appName) \(entry.fromVersion)").fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
                    + (isWaiting
                        ? Text(" is still installed and untouched. Trying again fetches a fresh copy.")
                        : Text(" was updated later, so nothing is waiting."))
            )
        case .rolledBack:
            paragraph(
                Text("You reverted \(entry.appName) to the version installed before the last update. ")
                    + Text(verbatim: entry.fromVersion).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
                    + Text(" is offered again in Updates until you skip it.")
            )
            .padding(.top, 14)
        case .succeeded:
            if entry.hasReleaseNotes {
                HistoryReleaseNotesSection(entry: entry, openReleaseNotes: actions.openReleaseNotes)
            }
        }
    }

    private func errorHeader(_ message: String) -> some View {
        HStack {
            Text("Error").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Spacer(minLength: 0)
            DemoLinkButton(title: didCopy ? String(localized: "Copied") : String(localized: "Copy")) { copy(message) }
                .help("Copy the error")
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func paragraph(_ text: Text) -> some View {
        text
            .font(.system(size: 12.5))
            .lineSpacing(4)
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 14)
    }

    private func copy(_ message: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(message, forType: .string)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            didCopy = false
        }
    }

    // MARK: Footer

    @ViewBuilder
    private var footerActions: some View {
        InspectorButtonRow {
            switch entry.outcome {
            case .failed:
                if isWaiting, let retry = actions.retry {
                    Button(actions.isRetrying(entry) ? String(localized: "Updating…") : String(localized: "Try Again")) {
                        retry(entry)
                    }
                    .buttonStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .disabled(actions.isRetrying(entry))
                    .keyboardShortcut("r", modifiers: .command)
                }
                showAppButton(isPrimary: !isWaiting || actions.retry == nil)
            case .rolledBack:
                if let update = actions.skippableUpdate(entry) {
                    Button(String(localized: "Skip \(entry.fromVersion)")) { actions.skip(update) }
                        .buttonStyle(.primary)
                        .frame(maxWidth: .infinity)
                }
                showAppButton(isPrimary: actions.skippableUpdate(entry) == nil)
            case .succeeded:
                showAppButton(isPrimary: true)
                if actions.backup(entry) != nil {
                    Button(String(localized: "Revert to \(entry.fromVersion)")) { actions.revert(entry) }
                        .buttonStyle(.secondary)
                        .help("Restore the version installed before this update")
                }
            }
        }
    }

    @ViewBuilder
    private func showAppButton(isPrimary: Bool) -> some View {
        let button = Button("Show App") { onShowApp?(entry) }
            .disabled(!canShowApp)
        if isPrimary {
            button.buttonStyle(.primary).frame(maxWidth: .infinity)
        } else {
            button.buttonStyle(.secondary)
        }
    }

    private var hints: [([String], String)] {
        var hints = [(["↑", "↓"], String(localized: "move"))]
        if isFailure, isWaiting, actions.retry != nil { hints.append((["⌘R"], String(localized: "retry"))) }
        hints.append((["↩"], String(localized: "open")))
        return hints
    }
}
