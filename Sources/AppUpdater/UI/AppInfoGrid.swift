import AppUpdaterCore
import SwiftUI

// MARK: - Info grid

/// Inspector "Details": `.kv` groups for the bundle, its update source and its location.
/// Labels are secondary on the left, values right-aligned; a nil value pulses while it loads.
struct AppInfoGrid: View {
    let app: InstalledApp
    let details: AppDetails?
    /// Result of the last update check; nil before the first check.
    let result: UpdateCheckResult?
    /// "Released …" / "First seen …" for the available update, if any.
    var releaseDate: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            group(isFirst: true) {
                row("Version", app.shortVersion)
                row("Build", app.buildVersion ?? app.shortVersion)
                row("Size", details.map { $0.sizeInBytes?.formatted(.byteCount(style: .file)) ?? "—" }, skeleton: 56)
                row("Modified", details.map { $0.modifiedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—" })
                row("Requires", details.map { $0.minimumSystemVersion.map { "macOS \($0)" } ?? "—" }, skeleton: 56)
                row("Architecture", details.map(architectureText), tint: isIntelOnly ? Theme.Palette.warning : nil)
                row("Category", details.map { $0.category.map(Self.categoryName) ?? "—" })
                row("Signed by", details.map(signatureText), tint: isUnsigned ? Theme.Palette.warning : nil, skeleton: 130)
            }
            group {
                row("Source", sourceText, tint: hasFailedCheck ? Theme.Palette.warning : nil)
                if let releaseDate {
                    row("Update", releaseDate)
                }
            }
            group {
                row("Location", app.url.path, isMonospaced: true)
                if let copyright = details?.copyright {
                    row("Copyright", copyright)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `.kv`: 7 pt row gap, 14 pt vertical padding, hairline on top except for the first.
    private func group(isFirst: Bool = false, @ViewBuilder _ rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            rows()
        }
        .padding(.top, isFirst ? 2 : 14)
        .padding(.bottom, 14)
        .overlay(alignment: .top) {
            if !isFirst { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
    }

    /// A nil value means "still loading".
    private func row(
        _ label: LocalizedStringKey, _ value: String?, tint: Color? = nil,
        isMonospaced: Bool = false, skeleton: CGFloat = 92
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize()
            Group {
                if let value {
                    Text(value)
                        .font(isMonospaced ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
                        .lineSpacing(isMonospaced ? 2 : 0)
                        .foregroundStyle(tint ?? Theme.Palette.textPrimary)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                } else {
                    AppInfoSkeleton(width: skeleton)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .animation(Theme.Motion.content, value: value)
    }

    private var isIntelOnly: Bool { details?.executableArchitectures == ["x86_64"] }

    private var isUnsigned: Bool {
        if case .unsigned? = details?.signature { return true }
        return false
    }

    private var hasFailedCheck: Bool {
        guard let result else { return false }
        return result.matchedSource == nil && !result.errors.isEmpty
    }

    private func architectureText(_ details: AppDetails) -> String {
        if details.executableArchitectures.isEmpty { return "—" }
        if isIntelOnly { return String(localized: "Intel only (x86_64)") }
        return details.executableArchitectures.joined(separator: ", ")
    }

    /// "public.app-category.developer-tools" → "Developer Tools".
    static func categoryName(_ identifier: String) -> String {
        let prefix = "public.app-category."
        guard identifier.hasPrefix(prefix) else { return identifier }
        return identifier.dropFirst(prefix.count)
            .split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    private func signatureText(_ details: AppDetails) -> String {
        switch details.signature {
        case .signed(let team): String(localized: "Team \(team)")
        case .unsigned: String(localized: "Not signed / ad-hoc")
        case .launcher(let target): String(localized: "Launcher for \(target)")
        case .apple: String(localized: "Apple")
        }
    }

    private var sourceText: String {
        guard let result else { return String(localized: "Not checked yet") }
        guard let kind = result.matchedSource else {
            return result.errors.isEmpty
                ? String(localized: "No known source")
                : String(localized: "Check failed (\(result.errors.count) error(s))")
        }
        let latest = result.latestVersion.map { String(localized: " — latest \($0)") } ?? ""
        switch kind {
        case .sparkle: return "Sparkle — \(app.sparkleFeedURL?.host() ?? String(localized: "feed"))\(latest)"
        default: return "\(kind.displayName)\(latest)"
        }
    }
}

/// `.skel`: pulsing placeholder shown while a value loads, instead of a spinner.
struct AppInfoSkeleton: View {
    var width: CGFloat = 92

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    var body: some View {
        Capsule()
            .fill(Theme.Palette.sunken)
            .frame(width: width, height: 9)
            .opacity(isDimmed ? 0.45 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { isDimmed = true }
            }
            .accessibilityLabel(Text("Loading"))
    }
}
