import Foundation

final class Preferences {
    private enum Key {
        static let savedModes = "savedModes"
        static let trustedModes = "trustedModes"
        static let reapplyDisabled = "reapplyDisabled"
        static let softwareBrightness = "softwareBrightness"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func savedMode(for displayKey: String) -> ModeSignature? {
        decode([String: ModeSignature].self, Key.savedModes)?[displayKey]
    }

    func setSavedMode(_ signature: ModeSignature?, for displayKey: String) {
        var modes = decode([String: ModeSignature].self, Key.savedModes) ?? [:]
        modes[displayKey] = signature
        encode(modes, Key.savedModes)
    }

    func isTrusted(_ signature: ModeSignature, for displayKey: String) -> Bool {
        decode([String: [ModeSignature]].self, Key.trustedModes)?[displayKey]?.contains(signature) ?? false
    }

    func trust(_ signature: ModeSignature, for displayKey: String) {
        var trusted = decode([String: [ModeSignature]].self, Key.trustedModes) ?? [:]
        guard trusted[displayKey]?.contains(signature) != true else { return }
        trusted[displayKey, default: []].append(signature)
        encode(trusted, Key.trustedModes)
    }

    func reappliesOnConnect(_ displayKey: String) -> Bool {
        !(defaults.stringArray(forKey: Key.reapplyDisabled) ?? []).contains(displayKey)
    }

    func setReappliesOnConnect(_ enabled: Bool, for displayKey: String) {
        var disabled = Set(defaults.stringArray(forKey: Key.reapplyDisabled) ?? [])
        if enabled { disabled.remove(displayKey) } else { disabled.insert(displayKey) }
        defaults.set(disabled.sorted(), forKey: Key.reapplyDisabled)
    }

    func softwareBrightness(for displayKey: String) -> Double? {
        (defaults.dictionary(forKey: Key.softwareBrightness) as? [String: Double])?[displayKey]
    }

    func setSoftwareBrightness(_ level: Double, for displayKey: String) {
        var levels = defaults.dictionary(forKey: Key.softwareBrightness) as? [String: Double] ?? [:]
        levels[displayKey] = level
        defaults.set(levels, forKey: Key.softwareBrightness)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ key: String) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func encode<Value: Encodable>(_ value: Value, _ key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
