import AppUpdaterCore
import Foundation

/// Outdated Homebrew versions found by `brew cleanup --dry-run`, one cleanup item per formula or cask.
public struct HomebrewOldVersionsSnapshot: Sendable, Hashable {
    public let items: [CleanupItem]

    public init(items: [CleanupItem]) {
        self.items = items
    }
}

/// One outdated version folder, e.g. `/opt/homebrew/Cellar/node/22.1.0`.
public struct HomebrewOldVersion: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case formula, cask
    }

    public let kind: Kind
    public let name: String
    public let versionFolder: URL
    /// Size Homebrew printed ("98.7MB"), used when the folder cannot be measured.
    public let reportedBytes: Int64?

    public init(kind: Kind, name: String, versionFolder: URL, reportedBytes: Int64?) {
        self.kind = kind
        self.name = name
        self.versionFolder = versionFolder
        self.reportedBytes = reportedBytes
    }
}

/// Pure parsing of `brew cleanup --dry-run` output. Real lines look like:
/// `Would remove: /opt/homebrew/Cellar/node/22.1.0 (2,345 files, 98.7MB)`;
/// download-cache, log, broken-link, portable-ruby and `Warning: Skipping` lines are ignored.
public enum HomebrewOldVersionsParser {
    private static let removalPrefix = "Would remove: "
    private static let unitFactors: [String: Double] = [
        "B": 1, "KB": 1024, "MB": 1024 * 1024, "GB": 1024 * 1024 * 1024, "TB": 1024 * 1024 * 1024 * 1024,
    ]

    /// Old version folders directly under `<prefix>/Cellar/<name>/` or `<prefix>/Caskroom/<name>/`.
    public static func parse(_ output: String, installation: HomebrewInstallation) -> [HomebrewOldVersion] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            parseLine(String(line), installation: installation)
        }
    }

    static func parseLine(_ line: String, installation: HomebrewInstallation) -> HomebrewOldVersion? {
        guard line.hasPrefix(removalPrefix) else { return nil }
        let rest = line.dropFirst(removalPrefix.count).trimmingCharacters(in: .whitespaces)
        let (path, details) = splitDetails(rest)
        guard path.hasPrefix("/") else { return nil }
        let folder = URL(fileURLWithPath: path).standardizedFileURL
        guard let match = classify(folder, installation: installation) else { return nil }
        return HomebrewOldVersion(
            kind: match.0, name: match.1, versionFolder: folder, reportedBytes: details.flatMap(parseSize)
        )
    }

    /// Kind and name when `folder` is exactly `<Cellar|Caskroom>/<name>/<version>`; nil otherwise.
    public static func classify(_ folder: URL, installation: HomebrewInstallation) -> (HomebrewOldVersion.Kind, String)? {
        let version = folder.lastPathComponent
        let package = folder.deletingLastPathComponent()
        let root = package.deletingLastPathComponent().standardizedFileURL.path
        let name = package.lastPathComponent
        guard isSafeComponent(version), isSafeComponent(name), HomebrewCLI.isValidFormulaName(name) else { return nil }
        if root == installation.cellar.path { return (.formula, name) }
        if root == installation.caskroom.path { return (.cask, name) }
        return nil
    }

    /// "1,707 files, 34.6MB" or "64B" → bytes (Homebrew prints binary units).
    public static func parseSize(_ details: String) -> Int64? {
        guard let token = details.split(separator: ",").last?.trimmingCharacters(in: .whitespaces) else { return nil }
        let unit = String(token.drop(while: { $0.isNumber || $0 == "." }))
        let number = token.dropLast(unit.count)
        guard let value = Double(number), let factor = unitFactors[unit.uppercased()] else { return nil }
        return Int64(value * factor)
    }

    /// Groups old versions by package, keeping first-seen order.
    public static func grouped(_ versions: [HomebrewOldVersion]) -> [[HomebrewOldVersion]] {
        var order: [String] = []
        var groups: [String: [HomebrewOldVersion]] = [:]
        for version in versions {
            let key = "\(version.kind.rawValue)/\(version.name)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(version)
        }
        return order.compactMap { groups[$0] }
    }

    /// "node — 2 old versions".
    public static func displayName(name: String, versionCount: Int) -> String {
        versionCount == 1 ? "\(name) — 1 old version" : "\(name) — \(versionCount) old versions"
    }

    // MARK: Helpers

    /// "path (details)" → (path, details); a line without details keeps the whole text as path.
    private static func splitDetails(_ text: String) -> (String, String?) {
        guard text.hasSuffix(")"), let open = text.range(of: " (", options: .backwards) else { return (text, nil) }
        let details = text[open.upperBound..<text.index(before: text.endIndex)]
        return (String(text[..<open.lowerBound]), String(details))
    }

    private static func isSafeComponent(_ component: String) -> Bool {
        !component.isEmpty && component != "." && component != ".." && !component.hasPrefix("-")
    }
}
