package com.meon.watch.state

import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.meon.watch.bridge.RcWatchNative
import com.meon.watch.complication.MeonQuotaComplicationService
import com.meon.watch.model.WatchBridgeStatus
import com.meon.watch.model.WatchQuotaFormatters
import com.meon.watch.model.WatchQuotaPayload
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File

data class FetchResult(
    val ok: Boolean,
    val status: WatchBridgeStatus,
    val payload: WatchQuotaPayload?,
    val error: String? = null,
)

object WatchQuotaRepository {
    private val fetchMutex = Mutex()

    private fun stateDir(context: Context): File =
        File(context.filesDir, "rc-watch").apply { mkdirs() }

    private fun watchDeviceName(): String =
        Build.MODEL?.trim()?.takeIf { it.isNotEmpty() } ?: "Meonum Watch"

    fun initAndReadCache(context: Context): Pair<WatchBridgeStatus, WatchQuotaPayload?> {
        val dir = stateDir(context)
        RcWatchNative.nativeInit(context.applicationContext, dir.absolutePath, watchDeviceName())
        maybeImportBootstrapFile(dir)
        return readLocalSnapshot(context)
    }

    fun readLocalSnapshot(context: Context): Pair<WatchBridgeStatus, WatchQuotaPayload?> {
        val dir = stateDir(context)
        val raw = RcWatchNative.nativeGetStatus(dir.absolutePath)
        val obj = runCatching { JSONObject(raw) }.getOrNull() ?: return WatchBridgeStatus() to null
        val status = WatchBridgeStatus(
            watchId = obj.optString("watchId", ""),
            paired = obj.optBoolean("paired", false),
            hostId = obj.optString("hostId", "").takeIf { it.isNotBlank() && it != "null" },
            hostName = obj.optString("hostName", "").takeIf { it.isNotBlank() && it != "null" },
            relayCount = obj.optInt("relayCount", 0),
        )
        val payloadObj = obj.optJSONObject("cachedPayload")
        val payload = payloadObj?.let { runCatching { WatchQuotaFormatters.parsePayload(it) }.getOrNull() }
        return status to payload
    }

    private fun maybeImportBootstrapFile(dir: File) {
        val boot = File(dir, "bootstrap-host.json")
        if (!boot.isFile) return
        runCatching {
            val obj = JSONObject(boot.readText())
            val hostId = obj.optString("hostId", "").trim()
            val hostName = obj.optString("hostName", "Mac").trim()
            val relays = obj.optString("relays", "").trim()
            val addrs = obj.optString("addrs", "").trim()
            if (hostId.isNotEmpty()) {
                RcWatchNative.nativeConfigureHost(dir.absolutePath, hostId, hostName, relays, addrs)
            }
        }
        runCatching { boot.delete() }
    }

    private data class TransportHints(
        val proxyUrl: String,
        val bluetoothProxy: Boolean,
    )

    /**
     * Waits briefly if Wear OS is still waking its Bluetooth `SysProxy` / Wi-Fi route from Doze,
     * then reports any system HTTP companion proxy and whether Bluetooth is the sole transport.
     */
    private suspend fun awaitTransportHints(context: Context): TransportHints {
        val cm = context.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return TransportHints("", false)

        var active = cm.activeNetwork
        var tries = 0
        while (active == null && tries < 10) {
            delay(150L)
            active = cm.activeNetwork
            tries++
        }

        val caps = active?.let { runCatching { cm.getNetworkCapabilities(it) }.getOrNull() }
        val linkProps = active?.let { runCatching { cm.getLinkProperties(it) }.getOrNull() }
        val proxy = runCatching { cm.defaultProxy ?: linkProps?.httpProxy }.getOrNull()
        val proxyUrl = if (proxy != null && !proxy.host.isNullOrBlank() && proxy.port > 0) {
            "http://${proxy.host}:${proxy.port}"
        } else {
            ""
        }
        val bluetoothOnly = caps != null &&
            caps.hasTransport(NetworkCapabilities.TRANSPORT_BLUETOOTH) &&
            !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
            !caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) &&
            !caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)

        return TransportHints(proxyUrl = proxyUrl, bluetoothProxy = bluetoothOnly)
    }

    suspend fun pairWithCode(context: Context, code: String): Result<WatchBridgeStatus> =
        withContext(Dispatchers.IO) {
            fetchMutex.withLock {
                val dir = stateDir(context)
                RcWatchNative.nativeInit(context.applicationContext, dir.absolutePath, watchDeviceName())
                val hints = awaitTransportHints(context)
                val raw = RcWatchNative.nativePairWithCode(
                    dir.absolutePath,
                    code.trim(),
                    hints.proxyUrl,
                    hints.bluetoothProxy,
                )
                val obj = runCatching { JSONObject(raw) }.getOrElse {
                    return@withLock Result.failure(IllegalStateException("配对返回异常"))
                }
                if (!obj.optBoolean("ok", false)) {
                    val msg = obj.optString("error", "配对失败")
                    return@withLock Result.failure(IllegalStateException(msg))
                }
                val (status, _) = readLocalSnapshot(context)
                Result.success(status)
            }
        }

    suspend fun configureHostDirect(
        context: Context,
        hostId: String,
        hostName: String,
        relaysCsv: String,
        addrsCsv: String,
    ): Result<WatchBridgeStatus> =
        withContext(Dispatchers.IO) {
            fetchMutex.withLock {
                val dir = stateDir(context)
                RcWatchNative.nativeInit(context.applicationContext, dir.absolutePath, watchDeviceName())
                val raw = RcWatchNative.nativeConfigureHost(
                    dir.absolutePath,
                    hostId.trim(),
                    hostName.trim(),
                    relaysCsv.trim(),
                    addrsCsv.trim(),
                )
                val obj = runCatching { JSONObject(raw) }.getOrElse {
                    return@withLock Result.failure(IllegalStateException("配置返回异常"))
                }
                if (!obj.optBoolean("ok", false)) {
                    return@withLock Result.failure(IllegalStateException(obj.optString("error", "配置失败")))
                }
                val (status, _) = readLocalSnapshot(context)
                Result.success(status)
            }
        }

    suspend fun fetchLatest(context: Context, forceRefresh: Boolean): FetchResult =
        withContext(Dispatchers.IO) {
            fetchMutex.withLock {
                val dir = stateDir(context)
                RcWatchNative.nativeInit(context.applicationContext, dir.absolutePath, watchDeviceName())
                maybeImportBootstrapFile(dir)
                val (beforeStatus, cachedPayload) = readLocalSnapshot(context)
                if (!beforeStatus.paired) {
                    return@withLock FetchResult(
                        ok = false,
                        status = beforeStatus,
                        payload = cachedPayload,
                        error = "尚未绑定电脑",
                    )
                }

                val hints = awaitTransportHints(context)
                val raw = RcWatchNative.nativeFetchQuota(
                    dir.absolutePath,
                    forceRefresh,
                    hints.proxyUrl,
                    hints.bluetoothProxy,
                )
                val obj = runCatching { JSONObject(raw) }.getOrNull()
                if (obj == null || !obj.optBoolean("ok", false)) {
                    val err = obj?.optString("error", "全网同步失败") ?: "全网同步失败"
                    return@withLock FetchResult(
                        ok = false,
                        status = beforeStatus,
                        payload = cachedPayload,
                        error = err,
                    )
                }

                val payloadObj = obj.optJSONObject("payload")
                val freshPayload = payloadObj?.let {
                    runCatching { WatchQuotaFormatters.parsePayload(it) }.getOrNull()
                } ?: cachedPayload

                val updatedStatus = beforeStatus.copy(
                    hostName = obj.optString("hostName", "").takeIf { it.isNotBlank() && it != "null" }
                        ?: freshPayload?.hostName
                        ?: beforeStatus.hostName,
                    pathKind = obj.optString("pathKind", "").takeIf { it.isNotBlank() && it != "null" },
                    rttMs = obj.optLong("rttMs", 0L).takeIf { it > 0L },
                )

                notifyComplicationChanged(context)
                FetchResult(
                    ok = true,
                    status = updatedStatus,
                    payload = freshPayload,
                    error = null,
                )
            }
        }

    fun notifyComplicationChanged(context: Context) {
        runCatching {
            ComplicationDataSourceUpdateRequester.create(
                context = context.applicationContext,
                complicationDataSourceComponent = ComponentName(
                    context.applicationContext,
                    MeonQuotaComplicationService::class.java,
                ),
            ).requestUpdateAll()
        }
    }
}
