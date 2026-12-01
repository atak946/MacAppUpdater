import AppKit
import CoreGraphics

/// Cuts a rendered window to the demo's rounded corners (`--r-window: 12px`) and adds the dark theme's
/// inner edge light (`inset 0 0 0 0.5px rgba(255,255,255,.1)`); offscreen windows get neither from AppKit.
@MainActor
enum WindowChromeMask {
    static let cornerRadius: CGFloat = 12

    static func apply(to image: CGImage, isDark: Bool) -> CGImage? {
        let width = image.width
        let height = image.height
        let scale = CGFloat(width) / ScreenshotPlan.windowSize.width
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let radius = cornerRadius * scale
        let path = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        context.addPath(path)
        context.clip()
        context.draw(image, in: bounds)
        let inset = 0.25 * scale
        let edge = CGPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset),
            cornerWidth: radius - inset, cornerHeight: radius - inset, transform: nil
        )
        context.addPath(edge)
        context.setLineWidth(0.5 * scale)
        context.setStrokeColor(isDark ? CGColor(gray: 1, alpha: 0.1) : CGColor(gray: 0, alpha: 0.22))
        context.strokePath()
        return context.makeImage()
    }
}
