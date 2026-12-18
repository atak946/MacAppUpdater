import Foundation

/// Parses Android SDK folder names and picks the outdated ones.
enum AndroidSDKVersions {
    /// Marketing names of Android releases by API level, for display only.
    private static let releaseNames: [Int: String] = [
        21: "5.0", 22: "5.1", 23: "6", 24: "7", 25: "7.1", 26: "8", 27: "8.1", 28: "9",
        29: "10", 30: "11", 31: "12", 32: "12L", 33: "13", 34: "14", 35: "15", 36: "16",
    ]
    /// Prefix of platform and system-image folder names, e.g. `android-34`.
    private static let apiFolderPrefix = "android-"

    /// "33.0.2" or "26.1.10909125-rc1" becomes [33, 0, 2] / [26, 1, 10909125]; nil when not numeric.
    static func numericVersion(_ name: String) -> [Int]? {
        let release = name.split(separator: "-", maxSplits: 1).first.map(String.init) ?? name
        let parts = release.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }
    }

    /// "android-34", "android-36-ext17" and "android-37.0" give 34, 36 and 37; codenames give nil.
    static func apiLevel(folderName name: String) -> Int? {
        guard name.hasPrefix(apiFolderPrefix) else { return nil }
        let digits = name.dropFirst(apiFolderPrefix.count).prefix(while: \.isNumber)
        return Int(digits)
    }

    /// "Android 13" for API 33, "Android" when the release name is unknown.
    static func androidName(apiLevel: Int) -> String {
        releaseNames[apiLevel].map { "Android \($0)" } ?? "Android"
    }

    /// Entries whose version is not among the `keep` highest distinct versions.
    /// Entries without a parseable version are never returned.
    static func outdated(_ urls: [URL], keep: Int, version: (URL) -> [Int]?) -> [URL] {
        let versioned = urls.compactMap { url in version(url).map { (url: url, version: $0) } }
        let kept = Set(
            Set(versioned.map(\.version))
                .sorted { $0.lexicographicallyPrecedes($1) }
                .suffix(max(keep, 0))
        )
        return versioned.filter { !kept.contains($0.version) }.map(\.url)
    }
}

extension CleanupItem {
    /// The same item with `lastModified` set, e.g. to a backup or attachment date.
    func withLastModified(_ date: Date?) -> CleanupItem {
        CleanupItem(
            url: url,
            category: category,
            displayName: displayName,
            sizeInBytes: sizeInBytes,
            lastAccessed: lastAccessed,
            ownerBundleIdentifier: ownerBundleIdentifier,
            lastModified: date
        )
    }
}
