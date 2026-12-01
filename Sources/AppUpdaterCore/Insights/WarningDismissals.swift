import Foundation
import os

/// Stable, persistable identity of a warning's kind, ignoring its associated values.
/// Gatekeeper rejections are split by scope because their severity differs.
public enum WarningCategory: String, Sendable, Hashable, Codable, CaseIterable {
    case intelOnly
    case updateRequiresNewerMacOS
    case appRequiresNewerMacOS
    case unsigned
    case signatureInvalid
    case teamIdentifierChanged
    case notOpenedInLongTime
    case updateNotNotarized
    case appNotNotarized
    case downloadHostChanged
    case managedByVendor
}

extension AppWarning.Kind {
    public var category: WarningCategory {
        switch self {
        case .intelOnly: .intelOnly
        case .updateRequiresNewerMacOS: .updateRequiresNewerMacOS
        case .appRequiresNewerMacOS: .appRequiresNewerMacOS
        case .unsigned: .unsigned
        case .signatureInvalid: .signatureInvalid
        case .teamIdentifierChanged: .teamIdentifierChanged
        case .notOpenedInLongTime: .notOpenedInLongTime
        case .notNotarized(_, let scope): scope == .update ? .updateNotNotarized : .appNotNotarized
        case .downloadHostChanged: .downloadHostChanged
        case .managedByVendor: .managedByVendor
        }
    }

    /// The associated value that identifies *this* occurrence. A change (new required macOS,
    /// new signing team, new download host…) makes a dismissed warning come back.
    /// Values that drift on their own, such as the unused day count, are left out.
    var dismissalDetail: String {
        switch self {
        case .intelOnly, .unsigned, .notOpenedInLongTime, .notNotarized: ""
        case .updateRequiresNewerMacOS(let required), .appRequiresNewerMacOS(let required): required
        case .signatureInvalid(let reason): reason
        case .teamIdentifierChanged(_, let new): new
        case .downloadHostChanged(_, let current): current
        case .managedByVendor(let updaterName): updaterName
        }
    }
}

extension AppWarningEntry {
    /// Key under which a single dismissal is stored: app, kind, installed version and the
    /// identifying detail, so a meaningful change in the situation resurfaces the warning.
    public var dismissalKey: String {
        [app.bundleIdentifier, warning.kind.category.rawValue, app.shortVersion, warning.kind.dismissalDetail]
            .joined(separator: "|")
    }
}

/// Warnings the user dismissed one by one, plus whole categories they chose to hide.
/// Stored in `UserDefaults` as JSON through `RawRepresentable`, so it works with `@AppStorage`.
public struct WarningDismissals: Sendable, Equatable {
    public static let defaultsKey = "insightsWarningDismissals"

    public let entryKeys: Set<String>
    public let hiddenCategories: Set<WarningCategory>

    public init(entryKeys: Set<String> = [], hiddenCategories: Set<WarningCategory> = []) {
        self.entryKeys = entryKeys
        self.hiddenCategories = hiddenCategories
    }

    public var isEmpty: Bool { entryKeys.isEmpty && hiddenCategories.isEmpty }

    public func isDismissed(_ entry: AppWarningEntry) -> Bool {
        hiddenCategories.contains(entry.warning.kind.category) || entryKeys.contains(entry.dismissalKey)
    }

    public func isHidden(_ category: WarningCategory) -> Bool {
        hiddenCategories.contains(category)
    }

    public func dismissing(_ entry: AppWarningEntry) -> WarningDismissals {
        WarningDismissals(entryKeys: entryKeys.union([entry.dismissalKey]), hiddenCategories: hiddenCategories)
    }

    /// Brings one warning back; also un-hides its category so it is actually visible again.
    public func restoring(_ entry: AppWarningEntry) -> WarningDismissals {
        WarningDismissals(
            entryKeys: entryKeys.subtracting([entry.dismissalKey]),
            hiddenCategories: hiddenCategories.subtracting([entry.warning.kind.category])
        )
    }

    public func hiding(_ category: WarningCategory) -> WarningDismissals {
        WarningDismissals(entryKeys: entryKeys, hiddenCategories: hiddenCategories.union([category]))
    }

    public func showing(_ category: WarningCategory) -> WarningDismissals {
        WarningDismissals(entryKeys: entryKeys, hiddenCategories: hiddenCategories.subtracting([category]))
    }

    /// Entries not dismissed individually or by category.
    public func visible(_ entries: [AppWarningEntry]) -> [AppWarningEntry] {
        entries.filter { !isDismissed($0) }
    }
}

// MARK: - Persistence

extension WarningDismissals: RawRepresentable {
    /// Separate Codable payload: encoding `self` inside `rawValue` would recurse through the
    /// standard library's `RawRepresentable` Codable defaults.
    private struct Payload: Codable {
        let entryKeys: [String]
        let hiddenCategories: [String]
    }

    private static let logger = Logger(subsystem: "com.macappupdater", category: "WarningDismissals")

    public init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8) else { return nil }
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            self.init(
                entryKeys: Set(payload.entryKeys),
                hiddenCategories: Set(payload.hiddenCategories.compactMap(WarningCategory.init(rawValue:)))
            )
        } catch {
            Self.logger.error("Discarding unreadable warning dismissals: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    public var rawValue: String {
        let payload = Payload(entryKeys: entryKeys.sorted(), hiddenCategories: hiddenCategories.map(\.rawValue).sorted())
        guard let data = try? JSONEncoder().encode(payload) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension InsightsReport {
    /// Every warning in the report, critical first.
    public var allWarningEntries: [AppWarningEntry] { warningGroups.flatMap(\.entries) }

    /// Warning count after removing what the user dismissed; drives badges and the headline.
    public func visibleWarningCount(_ dismissals: WarningDismissals) -> Int {
        dismissals.visible(allWarningEntries).count
    }
}
