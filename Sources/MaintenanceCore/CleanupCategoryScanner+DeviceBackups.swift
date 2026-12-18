import Foundation

extension CleanupLocations {
    /// Finder/iTunes iPhone and iPad backups, one folder per device. Needs Full Disk Access.
    static let mobileSyncBackups = "Library/Application Support/MobileSync/Backup"
}

// MARK: - Device backups

extension CleanupCategoryScanner {
    /// Fixed English date format for backup names: "12 Mar 2026".
    private static let deviceBackupDateFormat = "d MMM yyyy"
    private static let deviceBackupDateLocale = "en_US_POSIX"

    /// Fields read from a backup's `Info.plist`.
    private struct DeviceBackupInfo {
        let deviceName: String?
        let productType: String?
        let lastBackupDate: Date?

        init?(plist url: URL) {
            guard let data = try? Data(contentsOf: url),
                  let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
                  let dictionary = object as? [String: Any] else { return nil }
            deviceName = (dictionary["Device Name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            productType = (dictionary["Product Type"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            lastBackupDate = dictionary["Last Backup Date"] as? Date
        }
    }

    /// One item per backup folder. Without Full Disk Access the folder is unreadable and nothing is found.
    func deviceBackups() throws -> [CleanupItem] {
        let root = locations.url(CleanupLocations.mobileSyncBackups)
        return try inspector.children(of: root).filter(inspector.isDirectory).compactMap { folder in
            try Task.checkCancellation()
            let info = DeviceBackupInfo(plist: folder.appendingPathComponent("Info.plist"))
            let name = Self.deviceBackupName(info, folder: folder)
            let item = try makeItem(folder, category: .deviceBackups, displayName: name)
            return item?.withLastModified(info?.lastBackupDate ?? inspector.modificationDate(of: folder))
        }
    }

    /// "Murat's iPhone — backup of 12 Mar 2026"; falls back to the model or folder name.
    private static func deviceBackupName(_ info: DeviceBackupInfo?, folder: URL) -> String {
        let device = info?.deviceName ?? info?.productType ?? "Device \(folder.lastPathComponent.prefix(8))"
        guard let date = info?.lastBackupDate else { return "\(device) — backup" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: deviceBackupDateLocale)
        formatter.dateFormat = deviceBackupDateFormat
        return "\(device) — backup of \(formatter.string(from: date))"
    }
}
