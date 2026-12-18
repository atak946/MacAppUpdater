import Foundation

/// Sends items to the performer registered for their category (Homebrew, `simctl`, `docker`, app
/// uninstall...) and everything else to `inner` (normally `TrashCleaner`). Runs of consecutive items
/// with the same route are cleaned together, so progress callbacks keep the caller's item order.
public struct RoutingCleanupPerformer: CleanupPerforming {
    private let inner: any CleanupPerforming
    private let routes: [CleanupCategory: any CleanupPerforming]

    public init(
        inner: any CleanupPerforming,
        homebrew: any CleanupPerforming = HomebrewOldVersionsCleaner(),
        routes: [CleanupCategory: any CleanupPerforming] = [:]
    ) {
        self.inner = inner
        self.routes = routes.merging([.homebrewOldVersions: homebrew]) { existing, _ in existing }
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        var trashed: [CleanupItem.ID: URL] = [:]
        for run in runs(of: items) {
            let performer = run.first.flatMap { routes[$0.category] } ?? inner
            let result = await performer.clean(run, progress: progress)
            removed += result.removed
            failed += result.failed
            trashed.merge(result.trashedLocations) { _, new in new }
        }
        return CleanupResult(removed: removed, failed: failed, trashedLocations: trashed)
    }

    // MARK: Helpers

    /// The route key of an item: its category when it has a dedicated performer, nil for `inner`.
    private func route(of item: CleanupItem) -> CleanupCategory? {
        routes[item.category] == nil ? nil : item.category
    }

    /// Splits `items` into consecutive runs that share a route, preserving order.
    func runs(of items: [CleanupItem]) -> [[CleanupItem]] {
        items.reduce(into: [[CleanupItem]]()) { runs, item in
            if let last = runs.last?.last, route(of: last) == route(of: item) {
                runs[runs.count - 1].append(item)
            } else {
                runs.append([item])
            }
        }
    }
}
