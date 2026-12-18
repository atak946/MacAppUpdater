import Foundation

/// Well-known locations inside a (possibly injected) home directory.
struct CleanupLocations: Sendable {
    // MARK: Package managers

    /// A package-manager cache folder and its user-facing name.
    struct PackageManagerCache: Sendable {
        let relativePath: String
        let displayName: String
    }

    /// Package-manager caches reported under `.packageManagerCaches`.
    static let packageManagerCaches: [PackageManagerCache] = [
        PackageManagerCache(relativePath: ".npm/_cacache", displayName: "npm cache"),
        PackageManagerCache(relativePath: "Library/Caches/Yarn", displayName: "Yarn cache"),
        PackageManagerCache(relativePath: "Library/pnpm/store", displayName: "pnpm store"),
        PackageManagerCache(relativePath: ".gradle/caches", displayName: "Gradle caches"),
        PackageManagerCache(relativePath: ".nuget/packages", displayName: "NuGet packages"),
        PackageManagerCache(relativePath: "Library/Caches/CocoaPods", displayName: "CocoaPods cache"),
        PackageManagerCache(relativePath: "Library/Caches/org.swift.swiftpm", displayName: "SwiftPM cache"),
        PackageManagerCache(relativePath: "Library/Caches/Homebrew", displayName: "Homebrew downloads"),
        // Only download caches: never `~/.cargo/bin`, credentials or config files.
        PackageManagerCache(relativePath: ".cargo/registry", displayName: "Cargo registry"),
        PackageManagerCache(relativePath: ".cargo/git", displayName: "Cargo git checkouts"),
        PackageManagerCache(relativePath: "Library/Caches/Mozilla.sccache", displayName: "sccache"),
        PackageManagerCache(relativePath: "go/pkg/mod", displayName: "Go modules"),
        PackageManagerCache(relativePath: "Library/Caches/go-build", displayName: "Go build cache"),
        PackageManagerCache(relativePath: "Library/Caches/pip", displayName: "pip cache"),
        PackageManagerCache(relativePath: ".cache/uv", displayName: "uv cache"),
        PackageManagerCache(relativePath: "Library/Caches/pypoetry", displayName: "Poetry cache"),
        PackageManagerCache(relativePath: ".pub-cache", displayName: "Dart pub cache"),
        PackageManagerCache(relativePath: "Library/Caches/ms-playwright", displayName: "Playwright browsers"),
    ]

    // MARK: AI models

    /// Hugging Face hub cache: `models--<org>--<name>` and `datasets--<org>--<name>` folders.
    static let huggingFaceHub = ".cache/huggingface/hub"
    /// Ollama's model store; blobs are shared between models, so it is reported as a whole.
    static let ollamaModels = ".ollama/models"
    /// LM Studio model folders (`<publisher>/<model>`), current and legacy locations.
    static let lmStudioModels = [".lmstudio/models", ".cache/lm-studio/models"]

    /// Device support folder names under `~/Library/Developer/Xcode`, with their platform label.
    static let deviceSupportFolders: [(folder: String, platform: String)] = [
        ("iOS DeviceSupport", "iOS"),
        ("watchOS DeviceSupport", "watchOS"),
        ("tvOS DeviceSupport", "tvOS"),
        ("visionOS DeviceSupport", "visionOS"),
    ]

    /// Home-relative folders that must never be removed themselves.
    static let protectedRelativePaths = ["Library", "Library/Caches", "Downloads", "Documents", "Desktop", ".Trash"]

    // MARK: Paths

    let home: URL
    /// The system-wide library (`/Library`) for root-owned launchd jobs; nil to stay inside home.
    let systemLibrary: URL?

    init(home: URL, systemLibrary: URL? = nil) {
        self.home = home.standardizedFileURL
        self.systemLibrary = systemLibrary?.standardizedFileURL
    }

    /// Folders of root-owned launchd jobs: `/Library/LaunchAgents` and `/Library/LaunchDaemons`.
    var systemLaunchFolders: [URL] {
        guard let systemLibrary else { return [] }
        return ["LaunchAgents", "LaunchDaemons"].map { systemLibrary.appendingPathComponent($0, isDirectory: true) }
    }

    /// Builds a URL below home from a slash-separated relative path.
    func url(_ relativePath: String) -> URL {
        home.appendingPathComponent(relativePath, isDirectory: true)
    }

    var library: URL { url("Library") }
    var caches: URL { url("Library/Caches") }
    var logs: URL { url("Library/Logs") }
    var diagnosticReports: URL { url("Library/Logs/DiagnosticReports") }
    var xcode: URL { url("Library/Developer/Xcode") }
    var derivedData: URL { url("Library/Developer/Xcode/DerivedData") }
    var archives: URL { url("Library/Developer/Xcode/Archives") }
    var simulatorCaches: URL { url("Library/Developer/CoreSimulator/Caches") }
    var trash: URL { url(".Trash") }
    var downloads: URL { url("Downloads") }
    var applicationSupport: URL { url("Library/Application Support") }
    /// App Updater's own rollback copies; matches `BackupStore.defaultBaseDirectory`.
    var updateBackups: URL { url("Library/Application Support/MacAppUpdater/Backups") }

    /// Names of `~/Library/Caches` children that belong to `.packageManagerCaches`.
    var packageManagerCacheNamesInCaches: Set<String> {
        let prefix = "Library/Caches/"
        return Set(Self.packageManagerCaches.compactMap { cache in
            cache.relativePath.hasPrefix(prefix) ? String(cache.relativePath.dropFirst(prefix.count)) : nil
        })
    }
}
