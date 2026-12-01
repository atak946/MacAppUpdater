import MaintenanceCore
import SwiftUI

/// What the Startup Items page shows for the current filter, sort and search, computed once per body pass.
@MainActor
struct StartupPageContent {
    let model: StartupModel
    let filter: StartupFilter
    let sort: StartupSort
    let search: String

    /// Items after the Apple toggle and the search, before the filter (the filter counts use these).
    let searched: [StartupItem]
    /// Filtered and sorted: third-party jobs first, then Apple's own under their divider.
    let visible: [StartupItem]

    init(model: StartupModel, filter: StartupFilter, sort: StartupSort, search: String) {
        self.model = model
        self.filter = filter
        self.sort = sort
        self.search = search
        let searched = SearchQuery(search).filter(model.visibleItems) { $0.matchesSearchFields }
        self.searched = searched
        let sorted = searched.filter { filter.matches($0) }.sorted(by: sort.areInIncreasingOrder)
        self.visible = sorted.filter { !$0.isAppleItem } + sorted.filter(\.isAppleItem)
    }

    var ownItems: [StartupItem] { visible.filter { !$0.isAppleItem } }
    var appleItems: [StartupItem] { visible.filter(\.isAppleItem) }

    func count(for filter: StartupFilter) -> Int {
        searched.reduce(0) { $0 + (filter.matches($1) ? 1 : 0) }
    }

    /// The focal point: the first enabled job without a developer signature.
    var calloutItem: StartupItem? {
        guard !model.isReading, filter != .unsigned else { return nil }
        return model.items
            .filter { $0.isUnsigned && $0.isEnabled && !$0.isAppleItem }
            .sorted(by: StartupSort.name.areInIncreasingOrder)
            .first
    }

    /// The selection when it is still listed, else the callout's item, else the first row.
    func resolved(_ selection: StartupItem.ID?) -> StartupItem? {
        if let selection, let item = model.visibleItems.first(where: { $0.id == selection }) { return item }
        return calloutItem ?? visible.first
    }
}
