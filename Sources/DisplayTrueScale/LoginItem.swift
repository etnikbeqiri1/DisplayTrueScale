import Foundation

enum LoginItemError: LocalizedError {
    case translocated
    case missingExecutable

    var errorDescription: String? {
        switch self {
        case .translocated: return "Move the app to the Applications folder first, then turn this on."
        case .missingExecutable: return "The app could not find its own executable."
        }
    }
}

enum LoginItem {
    private static var label: String {
        Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
    }

    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
            .appendingPathComponent("\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: agentURL.path)
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard enabled else {
            if isEnabled { try FileManager.default.removeItem(at: agentURL) }
            return
        }
        guard let executable = Bundle.main.executablePath else { throw LoginItemError.missingExecutable }
        guard !executable.contains("/AppTranslocation/") else { throw LoginItemError.translocated }
        let agent: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "LimitLoadToSessionType": "Aqua"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: agent, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: agentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: agentURL, options: .atomic)
    }

    static func repairIfMoved() {
        guard isEnabled,
              let agent = NSDictionary(contentsOf: agentURL),
              let arguments = agent["ProgramArguments"] as? [String],
              arguments.first != Bundle.main.executablePath else { return }
        try? setEnabled(true)
    }
}
