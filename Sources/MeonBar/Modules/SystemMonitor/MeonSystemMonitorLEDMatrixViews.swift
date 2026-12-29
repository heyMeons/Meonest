import MeonBarModulesCore
import SwiftUI

// MARK: - MetalForge LED Matrix System Monitor Stage (Ring / Tiles / Columns)

enum MeonSysMonVisualStyle: String, CaseIterable, Identifiable {
    case ring
    case tiles
    case columns

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ring: return "环状"
        case .tiles: return "磁贴"
        case .columns: return "柱阵"
        }
    }

    var symbol: String {
        switch self {
        case .ring: return "circle.dotted.circle"
        case .tiles: return "rectangle.3.group.fill"
        case .columns: return "chart.bar.fill"
        }
    }
}

enum MeonSysMonLens: String, CaseIterable, Identifiable {
    case memory
    case storage
    case cpu
    case gpu

    var id: String { rawValue }

    var title: String {
        switch self {
        case .memory: return "内存"
        case .storage: return "存储"
        case .cpu: return "处理器"
        case .gpu: return "图形"
        }
    }

    func livePercent(from s: SysMonitorSnapshot) -> Int {
        let raw: Double
        switch self {
        case .memory: raw = s.memUsedPercent
        case .storage: raw = s.diskUsedPercent
        case .cpu: raw = s.cpuPercent
        case .gpu: raw = s.gpuPercent
        }
        guard raw.isFinite else { return 0 }
        return Int(min(max(raw, 0), 100).rounded())
    }
}

struct MeonLEDMatrixSegment: Identifiable, Equatable {
    let id: String
    let title: String
    let shortTitle: String
    let valueText: String
    let fraction: Double        // Share of 100% total capacity (0...1)
    let percentOfTotal: Int
    let plainExplanation: String
    let symbol: String
    let rgb: (Double, Double, Double)

    var color: Color {
        Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    var hotCoreColor: Color {
        Color(
            red: min(1.0, rgb.0 * 0.58 + 0.42),
            green: min(1.0, rgb.1 * 0.58 + 0.42),
            blue: min(1.0, rgb.2 * 0.58 + 0.42)
        )
    }

    static func == (lhs: MeonLEDMatrixSegment, rhs: MeonLEDMatrixSegment) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.valueText == rhs.valueText
            && abs(lhs.fraction - rhs.fraction) < 0.0005
            && lhs.percentOfTotal == rhs.percentOfTotal
    }
}

struct MeonSysMonDeckModel: Equatable {
    let lens: MeonSysMonLens
    let centerPercentText: String
    let centerStatusText: String
    let centerAlert: Bool
    let headlinePrimary: String
    let headlineUnitSuffix: String
    let restingSubline: String
    let footerHint: String
    let footerIcon: String
    let footerAlert: Bool
    let segments: [MeonLEDMatrixSegment]
    let freeTitle: String
    let freeValueText: String
    let freeFraction: Double
    let freePercent: Int
    let freeExplanation: String

    // Precision MetalForge LED Palette
    private static let blueRGB = (0.216, 0.518, 0.863)      // #3784DC
    private static let emeraldRGB = (0.247, 0.769, 0.392)   // #3FC464
    private static let orangeRGB = (0.890, 0.467, 0.149)    // #E37726
    private static let roseRGB = (0.882, 0.325, 0.580)      // #E15394
    private static let cyanRGB = (0.145, 0.718, 0.820)      // #25B7D1
    private static let violetRGB = (0.553, 0.373, 0.871)    // #8D5FDE
    private static let silverRGB = (0.616, 0.631, 0.671)    // #9DA1AB
    private static let coralRGB = (0.843, 0.224, 0.243)     // #D7393E

    static func build(from s: SysMonitorSnapshot, lens: MeonSysMonLens) -> MeonSysMonDeckModel {
        switch lens {
        case .memory:
            return buildMemory(from: s)
        case .storage:
            return buildStorage(from: s)
        case .cpu:
            return buildCPU(from: s)
        case .gpu:
            return buildGPU(from: s)
        }
    }

    private static func buildMemory(from s: SysMonitorSnapshot) -> MeonSysMonDeckModel {
        let total = max(1, s.memTotalBytes)
        let used = min(total, max(0, s.memUsedBytes))
        let pct = Int(min(max(s.memUsedPercent, 0), 100).rounded())

        let wired = min(used, max(0, s.memWiredBytes))
        let compressed = min(max(0, used - wired), max(0, s.memCompressedBytes))
        let rawApp = s.memAppBytes > 0 ? s.memAppBytes : max(0, used - wired - compressed)
        let app = min(max(0, used - wired - compressed), rawApp)
        let cachedCap = max(0, total - used)
        let cached = min(cachedCap, max(0, s.memCachedBytes))
        let strictFree = max(0, total - used - cached)

        func frac(_ b: Int64) -> Double {
            min(1.0, max(0.0, Double(b) / Double(total)))
        }
        func pctInt(_ b: Int64) -> Int {
            Int((frac(b) * 100.0).rounded())
        }

        var segs: [MeonLEDMatrixSegment] = []
        if app > 0 || s.memTotalBytes == 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "mem-app",
                title: "运行应用",
                shortTitle: "应用",
                valueText: MeonSystemMonitorParser.formatBytes(app),
                fraction: max(0.02, frac(app)),
                percentOfTotal: pctInt(app),
                plainExplanation: "当前打开的软件与浏览器页面正在使用的活跃内存",
                symbol: "square.grid.2x2",
                rgb: blueRGB
            ))
        }
        if wired > 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "mem-wired",
                title: "系统常驻",
                shortTitle: "系统",
                valueText: MeonSystemMonitorParser.formatBytes(wired),
                fraction: max(0.015, frac(wired)),
                percentOfTotal: pctInt(wired),
                plainExplanation: "macOS 内核与驱动锁定的核心内存，不可被压缩换出",
                symbol: "gearshape",
                rgb: silverRGB
            ))
        }
        if compressed > 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "mem-compressed",
                title: "压缩内存",
                shortTitle: "压缩",
                valueText: MeonSystemMonitorParser.formatBytes(compressed),
                fraction: max(0.015, frac(compressed)),
                percentOfTotal: pctInt(compressed),
                plainExplanation: "暂未活跃的数据已被硬件实时压缩，腾出空间给前台应用",
                symbol: "arrow.down.right.and.arrow.up.left",
                rgb: violetRGB
            ))
        }
        if cached > 64 * 1_048_576 {
            segs.append(MeonLEDMatrixSegment(
                id: "mem-cache",
                title: "高速缓存",
                shortTitle: "缓存",
                valueText: MeonSystemMonitorParser.formatBytes(cached),
                fraction: max(0.015, frac(cached)),
                percentOfTotal: pctInt(cached),
                plainExplanation: "系统预读的近期文件缓存，软件需要内存时会瞬间自动让出",
                symbol: "bolt.horizontal",
                rgb: cyanRGB
            ))
        }

        let normalized = normalizeFractions(segs, maxTotal: min(0.96, frac(used + cached)))
        let freeFrac = max(0.0, 1.0 - normalized.reduce(0.0) { $0 + $1.fraction })
        let availableForApps = max(0, total - used)
        let pressureStatus: String
        let isAlert: Bool
        switch s.memPressure {
        case "critical":
            pressureStatus = "压力紧张"
            isAlert = true
        case "warn":
            pressureStatus = "压力偏紧"
            isAlert = true
        default:
            pressureStatus = "压力正常"
            isAlert = false
        }

        let swapText = s.swapUsedBytes >= 16 * 1_048_576
            ? "固态硬盘虚拟交换已用 \(MeonSystemMonitorParser.formatBytes(s.swapUsedBytes))"
            : "零虚拟交换占盘，全在高速物理内存中运行"

        return MeonSysMonDeckModel(
            lens: .memory,
            centerPercentText: "\(pct)%",
            centerStatusText: pressureStatus,
            centerAlert: isAlert,
            headlinePrimary: MeonSystemMonitorParser.formatBytes(used),
            headlineUnitSuffix: "/ \(MeonSystemMonitorParser.formatBytes(s.memTotalBytes)) 已用",
            restingSubline: "随时可用 \(MeonSystemMonitorParser.formatBytes(availableForApps))（含高速缓存）",
            footerHint: "\(pressureStatus) · \(swapText)",
            footerIcon: isAlert ? "exclamationmark.triangle.fill" : "memorychip",
            footerAlert: isAlert,
            segments: normalized,
            freeTitle: "空闲内存",
            freeValueText: MeonSystemMonitorParser.formatBytes(strictFree),
            freeFraction: freeFrac,
            freePercent: pctInt(strictFree),
            freeExplanation: "完全空置的物理内存，加上高速缓存共 \(MeonSystemMonitorParser.formatBytes(availableForApps)) 可立即分配"
        )
    }

    private static func buildStorage(from s: SysMonitorSnapshot) -> MeonSysMonDeckModel {
        let total = max(1, s.diskTotalBytes)
        let strictFree = min(total, max(0, s.diskStrictFreeBytes))
        let purgeable = min(max(0, total - strictFree), max(0, s.diskPurgeableBytes))
        let systemVol = min(max(0, total - strictFree - purgeable), max(0, s.diskSystemBytes))
        let swapOnDisk = s.swapUsedBytes >= 256 * 1_048_576
            ? min(max(0, total - strictFree - purgeable - systemVol), s.swapUsedBytes)
            : 0
        let appsAndData = max(0, total - strictFree - purgeable - systemVol - swapOnDisk)
        let effectiveUsed = max(0, total - s.diskFreeBytes)
        let pct = Int(min(max(s.diskUsedPercent, 0), 100).rounded())

        func frac(_ b: Int64) -> Double {
            min(1.0, max(0.0, Double(b) / Double(total)))
        }
        func pctInt(_ b: Int64) -> Int {
            Int((frac(b) * 100.0).rounded())
        }

        var segs: [MeonLEDMatrixSegment] = []
        if systemVol > 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "disk-sys",
                title: "macOS 系统",
                shortTitle: "系统",
                valueText: MeonSystemMonitorParser.formatBytes(systemVol),
                fraction: max(0.02, frac(systemVol)),
                percentOfTotal: pctInt(systemVol),
                plainExplanation: "只读签名保护的 macOS 系统核心卷",
                symbol: "gearshape",
                rgb: silverRGB
            ))
        }
        segs.append(MeonLEDMatrixSegment(
            id: "disk-data",
            title: "应用与个人文件",
            shortTitle: "应用与文件",
            valueText: MeonSystemMonitorParser.formatBytes(appsAndData),
            fraction: appsAndData > 64 * 1_048_576 ? max(0.03, frac(appsAndData)) : frac(appsAndData),
            percentOfTotal: pctInt(appsAndData),
            plainExplanation: "已安装的应用程序、项目代码、设计素材与个人文档",
            symbol: "externaldrive.fill",
            rgb: blueRGB
        ))
        if purgeable > 256 * 1_048_576 {
            segs.append(MeonLEDMatrixSegment(
                id: "disk-purge",
                title: "可自动释放缓存",
                shortTitle: "可释放",
                valueText: MeonSystemMonitorParser.formatBytes(purgeable),
                fraction: max(0.02, frac(purgeable)),
                percentOfTotal: pctInt(purgeable),
                plainExplanation: "本地快照与临时缓存，空间不足时 macOS 会自动清理回收",
                symbol: "sparkles",
                rgb: orangeRGB
            ))
        }
        if swapOnDisk > 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "disk-swap",
                title: "虚拟内存交换",
                shortTitle: "交换",
                valueText: MeonSystemMonitorParser.formatBytes(swapOnDisk),
                fraction: max(0.015, frac(swapOnDisk)),
                percentOfTotal: pctInt(swapOnDisk),
                plainExplanation: "内存不足时临时借用的固态硬盘空间，退出重负载应用后自动归还",
                symbol: "arrow.left.arrow.right",
                rgb: roseRGB
            ))
        }

        let usedPlusPurgeFrac = min(0.96, frac(total - strictFree))
        let normalized = normalizeFractions(segs, maxTotal: usedPlusPurgeFrac)
        let freeFrac = max(0.0, 1.0 - normalized.reduce(0.0) { $0 + $1.fraction })
        let isLow = pct >= 90
        let statusText = isLow ? "空间偏紧" : (pct >= 75 ? "空间适中" : "空间充裕")
        let footerLine = purgeable > 256 * 1_048_576
            ? "含 \(MeonSystemMonitorParser.formatBytes(purgeable)) 可自动回收缓存，实际最高可用 \(MeonSystemMonitorParser.formatBytes(s.diskFreeBytes))"
            : "当前剩余可用存储空间 \(MeonSystemMonitorParser.formatBytes(s.diskFreeBytes))"

        return MeonSysMonDeckModel(
            lens: .storage,
            centerPercentText: "\(pct)%",
            centerStatusText: statusText,
            centerAlert: isLow,
            headlinePrimary: MeonSystemMonitorParser.formatBytes(effectiveUsed),
            headlineUnitSuffix: "/ \(MeonSystemMonitorParser.formatBytes(s.diskTotalBytes)) 已用",
            restingSubline: "剩余可用 \(MeonSystemMonitorParser.formatBytes(s.diskFreeBytes))",
            footerHint: footerLine,
            footerIcon: isLow ? "exclamationmark.triangle.fill" : "internaldrive",
            footerAlert: isLow,
            segments: normalized,
            freeTitle: "纯空闲空间",
            freeValueText: MeonSystemMonitorParser.formatBytes(strictFree),
            freeFraction: freeFrac,
            freePercent: pctInt(strictFree),
            freeExplanation: "未存放任何缓存或文件的纯空余闪存块"
        )
    }

    private static func buildCPU(from s: SysMonitorSnapshot) -> MeonSysMonDeckModel {
        let totalPct = min(100.0, max(0.0, s.cpuPercent.isFinite ? s.cpuPercent : 0.0))
        let userRaw = min(totalPct, max(0.0, s.cpuUserPercent.isFinite && s.cpuUserPercent > 0 ? s.cpuUserPercent : totalPct * 0.72))
        let sysRaw = min(max(0.0, totalPct - userRaw), max(0.0, s.cpuSysPercent.isFinite && s.cpuSysPercent > 0 ? s.cpuSysPercent : totalPct - userRaw))

        let coreCount = max(1, s.cpuCores > 0 ? s.cpuCores : 10)
        let rawSessionSum = s.sessionProcs.reduce(0.0) { acc, item in
            acc + (item.cpuPercent.isFinite ? max(0, item.cpuPercent) : 0)
        }
        let aiNormPct = min(userRaw * 0.85, rawSessionSum / Double(coreCount))
        let fgAppPct = max(0.0, userRaw - aiNormPct)
        let idlePct = max(0.0, 100.0 - fgAppPct - aiNormPct - sysRaw)

        var segs: [MeonLEDMatrixSegment] = [
            MeonLEDMatrixSegment(
                id: "cpu-user",
                title: "前台应用",
                shortTitle: "应用",
                valueText: String(format: "%.1f%%", fgAppPct),
                fraction: max(0.015, fgAppPct / 100.0),
                percentOfTotal: Int(fgAppPct.rounded()),
                plainExplanation: "当前运行软件、浏览器渲染与编译任务消耗的处理器算力",
                symbol: "app.badge.checkmark",
                rgb: emeraldRGB
            ),
        ]
        if aiNormPct >= 0.4 {
            segs.append(MeonLEDMatrixSegment(
                id: "cpu-ai",
                title: "AI 后台任务",
                shortTitle: "AI 后台",
                valueText: String(format: "%.1f%%", aiNormPct),
                fraction: max(0.015, aiNormPct / 100.0),
                percentOfTotal: Int(aiNormPct.rounded()),
                plainExplanation: "AI 会话衍生出的本地命令、测试与守护进程算力占比",
                symbol: "sparkles",
                rgb: cyanRGB
            ))
        }
        segs.append(MeonLEDMatrixSegment(
            id: "cpu-sys",
            title: "系统内核",
            shortTitle: "内核",
            valueText: String(format: "%.1f%%", sysRaw),
            fraction: max(0.012, sysRaw / 100.0),
            percentOfTotal: Int(sysRaw.rounded()),
            plainExplanation: "macOS 窗口合成、文件读写与网络调度占用的底层算力",
            symbol: "cpu",
            rgb: orangeRGB
        ))

        let normalized = normalizeFractions(segs, maxTotal: min(0.98, max(0.03, totalPct / 100.0)))
        let freeFrac = max(0.0, 1.0 - normalized.reduce(0.0) { $0 + $1.fraction })
        let pctInt = Int(totalPct.rounded())
        let isHot = pctInt >= 88 || ((s.cpuTempC ?? 0) >= 86)
        let statusText = isHot ? "高负载" : (pctInt >= 45 ? "算力活跃" : "运行轻松")

        let coreBreakdown: String = {
            if s.perfCores > 0 && s.effCores > 0 {
                return "\(s.perfCores) 性能核 + \(s.effCores) 能效核"
            }
            if s.cpuCores > 0 {
                return "\(s.cpuCores) 核心处理器"
            }
            return s.chipName.isEmpty ? "Apple Silicon" : s.chipName
        }()
        let loadText: String = {
            guard !s.loadAverage.isEmpty else { return "算力余量充沛" }
            let formatted = s.loadAverage.prefix(3).map { String(format: "%.2f", $0) }.joined(separator: " / ")
            return "1·5·15 分钟平均负载 \(formatted)"
        }()

        return MeonSysMonDeckModel(
            lens: .cpu,
            centerPercentText: "\(pctInt)%",
            centerStatusText: statusText,
            centerAlert: isHot,
            headlinePrimary: String(format: "%.1f%%", totalPct),
            headlineUnitSuffix: "总算力占用",
            restingSubline: "\(coreBreakdown) · 空闲余量 \(Int(idlePct.rounded()))%",
            footerHint: "\(coreBreakdown) · \(loadText)",
            footerIcon: isHot ? "flame.fill" : "cpu",
            footerAlert: isHot,
            segments: normalized,
            freeTitle: "空闲算力",
            freeValueText: "\(Int(idlePct.rounded()))%",
            freeFraction: freeFrac,
            freePercent: Int(idlePct.rounded()),
            freeExplanation: "随时待命的处理器算力余量，突发重任务可瞬间拉满响应"
        )
    }

    private static func buildGPU(from s: SysMonitorSnapshot) -> MeonSysMonDeckModel {
        let totalPct = min(100.0, max(0.0, s.gpuPercent.isFinite ? s.gpuPercent : 0.0))
        let rendererPct = min(totalPct, max(0.0, s.gpuRendererPercent.isFinite ? s.gpuRendererPercent : totalPct * 0.7))
        let computePct = max(0.0, totalPct - rendererPct)
        let idlePct = max(0.0, 100.0 - totalPct)

        var segs: [MeonLEDMatrixSegment] = [
            MeonLEDMatrixSegment(
                id: "gpu-render",
                title: "画面与动效渲染",
                shortTitle: "画面渲染",
                valueText: "\(Int(rendererPct.rounded()))%",
                fraction: max(0.015, rendererPct / 100.0),
                percentOfTotal: Int(rendererPct.rounded()),
                plainExplanation: "桌面液态玻璃折射、窗口动画、设计画布与网页合成占用的图形核心",
                symbol: "sparkles.tv",
                rgb: violetRGB
            ),
        ]
        if computePct >= 0.8 || totalPct == 0 {
            segs.append(MeonLEDMatrixSegment(
                id: "gpu-compute",
                title: "计算与视频编解码",
                shortTitle: "计算加速",
                valueText: "\(Int(computePct.rounded()))%",
                fraction: max(0.012, computePct / 100.0),
                percentOfTotal: Int(computePct.rounded()),
                plainExplanation: "Metal 着色器、远控硬件视频流编码与本地模型推理负载",
                symbol: "square.stack.3d.up",
                rgb: cyanRGB
            ))
        }

        let normalized = normalizeFractions(segs, maxTotal: min(0.98, max(0.025, totalPct / 100.0)))
        let freeFrac = max(0.0, 1.0 - normalized.reduce(0.0) { $0 + $1.fraction })
        let pctInt = Int(totalPct.rounded())
        let isHot = pctInt >= 90 || ((s.gpuTempC ?? 0) >= 86)
        let statusText = isHot ? "满载渲染" : (pctInt >= 35 ? "图形活跃" : "图形轻载")
        let vramText = s.gpuMemUsedBytes > 0
            ? "显存占用 \(MeonSystemMonitorParser.formatBytes(s.gpuMemUsedBytes))"
            : "统一显存按需动态共享"
        let wattsText = s.systemWatts.flatMap { $0.isFinite && $0 > 0 ? String(format: " · 整机功耗 %.1f W", $0) : nil } ?? ""

        return MeonSysMonDeckModel(
            lens: .gpu,
            centerPercentText: "\(pctInt)%",
            centerStatusText: statusText,
            centerAlert: isHot,
            headlinePrimary: "\(pctInt)%",
            headlineUnitSuffix: "图形核心负载",
            restingSubline: "\(vramText) · 空闲余量 \(Int(idlePct.rounded()))%",
            footerHint: "\(vramText)\(wattsText)",
            footerIcon: "square.stack.3d.up",
            footerAlert: isHot,
            segments: normalized,
            freeTitle: "空闲图形算力",
            freeValueText: "\(Int(idlePct.rounded()))%",
            freeFraction: freeFrac,
            freePercent: Int(idlePct.rounded()),
            freeExplanation: "空闲待命的 GPU 核心余量"
        )
    }

    private static func normalizeFractions(_ items: [MeonLEDMatrixSegment], maxTotal: Double) -> [MeonLEDMatrixSegment] {
        guard !items.isEmpty else { return [] }
        let clampedTarget = min(0.98, max(0.02, maxTotal))
        let sum = items.reduce(0.0) { $0 + max(0.001, $1.fraction) }
        guard sum > 0 else { return items }
        let scale = clampedTarget / sum
        return items.map { seg in
            MeonLEDMatrixSegment(
                id: seg.id,
                title: seg.title,
                shortTitle: seg.shortTitle,
                valueText: seg.valueText,
                fraction: seg.fraction * scale,
                percentOfTotal: seg.percentOfTotal,
                plainExplanation: seg.plainExplanation,
                symbol: seg.symbol,
                rgb: seg.rgb
            )
        }
    }
}

// MARK: - Hero Obsidian LED Matrix Stage Card

struct MeonMetalForgeMonitorStageCard: View {
    let snapshot: SysMonitorSnapshot
    @Binding var visualStyle: MeonSysMonVisualStyle
    @Binding var activeLens: MeonSysMonLens

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var hoveredSegmentID: String?

    private static let freeHoverID = "__free__"
    // Locked MetalForge Obsidian Palette (invariant across Light/Dark themes)
    private static let cardBg = Color(red: 0.090, green: 0.098, blue: 0.110)       // #17191C
    private static let cardBorder = Color(red: 0.145, green: 0.157, blue: 0.176)   // #25282D
    private static let hairline = Color.white.opacity(0.075)
    private static let inkPrimary = Color(red: 0.945, green: 0.950, blue: 0.960)
    private static let inkSecondary = Color(red: 0.770, green: 0.785, blue: 0.810)
    private static let inkQuiet = Color(red: 0.525, green: 0.545, blue: 0.580)

    private var isAnimated: Bool {
        !isSnapshotRender && !reduceMotion
    }

    var body: some View {
        let deck = MeonSysMonDeckModel.build(from: snapshot, lens: activeLens)
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            lensSelectorBar
                .padding(.horizontal, 12)
                .padding(.top, 11)
                .padding(.bottom, 10)

            Rectangle()
                .fill(Self.hairline)
                .frame(height: 0.5)

            TimelineView(.animation(minimumInterval: 1.0 / 18.0, paused: !isAnimated)) { timeline in
                let phase = isAnimated ? timeline.date.timeIntervalSinceReferenceDate : 2.4
                Group {
                    switch visualStyle {
                    case .ring:
                        ringStage(deck: deck, phase: phase)
                    case .tiles:
                        tilesStage(deck: deck, phase: phase)
                    case .columns:
                        columnsStage(deck: deck, phase: phase)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
            }

            Rectangle()
                .fill(Self.hairline)
                .frame(height: 0.5)

            HStack(spacing: 7) {
                Image(systemName: deck.footerIcon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(deck.footerAlert ? MeonAccent.amber : Self.inkQuiet)
                Text(deck.footerHint)
                    .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(deck.footerAlert ? MeonAccent.amber.opacity(0.95) : Self.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(Self.cardBg, in: cardShape)
        .overlay(cardShape.strokeBorder(Self.cardBorder, lineWidth: 0.8))
        .onChange(of: activeLens) { _, _ in
            hoveredSegmentID = nil
        }
        .onChange(of: visualStyle) { _, _ in
            hoveredSegmentID = nil
        }
    }

    private var lensSelectorBar: some View {
        HStack(spacing: 6) {
            ForEach(MeonSysMonLens.allCases) { lens in
                let selected = activeLens == lens
                let pct = lens.livePercent(from: snapshot)
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        activeLens = lens
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(lens.title)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Self.inkPrimary : Self.inkQuiet)
                        Text("\(pct)%")
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(selected ? Color(red: 0.34, green: 0.78, blue: 0.98) : Self.inkQuiet.opacity(0.85))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? Color.white.opacity(0.10) : Color.white.opacity(0.025))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selected ? Color.white.opacity(0.16) : Color.clear, lineWidth: 0.6)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func headlineAndSubline(deck: MeonSysMonDeckModel) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(deck.headlinePrimary)
                    .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Self.inkPrimary)
                Text(deck.headlineUnitSuffix)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Self.inkQuiet)
            }
            .lineLimit(1)

            if let hoveredID = hoveredSegmentID {
                if hoveredID == Self.freeHoverID {
                    Text("\(deck.freeTitle) \(deck.freeValueText) · \(deck.freeExplanation)")
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(Self.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let seg = deck.segments.first(where: { $0.id == hoveredID }) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(seg.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(seg.hotCoreColor)
                        Text("\(seg.valueText) · \(seg.plainExplanation)")
                            .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                            .foregroundStyle(Self.inkSecondary)
                    }
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(deck.restingSubline)
                    .font(.system(size: 11.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(Self.inkQuiet)
                    .lineLimit(1)
            }
        }
    }

    // MARK: 1. Storage Ring (`metalforge.xyz/storagering`)

    private func ringStage(deck: MeonSysMonDeckModel, phase: Double) -> some View {
        let ringSide: CGFloat = 172
        let outerR: CGFloat = 82
        let innerR: CGFloat = 52
        let wedges = Self.computeRingWedges(deck: deck)

        return HStack(alignment: .center, spacing: 16) {
            ZStack {
                Canvas { context, size in
                    Self.drawLEDAnnulusRing(
                        in: &context,
                        size: size,
                        outerR: outerR,
                        innerR: innerR,
                        wedges: wedges,
                        hoveredID: hoveredSegmentID,
                        phase: phase
                    )
                }
                .frame(width: ringSide, height: ringSide)
                .onContinuousHover(coordinateSpace: .local) { hoverPhase in
                    switch hoverPhase {
                    case let .active(pt):
                        let hit = Self.hitTestRingWedge(
                            point: pt,
                            center: CGPoint(x: ringSide * 0.5, y: ringSide * 0.5),
                            innerR: innerR - 4,
                            outerR: outerR + 4,
                            wedges: wedges
                        )
                        if hoveredSegmentID != hit {
                            hoveredSegmentID = hit
                        }
                    case .ended:
                        hoveredSegmentID = nil
                    }
                }

                VStack(spacing: 2) {
                    Text(deck.centerPercentText)
                        .font(.system(size: 27, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(deck.centerAlert ? MeonAccent.coral : Self.inkPrimary)
                    Text(deck.centerStatusText)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(deck.centerAlert ? MeonAccent.amber : Self.inkQuiet)
                }
                .allowsHitTesting(false)
            }
            .frame(width: ringSide, height: ringSide)

            VStack(alignment: .leading, spacing: 9) {
                headlineAndSubline(deck: deck)

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(deck.segments) { seg in
                        ringLegendRow(
                            id: seg.id,
                            color: seg.color,
                            isHollow: false,
                            title: seg.title,
                            valueText: seg.valueText
                        )
                    }
                    if deck.freeFraction > 0.015 {
                        ringLegendRow(
                            id: Self.freeHoverID,
                            color: Self.inkQuiet,
                            isHollow: true,
                            title: deck.freeTitle,
                            valueText: deck.freeValueText
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ringLegendRow(
        id: String,
        color: Color,
        isHollow: Bool,
        title: String,
        valueText: String
    ) -> some View {
        let isThisHovered = hoveredSegmentID == id
        let isDimmed = hoveredSegmentID != nil && !isThisHovered

        return HStack(spacing: 7) {
            if isHollow {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.36), lineWidth: 1.1)
                    .frame(width: 8.5, height: 8.5)
            } else {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(color)
                    .frame(width: 8.5, height: 8.5)
            }

            Text(title)
                .font(.system(size: 12, weight: isThisHovered ? .semibold : .regular))
                .foregroundStyle(isThisHovered ? Self.inkPrimary : Self.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Text(valueText)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(isThisHovered ? Self.inkPrimary : Self.inkQuiet)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isThisHovered ? Color.white.opacity(0.07) : Color.clear)
        )
        .opacity(isDimmed ? 0.34 : 1.0)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredSegmentID = id
            } else if hoveredSegmentID == id {
                hoveredSegmentID = nil
            }
        }
    }

    // MARK: 2. Storage Tiles (`metalforge.xyz/storagetiles`)

    private func tilesStage(deck: MeonSysMonDeckModel, phase: Double) -> some View {
        let stageHeight: CGFloat = 132

        return VStack(alignment: .leading, spacing: 8) {
            headlineAndSubline(deck: deck)

            GeometryReader { geo in
                let bounds = CGRect(origin: .zero, size: geo.size)
                let tiles = Self.computeTreemapTiles(deck: deck, in: bounds)

                ZStack(alignment: .topLeading) {
                    Canvas { context, size in
                        Self.drawLEDTreemapTiles(
                            in: &context,
                            size: size,
                            tiles: tiles,
                            hoveredID: hoveredSegmentID,
                            phase: phase
                        )
                    }

                    ForEach(tiles) { tile in
                        if tile.rect.width >= 64 && tile.rect.height >= 36 {
                            let isDimmed = hoveredSegmentID != nil && hoveredSegmentID != tile.id
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tile.shortTitle)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(tile.isFree ? Self.inkQuiet : Self.inkPrimary)
                                if tile.rect.height >= 50 {
                                    Text(tile.valueText)
                                        .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                                        .foregroundStyle(tile.isFree ? Self.inkQuiet.opacity(0.8) : Self.inkSecondary)
                                }
                            }
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(Color(red: 0.08, green: 0.09, blue: 0.10).opacity(tile.isFree ? 0.55 : 0.78))
                            )
                            .offset(x: tile.rect.minX + 6, y: tile.rect.minY + 6)
                            .opacity(isDimmed ? 0.25 : 1.0)
                            .allowsHitTesting(false)
                        }
                    }
                }
                .onContinuousHover(coordinateSpace: .local) { hoverPhase in
                    switch hoverPhase {
                    case let .active(pt):
                        let hit = tiles.first(where: { $0.rect.contains(pt) })?.id
                        if hoveredSegmentID != hit {
                            hoveredSegmentID = hit
                        }
                    case .ended:
                        hoveredSegmentID = nil
                    }
                }
            }
            .frame(height: stageHeight)

            tilesCompactLegend(deck: deck)
        }
    }

    private func tilesCompactLegend(deck: MeonSysMonDeckModel) -> some View {
        let cols = [
            GridItem(.flexible(minimum: 110), spacing: 8, alignment: .leading),
            GridItem(.flexible(minimum: 110), spacing: 8, alignment: .leading),
            GridItem(.flexible(minimum: 110), spacing: 8, alignment: .leading),
        ]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: 5) {
            ForEach(deck.segments) { seg in
                tilesLegendPill(
                    id: seg.id,
                    title: seg.shortTitle,
                    valueText: seg.valueText,
                    dotColor: seg.color,
                    isFree: false
                )
            }
            if deck.freeFraction > 0.01 {
                tilesLegendPill(
                    id: Self.freeHoverID,
                    title: deck.freeTitle.replacingOccurrences(of: "纯", with: ""),
                    valueText: deck.freeValueText,
                    dotColor: Self.inkQuiet,
                    isFree: true
                )
            }
        }
    }

    private func tilesLegendPill(
        id: String,
        title: String,
        valueText: String,
        dotColor: Color,
        isFree: Bool
    ) -> some View {
        let isHovered = hoveredSegmentID == id
        let isDimmed = hoveredSegmentID != nil && !isHovered
        return HStack(spacing: 4.5) {
            if isFree {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                    .frame(width: 7.5, height: 7.5)
            } else {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(dotColor)
                    .frame(width: 7.5, height: 7.5)
            }
            Text(title)
                .font(.system(size: 11, weight: isHovered ? .semibold : .regular))
                .foregroundStyle(isHovered ? Self.inkPrimary : Self.inkSecondary)
                .lineLimit(1)
            Text(valueText)
                .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(isHovered ? Self.inkSecondary : Self.inkQuiet)
                .lineLimit(1)
        }
        .opacity(isDimmed ? 0.32 : 1.0)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredSegmentID = id
            } else if hoveredSegmentID == id {
                hoveredSegmentID = nil
            }
        }
    }

    // MARK: 3. Storage Columns (`metalforge.xyz/storagecolumns`)

    private func columnsStage(deck: MeonSysMonDeckModel, phase: Double) -> some View {
        let columns = Self.buildColumnItems(deck: deck)
        let maxFrac = max(0.22, columns.map(\.fraction).max() ?? 1.0)
        let ledRows = 22
        let pitch: CGFloat = 4.0
        let matrixHeight = CGFloat(ledRows) * pitch

        return VStack(alignment: .leading, spacing: 10) {
            headlineAndSubline(deck: deck)

            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(columns.enumerated()), id: \.element.id) { colIndex, col in
                    let isHovered = hoveredSegmentID == col.id
                    let isDimmed = hoveredSegmentID != nil && !isHovered

                    VStack(spacing: 6) {
                        Canvas { context, size in
                            Self.drawSingleLEDColumn(
                                in: &context,
                                size: size,
                                column: col,
                                columnSeed: colIndex,
                                maxScaleFraction: maxFrac,
                                isHovered: isHovered,
                                phase: phase
                            )
                        }
                        .frame(height: matrixHeight)

                        VStack(spacing: 2) {
                            Image(systemName: col.symbol)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(col.isFree ? Self.inkQuiet : col.color)
                                .frame(height: 13)

                            Text(col.shortTitle)
                                .font(.system(size: 11, weight: isHovered ? .semibold : .medium))
                                .foregroundStyle(isHovered ? Self.inkPrimary : Self.inkSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            Text(col.valueText)
                                .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(isHovered ? Self.inkSecondary : Self.inkQuiet)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .opacity(isDimmed ? 0.24 : 1.0)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            hoveredSegmentID = col.id
                        } else if hoveredSegmentID == col.id {
                            hoveredSegmentID = nil
                        }
                    }
                }
            }
        }
    }

    // MARK: - LED Geometry & Fast Batched Canvas Renderers (`4.0pt` Cartesian Pitch)

    fileprivate struct RingWedge {
        let id: String
        let isFree: Bool
        let startTurn: Double   // 0...1 clockwise from 12 o'clock
        let endTurn: Double
        let segment: MeonLEDMatrixSegment?
    }

    fileprivate struct TreemapTile: Identifiable {
        let id: String
        let shortTitle: String
        let valueText: String
        let isFree: Bool
        let rect: CGRect
        let segment: MeonLEDMatrixSegment?
    }

    fileprivate struct ColumnItem: Identifiable {
        let id: String
        let shortTitle: String
        let valueText: String
        let symbol: String
        let fraction: Double
        let isFree: Bool
        let rgb: (Double, Double, Double)

        var color: Color {
            Color(red: rgb.0, green: rgb.1, blue: rgb.2)
        }
    }

    @inline(__always)
    private static func cellHash(_ gx: Int, _ gy: Int, seed: Int = 0) -> UInt32 {
        var h = UInt32(bitPattern: Int32(truncatingIfNeeded: gx &* 374_761_393 &+ gy &* 668_265_263 &+ seed &* 1_442_695_041))
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return h ^ (h >> 16)
    }

    @inline(__always)
    private static func clockwiseTurnFromTop(dx: CGFloat, dy: CGFloat) -> Double {
        // 12 o'clock (dx=0, dy=-1) -> 0.0; 3 o'clock (dx=1, dy=0) -> 0.25
        var angle = atan2(Double(dx), Double(-dy)) / (2.0 * Double.pi)
        if angle < 0 { angle += 1.0 }
        return angle
    }

    private static func computeRingWedges(deck: MeonSysMonDeckModel) -> [RingWedge] {
        let gap = 0.0065
        var cursor = 0.0
        var out: [RingWedge] = []
        for seg in deck.segments where seg.fraction > 0.004 {
            let span = max(0.014, seg.fraction)
            let start = cursor + gap * 0.5
            let end = min(1.0 - gap * 0.5, cursor + span - gap * 0.5)
            if end > start {
                out.append(RingWedge(id: seg.id, isFree: false, startTurn: start, endTurn: end, segment: seg))
            }
            cursor += span
        }
        if cursor < 0.985 {
            let start = cursor + gap * 0.5
            let end = 1.0 - gap * 0.5
            if end > start {
                out.append(RingWedge(id: freeHoverID, isFree: true, startTurn: start, endTurn: end, segment: nil))
            }
        }
        return out
    }

    private static func hitTestRingWedge(
        point: CGPoint,
        center: CGPoint,
        innerR: CGFloat,
        outerR: CGFloat,
        wedges: [RingWedge]
    ) -> String? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let r = hypot(dx, dy)
        guard r >= innerR && r <= outerR else { return nil }
        let turn = clockwiseTurnFromTop(dx: dx, dy: dy)
        return wedges.first(where: { turn >= $0.startTurn && turn <= $0.endTurn })?.id
    }

    private static func drawLEDAnnulusRing(
        in context: inout GraphicsContext,
        size: CGSize,
        outerR: CGFloat,
        innerR: CGFloat,
        wedges: [RingWedge],
        hoveredID: String?,
        phase: Double
    ) {
        let pitch: CGFloat = 4.0
        let litSide: CGFloat = 2.6
        let cx = size.width * 0.5
        let cy = size.height * 0.5
        let cols = Int(floor(size.width / pitch))
        let rows = Int(floor(size.height / pitch))
        let originX = (size.width - CGFloat(cols) * pitch) * 0.5
        let originY = (size.height - CGFloat(rows) * pitch) * 0.5

        // Soft category glow wash under the LED annulus
        for wedge in wedges where !wedge.isFree {
            guard let seg = wedge.segment else { continue }
            let dim = (hoveredID != nil && hoveredID != wedge.id) ? 0.22 : 1.0
            var arc = Path()
            let midR = (outerR + innerR) * 0.5
            arc.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: midR,
                startAngle: .degrees(wedge.startTurn * 360.0 - 90.0),
                endAngle: .degrees(wedge.endTurn * 360.0 - 90.0),
                clockwise: false
            )
            context.stroke(
                arc,
                with: .color(seg.color.opacity(0.11 * dim)),
                style: StrokeStyle(lineWidth: outerR - innerR, lineCap: .butt)
            )
        }

        // Batched paths per wedge so 1,800 grid points draw in ~15 GPU fills
        var lowPaths = Array(repeating: Path(), count: wedges.count)
        var midPaths = Array(repeating: Path(), count: wedges.count)
        var brightEdgePaths = Array(repeating: Path(), count: wedges.count)
        var hotCorePaths = Array(repeating: Path(), count: wedges.count)
        var freeDimPath = Path()
        var freeTwinklePath = Path()

        let innerBoundary = innerR + pitch * 0.92
        let outerBoundary = outerR - pitch * 0.92

        for gy in 0..<rows {
            let py = originY + (CGFloat(gy) + 0.5) * pitch
            let dy = py - cy
            for gx in 0..<cols {
                let px = originX + (CGFloat(gx) + 0.5) * pitch
                let dx = px - cx
                let r = hypot(dx, dy)
                guard r >= innerR && r <= outerR else { continue }

                let turn = clockwiseTurnFromTop(dx: dx, dy: dy)
                guard let wIdx = wedges.firstIndex(where: { turn >= $0.startTurn && turn <= $0.endTurn }) else {
                    continue
                }
                let wedge = wedges[wIdx]
                let h = cellHash(gx, gy, seed: wIdx)
                let rand01 = Double(h & 0xFFFF) / 65535.0

                if wedge.isFree {
                    if (h % 29) == 0 {
                        let pulse = 0.5 + 0.5 * sin(phase * 1.9 + Double(h % 97))
                        if pulse > 0.55 {
                            freeTwinklePath.addEllipse(in: CGRect(x: px - 0.85, y: py - 0.85, width: 1.7, height: 1.7))
                            continue
                        }
                    }
                    freeDimPath.addRect(CGRect(x: px - 0.55, y: py - 0.55, width: 1.1, height: 1.1))
                    continue
                }

                let cellRect = CGRect(x: px - litSide * 0.5, y: py - litSide * 0.5, width: litSide, height: litSide)
                let cellCorner = CGSize(width: 0.65, height: 0.65)
                let angularEdgeMargin = Double(pitch * 0.88 / max(innerR, r)) / (2.0 * Double.pi)
                let isPerimeter = r <= innerBoundary
                    || r >= outerBoundary
                    || (turn - wedge.startTurn) <= angularEdgeMargin
                    || (wedge.endTurn - turn) <= angularEdgeMargin

                if isPerimeter {
                    brightEdgePaths[wIdx].addRoundedRect(in: cellRect, cornerSize: cellCorner)
                } else {
                    let shimmer = 0.5 + 0.5 * sin(phase * 1.6 + Double(h % 131) * 0.11)
                    if rand01 < 0.14 && shimmer > 0.52 {
                        hotCorePaths[wIdx].addRoundedRect(in: cellRect, cornerSize: cellCorner)
                    } else if rand01 < 0.58 {
                        midPaths[wIdx].addRoundedRect(in: cellRect, cornerSize: cellCorner)
                    } else {
                        lowPaths[wIdx].addRoundedRect(in: cellRect, cornerSize: cellCorner)
                    }
                }
            }
        }

        let freeDimFactor = (hoveredID != nil && hoveredID != freeHoverID) ? 0.25 : 1.0
        context.fill(freeDimPath, with: .color(Color.white.opacity(0.13 * freeDimFactor)))
        context.fill(freeTwinklePath, with: .color(Color(red: 0.62, green: 0.68, blue: 0.78).opacity(0.68 * freeDimFactor)))

        for (idx, wedge) in wedges.enumerated() where !wedge.isFree {
            guard let seg = wedge.segment else { continue }
            let isHovered = hoveredID == wedge.id
            let dim = (hoveredID != nil && !isHovered) ? 0.22 : 1.0
            let boost = isHovered ? 1.12 : 1.0

            context.fill(lowPaths[idx], with: .color(seg.color.opacity(min(1, 0.30 * boost) * dim)))
            context.fill(midPaths[idx], with: .color(seg.color.opacity(min(1, 0.72 * boost) * dim)))
            context.fill(brightEdgePaths[idx], with: .color(seg.color.opacity(min(1, 0.96 * boost) * dim)))
            context.fill(hotCorePaths[idx], with: .color(seg.hotCoreColor.opacity(min(1, 0.95 * boost) * dim)))
        }
    }

    private static func computeTreemapTiles(deck: MeonSysMonDeckModel, in bounds: CGRect) -> [TreemapTile] {
        struct Node {
            let id: String
            let shortTitle: String
            let valueText: String
            let weight: Double
            let isFree: Bool
            let segment: MeonLEDMatrixSegment?
        }

        var nodes: [Node] = deck.segments.filter { $0.fraction > 0.002 }.map {
            Node(id: $0.id, shortTitle: $0.shortTitle, valueText: $0.valueText, weight: max(0.025, $0.fraction), isFree: false, segment: $0)
        }
        if deck.freeFraction > 0.02 {
            nodes.append(Node(
                id: freeHoverID,
                shortTitle: deck.freeTitle,
                valueText: deck.freeValueText,
                weight: max(0.04, deck.freeFraction),
                isFree: true,
                segment: nil
            ))
        }

        func slice(_ items: [Node], rect: CGRect) -> [TreemapTile] {
            guard !items.isEmpty, rect.width > 4, rect.height > 4 else { return [] }
            if items.count == 1 {
                let n = items[0]
                let inset = rect.insetBy(dx: 2.0, dy: 2.0)
                return [TreemapTile(id: n.id, shortTitle: n.shortTitle, valueText: n.valueText, isFree: n.isFree, rect: inset, segment: n.segment)]
            }
            let total = items.reduce(0.0) { $0 + $1.weight }
            var acc = 0.0
            var splitIdx = 1
            for i in 0..<(items.count - 1) {
                acc += items[i].weight
                splitIdx = i + 1
                if acc >= total * 0.48 { break }
            }
            let leftItems = Array(items[..<splitIdx])
            let rightItems = Array(items[splitIdx...])
            let ratio = CGFloat(min(0.84, max(0.16, acc / max(0.0001, total))))

            if rect.width >= rect.height * 1.12 {
                let w1 = (rect.width * ratio / 4.0).rounded() * 4.0
                let r1 = CGRect(x: rect.minX, y: rect.minY, width: w1, height: rect.height)
                let r2 = CGRect(x: rect.minX + w1, y: rect.minY, width: max(0, rect.width - w1), height: rect.height)
                return slice(leftItems, rect: r1) + slice(rightItems, rect: r2)
            } else {
                let h1 = (rect.height * ratio / 4.0).rounded() * 4.0
                let r1 = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h1)
                let r2 = CGRect(x: rect.minX, y: rect.minY + h1, width: rect.width, height: max(0, rect.height - h1))
                return slice(leftItems, rect: r1) + slice(rightItems, rect: r2)
            }
        }

        return slice(nodes, rect: bounds)
    }

    private static func drawLEDTreemapTiles(
        in context: inout GraphicsContext,
        size: CGSize,
        tiles: [TreemapTile],
        hoveredID: String?,
        phase: Double
    ) {
        let pitch: CGFloat = 4.0
        let litSide: CGFloat = 2.6

        for (idx, tile) in tiles.enumerated() where tile.rect.width > 4 && tile.rect.height > 4 {
            let isHovered = hoveredID == tile.id
            let dim = (hoveredID != nil && !isHovered) ? 0.22 : 1.0
            let shape = Path(roundedRect: tile.rect, cornerRadius: 5.0)

            if tile.isFree {
                if isHovered {
                    context.stroke(
                        shape,
                        with: .color(Color.white.opacity(0.32)),
                        style: StrokeStyle(lineWidth: 1.0, dash: [3.5, 2.5])
                    )
                }
                var dimDots = Path()
                var twinkles = Path()
                let c0 = Int(ceil(tile.rect.minX / pitch))
                let c1 = Int(floor((tile.rect.maxX - 1) / pitch))
                let r0 = Int(ceil(tile.rect.minY / pitch))
                let r1 = Int(floor((tile.rect.maxY - 1) / pitch))
                if c1 >= c0 && r1 >= r0 {
                    for gy in r0...r1 {
                        let py = CGFloat(gy) * pitch + 2.0
                        guard py >= tile.rect.minY + 2 && py <= tile.rect.maxY - 2 else { continue }
                        for gx in c0...c1 {
                            let px = CGFloat(gx) * pitch + 2.0
                            guard px >= tile.rect.minX + 2 && px <= tile.rect.maxX - 2 else { continue }
                            let h = cellHash(gx, gy, seed: idx)
                            if (h % 31) == 0 && sin(phase * 1.8 + Double(h % 89)) > 0.2 {
                                twinkles.addEllipse(in: CGRect(x: px - 0.85, y: py - 0.85, width: 1.7, height: 1.7))
                            } else {
                                dimDots.addRect(CGRect(x: px - 0.55, y: py - 0.55, width: 1.1, height: 1.1))
                            }
                        }
                    }
                }
                context.fill(dimDots, with: .color(Color.white.opacity(0.12 * dim)))
                context.fill(twinkles, with: .color(Color(red: 0.62, green: 0.68, blue: 0.78).opacity(0.68 * dim)))
                continue
            }

            guard let seg = tile.segment else { continue }
            context.fill(shape, with: .color(seg.color.opacity(0.12 * dim)))

            var lowPath = Path()
            var midPath = Path()
            var perimeterPath = Path()
            var hotPath = Path()

            let startX = tile.rect.minX + 2.5
            let endX = tile.rect.maxX - 2.5
            let startY = tile.rect.minY + 2.5
            let endY = tile.rect.maxY - 2.5
            var gy = 0
            var py = startY
            while py <= endY {
                let isTopOrBottom = (py - startY) < pitch * 0.9 || (endY - py) < pitch * 0.9
                var gx = 0
                var px = startX
                while px <= endX {
                    let isLeftOrRight = (px - startX) < pitch * 0.9 || (endX - px) < pitch * 0.9
                    // Skip the 4 extreme sharp corner pixels to honor the 5pt rounded corner cleanly
                    if (isTopOrBottom && isLeftOrRight)
                        && ((px - startX < 2 && py - startY < 2)
                            || (endX - px < 2 && py - startY < 2)
                            || (px - startX < 2 && endY - py < 2)
                            || (endX - px < 2 && endY - py < 2)) {
                        px += pitch
                        gx += 1
                        continue
                    }
                    let cellRect = CGRect(x: px - litSide * 0.5, y: py - litSide * 0.5, width: litSide, height: litSide)
                    let corner = CGSize(width: 0.65, height: 0.65)
                    let h = cellHash(gx, gy, seed: idx + 17)
                    let rand01 = Double(h & 0xFFFF) / 65535.0
                    if isTopOrBottom || isLeftOrRight {
                        perimeterPath.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else if rand01 < 0.13 && sin(phase * 1.5 + Double(h % 113) * 0.1) > 0.1 {
                        hotPath.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else if rand01 < 0.56 {
                        midPath.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else {
                        lowPath.addRoundedRect(in: cellRect, cornerSize: corner)
                    }
                    px += pitch
                    gx += 1
                }
                py += pitch
                gy += 1
            }

            let boost = isHovered ? 1.12 : 1.0
            context.fill(lowPath, with: .color(seg.color.opacity(min(1, 0.30 * boost) * dim)))
            context.fill(midPath, with: .color(seg.color.opacity(min(1, 0.70 * boost) * dim)))
            context.fill(perimeterPath, with: .color(seg.color.opacity(min(1, 0.96 * boost) * dim)))
            context.fill(hotPath, with: .color(seg.hotCoreColor.opacity(min(1, 0.94 * boost) * dim)))
        }
    }

    private static func buildColumnItems(deck: MeonSysMonDeckModel) -> [ColumnItem] {
        var cols: [ColumnItem] = deck.segments.map { seg in
            ColumnItem(
                id: seg.id,
                shortTitle: seg.shortTitle,
                valueText: seg.valueText,
                symbol: seg.symbol,
                fraction: seg.fraction,
                isFree: false,
                rgb: seg.rgb
            )
        }
        cols.append(ColumnItem(
            id: freeHoverID,
            shortTitle: deck.freeTitle.replacingOccurrences(of: "纯", with: "").replacingOccurrences(of: "图形", with: ""),
            valueText: deck.freeValueText,
            symbol: "sparkles",
            fraction: deck.freeFraction,
            isFree: true,
            rgb: (0.48, 0.52, 0.58)
        ))
        return cols
    }

    private static func drawSingleLEDColumn(
        in context: inout GraphicsContext,
        size: CGSize,
        column: ColumnItem,
        columnSeed: Int,
        maxScaleFraction: Double,
        isHovered: Bool,
        phase: Double
    ) {
        let pitch: CGFloat = 4.0
        let litSide: CGFloat = 2.6
        let rows = max(8, Int(floor(size.height / pitch)))
        let cols = max(5, min(14, Int(floor((size.width - 2) / pitch))))
        let gridW = CGFloat(cols) * pitch
        let originX = (size.width - gridW) * 0.5

        let litRowCount: Int
        if column.fraction <= 0.001 {
            litRowCount = 0
        } else {
            let normalizedFill = min(1.0, max(0.06, column.fraction / max(0.05, maxScaleFraction)))
            let breathe = 0.35 * sin(phase * 1.7 + Double(columnSeed) * 0.9)
            let exactLitRows = Double(rows) * normalizedFill + breathe
            litRowCount = min(rows, max(1, Int(exactLitRows.rounded())))
        }
        let firstLitRow = rows - litRowCount

        if !column.isFree && litRowCount > 0 {
            let filledRect = CGRect(
                x: originX,
                y: CGFloat(firstLitRow) * pitch,
                width: gridW,
                height: CGFloat(litRowCount) * pitch
            )
            context.fill(
                Path(roundedRect: filledRect, cornerRadius: 3.0),
                with: .color(column.color.opacity(isHovered ? 0.18 : 0.11))
            )
        }

        var headroomDots = Path()
        var headroomTwinkles = Path()
        var lowCells = Path()
        var midCells = Path()
        var perimeterCells = Path()
        var hotCells = Path()

        for gy in 0..<rows {
            let py = (CGFloat(gy) + 0.5) * pitch
            let isLitRegion = !column.isFree && gy >= firstLitRow
            for gx in 0..<cols {
                let px = originX + (CGFloat(gx) + 0.5) * pitch
                let h = cellHash(gx, gy, seed: columnSeed * 31 + 7)
                if !isLitRegion {
                    let twinkleMod = column.isFree && gy >= firstLitRow ? 17 : 37
                    if (h % UInt32(twinkleMod)) == 0 && sin(phase * 1.9 + Double(h % 79)) > 0.25 {
                        headroomTwinkles.addEllipse(in: CGRect(x: px - 0.85, y: py - 0.85, width: 1.7, height: 1.7))
                    } else {
                        headroomDots.addRect(CGRect(x: px - 0.5, y: py - 0.5, width: 1.0, height: 1.0))
                    }
                } else {
                    let cellRect = CGRect(x: px - litSide * 0.5, y: py - litSide * 0.5, width: litSide, height: litSide)
                    let corner = CGSize(width: 0.65, height: 0.65)
                    let isPerimeter = gy == firstLitRow || gy == rows - 1 || gx == 0 || gx == cols - 1
                    let rand01 = Double(h & 0xFFFF) / 65535.0
                    if isPerimeter {
                        perimeterCells.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else if rand01 < 0.14 && sin(phase * 1.6 + Double(h % 103) * 0.1) > 0.15 {
                        hotCells.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else if rand01 < 0.56 {
                        midCells.addRoundedRect(in: cellRect, cornerSize: corner)
                    } else {
                        lowCells.addRoundedRect(in: cellRect, cornerSize: corner)
                    }
                }
            }
        }

        context.fill(headroomDots, with: .color(Color.white.opacity(column.isFree && isHovered ? 0.22 : 0.11)))
        context.fill(headroomTwinkles, with: .color(Color(red: 0.65, green: 0.72, blue: 0.82).opacity(0.72)))

        if column.isFree {
            let freeOutline = CGRect(
                x: originX,
                y: CGFloat(firstLitRow) * pitch,
                width: gridW,
                height: CGFloat(litRowCount) * pitch
            )
            context.stroke(
                Path(roundedRect: freeOutline, cornerRadius: 3.0),
                with: .color(Color.white.opacity(isHovered ? 0.42 : 0.20)),
                style: StrokeStyle(lineWidth: 1.0, dash: [3.0, 2.5])
            )
        } else {
            let boost = isHovered ? 1.15 : 1.0
            let hotColor = Color(
                red: min(1.0, column.rgb.0 * 0.55 + 0.45),
                green: min(1.0, column.rgb.1 * 0.55 + 0.45),
                blue: min(1.0, column.rgb.2 * 0.55 + 0.45)
            )
            context.fill(lowCells, with: .color(column.color.opacity(min(1, 0.30 * boost))))
            context.fill(midCells, with: .color(column.color.opacity(min(1, 0.70 * boost))))
            context.fill(perimeterCells, with: .color(column.color.opacity(min(1, 0.96 * boost))))
            context.fill(hotCells, with: .color(hotColor.opacity(min(1, 0.95 * boost))))
        }
    }
}
