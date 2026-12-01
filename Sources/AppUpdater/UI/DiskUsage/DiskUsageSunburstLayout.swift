import CoreGraphics
import Foundation
import MaintenanceCore

/// Angles and rings of the Disk Usage sunburst, computed once per folder: the inner ring holds the
/// children of the folder on screen, the outer ring their children. Pure geometry, no drawing.
struct DiskUsageSunburstLayout {
    struct Segment: Identifiable {
        var id: String { node.id }
        let node: DiskUsageNode
        /// The inner-ring segment this one sits on; nil on the inner ring.
        let parentID: String?
        /// 0 inner, 1 outer.
        let ring: Int
        /// Radians, clockwise from 12 o'clock.
        let start: Double
        let end: Double
        /// 0 for the largest sibling, counting up.
        let rank: Int
        /// Index of the inner-ring item this segment belongs to; picks its `--ramp-N` grey.
        let family: Int
    }

    struct Radii {
        let innerStart: CGFloat
        let innerEnd: CGFloat
        let outerStart: CGFloat
        let outerEnd: CGFloat

        init(diameter: CGFloat) {
            let radius = diameter / 2
            // Demo viewBox ±150: inner ring 78…112, outer ring 115…146.
            innerStart = radius * 78 / 150
            innerEnd = radius * 112 / 150
            outerStart = radius * 115 / 150
            outerEnd = radius * 146 / 150
        }
    }

    /// Slivers narrower than this are not drawn (or hit-tested).
    private static let minSweep = 0.004

    let segments: [Segment]

    init(folder: DiskUsageNode) {
        let total = Double(max(folder.sizeInBytes, 1))
        var result: [Segment] = []
        var angle = 0.0
        for (rank, child) in folder.children.enumerated() {
            let sweep = Double(child.sizeInBytes) / total * 2 * .pi
            if sweep >= Self.minSweep {
                result.append(Segment(
                    node: child, parentID: nil, ring: 0, start: angle, end: angle + sweep, rank: rank, family: rank
                ))
                result += Self.outerSegments(of: child, family: rank, start: angle, sweep: sweep)
            }
            angle += sweep
        }
        segments = result
    }

    private static func outerSegments(of child: DiskUsageNode, family: Int, start: Double, sweep: Double) -> [Segment] {
        let total = Double(max(child.sizeInBytes, 1))
        var angle = start
        var result: [Segment] = []
        for (rank, grandchild) in child.children.enumerated() {
            let part = Double(grandchild.sizeInBytes) / total * sweep
            if part >= minSweep {
                result.append(Segment(
                    node: grandchild, parentID: child.id, ring: 1, start: angle, end: angle + part, rank: rank, family: family
                ))
            }
            angle += part
        }
        return result
    }

    /// The segment under `point` (in a square of `diameter`), if any.
    func segment(at point: CGPoint, diameter: CGFloat) -> Segment? {
        let radii = Radii(diameter: diameter)
        let dx = point.x - diameter / 2
        let dy = point.y - diameter / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        let ring: Int
        switch distance {
        case radii.innerStart...radii.innerEnd: ring = 0
        case radii.outerStart...radii.outerEnd: ring = 1
        default: return nil
        }
        // atan2 measured from 12 o'clock, clockwise (y grows downward).
        var angle = atan2(Double(dx), Double(-dy))
        if angle < 0 { angle += 2 * .pi }
        return segments.first { $0.ring == ring && angle >= $0.start && angle < $0.end }
    }

    func segment(id: String?) -> Segment? {
        guard let id else { return nil }
        return segments.first { $0.id == id }
    }
}
