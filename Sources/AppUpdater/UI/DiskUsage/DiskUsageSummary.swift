import Foundation
import MaintenanceCore
import SwiftUI

/// The one-sentence summary under the Disk Usage title, with the key values set in medium weight:
/// "Your home folder uses 157 GB across 739,164 files. Library and Developer account for 63% of it."
enum DiskUsageSummary {
    static func text(for folder: DiskUsageNode, isScanRoot: Bool) -> AttributedString {
        let size = DiskUsageStyle.bytes(folder.sizeInBytes)
        let files = folder.fileCount.formatted()
        let first = isScanRoot && DiskUsageStyle.isHomeFolder(folder.url)
            ? String(localized: "Your home folder uses \(size) across \(files) files.")
            : String(localized: "“\(folder.name)” uses \(size) across \(files) files.")
        var emphasized = [size]
        var sentences = [first]
        if let second = leaders(of: folder) {
            sentences.append(second.sentence)
            emphasized += second.names
        }
        return emphasize(emphasized, in: sentences.joined(separator: " "))
    }

    /// "Library and Developer account for 63% of it.", or one name when a single child dominates.
    private static func leaders(of folder: DiskUsageNode) -> (sentence: String, names: [String])? {
        let named = folder.children.filter { $0.kind != .smallFiles && $0.sizeInBytes > 0 }
        guard folder.sizeInBytes > 0, let top = named.first else { return nil }
        let total = Double(folder.sizeInBytes)
        if named.count == 1 || Double(top.sizeInBytes) / total >= 0.5 {
            let share = DiskUsageStyle.percent(Double(top.sizeInBytes) / total)
            return (String(localized: "\(top.name) accounts for \(share) of it."), [top.name])
        }
        let second = named[1]
        let share = DiskUsageStyle.percent(Double(top.sizeInBytes + second.sizeInBytes) / total)
        return (String(localized: "\(top.name) and \(second.name) account for \(share) of it."), [top.name, second.name])
    }

    private static func emphasize(_ values: [String], in text: String) -> AttributedString {
        var result = AttributedString(text)
        var searchStart = result.startIndex
        for value in values where !value.isEmpty {
            guard let range = result[searchStart...].range(of: value) else { continue }
            result[range].foregroundColor = Theme.Palette.textPrimary
            result[range].font = Font.system(size: 13.5, weight: .medium)
            searchStart = range.upperBound
        }
        return result
    }
}
