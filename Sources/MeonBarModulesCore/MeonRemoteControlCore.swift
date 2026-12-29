import Darwin
import Foundation

// MARK: - Remote Control Headless Node Models

public struct RCConnectionCode: Equatable, Identifiable, Sendable {
    public var id: String { token }
    public let token: String
    public let ageSeconds: Int
    public let fullCode: String

    public init(token: String, ageSeconds: Int, fullCode: String) {
        self.token = token
        self.ageSeconds = ageSeconds
        self.fullCode = fullCode
    }

    /// Concise visual preview for `rc1...` codes while copying copies the full `fullCode`.
    public var compactDisplay: String {
        let trimmed = fullCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 22 else { return trimmed }
        let head = trimmed.prefix(11)
        let tail = trimmed.suffix(8)
        return "\(head)…\(tail)"
    }
}

public struct RCRelayItem: Equatable, Identifiable, Sendable {
    public var id: String { primaryURL }
    public let urlsCSV: String
    public let primaryURL: String
    public let state: String // home | pdown | on | down | wait | fail
    public let standInVia: String
    public let rttMs: Int?

    public init(urlsCSV: String, state: String, standInVia: String, rttMs: Int?) {
        self.urlsCSV = urlsCSV
        self.primaryURL = urlsCSV.split(separator: ",").first.map(String.init) ?? urlsCSV
        self.state = state
        self.standInVia = standInVia
        self.rttMs = rttMs
    }

    public var isHealthy: Bool {
        state == "home" || state == "on"
    }

    public var statusText: String {
        let latency = rttMs.map { " · \($0)ms" } ?? ""
        switch state {
        case "home": return "主中转在线\(latency)"
        case "on": return "备选中转在线\(latency)"
        case "pdown": return standInVia.isEmpty ? "主中转离线" : "主中转离线（已切备用）"
        case "down": return "无响应"
        case "fail": return "鉴权失败"
        default: return "测速中…"
        }
    }
}

public struct RCDeviceItem: Equatable, Identifiable, Sendable {
    public let id: String
    public let listed: Bool
    public let autoAccept: Bool
    public let source: String // lan | code | -
    public let status: String // online | offline | checking | unreachable | refused:N
    public let rttMs: Int?
    public let pathKind: String // direct | relay | public | -
    public let onLAN: Bool
    public let name: String
    public let remember: String // out | in | -
    public let isPhone: Bool
    public let form: Int
    public let version: String
    public let platform: Int
    public let canWake: Bool
    public let isWaking: Bool

    public init(
        id: String,
        listed: Bool,
        autoAccept: Bool,
        source: String,
        status: String,
        rttMs: Int?,
        pathKind: String,
        onLAN: Bool,
        name: String,
        remember: String,
        isPhone: Bool,
        form: Int,
        version: String,
        platform: Int,
        canWake: Bool = false,
        isWaking: Bool = false
    ) {
        self.id = id
        self.listed = listed
        self.autoAccept = autoAccept
        self.source = source
        self.status = status
        self.rttMs = rttMs
        self.pathKind = pathKind
        self.onLAN = onLAN
        self.name = name
        self.remember = remember
        self.isPhone = isPhone
        self.form = form
        self.version = version
        self.platform = platform
        self.canWake = canWake
        self.isWaking = isWaking
    }

    public var isOnline: Bool {
        status == "online"
    }

    public var displayName: String {
        name.isEmpty ? String(id.prefix(10)) : name
    }

    /// Mobile endpoints (Android / iOS phones & tablets: `isPhone`, `PLATFORM_ANDROID == 1`,
    /// `FORM_PHONE == 3`, `FORM_TABLET == 4`) act as controllers and file/text peers only;
    /// they do not host incoming remote desktop or terminal sessions.
    public var isMobileDevice: Bool {
        isPhone || platform == 1 || form == 3 || form == 4
    }

    public var supportsRemoteHost: Bool {
        !isMobileDevice
    }

    public var symbolName: String {
        if form == 4 { return "ipad" }
        if isPhone || platform == 1 || form == 3 { return "iphone" }
        if form == 2 { return "laptopcomputer" }
        return "desktopcomputer"
    }

    public var connectionBadgeText: String {
        guard isOnline else {
            if isWaking { return "正在唤醒…" }
            switch status {
            case "checking": return "探测中…"
            case "unreachable": return "网络不可达"
            default:
                if status.hasPrefix("refused") { return "已拒绝" }
                return "离线"
            }
        }
        let rttPart = (rttMs ?? 0) > 0 ? " \(rttMs!)ms" : ""
        if onLAN { return "局域网直连\(rttPart)" }
        switch pathKind {
        case "direct": return "P2P 直连\(rttPart)"
        case "relay": return "自建中转\(rttPart)"
        case "public": return "公网中转\(rttPart)"
        default: return "在线\(rttPart)"
        }
    }
}

public struct RCVirtualDisplayItem: Equatable, Identifiable, Sendable {
    public let slot: Int
    public let id: String
    public let cgDisplayID: UInt32
    public let width: Int
    public let height: Int
    public let hz: Int
    public let kind: String // persistent | auto | temporary
    public let source: String // local | remote
    public let ownerName: String
    public let expiresInSecs: Int?

    public init(
        slot: Int,
        id: String,
        cgDisplayID: UInt32,
        width: Int,
        height: Int,
        hz: Int,
        kind: String,
        source: String,
        ownerName: String,
        expiresInSecs: Int?
    ) {
        self.slot = slot
        self.id = id
        self.cgDisplayID = cgDisplayID
        self.width = width
        self.height = height
        self.hz = hz
        self.kind = kind
        self.source = source
        self.ownerName = ownerName
        self.expiresInSecs = expiresInSecs
    }

    public var kindBadge: String {
        switch kind {
        case "persistent": return "常驻"
        case "auto": return "自动"
        default: return "临时"
        }
    }
}

public struct RCMainDisplayState: Equatable, Sendable {
    public let curLogicalW: Int
    public let curLogicalH: Int
    public let curPixelW: Int
    public let curPixelH: Int
    public let curHz: Int
    public let curHiDPI: Bool
    public let targetPixelW: Int
    public let targetPixelH: Int
    public let targetHiDPI: Bool
    public let targetHz: Int
    public let autoPhone: Bool
    public let autoActive: Bool
    public let canRestore: Bool
    public let maxNativePixelW: Int
    public let maxNativePixelH: Int

    public init(
        curLogicalW: Int,
        curLogicalH: Int,
        curPixelW: Int,
        curPixelH: Int,
        curHz: Int,
        curHiDPI: Bool,
        targetPixelW: Int,
        targetPixelH: Int,
        targetHiDPI: Bool,
        targetHz: Int,
        autoPhone: Bool,
        autoActive: Bool,
        canRestore: Bool,
        maxNativePixelW: Int,
        maxNativePixelH: Int
    ) {
        self.curLogicalW = curLogicalW
        self.curLogicalH = curLogicalH
        self.curPixelW = curPixelW
        self.curPixelH = curPixelH
        self.curHz = curHz
        self.curHiDPI = curHiDPI
        self.targetPixelW = targetPixelW
        self.targetPixelH = targetPixelH
        self.targetHiDPI = targetHiDPI
        self.targetHz = targetHz
        self.autoPhone = autoPhone
        self.autoActive = autoActive
        self.canRestore = canRestore
        self.maxNativePixelW = maxNativePixelW
        self.maxNativePixelH = maxNativePixelH
    }

    public var atTarget: Bool {
        curPixelW == targetPixelW && curPixelH == targetPixelH && curHiDPI == targetHiDPI
    }

    public var currentSummary: String {
        if curHiDPI {
            return "\(curLogicalW)×\(curLogicalH) HiDPI（像素 \(curPixelW)×\(curPixelH)）"
        }
        return "\(curPixelW)×\(curPixelH) (1x)"
    }

    public var targetWorkspaceSummary: String {
        if targetHiDPI {
            return "等效视野 \(targetPixelW / 2)×\(targetPixelH / 2) · Retina 2x"
        }
        return "标准像素 \(targetPixelW)×\(targetPixelH) · 1x"
    }
}

public struct RCHostingSession: Equatable, Sendable {
    public let peerID: String
    public let peerName: String

    public init(peerID: String, peerName: String) {
        self.peerID = peerID
        self.peerName = peerName
    }
}

public struct RCViewingSession: Equatable, Identifiable, Sendable {
    public var id: String { peerID }
    public let peerID: String
    public let peerName: String
    public let state: String // connecting | waiting | connected | paused

    public init(peerID: String, peerName: String, state: String) {
        self.peerID = peerID
        self.peerName = peerName
        self.state = state
    }

    public var stateLabel: String {
        switch state {
        case "connecting": return "正在连接…"
        case "waiting": return "等待对方同意…"
        case "paused": return "已暂停"
        default: return "远控中"
        }
    }
}

public struct RCFileTransferJob: Equatable, Identifiable, Sendable {
    public var id: String { "\(peerID):\(jobID)" }
    public let peerID: String
    public let jobID: String
    public let label: String
    public let bytesDone: UInt64
    public let bytesTotal: UInt64
    public let state: String

    public init(peerID: String, jobID: String, label: String, bytesDone: UInt64, bytesTotal: UInt64, state: String) {
        self.peerID = peerID
        self.jobID = jobID
        self.label = label
        self.bytesDone = bytesDone
        self.bytesTotal = bytesTotal
        self.state = state
    }

    public var isActive: Bool {
        state == "Pending" || state == "Queued" || state == "Running" || state == "Interrupted"
    }

    public var progressFraction: Double {
        guard bytesTotal > 0 else { return state == "Complete" ? 1.0 : 0.0 }
        let ratio = Double(bytesDone) / Double(bytesTotal)
        guard ratio.isFinite else { return 0.0 }
        return min(1.0, max(0.0, ratio))
    }
}

public struct RCResolutionPreset: Equatable, Identifiable, Sendable {
    public var id: String { "\(pixelW)x\(pixelH)x\(hiDPI ? 2 : 1)" }
    public let pixelW: Int
    public let pixelH: Int
    public let hiDPI: Bool
    public let isFoldableGroup: Bool
    public let title: String
    public let subtitle: String

    public init(pixelW: Int, pixelH: Int, hiDPI: Bool, isFoldableGroup: Bool, title: String, subtitle: String) {
        self.pixelW = pixelW
        self.pixelH = pixelH
        self.hiDPI = hiDPI
        self.isFoldableGroup = isFoldableGroup
        self.title = title
        self.subtitle = subtitle
    }

    public static func allPresets(maxNativeW: Int = 5120, maxNativeH: Int = 2880) -> [RCResolutionPreset] {
        var list: [RCResolutionPreset] = [
            RCResolutionPreset(pixelW: 3544, pixelH: 2508, hiDPI: true, isFoldableGroup: true, title: "Xiaomi 18 Fold · 1.5x", subtitle: "3544×2508 · 推荐"),
            RCResolutionPreset(pixelW: 2956, pixelH: 2092, hiDPI: true, isFoldableGroup: true, title: "Xiaomi 18 Fold · 1.25x", subtitle: "2956×2092 · 舒适"),
            RCResolutionPreset(pixelW: 4140, pixelH: 2928, hiDPI: true, isFoldableGroup: true, title: "Xiaomi 18 Fold · 1.75x", subtitle: "4140×2928 · 进阶"),
            RCResolutionPreset(pixelW: 2364, pixelH: 1672, hiDPI: true, isFoldableGroup: true, title: "Xiaomi 18 Fold · 1x", subtitle: "2364×1672 · 大字"),
            RCResolutionPreset(pixelW: 4728, pixelH: 3344, hiDPI: true, isFoldableGroup: true, title: "Xiaomi 18 Fold · 2x", subtitle: "4728×3344 · 细密"),
            RCResolutionPreset(pixelW: 2752, pixelH: 2064, hiDPI: true, isFoldableGroup: false, title: "iPad Pro 13\"", subtitle: "2752×2064 · HiDPI"),
            RCResolutionPreset(pixelW: 2420, pixelH: 1668, hiDPI: true, isFoldableGroup: false, title: "iPad Pro 11\"", subtitle: "2420×1668 · HiDPI"),
            RCResolutionPreset(pixelW: 1920, pixelH: 1080, hiDPI: false, isFoldableGroup: false, title: "1080p 标准", subtitle: "1920×1080 · 1x"),
            RCResolutionPreset(pixelW: 2560, pixelH: 1440, hiDPI: true, isFoldableGroup: false, title: "2K HiDPI", subtitle: "2560×1440"),
            RCResolutionPreset(pixelW: 3200, pixelH: 1800, hiDPI: true, isFoldableGroup: false, title: "3.2K HiDPI", subtitle: "3200×1800"),
            RCResolutionPreset(pixelW: 3840, pixelH: 2160, hiDPI: true, isFoldableGroup: false, title: "4K HiDPI", subtitle: "3840×2160"),
        ]
        if maxNativeW >= 5120 && maxNativeH >= 2880 {
            list.append(
                RCResolutionPreset(
                    pixelW: maxNativeW,
                    pixelH: maxNativeH,
                    hiDPI: true,
                    isFoldableGroup: false,
                    title: "5K 原生",
                    subtitle: "\(maxNativeW)×\(maxNativeH) · HiDPI"
                )
            )
        }
        return list
    }
}

public struct RCSnapshot: Equatable, Sendable {
    public var daemonOnline: Bool = false
    public var meID: String = ""
    public var shownName: String = ""
    public var rawName: String = ""
    public var publicRelays: Bool = false
    public var lanVisible: Bool = true
    public var bootOnline: Bool = false
    public var allowControlWhenLocked: Bool = true
    public var autoUnlockEnabled: Bool = false
    public var hasUnlockPassword: Bool = false
    public var unlockPausedFailed: Bool = false
    public var unlockNeedsRebind: Bool = false
    public var stayAwake: Bool = true
    public var hostOnly: Bool = false
    public var fileSaveDir: String = ""
    public var filesSupported: Bool = false
    public var hasUnreadText: Bool = false
    public var filesActive: Bool = false
    public var privacyActive: Bool = false
    public var screenRecordingGranted: Bool = true
    public var accessibilityGranted: Bool = true
    public var skillState: String = "not_installed"
    public var hosting: RCHostingSession?
    public var viewing: [RCViewingSession] = []
    public var askingRememberFrom: String?
    public var noticeSeq: UInt64?
    public var noticeText: String?
    public var codes: [RCConnectionCode] = []
    public var relays: [RCRelayItem] = []
    public var devices: [RCDeviceItem] = []
    public var vdriverStatus: String = "installed"
    public var vdriverLastW: Int = 3544
    public var vdriverLastH: Int = 2508
    public var vdriverLastHz: Int = 60
    public var vdriverError: String = ""
    public var vdisplays: [RCVirtualDisplayItem] = []
    public var mainDisplay: RCMainDisplayState?

    public init() {}

    public var activeSessionCount: Int {
        (hosting != nil ? 1 : 0) + viewing.count
    }

    /// Compares UI-visible state while ignoring `RCConnectionCode.ageSeconds` ticks
    /// and sub-3ms RTT jitter so open popovers never re-render needlessly on background polls.
    public func isVisuallyEquivalent(to other: RCSnapshot) -> Bool {
        guard daemonOnline == other.daemonOnline,
              meID == other.meID,
              shownName == other.shownName,
              rawName == other.rawName,
              publicRelays == other.publicRelays,
              lanVisible == other.lanVisible,
              bootOnline == other.bootOnline,
              allowControlWhenLocked == other.allowControlWhenLocked,
              autoUnlockEnabled == other.autoUnlockEnabled,
              hasUnlockPassword == other.hasUnlockPassword,
              unlockPausedFailed == other.unlockPausedFailed,
              unlockNeedsRebind == other.unlockNeedsRebind,
              stayAwake == other.stayAwake,
              hostOnly == other.hostOnly,
              fileSaveDir == other.fileSaveDir,
              filesSupported == other.filesSupported,
              hasUnreadText == other.hasUnreadText,
              filesActive == other.filesActive,
              privacyActive == other.privacyActive,
              screenRecordingGranted == other.screenRecordingGranted,
              accessibilityGranted == other.accessibilityGranted,
              skillState == other.skillState,
              hosting == other.hosting,
              viewing == other.viewing,
              askingRememberFrom == other.askingRememberFrom,
              noticeSeq == other.noticeSeq,
              noticeText == other.noticeText,
              vdriverStatus == other.vdriverStatus,
              vdriverLastW == other.vdriverLastW,
              vdriverLastH == other.vdriverLastH,
              vdriverLastHz == other.vdriverLastHz,
              vdriverError == other.vdriverError,
              vdisplays == other.vdisplays,
              mainDisplay == other.mainDisplay,
              codes.count == other.codes.count,
              relays.count == other.relays.count,
              devices.count == other.devices.count else {
            return false
        }
        for (a, b) in zip(codes, other.codes) {
            if a.token != b.token || a.fullCode != b.fullCode { return false }
        }
        for (a, b) in zip(relays, other.relays) {
            if a.urlsCSV != b.urlsCSV || a.state != b.state || a.standInVia != b.standInVia { return false }
            if abs((a.rttMs ?? -10) - (b.rttMs ?? -10)) >= 3 { return false }
        }
        for (a, b) in zip(devices, other.devices) {
            if a.id != b.id
                || a.listed != b.listed
                || a.autoAccept != b.autoAccept
                || a.source != b.source
                || a.status != b.status
                || a.pathKind != b.pathKind
                || a.onLAN != b.onLAN
                || a.name != b.name
                || a.remember != b.remember
                || a.isPhone != b.isPhone
                || a.form != b.form
                || a.canWake != b.canWake
                || a.isWaking != b.isWaking {
                return false
            }
            if abs((a.rttMs ?? -10) - (b.rttMs ?? -10)) >= 3 { return false }
        }
        return true
    }

    public var networkSummaryText: String {
        guard daemonOnline else { return "远控守护未启动" }
        if let healthyRelay = relays.first(where: { $0.isHealthy }) {
            let ms = healthyRelay.rttMs.map { " · \($0)ms" } ?? ""
            return "自建中转就绪\(ms)"
        }
        if lanVisible && publicRelays {
            return "局域网 & P2P 就绪"
        }
        if lanVisible {
            return "仅局域网直连"
        }
        return "在线待命"
    }

    public static func previewShowcase() -> RCSnapshot {
        var s = RCSnapshot()
        s.daemonOnline = true
        s.meID = "0101010101010101010101010101010101010101010101010101010101010101"
        s.shownName = "Meon MacBook Pro"
        s.rawName = ""
        s.publicRelays = false
        s.lanVisible = true
        s.allowControlWhenLocked = true
        s.autoUnlockEnabled = true
        s.hasUnlockPassword = true
        s.stayAwake = true
        s.fileSaveDir = "/Users/demo/Downloads"
        s.filesSupported = true
        s.screenRecordingGranted = true
        s.accessibilityGranted = true
        s.skillState = "installed"
        s.codes = [
            RCConnectionCode(
                token: "8a4f21c09e12b304",
                ageSeconds: 12,
                fullCode: "rc1q9x7m4k2p8v5n3j6h1g0f4d2s8a7w9e3r5t6y2u1"
            )
        ]
        s.devices = [
            RCDeviceItem(
                id: "0202020202020202020202020202020202020202020202020202020202020202",
                listed: true,
                autoAccept: true,
                source: "lan",
                status: "online",
                rttMs: 2,
                pathKind: "direct",
                onLAN: true,
                name: "Xiaomi 18 Fold",
                remember: "-",
                isPhone: true,
                form: 3,
                version: "1.3.3",
                platform: 1
            ),
            RCDeviceItem(
                id: "0303030303030303030303030303030303030303030303030303030303030303",
                listed: true,
                autoAccept: true,
                source: "-",
                status: "online",
                rttMs: 9,
                pathKind: "direct",
                onLAN: false,
                name: "Studio 工作站",
                remember: "-",
                isPhone: false,
                form: 1,
                version: "1.3.3",
                platform: 2
            ),
            RCDeviceItem(
                id: "0404040404040404040404040404040404040404040404040404040404040404",
                listed: true,
                autoAccept: true,
                source: "-",
                status: "offline",
                rttMs: nil,
                pathKind: "-",
                onLAN: false,
                name: "书房 Mac mini",
                remember: "-",
                isPhone: false,
                form: 1,
                version: "1.3.3",
                platform: 3,
                canWake: true,
                isWaking: false
            ),
        ]
        s.mainDisplay = RCMainDisplayState(
            curLogicalW: 2560,
            curLogicalH: 1440,
            curPixelW: 5120,
            curPixelH: 2880,
            curHz: 60,
            curHiDPI: true,
            targetPixelW: 3544,
            targetPixelH: 2508,
            targetHiDPI: true,
            targetHz: 60,
            autoPhone: true,
            autoActive: false,
            canRestore: false,
            maxNativePixelW: 5120,
            maxNativePixelH: 2880
        )
        return s
    }
}

// MARK: - Deterministic TSV & JSON Parsers

public enum RCProtocolParser {
    public static func parseSnapshot(_ rawResponse: String) -> RCSnapshot {
        var text = rawResponse
        if text.hasPrefix("ok\t") {
            text.removeFirst(3)
        } else if text.hasPrefix("ok\n") {
            text.removeFirst(3)
        }
        var snap = RCSnapshot()
        snap.daemonOnline = true

        for lineSub in text.split(whereSeparator: \.isNewline) {
            let cols = lineSub.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard let tag = cols.first, !tag.isEmpty else { continue }
            switch tag {
            case "me":
                if cols.count >= 2 { snap.meID = cols[1] }
            case "files-supported":
                snap.filesSupported = true
            case "file-text":
                snap.hasUnreadText = true
            case "files-active":
                snap.filesActive = true
            case "privacy-on":
                snap.privacyActive = true
            case "perm":
                if cols.count >= 3 {
                    snap.screenRecordingGranted = cols[1] == "1"
                    snap.accessibilityGranted = cols[2] == "1"
                }
            case "skill":
                if cols.count >= 2 { snap.skillState = cols[1] }
            case "unlock":
                if cols.count >= 4 {
                    snap.autoUnlockEnabled = cols[1] == "1"
                    snap.hasUnlockPassword = cols[2] == "1"
                    snap.unlockPausedFailed = cols[3] == "1"
                    snap.unlockNeedsRebind = cols.count >= 5 && cols[4] == "1"
                }
            case "settings":
                if cols.count >= 15 {
                    snap.shownName = cols[1]
                    snap.rawName = cols[2]
                    snap.publicRelays = cols[3] == "1"
                    snap.lanVisible = cols[4] == "1"
                    snap.bootOnline = cols[5] == "1"
                    snap.allowControlWhenLocked = cols[6] == "1"
                    snap.stayAwake = cols[7] == "1"
                    snap.hostOnly = cols[9] == "1"
                    snap.fileSaveDir = cols[14]
                }
            case "relay":
                if cols.count >= 5 {
                    let rtt = Int(cols[4])
                    snap.relays.append(
                        RCRelayItem(
                            urlsCSV: cols[1],
                            state: cols[2],
                            standInVia: cols[3],
                            rttMs: rtt
                        )
                    )
                }
            case "hosting":
                if cols.count >= 3 {
                    snap.hosting = RCHostingSession(peerID: cols[1], peerName: cols[2])
                }
            case "viewing":
                if cols.count >= 4 {
                    snap.viewing.append(RCViewingSession(peerID: cols[1], peerName: cols[2], state: cols[3]))
                }
            case "asking":
                if cols.count >= 2 { snap.askingRememberFrom = cols[1] }
            case "notice":
                if cols.count >= 3, let seq = UInt64(cols[1]) {
                    snap.noticeSeq = seq
                    snap.noticeText = cols[2]
                }
            case "code":
                if cols.count >= 4 {
                    snap.codes.append(
                        RCConnectionCode(
                            token: cols[1],
                            ageSeconds: Int(cols[2]) ?? 0,
                            fullCode: cols[3]
                        )
                    )
                }
            case "dev":
                if cols.count >= 13 {
                    let item = RCDeviceItem(
                        id: cols[1],
                        listed: cols[2] == "1",
                        autoAccept: cols[3] == "1",
                        source: cols[4],
                        status: cols[5],
                        rttMs: Int(cols[6]),
                        pathKind: cols[7],
                        onLAN: cols[8] == "1",
                        name: cols[9],
                        remember: cols[10],
                        isPhone: cols[11] == "1",
                        form: Int(cols[12]) ?? 0,
                        version: cols.count >= 14 ? cols[13] : "",
                        platform: cols.count >= 15 ? (Int(cols[14]) ?? 0) : 0,
                        canWake: cols.count >= 16 ? (cols[15] == "1") : false,
                        isWaking: cols.count >= 17 ? (cols[16] == "1") : false
                    )
                    snap.devices.append(item)
                }
            case "vdriver":
                if cols.count >= 6 {
                    snap.vdriverStatus = cols[1]
                    snap.vdriverLastW = Int(cols[2]) ?? 3544
                    snap.vdriverLastH = Int(cols[3]) ?? 2508
                    snap.vdriverLastHz = Int(cols[4]) ?? 60
                    snap.vdriverError = cols[5]
                }
            case "vdisp":
                if cols.count >= 13 {
                    snap.vdisplays.append(
                        RCVirtualDisplayItem(
                            slot: Int(cols[1]) ?? 1,
                            id: cols[2],
                            cgDisplayID: UInt32(cols[3]) ?? 0,
                            width: Int(cols[4]) ?? 0,
                            height: Int(cols[5]) ?? 0,
                            hz: Int(cols[6]) ?? 60,
                            kind: cols[8],
                            source: cols[9],
                            ownerName: cols[10],
                            expiresInSecs: Int(cols[12])
                        )
                    )
                }
            case "maindisp":
                if cols.count >= 16 {
                    snap.mainDisplay = RCMainDisplayState(
                        curLogicalW: Int(cols[1]) ?? 0,
                        curLogicalH: Int(cols[2]) ?? 0,
                        curPixelW: Int(cols[3]) ?? 0,
                        curPixelH: Int(cols[4]) ?? 0,
                        curHz: Int(cols[5]) ?? 60,
                        curHiDPI: cols[6] == "1",
                        targetPixelW: Int(cols[7]) ?? 3544,
                        targetPixelH: Int(cols[8]) ?? 2508,
                        targetHiDPI: cols[9] == "1",
                        targetHz: Int(cols[10]) ?? 60,
                        autoPhone: cols[11] == "1",
                        autoActive: cols[12] == "1",
                        canRestore: cols[13] == "1",
                        maxNativePixelW: Int(cols[14]) ?? 5120,
                        maxNativePixelH: Int(cols[15]) ?? 2880
                    )
                }
            default:
                break
            }
        }

        snap.devices.sort { lhs, rhs in
            if lhs.isOnline != rhs.isOnline { return lhs.isOnline && !rhs.isOnline }
            if lhs.autoAccept != rhs.autoAccept { return lhs.autoAccept && !rhs.autoAccept }
            if lhs.onLAN != rhs.onLAN { return lhs.onLAN && !rhs.onLAN }
            return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
        }
        return snap
    }

    public static func parseFileJobsJSON(_ data: Data) -> [RCFileTransferJob] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] else {
            return []
        }
        var out: [RCFileTransferJob] = []
        for (peerID, list) in root {
            for obj in list {
                let jobIDStr: String
                if let n = obj["id"] as? NSNumber {
                    jobIDStr = n.stringValue
                } else if let s = obj["id"] as? String {
                    jobIDStr = s
                } else {
                    jobIDStr = "0"
                }
                let label = (obj["label"] as? String) ?? "文件"
                let done = (obj["bytes_done"] as? NSNumber)?.uint64Value ?? 0
                let total = (obj["bytes_total"] as? NSNumber)?.uint64Value ?? 0
                let state = (obj["state"] as? String) ?? "Pending"
                out.append(
                    RCFileTransferJob(
                        peerID: peerID,
                        jobID: jobIDStr,
                        label: label,
                        bytesDone: done,
                        bytesTotal: total,
                        state: state
                    )
                )
            }
        }
        out.sort { a, b in
            if a.isActive != b.isActive { return a.isActive && !b.isActive }
            return a.label < b.label
        }
        return out
    }
}

// MARK: - Bounded POSIX Unix Domain Socket IPC Client

public enum RCUnixSocketError: Error, LocalizedError, Equatable, Sendable {
    case socketUnavailable(String)
    case remoteError(String)
    case emptyReply

    public var errorDescription: String? {
        switch self {
        case let .socketUnavailable(msg): return msg
        case let .remoteError(msg): return msg
        case .emptyReply: return "远控守护返回了空响应"
        }
    }
}

public enum RCUnixSocketClient {
    private static let maxReplyBytes = 4 * 1024 * 1024

    public static func defaultSocketPath() -> String {
        let uid = Darwin.getuid()
        let base = ProcessInfo.processInfo.environment["RC_NODE_PIPE"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let sockBase: String
        if let base, !base.isEmpty {
            sockBase = (base as NSString).lastPathComponent
        } else {
            sockBase = "remote-control-node-s\(uid)"
        }
        let tmpDir = NSTemporaryDirectory()
        let candidate = (tmpDir as NSString).appendingPathComponent("\(sockBase).sock")
        if candidate.utf8.count < 100 {
            return candidate
        }
        return "/tmp/\(sockBase)-\(uid).sock"
    }

    public static func call(
        _ request: String,
        socketPath: String? = nil,
        timeoutMs: Int = 2500
    ) -> Result<String, RCUnixSocketError> {
        let path = socketPath ?? defaultSocketPath()
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            return .failure(.socketUnavailable("创建 Unix Socket 失败"))
        }
        defer { Darwin.close(fd) }

        var one: Int32 = 1
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        let clampedMs = max(200, min(15_000, timeoutMs))
        var tv = timeval(
            tv_sec: clampedMs / 1000,
            tv_usec: Int32((clampedMs % 1000) * 1000)
        )
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8CString)
        let maxSunLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxSunLen else {
            return .failure(.socketUnavailable("Socket 路径过长"))
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            for i in 0..<pathBytes.count {
                rawBuf[i] = UInt8(bitPattern: pathBytes[i])
            }
        }

        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.connect(fd, saPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            return .failure(.socketUnavailable("远控守护尚未就绪"))
        }

        let reqBytes = Array(request.utf8)
        var offset = 0
        while offset < reqBytes.count {
            let written = reqBytes.withUnsafeBytes { buf -> Int in
                guard let base = buf.baseAddress else { return -1 }
                return Darwin.send(fd, base.advanced(by: offset), reqBytes.count - offset, 0)
            }
            if written <= 0 {
                if errno == EINTR { continue }
                return .failure(.socketUnavailable("发送 IPC 指令失败"))
            }
            offset += written
        }
        _ = Darwin.shutdown(fd, SHUT_WR)

        var replyData = Data()
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            let n = Darwin.recv(fd, &chunk, chunk.count, 0)
            if n > 0 {
                if replyData.count + n > maxReplyBytes {
                    return .failure(.remoteError("IPC 响应超出长度上限"))
                }
                replyData.append(chunk, count: n)
            } else if n == 0 {
                break
            } else {
                if errno == EINTR { continue }
                return .failure(.socketUnavailable("读取 IPC 响应超时"))
            }
        }

        guard !replyData.isEmpty else {
            return .failure(.emptyReply)
        }
        let reply = String(decoding: replyData, as: UTF8.self)
        if reply.hasPrefix("ok\t") {
            return .success(String(reply.dropFirst(3)))
        }
        if reply.hasPrefix("ok\n") {
            return .success(String(reply.dropFirst(3)))
        }
        if reply == "ok" {
            return .success("")
        }
        if reply.hasPrefix("err\t") {
            return .failure(.remoteError(String(reply.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return .success(reply)
    }
}
