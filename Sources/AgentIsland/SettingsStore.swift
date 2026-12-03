import Foundation
import ServiceManagement

struct StoredSettings: Equatable, Codable {
    var demoMode: Bool
    var feedURL: String
    var bearerToken: String
    var pollInterval: Double
    var watchFile: Bool
    var launchAtLogin: Bool
    var islandVisible: Bool

    static let initial = StoredSettings(
        demoMode: true,
        feedURL: "",
        bearerToken: "",
        pollInterval: 10,
        watchFile: true,
        launchAtLogin: false,
        islandVisible: true
    )

    enum CodingKeys: String, CodingKey {
        case demoMode, feedURL, bearerToken, pollInterval, watchFile, launchAtLogin, islandVisible
    }

    func clamped() -> StoredSettings {
        var copy = self
        if !copy.pollInterval.isFinite {
            copy.pollInterval = 10
        }
        copy.pollInterval = min(300, max(3, copy.pollInterval))
        return copy
    }

    init(
        demoMode: Bool,
        feedURL: String,
        bearerToken: String,
        pollInterval: Double,
        watchFile: Bool,
        launchAtLogin: Bool,
        islandVisible: Bool
    ) {
        self.demoMode = demoMode
        self.feedURL = feedURL
        self.bearerToken = bearerToken
        self.pollInterval = pollInterval
        self.watchFile = watchFile
        self.launchAtLogin = launchAtLogin
        self.islandVisible = islandVisible
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        demoMode = try container.decodeIfPresent(Bool.self, forKey: .demoMode) ?? true
        feedURL = try container.decodeIfPresent(String.self, forKey: .feedURL) ?? ""
        bearerToken = try container.decodeIfPresent(String.self, forKey: .bearerToken) ?? ""
        pollInterval = try container.decodeIfPresent(Double.self, forKey: .pollInterval) ?? 10
        watchFile = try container.decodeIfPresent(Bool.self, forKey: .watchFile) ?? true
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        islandVisible = try container.decodeIfPresent(Bool.self, forKey: .islandVisible) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(demoMode, forKey: .demoMode)
        try container.encode(feedURL, forKey: .feedURL)
        try container.encode(bearerToken, forKey: .bearerToken)
        try container.encode(pollInterval, forKey: .pollInterval)
        try container.encode(watchFile, forKey: .watchFile)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(islandVisible, forKey: .islandVisible)
    }
}

enum SettingsStore {
    private static let key = "fi.leap.island.settings"

    static func load() -> StoredSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(StoredSettings.self, from: data) else {
            return .initial
        }
        return settings.clamped()
    }

    static func save(_ settings: StoredSettings) {
        guard let data = try? JSONEncoder().encode(settings.clamped()) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

enum LoginItemController {
    static var isBundled: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isEnabled: Bool {
        guard isBundled else { return false }
        switch SMAppService.mainApp.status {
        case .enabled, .requiresApproval:
            return true
        default:
            return false
        }
    }

    /// Returns a Finnish message when the system could not apply the choice.
    static func apply(enabled: Bool) -> String? {
        guard isBundled else {
            return enabled ? "Avaa kirjautuessa toimii, kun käynnistät LeapIsland.app-paketin." : nil
        }
        do {
            let service = SMAppService.mainApp
            if enabled {
                switch service.status {
                case .enabled, .requiresApproval:
                    break
                default:
                    try service.register()
                }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
            if SMAppService.mainApp.status == .requiresApproval {
                return "macOS pyytää vahvistusta kirjautumiskohteelle."
            }
            return nil
        } catch {
            return "Kirjautumiskäynnistystä ei voitu muuttaa."
        }
    }
}
