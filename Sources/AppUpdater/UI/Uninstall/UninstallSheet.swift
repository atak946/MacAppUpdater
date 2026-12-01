import AppKit
import AppUpdaterCore
import SwiftUI

/// Uninstall sheet (demo `#sheet-uninstall`, 540 × 690): dry-run scan → pick items → confirm →
/// Move to Trash → summary.
struct UninstallSheet: View {
    typealias ScanAction = @Sendable () async throws -> UninstallPlan
    typealias UninstallAction = @Sendable (UninstallPlan, Set<URL>) async throws -> UninstallReport

    let app: InstalledApp
    let icon: NSImage
    let scan: ScanAction
    let uninstall: UninstallAction
    /// Optional: offered when the app is running (e.g. `RunningAppTerminator`).
    var quitApp: (@Sendable () async throws -> Void)?
    /// Optional: asks up front whether the app is open, so the "Quit" banner shows before trying.
    var checkRunning: (@Sendable () async -> Bool)?
    /// Called once after an uninstall attempt completed (refresh the app list here).
    var onFinished: (UninstallReport) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .scanning
    @State private var selection: Set<URL> = []
    @State private var isConfirming = false
    @State private var errorMessage: String?
    @State private var appIsRunning = false

    enum Phase {
        case scanning
        case ready(UninstallPlan)
        case trashing(UninstallPlan)
        case finished(UninstallReport)
        case refused(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            UninstallHeader(app: app, icon: icon, result: resultLine, teamIdentifier: integrity?.teamIdentifier)
            banners
            if let plan = activePlan {
                UninstallReclaimSummary(
                    bytes: plan.totalSize(of: selection),
                    selectedCount: selection.count,
                    totalCount: plan.items.count
                )
                .transition(.opacity)
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: 540, height: 690)
        .background(Theme.Palette.canvas)
        .environment(\.isOnBackdrop, false)
        .animation(Theme.Motion.content, value: phaseKey)
        .task { await runScan() }
        .task { if let checkRunning { appIsRunning = await checkRunning() } }
        .alert(confirmationTitle, isPresented: $isConfirming) {
            Button("Cancel", role: .cancel) {}
            Button("Move to Trash", role: .destructive) { Task { await runUninstall() } }
        } message: {
            Text("You can restore them from the Trash until it is emptied.")
        }
    }

    // MARK: Parts

    @ViewBuilder
    private var banners: some View {
        if appIsRunning, !isFinished {
            UninstallBanner(
                symbol: "exclamationmark.triangle",
                tint: Theme.Palette.warning,
                message: Text("\(app.name) is open.").fontWeight(.semibold) + Text(verbatim: " ")
                    + Text("Quit it so its files aren't in use.")
            ) {
                if quitApp != nil {
                    Button("Quit \(app.name)") { Task { await quitAndRetry() } }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        if let errorMessage {
            UninstallBanner(symbol: "exclamationmark.triangle", tint: Theme.Palette.warning, title: errorMessage) {
                EmptyView()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        if let integrity, integrity.signatureProblem != nil || integrity.hasDuplicates {
            UninstallIntegrityBanners(app: app, integrity: integrity)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .scanning:
            UninstallScanningView(appName: app.name)
        case .ready(let plan):
            UninstallItemList(plan: plan, selection: $selection, isDisabled: false, appIcon: icon)
        case .trashing(let plan):
            ZStack {
                UninstallItemList(plan: plan, selection: $selection, isDisabled: true, appIcon: icon)
                    .opacity(0.6)
                UninstallBusyPill()
            }
        case .finished(let report):
            ScrollView { UninstallSummary(report: report) }
                .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        case .refused(let reason):
            EmptyStateView(
                symbol: "lock.fill",
                tint: Theme.Palette.textSecondary,
                title: String(localized: "Can't uninstall this app"),
                message: reason
            )
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
    }

    /// `.sh-foot`
    private var footer: some View {
        HStack(spacing: 8) {
            if isFinished {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            } else {
                Text("Items go to the Trash — nothing is deleted.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Cancel") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isTrashing)
                Button("Move to Trash…") { isConfirming = true }
                    .buttonStyle(.primary(tint: Theme.Palette.danger))
                    .disabled(!isReady || selection.isEmpty)
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.Palette.surface)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    // MARK: State

    private var resultLine: String? {
        guard case .finished(let report) = phase else { return nil }
        return String(localized: "\(CleanupFormat.preciseBytes(report.reclaimedBytes)) moved to the Trash")
    }

    private var integrity: BundleIntegrity? {
        activePlan?.integrity
    }

    /// The plan whose selection is on screen (ready or trashing).
    private var activePlan: UninstallPlan? {
        switch phase {
        case .ready(let plan), .trashing(let plan): plan
        default: nil
        }
    }

    /// Stable identity of the phase, for animating between steps.
    private var phaseKey: Int {
        switch phase {
        case .scanning: 0
        case .ready: 1
        case .trashing: 2
        case .finished: 3
        case .refused: 4
        }
    }

    private var isReady: Bool {
        if case .ready = phase { return true }
        return false
    }

    private var isTrashing: Bool {
        if case .trashing = phase { return true }
        return false
    }

    private var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    private var confirmationTitle: String {
        guard case .ready(let plan) = phase, selection.contains(plan.bundle.url) else {
            return String(localized: "Move \(selection.count) selected item(s) to the Trash?")
        }
        return String(localized: "Move \(app.name) and \(selection.count - 1) related item(s) to the Trash?")
    }

    // MARK: Actions

    private func runScan() async {
        phase = .scanning
        do {
            let plan = try await scan()
            selection = plan.defaultSelection
            phase = .ready(plan)
        } catch {
            phase = .refused(error.localizedDescription)
        }
    }

    private func runUninstall() async {
        guard case .ready(let plan) = phase else { return }
        phase = .trashing(plan)
        errorMessage = nil
        do {
            let report = try await uninstall(plan, selection)
            phase = .finished(report)
            onFinished(report)
        } catch {
            let isRunningError = (error as? UninstallError).map { if case .appIsRunning = $0 { true } else { false } } ?? false
            if isRunningError {
                appIsRunning = true
            } else {
                errorMessage = error.localizedDescription
            }
            phase = .ready(plan)
        }
    }

    private func quitAndRetry() async {
        guard let quitApp else { return }
        do {
            try await quitApp()
            appIsRunning = false
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
