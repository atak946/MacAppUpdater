import AppKit
import AppUpdaterCore
import SwiftUI

/// `.sh-head`: 48 pt icon, "Uninstall <App>" and the bundle ID · Team ID (or the result) below.
struct UninstallHeader: View {
    let app: InstalledApp
    let icon: NSImage
    /// Replaces the identity line once the uninstall finished ("1.41 GB moved to the Trash").
    var result: String?
    /// Team ID from a valid code signature, once the scan has checked it.
    var teamIdentifier: String?

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Uninstall \(app.name)")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                subtitle
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 14, trailing: 24))
    }

    private var subtitle: Text {
        if let result { return Text(result) }
        let identifier = Text(verbatim: app.bundleIdentifier)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundColor(Theme.Palette.textTertiary)
        guard let teamIdentifier else { return identifier }
        return identifier
            + Text(verbatim: " · ")
            + Text("Team ID ")
            + Text(verbatim: teamIdentifier).font(.system(size: 11.5, design: .monospaced)).foregroundColor(Theme.Palette.textTertiary)
    }
}

/// Scanning state: a small spinner, a title and what is being looked for.
struct UninstallScanningView: View {
    let appName: String

    var body: some View {
        VStack(spacing: 6) {
            ProgressView().controlSize(.small)
                .padding(.bottom, 6)
            Text("Looking for related files…")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text("Caches, preferences and support files left behind by \(appName).")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

/// `.sh-banner`: amber callout with a glyph, the message and an optional action.
struct UninstallBanner<Actions: View>: View {
    let symbol: String
    let tint: Color
    let message: Text
    @ViewBuilder var actions: () -> Actions

    init(symbol: String, tint: Color, message: Text, @ViewBuilder actions: @escaping () -> Actions) {
        self.symbol = symbol
        self.tint = tint
        self.message = message
        self.actions = actions
    }

    init(symbol: String, tint: Color, title: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.init(symbol: symbol, tint: tint, message: Text(title), actions: actions)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 16)
                .accessibilityHidden(true)
            message
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions()
                .buttonStyle(.secondary)
                .controlSize(.small)
        }
        .padding(EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 10))
        .background(shape.fill(tint.opacity(0.07)))
        .overlay(shape.strokeBorder(tint.opacity(0.26), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }
}

/// `.sh-sum`: the space the selection frees, large, then the item count.
struct UninstallReclaimSummary: View {
    let bytes: Int64
    let selectedCount: Int
    let totalCount: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(CleanupFormat.preciseBytes(bytes))
                .font(.system(size: 22, weight: .semibold).monospacedDigit())
                .tracking(-0.44)
                .foregroundStyle(selectedCount == 0 ? Theme.Palette.textTertiary : Theme.Palette.textPrimary)
                .contentTransition(.numericText())
            Text("\(selectedCount) of \(totalCount) items selected")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 2, leading: 24, bottom: 12, trailing: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(selectedCount) of \(totalCount) items selected"))
        .accessibilityValue(Text(CleanupFormat.preciseBytes(bytes)))
        .animation(Theme.Motion.content, value: bytes)
    }
}

/// `.done-view`: green check, the space freed and where it went; anything not moved is listed below.
struct UninstallSummary: View {
    let report: UninstallReport

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: report.succeeded ? "checkmark" : "exclamationmark.triangle")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(Circle().fill(tint.opacity(0.12)))
                .accessibilityHidden(true)
            Text(CleanupFormat.preciseBytes(report.reclaimedBytes))
                .font(.system(size: 22, weight: .semibold).monospacedDigit())
                .tracking(-0.44)
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(report.succeeded ? successText : partialText)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
                .fixedSize(horizontal: false, vertical: true)
            if !report.failures.isEmpty {
                failureList.padding(.top, 18)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 56, leading: 24, bottom: 24, trailing: 24))
    }

    private var failureList: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoSectionHead(title: String(localized: "Not moved"), count: report.failures.count)
            ForEach(Array(report.failures.enumerated()), id: \.element.url) { index, failure in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.warning)
                        .frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(failure.url.lastPathComponent)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Text(failure.reason)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .overlay(alignment: .top) {
                    if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 32) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tint: Color { report.succeeded ? Theme.Palette.success : Theme.Palette.warning }

    private var successText: String {
        String(localized: "moved to the Trash. Moved \(report.trashed.count) items — you can restore them from the Trash until it is emptied.")
    }

    private var partialText: String {
        String(localized: "Moved \(report.trashed.count) item(s); \(report.failures.count) could not be moved.")
    }
}

/// Warnings about the bundle's identity (L-11): a bundle ID is only an Info.plist string, so a
/// look-alike app can claim another app's ID and, with it, that app's data in ~/Library.
struct UninstallIntegrityBanners: View {
    let app: InstalledApp
    let integrity: BundleIntegrity

    var body: some View {
        VStack(spacing: 8) {
            if let problem = integrity.signatureProblem {
                UninstallBanner(
                    symbol: "checkmark.seal.trianglebadge.exclamationmark",
                    tint: Theme.Palette.warning,
                    title: String(localized: "The code signature of \(app.name) could not be verified: \(problem)")
                ) { EmptyView() }
            }
            if integrity.hasDuplicates {
                UninstallBanner(
                    symbol: "square.on.square.badge.person.crop",
                    tint: Theme.Palette.warning,
                    title: duplicateMessage
                ) { EmptyView() }
                .help(integrity.duplicateBundles.map(\.path).joined(separator: "\n"))
            }
        }
    }

    private var duplicateMessage: String {
        let names = integrity.duplicateBundles.map(\.lastPathComponent).joined(separator: ", ")
        return String(
            localized: "Another app uses the same bundle ID (\(names)). Related files may belong to it, so only the app is selected."
        )
    }
}

/// `.busy-pill`: "Moving to Trash…" over the dimmed list.
struct UninstallBusyPill: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Moving to Trash…").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.Palette.glass))
        .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 6)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
    }
}
