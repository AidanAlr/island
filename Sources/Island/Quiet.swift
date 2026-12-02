import AppKit

/// Notices when something is full screen (a video, mostly), so the island can
/// keep out of the way: no wings, no "done" banners, other banners small.
final class FullScreenWatcher {
    private(set) var active = false
    var onChange: (() -> Void)?
    private var timer: Timer?

    /// Listing every window is a round trip to the WindowServer, so it runs
    /// when something likely changed (a space switch, which is what native
    /// full screen is, or another app in front) and otherwise only every few
    /// seconds, for windows that grow to full screen in place.
    func start() {
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.check() }
        timer?.tolerance = 1
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.checkSoon() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.checkSoon() }
    }

    /// Now, and again once a space or window animation has put the new
    /// windows on screen.
    private func checkSoon() {
        check()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.check() }
    }

    private func check() {
        guard !Screens.away else { return }
        let now = Config.shared.quietInFullScreen != false
            && (ProcessInfo.processInfo.environment["ISLAND_FORCE_FULLSCREEN"] != nil || Self.somethingFullScreen())
        guard now != active else { return }
        active = now
        log("full screen: \(now ? "quiet" : "normal")")
        onChange?()
    }

    /// An app window covering a whole screen, up to the notch's lower edge
    /// (full-screen windows sit below the camera housing). Tiled or maximized
    /// windows stop at the menu bar or sketchybar, below that, so they don't count.
    static func somethingFullScreen() -> Bool {
        // Kept as Foundation objects: bridging every window's dictionary to
        // Swift cost more than the WindowServer call.
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as NSArray?,
            let primary = NSScreen.screens.first?.frame
        else { return false }
        // CG window bounds are top-left origin, from the primary screen.
        let screens = NSScreen.screens.map {
            let top = $0.safeAreaInsets.top
            return CGRect(
                x: $0.frame.minX, y: primary.maxY - $0.frame.maxY + top,
                width: $0.frame.width, height: $0.frame.height - top)
        }
        let me = ProcessInfo.processInfo.processIdentifier
        return windows.contains { item in
            guard let window = item as? NSDictionary,
                  (window[kCGWindowLayer] as? NSNumber)?.intValue == 0,
                  (window[kCGWindowOwnerPID] as? NSNumber)?.int32Value != me,
                  let bounds = window[kCGWindowBounds] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return screens.contains { rect.insetBy(dx: -1, dy: -1).contains($0) }
        }
    }
}
