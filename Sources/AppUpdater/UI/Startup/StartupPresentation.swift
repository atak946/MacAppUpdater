import MaintenanceCore
import SwiftUI

// MARK: - Kind

extension StartupItemKind {
    var title: String {
        switch self {
        case .userAgent: String(localized: "User Agent")
        case .globalAgent: String(localized: "Global Agent")
        case .daemon: String(localized: "Daemon")
        }
    }

    var symbol: String {
        switch self {
        case .userAgent: "person.fill"
        case .globalAgent: "person.2.fill"
        case .daemon: "gearshape.2.fill"
        }
    }
}

// MARK: - Item text

extension StartupItem {
    /// The owning app's name for signed jobs. Jobs nobody vouches for (unsigned, or whose program is
    /// gone) show the program itself, so the name says what actually runs ("ARMDCHelper").
    var displayName: String {
        if let appName, !isUnsigned, !isMissingExecutable { return appName }
        if let program = executableURL?.deletingPathExtension().lastPathComponent, !program.isEmpty { return program }
        return label.split(separator: ".").last.map(String.init) ?? label
    }

    /// No signature could be read because the executable isn't there (or couldn't be inspected).
    var isMissingExecutable: Bool { signature == nil }

    /// When launchd starts the job, e.g. "At login · Kept alive · Every 1 hr".
    var triggerDescription: String {
        var parts: [String] = []
        if runAtLoad { parts.append(String(localized: "At login")) }
        if keepAlive { parts.append(String(localized: "Kept alive")) }
        switch schedule {
        case .interval(let seconds):
            let formatted = Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated))
            parts.append(String(localized: "Every \(formatted)"))
        case .calendar:
            parts.append(String(localized: "On a schedule"))
        case nil:
            break
        }
        return parts.isEmpty ? String(localized: "On demand") : parts.joined(separator: " · ")
    }

    var matchesSearchFields: [String] {
        [label, displayName, appName ?? "", executableURL?.path ?? ""]
    }

    /// "Developer ID Application: Google LLC (EQHXZ8M8AV)" → "Google LLC".
    var signerOrganization: String? {
        guard var name = signature?.signerName, !name.isEmpty else { return nil }
        if let colon = name.firstIndex(of: ":") { name = String(name[name.index(after: colon)...]) }
        if let paren = name.lastIndex(of: "("), name.hasSuffix(")") { name = String(name[..<paren]) }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Glyph shown when the job has no app icon: gears for macOS jobs, a package for everything else.
    var glyphSymbol: String { isAppleItem ? "gearshape.2" : "shippingbox" }
}

// MARK: - Signer cell

/// `.signer`: Apple / Team ID / Unsigned / Missing; color only where it means something.
struct StartupSignerPill: View {
    let item: StartupItem

    var body: some View {
        if let signature = item.signature {
            if signature.isApple || item.isAppleItem && signature.isSigned {
                label(String(localized: "Apple"), symbol: "checkmark.seal", tint: Theme.Palette.textSecondary)
                    .help(signature.signerName ?? "Software Signing")
            } else if signature.isSigned {
                label(signature.teamID ?? String(localized: "Signed"), symbol: "checkmark.seal",
                      tint: Theme.Palette.textSecondary, isMono: signature.teamID != nil)
                    .help(item.signerOrganization ?? "")
            } else {
                label(String(localized: "Unsigned"), symbol: "exclamationmark.triangle", tint: Theme.Palette.danger, weight: .medium)
                    .help(String(localized: "No developer signature (unsigned or ad-hoc signed)."))
            }
        } else {
            label(String(localized: "Missing"), symbol: "questionmark.circle", tint: Theme.Palette.warning, weight: .medium)
                .help(String(localized: "The executable could not be found or inspected."))
        }
    }

    private func label(
        _ title: String, symbol: String, tint: Color, weight: Font.Weight = .regular, isMono: Bool = false
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .medium))
            Text(title)
                .font(isMono ? .system(size: 11.5, design: .monospaced) : .system(size: 12, weight: weight))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(tint)
    }
}

// MARK: - Filter & sort

enum StartupFilter: String, CaseIterable, Identifiable {
    case all, agents, daemons, disabled, unsigned

    var id: Self { self }

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .agents: String(localized: "Agents")
        case .daemons: String(localized: "Daemons")
        case .disabled: String(localized: "Disabled")
        case .unsigned: String(localized: "Unsigned")
        }
    }

    func matches(_ item: StartupItem) -> Bool {
        switch self {
        case .all: true
        case .agents: item.kind.isAgent
        case .daemons: item.kind == .daemon
        case .disabled: !item.isEnabled
        case .unsigned: item.isUnsigned
        }
    }
}

enum StartupSort: String, CaseIterable, Identifiable {
    case name, app, kind

    var id: Self { self }

    var title: String {
        switch self {
        case .name: String(localized: "Name")
        case .app: String(localized: "App")
        case .kind: String(localized: "Kind")
        }
    }

    func areInIncreasingOrder(_ lhs: StartupItem, _ rhs: StartupItem) -> Bool {
        switch self {
        case .name:
            break
        case .app:
            // Items without an owner sort last.
            let (left, right) = (lhs.appName ?? "\u{FFFF}", rhs.appName ?? "\u{FFFF}")
            if left != right { return left.localizedStandardCompare(right) == .orderedAscending }
        case .kind:
            let order = StartupItemKind.allCases
            let (left, right) = (order.firstIndex(of: lhs.kind) ?? 0, order.firstIndex(of: rhs.kind) ?? 0)
            if left != right { return left < right }
        }
        return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
    }
}
