import Foundation
import Testing
@testable import MaintenanceCore

// MARK: - Project artifacts

@Suite("Project artifacts category")
struct ProjectArtifactsCategoryTests {
    /// Small artifacts must count: the default 1 MB cache floor would hide test fixtures.
    private static let smallItems = CleanupScanConfiguration(minimumCacheSize: 1)
    /// Older than the 30-day idle threshold.
    private static let idleDays: Double = 60
    /// Newer than the 30-day idle threshold.
    private static let activeDays: Double = 1

    /// Runs `ProjectArtifactFinder` directly so running processes are injected, never read from the machine.
    private func finderItems(_ home: FakeHome, running: Set<String> = []) throws -> [CleanupItem] {
        try ProjectArtifactFinder(
            home: home.url,
            inspector: CleanupFileInspector(fileManager: .default),
            configuration: CleanupScanConfiguration(),
            now: FakeHome.now,
            makeItem: { url, name in
                CleanupItem(url: url, category: .projectArtifacts, displayName: name, sizeInBytes: 1)
            },
            runningProcessNames: { running }
        ).items()
    }

    @Test("node_modules next to package.json in an idle project is offered")
    func offersIdleNodeModules() async throws {
        let home = try FakeHome()
        try home.file("Projects/web/package.json", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/left-pad/index.js", bytes: 4_096)

        let items = try await home.scan([.projectArtifacts], configuration: Self.smallItems).items(.projectArtifacts)

        #expect(items.map(\.displayName) == ["web — node_modules"])
        #expect(items.first?.url.lastPathComponent == "node_modules")
    }

    @Test("node_modules without package.json is never offered")
    func ignoresNodeModulesWithoutPackageJSON() async throws {
        let home = try FakeHome()
        try home.file("Projects/web/README.md", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/left-pad/index.js", bytes: 4_096)

        let items = try await home.scan([.projectArtifacts], configuration: Self.smallItems).items(.projectArtifacts)

        #expect(items.isEmpty)
    }

    @Test("nested node_modules inside an offered node_modules are not reported separately")
    func skipsNestedNodeModules() async throws {
        let home = try FakeHome()
        try home.file("Projects/web/package.json", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/dep/package.json", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/dep/node_modules/inner/index.js", bytes: 4_096)

        let items = try await home.scan([.projectArtifacts], configuration: Self.smallItems).items(.projectArtifacts)

        #expect(items.map(\.displayName) == ["web — node_modules"])
        #expect(items.first?.url.deletingLastPathComponent().lastPathComponent == "web")
    }

    @Test("hidden folders at the top of home are not walked")
    func skipsTopLevelHiddenFolders() async throws {
        let home = try FakeHome()
        try home.file(".hidden/web/package.json", ageInDays: Self.idleDays)
        try home.file(".hidden/web/node_modules/left-pad/index.js", bytes: 4_096)
        try home.file("Visible/web/package.json", ageInDays: Self.idleDays)
        try home.file("Visible/web/node_modules/left-pad/index.js", bytes: 4_096)

        let items = try await home.scan([.projectArtifacts], configuration: Self.smallItems).items(.projectArtifacts)

        #expect(items.count == 1)
        #expect(items.first?.url.path.contains("/Visible/web/") == true)
        #expect(!items.contains { $0.url.path.contains("/.hidden/") })
    }

    @Test("Cargo target next to Cargo.toml in an idle project is offered")
    func offersCargoTargetWithManifest() throws {
        let home = try FakeHome()
        try home.file("Code/rs/Cargo.toml", ageInDays: Self.idleDays)
        try home.file("Code/rs/target/debug/deps/librs.rlib", bytes: 4_096)

        let items = try finderItems(home)

        #expect(items.map(\.displayName) == ["rs — target (Rust)"])
    }

    @Test("Cargo target tagged with CACHEDIR.TAG is offered without Cargo.toml")
    func offersCargoTargetWithCacheTag() throws {
        let home = try FakeHome()
        try home.file("Code/rs/README.md", ageInDays: Self.idleDays)
        try home.file("Code/rs/target/\(ProjectArtifactKind.cargoCacheTag)")
        try home.file("Code/rs/target/debug/deps/librs.rlib", bytes: 4_096)

        let items = try finderItems(home)

        #expect(items.map(\.displayName) == ["rs — target (Rust)"])
    }

    @Test("a plain target folder without Cargo evidence is not offered")
    func ignoresUntaggedTarget() throws {
        let home = try FakeHome()
        try home.file("Code/other/README.md", ageInDays: Self.idleDays)
        try home.file("Code/other/target/output.bin", bytes: 4_096)

        #expect(try finderItems(home).isEmpty)
    }

    @Test("an active Rust project offers only target/<profile>/incremental")
    func activeRustOffersOnlyIncremental() throws {
        let home = try FakeHome()
        try home.file("Code/rs/Cargo.toml", ageInDays: Self.activeDays)
        try home.file("Code/rs/target/debug/incremental/rs-1/s-abc.bin", bytes: 4_096)
        try home.file("Code/rs/target/release/incremental/rs-2/s-def.bin", bytes: 4_096)
        try home.file("Code/rs/target/debug/deps/librs.rlib", bytes: 4_096)

        let items = try finderItems(home)

        #expect(Set(items.map(\.displayName)) == [
            "rs — target/debug/incremental",
            "rs — target/release/incremental",
        ])
        #expect(items.allSatisfy { $0.url.lastPathComponent == ProjectArtifactFinder.incrementalFolder })
    }

    @Test("an active non-Rust project offers nothing")
    func activeNodeOffersNothing() throws {
        let home = try FakeHome()
        try home.file("Projects/web/package.json", ageInDays: Self.activeDays)
        try home.file("Projects/web/node_modules/left-pad/index.js", bytes: 4_096)

        #expect(try finderItems(home).isEmpty)
    }

    @Test("idleness follows the injected clock")
    func idlenessUsesInjectedNow() throws {
        let home = try FakeHome()
        try home.file("Projects/web/package.json", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/left-pad/index.js", bytes: 4_096)
        let earlier = FakeHome.now.addingTimeInterval(-(Self.idleDays - Self.activeDays) * CleanupScanConfiguration.day)

        let items = try ProjectArtifactFinder(
            home: home.url,
            inspector: CleanupFileInspector(fileManager: .default),
            configuration: CleanupScanConfiguration(),
            now: earlier,
            makeItem: { url, name in
                CleanupItem(url: url, category: .projectArtifacts, displayName: name, sizeInBytes: 1)
            },
            runningProcessNames: { [] }
        ).items()

        #expect(items.isEmpty)
    }

    @Test("Rust projects are skipped entirely while cargo runs; other projects still count")
    func runningCargoHidesRustProjects() throws {
        let home = try FakeHome()
        try home.file("Code/rs/Cargo.toml", ageInDays: Self.idleDays)
        try home.file("Code/rs/target/debug/deps/librs.rlib", bytes: 4_096)
        try home.file("Code/active-rs/Cargo.toml", ageInDays: Self.activeDays)
        try home.file("Code/active-rs/target/debug/incremental/x/s.bin", bytes: 4_096)
        try home.file("Projects/web/package.json", ageInDays: Self.idleDays)
        try home.file("Projects/web/node_modules/left-pad/index.js", bytes: 4_096)

        let items = try finderItems(home, running: ["cargo"])

        #expect(items.map(\.displayName) == ["web — node_modules"])
    }
}

// MARK: - AI models

@Suite("AI models category")
struct AIModelsCategoryTests {
    @Test("Hugging Face hub models become one item each, named org/name")
    func huggingFaceModels() async throws {
        let home = try FakeHome()
        try home.file(".cache/huggingface/hub/models--meta-llama--Llama-3-8B/blobs/abc", bytes: 4_096)
        try home.file(".cache/huggingface/hub/.locks/models--meta-llama--Llama-3-8B/abc.lock")
        try home.file(".cache/huggingface/hub/version.txt")

        let names = try await home.scan([.aiModels]).items(.aiModels).map(\.displayName)

        #expect(names == ["Hugging Face — meta-llama/Llama-3-8B"])
    }

    @Test("the Ollama model store is a single item")
    func ollamaStore() async throws {
        let home = try FakeHome()
        try home.file(".ollama/models/blobs/sha256-1", bytes: 4_096)
        try home.file(".ollama/models/manifests/registry.ollama.ai/library/llama3/latest", bytes: 512)

        let items = try await home.scan([.aiModels]).items(.aiModels)

        #expect(items.map(\.displayName) == ["Ollama — all models"])
        #expect(items.first?.url.lastPathComponent == "models")
    }

    @Test("LM Studio models are listed as publisher/model")
    func lmStudioModels() async throws {
        let home = try FakeHome()
        try home.file(".lmstudio/models/lmstudio-community/Qwen-7B-GGUF/model.gguf", bytes: 4_096)

        let names = try await home.scan([.aiModels]).items(.aiModels).map(\.displayName)

        #expect(names == ["LM Studio — lmstudio-community/Qwen-7B-GGUF"])
    }

    @Test(
        "huggingFaceDisplayName maps cache folder names",
        arguments: [
            ("models--org--name", "Hugging Face — org/name"),
            ("models--gpt2", "Hugging Face — gpt2"),
            ("datasets--org--set", "Hugging Face dataset — org/set"),
        ]
    )
    func huggingFaceDisplayName(folder: String, expected: String) {
        #expect(CleanupCategoryScanner.huggingFaceDisplayName(folder) == expected)
    }

    @Test("huggingFaceDisplayName rejects other folders", arguments: ["blobs", ".locks", "models--", "version.txt"])
    func huggingFaceDisplayNameRejects(folder: String) {
        #expect(CleanupCategoryScanner.huggingFaceDisplayName(folder) == nil)
    }
}

// MARK: - App data caches

@Suite("App data caches category")
struct AppDataCachesCategoryTests {
    private static let support = "Library/Application Support"
    /// An app name that is never running on the test machine.
    private static let appName = "ZzTestElectronApp"
    private static let smallItems = CleanupScanConfiguration(minimumCacheSize: 1)

    private func finderItems(_ home: FakeHome, running: Set<String>) throws -> [CleanupItem] {
        try AppDataCacheFinder(
            locations: CleanupLocations(home: home.url),
            inspector: CleanupFileInspector(fileManager: .default),
            runningAppNames: running
        ) { url, name, owner in
            CleanupItem(
                url: url, category: .appDataCaches, displayName: name, sizeInBytes: 1, ownerBundleIdentifier: owner
            )
        }.items()
    }

    @Test("an app's Code Cache under Application Support is found")
    func findsCodeCache() async throws {
        let home = try FakeHome()
        try home.file("\(Self.support)/\(Self.appName)/Code Cache/js/index", bytes: 4_096)
        try home.file("\(Self.support)/\(Self.appName)/Local Storage/leveldb/000003.log", bytes: 4_096)

        let items = try await home.scan([.appDataCaches], configuration: Self.smallItems).items(.appDataCaches)

        #expect(items.map(\.displayName) == ["\(Self.appName) — Code Cache"])
    }

    @Test("Claude and com.apple.* folders are never scanned")
    func skipsClaudeAndApple() throws {
        let home = try FakeHome()
        try home.file("\(Self.support)/Claude/Code Cache/js/index", bytes: 4_096)
        try home.file("\(Self.support)/com.apple.Safari/Cache/data", bytes: 4_096)
        try home.file("\(Self.support)/\(Self.appName)/GPUCache/data_0", bytes: 4_096)

        let items = try finderItems(home, running: [])

        #expect(items.map(\.displayName) == ["\(Self.appName) — GPUCache"])
        #expect(AppDataCacheFinder.isExcluded("Claude"))
        #expect(AppDataCacheFinder.isExcluded("com.apple.Safari"))
        #expect(!AppDataCacheFinder.isExcluded(Self.appName))
    }

    @Test("a running app's caches are left alone; others are still found")
    func skipsRunningApp() throws {
        let home = try FakeHome()
        try home.file("\(Self.support)/\(Self.appName)/Code Cache/js/index", bytes: 4_096)
        try home.file("\(Self.support)/OtherApp/Cache/data_0", bytes: 4_096)

        let items = try finderItems(home, running: [Self.appName.lowercased()])

        #expect(items.map(\.displayName) == ["OtherApp — Cache"])
    }
}

// MARK: - Package manager caches

@Suite("Package manager caches: Cargo")
struct CargoPackageCacheTests {
    @Test("~/.cargo/registry is reported; ~/.cargo/bin never is")
    func reportsRegistryNotBin() async throws {
        let home = try FakeHome()
        try home.file(".cargo/registry/cache/index.crates.io/serde-1.0.0.crate", bytes: 4_096)
        try home.file(".cargo/bin/cargo-watch", bytes: 4_096)

        let items = try await home.scan([.packageManagerCaches]).items(.packageManagerCaches)

        #expect(items.map(\.displayName).contains("Cargo registry"))
        #expect(!items.contains { $0.url.path.contains("/.cargo/bin") })
        #expect(!items.contains { $0.url.lastPathComponent == ".cargo" })
    }
}
