import Foundation

/// A VS Code-family extension folder name: `publisher.name-1.2.3` or `publisher.name-1.2.3-darwin-arm64`.
struct VSCodeExtensionFolder: Sendable, Equatable {
    /// Lowercased `publisher.name`, the grouping key (VS Code ids are case-insensitive).
    let identifier: String
    /// `publisher.name` as written in the folder name.
    let displayIdentifier: String
    let version: EditorVersion

    /// Platform suffixes VS Code appends after the version for platform-specific builds.
    private static let platformPrefixes = ["darwin", "linux", "win32", "alpine", "web", "universal"]
    /// A semantic version has at least major.minor.patch.
    private static let minimumVersionComponents = 3

    /// Nil for names that are not `<publisher>.<name>-<version>[-<platform>]`.
    init?(folderName: String) {
        let parts = folderName.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else { return nil }
        // The version is the first dash-separated part (after the id) followed only by a platform suffix.
        guard let index = (1..<parts.count).first(where: { Self.isVersionPosition($0, in: parts) }),
              let version = EditorVersion(parts[index]) else { return nil }
        let id = parts[..<index].joined(separator: "-")
        guard Self.isExtensionIdentifier(id) else { return nil }
        identifier = id.lowercased()
        displayIdentifier = id
        self.version = version
    }

    private static func isVersionPosition(_ index: Int, in parts: [String]) -> Bool {
        guard let version = EditorVersion(parts[index]),
              version.components.count >= minimumVersionComponents else { return false }
        return isPlatformSuffix(parts[(index + 1)...])
    }

    private static func isPlatformSuffix(_ parts: ArraySlice<String>) -> Bool {
        guard let first = parts.first else { return true }
        return parts.count <= 2 && platformPrefixes.contains(first.lowercased())
    }

    /// `publisher.name`: exactly one dot, both sides non-empty.
    private static func isExtensionIdentifier(_ id: String) -> Bool {
        let halves = id.split(separator: ".", omittingEmptySubsequences: false)
        return halves.count == 2 && halves.allSatisfy { !$0.isEmpty }
    }
}

/// The two bookkeeping files VS Code keeps in an extensions folder.
enum VSCodeExtensionManifest {
    /// `extensions.json` entry: the folder each active extension lives in.
    private struct Entry: Decodable {
        let relativeLocation: String?
        let location: Location?

        struct Location: Decodable {
            let path: String?
        }
    }

    /// Folder names VS Code currently uses; nil when `extensions.json` is missing or unreadable.
    static func activeFolderNames(in directory: URL) -> Set<String>? {
        let file = directory.appendingPathComponent("extensions.json")
        guard let data = try? Data(contentsOf: file),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return nil }
        let names = entries.compactMap { entry in
            entry.relativeLocation ?? entry.location?.path.map { URL(fileURLWithPath: $0).lastPathComponent }
        }
        return Set(names)
    }

    /// Folder names VS Code marked as removed in `.obsolete` (`{"<folder>": true}`); empty when missing.
    static func obsoleteFolderNames(in directory: URL) -> Set<String> {
        let file = directory.appendingPathComponent(".obsolete")
        guard let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let names = object.compactMap { key, value in (value as? Bool) == true ? key : nil }
        return Set(names)
    }
}
