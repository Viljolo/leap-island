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
    var pinEnabled: Bool
    var pinnedCenterX: Double?
    var pinnedTopY: Double?
    var windowX: Double?
    var windowY: Double?
    var windowWidth: Double?
    var windowHeight: Double?

    static let initial = StoredSettings(
        demoMode: false,
        feedURL: "",
        bearerToken: "",
        pollInterval: 15,
        watchFile: true,
        launchAtLogin: false,
        islandVisible: true,
        pinEnabled: false,
        pinnedCenterX: nil,
        pinnedTopY: nil,
        windowX: nil,
        windowY: nil,
        windowWidth: nil,
        windowHeight: nil
    )

    enum CodingKeys: String, CodingKey {
        case demoMode, feedURL, bearerToken, pollInterval, watchFile, launchAtLogin, islandVisible
        case pinEnabled, pinnedCenterX, pinnedTopY, windowX, windowY, windowWidth, windowHeight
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
        islandVisible: Bool,
        pinEnabled: Bool = false,
        pinnedCenterX: Double? = nil,
        pinnedTopY: Double? = nil,
        windowX: Double? = nil,
        windowY: Double? = nil,
        windowWidth: Double? = nil,
        windowHeight: Double? = nil
    ) {
        self.demoMode = demoMode
        self.feedURL = feedURL
        self.bearerToken = bearerToken
        self.pollInterval = pollInterval
        self.watchFile = watchFile
        self.launchAtLogin = launchAtLogin
        self.islandVisible = islandVisible
        self.pinEnabled = pinEnabled
        self.pinnedCenterX = pinnedCenterX
        self.pinnedTopY = pinnedTopY
        self.windowX = windowX
        self.windowY = windowY
        self.windowWidth = windowWidth
        self.windowHeight = windowHeight
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        demoMode = try container.decodeIfPresent(Bool.self, forKey: .demoMode) ?? false
        feedURL = try container.decodeIfPresent(String.self, forKey: .feedURL) ?? ""
        bearerToken = try container.decodeIfPresent(String.self, forKey: .bearerToken) ?? ""
        pollInterval = try container.decodeIfPresent(Double.self, forKey: .pollInterval) ?? 15
        watchFile = try container.decodeIfPresent(Bool.self, forKey: .watchFile) ?? true
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        islandVisible = try container.decodeIfPresent(Bool.self, forKey: .islandVisible) ?? true
        pinEnabled = try container.decodeIfPresent(Bool.self, forKey: .pinEnabled) ?? false
        pinnedCenterX = try container.decodeIfPresent(Double.self, forKey: .pinnedCenterX)
        pinnedTopY = try container.decodeIfPresent(Double.self, forKey: .pinnedTopY)
        windowX = try container.decodeIfPresent(Double.self, forKey: .windowX)
        windowY = try container.decodeIfPresent(Double.self, forKey: .windowY)
        windowWidth = try container.decodeIfPresent(Double.self, forKey: .windowWidth)
        windowHeight = try container.decodeIfPresent(Double.self, forKey: .windowHeight)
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
        try container.encode(pinEnabled, forKey: .pinEnabled)
        try container.encodeIfPresent(pinnedCenterX, forKey: .pinnedCenterX)
        try container.encodeIfPresent(pinnedTopY, forKey: .pinnedTopY)
        try container.encodeIfPresent(windowX, forKey: .windowX)
        try container.encodeIfPresent(windowY, forKey: .windowY)
        try container.encodeIfPresent(windowWidth, forKey: .windowWidth)
        try container.encodeIfPresent(windowHeight, forKey: .windowHeight)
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
