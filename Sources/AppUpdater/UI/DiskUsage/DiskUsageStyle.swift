import MaintenanceCore
import SwiftUI

/// Metrics and colors shared by the Disk Usage table, sunburst and sheets
/// (demo `.disk-grid`, `.thead`, `.drow`, `.sunburst`).
enum DiskUsageStyle {
    /// Selection accent: the app's single blue.
    static let tint = Theme.Palette.brand

    // `.disk-grid`: 352 pt chart column beside the list.
    static let chartColumnWidth: CGFloat = 352
    static let sunburstDiameter: CGFloat = 300

    // `.thead` / `.drow`: 16 · 20 · name · 110 · 70 · 70 · 56, gap 12, padding 0 16 0 18.
    static let checkbox: CGFloat = 16
    static let icon: CGFloat = 20
    static let shareWidth: CGFloat = 110
    static let sizeWidth: CGFloat = 70
    static let filesWidth: CGFloat = 70
    static let actionsWidth: CGFloat = 56
    static let columnGap: CGFloat = 12
    static let rowLeading: CGFloat = 18
    static let rowTrailing: CGFloat = 16
    static let rowHeight: CGFloat = 40
    static let headerHeight: CGFloat = 34
    /// `.drow::after` starts at 66 pt.
    static let dividerInset: CGFloat = 66

    /// Share of the parent, with one decimal below 10%.
    static func percent(_ share: Double) -> String {
        share.formatted(.percent.precision(.fractionLength(share < 0.1 ? 1 : 0)))
    }

    /// Demo `fmtMB()`: "61.4 GB", "3.0 GB", "312 MB".
    static func bytes(_ value: Int64) -> String {
        CleanupFormat.bytes(value)
    }

    /// "157.1 GB" split into the number and its unit, for the sunburst's large figure.
    static func bytesParts(_ value: Int64) -> (number: String, unit: String) {
        let text = bytes(value)
        guard let space = text.lastIndex(where: { $0 == " " || $0 == "\u{00A0}" }) else { return (text, "") }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }

    /// "Smaller files" rows carry a generated name; everything else shows its own.
    static func displayName(_ node: DiskUsageNode) -> String {
        node.kind == .smallFiles ? String(localized: "\(node.fileCount) smaller files") : node.name
    }

    /// The scanned folder reads "Home" when it is the user's home folder, like the demo.
    static func folderTitle(_ node: DiskUsageNode, isScanRoot: Bool) -> String {
        isScanRoot && isHomeFolder(node.url) ? String(localized: "Home") : node.name
    }

    /// A folder the user can step into.
    static func canOpen(_ node: DiskUsageNode) -> Bool {
        node.isFolder && !node.children.isEmpty
    }

    /// Scan roots directly under /Users are someone's home folder.
    static func isHomeFolder(_ url: URL) -> Bool {
        url.standardizedFileURL.path == FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
            || url.deletingLastPathComponent().path == "/Users"
    }

    /// `--ramp-N` for the N-th item, clamped to the last step.
    static func ramp(_ index: Int) -> Color {
        Theme.Palette.ramp[min(max(index, 0), Theme.Palette.ramp.count - 1)]
    }
}
