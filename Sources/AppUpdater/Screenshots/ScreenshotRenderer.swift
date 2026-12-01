import AppKit
import os
import SwiftUI

/// Renders the README screenshots from demo data, writes them as PNGs and quits. Launched with
/// `--render-screenshots <dir>`; the language comes from the process (`-AppleLanguages (tr)`).
@MainActor
enum ScreenshotRenderer {
    /// Lets `.task` / `.onAppear` work and layout passes settle before a snapshot.
    private static let settleDelay: Duration = .milliseconds(600)
    private static let logger = Logger(subsystem: "com.macappupdater", category: "Screenshots")

    /// Runs the render loop when screenshot mode was requested and never returns in that case;
    /// returns false otherwise so the caller starts the regular app.
    static func runIfRequested() -> Bool {
        guard let directory = ScreenshotMode.outputDirectory() else { return false }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            let succeeded = await render(to: directory)
            exit(succeeded ? EXIT_SUCCESS : EXIT_FAILURE)
        }
        app.run()
        return true
    }

    private static func render(to directory: URL) async -> Bool {
        let stage: DemoStage
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            stage = try DemoStage(now: Date())
        } catch {
            report("Screenshot setup failed: \(error.localizedDescription)")
            return false
        }
        defer { stage.environment.cleanUp() }
        await stage.prepare()
        var failures = 0
        let only = ScreenshotMode.onlyShots()
        for shot in ScreenshotPlan.shots where only?.contains(shot.name) ?? true {
            let url = directory.appendingPathComponent("\(shot.name).png")
            if await !write(shot, stage: stage, to: url) { failures += 1 }
        }
        report("Rendered \(ScreenshotPlan.shots.count - failures) of \(ScreenshotPlan.shots.count) screenshots")
        return failures == 0
    }

    private static func write(_ shot: ScreenshotPlan.Shot, stage: DemoStage, to url: URL) async -> Bool {
        let view = shot.content(stage)
            .environment(\.locale, Locale.current)
            .defaultAppStorage(stage.environment.defaults)
            // Entrance and list animations would otherwise be caught mid-flight.
            .transaction { $0.disablesAnimations = true }
        guard let image = await snapshot(of: view, shot: shot),
              let data = PNGQuantizer.pngData(from: image) else {
            report("Could not render \(shot.name)")
            return false
        }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            report("Could not write \(shot.name): \(error.localizedDescription)")
            return false
        }
    }

    /// An offscreen window hosts the view, so AppKit-backed controls (scroll views, menus, pickers)
    /// draw for real; `ImageRenderer` would show them as placeholders. Page shots use a titled window
    /// and capture its frame view, so the traffic lights and the window corners are in the picture.
    private static func snapshot(of view: some View, shot: ScreenshotPlan.Shot) async -> CGImage? {
        let host = NSHostingView(rootView: view)
        var fitted = shot.size ?? host.fittingSize
        let window = makeWindow(size: fitted, chrome: shot.hasWindowChrome)
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: fitted)
        window.orderFrontRegardless()
        // Lets the traffic lights draw in their active (coloured) state.
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: window)
        try? await Task.sleep(for: settleDelay)
        prepareScrollViews(in: host, offset: shot.scrollOffset)
        try? await Task.sleep(for: settleDelay)
        host.layoutSubtreeIfNeeded()
        if shot.size == nil {
            // Self-sized shots (the menu bar panel) grow once lazy rows have loaded; measure again.
            fitted = host.fittingSize
            window.setContentSize(fitted)
            host.frame = CGRect(origin: .zero, size: fitted)
            try? await Task.sleep(for: settleDelay)
            host.layoutSubtreeIfNeeded()
        }
        defer { window.close() }
        let captured: NSView = shot.hasWindowChrome ? (host.superview ?? host) : host
        captured.layoutSubtreeIfNeeded()
        guard let image = bitmap(of: captured, size: fitted) else { return nil }
        return shot.hasWindowChrome ? WindowChromeMask.apply(to: image, isDark: !ScreenshotMode.isLightAppearance()) : image
    }

    private static func makeWindow(size: CGSize, chrome: Bool) -> NSWindow {
        let style: NSWindow.StyleMask = chrome
            ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            : [.borderless]
        let window = FocusedWindow(
            contentRect: CGRect(origin: CGPoint(x: -10_000, y: -10_000), size: size),
            styleMask: style, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: ScreenshotMode.isLightAppearance() ? .aqua : .darkAqua)
        if chrome { WindowChrome.configure(window) }
        return window
    }

    private static func bitmap(of view: NSView, size: CGSize) -> CGImage? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * ScreenshotPlan.scale), pixelsHigh: Int(size.height * ScreenshotPlan.scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        view.cacheDisplay(in: CGRect(origin: .zero, size: size), to: rep)
        return rep.cgImage
    }

    /// Hides scrollers (they would flash in the shot) and scrolls the page, the widest scroll view,
    /// down by `offset` points, at most to its end.
    private static func prepareScrollViews(in root: NSView, offset: CGFloat) {
        let scrollViews = descendants(of: root).compactMap { $0 as? NSScrollView }
        for scrollView in scrollViews {
            scrollView.hasVerticalScroller = false
            scrollView.hasHorizontalScroller = false
        }
        guard offset > 0,
              let page = scrollViews.max(by: { $0.frame.width < $1.frame.width }),
              let document = page.documentView else { return }
        let overflow = document.frame.height - page.contentView.bounds.height
        guard overflow > 0 else { return }
        let distance = min(offset, overflow)
        let target = document.isFlipped ? distance : overflow - distance
        page.contentView.scroll(to: NSPoint(x: 0, y: target))
        page.reflectScrolledClipView(page.contentView)
    }

    private static func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants(of:))
    }

    /// Progress goes to stderr too, because the render script runs the binary from a terminal.
    private static func report(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}

/// Draws as the frontmost window (coloured traffic lights, active vibrancy) without taking focus.
private final class FocusedWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}
