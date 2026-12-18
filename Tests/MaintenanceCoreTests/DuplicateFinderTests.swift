import Darwin
import Foundation
import Testing
@testable import MaintenanceCore

@Suite("Duplicate finder")
struct DuplicateFinderTests {
    private let mb = FakeHome.megabyte

    // MARK: Scanner

    @Test("identical files offer the newer copy and keep the oldest-created one")
    func identicalFiles() async throws {
        let home = try FakeHome()
        let content = pattern(bytes: 2 * mb, seed: 7)
        // The kept copy has the longer path: creation date wins over path length.
        try write(home, "Documents/Archive/2020/original.bin", content, createdDaysAgo: 100)
        try write(home, "Downloads/copy.bin", content, createdDaysAgo: 1)

        let items = try await home.scan([.duplicates]).items(.duplicates)

        #expect(items.map(\.url.lastPathComponent) == ["copy.bin"])
        let item = try #require(items.first)
        #expect(item.displayName == "copy.bin — copy of ~/Documents/Archive/2020/original.bin")
        #expect(item.sizeInBytes > 0)
    }

    @Test("three identical copies offer all but the oldest")
    func threeCopies() async throws {
        let home = try FakeHome()
        let content = pattern(bytes: mb, seed: 3)
        try write(home, "Documents/b.bin", content, createdDaysAgo: 50)
        try write(home, "Documents/a.bin", content, createdDaysAgo: 10)
        try write(home, "Desktop/c.bin", content, createdDaysAgo: 5)

        let names = Set(try await home.scan([.duplicates]).names(.duplicates))

        #expect(names == ["a.bin", "c.bin"])
    }

    @Test("same size but different content is not a duplicate")
    func differentContent() async throws {
        let home = try FakeHome()
        var other = pattern(bytes: 2 * mb, seed: 7)
        // Differ only in the last byte so the 64 KB prefix hashes collide and the full hash decides.
        other[other.count - 1] &+= 1
        try write(home, "Documents/one.bin", pattern(bytes: 2 * mb, seed: 7), createdDaysAgo: 10)
        try write(home, "Documents/two.bin", other, createdDaysAgo: 5)

        let names = try await home.scan([.duplicates]).names(.duplicates)

        #expect(names.isEmpty)
    }

    @Test("a hard link is not a duplicate")
    func hardLink() async throws {
        let home = try FakeHome()
        let original = try write(home, "Documents/movie.mov", pattern(bytes: 2 * mb, seed: 1), createdDaysAgo: 10)
        let link = home.url.appendingPathComponent("Desktop/movie-link.mov")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.linkItem(at: original, to: link)

        let names = try await home.scan([.duplicates]).names(.duplicates)

        #expect(names.isEmpty)
    }

    @Test("files smaller than 1 MB are ignored")
    func smallFiles() async throws {
        let home = try FakeHome()
        let content = pattern(bytes: mb - 1, seed: 9)
        try write(home, "Documents/small-a.bin", content, createdDaysAgo: 10)
        try write(home, "Documents/small-b.bin", content, createdDaysAgo: 5)

        let names = try await home.scan([.duplicates]).names(.duplicates)

        #expect(names.isEmpty)
    }

    @Test("hidden folders, node_modules, packages and Library are not walked")
    func skippedFolders() async throws {
        let home = try FakeHome()
        let content = pattern(bytes: mb, seed: 11)
        try write(home, "Documents/kept.bin", content, createdDaysAgo: 100)
        try write(home, ".hidden/copy.bin", content, createdDaysAgo: 1)
        try write(home, "Projects/web/node_modules/pkg/copy.bin", content, createdDaysAgo: 1)
        try write(home, "Projects/repo/.git/objects/copy.bin", content, createdDaysAgo: 1)
        try write(home, "Applications/Tool.app/Contents/Resources/copy.bin", content, createdDaysAgo: 1)
        try write(home, "Library/Caches/copy.bin", content, createdDaysAgo: 1)

        let names = try await home.scan([.duplicates]).names(.duplicates)

        #expect(names.isEmpty)
    }

    @Test("an APFS clone frees nothing and is not offered")
    func apfsClone() async throws {
        let home = try FakeHome()
        let source = try write(home, "Documents/source.bin", pattern(bytes: 2 * mb, seed: 5), createdDaysAgo: 10)
        let clone = home.url.appendingPathComponent("Documents/clone.bin")
        // Only meaningful on APFS: elsewhere clonefile fails or private size is unavailable.
        guard APFSPrivateSize.of(source) != nil, clonefile(source.path, clone.path, 0) == 0 else { return }

        let names = try await home.scan([.duplicates]).names(.duplicates)

        #expect(names.isEmpty)
    }

    // MARK: Pure helpers

    @Test("copy to keep is the oldest by creation date, then the shortest path")
    func copyToKeep() throws {
        let old = candidate("/h/Documents/deep/folder/a.bin", inode: 1, created: Date(timeIntervalSince1970: 100))
        let new = candidate("/h/b.bin", inode: 2, created: Date(timeIntervalSince1970: 200))
        let undated = candidate("/h/c.bin", inode: 3, created: nil)
        #expect(CleanupCategoryScanner.copyToKeep(in: [new, undated, old])?.url == old.url)

        let short = candidate("/h/x.bin", inode: 4, created: nil)
        let long = candidate("/h/longer/x.bin", inode: 5, created: nil)
        #expect(CleanupCategoryScanner.copyToKeep(in: [long, short])?.url == short.url)
        #expect(CleanupCategoryScanner.copyToKeep(in: []) == nil)
    }

    @Test("home-relative paths use a tilde inside home and the full path outside")
    func homeRelativePath() {
        let home = URL(fileURLWithPath: "/Users/test", isDirectory: true)
        #expect(CleanupCategoryScanner.homeRelativePath(of: URL(fileURLWithPath: "/Users/test/Documents/a.mov"), home: home) == "~/Documents/a.mov")
        #expect(CleanupCategoryScanner.homeRelativePath(of: URL(fileURLWithPath: "/Users/tester/a.mov"), home: home) == "/Users/tester/a.mov")
    }

    @Test("grouper keeps one candidate per inode and buckets only colliding sizes")
    func grouperStages() {
        let a = candidate("/h/a", inode: 1, size: 10)
        let aLink = candidate("/h/z-link", inode: 1, size: 10)
        let b = candidate("/h/b", inode: 2, size: 10)
        let c = candidate("/h/c", inode: 3, size: 20)
        let d = candidate("/h/d", inode: 4, size: 30)
        let e = candidate("/h/e", inode: 5, size: 30)

        let distinct = DuplicateGrouper.distinctFiles([aLink, b, a, c])
        #expect(distinct.map(\.url.path) == ["/h/a", "/h/b", "/h/c"])

        let buckets = DuplicateGrouper.sizeCollisions([a, b, c, d, e])
        #expect(buckets.map { $0.first?.size } == [30, 10])
        #expect(buckets.allSatisfy { $0.count == 2 })
    }

    // MARK: Helpers

    /// Deterministic, non-uniform bytes so different seeds give different content.
    private func pattern(bytes: Int, seed: UInt8) -> Data {
        Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31) &+ seed })
    }

    @discardableResult
    private func write(_ home: FakeHome, _ relativePath: String, _ data: Data, createdDaysAgo days: Double) throws -> URL {
        let url = home.url.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        var values = URLResourceValues()
        let date = FakeHome.now.addingTimeInterval(-days * CleanupScanConfiguration.day)
        values.creationDate = date
        values.contentModificationDate = date
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        return url
    }

    private func candidate(_ path: String, inode: UInt64, size: Int64 = 1_048_576, created: Date? = nil) -> DuplicateCandidate {
        DuplicateCandidate(
            url: URL(fileURLWithPath: path),
            size: size,
            allocatedSize: size,
            identity: FileIdentity(device: 1, inode: inode),
            linkCount: 1,
            created: created,
            modified: nil,
            accessed: nil
        )
    }
}
