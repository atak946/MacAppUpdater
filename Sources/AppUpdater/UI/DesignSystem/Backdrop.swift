import AppKit
import SwiftUI

/// Flat graphite window background. `isAnimated` is kept for call sites; nothing moves any more.
struct AppBackdrop: View {
    var isAnimated = true

    var body: some View {
        Theme.Palette.canvas
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Tiled monochrome noise at very low opacity; removes gradient banding and adds texture.
struct GrainOverlay: View {
    var body: some View {
        Rectangle()
            .fill(ImagePaint(image: Image(nsImage: Self.noise), scale: 0.5))
            .opacity(0.05)
            .blendMode(.overlay)
    }

    private static let noise: NSImage = {
        let side = 128
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
            samplesPerPixel: 1, hasAlpha: false, isPlanar: false,
            colorSpaceName: .deviceWhite, bytesPerRow: side, bitsPerPixel: 8
        ), let data = rep.bitmapData else { return NSImage() }
        var generator = SystemRandomNumberGenerator()
        for index in 0..<(side * side) {
            data[index] = UInt8.random(in: 0...255, using: &generator)
        }
        let image = NSImage(size: NSSize(width: side, height: side))
        image.addRepresentation(rep)
        return image
    }()
}

/// AppKit vibrancy (the Finder/Mail sidebar material): blurs whatever is behind the window.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}
