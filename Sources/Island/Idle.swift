import AppKit

/// Whether anyone can see the screen. While the displays sleep or the session
/// is locked, pollers skip their work; they catch up on their next tick after.
enum Screens {
    private(set) static var away = false
    private static var asleep = false
    private static var locked = false

    static func watch() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
            asleep = true; update()
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
            asleep = false; update()
        }
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            locked = true; update()
        }
        distributed.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            locked = false; update()
        }
    }

    private static func update() {
        let now = asleep || locked
        guard now != away else { return }
        away = now
        log("screens: \(now ? "away, pausing polls" : "back")")
    }
}

/// When a SQLite database last changed: the newest modification time of the
/// file and its write-ahead log. Polls compare it to skip reading an
/// unchanged database. nil when it can't be read (polls then read anyway).
func databaseStamp(_ path: String) -> Date? {
    let files = FileManager.default
    let stamps = [path, path + "-wal"].compactMap {
        (try? files.attributesOfItem(atPath: $0))?[.modificationDate] as? Date
    }
    return stamps.max()
}
