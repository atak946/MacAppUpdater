import SwiftUI

/// Lets the page on screen put its own controls (search, primary action…) into the window's
/// unified toolbar, like the demo, instead of a header row inside the page.
@MainActor
@Observable
final class PageToolbarSlot {
    fileprivate(set) var content: AnyView?
    fileprivate var owner: UUID?
}

private struct PageToolbarSlotKey: EnvironmentKey {
    static let defaultValue: PageToolbarSlot? = nil
}

extension EnvironmentValues {
    var pageToolbarSlot: PageToolbarSlot? {
        get { self[PageToolbarSlotKey.self] }
        set { self[PageToolbarSlotKey.self] = newValue }
    }
}

private struct PageToolbarModifier<Items: View>: ViewModifier {
    let items: Items
    @Environment(\.pageToolbarSlot) private var slot
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear(perform: publish)
            .onDisappear {
                guard let slot, slot.owner == id else { return }
                slot.content = nil
                slot.owner = nil
            }
    }

    private func publish() {
        guard let slot else { return }
        slot.owner = id
        slot.content = AnyView(items)
    }
}

extension View {
    /// Puts `items` into the window toolbar's trailing area while this page is on screen.
    /// The items should read live state from observable models, not captured values.
    func windowToolbar<Items: View>(@ViewBuilder _ items: () -> Items) -> some View {
        modifier(PageToolbarModifier(items: items()))
    }
}
