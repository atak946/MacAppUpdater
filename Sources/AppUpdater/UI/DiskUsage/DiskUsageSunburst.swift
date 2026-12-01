import MaintenanceCore
import SwiftUI

/// Demo `.sunburst`: the inner ring holds the children of the folder on screen, the outer ring their
/// largest children, in neutral `--ramp` greys. Hovering dims everything but the hovered family to
/// 40%; checked items are painted in the accent. The middle names what is hovered, else the folder.
/// Drawn in one Canvas pass.
struct DiskUsageSunburst: View {
    let folder: DiskUsageNode
    /// "Home" for the home folder, else the folder's name.
    let title: String
    let layout: DiskUsageSunburstLayout
    /// Shared with the table, so hovering either side lights up the other.
    @Binding var hoveredID: String?
    let selection: Set<String>
    /// Called with the inner-ring folder, then the outer one when it can be opened too.
    let onOpen: ([DiskUsageNode]) -> Void

    var diameter: CGFloat = DiskUsageStyle.sunburstDiameter

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Canvas { context, _ in draw(in: &context) }
                .id(colorScheme)
            centerLabel
                .frame(maxWidth: 130)
                .allowsHitTesting(false)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point): setHovered(layout.segment(at: point, diameter: diameter)?.id)
            case .ended: setHovered(nil)
            }
        }
        .onTapGesture(coordinateSpace: .local) { point in
            guard let segment = layout.segment(at: point, diameter: diameter) else { return }
            open(segment)
        }
        .animation(.easeOut(duration: 0.18), value: hoveredID)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Sunburst chart of \(title)"))
        .accessibilityValue(Text(accessibilitySummary))
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext) {
        let radii = DiskUsageSunburstLayout.Radii(diameter: diameter)
        let center = CGPoint(x: diameter / 2, y: diameter / 2)
        let hovered = layout.segment(id: hoveredID)
        for segment in layout.segments {
            let inner = segment.ring == 0 ? radii.innerStart : radii.outerStart
            let outer = segment.ring == 0 ? radii.innerEnd : radii.outerEnd
            let path = Self.annulus(center: center, inner: inner, outer: outer, start: segment.start, end: segment.end)
            var layer = context
            if let hovered, !Self.isHot(segment, hovered: hovered) { layer.opacity = 0.4 }
            layer.fill(path, with: .color(color(for: segment)))
            // `--ring-gap`: the page color between segments.
            layer.stroke(path, with: .color(Theme.Palette.canvas), lineWidth: 1.5)
        }
    }

    /// Demo `hover(idx, kid)`: the hovered family stays lit; an outer segment lights only itself and its parent.
    private static func isHot(_ segment: DiskUsageSunburstLayout.Segment, hovered: DiskUsageSunburstLayout.Segment) -> Bool {
        guard segment.family == hovered.family else { return false }
        return hovered.ring == 0 || segment.ring == 0 || segment.id == hovered.id
    }

    private static func annulus(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double) -> Path {
        // Canvas angles run clockwise from 3 o'clock; ours from 12 o'clock.
        let from = Angle(radians: start - .pi / 2)
        let to = Angle(radians: end - .pi / 2)
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: from, endAngle: to, clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: to, endAngle: from, clockwise: true)
        path.closeSubpath()
        return path
    }

    /// Inner ring: `--ramp-i`. Outer ring: the same grey at fill-opacity 0.62 − 0.08·j. Checked: the accent.
    private func color(for segment: DiskUsageSunburstLayout.Segment) -> Color {
        let familyID = segment.parentID ?? segment.id
        let base = selection.contains(familyID) ? DiskUsageStyle.tint : DiskUsageStyle.ramp(segment.family)
        guard segment.ring == 1 else { return base }
        return base.opacity(max(0.14, 0.62 - Double(segment.rank) * 0.08))
    }

    // MARK: Center

    private var centerLabel: some View {
        let hovered = layout.segment(id: hoveredID)
        let node = hovered?.node ?? folder
        let parts = DiskUsageStyle.bytesParts(node.sizeInBytes)
        return VStack(spacing: 0) {
            Text(centerTitle(hovered))
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            (Text(parts.number)
                + Text(verbatim: "\u{2009}")
                + Text(parts.unit).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.Palette.textSecondary))
                .font(.system(size: 26, weight: .semibold).monospacedDigit())
                .tracking(-0.4)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(hovered == nil
                 ? String(localized: "\(folder.fileCount.formatted()) files")
                 : String(localized: "\(DiskUsageStyle.percent(share(of: node))) of \(title)"))
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
    }

    /// "Developer", or "Developer › Xcode DerivedData" for an outer segment.
    private func centerTitle(_ hovered: DiskUsageSunburstLayout.Segment?) -> String {
        guard let hovered else { return title }
        let name = DiskUsageStyle.displayName(hovered.node)
        guard let parent = layout.segment(id: hovered.parentID)?.node else { return name }
        return "\(parent.name) › \(name)"
    }

    private func share(of node: DiskUsageNode) -> Double {
        Double(node.sizeInBytes) / Double(max(folder.sizeInBytes, 1))
    }

    // MARK: Interaction

    private func setHovered(_ id: String?) {
        if hoveredID != id { hoveredID = id }
    }

    private func open(_ segment: DiskUsageSunburstLayout.Segment) {
        if segment.ring == 0 {
            guard DiskUsageStyle.canOpen(segment.node) else { return }
            onOpen([segment.node])
            return
        }
        guard let parent = layout.segment(id: segment.parentID)?.node, DiskUsageStyle.canOpen(parent) else { return }
        onOpen(DiskUsageStyle.canOpen(segment.node) ? [parent, segment.node] : [parent])
    }

    private var accessibilitySummary: String {
        folder.children.prefix(5)
            .map { "\(DiskUsageStyle.displayName($0)) \(DiskUsageStyle.bytes($0.sizeInBytes))" }
            .joined(separator: ", ")
    }
}
