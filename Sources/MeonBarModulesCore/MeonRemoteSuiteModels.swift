import Foundation

public struct VirtualDisplayDevice: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var kind: String // "mobile" | "computer"
    public var enabled: Bool
    public var width: Int
    public var height: Int
    public var hiDPI: Bool
    public var refreshRate: Int

    public init(name: String, kind: String = "mobile", enabled: Bool = true, width: Int, height: Int, hiDPI: Bool = true, refreshRate: Int = 60) {
        self.name = name
        self.kind = kind
        self.enabled = enabled
        self.width = MeonRemoteSuiteLogic.clampDimension(width, hiDPI: hiDPI)
        self.height = MeonRemoteSuiteLogic.clampDimension(height, hiDPI: hiDPI)
        self.hiDPI = hiDPI
        self.refreshRate = refreshRate
    }

    public static let presets: [VirtualDisplayDevice] = [
        VirtualDisplayDevice(name: "Xiaomi 18 Fold · 1.5x", kind: "mobile", enabled: true, width: 3544, height: 2508, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "Xiaomi 18 Fold · 1.25x", kind: "mobile", enabled: true, width: 2956, height: 2092, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "Xiaomi 18 Fold · 1.75x", kind: "mobile", enabled: true, width: 4140, height: 2928, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "Xiaomi 18 Fold", kind: "mobile", enabled: true, width: 2364, height: 1672, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "Xiaomi 18 Fold · 2x", kind: "mobile", enabled: true, width: 4728, height: 3344, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "iPad Pro 13\"", kind: "mobile", enabled: true, width: 2752, height: 2064, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "iPad Pro 11\"", kind: "mobile", enabled: true, width: 2420, height: 1668, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "2K (2560×1440)", kind: "mobile", enabled: true, width: 2560, height: 1440, hiDPI: true, refreshRate: 60),
        VirtualDisplayDevice(name: "4K (3840×2160)", kind: "mobile", enabled: true, width: 3840, height: 2160, hiDPI: true, refreshRate: 60),
    ]
}

public enum RemoteSuiteLevel: String, Codable, Equatable, Sendable {
    case off
    case partial
    case allOn

    public var label: String {
        switch self {
        case .off: return "远控未开启"
        case .partial: return "部分开启"
        case .allOn: return "远控全护航"
        }
    }
}

public struct RemoteSuiteConfig: Codable, Equatable, Sendable {
    public var autoSleepEnabled: Bool
    public var idleMinutes: Int
    public var blackoutMode: String // "blackout" | "soft-disconnect"
    public var keepAwake: Bool
    public var autoFollowUU: Bool
    public var virtualDisplayMode: String // "mirror" | "virtual-only" | "extended"
    public var selectedWidth: Int
    public var selectedHeight: Int
    public var hiDPI: Bool
    public var refreshRate: Int
    public var useFallbackProfile: Bool
    public var devices: [VirtualDisplayDevice]
    public var selectedDeviceID: String

    public static func normalizeBlackoutMode(_ raw: String) -> String {
        if raw == "soft-disconnect" || raw == "disconnect" {
            return "soft-disconnect"
        }
        return "blackout"
    }

    public init(
        autoSleepEnabled: Bool = false,
        idleMinutes: Int = 5,
        blackoutMode: String = "blackout",
        keepAwake: Bool = true,
        autoFollowUU: Bool = false,
        virtualDisplayMode: String = "mirror",
        selectedWidth: Int = 2364,
        selectedHeight: Int = 1672,
        hiDPI: Bool = true,
        refreshRate: Int = 60,
        useFallbackProfile: Bool = true,
        devices: [VirtualDisplayDevice] = [VirtualDisplayDevice.presets[0]],
        selectedDeviceID: String = ""
    ) {
        self.autoSleepEnabled = autoSleepEnabled
        self.idleMinutes = idleMinutes
        self.blackoutMode = Self.normalizeBlackoutMode(blackoutMode)
        self.keepAwake = keepAwake
        self.autoFollowUU = autoFollowUU
        self.virtualDisplayMode = virtualDisplayMode
        self.selectedWidth = selectedWidth
        self.selectedHeight = selectedHeight
        self.hiDPI = hiDPI
        self.refreshRate = refreshRate
        self.useFallbackProfile = useFallbackProfile
        self.devices = devices
        self.selectedDeviceID = selectedDeviceID
    }

    private enum CodingKeys: String, CodingKey {
        case autoSleepEnabled
        case idleMinutes
        case blackoutMode
        case keepAwake
        case autoFollowUU
        case virtualDisplayMode
        case selectedWidth
        case selectedHeight
        case hiDPI
        case refreshRate
        case useFallbackProfile
        case devices
        case selectedDeviceID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.autoSleepEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoSleepEnabled) ?? false
        self.idleMinutes = max(1, min(60, try c.decodeIfPresent(Int.self, forKey: .idleMinutes) ?? 5))
        let rawMode = try c.decodeIfPresent(String.self, forKey: .blackoutMode) ?? "blackout"
        self.blackoutMode = Self.normalizeBlackoutMode(rawMode)
        self.keepAwake = try c.decodeIfPresent(Bool.self, forKey: .keepAwake) ?? true
        self.autoFollowUU = try c.decodeIfPresent(Bool.self, forKey: .autoFollowUU) ?? false
        self.virtualDisplayMode = try c.decodeIfPresent(String.self, forKey: .virtualDisplayMode) ?? "mirror"
        let hi = try c.decodeIfPresent(Bool.self, forKey: .hiDPI) ?? true
        self.hiDPI = hi
        self.selectedWidth = MeonRemoteSuiteLogic.clampDimension(
            try c.decodeIfPresent(Int.self, forKey: .selectedWidth) ?? 2364,
            hiDPI: hi
        )
        self.selectedHeight = MeonRemoteSuiteLogic.clampDimension(
            try c.decodeIfPresent(Int.self, forKey: .selectedHeight) ?? 1672,
            hiDPI: hi
        )
        self.refreshRate = try c.decodeIfPresent(Int.self, forKey: .refreshRate) ?? 60
        self.useFallbackProfile = try c.decodeIfPresent(Bool.self, forKey: .useFallbackProfile) ?? true
        self.devices = try c.decodeIfPresent([VirtualDisplayDevice].self, forKey: .devices) ?? [VirtualDisplayDevice.presets[0]]
        self.selectedDeviceID = try c.decodeIfPresent(String.self, forKey: .selectedDeviceID) ?? ""
    }
}

public enum MeonRemoteSuiteLogic {
    public static func clampDimension(_ value: Int, hiDPI: Bool) -> Int {
        var clamped = max(640, min(7680, value))
        if hiDPI { clamped -= clamped % 2 }
        return clamped
    }

    public static func activeCount(autoSleepEnabled: Bool, virtualActiveOrAutoUU: Bool, sleepDisabled: Bool) -> Int {
        (autoSleepEnabled ? 1 : 0) + (virtualActiveOrAutoUU ? 1 : 0) + (sleepDisabled ? 1 : 0)
    }

    public static func suiteLevel(activeCount: Int) -> RemoteSuiteLevel {
        if activeCount >= 3 { return .allOn }
        if activeCount > 0 { return .partial }
        return .off
    }

    /// Parses `SleepDisabled` from `pmset -g`.
    public static func parseSleepDisabledFromPmset(_ text: String) -> Bool? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("SleepDisabled") {
                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                if parts.count == 2, parts[0] == "SleepDisabled" {
                    if parts[1] == "1" { return true }
                    if parts[1] == "0" { return false }
                }
            }
        }
        return nil
    }

    /// Parses AC power state from `pmset -g batt`.
    public static func parseOnACFromPmsetBatt(_ text: String) -> Bool? {
        guard let firstLine = text.split(whereSeparator: \.isNewline).first else { return nil }
        if firstLine.contains("'AC Power'") { return true }
        if firstLine.contains("'Battery Power'") || firstLine.contains("'UPS Power'") { return false }
        return nil
    }

    /// Imports non-secret `remoteDisplay` and `virtualDisplay` settings from `Meon's Tools` settings.json.
    public static func parseMeonToolsSettings(data: Data) -> RemoteSuiteConfig? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        var cfg = RemoteSuiteConfig()
        if let rd = obj["remoteDisplay"] as? [String: Any] {
            cfg.idleMinutes = max(1, min(60, (rd["idleMinutes"] as? NSNumber)?.intValue ?? 5))
            cfg.blackoutMode = RemoteSuiteConfig.normalizeBlackoutMode((rd["mode"] as? String) ?? "blackout")
            cfg.keepAwake = (rd["keepAwake"] as? Bool) ?? true
        }
        if let vd = obj["virtualDisplay"] as? [String: Any] {
            let dm = (vd["displayMode"] as? String) ?? "mirror"
            cfg.virtualDisplayMode = ["mirror", "virtual-only", "extended"].contains(dm) ? dm : "mirror"
            cfg.hiDPI = (vd["hiDPI"] as? Bool) ?? true
            cfg.selectedWidth = clampDimension((vd["width"] as? NSNumber)?.intValue ?? 2364, hiDPI: cfg.hiDPI)
            cfg.selectedHeight = clampDimension((vd["height"] as? NSNumber)?.intValue ?? 1672, hiDPI: cfg.hiDPI)
            cfg.refreshRate = (vd["refreshRate"] as? NSNumber)?.intValue ?? 60
            cfg.useFallbackProfile = (vd["useFallbackProfile"] as? Bool) ?? true
            if let devs = vd["devices"] as? [[String: Any]] {
                let parsed = devs.compactMap { item -> VirtualDisplayDevice? in
                    guard let name = item["name"] as? String, !name.isEmpty else { return nil }
                    let kind = (item["kind"] as? String) ?? "mobile"
                    let enabled = (item["enabled"] as? Bool) ?? true
                    let hi = (item["hiDPI"] as? Bool) ?? true
                    let w = (item["width"] as? NSNumber)?.intValue ?? 0
                    let h = (item["height"] as? NSNumber)?.intValue ?? 0
                    let rr = (item["refreshRate"] as? NSNumber)?.intValue ?? 60
                    return VirtualDisplayDevice(name: name, kind: kind, enabled: enabled, width: w > 0 ? w : 2364, height: h > 0 ? h : 1672, hiDPI: hi, refreshRate: rr)
                }
                if !parsed.isEmpty { cfg.devices = parsed }
            }
        }
        return cfg
    }
}

// MARK: - UU Remote Session Tracking & Auto-Resolution State Machine

public enum MeonUURemoteAction: Equatable, Sendable {
    case applyMainDisplay
    case restoreMainDisplay
}

/// Pure, deterministic state machine coordinating UU Remote session detection with
/// `remote-control`'s `RC Main Display` resolution override without fighting active Meonow sessions.
public struct MeonUURemoteSessionTracker: Equatable, Sendable {
    public private(set) var isConnected: Bool = false
    public private(set) var ownsMainDisplayOverride: Bool = false
    public private(set) var suppressedForCurrentSession: Bool = false
    public private(set) var consecutiveDisconnectedPolls: Int = 0
    public let disconnectDebounceTicks: Int

    public init(disconnectDebounceTicks: Int = 2) {
        self.disconnectDebounceTicks = max(1, disconnectDebounceTicks)
    }

    public mutating func noteManualMainDisplayRestore() {
        ownsMainDisplayOverride = false
        if isConnected {
            suppressedForCurrentSession = true
        }
    }

    public mutating func noteMainDisplayApplyFailed() {
        ownsMainDisplayOverride = false
    }

    public mutating func poll(
        probeConnected: Bool,
        autoSwitchEnabled: Bool,
        hasExternalConflict: Bool,
        rcActiveSessions: Int,
        mainDisplayCanRestore: Bool,
        rcDaemonOnline: Bool
    ) -> [MeonUURemoteAction] {
        var actions: [MeonUURemoteAction] = []

        if probeConnected {
            let wasConnected = isConnected
            isConnected = true
            consecutiveDisconnectedPolls = 0
            if !wasConnected {
                suppressedForCurrentSession = false
            }

            if autoSwitchEnabled {
                if !ownsMainDisplayOverride,
                   !suppressedForCurrentSession,
                   !hasExternalConflict,
                   rcDaemonOnline,
                   rcActiveSessions == 0 {
                    if mainDisplayCanRestore {
                        ownsMainDisplayOverride = true
                    } else {
                        ownsMainDisplayOverride = true
                        actions.append(.applyMainDisplay)
                    }
                }
            } else if ownsMainDisplayOverride {
                ownsMainDisplayOverride = false
                if rcDaemonOnline && rcActiveSessions == 0 && mainDisplayCanRestore {
                    actions.append(.restoreMainDisplay)
                }
            }
            return actions
        }

        guard isConnected else {
            consecutiveDisconnectedPolls = 0
            return actions
        }

        consecutiveDisconnectedPolls += 1
        guard consecutiveDisconnectedPolls >= disconnectDebounceTicks else {
            return actions
        }

        isConnected = false
        consecutiveDisconnectedPolls = 0
        suppressedForCurrentSession = false

        if ownsMainDisplayOverride {
            ownsMainDisplayOverride = false
            if rcDaemonOnline && rcActiveSessions == 0 && mainDisplayCanRestore {
                actions.append(.restoreMainDisplay)
            }
        }
        return actions
    }
}
