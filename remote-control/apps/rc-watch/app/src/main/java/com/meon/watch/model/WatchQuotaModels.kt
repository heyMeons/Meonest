package com.meon.watch.model

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class QuotaTier {
    HEALTHY,
    WARNING,
    CRITICAL,
    TOKEN_ONLY,
    IDLE;

    companion object {
        fun fromWire(raw: String?, percent: Double?): QuotaTier {
            return when (raw?.lowercase(Locale.ROOT)) {
                "critical" -> CRITICAL
                "warning" -> WARNING
                "healthy" -> HEALTHY
                "tokenonly" -> TOKEN_ONLY
                "idle" -> IDLE
                else -> {
                    val p = percent ?: return IDLE
                    when {
                        p <= 15.0 -> CRITICAL
                        p < 50.0 -> WARNING
                        else -> HEALTHY
                    }
                }
            }
        }
    }
}

data class WatchPoolItem(
    val id: String,
    val title: String,
    val fiveHourPercent: Double?,
    val fiveHourResetEpochMs: Long?,
    val weeklyPercent: Double?,
    val weeklyResetEpochMs: Long?,
    val bottleneckPercent: Double,
)

data class WatchProviderQuota(
    val id: String,
    val providerId: String,
    val shortLabel: String,
    val displayName: String,
    val accountHint: String?,
    val planName: String?,
    val isPrimary: Boolean,
    val isRunning: Boolean,
    val tier: QuotaTier,
    val primaryDisplayText: String,
    val secondaryDisplayText: String,
    val bottleneckPercent: Double?,
    val bottleneckWindowKind: String?,
    val bottleneckResetEpochMs: Long?,
    val fiveHourPercent: Double?,
    val fiveHourResetEpochMs: Long?,
    val weeklyPercent: Double?,
    val weeklyResetEpochMs: Long?,
    val paceStatus: String?,
    val paceText: String?,
    val projectionText: String?,
    val budgetText: String?,
    val resetCredits: Int?,
    val todayTokens: Long,
    val thirtyDayTokens: Long,
    val costUSD30d: Double,
    val statusText: String,
    val pools: List<WatchPoolItem>,
) {
    val titleWithAccount: String
        get() = if (!accountHint.isNullOrBlank()) "$displayName · $accountHint" else displayName

    val progressFraction: Float
        get() {
            val pct = bottleneckPercent ?: return if (todayTokens > 0 || thirtyDayTokens > 0) 0.5f else 0f
            return (pct.coerceIn(0.0, 100.0) / 100.0).toFloat()
        }
}

data class WatchActiveTask(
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

data class WatchQuotaPayload(
    val schemaVersion: Int,
    val generatedAtEpochMs: Long,
    val hostName: String,
    val primaryProviderId: String,
    val aggregateTodayTokens: Long,
    val aggregateThirtyDayTokens: Long,
    val aggregateCostUSD30d: Double,
    val activeTaskCount: Int,
    val attentionTaskCount: Int,
    val activeTasks: List<WatchActiveTask>,
    val providers: List<WatchProviderQuota>,
) {
    val heroProvider: WatchProviderQuota?
        get() = providers.firstOrNull { it.isPrimary } ?: providers.firstOrNull()

    val secondaryProviders: List<WatchProviderQuota>
        get() {
            val heroId = heroProvider?.id
            return providers
                .filter { it.id != heroId }
                .sortedWith(
                    compareBy<WatchProviderQuota> {
                        it.bottleneckPercent ?: if (it.todayTokens > 0) 101.0 else 102.0
                    }.thenByDescending { it.isRunning }
                )
        }
}

data class WatchBridgeStatus(
    val watchId: String = "",
    val paired: Boolean = false,
    val hostId: String? = null,
    val hostName: String? = null,
    val relayCount: Int = 0,
    val pathKind: String? = null, // direct | relay | public
    val rttMs: Long? = null,
) {
    val pathBadgeText: String
        get() = when (pathKind) {
            "direct" -> "直连"
            "relay" -> "自建中转"
            "public" -> "公网中转"
            else -> if (paired) "已配对" else "未绑定"
        }
}

object WatchQuotaFormatters {
    fun parsePayload(obj: JSONObject): WatchQuotaPayload {
        val tasksArr = obj.optJSONArray("activeTasks") ?: JSONArray()
        val tasks = buildList {
            for (i in 0 until tasksArr.length()) {
                val t = tasksArr.optJSONObject(i) ?: continue
                add(
                    WatchActiveTask(
                        id = t.optString("id"),
                        providerId = t.optString("providerId"),
                        providerShort = t.optString("providerShort", "AI"),
                        providerName = t.optString("providerName", "Agent"),
                        title = t.optString("title", "任务运行中"),
                        state = t.optString("state", "running"),
                        stateLabel = t.optString("stateLabel", "工作中"),
                        needsAttention = t.optBoolean("needsAttention", false),
                        updatedAtEpochMs = t.optLong("updatedAtEpochMs", 0L),
                    )
                )
            }
        }

        val provArr = obj.optJSONArray("providers") ?: JSONArray()
        val providers = buildList {
            for (i in 0 until provArr.length()) {
                val p = provArr.optJSONObject(i) ?: continue
                val bottleneck = p.optNullableDouble("bottleneckPercent")
                val poolsArr = p.optJSONArray("pools") ?: JSONArray()
                val pools = buildList {
                    for (j in 0 until poolsArr.length()) {
                        val g = poolsArr.optJSONObject(j) ?: continue
                        add(
                            WatchPoolItem(
                                id = g.optString("id", "$j"),
                                title = g.optString("title", "默认池"),
                                fiveHourPercent = g.optNullableDouble("fiveHourPercent"),
                                fiveHourResetEpochMs = g.optNullableLong("fiveHourResetEpochMs"),
                                weeklyPercent = g.optNullableDouble("weeklyPercent"),
                                weeklyResetEpochMs = g.optNullableLong("weeklyResetEpochMs"),
                                bottleneckPercent = g.optDouble("bottleneckPercent", 100.0),
                            )
                        )
                    }
                }
                add(
                    WatchProviderQuota(
                        id = p.optString("id"),
                        providerId = p.optString("providerId"),
                        shortLabel = p.optString("shortLabel", "AI"),
                        displayName = p.optString("displayName", "AI"),
                        accountHint = p.optNullableString("accountHint"),
                        planName = p.optNullableString("planName"),
                        isPrimary = p.optBoolean("isPrimary", false),
                        isRunning = p.optBoolean("isRunning", false),
                        tier = QuotaTier.fromWire(p.optNullableString("tier"), bottleneck),
                        primaryDisplayText = p.optString("primaryDisplayText", "--"),
                        secondaryDisplayText = p.optString("secondaryDisplayText", ""),
                        bottleneckPercent = bottleneck,
                        bottleneckWindowKind = p.optNullableString("bottleneckWindowKind"),
                        bottleneckResetEpochMs = p.optNullableLong("bottleneckResetEpochMs"),
                        fiveHourPercent = p.optNullableDouble("fiveHourPercent"),
                        fiveHourResetEpochMs = p.optNullableLong("fiveHourResetEpochMs"),
                        weeklyPercent = p.optNullableDouble("weeklyPercent"),
                        weeklyResetEpochMs = p.optNullableLong("weeklyResetEpochMs"),
                        paceStatus = p.optNullableString("paceStatus"),
                        paceText = p.optNullableString("paceText"),
                        projectionText = p.optNullableString("projectionText"),
                        budgetText = p.optNullableString("budgetText"),
                        resetCredits = p.optNullableInt("resetCredits"),
                        todayTokens = p.optLong("todayTokens", 0L),
                        thirtyDayTokens = p.optLong("thirtyDayTokens", 0L),
                        costUSD30d = p.optDouble("costUSD30d", 0.0).let { if (it.isFinite()) it else 0.0 },
                        statusText = p.optString("statusText", ""),
                        pools = pools,
                    )
                )
            }
        }

        return WatchQuotaPayload(
            schemaVersion = obj.optInt("schemaVersion", 1),
            generatedAtEpochMs = obj.optLong("generatedAtEpochMs", 0L),
            hostName = cleanHostName(obj.optString("hostName", "Mac")),
            primaryProviderId = obj.optString("primaryProviderId", "antigravity"),
            aggregateTodayTokens = obj.optLong("aggregateTodayTokens", 0L),
            aggregateThirtyDayTokens = obj.optLong("aggregateThirtyDayTokens", 0L),
            aggregateCostUSD30d = obj.optDouble("aggregateCostUSD30d", 0.0).let { if (it.isFinite()) it else 0.0 },
            activeTaskCount = obj.optInt("activeTaskCount", 0),
            attentionTaskCount = obj.optInt("attentionTaskCount", 0),
            activeTasks = tasks,
            providers = providers,
        )
    }

    fun cleanHostName(raw: String?): String {
        if (raw.isNullOrBlank()) return "Mac"
        val sb = StringBuilder(raw.length)
        var i = 0
        while (i < raw.length) {
            val cp = raw.codePointAt(i)
            val charCount = Character.charCount(cp)
            val type = Character.getType(cp)
            val isEmojiOrSymbol = cp >= 0x1F000 ||
                cp in 0x2600..0x27BF ||
                cp in 0xFE00..0xFE0F ||
                cp == 0x200D ||
                type == Character.OTHER_SYMBOL.toInt() ||
                type == Character.SURROGATE.toInt()
            if (!isEmojiOrSymbol) {
                sb.appendCodePoint(cp)
            }
            i += charCount
        }
        val collapsed = sb.toString().replace(Regex("\\s+"), " ").trim()
        return collapsed.ifBlank { "Mac" }
    }

    fun formatPercent(value: Double?): String {
        if (value == null || !value.isFinite()) return "--"
        return "${value.coerceIn(0.0, 100.0).roundToInt()}%"
    }

    fun formatCompactTokens(tokens: Long): String {
        val safe = max(0L, tokens)
        return when {
            safe >= 1_000_000_000L -> String.format(Locale.US, "%.1fB", safe / 1_000_000_000.0)
            safe >= 100_000_000L -> "${(safe / 1_000_000.0).roundToInt()}M"
            safe >= 1_000_000L -> String.format(Locale.US, "%.1fM", safe / 1_000_000.0)
            safe >= 10_000L -> "${(safe / 1_000.0).roundToInt()}K"
            safe >= 1_000L -> String.format(Locale.US, "%.1fK", safe / 1_000.0)
            else -> safe.toString()
        }
    }

    fun formatUsd(usd: Double): String {
        if (!usd.isFinite() || usd <= 0.005) return "$0"
        return if (usd >= 100.0) {
            String.format(Locale.US, "$%.0f", usd)
        } else {
            String.format(Locale.US, "$%.1f", usd)
        }
    }

    fun formatResetCountdown(resetEpochMs: Long?, nowEpochMs: Long = System.currentTimeMillis()): String? {
        if (resetEpochMs == null || resetEpochMs <= 0L) return null
        val diffSec = (resetEpochMs - nowEpochMs) / 1000L
        if (diffSec <= 0L) return "即将重置"
        val days = diffSec / 86_400L
        val hours = (diffSec % 86_400L) / 3_600L
        val mins = (diffSec % 3_600L) / 60L
        return when {
            days >= 1L && hours > 0L -> "${days}天${hours}时"
            days >= 1L -> "${days}天"
            hours >= 1L && mins >= 10L -> "${hours}时${mins}分"
            hours >= 1L -> "${hours}小时"
            else -> "${max(1L, mins)}分钟"
        }
    }

    fun formatRelativeSyncAge(generatedEpochMs: Long, nowEpochMs: Long = System.currentTimeMillis()): String {
        if (generatedEpochMs <= 0L) return "未同步"
        val diffSec = max(0L, (nowEpochMs - generatedEpochMs) / 1000L)
        return when {
            diffSec < 45L -> "刚刚"
            diffSec < 3_600L -> "${diffSec / 60L}分前"
            diffSec < 86_400L -> "${diffSec / 3_600L}小时前"
            else -> "${diffSec / 86_400L}天前"
        }
    }

    private fun JSONObject.optNullableString(key: String): String? {
        if (isNull(key) || !has(key)) return null
        return optString(key, "").takeIf { it.isNotBlank() && it != "null" }
    }

    private fun JSONObject.optNullableDouble(key: String): Double? {
        if (isNull(key) || !has(key)) return null
        val v = optDouble(key, Double.NaN)
        return if (v.isFinite()) min(100.0, max(0.0, v)) else null
    }

    private fun JSONObject.optNullableLong(key: String): Long? {
        if (isNull(key) || !has(key)) return null
        val v = optLong(key, 0L)
        return if (v > 0L) v else null
    }

    private fun JSONObject.optNullableInt(key: String): Int? {
        if (isNull(key) || !has(key)) return null
        return optInt(key)
    }
}
