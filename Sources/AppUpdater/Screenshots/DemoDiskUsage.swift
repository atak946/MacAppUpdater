import Foundation
import MaintenanceCore

/// The demo's home folder (`DISK` in docs/ideas/ui-redesign/3-premium-mac.html) as a size tree for the
/// Disk Usage screenshot: eight top-level items with their largest subfolders. Nothing is read from disk.
struct DemoDiskUsageScanner: DiskUsageScanning {
    private static let gigabyte = 1_000_000_000.0

    /// One top-level item: name, size in GB, file count, whether it could only partly be read, and
    /// its subfolders in GB. A nil subfolder name is the folded "smaller files" rest.
    private struct Entry {
        let name: String
        let kind: DiskUsageNode.Kind
        let gigabytes: Double
        let files: Int
        var isPartial = false
        var kids: [(String?, Double)] = []
    }

    private static let entries: [Entry] = [
        Entry(name: "Library", kind: .folder, gigabytes: 61.4, files: 412_830, isPartial: true, kids: [
            ("Containers", 22.1), ("Application Support", 18.6), ("Caches", 9.8), ("Developer", 6.4), (nil, 4.5),
        ]),
        Entry(name: "Developer", kind: .folder, gigabytes: 38.2, files: 296_114, kids: [
            ("Xcode DerivedData", 14.6), ("CoreSimulator", 9.1), ("mac-app-updater", 5.8), ("npm cache", 4.3), (nil, 4.4),
        ]),
        Entry(name: "Movies", kind: .folder, gigabytes: 24.7, files: 312, kids: [
            ("Final Cut Projects", 18.2), ("Screen Recordings", 6.5),
        ]),
        Entry(name: "Downloads", kind: .folder, gigabytes: 12.9, files: 1_284, kids: [
            ("Installers", 7.4), ("Archives", 3.1), (nil, 2.4),
        ]),
        Entry(name: "Pictures", kind: .folder, gigabytes: 9.6, files: 18_402, isPartial: true, kids: [
            ("Photos Library", 8.9), (nil, 0.7),
        ]),
        Entry(name: "Documents", kind: .folder, gigabytes: 4.1, files: 7_915),
        // The demo counts files inside folders only, so the disk image adds none to the 739,164 total.
        Entry(name: "ubuntu-24.04-desktop-arm64.iso", kind: .file, gigabytes: 3.2, files: 0),
        Entry(name: ".Trash", kind: .folder, gigabytes: 3.0, files: 2_307),
    ]

    func scan(
        _ root: URL,
        progress: @escaping @Sendable (DiskUsageScanProgress) -> Void
    ) async throws -> DiskUsageNode {
        let children = Self.entries.map { Self.node(for: $0, in: root) }
        return DiskUsageNode(
            url: root, name: root.lastPathComponent, kind: .folder,
            sizeInBytes: children.reduce(0) { $0 + $1.sizeInBytes },
            fileCount: children.reduce(0) { $0 + $1.fileCount },
            children: children, isPartial: true
        )
    }

    private static func node(for entry: Entry, in root: URL) -> DiskUsageNode {
        let url = root.appendingPathComponent(entry.name)
        return DiskUsageNode(
            url: url, name: entry.name, kind: entry.kind, sizeInBytes: bytes(entry.gigabytes), fileCount: entry.files,
            children: kids(of: entry, at: url), isPartial: entry.isPartial
        )
    }

    /// Subfolders get file counts in proportion to their size; the last one takes the rounding rest.
    private static func kids(of entry: Entry, at url: URL) -> [DiskUsageNode] {
        var remaining = entry.files
        return entry.kids.enumerated().map { index, kid in
            let (name, gigabytes) = kid
            let isLast = index == entry.kids.count - 1
            let files = isLast ? remaining : Int(Double(entry.files) * gigabytes / entry.gigabytes)
            remaining -= files
            guard let name else {
                return DiskUsageNode(url: url, name: "", kind: .smallFiles, sizeInBytes: bytes(gigabytes), fileCount: files)
            }
            return DiskUsageNode(
                url: url.appendingPathComponent(name), name: name, kind: .folder,
                sizeInBytes: bytes(gigabytes), fileCount: files
            )
        }
    }

    private static func bytes(_ gigabytes: Double) -> Int64 {
        Int64((gigabytes * gigabyte).rounded())
    }

    /// The demo checks Developer and Movies; call after the scan so the selection bar, the accent
    /// segments and "Inside Developer" show like the demo.
    @MainActor
    static func applyDemoSelection(to model: DiskUsageModel) {
        let picked: Set<String> = ["Developer", "Movies"]
        for node in model.current?.children ?? [] where picked.contains(node.name) {
            model.toggleSelection(node)
        }
    }
}
