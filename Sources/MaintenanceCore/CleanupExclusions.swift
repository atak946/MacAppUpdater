import Foundation

/// Paths the user asked never to be suggested for cleanup again ("Don't Suggest Again").
/// Pure value logic; persistence lives in `CleanupExclusionStore`.
public struct CleanupExclusions: Sendable, Hashable {
    /// Canonical absolute paths, sorted.
    public let paths: [String]

    public init(paths: [String] = []) {
        self.paths = Array(Set(paths.filter { !$0.isEmpty })).sorted()
    }

    public var isEmpty: Bool { paths.isEmpty }

    /// True when `url` is an excluded path or lies inside one.
    public func contains(_ url: URL) -> Bool {
        contains(path: url.cleanupCanonicalPath)
    }

    /// True when `path` (already canonical) is an excluded path or lies inside one.
    public func contains(path: String) -> Bool {
        paths.contains { excluded in
            path == excluded || path.hasPrefix(excluded.hasSuffix("/") ? excluded : excluded + "/")
        }
    }

    public func adding(_ url: URL) -> CleanupExclusions {
        CleanupExclusions(paths: paths + [url.cleanupCanonicalPath])
    }

    public func removing(_ path: String) -> CleanupExclusions {
        CleanupExclusions(paths: paths.filter { $0 != path })
    }

    /// `report` without excluded items; groups left empty are dropped, order is kept.
    public func filtering(_ report: CleanupScanReport) -> CleanupScanReport {
        guard !isEmpty else { return report }
        let groups = report.groups.compactMap { group -> CleanupGroup? in
            let kept = group.items.filter { !contains($0.url) }
            return kept.isEmpty ? nil : CleanupGroup(category: group.category, items: kept)
        }
        return CleanupScanReport(groups: groups, scannedAt: report.scannedAt)
    }
}

/// `UserDefaults`-backed exclusion list. Instances over the same defaults and key are consistent,
/// so the Cleanup screen and Settings can each own one.
public final class CleanupExclusionStore: @unchecked Sendable {
    public static let defaultKey = "cleanup.exclusions"

    // UserDefaults is thread-safe; the lock only makes read-modify-write atomic.
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, key: String = CleanupExclusionStore.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    /// The current list.
    public var exclusions: CleanupExclusions {
        lock.withLock { load() }
    }

    /// Excluded canonical paths, sorted.
    public var paths: [String] { exclusions.paths }

    public func isExcluded(_ url: URL) -> Bool { exclusions.contains(url) }

    public func add(_ url: URL) {
        update { $0.adding(url) }
    }

    public func remove(_ path: String) {
        update { $0.removing(path) }
    }

    public func removeAll() {
        lock.withLock { defaults.removeObject(forKey: key) }
    }

    private func update(_ transform: (CleanupExclusions) -> CleanupExclusions) {
        lock.withLock {
            let updated = transform(load())
            defaults.set(updated.paths, forKey: key)
        }
    }

    private func load() -> CleanupExclusions {
        CleanupExclusions(paths: defaults.stringArray(forKey: key) ?? [])
    }
}
