import Foundation

/// Detects Full Disk Access by trying to read locations only it unlocks.
///
/// A single path is not enough: macOS 27 moved the per-user TCC database out of
/// `~/Library/Application Support/com.apple.TCC`, so its absence no longer means "no access".
public enum FullDiskAccessProbe {
    /// Folders and files macOS guards with Full Disk Access. Any one readable means access is granted.
    static func candidates(home: URL) -> [URL] {
        [
            home.appending(path: "Library/Application Support/com.apple.TCC/TCC.db"),
            URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db"),
            home.appending(path: "Library/Safari/CloudTabs.db"),
            home.appending(path: "Library/Mail"),
            home.appending(path: "Library/Messages"),
            home.appending(path: "Library/Suggestions"),
            home.appending(path: "Library/Containers/com.apple.stocks"),
            home.appending(path: "Library/HomeKit"),
        ]
    }

    public static var isGranted: Bool {
        isGranted(candidates: candidates(home: FileManager.default.homeDirectoryForCurrentUser))
    }

    static func isGranted(candidates: [URL]) -> Bool {
        candidates.contains(where: canRead)
    }

    /// Opens the item for real: `isReadableFile` reports POSIX bits and misses TCC denials on folders.
    static func canRead(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return false }
        if isDirectory.boolValue {
            return (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        try? handle.close()
        return true
    }
}
