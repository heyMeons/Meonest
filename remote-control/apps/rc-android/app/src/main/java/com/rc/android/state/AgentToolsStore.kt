package com.rc.android.state

import android.content.Context
import android.content.Intent
import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.net.URI
import java.util.Locale
import java.util.UUID

const val AGY_DASHBOARD_URL = "https://antigravity.google.com"
const val AGENT_KIND_ANTIGRAVITY = "antigravity"
const val AGENT_KIND_WEB = "web"

data class AgentToolItem(
    val id: String,
    val name: String,
    val url: String,
    val kind: String = inferAgentKind(url),
)

private val URL_TOKEN_REGEX = Regex("""https?://[^\s<>"'`]+""", RegexOption.IGNORE_CASE)
private val HOSTNAME_LINE_REGEX = Regex("""(?im)^\s*Hostname:\s*([A-Za-z0-9._-]+)\s*$""")
private val BARE_HOST_REGEX = Regex(
    """^(?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}(?::\d{1,5})?(?:/[^\s<>"'`]*)?$""",
)

/**
 * Extracts and normalizes a valid `http(s)://` Agent remote-control URL from free-form text
 * (such as `agy` CLI output, a copied browser URL, or a bare `antigravity.google.com/...` host).
 * Rejects `rc1...` / `rcr1...` device codes and non-HTTP schemes (`javascript:`, `file:`, etc.).
 */
internal fun extractAgentUrl(rawText: String): String? {
    val trimmed = rawText.trim()
    if (trimmed.isEmpty()) return null
    val lower = trimmed.lowercase(Locale.ROOT)
    if (lower.startsWith("rc1") || lower.startsWith("rcr1")) return null

    val candidate = URL_TOKEN_REGEX.find(trimmed)?.value
        ?.trimEnd('.', ',', ';', ')', ']', '>', '。', '，', '；')
        ?: if (!trimmed.contains(' ') && !trimmed.contains('\n') && BARE_HOST_REGEX.matches(trimmed)) {
            "https://$trimmed"
        } else {
            return null
        }

    val uri = try {
        URI(candidate)
    } catch (_: Exception) {
        return null
    }
    val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return null
    if (scheme != "https" && scheme != "http") return null
    val host = uri.host?.takeIf { it.isNotBlank() } ?: return null
    if (uri.rawUserInfo != null) return null
    if (uri.port != -1 && (uri.port <= 0 || uri.port > 65535)) return null

    // Normalize bare root dashboard URL without trailing slash noise.
    val isRootPath = uri.rawPath.isNullOrEmpty() || uri.rawPath == "/"
    return if (isRootPath && uri.rawQuery.isNullOrEmpty() && uri.rawFragment.isNullOrEmpty() && uri.port == -1) {
        "$scheme://${host.lowercase(Locale.ROOT)}"
    } else {
        candidate
    }
}

internal fun inferAgentKind(url: String): String {
    val host = runCatching { URI(url).host?.lowercase(Locale.ROOT).orEmpty() }.getOrDefault("")
    return if (
        host == "antigravity.google.com" ||
        host == "antigravity.google" ||
        host.endsWith(".antigravity.google.com") ||
        host.endsWith(".antigravity.google")
    ) {
        AGENT_KIND_ANTIGRAVITY
    } else {
        AGENT_KIND_WEB
    }
}

internal fun inferAgentName(url: String, rawContext: String = ""): String {
    val kind = inferAgentKind(url)
    val cliHost = HOSTNAME_LINE_REGEX.find(rawContext)?.groupValues?.getOrNull(1)?.trim().orEmpty()
    val uri = runCatching { URI(url) }.getOrNull()
    val path = uri?.path?.trim('/').orEmpty()

    if (kind == AGENT_KIND_ANTIGRAVITY) {
        if (cliHost.isNotEmpty()) {
            return cliHost
        }
        if (path.startsWith("r/")) {
            val instance = path.removePrefix("r/").substringBefore('/').trim()
            if (instance.isNotEmpty()) {
                val shortTag = if (instance.length > 14) instance.take(12) + "…" else instance
                return "Antigravity · $shortTag"
            }
        }
        return "Antigravity"
    }

    val host = uri?.host?.removePrefix("www.").orEmpty()
    val portSuffix = if (uri != null && uri.port > 0) ":${uri.port}" else ""
    return (host + portSuffix).ifEmpty { "Agent" }
}

internal fun formatAgentSubtitle(url: String, isEn: Boolean): String {
    val uri = runCatching { URI(url) }.getOrNull() ?: return url
    val host = uri.host?.lowercase(Locale.ROOT).orEmpty()
    val port = if (uri.port > 0) ":${uri.port}" else ""
    val path = uri.path?.trim('/').orEmpty()

    if (inferAgentKind(url) == AGENT_KIND_ANTIGRAVITY) {
        if (path.isEmpty()) {
            return if (isEn) "Google Account" else "Google 账号直连"
        }
        if (path.startsWith("r/")) {
            val seg = path.removePrefix("r/").substringBefore('/')
            val shortSeg = if (seg.length > 12) seg.take(10) + "…" else seg
            return if (isEn) "Antigravity · $shortSeg" else "Antigravity 实例 · $shortSeg"
        }
        return "Antigravity"
    }

    val base = "$host$port"
    if (path.isEmpty()) return base
    val compactPath = if (path.length > 22) path.take(20) + "…" else path
    return "$base/$compactPath"
}

internal fun serializeAgentTools(items: List<AgentToolItem>): String =
    items.joinToString("\n") { item ->
        val cleanId = item.id.replace(Regex("[\\t\\r\\n]"), "").trim()
        val cleanName = item.name.replace(Regex("[\\t\\r\\n]"), " ").trim()
        val cleanUrl = item.url.replace(Regex("[\\t\\r\\n]"), "").trim()
        "$cleanId\t$cleanName\t$cleanUrl"
    }

internal fun deserializeAgentTools(raw: String): List<AgentToolItem> {
    if (raw.isBlank()) return emptyList()
    val out = ArrayList<AgentToolItem>()
    for (line in raw.lineSequence()) {
        val trimmed = line.trim()
        if (trimmed.isEmpty()) continue
        val parts = trimmed.split('\t')
        if (parts.size < 3) continue
        val url = extractAgentUrl(parts[2]) ?: continue
        val id = parts[0].trim().ifEmpty { UUID.randomUUID().toString() }
        val name = parts[1].trim().ifEmpty { inferAgentName(url) }
        if (out.none { it.url.equals(url, ignoreCase = true) }) {
            out.add(
                AgentToolItem(
                    id = id,
                    name = name,
                    url = url,
                    kind = inferAgentKind(url),
                ),
            )
        }
    }
    return out
}

internal fun upsertAgentToolList(
    current: List<AgentToolItem>,
    rawInput: String,
    customName: String = "",
    editingId: String? = null,
): Pair<List<AgentToolItem>, AgentToolItem>? {
    val normalizedUrl = extractAgentUrl(rawInput) ?: return null
    val cleanedCustomName = customName.replace(Regex("[\\r\\n\\t]"), " ").trim().take(48)

    if (editingId != null) {
        val existing = current.firstOrNull { it.id == editingId }
        val resolvedName = cleanedCustomName.ifEmpty {
            existing?.name?.takeIf { it.isNotBlank() && existing.url == normalizedUrl }
                ?: inferAgentName(normalizedUrl, rawInput)
        }
        val updated = AgentToolItem(
            id = editingId,
            name = resolvedName,
            url = normalizedUrl,
            kind = inferAgentKind(normalizedUrl),
        )
        val next = current
            .map { if (it.id == editingId) updated else it }
            .distinctBy { it.url }
        val finalList = if (next.any { it.id == editingId }) next else listOf(updated) + next
        return finalList to updated
    }

    val duplicate = current.firstOrNull { it.url.equals(normalizedUrl, ignoreCase = true) }
    if (duplicate != null) {
        val resolvedName = cleanedCustomName.ifEmpty { duplicate.name }
        val updated = duplicate.copy(
            name = resolvedName,
            url = normalizedUrl,
            kind = inferAgentKind(normalizedUrl),
        )
        val next = current.map { if (it.id == duplicate.id) updated else it }
        return next to updated
    }

    val created = AgentToolItem(
        id = UUID.randomUUID().toString(),
        name = cleanedCustomName.ifEmpty { inferAgentName(normalizedUrl, rawInput) },
        url = normalizedUrl,
        kind = inferAgentKind(normalizedUrl),
    )
    return (current + created) to created
}

object AgentToolsStore {
    private const val PREFS_NAME = "rc_agent_tools"
    private const val KEY_SEEDED = "seeded_v1"
    private const val KEY_ITEMS = "items_json"

    private val lock = Any()
    @Volatile
    private var loaded = false
    private val _items = MutableStateFlow<List<AgentToolItem>>(defaultSeedItems())
    val items: StateFlow<List<AgentToolItem>> = _items.asStateFlow()

    internal fun defaultSeedItems(): List<AgentToolItem> = listOf(
        AgentToolItem(
            id = "agy-account-default",
            name = "Antigravity",
            url = AGY_DASHBOARD_URL,
            kind = AGENT_KIND_ANTIGRAVITY,
        ),
    )

    fun ensureLoaded(context: Context) {
        if (loaded) return
        synchronized(lock) {
            if (loaded) return
            val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val seeded = prefs.getBoolean(KEY_SEEDED, false)
            if (!seeded) {
                val initial = defaultSeedItems()
                prefs.edit()
                    .putBoolean(KEY_SEEDED, true)
                    .putString(KEY_ITEMS, serializeAgentTools(initial))
                    .apply()
                _items.value = initial
            } else {
                val raw = prefs.getString(KEY_ITEMS, "").orEmpty()
                _items.value = deserializeAgentTools(raw)
            }
            loaded = true
        }
    }

    fun saveOrImport(
        context: Context,
        rawInput: String,
        customName: String = "",
        editingId: String? = null,
    ): AgentToolItem? {
        ensureLoaded(context)
        synchronized(lock) {
            val (next, saved) = upsertAgentToolList(
                current = _items.value,
                rawInput = rawInput,
                customName = customName,
                editingId = editingId,
            ) ?: return null
            persistLocked(context, next)
            return saved
        }
    }

    fun remove(context: Context, id: String) {
        ensureLoaded(context)
        synchronized(lock) {
            val next = _items.value.filterNot { it.id == id }
            persistLocked(context, next)
        }
    }

    private fun persistLocked(context: Context, next: List<AgentToolItem>) {
        _items.value = next
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putBoolean(KEY_SEEDED, true)
            .putString(KEY_ITEMS, serializeAgentTools(next))
            .apply()
    }

    /**
     * Fallback helper that opens [url] in the user's external system browser (`ACTION_VIEW`)
     * when explicitly requested from the `↗` action inside `AgentWebScreen` or for file downloads.
     */
    fun launchExternal(context: Context, url: String): Boolean {
        val safeUrl = extractAgentUrl(url) ?: return false
        val uri = Uri.parse(safeUrl)
        return runCatching {
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                if (context !is android.app.Activity) {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }
}
