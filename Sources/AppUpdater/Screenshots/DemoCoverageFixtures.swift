import AppKit
import AppUpdaterCore
import SwiftUI

/// The Coverage / Excluded demo's data (docs/ideas/ui-redesign/pages/coverage.html): 48 apps, 41 tracked
/// by six sources, 3 without a source, 2 failed checks, 3 ignored and 8 exclusion rules. Render-only,
/// injected through `\.coverageDemoData`; nothing here touches the real view model.
@MainActor
enum DemoCoverageFixtures {
    private typealias Entry = (name: String, version: String)

    private static let sources: [(UpdateSourceKind, [Entry])] = [
        (.sparkle, [("Raycast", "1.86.1"), ("Warp", "2024.11.19"), ("AltTab", "7.17.0"), ("AlDente", "1.29"),
                    ("DockDoor Pro", "1.6.2"), ("Elmedia Player", "8.19"), ("App Updater", "2.4.0"),
                    ("Rectangle", "0.84"), ("Stats", "2.11.21"), ("Hidden Bar", "1.9"), ("Kap", "3.6.0")]),
        (.homebrew, [("Bitwarden", "2024.11.0"), ("DBeaver", "24.3.0"), ("Blender", "4.3.0"),
                     ("Android Studio", "2024.2.1"), ("DataGrip", "2024.3"), ("Termius", "9.8.4"), ("AnyDesk", "8.1.0"),
                     ("AdGuard", "2.16.1"), ("Firefox", "133.0"), ("Docker", "4.36.0")]),
        (.vendor, [("Google Chrome", "131.0.6778.86"), ("Microsoft Word", "16.91"), ("Microsoft Excel", "16.91"),
                   ("Microsoft Outlook", "16.91"), ("Zoom", "6.3.0"), ("Sublime Text", "Build 4189"),
                   ("Spotify", "1.2.50.335"), ("Parallels Desktop", "20.1.1")]),
        (.electron, [("Notion", "4.2.1"), ("Postman", "11.19.0"), ("Visual Studio Code", "1.95.1"),
                     ("GitHub Desktop", "3.4.12"), ("Slack", "4.41.105"), ("Discord", "0.0.330")]),
        (.appStore, [("Xcode", "16.2"), ("Keynote", "14.2"), ("WhatsApp", "24.23.79")]),
        (.github, [("Ice", "0.11.12"), ("Wave", "0.9.3")]),
    ]

    /// Demo bundle ids where a row shows them; the rest are derived from the name.
    private static let bundleIDs: [String: String] = [
        "Kiri": "app.kiri.desktop", "Sideloadly": "io.sideloadly.sideloadly",
        "Remote Desktop Manager": "com.devolutions.remotedesktopmanager", "SoapUI": "com.smartbear.soapui",
        "LM Studio": "ai.elementlabs.lmstudio", "Ivanti Secure Access": "net.pulsesecure.Pulse-Secure",
        "Logi Options+": "com.logi.optionsplus", "OneDrive": "com.microsoft.OneDrive", "Zoom": "us.zoom.xos",
        "Microsoft Excel": "com.microsoft.Excel", "Parallels Desktop": "com.parallels.desktop.console",
        "Xcode": "com.apple.dt.Xcode",
    ]

    private static let adobeBundleID = "com.adobe.acc.AdobeCreativeCloud"
    private static let ignoredNames = ["Ivanti Secure Access", "Logi Options+", "OneDrive"]

    static func data(now: Date = Date()) -> CoverageData {
        let results = checkResults()
        let ignored = Set(ignoredNames.map(bundleID) + [adobeBundleID])
        let report = CoverageReport(results: results, ignoredBundleIdentifiers: ignored)
        let icons = Dictionary(results.map { ($0.app.bundleIdentifier, DemoLetterIcon.image(for: $0.app.name)) }) { first, _ in first }
        let checkedAt = Calendar.current.date(bySettingHour: 8, minute: 2, second: 0, of: now) ?? now
        return CoverageData(
            report: report,
            rules: rules(),
            checkedAt: checkedAt,
            checkDuration: 14,
            isLoading: false,
            appCount: results.count,
            iconLookup: { icons[$0] },
            latestVersion: { _ in nil },
            availableUpdate: { _ in nil },
            details: { app in details(for: app) },
            failureStreak: { failureStreaks(now: now)[$0] },
            fallbacks: { id in results.first { $0.app.bundleIdentifier == id }?.fallbackSources ?? [] }
        )
    }

    private static func checkResults() -> [UpdateCheckResult] {
        var results: [UpdateCheckResult] = sources.flatMap { kind, entries in
            entries.map {
                UpdateCheckResult(
                    app: app($0.name, $0.version, appStore: kind == .appStore), matchedSource: kind, update: nil,
                    // Demo inspector: "Fallbacks · Homebrew cask", "—" for Homebrew itself.
                    fallbackSources: kind == .homebrew ? [] : [.homebrew]
                )
            }
        }
        let untracked: [Entry] = [("Kiri", "2.3.0"), ("Sideloadly", "0.60.0"), ("Remote Desktop Manager", "2024.3.12")]
            + [("Ivanti Secure Access", "22.7"), ("Logi Options+", "1.84"), ("OneDrive", "24.211")]
        results += untracked.map { UpdateCheckResult(app: app($0.name, $0.version), matchedSource: nil, update: nil) }
        results.append(UpdateCheckResult(
            app: app("SoapUI", "5.10.0"), matchedSource: nil, update: nil,
            errors: ["vendor: soapui.org/downloads/latest returned 404 Not Found"]
        ))
        results.append(UpdateCheckResult(
            app: app("LM Studio", "0.3.5"), matchedSource: .homebrew, latestVersion: "0.3.5", update: nil,
            errors: ["electron: Timed out after 15 s waiting for releases.lmstudio.ai"]
        ))
        return results
    }

    /// Demo "Failing since": SoapUI since Nov 26 (6 checks), LM Studio since today (1 check).
    private static func failureStreaks(now: Date) -> [String: CheckFailureStreak] {
        let fiveDaysAgo = Calendar.current.date(byAdding: .day, value: -5, to: now) ?? now
        return [
            bundleID("SoapUI"): CheckFailureStreak(since: fiveDaysAgo, checks: 6),
            bundleID("LM Studio"): CheckFailureStreak(since: now, checks: 1),
        ]
    }

    private static func rules() -> [ExcludedRule] {
        [
            ExcludedRule(kind: .ignored, bundleID: bundleID("Ivanti Secure Access"), name: "Ivanti Secure Access",
                         rule: "All versions", isManaged: true),
            ExcludedRule(kind: .ignored, bundleID: bundleID("Logi Options+"), name: "Logi Options+", rule: "All versions"),
            ExcludedRule(kind: .ignored, bundleID: bundleID("OneDrive"), name: "OneDrive", rule: "All versions"),
            ExcludedRule(kind: .ignored, bundleID: adobeBundleID, name: nil, rule: "All versions"),
            ExcludedRule(kind: .skipped, bundleID: bundleID("Zoom"), name: "Zoom", rule: "Skipping 6.3.1",
                         detail: "6.3.2 or later will show up"),
            ExcludedRule(kind: .skipped, bundleID: bundleID("Microsoft Excel"), name: "Microsoft Excel",
                         rule: "Skipping 16.92", detail: "16.93 or later will show up"),
            ExcludedRule(kind: .ceiling, bundleID: bundleID("Parallels Desktop"), name: "Parallels Desktop",
                         rule: "Staying on 20.x", detail: "21.0.1 held back", isDetailWarning: true),
            ExcludedRule(kind: .ceiling, bundleID: bundleID("Xcode"), name: "Xcode", rule: "Staying on 16.x",
                         detail: "26.1 held back", isDetailWarning: true),
        ]
    }

    private static func bundleID(_ name: String) -> String {
        bundleIDs[name] ?? "com.example." + name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func app(_ name: String, _ version: String, appStore: Bool = false) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: bundleID(name), name: name,
            url: URL(fileURLWithPath: "/Applications/\(name).app"),
            shortVersion: version, buildVersion: nil, sparkleFeedURL: nil, isFromAppStore: appStore
        )
    }

    private static let sizes: [String: (Int64, [String])] = [
        "Kiri": (184_000_000, ["arm64"]),
        "Sideloadly": (62_000_000, ["arm64", "x86_64"]),
        "Remote Desktop Manager": (412_000_000, ["arm64", "x86_64"]),
    ]

    private static func details(for app: InstalledApp) -> AppDetails? {
        guard let size = sizes[app.name] else { return nil }
        return AppDetails(
            sizeInBytes: size.0, modifiedAt: nil, minimumSystemVersion: nil, copyright: nil, category: nil,
            executableArchitectures: size.1, signature: .apple
        )
    }
}

/// A plain generated icon: a gradient squircle with the app's initial. Generic, never a vendor's logo.
@MainActor
private enum DemoLetterIcon {
    private static let palette: [(Color, Color)] = [
        (.blue, .indigo), (.orange, .red), (.green, .teal), (.purple, .pink),
        (.gray, .black), (.cyan, .blue), (.yellow, .orange), (.mint, .green),
    ]

    static func image(for name: String) -> NSImage {
        let index = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % palette.count
        let colors = palette[index]
        let art = ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(10)
            Text(String(name.prefix(1)))
                .font(.system(size: 58, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: 128, height: 128)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 2
        return renderer.nsImage ?? NSImage(size: NSSize(width: 128, height: 128))
    }
}
