import Foundation
import os

/// Narrows candidates to sets of byte-identical files: same size, then same first-64 KB hash,
/// then same full SHA-256. Hashing happens only inside collisions, biggest sizes first,
/// and never reads more than `fullHashBudget` bytes in full (groups that would exceed it are skipped).
struct DuplicateGrouper: Sendable {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "DuplicateGrouper")
    /// Bytes read for full hashes per scan (20 GB).
    static let defaultFullHashBudget: Int64 = 20 * 1_024 * CleanupScanConfiguration.megabyte

    let hasher: FileContentHasher
    let fullHashBudget: Int64

    /// Groups of at least two distinct files (no two hard links of one file) with identical content.
    func identicalGroups(_ candidates: [DuplicateCandidate]) throws -> [[DuplicateCandidate]] {
        var remaining = fullHashBudget
        var groups: [[DuplicateCandidate]] = []
        for sizeGroup in Self.sizeCollisions(Self.distinctFiles(candidates)) {
            try Task.checkCancellation()
            for prefixGroup in prefixCollisions(sizeGroup) {
                let cost = prefixGroup[0].size * Int64(prefixGroup.count)
                guard cost <= remaining else {
                    Self.logger.info("Duplicate group skipped: full-hash budget would be exceeded")
                    continue
                }
                remaining -= cost
                groups += try fullCollisions(prefixGroup)
            }
        }
        return groups
    }

    // MARK: Stages

    /// One candidate per device+inode (hard links free nothing), in path order for stable results.
    static func distinctFiles(_ candidates: [DuplicateCandidate]) -> [DuplicateCandidate] {
        var seen = Set<FileIdentity>()
        return candidates
            .sorted { $0.url.path < $1.url.path }
            .filter { seen.insert($0.identity).inserted }
    }

    /// Same-size buckets with at least two files, largest size first.
    static func sizeCollisions(_ candidates: [DuplicateCandidate]) -> [[DuplicateCandidate]] {
        Dictionary(grouping: candidates) { $0.size }
            .filter { $0.value.count > 1 }
            .sorted { $0.key > $1.key }
            .map { $0.value }
    }

    private func prefixCollisions(_ group: [DuplicateCandidate]) -> [[DuplicateCandidate]] {
        let hashed: [(digest: Data, candidate: DuplicateCandidate)] = group.compactMap { candidate in
            hasher.prefixDigest(of: candidate.url).map { (digest: $0, candidate: candidate) }
        }
        return Self.collisions(hashed)
    }

    private func fullCollisions(_ group: [DuplicateCandidate]) throws -> [[DuplicateCandidate]] {
        var hashed: [(digest: Data, candidate: DuplicateCandidate)] = []
        for candidate in group {
            guard let digest = try hasher.fullDigest(of: candidate.url, expectedSize: candidate.size) else { continue }
            hashed.append((digest: digest, candidate: candidate))
        }
        return Self.collisions(hashed)
    }

    /// Buckets sharing a digest, keeping only buckets of two or more.
    private static func collisions(_ hashed: [(digest: Data, candidate: DuplicateCandidate)]) -> [[DuplicateCandidate]] {
        Dictionary(grouping: hashed) { $0.digest }
            .values
            .filter { $0.count > 1 }
            .map { bucket in bucket.map { $0.candidate } }
    }
}
