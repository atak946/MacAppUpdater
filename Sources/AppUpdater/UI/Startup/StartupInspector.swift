import MaintenanceCore
import SwiftUI

/// The 276 pt inspector: what the selected job is, when it runs, who signed it and where its files live.
struct StartupInspector: View {
    let model: StartupModel
    let item: StartupItem?
    let onRemove: (StartupItem) -> Void

    var body: some View {
        Group {
            if let item, !model.isReading {
                InspectorLayout {
                    hero(item)
                    if let note = StartupInspectorNote(item: item) { note.padding(.bottom, 12) }
                    StartupFacts(item: item)
                    StartupFiles(model: model, item: item)
                } footer: {
                    actions(item)
                    InspectorHints(hints: [
                        (["↑", "↓"], String(localized: "move")),
                        (["space"], String(localized: "on/off")),
                        (["⌘C"], String(localized: "copy")),
                    ])
                }
            } else {
                InspectorEmptyState(
                    symbol: "power",
                    title: model.isReading ? String(localized: "Reading startup items…") : String(localized: "No item selected"),
                    message: String(localized: "Select a startup item to see when it runs, who signed it and where its files are.")
                )
            }
        }
        .frame(maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }

    /// `.insp-hero` with the launchd label in mono under the name.
    private func hero(_ item: StartupItem) -> some View {
        VStack(spacing: 0) {
            StartupItemIcon(
                item: item, icon: model.icon(for: item), size: 64,
                tint: item.isUnsigned ? Theme.Palette.danger : Theme.Palette.textSecondary
            )
            .padding(.bottom, 10)
            Text(item.displayName)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(verbatim: item.label)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 220)
                .padding(.top, 2)
                .help(item.label)
            badge(item).padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private func badge(_ item: StartupItem) -> some View {
        if item.isAppleItem {
            DemoBadge(title: String(localized: "Part of macOS"), tint: Theme.Palette.textSecondary, isMuted: true)
        } else if item.isUnsigned {
            DemoBadge(title: String(localized: "Unsigned"), symbol: "exclamationmark.shield", tint: Theme.Palette.danger)
        } else if item.isMissingExecutable {
            DemoBadge(title: String(localized: "Executable missing"), tint: Theme.Palette.warning)
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ item: StartupItem) -> some View {
        HStack(spacing: 8) {
            if item.isAppleItem {
                revealPlist(item).frame(maxWidth: .infinity)
            } else if item.isMissingExecutable {
                Button { onRemove(item) } label: { Text("Remove…").frame(maxWidth: .infinity) }
                    .buttonStyle(.primary)
                revealPlist(item)
            } else {
                toggleButton(item)
                Button("Reveal") { model.revealInFinder(item) }.buttonStyle(.secondary)
            }
        }
        .disabled(model.isPending(item))
    }

    private func revealPlist(_ item: StartupItem) -> some View {
        Button { model.revealInFinder(item) } label: { Text("Reveal Plist").frame(maxWidth: item.isAppleItem ? .infinity : nil) }
            .buttonStyle(.secondary)
    }

    @ViewBuilder
    private func toggleButton(_ item: StartupItem) -> some View {
        let title = item.isEnabled ? String(localized: "Disable at Login") : String(localized: "Enable at Login")
        let label = Text(verbatim: item.requiresAdmin ? "\(title)…" : title).frame(maxWidth: .infinity)
        if item.isUnsigned && item.isEnabled {
            Button { toggle(item) } label: { label }.buttonStyle(.primary)
        } else {
            Button { toggle(item) } label: { label }.buttonStyle(.secondary)
        }
    }

    private func toggle(_ item: StartupItem) {
        Task { await model.setEnabled(!item.isEnabled, for: item) }
    }
}

/// `.note`: why an unsigned or orphaned job deserves a look.
private struct StartupInspectorNote: View {
    let lead: String
    let text: String

    init?(item: StartupItem) {
        if item.isUnsigned {
            lead = String(localized: "No developer signature.")
            text = String(localized: "macOS can’t tell who made this program or whether it was changed. If you don’t recognize it, switch it off.")
        } else if item.isMissingExecutable && !item.isAppleItem {
            lead = String(localized: "The program is gone.")
            text = item.appName.map { String(localized: "\($0) was removed but left this job behind. launchd tries to start it and fails — removing it is safe.") }
                ?? String(localized: "Its executable was removed but the job was left behind. launchd tries to start it and fails — removing it is safe.")
        } else {
            return nil
        }
    }

    var body: some View {
        (Text(lead).fontWeight(.semibold).foregroundStyle(Theme.Palette.textPrimary) + Text(verbatim: " \(text)"))
            .font(.system(size: 12))
            .lineSpacing(3)
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
    }
}

/// `.kv`: status, kind, trigger, owner, signer and team.
private struct StartupFacts: View {
    let item: StartupItem

    var body: some View {
        VStack(spacing: 7) {
            row(String(localized: "Status")) {
                HStack(spacing: 5) {
                    Circle().fill(item.isEnabled ? Theme.Palette.success : Theme.Palette.textTertiary).frame(width: 6, height: 6)
                    Text(item.isEnabled ? String(localized: "Enabled") : String(localized: "Disabled"))
                }
            }
            row(String(localized: "Kind")) { Text(item.kind.title) }
            row(String(localized: "Runs")) { Text(item.triggerDescription) }
            row(String(localized: "App")) { Text(appText) }
            row(String(localized: "Signed by")) { signedBy }
            if let team = item.signature?.teamID, !item.isAppleItem {
                row(String(localized: "Team ID")) { Text(verbatim: team).font(.system(size: 11.5, design: .monospaced)) }
            }
            if item.requiresAdmin && !item.isAppleItem {
                row(String(localized: "Changing it")) { Text("Needs admin password") }
            }
        }
        .font(.system(size: 12))
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var appText: String {
        if let app = item.appName { return item.isMissingExecutable ? String(localized: "\(app) (removed)") : app }
        return item.isAppleItem ? String(localized: "macOS") : "—"
    }

    @ViewBuilder
    private var signedBy: some View {
        if item.isUnsigned {
            Text("Nobody").foregroundStyle(Theme.Palette.danger)
        } else if item.isMissingExecutable {
            Text(verbatim: "—")
        } else if item.isAppleItem || item.isAppleSigned {
            Text("Apple")
        } else {
            Text(verbatim: item.signerOrganization ?? item.signature?.teamID ?? "—")
        }
    }

    private func row<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            value().foregroundStyle(Theme.Palette.textPrimary).multilineTextAlignment(.trailing)
        }
    }
}

/// `.insp-h` "Files" + `.files`: the plist and executable paths with reveal buttons.
private struct StartupFiles: View {
    let model: StartupModel
    let item: StartupItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Files").font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                Button { model.copyLabel(item) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc").font(.system(size: 10.5))
                        Text("Copy Label")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.brand)
                }
                .buttonStyle(.plain)
                .help(String(localized: "Copy Label (⌘C)"))
            }
            .padding(.top, 14)
            .padding(.bottom, 8)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
            file(String(localized: "Property list"), path: item.plistURL.path, isGone: false) { model.revealInFinder(item) }
            if let executable = item.executableURL {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                file(
                    item.isMissingExecutable ? String(localized: "Executable · not found") : String(localized: "Executable"),
                    path: executable.path, isGone: item.isMissingExecutable
                ) { model.revealExecutable(item) }
            }
        }
        .padding(.bottom, 8)
    }

    private func file(_ label: String, path: String, isGone: Bool, reveal: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 11)).foregroundStyle(Theme.Palette.textTertiary)
                Text(verbatim: path)
                    .font(.system(size: 11, design: .monospaced))
                    .lineSpacing(2)
                    .strikethrough(isGone, color: Theme.Palette.warning.opacity(0.6))
                    .foregroundStyle(isGone ? Theme.Palette.warning : Theme.Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isGone {
                Color.clear.frame(width: 26, height: 1)
            } else {
                HoverIconButton(symbol: "arrow.up.forward.square", help: String(localized: "Reveal in Finder"), action: reveal)
            }
        }
        .padding(.vertical, 6)
    }
}
