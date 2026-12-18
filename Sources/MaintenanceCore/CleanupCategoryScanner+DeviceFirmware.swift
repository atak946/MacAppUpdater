import Foundation

extension CleanupLocations {
    /// Folders where Finder/iTunes and Apple Configurator keep downloaded device firmware.
    static let deviceFirmwareFolders = [
        "Library/iTunes/iPhone Software Updates",
        "Library/iTunes/iPad Software Updates",
        "Library/iTunes/iPod Software Updates",
        "Library/Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Firmware",
    ]
}

// MARK: - Device firmware

extension CleanupCategoryScanner {
    /// Extension of iOS/iPadOS restore images.
    private static let firmwareExtension = "ipsw"

    /// `.ipsw` files in the firmware folders and at the top level of Downloads.
    func deviceFirmware() throws -> [CleanupItem] {
        let folders = CleanupLocations.deviceFirmwareFolders.map(locations.url) + [locations.downloads]
        return try folders.flatMap { folder in
            try inspector.children(of: folder).compactMap { url in
                try Task.checkCancellation()
                guard url.pathExtension.lowercased() == Self.firmwareExtension, inspector.isRegularFile(url) else {
                    return nil
                }
                return try makeItem(url, category: .deviceFirmware)
            }
        }
    }
}
