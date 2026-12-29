package com.rc.android.state

import com.rc.android.model.DeviceItem
import com.rc.android.model.LiveStats
import kotlin.math.roundToInt

internal data class MacAiTaskItem(
    val id: String,
    val providerId: String,
    val providerShort: String,
    val providerName: String,
    val title: String,
    val state: String,
    val stateLabel: String,
    val needsAttention: Boolean,
    val updatedAtEpochMs: Long,
)

internal data class MacAiPoolItem(
    val id: String,
    val title: String,
    val bottleneckPercent: Double,
    val fiveHourPercent: Double?,
)

internal data class MacAiProviderQuota(
    val id: String,
    val providerId: String,
    val displayName: String,
    val shortLabel: String,
    val planName: String?,
    val primaryDisplayText: String,
    val secondaryDisplayText: String,
    val bottleneckPercent: Double,
    val paceText: String?,
    val budgetText: String?,
    val tier: String, // "healthy" | "warning" | "critical"
    val isRunning: Boolean,
    val isPrimary: Boolean,
    val pools: List<MacAiPoolItem>,
)

internal data class MacHubTelemetry(
    val hostName: String,
    val generatedAtEpochMs: Long,
    val activeTaskCount: Int,
    val attentionTaskCount: Int,
    val activeTasks: List<MacAiTaskItem>,
    val providers: List<MacAiProviderQuota>,
)

internal data class MacHubSnapshotState(
    val peer: String,
    val loading: Boolean = false,
    val telemetry: MacHubTelemetry? = null,
    val error: String? = null,
    val fetchedAtMs: Long = 0L,
)

internal enum class LinkHealthTier {
    Excellent,
    Good,
    Elevated,
    Checking,
    Offline,
}

internal data class LinkHealthSummary(
    val routeLabel: String,
    val rttMs: Int,
    val qualityLabel: String,
    val tier: LinkHealthTier,
)

internal object MacHubTelemetryParser {
    @Suppress("UNCHECKED_CAST")
    fun parse(rawJson: String): MacHubTelemetry? {
        val root = runCatching { MiniJsonParser(rawJson).parse() as? Map<String, Any?> }.getOrNull()
            ?: return null
        val hostName = root.str("hostName").trim()
        val generatedAt = root.long("generatedAtEpochMs")
        val activeTaskCount = root.int("activeTaskCount").coerceAtLeast(0)
        val attentionTaskCount = root.int("attentionTaskCount").coerceAtLeast(0)

        val tasks = root.listOfMaps("activeTasks").mapIndexedNotNull { i, t ->
            val title = t.str("title").trim()
            if (title.isEmpty()) return@mapIndexedNotNull null
            MacAiTaskItem(
                id = t.str("id").ifEmpty { "$i" },
                providerId = t.str("providerId"),
                providerShort = t.str("providerShort").ifBlank { "AI" },
                providerName = t.str("providerName").ifBlank { "AI" },
                title = title,
                state = t.str("state").ifBlank { "running" },
                stateLabel = t.str("stateLabel").ifBlank { "运行中" },
                needsAttention = t.bool("needsAttention"),
                updatedAtEpochMs = t.long("updatedAtEpochMs"),
            )
        }

        val providers = root.listOfMaps("providers").mapIndexedNotNull { i, p ->
            val displayName = p.str("displayName").trim()
            if (displayName.isEmpty()) return@mapIndexedNotNull null
            val pct = p.doubleOrNull("bottleneckPercent")?.coerceIn(0.0, 100.0) ?: 0.0
            val primaryText = p.str("primaryDisplayText").trim().ifEmpty { "${pct.roundToInt()}%" }
            val pools = p.listOfMaps("pools").mapIndexedNotNull { j, pl ->
                val title = pl.str("title").trim()
                if (title.isEmpty()) return@mapIndexedNotNull null
                val plPct = pl.doubleOrNull("bottleneckPercent")?.coerceIn(0.0, 100.0)
                    ?: return@mapIndexedNotNull null
                MacAiPoolItem(
                    id = pl.str("id").ifEmpty { "$j" },
                    title = title,
                    bottleneckPercent = plPct,
                    fiveHourPercent = pl.doubleOrNull("fiveHourPercent"),
                )
            }
            MacAiProviderQuota(
                id = p.str("id").ifEmpty { "$i" },
                providerId = p.str("providerId"),
                displayName = displayName,
                shortLabel = p.str("shortLabel").ifBlank { displayName.take(3).ifBlank { "AI" } },
                planName = p.str("planName").trim().takeIf { it.isNotEmpty() && it != "null" },
                primaryDisplayText = primaryText,
                secondaryDisplayText = p.str("secondaryDisplayText").trim(),
                bottleneckPercent = pct,
                paceText = p.str("paceText").trim().takeIf { it.isNotEmpty() && it != "null" },
                budgetText = p.str("budgetText").trim().takeIf { it.isNotEmpty() && it != "null" },
                tier = p.str("tier").ifBlank { "healthy" }.lowercase(),
                isRunning = p.bool("isRunning"),
                isPrimary = p.bool("isPrimary"),
                pools = pools,
            )
        }

        return MacHubTelemetry(
            hostName = hostName,
            generatedAtEpochMs = generatedAt,
            activeTaskCount = maxOf(activeTaskCount, tasks.size),
            attentionTaskCount = maxOf(attentionTaskCount, tasks.count { it.needsAttention }),
            activeTasks = tasks,
            providers = providers,
        )
    }

    fun evaluateLinkHealth(device: DeviceItem?, stats: LiveStats, isEn: Boolean): LinkHealthSummary {
        if (device != null && !device.isOnline) {
            return when {
                device.waking -> LinkHealthSummary(
                    routeLabel = if (isEn) "Waking computer…" else "正在唤醒电脑…",
                    rttMs = 0,
                    qualityLabel = if (isEn) "Waking" else "唤醒中",
                    tier = LinkHealthTier.Checking,
                )
                device.status == "checking" -> LinkHealthSummary(
                    routeLabel = if (isEn) "Checking connection…" else "正在检测连接…",
                    rttMs = 0,
                    qualityLabel = if (isEn) "Checking" else "检测中",
                    tier = LinkHealthTier.Checking,
                )
                device.status == "unreachable" -> LinkHealthSummary(
                    routeLabel = if (isEn) "Unable to reach computer" else "无法连接电脑",
                    rttMs = 0,
                    qualityLabel = if (isEn) "No response" else "未响应",
                    tier = LinkHealthTier.Offline,
                )
                device.status == "refused" -> LinkHealthSummary(
                    routeLabel = if (isEn) "Connection refused by computer" else "对方拒绝连接",
                    rttMs = 0,
                    qualityLabel = if (isEn) "Refused" else "已拒绝",
                    tier = LinkHealthTier.Offline,
                )
                else -> LinkHealthSummary(
                    routeLabel = if (isEn) "Computer is offline" else "电脑已离线",
                    rttMs = 0,
                    qualityLabel = if (isEn) "Offline" else "离线",
                    tier = LinkHealthTier.Offline,
                )
            }
        }
        val rawPath = stats.pathKind.ifBlank { device?.path.orEmpty() }
        val onLan = device?.onLan == true
        val rtt = if (stats.rttMs > 0) stats.rttMs else (device?.rttMs ?: 0)
        val route = when (rawPath) {
            "direct" -> when {
                onLan -> if (isEn) "LAN Direct" else "局域网直连"
                else -> if (isEn) "Direct" else "外网直连"
            }
            "relay" -> if (isEn) "Own Relay" else "自建中转"
            "public" -> if (isEn) "Trying Direct" else "正在尝试直连"
            else -> if (onLan) {
                if (isEn) "LAN" else "局域网"
            } else {
                if (isEn) "Checking link" else "链路检测中"
            }
        }
        val (tier, quality) = when {
            rtt <= 0 -> LinkHealthTier.Checking to (if (isEn) "Checking" else "检测中")
            rtt <= 35 && rawPath == "direct" -> LinkHealthTier.Excellent to (if (isEn) "Smooth" else "流畅")
            rtt <= 70 -> LinkHealthTier.Good to (if (isEn) "Good" else "良好")
            else -> LinkHealthTier.Elevated to (if (isEn) "High RTT" else "延迟偏高")
        }
        return LinkHealthSummary(
            routeLabel = route,
            rttMs = rtt,
            qualityLabel = quality,
            tier = tier,
        )
    }

    fun formatRelativeAge(generatedAtEpochMs: Long, nowEpochMs: Long, isEn: Boolean): String {
        if (generatedAtEpochMs <= 0L) return ""
        val diffSec = ((nowEpochMs - generatedAtEpochMs) / 1000L).coerceAtLeast(0L)
        return when {
            diffSec < 45L -> if (isEn) "Just now" else "刚刚"
            diffSec < 3600L -> {
                val mins = (diffSec / 60L).coerceAtLeast(1L)
                if (isEn) "${mins}m ago" else "${mins} 分钟前"
            }
            else -> {
                val hrs = diffSec / 3600L
                if (isEn) "${hrs}h ago" else "${hrs} 小时前"
            }
        }
    }
}

private fun Map<String, Any?>.str(key: String): String = (this[key] as? String).orEmpty()
private fun Map<String, Any?>.bool(key: String): Boolean = this[key] as? Boolean ?: false
private fun Map<String, Any?>.long(key: String): Long = (this[key] as? Number)?.toLong() ?: 0L
private fun Map<String, Any?>.int(key: String): Int = (this[key] as? Number)?.toInt() ?: 0
private fun Map<String, Any?>.doubleOrNull(key: String): Double? =
    (this[key] as? Number)?.toDouble()?.takeIf { !it.isNaN() }

@Suppress("UNCHECKED_CAST")
private fun Map<String, Any?>.listOfMaps(key: String): List<Map<String, Any?>> =
    (this[key] as? List<*>)?.mapNotNull { it as? Map<String, Any?> }.orEmpty()

/** Minimal pure-Kotlin RFC 8259 JSON parser (works identically on Android & JVM unit tests). */
private class MiniJsonParser(private val src: String) {
    private var i = 0

    fun parse(): Any? {
        skipWs()
        val value = parseValue()
        skipWs()
        return value
    }

    private fun skipWs() {
        while (i < src.length && src[i].isWhitespace()) i++
    }

    private fun parseValue(): Any? {
        skipWs()
        if (i >= src.length) error("unexpected eof")
        return when (src[i]) {
            '{' -> parseObject()
            '[' -> parseArray()
            '"' -> parseString()
            't' -> { expect("true"); true }
            'f' -> { expect("false"); false }
            'n' -> { expect("null"); null }
            else -> parseNumber()
        }
    }

    private fun parseObject(): Map<String, Any?> {
        i++ // '{'
        val map = LinkedHashMap<String, Any?>()
        skipWs()
        if (i < src.length && src[i] == '}') {
            i++
            return map
        }
        while (true) {
            skipWs()
            val key = parseString()
            skipWs()
            if (i >= src.length || src[i] != ':') error("expected :")
            i++
            map[key] = parseValue()
            skipWs()
            when {
                i < src.length && src[i] == ',' -> i++
                i < src.length && src[i] == '}' -> { i++; return map }
                else -> error("expected , or }")
            }
        }
    }

    private fun parseArray(): List<Any?> {
        i++ // '['
        val list = ArrayList<Any?>()
        skipWs()
        if (i < src.length && src[i] == ']') {
            i++
            return list
        }
        while (true) {
            list += parseValue()
            skipWs()
            when {
                i < src.length && src[i] == ',' -> i++
                i < src.length && src[i] == ']' -> { i++; return list }
                else -> error("expected , or ]")
            }
        }
    }

    private fun parseString(): String {
        if (i >= src.length || src[i] != '"') error("expected \"")
        i++
        val sb = StringBuilder()
        while (i < src.length) {
            val ch = src[i++]
            when (ch) {
                '"' -> return sb.toString()
                '\\' -> {
                    if (i >= src.length) error("bad escape")
                    when (val esc = src[i++]) {
                        '"', '\\', '/' -> sb.append(esc)
                        'b' -> sb.append('\b')
                        'f' -> sb.append('\u000C')
                        'n' -> sb.append('\n')
                        'r' -> sb.append('\r')
                        't' -> sb.append('\t')
                        'u' -> {
                            val hex = src.substring(i, i + 4)
                            sb.append(hex.toInt(16).toChar())
                            i += 4
                        }
                        else -> sb.append(esc)
                    }
                }
                else -> sb.append(ch)
            }
        }
        error("unterminated string")
    }

    private fun parseNumber(): Number {
        val start = i
        if (i < src.length && src[i] == '-') i++
        var isFloat = false
        while (i < src.length) {
            val ch = src[i]
            if (ch in '0'..'9') {
                i++
            } else if (ch == '.' || ch == 'e' || ch == 'E' || ch == '+' || ch == '-') {
                isFloat = true
                i++
            } else {
                break
            }
        }
        val token = src.substring(start, i)
        return if (isFloat) token.toDouble() else token.toLongOrNull() ?: token.toDouble()
    }

    private fun expect(lit: String) {
        if (!src.startsWith(lit, i)) error("expected $lit")
        i += lit.length
    }
}
