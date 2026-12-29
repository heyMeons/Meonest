import Foundation

public struct SysProcessItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(name):\(pids.map(String.init).joined(separator: ","))" }
    public let name: String
    public let cpuPercent: Double
    public let gpuPercent: Double
    public let memBytes: Int64
    public let pids: [Int32]
    public let canKill: Bool

    public init(name: String, cpuPercent: Double, gpuPercent: Double, memBytes: Int64, pids: [Int32], canKill: Bool) {
        self.name = name
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.memBytes = memBytes
        self.pids = pids
        self.canKill = canKill
    }
}

public struct SysSessionProcItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(conversationId):\(pids.map(String.init).joined(separator: ","))" }
    public let conversationId: String
    public var conversationTitle: String
    public let runState: String
    public let label: String
    public let command: String
    public let cpuPercent: Double
    public let gpuPercent: Double
    public let memBytes: Int64
    public let pids: [Int32]
    public let canKill: Bool

    public init(
        conversationId: String,
        conversationTitle: String,
        runState: String,
        label: String,
        command: String,
        cpuPercent: Double,
        gpuPercent: Double,
        memBytes: Int64,
        pids: [Int32],
        canKill: Bool
    ) {
        self.conversationId = conversationId
        self.conversationTitle = conversationTitle
        self.runState = runState
        self.label = label
        self.command = command
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.memBytes = memBytes
        self.pids = pids
        self.canKill = canKill
    }
}

public struct SysMonitorSnapshot: Equatable, Sendable {
    public let chipName: String
    public let cpuCores: Int
    public let perfCores: Int
    public let effCores: Int
    public let uptimeSeconds: Int64
    public let cpuPercent: Double
    public let cpuUserPercent: Double
    public let cpuSysPercent: Double
    public let loadAverage: [Double]
    public let cpuTempC: Double?
    public let gpuTempC: Double?
    public let gpuPercent: Double
    public let gpuRendererPercent: Double
    public let gpuMemUsedBytes: Int64
    public let fanRPMs: [Int]
    public let systemWatts: Double?
    public let adapterWatts: Double?
    public let memUsedBytes: Int64
    public let memTotalBytes: Int64
    public let memAppBytes: Int64
    public let memWiredBytes: Int64
    public let memCompressedBytes: Int64
    public let memCachedBytes: Int64
    public let swapUsedBytes: Int64
    public let swapTotalBytes: Int64
    public let memPressure: String // "normal" | "warn" | "critical"
    public let diskFreeBytes: Int64
    public let diskStrictFreeBytes: Int64
    public let diskPurgeableBytes: Int64
    public let diskSystemBytes: Int64
    public let diskTotalBytes: Int64
    public let diskUsedPercent: Double
    public let netRxBytesPerSec: Double
    public let netTxBytesPerSec: Double
    public let batteryPresent: Bool
    public let batteryPercent: Int
    public let batteryHealthPercent: Int
    public let batteryCycleCount: Int
    public let batteryTempC: Double?
    public let chargeState: String
    public let topCpu: [SysProcessItem]
    public let topMem: [SysProcessItem]
    public let sessionProcs: [SysSessionProcItem]

    public init(
        chipName: String,
        cpuCores: Int = 0,
        perfCores: Int = 0,
        effCores: Int = 0,
        uptimeSeconds: Int64 = 0,
        cpuPercent: Double,
        cpuUserPercent: Double = 0,
        cpuSysPercent: Double = 0,
        loadAverage: [Double] = [],
        cpuTempC: Double?,
        gpuTempC: Double?,
        gpuPercent: Double = 0,
        gpuRendererPercent: Double = 0,
        gpuMemUsedBytes: Int64 = 0,
        fanRPMs: [Int],
        systemWatts: Double?,
        adapterWatts: Double?,
        memUsedBytes: Int64,
        memTotalBytes: Int64,
        memAppBytes: Int64 = 0,
        memWiredBytes: Int64 = 0,
        memCompressedBytes: Int64,
        memCachedBytes: Int64 = 0,
        swapUsedBytes: Int64,
        swapTotalBytes: Int64 = 0,
        memPressure: String,
        diskFreeBytes: Int64,
        diskStrictFreeBytes: Int64 = 0,
        diskPurgeableBytes: Int64 = 0,
        diskSystemBytes: Int64 = 0,
        diskTotalBytes: Int64,
        diskUsedPercent: Double,
        netRxBytesPerSec: Double = 0,
        netTxBytesPerSec: Double = 0,
        batteryPresent: Bool,
        batteryPercent: Int,
        batteryHealthPercent: Int,
        batteryCycleCount: Int = 0,
        batteryTempC: Double? = nil,
        chargeState: String,
        topCpu: [SysProcessItem],
        topMem: [SysProcessItem],
        sessionProcs: [SysSessionProcItem]
    ) {
        self.chipName = chipName
        self.cpuCores = cpuCores
        self.perfCores = perfCores
        self.effCores = effCores
        self.uptimeSeconds = uptimeSeconds
        self.cpuPercent = cpuPercent
        self.cpuUserPercent = cpuUserPercent
        self.cpuSysPercent = cpuSysPercent
        self.loadAverage = loadAverage
        self.cpuTempC = cpuTempC
        self.gpuTempC = gpuTempC
        self.gpuPercent = gpuPercent
        self.gpuRendererPercent = gpuRendererPercent
        self.gpuMemUsedBytes = gpuMemUsedBytes
        self.fanRPMs = fanRPMs
        self.systemWatts = systemWatts
        self.adapterWatts = adapterWatts
        self.memUsedBytes = memUsedBytes
        self.memTotalBytes = memTotalBytes
        self.memAppBytes = memAppBytes
        self.memWiredBytes = memWiredBytes
        self.memCompressedBytes = memCompressedBytes
        self.memCachedBytes = memCachedBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
        self.memPressure = memPressure
        self.diskFreeBytes = diskFreeBytes
        self.diskStrictFreeBytes = diskStrictFreeBytes > 0 ? diskStrictFreeBytes : diskFreeBytes
        self.diskPurgeableBytes = max(0, diskPurgeableBytes)
        self.diskSystemBytes = max(0, diskSystemBytes)
        self.diskTotalBytes = diskTotalBytes
        self.diskUsedPercent = diskUsedPercent
        self.netRxBytesPerSec = max(0, netRxBytesPerSec.isFinite ? netRxBytesPerSec : 0)
        self.netTxBytesPerSec = max(0, netTxBytesPerSec.isFinite ? netTxBytesPerSec : 0)
        self.batteryPresent = batteryPresent
        self.batteryPercent = batteryPercent
        self.batteryHealthPercent = batteryHealthPercent
        self.batteryCycleCount = max(0, batteryCycleCount)
        self.batteryTempC = batteryTempC
        self.chargeState = chargeState
        self.topCpu = topCpu
        self.topMem = topMem
        self.sessionProcs = sessionProcs
    }

    public var memUsedPercent: Double {
        guard memTotalBytes > 0 else { return 0 }
        let raw = (Double(memUsedBytes) / Double(memTotalBytes)) * 100.0
        guard raw.isFinite else { return 0 }
        return max(0.0, min(100.0, raw))
    }

    public var hasThermalOrMemoryAlert: Bool {
        let temp = (cpuTempC?.isFinite == true) ? (cpuTempC ?? 0) : 0
        return temp >= 80.0 || memPressure == "warn" || memPressure == "critical"
    }

    public var telemetryOrbVisual: MeonTelemetryOrbVisual {
        MeonTelemetryOrbVisual.from(snapshot: self)
    }

    public func updatingSessionProcs(_ nextSessionProcs: [SysSessionProcItem]) -> SysMonitorSnapshot {
        SysMonitorSnapshot(
            chipName: chipName,
            cpuCores: cpuCores,
            perfCores: perfCores,
            effCores: effCores,
            uptimeSeconds: uptimeSeconds,
            cpuPercent: cpuPercent,
            cpuUserPercent: cpuUserPercent,
            cpuSysPercent: cpuSysPercent,
            loadAverage: loadAverage,
            cpuTempC: cpuTempC,
            gpuTempC: gpuTempC,
            gpuPercent: gpuPercent,
            gpuRendererPercent: gpuRendererPercent,
            gpuMemUsedBytes: gpuMemUsedBytes,
            fanRPMs: fanRPMs,
            systemWatts: systemWatts,
            adapterWatts: adapterWatts,
            memUsedBytes: memUsedBytes,
            memTotalBytes: memTotalBytes,
            memAppBytes: memAppBytes,
            memWiredBytes: memWiredBytes,
            memCompressedBytes: memCompressedBytes,
            memCachedBytes: memCachedBytes,
            swapUsedBytes: swapUsedBytes,
            swapTotalBytes: swapTotalBytes,
            memPressure: memPressure,
            diskFreeBytes: diskFreeBytes,
            diskStrictFreeBytes: diskStrictFreeBytes,
            diskPurgeableBytes: diskPurgeableBytes,
            diskSystemBytes: diskSystemBytes,
            diskTotalBytes: diskTotalBytes,
            diskUsedPercent: diskUsedPercent,
            netRxBytesPerSec: netRxBytesPerSec,
            netTxBytesPerSec: netTxBytesPerSec,
            batteryPresent: batteryPresent,
            batteryPercent: batteryPercent,
            batteryHealthPercent: batteryHealthPercent,
            batteryCycleCount: batteryCycleCount,
            batteryTempC: batteryTempC,
            chargeState: chargeState,
            topCpu: topCpu,
            topMem: topMem,
            sessionProcs: nextSessionProcs
        )
    }

    public static let empty = SysMonitorSnapshot(
        chipName: "",
        cpuPercent: 0,
        cpuTempC: nil,
        gpuTempC: nil,
        fanRPMs: [],
        systemWatts: nil,
        adapterWatts: nil,
        memUsedBytes: 0,
        memTotalBytes: 0,
        memCompressedBytes: 0,
        swapUsedBytes: 0,
        memPressure: "normal",
        diskFreeBytes: 0,
        diskTotalBytes: 0,
        diskUsedPercent: 0,
        batteryPresent: false,
        batteryPercent: 0,
        batteryHealthPercent: 100,
        chargeState: "battery",
        topCpu: [],
        topMem: [],
        sessionProcs: []
    )
}

public struct MeonTelemetryOrbVisual: Equatable, Hashable, Sendable {
    public enum ThermalTier: String, Equatable, Hashable, Sendable {
        case cool
        case moderate
        case warm
        case hot
    }

    public let tier: ThermalTier
    public let temperatureText: String?
    public let cpuPercentText: String
    public let cpuFraction: Double
    public let motionSpeed: Float
    public let cacheKey: String

    public init(
        tier: ThermalTier,
        temperatureText: String?,
        cpuPercentText: String,
        cpuFraction: Double,
        motionSpeed: Float,
        cacheKey: String
    ) {
        self.tier = tier
        self.temperatureText = temperatureText
        self.cpuPercentText = cpuPercentText
        self.cpuFraction = cpuFraction
        self.motionSpeed = motionSpeed
        self.cacheKey = cacheKey
    }

    public static func from(snapshot: SysMonitorSnapshot) -> MeonTelemetryOrbVisual {
        let clampedCPU = max(0.0, min(100.0, snapshot.cpuPercent.isFinite ? snapshot.cpuPercent : 0.0))
        let cpuFraction = clampedCPU / 100.0
        let rawTemp = snapshot.cpuTempC ?? snapshot.gpuTempC
        let validTemp = rawTemp.flatMap { ($0.isFinite && $0 > 0 && $0 < 200) ? $0 : nil }

        let tier: ThermalTier = {
            let temp = validTemp ?? 0.0
            if temp >= 85.0 || clampedCPU >= 90.0 || snapshot.memPressure == "critical" {
                return .hot
            }
            if temp >= 72.0 || clampedCPU >= 65.0 || snapshot.memPressure == "warn" {
                return .warm
            }
            if temp >= 55.0 || clampedCPU >= 35.0 {
                return .moderate
            }
            return .cool
        }()

        let rawSpeed = 0.32 + 0.88 * cpuFraction
        let quantizedSpeed = Float((rawSpeed * 20.0).rounded() / 20.0)
        let speedBucket = Int((quantizedSpeed * 20.0).rounded())

        return MeonTelemetryOrbVisual(
            tier: tier,
            temperatureText: validTemp.map { "\(Int($0.rounded()))°" },
            cpuPercentText: "\(Int(clampedCPU.rounded()))%",
            cpuFraction: cpuFraction,
            motionSpeed: quantizedSpeed,
            cacheKey: "\(tier.rawValue)-\(speedBucket)"
        )
    }
}

public enum MeonSystemMonitorParser {
    public static let protectedProcessNames: Set<String> = [
        "meonest",
        "meonbar",
        "tungsten edge",
        "钨极",
        "dock",
        "finder",
        "sys-monitor",
        "display-guard",
        "virtual-display",
        "remote-control",
        "windowserver",
        "loginwindow",
        "kernel_task",
        "launchd",
    ]

    public static func isProtectedProcessName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return false }
        let base = URL(fileURLWithPath: trimmed).lastPathComponent
        return protectedProcessNames.contains(trimmed) || protectedProcessNames.contains(base)
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        let safe = max(0, bytes)
        let gb = Double(safe) / 1_073_741_824.0
        if gb >= 100.0 { return String(format: "%.0f GB", gb) }
        if gb >= 1.0 { return String(format: "%.1f GB", gb) }
        let mb = Double(safe) / 1_048_576.0
        return String(format: "%.0f MB", max(0, mb))
    }

    public static func formatRate(_ bytesPerSec: Double) -> String {
        guard bytesPerSec.isFinite, bytesPerSec >= 1024 else {
            return "0 KB/s"
        }
        let mb = bytesPerSec / 1_048_576.0
        if mb >= 10.0 { return String(format: "%.0f MB/s", mb) }
        if mb >= 1.0 { return String(format: "%.1f MB/s", mb) }
        let kb = bytesPerSec / 1024.0
        return String(format: "%.0f KB/s", kb)
    }

    public static func formatUptime(_ seconds: Int64) -> String {
        guard seconds > 60 else { return "刚启动" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let mins = (seconds % 3_600) / 60
        if days > 0 {
            return "\(days)天 \(hours)小时"
        }
        if hours > 0 {
            return "\(hours)小时 \(mins)分"
        }
        return "\(mins)分钟"
    }

    public static func formatSessionProcLabel(command: String, fallbackName: String = "") -> String {
        let raw = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = fallbackName.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeFallback = fallback.isEmpty ? "后台进程" : fallback
        guard !raw.isEmpty else { return safeFallback }

        let tokens = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return safeFallback }

        var port = ""
        for i in tokens.indices {
            if (tokens[i] == "--port" || tokens[i] == "-p"), i + 1 < tokens.count,
               tokens[i + 1].allSatisfy(\.isNumber), tokens[i + 1].count >= 2 {
                port = tokens[i + 1]
                break
            } else if tokens[i].hasPrefix("--port=") {
                port = String(tokens[i].dropFirst("--port=".count))
                break
            }
        }
        let portSuffix = port.isEmpty ? "" : " (:\(port))"
        let base = URL(fileURLWithPath: tokens[0]).lastPathComponent.lowercased()
        if (base == "node" || base == "python3" || base == "python"), tokens.count > 1 {
            let script = URL(fileURLWithPath: tokens[1]).lastPathComponent
            if !script.isEmpty && !script.hasPrefix("-") {
                return "\(script)\(portSuffix)"
            }
        }
        return "\(URL(fileURLWithPath: tokens[0]).lastPathComponent)\(portSuffix)"
    }

    public static func parseMetrics(jsonObject obj: [String: Any]) -> SysMonitorSnapshot? {
        let cpu = obj["cpu"] as? [String: Any] ?? [:]
        let gpu = obj["gpu"] as? [String: Any] ?? [:]
        let mem = obj["memory"] as? [String: Any] ?? [:]
        let disk = obj["disk"] as? [String: Any] ?? [:]
        let net = obj["network"] as? [String: Any] ?? [:]
        let bat = obj["battery"] as? [String: Any] ?? [:]
        let power = obj["power"] as? [String: Any] ?? [:]
        let fansRaw = obj["fans"] as? [[String: Any]] ?? []
        let fanRPMs = fansRaw.compactMap { ($0["rpm"] as? NSNumber)?.intValue }
        let loadsRaw = (cpu["loadAvg"] as? [NSNumber])?.map { $0.doubleValue } ?? []

        func parseProcs(_ raw: Any?) -> [SysProcessItem] {
            guard let arr = raw as? [[String: Any]] else { return [] }
            return arr.compactMap { item in
                guard let name = item["name"] as? String else { return nil }
                let pids = (item["pids"] as? [NSNumber])?.map { $0.int32Value } ?? []
                let rawCPU = (item["cpuPercent"] as? NSNumber)?.doubleValue ?? 0
                let rawGPU = (item["gpuPercent"] as? NSNumber)?.doubleValue ?? 0
                let rawCanKill = (item["canKill"] as? Bool) ?? true
                return SysProcessItem(
                    name: name,
                    cpuPercent: rawCPU.isFinite ? rawCPU : 0,
                    gpuPercent: rawGPU.isFinite ? rawGPU : 0,
                    memBytes: (item["memBytes"] as? NSNumber)?.int64Value ?? 0,
                    pids: pids,
                    canKill: rawCanKill && !isProtectedProcessName(name)
                )
            }
        }

        func parseSessionProcs(_ raw: Any?) -> [SysSessionProcItem] {
            guard let arr = raw as? [[String: Any]] else { return [] }
            return arr.compactMap { item in
                let convId = (item["conversationId"] as? String) ?? ""
                let cmd = (item["command"] as? String) ?? ""
                let name = (item["name"] as? String) ?? ""
                let label = (item["label"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? formatSessionProcLabel(command: cmd, fallbackName: name)
                let pids = (item["pids"] as? [NSNumber])?.map { $0.int32Value } ?? []
                let rawCPU = (item["cpuPercent"] as? NSNumber)?.doubleValue ?? 0
                let rawGPU = (item["gpuPercent"] as? NSNumber)?.doubleValue ?? 0
                let rawCanKill = (item["canKill"] as? Bool) ?? true
                let isProtected = isProtectedProcessName(label) || isProtectedProcessName(name)
                return SysSessionProcItem(
                    conversationId: convId,
                    conversationTitle: (item["conversationTitle"] as? String) ?? "",
                    runState: (item["runState"] as? String) ?? "",
                    label: label,
                    command: cmd,
                    cpuPercent: rawCPU.isFinite ? rawCPU : 0,
                    gpuPercent: rawGPU.isFinite ? rawGPU : 0,
                    memBytes: (item["memBytes"] as? NSNumber)?.int64Value ?? 0,
                    pids: pids,
                    canKill: rawCanKill && !isProtected
                )
            }
        }

        return SysMonitorSnapshot(
            chipName: (obj["chipName"] as? String) ?? "",
            cpuCores: (obj["cpuCores"] as? NSNumber)?.intValue ?? 0,
            perfCores: (obj["perfCores"] as? NSNumber)?.intValue ?? 0,
            effCores: (obj["effCores"] as? NSNumber)?.intValue ?? 0,
            uptimeSeconds: (obj["uptimeSeconds"] as? NSNumber)?.int64Value ?? 0,
            cpuPercent: (cpu["totalPercent"] as? NSNumber)?.doubleValue ?? 0,
            cpuUserPercent: (cpu["userPercent"] as? NSNumber)?.doubleValue ?? 0,
            cpuSysPercent: (cpu["sysPercent"] as? NSNumber)?.doubleValue ?? 0,
            loadAverage: loadsRaw,
            cpuTempC: (cpu["tempC"] as? NSNumber)?.doubleValue,
            gpuTempC: (gpu["tempC"] as? NSNumber)?.doubleValue ?? (cpu["gpuTempC"] as? NSNumber)?.doubleValue,
            gpuPercent: (gpu["totalPercent"] as? NSNumber)?.doubleValue ?? 0,
            gpuRendererPercent: (gpu["rendererPercent"] as? NSNumber)?.doubleValue ?? 0,
            gpuMemUsedBytes: (gpu["inUseMemBytes"] as? NSNumber)?.int64Value ?? 0,
            fanRPMs: fanRPMs,
            systemWatts: (power["systemWatts"] as? NSNumber)?.doubleValue,
            adapterWatts: (power["adapterWatts"] as? NSNumber)?.doubleValue ?? (bat["adapterWatts"] as? NSNumber)?.doubleValue,
            memUsedBytes: (mem["usedBytes"] as? NSNumber)?.int64Value ?? 0,
            memTotalBytes: (mem["totalBytes"] as? NSNumber)?.int64Value ?? 0,
            memAppBytes: (mem["appBytes"] as? NSNumber)?.int64Value ?? 0,
            memWiredBytes: (mem["wiredBytes"] as? NSNumber)?.int64Value ?? 0,
            memCompressedBytes: (mem["compressedBytes"] as? NSNumber)?.int64Value ?? 0,
            memCachedBytes: (mem["cachedBytes"] as? NSNumber)?.int64Value ?? 0,
            swapUsedBytes: (mem["swapUsedBytes"] as? NSNumber)?.int64Value ?? 0,
            swapTotalBytes: (mem["swapTotalBytes"] as? NSNumber)?.int64Value ?? 0,
            memPressure: (mem["pressure"] as? String) ?? "normal",
            diskFreeBytes: (disk["freeBytes"] as? NSNumber)?.int64Value ?? 0,
            diskStrictFreeBytes: (disk["strictFreeBytes"] as? NSNumber)?.int64Value ?? 0,
            diskPurgeableBytes: (disk["purgeableBytes"] as? NSNumber)?.int64Value ?? 0,
            diskSystemBytes: (disk["systemBytes"] as? NSNumber)?.int64Value ?? 0,
            diskTotalBytes: (disk["totalBytes"] as? NSNumber)?.int64Value ?? 0,
            diskUsedPercent: (disk["usedPercent"] as? NSNumber)?.doubleValue ?? 0,
            netRxBytesPerSec: (net["rxBytesPerSec"] as? NSNumber)?.doubleValue ?? 0,
            netTxBytesPerSec: (net["txBytesPerSec"] as? NSNumber)?.doubleValue ?? 0,
            batteryPresent: (bat["present"] as? Bool) ?? false,
            batteryPercent: (bat["percent"] as? NSNumber)?.intValue ?? 0,
            batteryHealthPercent: (bat["healthPercent"] as? NSNumber)?.intValue ?? 100,
            batteryCycleCount: (bat["cycleCount"] as? NSNumber)?.intValue ?? 0,
            batteryTempC: (bat["tempC"] as? NSNumber)?.doubleValue,
            chargeState: (bat["chargeState"] as? String) ?? "battery",
            topCpu: parseProcs(obj["topCpu"]),
            topMem: parseProcs(obj["topMem"]),
            sessionProcs: parseSessionProcs(obj["sessionProcs"])
        )
    }
}
