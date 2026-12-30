import AppKit
import CoreGraphics

extension Notification.Name {
    static let displayReconfigured = Notification.Name("displaytruescale.reconfigured")
    static let remoteModeRequest = Notification.Name("dev.etnik.displaytruescale.set")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let settleDelay = 2.0
    private static let launchDelay = 4.0
    private static let retryDelay = 2.0
    private static let restoreAttempts = 8
    private static let updateCheckDelay = 15.0
    private static let updateCheckInterval = 24.0 * 60 * 60

    private let preferences = Preferences()
    private lazy var brightness = BrightnessController(preferences: preferences)
    private lazy var store = DisplayStore(preferences: preferences, brightness: brightness)
    private var statusController: StatusController?
    private var pendingWork: DispatchWorkItem?
    private var awaitingRestore = Set<CGDirectDisplayID>()
    private var rediscoverBrightness = false
    private var reconnected = Set<CGDirectDisplayID>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusController = StatusController(store: store)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.updateCheckDelay) { [weak self] in
            self?.store.checkForUpdate()
        }
        Timer.scheduledTimer(withTimeInterval: Self.updateCheckInterval, repeats: true) { [weak self] _ in
            self?.store.checkForUpdate()
        }
        LoginItem.repairIfMoved()

        DistributedNotificationCenter.default().addObserver(forName: .remoteModeRequest, object: nil, queue: .main) { [weak self] note in
            self?.handleRemoteRequest(note.userInfo ?? [:])
        }

        NotificationCenter.default.addObserver(forName: .displayReconfigured, object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            if let added = note.userInfo?["added"] as? CGDirectDisplayID {
                self.reconnected.insert(added)
                self.awaitingRestore.insert(added)
                self.rediscoverBrightness = true
            }
            self.scheduleSettle(after: Self.settleDelay)
        }

        CGDisplayRegisterReconfigurationCallback({ display, flags, _ in
            guard !flags.contains(.beginConfigurationFlag) else { return }
            let connected = flags.contains(.addFlag) || flags.contains(.enabledFlag)
            NotificationCenter.default.post(
                name: .displayReconfigured,
                object: nil,
                userInfo: connected ? ["added": display] : nil
            )
        }, nil)

        awaitingRestore = Set(DisplayCatalog.onlineDisplays().map(\.id))
        scheduleSettle(after: Self.launchDelay)
    }

    private func scheduleSettle(after delay: TimeInterval) {
        pendingWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.settle() }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func settle() {
        let displays = DisplayCatalog.onlineDisplays()
        brightness.sync(with: displays, rediscover: rediscoverBrightness)
        rediscoverBrightness = false
        brightness.reapplySoftware()
        restoreSavedModes(attempt: 1)
        store.refresh()
        reconnected.forEach(store.displayReconnected)
        reconnected.removeAll()
    }

    private func handleRemoteRequest(_ request: [AnyHashable: Any]) {
        guard let name = request["display"] as? String,
              let width = request["width"] as? Int,
              let height = request["height"] as? Int else { return }
        store.refresh()
        guard let display = store.displays.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) else { return }
        let matching = display.resolutions.filter { $0.pointWidth == width && $0.pointHeight == height }
        guard let resolution = matching.first(where: \.isHiDPI) ?? matching.first else { return }
        let refresh = request["refresh"] as? Int ?? display.currentMode?.signature.refreshRate ?? 0
        guard let mode = display.bestMode(for: resolution, preferredRefresh: refresh) else { return }
        store.choose(mode, on: display)
    }

    private func restoreSavedModes(attempt: Int) {
        let displays = DisplayCatalog.onlineDisplays()
        awaitingRestore.formIntersection(displays.map(\.id))
        for display in displays where awaitingRestore.contains(display.id) {
            guard preferences.reappliesOnConnect(display.key), let saved = preferences.savedMode(for: display.key) else {
                awaitingRestore.remove(display.id)
                continue
            }
            if display.currentMode?.signature == saved {
                awaitingRestore.remove(display.id)
            } else if let mode = display.mode(matching: saved) {
                ModeSwitcher.select(mode.number, on: display.id)
            }
        }
        guard !awaitingRestore.isEmpty else {
            store.refresh()
            return
        }
        guard attempt < Self.restoreAttempts else {
            awaitingRestore.removeAll()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
            self?.restoreSavedModes(attempt: attempt + 1)
        }
    }
}

func rememberCurrentModes() {
    let preferences = Preferences()
    for display in DisplayCatalog.onlineDisplays() {
        guard let mode = display.currentMode else { continue }
        preferences.trust(mode.signature, for: display.key)
        preferences.setSavedMode(mode.signature, for: display.key)
        print("\(display.name): \(mode.resolution.summary) at \(mode.refreshTitle)")
    }
}

func printModes() {
    for display in DisplayCatalog.onlineDisplays() {
        print("\(display.name) [\(display.key)]")
        if let unlock = display.modeUnlock {
            print("  2x modes: \(unlock.isInstalled ? "unlocked" : "not unlocked") for native \(unlock.nativeWidth) × \(unlock.nativeHeight)")
        }
        for format in display.colorFormats {
            print("  color format: \(format.title)\(format == display.currentColorFormat ? "  (current)" : "")")
        }
        for resolution in display.resolutions {
            let modes = display.modes(for: resolution)
            let rates = modes.map { "\($0.signature.refreshRate)" }.joined(separator: "/")
            let marks = [
                modes.contains { $0.number == display.currentModeNumber } ? "current" : nil,
                modes.allSatisfy(\.isUnlisted) ? "not in Settings" : nil
            ].compactMap { $0 }.joined(separator: ", ")
            print("  \(resolution.summary) @ \(rates) Hz\(marks.isEmpty ? "" : "  (\(marks))")")
        }
    }
}

func requestMode(_ values: [String]) -> Bool {
    guard values.count == 2 else { return false }
    let parts = values[1].split(whereSeparator: { "x@".contains($0) }).compactMap { Int($0) }
    guard parts.count >= 2 else { return false }
    var request: [String: Any] = ["display": values[0], "width": parts[0], "height": parts[1]]
    if parts.count > 2 { request["refresh"] = parts[2] }
    DistributedNotificationCenter.default().postNotificationName(.remoteModeRequest, object: nil, userInfo: request, deliverImmediately: true)
    return true
}

let arguments = CommandLine.arguments.dropFirst()

if arguments.contains("--remember-current") {
    rememberCurrentModes()
} else if let index = arguments.firstIndex(of: "--render-panel") {
    guard let path = arguments.dropFirst(index - arguments.startIndex + 1).first else { exit(64) }
    let preferences = Preferences()
    let store = DisplayStore(preferences: preferences, brightness: BrightnessController(preferences: preferences))
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    store.refresh()
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        store.refresh()
        do {
            try PanelSnapshot.write(to: URL(fileURLWithPath: path), store: store, expandsAdvanced: arguments.contains("--expanded"))
            exit(0)
        } catch {
            print("could not render the panel")
            exit(1)
        }
    }
    app.run()
} else if arguments.contains("--check-update") {
    let done = DispatchSemaphore(value: 0)
    UpdateChecker.fetchAvailableUpdate { result in
        switch result {
        case .success(let update?): print("version \(update.version) is available: \(update.page.absoluteString)")
        case .success(nil): print("version \(UpdateChecker.currentVersion) is up to date, or no release is published")
        case .failure(let error): print("update check failed: \(error.localizedDescription)")
        }
        done.signal()
    }
    done.wait()
} else if arguments.contains("--enable-login") {
    do {
        try LoginItem.setEnabled(true)
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
} else if let index = arguments.firstIndex(of: "--render-iconset") {
    guard let path = arguments.dropFirst(index - arguments.startIndex + 1).first else { exit(64) }
    do {
        try Icon.writeIconset(to: URL(fileURLWithPath: path))
    } catch {
        print("could not write the icon set: \(error.localizedDescription)")
        exit(1)
    }
} else if let index = arguments.firstIndex(of: "--set") {
    guard requestMode(Array(arguments[arguments.index(after: index)...])) else {
        print("usage: DisplayTrueScale --set <display name> <width>x<height>[@<hz>]")
        exit(64)
    }
} else if arguments.contains("--list") {
    printModes()
} else {
    let bundleID = Bundle.main.bundleIdentifier
    let alreadyRunning = bundleID.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0).count > 1 } ?? false
    if !alreadyRunning {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
