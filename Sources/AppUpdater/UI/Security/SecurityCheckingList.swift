import MaintenanceCore
import SwiftUI

/// First run and "Check Again": every check with its progress, then the permissions audit.
struct SecurityCheckingList: View {
    let model: SecurityModel

    private var kinds: [SecurityCheckKind] { SecurityCheckKind.displayOrder }
    private var doneCount: Int { model.finishedChecks.count + (model.isPermissionsAuditDone ? 1 : 0) }
    private var total: Int { kinds.count + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Security"), summary: summary)
            progressBar
                .padding(.horizontal, 28)
                .padding(.top, 14)
            VStack(spacing: 0) {
                ForEach(Array(kinds.enumerated()), id: \.element) { index, kind in
                    row(
                        title: kind.title, glyph: kind.glyph,
                        state: model.finishedChecks.contains(kind) ? .done : model.isChecking ? .running : .waiting,
                        showsSeparator: index > 0
                    )
                }
                row(
                    title: String(localized: "App permissions"), glyph: "hand.raised",
                    state: model.isPermissionsAuditDone ? .done : model.finishedChecks.count == kinds.count ? .running : .waiting,
                    showsSeparator: true
                )
            }
            .demoCard()
            .padding(.horizontal, 20)
            .padding(.top, 18)
        }
    }

    private var summary: Text {
        Text("Checking your Mac… ")
            + Text("\(min(doneCount + 1, total)) of \(total)").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
            + Text(" — disk encryption, the firewall, malware protection, updates, screen lock and which apps can use your camera, files and more.")
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Palette.track)
                Capsule()
                    .fill(Theme.Palette.brand)
                    .frame(width: proxy.size.width * CGFloat(doneCount) / CGFloat(total))
                    .animation(Theme.Motion.content, value: doneCount)
            }
        }
        .frame(height: 4)
    }

    private enum RowState { case done, running, waiting }

    private func row(title: String, glyph: String, state: RowState, showsSeparator: Bool) -> some View {
        HStack(spacing: 12) {
            Group {
                switch state {
                case .done:
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.Palette.success)
                case .running: ProgressView().controlSize(.mini)
                case .waiting: Color.clear
                }
            }
            .frame(width: 14)
            DemoGlyph(symbol: glyph, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(subtitle(state, isPermissions: glyph == "hand.raised"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(minHeight: 44)
        .opacity(state == .waiting ? 0.45 : 1)
        .overlay(alignment: .top) { if showsSeparator { DemoRowSeparator(leading: 68) } }
    }

    private func subtitle(_ state: RowState, isPermissions: Bool) -> String {
        switch state {
        case .done: String(localized: "Checked")
        case .running: isPermissions ? String(localized: "Reading the privacy database…") : String(localized: "Checking…")
        case .waiting: String(localized: "Waiting")
        }
    }
}

/// `.fda`: asks for Full Disk Access so the privacy database can be read.
struct SecurityFullDiskAccessCard: View {
    let model: SecurityModel

    private static let privacyURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(alignment: .top, spacing: 14) {
            DemoGlyph(symbol: "lock", size: 40, tint: Theme.Palette.warning)
            VStack(alignment: .leading, spacing: 0) {
                Text("Full Disk Access needed to list app permissions").font(.system(size: 13.5, weight: .semibold))
                Text("macOS keeps privacy permissions in a protected database. Grant access, then come back — App Updater reads the list as soon as you return.")
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(maxWidth: 470, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                    .padding(.bottom, 10)
                steps.padding(.bottom, 12)
                HStack(spacing: 8) {
                    Button("Open Privacy Settings…") { model.openSettings(Self.privacyURL) }.buttonStyle(.primary)
                    Button("Check Again", action: model.refreshPermissions).buttonStyle(.secondary)
                    Text("Waiting for access…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .padding(.leading, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(shape.fill(Theme.Palette.warning.opacity(0.06)))
        .background(shape.fill(Theme.Palette.card))
        .overlay(shape.strokeBorder(Theme.Palette.warning.opacity(0.3), lineWidth: 0.5))
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(stepTexts.enumerated()), id: \.offset) { index, text in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(index + 1).").monospacedDigit()
                    Text(SecurityMarkdown.attributed(text, size: 12))
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textSecondary)
    }

    private var stepTexts: [String] {
        [
            String(localized: "Click **Open Privacy Settings…**"),
            String(localized: "Switch on **App Updater** under Full Disk Access."),
            String(localized: "Come back here. Nothing else to do."),
        ]
    }
}

/// Full Disk Access is granted, yet macOS keeps the privacy database closed to apps.
struct SecurityPermissionsUnavailableCard: View {
    let model: SecurityModel

    private static let privacyURL = URL(string: "x-apple.systempreferences:com.apple.preference.security")

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(alignment: .top, spacing: 14) {
            DemoGlyph(symbol: "lock.shield", size: 40, tint: Theme.Palette.textSecondary)
            VStack(alignment: .leading, spacing: 0) {
                Text("This version of macOS doesn't share app permissions").font(.system(size: 13.5, weight: .semibold))
                Text("App Updater has Full Disk Access, but macOS now keeps the privacy database closed to every app. Review permissions in Privacy & Security instead.")
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(maxWidth: 470, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                    .padding(.bottom, 12)
                Button("Open Privacy & Security…") { model.openSettings(Self.privacyURL) }.buttonStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(shape.fill(Theme.Palette.card))
        .overlay(shape.strokeBorder(Theme.Palette.controlLine, lineWidth: 0.5))
    }
}
