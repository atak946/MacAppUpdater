import Foundation
import os

/// How long an app's update check has been failing: the first failed check of the current
/// streak and how many checks in a row failed ("Nov 26 · 6 checks").
public struct CheckFailureStreak: Sendable, Hashable, Codable {
    public let since: Date
    public let checks: Int

    public init(since: Date, checks: Int) {
        self.since = since
        self.checks = checks
    }
}

/// Remembers failing checks across runs so Coverage can say "Failing since".
public protocol CheckFailureRecording: Sendable {
    /// Extends the streak of every result with errors and ends it for the others.
    /// Returns the streaks after this check, keyed by bundle identifier.
    func record(_ results: [UpdateCheckResult]) async -> [String: CheckFailureStreak]
    func streaks() async -> [String: CheckFailureStreak]
}

/// UserDefaults-backed JSON map `bundleID → CheckFailureStreak`.
public actor CheckFailureStore: CheckFailureRecording {
    public static let defaultKey = "checkFailureStreaks"

    private let defaults: UserDefaults
    private let key: String
    private let now: @Sendable () -> Date
    private var cache: [String: CheckFailureStreak]?
    private static let logger = Logger(subsystem: "com.macappupdater", category: "CheckFailureStore")

    public init(
        defaults: UserDefaults = .standard,
        key: String = CheckFailureStore.defaultKey,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.key = key
        self.now = now
    }

    public func record(_ results: [UpdateCheckResult]) -> [String: CheckFailureStreak] {
        let current = now()
        let existing = load()
        let failing = results.filter { !$0.errors.isEmpty }.map(\.app.bundleIdentifier)
        let updated = Dictionary(
            failing.map { id in
                let streak = existing[id].map { CheckFailureStreak(since: $0.since, checks: $0.checks + 1) }
                    ?? CheckFailureStreak(since: current, checks: 1)
                return (id, streak)
            },
            uniquingKeysWith: { first, _ in first }
        )
        save(updated)
        return updated
    }

    public func streaks() -> [String: CheckFailureStreak] {
        load()
    }

    private func load() -> [String: CheckFailureStreak] {
        if let cache { return cache }
        let decoded = defaults.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([String: CheckFailureStreak].self, from: $0) } ?? [:]
        cache = decoded
        return decoded
    }

    private func save(_ streaks: [String: CheckFailureStreak]) {
        cache = streaks
        do {
            defaults.set(try JSONEncoder().encode(streaks), forKey: key)
        } catch {
            Self.logger.error("Cannot save check failures: \(error.localizedDescription, privacy: .public)")
        }
    }
}
