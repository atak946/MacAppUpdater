import Foundation
import Testing
@testable import MaintenanceCore

@Suite("Home data cleanup categories")
struct HomeDataCategoryTests {
    private let mb = FakeHome.megabyte

    // MARK: Android SDK

    @Test("android SDK offers older build tools and NDKs, keeps the newest")
    func androidBuildTools() async throws {
        let home = try FakeHome()
        try home.file("Library/Android/sdk/build-tools/33.0.2/aapt")
        try home.file("Library/Android/sdk/build-tools/34.0.0/aapt")
        try home.file("Library/Android/sdk/build-tools/35.0.1/aapt")
        try home.file("Library/Android/sdk/build-tools/latest-preview/aapt")
        try home.file("Library/Android/sdk/ndk/25.2.9519653/source.properties")
        try home.file("Library/Android/sdk/ndk/26.1.10909125/source.properties")

        let items = try await home.scan([.androidSDK]).items(.androidSDK)
        let names = Set(items.map(\.displayName))

        #expect(names.contains("Build Tools 33.0.2"))
        #expect(names.contains("Build Tools 34.0.0"))
        #expect(!names.contains("Build Tools 35.0.1"))
        #expect(!names.contains { $0.contains("latest-preview") })
        #expect(names.contains("NDK 25.2.9519653"))
        #expect(!names.contains("NDK 26.1.10909125"))
    }

    @Test("android SDK keeps platforms and system images of the two highest API levels")
    func androidPlatforms() async throws {
        let home = try FakeHome()
        for folder in ["android-33", "android-34", "android-35", "android-36-ext17", "android-Tiramisu"] {
            try home.file("Library/Android/sdk/platforms/\(folder)/android.jar")
        }
        try home.file("Library/Android/sdk/system-images/android-30/google_apis/arm64-v8a/system.img")
        try home.file("Library/Android/sdk/system-images/android-34/google_apis/arm64-v8a/system.img")
        try home.file("Library/Android/sdk/system-images/android-35/google_apis/arm64-v8a/system.img")

        let report = try await home.scan([.androidSDK])
        let paths = Set(report.items(.androidSDK).map { $0.url.deletingLastPathComponent().lastPathComponent + "/" + $0.url.lastPathComponent })
        let names = Set(report.items(.androidSDK).map(\.displayName))

        #expect(paths == ["platforms/android-33", "platforms/android-34", "system-images/android-30"])
        #expect(names.contains("Android 13 platform (API 33)"))
        #expect(names.contains("Android 11 system image (API 30)"))
    }

    @Test("android emulators are offered only when their .ini exists")
    func androidEmulators() async throws {
        let home = try FakeHome()
        try home.file(".android/avd/Pixel_7_API_34.ini")
        try home.file(".android/avd/Pixel_7_API_34.avd/userdata.img")
        try home.file(".android/avd/Orphan.avd/userdata.img")
        try home.file(".android/avd/Stray.ini")

        let items = try await home.scan([.androidSDK]).items(.androidSDK)

        #expect(items.map(\.url.lastPathComponent) == ["Pixel_7_API_34.avd"])
        #expect(items.first?.displayName == "Emulator — Pixel_7_API_34")
    }

    @Test("android numeric versions parse dotted releases and ignore suffixes")
    func androidNumericVersion() {
        #expect(AndroidSDKVersions.numericVersion("33.0.2") == [33, 0, 2])
        #expect(AndroidSDKVersions.numericVersion("26.1.10909125-rc1") == [26, 1, 10_909_125])
        #expect(AndroidSDKVersions.numericVersion("34") == [34])
        #expect(AndroidSDKVersions.numericVersion("latest") == nil)
        #expect(AndroidSDKVersions.numericVersion("1..2") == nil)
        #expect(AndroidSDKVersions.numericVersion("1.2.x") == nil)
    }

    @Test("android API levels come from android-N folder names")
    func androidAPILevel() {
        #expect(AndroidSDKVersions.apiLevel(folderName: "android-34") == 34)
        #expect(AndroidSDKVersions.apiLevel(folderName: "android-36-ext17") == 36)
        #expect(AndroidSDKVersions.apiLevel(folderName: "android-37.0") == 37)
        #expect(AndroidSDKVersions.apiLevel(folderName: "android-Tiramisu") == nil)
        #expect(AndroidSDKVersions.apiLevel(folderName: "platform-34") == nil)
        #expect(AndroidSDKVersions.androidName(apiLevel: 33) == "Android 13")
        #expect(AndroidSDKVersions.androidName(apiLevel: 999) == "Android")
    }

    @Test("android outdated keeps the highest distinct versions and skips unparseable entries")
    func androidOutdated() {
        let urls = ["1.0", "2.0", "2.0b", "10.0", "junk"].map { URL(fileURLWithPath: "/sdk/\($0)") }
        let version: (URL) -> [Int]? = { url in
            url.lastPathComponent == "2.0b" ? [2, 0] : AndroidSDKVersions.numericVersion(url.lastPathComponent)
        }

        let keepOne = AndroidSDKVersions.outdated(urls, keep: 1, version: version).map(\.lastPathComponent)
        let keepTwo = AndroidSDKVersions.outdated(urls, keep: 2, version: version).map(\.lastPathComponent)
        let keepNone = AndroidSDKVersions.outdated(urls, keep: 0, version: version).map(\.lastPathComponent)

        // 10.0 sorts above 2.0 numerically, not lexically.
        #expect(Set(keepOne) == ["1.0", "2.0", "2.0b"])
        #expect(keepTwo == ["1.0"])
        #expect(Set(keepNone) == ["1.0", "2.0", "2.0b", "10.0"])
    }

    // MARK: Device backups

    @Test("device backups are named after the device in Info.plist")
    func deviceBackupsWithInfo() async throws {
        let home = try FakeHome()
        let root = "Library/Application Support/MobileSync/Backup"
        let backupDate = Date(timeIntervalSince1970: 1_790_000_000)
        try home.file("\(root)/00008110-AAAA1111/Manifest.db", bytes: 4_096)
        let plist: [String: Any] = [
            "Device Name": "Test iPhone",
            "Product Type": "iPhone15,2",
            "Last Backup Date": backupDate,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: home.url.appendingPathComponent("\(root)/00008110-AAAA1111/Info.plist"))

        let items = try await home.scan([.deviceBackups]).items(.deviceBackups)

        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item.displayName.hasPrefix("Test iPhone — backup of "))
        #expect(item.lastModified == backupDate)
    }

    @Test("device backups without Info.plist fall back to the folder name")
    func deviceBackupsWithoutInfo() async throws {
        let home = try FakeHome()
        try home.file("Library/Application Support/MobileSync/Backup/00008120-BBBBCCCC/Manifest.db", bytes: 4_096)
        try home.file("Library/Application Support/MobileSync/Backup/stray-file.txt")

        let items = try await home.scan([.deviceBackups]).items(.deviceBackups)

        #expect(items.map(\.displayName) == ["Device 00008120 — backup"])
    }

    // MARK: Message attachments

    @Test("Mail downloads are offered and named after the single file inside")
    func mailDownloads() async throws {
        let home = try FakeHome()
        let root = "Library/Containers/com.apple.mail/Data/Library/Mail Downloads"
        try home.file("\(root)/6F1C-UUID/invoice.pdf", bytes: 4_096)
        try home.file("\(root)/7A2D-UUID/a.jpg", bytes: 4_096)
        try home.file("\(root)/7A2D-UUID/b.jpg", bytes: 4_096)

        let names = Set(try await home.scan([.messageAttachments]).items(.messageAttachments).map(\.displayName))

        #expect(names == ["Mail — invoice.pdf", "Mail — 7A2D-UUID"])
    }

    @Test("Messages attachments are offered only when large and older than a year")
    func messagesAttachments() async throws {
        let home = try FakeHome()
        let root = "Library/Messages/Attachments/ab/01"
        // Real (non-sparse) data so the allocated size reaches the 5 MB threshold.
        try home.file("\(root)/A/big-old.mov", bytes: 6 * mb, ageInDays: 400)
        try home.file("\(root)/B/big-new.mov", bytes: 6 * mb, ageInDays: 30)
        try home.file("\(root)/C/small-old.jpg", bytes: 1 * mb, ageInDays: 400)

        let items = try await home.scan([.messageAttachments]).items(.messageAttachments)

        #expect(items.map(\.url.lastPathComponent) == ["big-old.mov"])
        let item = try #require(items.first)
        #expect(item.displayName == "Messages — big-old.mov")
        #expect(item.sizeInBytes >= CleanupCategoryScanner.messageAttachmentMinimumSize)
        let expected = FakeHome.now.addingTimeInterval(-400 * CleanupScanConfiguration.day)
        let modified = try #require(item.lastModified)
        #expect(abs(modified.timeIntervalSince(expected)) < 1)
    }

    @Test("sparse Messages attachments are judged by allocated, not logical, size")
    func sparseMessagesAttachment() async throws {
        let home = try FakeHome()
        let url = try home.file("Library/Messages/Attachments/ab/01/A/sparse.mov", bytes: 0)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(50 * mb))
        try handle.close()
        try home.setAge(url, days: 400)
        let allocated = try url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize ?? 0

        let names = try await home.scan([.messageAttachments]).names(.messageAttachments)

        if Int64(allocated) < CleanupCategoryScanner.messageAttachmentMinimumSize {
            #expect(names.isEmpty)
        } else {
            #expect(names == ["sparse.mov"])
        }
    }

    // MARK: Device firmware

    @Test("device firmware finds .ipsw in iTunes folders and the top of Downloads")
    func deviceFirmware() async throws {
        let home = try FakeHome()
        try home.file("Library/iTunes/iPhone Software Updates/iPhone15,2_18.0_Restore.ipsw", bytes: 4_096)
        try home.file("Library/iTunes/iPad Software Updates/iPad_17.ipsw", bytes: 4_096)
        try home.file("Downloads/iPhone_Restore.IPSW", bytes: 4_096)
        try home.file("Downloads/nested/deep.ipsw", bytes: 4_096)
        try home.file("Downloads/notes.txt", bytes: 4_096)
        try home.folder("Downloads/folder.ipsw")

        let names = Set(try await home.scan([.deviceFirmware]).names(.deviceFirmware))

        #expect(names == ["iPhone15,2_18.0_Restore.ipsw", "iPad_17.ipsw", "iPhone_Restore.IPSW"])
    }

    // MARK: Partial downloads

    @Test("partial downloads older than a day are offered, fresh ones are not")
    func partialDownloads() async throws {
        let home = try FakeHome()
        try home.file("Downloads/old.crdownload", bytes: 4_096, ageInDays: 2)
        try home.file("Downloads/fresh.crdownload", bytes: 4_096, ageInDays: 0.1)
        try home.file("Downloads/sub/nested.part", bytes: 4_096, ageInDays: 3)
        try home.file("Downloads/sub/deeper/too-deep.part", bytes: 4_096, ageInDays: 3)
        try home.file("Downloads/movie.mkv", bytes: 4_096, ageInDays: 5)
        try home.file("Downloads/movie.mkv.aria2", bytes: 64, ageInDays: 5)
        try home.file("Downloads/orphan.aria2", bytes: 64, ageInDays: 5)
        try home.file("Downloads/finished.zip", bytes: 4_096, ageInDays: 5)

        let names = Set(try await home.scan([.partialDownloads]).names(.partialDownloads))

        #expect(names == ["old.crdownload", "nested.part", "movie.mkv.aria2"])
    }

    // MARK: Broken launch agents

    @Test("launch agents whose absolute program is missing are offered")
    func brokenLaunchAgents() async throws {
        let home = try FakeHome()
        let missing = "/nonexistent-\(UUID().uuidString)/bin/tool"
        let existing = try home.file("bin/real-tool")
        try writeAgent(home, "com.example.missing", ["ProgramArguments": [missing, "--run"]])
        try writeAgent(home, "com.example.program", ["Program": missing])
        try writeAgent(home, "com.example.present", ["ProgramArguments": [existing.path]])
        try writeAgent(home, "com.example.volume", ["ProgramArguments": ["/Volumes/NoSuchDisk/tool"]])
        try writeAgent(home, "com.example.bare", ["ProgramArguments": ["node", "server.js"]])
        try home.file("Library/LaunchAgents/garbage.plist")
        try home.file("Library/LaunchAgents/notes.txt")

        let items = try await home.scan([.brokenLaunchAgents]).items(.brokenLaunchAgents)

        #expect(Set(items.map(\.url.lastPathComponent)) == ["com.example.missing.plist", "com.example.program.plist"])
        let missingItem = try #require(items.first { $0.displayName == "com.example.missing" })
        #expect(missingItem.ownerBundleIdentifier == "com.example.missing")
    }

    private func writeAgent(_ home: FakeHome, _ label: String, _ extra: [String: Any]) throws {
        var plist: [String: Any] = ["Label": label]
        plist.merge(extra) { _, new in new }
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let url = home.url.appendingPathComponent("Library/LaunchAgents/\(label).plist")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }
}

// MARK: - Editor leftovers

@Suite("Editor leftovers")
struct EditorLeftoverTests {
    @Test("older extension versions are offered, the newest and active ones are kept")
    func vscodeVersions() async throws {
        let home = try FakeHome()
        let root = ".vscode/extensions"
        try home.file("\(root)/ms-python.python-2024.1.0/package.json")
        try home.file("\(root)/ms-python.python-2024.2.0/package.json")
        try home.file("\(root)/esbenp.prettier-vscode-9.0.0/package.json")
        try home.file("\(root)/esbenp.prettier-vscode-10.0.0/package.json")
        try home.file("\(root)/rust-lang.rust-analyzer-0.3.1-darwin-arm64/package.json")
        try home.file("\(root)/rust-lang.rust-analyzer-0.3.2-darwin-arm64/package.json")
        let manifest = """
        [
          {"identifier": {"id": "esbenp.prettier-vscode"}, "relativeLocation": "esbenp.prettier-vscode-9.0.0"},
          {"identifier": {"id": "ms-python.python"}, "location": {"path": "/x/ms-python.python-2024.2.0"}}
        ]
        """
        try Data(manifest.utf8).write(to: home.url.appendingPathComponent("\(root)/extensions.json"))

        let items = try await home.scan([.editorLeftovers]).items(.editorLeftovers)

        #expect(Set(items.map(\.url.lastPathComponent)) == [
            "ms-python.python-2024.1.0", "rust-lang.rust-analyzer-0.3.1-darwin-arm64",
        ])
        #expect(items.contains { $0.displayName == "VS Code — ms-python.python 2024.1.0" })
    }

    @Test("folders listed in .obsolete are offered even without a newer version")
    func vscodeObsolete() async throws {
        let home = try FakeHome()
        let root = ".cursor/extensions"
        try home.file("\(root)/old.removed-1.0.0/package.json")
        try home.file("\(root)/kept.flagfalse-1.0.0/package.json")
        try home.file("\(root)/weird-folder/package.json")
        let obsolete = #"{"old.removed-1.0.0": true, "kept.flagfalse-1.0.0": false, "weird-folder": true}"#
        try Data(obsolete.utf8).write(to: home.url.appendingPathComponent("\(root)/.obsolete"))

        let items = try await home.scan([.editorLeftovers]).items(.editorLeftovers)

        #expect(Set(items.map(\.url.lastPathComponent)) == ["old.removed-1.0.0", "weird-folder"])
        #expect(items.contains { $0.displayName == "Cursor — weird-folder" })
    }

    @Test("older JetBrains and Android Studio folders are offered across settings, caches and logs")
    func jetBrainsVersions() async throws {
        let home = try FakeHome()
        try home.file("Library/Application Support/JetBrains/IntelliJIdea2023.2/options.xml")
        try home.file("Library/Application Support/JetBrains/IntelliJIdea2024.1/options.xml")
        try home.file("Library/Caches/JetBrains/IntelliJIdea2023.2/index")
        try home.file("Library/Logs/JetBrains/PyCharmCE2024.1/idea.log")
        try home.file("Library/Application Support/JetBrains/consentOptions/accepted")
        try home.file("Library/Application Support/Google/AndroidStudio2023.1/options.xml")
        try home.file("Library/Application Support/Google/AndroidStudio2024.2/options.xml")
        try home.file("Library/Application Support/Google/Chrome2020.1/data")
        try home.file("Library/Application Support/Google/Chrome2021.1/data")

        let items = try await home.scan([.editorLeftovers]).items(.editorLeftovers)

        #expect(Set(items.map(\.displayName)) == [
            "IntelliJIdea 2023.2 (settings)", "IntelliJIdea 2023.2 (caches)", "AndroidStudio 2023.1 (settings)",
        ])
    }

    @Test("editor versions compare numerically and treat missing parts as zero")
    func editorVersion() throws {
        let v1_2 = try #require(EditorVersion("1.2"))
        let v1_2_0 = try #require(EditorVersion("1.2.0"))
        let v1_9 = try #require(EditorVersion("1.9.0"))
        let v1_10 = try #require(EditorVersion("1.10.0"))

        #expect(v1_2 == v1_2_0)
        #expect(v1_9 < v1_10)
        #expect(v1_10.description == "1.10.0")
        #expect(EditorVersion("1.2a") == nil)
        #expect(EditorVersion("") == nil)
        #expect(EditorVersion("1..2") == nil)
    }

    @Test("VS Code extension folder names parse id, version and platform suffix")
    func vscodeFolderParser() throws {
        let plain = try #require(VSCodeExtensionFolder(folderName: "Pub.Name-1.2.3"))
        #expect(plain.identifier == "pub.name")
        #expect(plain.displayIdentifier == "Pub.Name")
        #expect(plain.version.description == "1.2.3")

        let platform = try #require(VSCodeExtensionFolder(folderName: "rust-lang.rust-analyzer-0.3.1-darwin-arm64"))
        #expect(platform.identifier == "rust-lang.rust-analyzer")
        #expect(platform.version.description == "0.3.1")

        #expect(VSCodeExtensionFolder(folderName: "publisher.name-1.2") == nil)
        #expect(VSCodeExtensionFolder(folderName: "nodot-1.2.3") == nil)
        #expect(VSCodeExtensionFolder(folderName: "a.b.c-1.2.3") == nil)
        #expect(VSCodeExtensionFolder(folderName: "publisher.name") == nil)
        #expect(VSCodeExtensionFolder(folderName: "publisher.name-1.2.3-something-else-x") == nil)
    }

    @Test("JetBrains folder names need letters followed by a year-based version")
    func jetBrainsFolderParser() throws {
        let idea = try #require(JetBrainsProductFolder(folderName: "IntelliJIdea2023.2"))
        #expect(idea.product == "IntelliJIdea")
        #expect(idea.version.description == "2023.2")
        let studio = try #require(JetBrainsProductFolder(folderName: "AndroidStudio2026.1.3"))
        #expect(studio.product == "AndroidStudio")
        #expect(studio.version.components == [2026, 1, 3])

        #expect(JetBrainsProductFolder(folderName: "IntelliJIdea") == nil)
        #expect(JetBrainsProductFolder(folderName: "2023.2") == nil)
        #expect(JetBrainsProductFolder(folderName: "Idea23.2") == nil)
        #expect(JetBrainsProductFolder(folderName: "IntelliJIdea2023") == nil)
        #expect(JetBrainsProductFolder(folderName: "Intelli-J2023.1") == nil)
    }
}
