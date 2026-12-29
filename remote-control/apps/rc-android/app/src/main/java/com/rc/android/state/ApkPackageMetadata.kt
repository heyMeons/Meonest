package com.rc.android.state

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import java.io.File

internal data class PendingFileEntry(
    val name: String,
    val bytes: Long,
)

internal data class ParsedApkFilename(
    val appName: String,
    val versionLabel: String?,
    val isSelfApp: Boolean,
)

internal data class ExtractedApkArchiveInfo(
    val appName: String?,
    val versionLabel: String?,
    val packageName: String?,
    val versionCode: Long?,
    val iconBitmap: ImageBitmap?,
)

internal sealed interface ApkInstallPhase {
    data class Pending(
        val batch: String,
        val confirm: Boolean,
    ) : ApkInstallPhase

    data class Downloading(
        val jobId: String,
        val doneBytes: Long,
        val totalBytes: Long,
        val startedAtMs: Long,
    ) : ApkInstallPhase

    data class Ready(
        val savedFile: SavedFile,
        val packageName: String? = null,
        val versionCode: Long? = null,
    ) : ApkInstallPhase

    data class Failed(
        val reason: String,
        val retryBatch: String? = null,
        val retryConfirm: Boolean = false,
    ) : ApkInstallPhase
}

internal data class ApkInstallSession(
    val peer: String,
    val fileName: String,
    val totalBytes: Long,
    val appName: String,
    val versionLabel: String?,
    val isSelfApp: Boolean,
    val isApkPackage: Boolean = true,
    val fileCount: Int = 1,
    val iconBitmap: ImageBitmap? = null,
    val phase: ApkInstallPhase,
    val minimized: Boolean = false,
) {
    val progressFraction: Float
        get() = when (val p = phase) {
            is ApkInstallPhase.Pending -> 0f
            is ApkInstallPhase.Downloading -> {
                val denom = p.totalBytes.takeIf { it > 0L } ?: totalBytes.takeIf { it > 0L } ?: 0L
                if (denom <= 0L) 0f else (p.doneBytes.toFloat() / denom.toFloat()).coerceIn(0f, 1f)
            }
            is ApkInstallPhase.Ready -> 1f
            is ApkInstallPhase.Failed -> 0f
        }

    val downloadedBytes: Long
        get() = when (val p = phase) {
            is ApkInstallPhase.Pending -> 0L
            is ApkInstallPhase.Downloading -> p.doneBytes.coerceAtLeast(0L)
            is ApkInstallPhase.Ready -> totalBytes
            is ApkInstallPhase.Failed -> 0L
        }

    val effectiveTotalBytes: Long
        get() = when (val p = phase) {
            is ApkInstallPhase.Downloading -> p.totalBytes.takeIf { it > 0L } ?: totalBytes
            else -> totalBytes
        }
}

private val DUPLICATE_SUFFIX_REGEX = Regex("""\s*\(\d+\)$""")
private val VERSION_TOKEN_REGEX = Regex("""^[vV]?(\d+(?:\.\d+)+(?:-?[0-9A-Za-z.]+)?)$""")
private val EMBEDDED_VERSION_REGEX = Regex("""(?:^|[-_\s])[vV]?(\d+\.\d+(?:\.\d+)*(?:-[0-9A-Za-z.]+)?)(?=$|[-_\s])""")
private val BUILD_NOISE_TOKENS = setOf(
    "arm64",
    "v8a",
    "arm64-v8a",
    "armeabi",
    "v7a",
    "armeabi-v7a",
    "x86",
    "x86_64",
    "universal",
    "release",
    "signed",
    "unsigned",
    "aligned",
    "official",
    "prod",
    "android",
    "apk",
)

private val SELF_APP_ALIASES = setOf(
    "remote-control",
    "remotecontrol",
    "remote_control",
    "rc-android",
    "rc_android",
    "meonow",
)

/**
 * Extracts a clean display name, optional normalized version tag (`v1.3.16`), and whether the
 * incoming package targets Remote Control itself, purely from the incoming `.apk` file name.
 */
internal fun parseApkFilename(rawName: String): ParsedApkFilename {
    val baseFile = rawName.trim().substringAfterLast('/').substringAfterLast('\\')
    val withoutExt = if (baseFile.endsWith(".apk", ignoreCase = true)) {
        baseFile.dropLast(4)
    } else {
        baseFile
    }
    val stem = withoutExt.replace(DUPLICATE_SUFFIX_REGEX, "").trim()
    if (stem.isEmpty()) {
        return ParsedApkFilename(appName = "APK", versionLabel = null, isSelfApp = false)
    }

    val versionMatch = EMBEDDED_VERSION_REGEX.find(stem)
    val rawVersion = versionMatch?.groupValues?.getOrNull(1)?.let { cleanVersionSuffixNoise(it) }
    val normalizedVersion = rawVersion?.takeIf { it.isNotEmpty() }?.let { "v$it" }

    val namePart = if (versionMatch != null) {
        stem.substring(0, versionMatch.range.first).trim('-', '_', ' ', '.')
    } else {
        stripTrailingNoiseTokens(stem)
    }.ifEmpty { stem }

    val compactKey = namePart.lowercase().replace(" ", "-")
    val isSelf = compactKey in SELF_APP_ALIASES ||
        stem.lowercase().let {
            it == "remote-control" || it.startsWith("remote-control-") ||
                it.startsWith("remotecontrol") || it == "meonow" || it.startsWith("meonow-")
        }

    val displayName = when {
        isSelf -> "Meonow"
        else -> prettifyPackageStem(namePart)
    }

    return ParsedApkFilename(
        appName = displayName,
        versionLabel = normalizedVersion,
        isSelfApp = isSelf,
    )
}

private fun cleanVersionSuffixNoise(version: String): String {
    val parts = version.split('-')
    if (parts.size <= 1) return version
    val kept = mutableListOf(parts.first())
    for (i in 1 until parts.size) {
        val tok = parts[i]
        if (tok.lowercase() in BUILD_NOISE_TOKENS) break
        // Stop at two-part ABI tokens like arm64-v8a / armeabi-v7a
        if (i + 1 < parts.size && "${tok.lowercase()}-${parts[i + 1].lowercase()}" in BUILD_NOISE_TOKENS) break
        kept += tok
    }
    return kept.joinToString("-")
}

private fun stripTrailingNoiseTokens(stem: String): String {
    val tokens = stem.split('-', '_').filter { it.isNotBlank() }.toMutableList()
    while (tokens.size > 1) {
        val last = tokens.last().lowercase()
        val lastTwo = if (tokens.size >= 2) "${tokens[tokens.size - 2].lowercase()}-$last" else ""
        when {
            lastTwo in BUILD_NOISE_TOKENS && tokens.size > 2 -> {
                tokens.removeAt(tokens.lastIndex)
                tokens.removeAt(tokens.lastIndex)
            }
            last in BUILD_NOISE_TOKENS -> tokens.removeAt(tokens.lastIndex)
            VERSION_TOKEN_REGEX.matches(last) -> tokens.removeAt(tokens.lastIndex)
            else -> break
        }
    }
    return tokens.joinToString("-")
}

private fun prettifyPackageStem(raw: String): String {
    val trimmed = raw.trim('-', '_', ' ', '.')
    if (trimmed.isEmpty()) return "APK"
    // Preserve CJK or already-cased titles; lightly space pure lowercase kebab/snake identifiers.
    val hasUpperOrCjk = trimmed.any { it.isUpperCase() || Character.UnicodeScript.of(it.code) == Character.UnicodeScript.HAN }
    if (hasUpperOrCjk) {
        return trimmed.replace('_', ' ').trim()
    }
    return trimmed
        .split('-', '_')
        .filter { it.isNotBlank() }
        .joinToString(" ") { part ->
            part.replaceFirstChar { ch -> if (ch.isLowerCase()) ch.titlecase() else ch.toString() }
        }
        .ifEmpty { trimmed }
}

internal fun normalizeVersionLabel(versionName: String?): String? {
    val v = versionName?.trim()?.removePrefix("v")?.removePrefix("V")?.trim()
    return if (v.isNullOrEmpty()) null else "v$v"
}

internal fun loadSelfAppIconBitmap(context: Context, sizePx: Int = 192): ImageBitmap? = runCatching {
    val pm = context.packageManager
    val drawable = context.applicationInfo.loadIcon(pm)
    drawableToImageBitmap(drawable, sizePx)
}.getOrNull()

internal fun extractArchiveApkInfo(context: Context, apkFile: File, iconSizePx: Int = 192): ExtractedApkArchiveInfo? = runCatching {
    if (!apkFile.isFile) return null
    val pm = context.packageManager
    val archivePath = apkFile.absolutePath
    val pkgInfo: PackageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        pm.getPackageArchiveInfo(archivePath, PackageManager.PackageInfoFlags.of(0))
    } else {
        @Suppress("DEPRECATION")
        pm.getPackageArchiveInfo(archivePath, 0)
    } ?: return null

    val appInfo = pkgInfo.applicationInfo
    var label: String? = null
    var icon: ImageBitmap? = null
    if (appInfo != null) {
        appInfo.sourceDir = archivePath
        appInfo.publicSourceDir = archivePath
        label = runCatching { appInfo.loadLabel(pm)?.toString()?.trim() }
            .getOrNull()
            ?.takeIf { it.isNotEmpty() && it != pkgInfo.packageName }
            ?: runCatching { appInfo.loadLabel(pm)?.toString()?.trim() }
                .getOrNull()
                ?.takeIf { it.isNotEmpty() }
        icon = runCatching { appInfo.loadIcon(pm) }
            .getOrNull()
            ?.let { drawableToImageBitmap(it, iconSizePx) }
    }

    ExtractedApkArchiveInfo(
        appName = label,
        versionLabel = normalizeVersionLabel(pkgInfo.versionName),
        packageName = pkgInfo.packageName?.takeIf { it.isNotBlank() },
        versionCode = pkgInfo.longVersionCode,
        iconBitmap = icon,
    )
}.getOrNull()

internal fun isApkAlreadyInstalled(context: Context, packageName: String?, minVersionCode: Long?): Boolean {
    if (packageName.isNullOrBlank() || minVersionCode == null) return false
    // Self-package replacements restart the process; only auto-clear third-party packages after install.
    if (packageName == context.packageName) return false
    return runCatching {
        val pm = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(packageName, 0)
        }
        info.longVersionCode >= minVersionCode
    }.getOrDefault(false)
}

private fun drawableToImageBitmap(drawable: Drawable, targetPx: Int): ImageBitmap {
    if (drawable is BitmapDrawable && drawable.bitmap != null && !drawable.bitmap.isRecycled) {
        val src = drawable.bitmap
        if (src.width >= targetPx / 2 && src.height >= targetPx / 2) {
            return src.copy(Bitmap.Config.ARGB_8888, false).asImageBitmap()
        }
    }
    val w = targetPx.coerceAtLeast(64)
    val h = targetPx.coerceAtLeast(64)
    val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    drawable.setBounds(0, 0, w, h)
    drawable.draw(canvas)
    return bitmap.asImageBitmap()
}
