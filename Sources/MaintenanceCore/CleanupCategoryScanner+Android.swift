import Foundation

extension CleanupLocations {
    /// Android Studio's default SDK location.
    static let androidSDKDefault = "Library/Android/sdk"
    /// Emulator images: `<name>.ini` next to `<name>.avd/`.
    static let androidAVDFolder = ".android/avd"
    /// Environment variables that may point at a custom SDK; honored only when inside home.
    static let androidSDKEnvironmentKeys = ["ANDROID_HOME", "ANDROID_SDK_ROOT"]
}

// MARK: - Android SDK

extension CleanupCategoryScanner {
    /// How many of the newest build-tools and NDK versions are kept.
    private static let androidNewestToolVersionsKept = 1
    /// How many of the highest API levels keep their platforms and system images.
    private static let androidHighestAPILevelsKept = 2

    /// Old build tools, NDKs, platforms and system images, plus every emulator.
    func androidSDK() throws -> [CleanupItem] {
        let sdkItems = try androidSDKRoots().flatMap { try androidSDKItems(in: $0) }
        return try sdkItems + androidEmulators()
    }

    /// The default SDK and any `ANDROID_HOME`/`ANDROID_SDK_ROOT` folder inside home, without duplicates.
    private func androidSDKRoots() -> [URL] {
        let environment = ProcessInfo.processInfo.environment
        let custom = CleanupLocations.androidSDKEnvironmentKeys
            .compactMap { environment[$0] }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            .filter { $0.cleanupIsStrictlyInside(locations.home) }
        let candidates = [locations.url(CleanupLocations.androidSDKDefault)] + custom
        var seen = Set<String>()
        return candidates
            .map { $0.resolvingSymlinksInPath().standardizedFileURL }
            .filter { inspector.isDirectory($0) && seen.insert($0.path).inserted }
    }

    private func androidSDKItems(in sdk: URL) throws -> [CleanupItem] {
        let buildTools = try androidOutdatedTools(in: sdk.appendingPathComponent("build-tools"), label: "Build Tools")
        let ndks = try androidOutdatedTools(in: sdk.appendingPathComponent("ndk"), label: "NDK")
        let platforms = try androidOutdatedAPIFolders(in: sdk.appendingPathComponent("platforms"), kind: "platform")
        let images = try androidOutdatedAPIFolders(in: sdk.appendingPathComponent("system-images"), kind: "system image")
        return buildTools + ndks + platforms + images
    }

    /// `<folder>/<version>` except the newest version: "Build Tools 33.0.2".
    private func androidOutdatedTools(in folder: URL, label: String) throws -> [CleanupItem] {
        let versions = inspector.children(of: folder).filter(inspector.isDirectory)
        let outdated = AndroidSDKVersions.outdated(versions, keep: Self.androidNewestToolVersionsKept) {
            AndroidSDKVersions.numericVersion($0.lastPathComponent)
        }
        return try outdated.compactMap { url in
            try Task.checkCancellation()
            return try makeItem(url, category: .androidSDK, displayName: "\(label) \(url.lastPathComponent)")
        }
    }

    /// `<folder>/android-<N>` except the highest API levels: "Android 13 platform (API 33)".
    private func androidOutdatedAPIFolders(in folder: URL, kind: String) throws -> [CleanupItem] {
        let levels = inspector.children(of: folder).filter(inspector.isDirectory)
        let outdated = AndroidSDKVersions.outdated(levels, keep: Self.androidHighestAPILevelsKept) {
            AndroidSDKVersions.apiLevel(folderName: $0.lastPathComponent).map { [$0] }
        }
        return try outdated.compactMap { url in
            try Task.checkCancellation()
            return try makeItem(url, category: .androidSDK, displayName: Self.androidAPIFolderName(url, kind: kind))
        }
    }

    private static func androidAPIFolderName(_ url: URL, kind: String) -> String {
        let name = url.lastPathComponent
        guard let level = AndroidSDKVersions.apiLevel(folderName: name) else { return name }
        let release = AndroidSDKVersions.androidName(apiLevel: level)
        // Extension and minor-release folders ("android-36-ext17") keep their folder name so rows stay distinct.
        let detail = name == "android-\(level)" ? "API \(level)" : name
        return "\(release) \(kind) (\(detail))"
    }

    /// Each emulator `~/.android/avd/<name>.avd` that has its `<name>.ini`: "Emulator — Pixel_7_API_34".
    private func androidEmulators() throws -> [CleanupItem] {
        let root = locations.url(CleanupLocations.androidAVDFolder)
        return try inspector.children(of: root)
            .filter { $0.pathExtension.lowercased() == "ini" && inspector.isRegularFile($0) }
            .compactMap { ini in
                try Task.checkCancellation()
                let name = ini.deletingPathExtension().lastPathComponent
                let avd = root.appendingPathComponent("\(name).avd", isDirectory: true)
                guard inspector.isDirectory(avd) else { return nil }
                return try makeItem(avd, category: .androidSDK, displayName: "Emulator — \(name)")
            }
    }
}
