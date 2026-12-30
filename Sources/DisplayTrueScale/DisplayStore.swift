import AppKit
import Combine

struct PendingConfirmation {
    let title: String
    var remaining: Int
    let keep: () -> Void
    let revert: () -> Void
}

final class DisplayStore: ObservableObject {
    private static let confirmationSeconds = 15
    private static let verificationDelay = 1.5

    @Published private(set) var displays: [Display] = []
    @Published private(set) var levels: [String: Double] = [:]
    @Published private(set) var kinds: [String: BrightnessKind] = [:]
    @Published private(set) var pending: [String: PendingConfirmation] = [:]
    @Published private(set) var failures: [String: String] = [:]
    @Published private(set) var restores: [String: Bool] = [:]
    @Published private(set) var opensAtLogin = LoginItem.isEnabled
    @Published private(set) var awaitingReconnect: Set<String> = []
    @Published private(set) var update: AvailableUpdate?
    @Published private(set) var loginFailure: String?

    var onNeedsAttention: (() -> Void)?

    private let preferences: Preferences
    private let brightness: BrightnessController
    private var countdown: Timer?

    init(preferences: Preferences, brightness: BrightnessController) {
        self.preferences = preferences
        self.brightness = brightness
        brightness.onChange = { [weak self] in self?.refreshBrightness() }
    }

    func refresh() {
        displays = DisplayCatalog.onlineDisplays()
        brightness.sync(with: displays, rediscover: false)
        restores = Dictionary(uniqueKeysWithValues: displays.map { ($0.key, preferences.reappliesOnConnect($0.key)) })
        refreshBrightness()
    }

    func setModesUnlocked(_ unlocked: Bool, on display: Display) {
        guard let unlock = display.modeUnlock else { return }
        failures[display.key] = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome = Result { unlocked ? try unlock.install() : try unlock.remove() }
            DispatchQueue.main.async {
                guard let self else { return }
                switch outcome {
                case .success:
                    self.awaitingReconnect.insert(display.key)
                case .failure(let error):
                    self.failures[display.key] = error.localizedDescription
                }
                self.refresh()
            }
        }
    }

    func displayReconnected(_ id: CGDirectDisplayID) {
        guard let display = displays.first(where: { $0.id == id }) else { return }
        awaitingReconnect.remove(display.key)
    }

    func checkForUpdate() {
        UpdateChecker.fetchAvailableUpdate { [weak self] result in
            guard case .success(let update) = result else { return }
            DispatchQueue.main.async { self?.update = update }
        }
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginFailure = nil
        } catch {
            loginFailure = error.localizedDescription
        }
        opensAtLogin = LoginItem.isEnabled
    }

    func setBrightness(_ level: Double, on display: Display) {
        levels[display.key] = level
        brightness.backend(for: display)?.setLevel(level)
    }

    func setRestores(_ enabled: Bool, on display: Display) {
        preferences.setReappliesOnConnect(enabled, for: display.key)
        preferences.setSavedMode(enabled ? display.currentMode?.signature : nil, for: display.key)
        restores[display.key] = enabled
    }

    func choose(_ mode: DisplayMode, on display: Display) {
        guard mode.number != display.currentModeNumber else { return }
        let previous = display.currentModeNumber
        settlePending(for: display.key)
        failures[display.key] = nil
        let label = "\(mode.resolution.summary) at \(mode.refreshTitle)"
        guard ModeSwitcher.select(mode.number, on: display.id) else {
            failures[display.key] = "The display refused \(label)."
            return
        }
        afterSwitch { [weak self] in
            guard let self else { return }
            guard ModeSwitcher.currentModeNumber(display.id) == mode.number else {
                self.failures[display.key] = "The display did not switch to \(label)."
                return
            }
            guard mode.isUnlisted, !self.preferences.isTrusted(mode.signature, for: display.key) else {
                self.remember(mode, for: display.key)
                return
            }
            self.confirm(label, for: display.key) { [weak self] in
                self?.preferences.trust(mode.signature, for: display.key)
                self?.remember(mode, for: display.key)
            } revert: {
                ModeSwitcher.select(previous, on: display.id)
            }
        }
    }

    func choose(_ format: ColorFormat, on display: Display) {
        guard format != display.currentColorFormat else { return }
        let previous = display.currentColorFormat
        settlePending(for: display.key)
        failures[display.key] = nil
        guard ModeSwitcher.select(format, on: display.id) else {
            failures[display.key] = "The display refused \(format.title)."
            return
        }
        afterSwitch { [weak self] in
            guard let self else { return }
            let current = self.displays.first { $0.key == display.key }?.currentColorFormat
            guard current == format else {
                self.failures[display.key] = "The display did not switch to \(format.title)."
                return
            }
            guard let previous else { return }
            self.confirm(format.title, for: display.key, keep: {}) {
                ModeSwitcher.select(previous, on: display.id)
            }
        }
    }

    func keep(_ display: Display) {
        pending.removeValue(forKey: display.key)?.keep()
    }

    func revert(_ display: Display) {
        revert(key: display.key)
    }

    private func afterSwitch(_ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.verificationDelay) { [weak self] in
            self?.refresh()
            work()
        }
    }

    private func confirm(_ title: String, for key: String, keep: @escaping () -> Void, revert: @escaping () -> Void) {
        pending[key] = PendingConfirmation(title: title, remaining: Self.confirmationSeconds, keep: keep, revert: revert)
        startCountdown()
        onNeedsAttention?()
    }

    private func settlePending(for key: String) {
        pending.removeValue(forKey: key)?.keep()
    }

    private func remember(_ mode: DisplayMode, for key: String) {
        guard preferences.reappliesOnConnect(key) else { return }
        preferences.setSavedMode(mode.signature, for: key)
    }

    private func revert(key: String) {
        guard let confirmation = pending.removeValue(forKey: key) else { return }
        confirmation.revert()
        afterSwitch {}
    }

    private func startCountdown() {
        guard countdown == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        countdown = timer
    }

    private func tick() {
        for key in Array(pending.keys) {
            pending[key]?.remaining -= 1
            if let remaining = pending[key]?.remaining, remaining <= 0 {
                revert(key: key)
            }
        }
        guard pending.isEmpty else { return }
        countdown?.invalidate()
        countdown = nil
    }

    private func refreshBrightness() {
        var levels: [String: Double] = [:]
        var kinds: [String: BrightnessKind] = [:]
        for display in displays {
            guard let backend = brightness.backend(for: display) else { continue }
            levels[display.key] = backend.level
            kinds[display.key] = backend.kind
        }
        self.levels = levels
        self.kinds = kinds
    }
}
