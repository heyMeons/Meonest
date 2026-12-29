package com.meon.watch

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import com.meon.watch.model.WatchBridgeStatus
import com.meon.watch.model.WatchQuotaPayload
import com.meon.watch.state.WatchQuotaRepository
import com.meon.watch.ui.WatchQuotaScreen
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private var statusState by mutableStateOf(WatchBridgeStatus())
    private var payloadState by mutableStateOf<WatchQuotaPayload?>(null)
    private var errorState by mutableStateOf<String?>(null)
    private var showSyncIndicatorState by mutableStateOf(false)
    private var activeSyncJob: Job? = null
    private var pendingBootPairCode: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // 0ms instant disk-cache hydration so wrist-raise renders immediately without white/loading flash
        val (initialStatus, initialPayload) = WatchQuotaRepository.initAndReadCache(this)
        statusState = initialStatus
        payloadState = initialPayload

        pendingBootPairCode = consumeBootstrapPairCode(intent, alreadyPaired = initialStatus.paired)

        setContent {
            WatchQuotaScreen(
                status = statusState,
                payload = payloadState,
                showSyncIndicator = showSyncIndicatorState,
                errorMessage = errorState,
                onRefresh = { triggerSync(userInitiated = true) },
                onPairCode = { code -> pairWithCode(code) },
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val bootPairCode = consumeBootstrapPairCode(intent, alreadyPaired = statusState.paired)
        if (bootPairCode != null) {
            pairWithCode(bootPairCode)
        }
    }

    private fun consumeBootstrapPairCode(intent: Intent?, alreadyPaired: Boolean): String? {
        if (alreadyPaired || intent == null) return null
        val raw = intent.getStringExtra("pair_code")?.trim() ?: return null
        intent.removeExtra("pair_code")
        return raw.takeIf { it.startsWith("rc1") }
    }

    override fun onStart() {
        super.onStart()
        val (latestStatus, cachedPayload) = WatchQuotaRepository.readLocalSnapshot(this)
        statusState = latestStatus
        if (payloadState == null && cachedPayload != null) {
            payloadState = cachedPayload
        }

        val bootCode = pendingBootPairCode
        if (bootCode != null) {
            pendingBootPairCode = null
            pairWithCode(bootCode)
        } else if (latestStatus.paired) {
            // Pull strictly ONCE when opening the app into the foreground (no background/timer polling).
            triggerSync(userInitiated = false)
        }
    }

    private fun triggerSync(userInitiated: Boolean) {
        if (activeSyncJob?.isActive == true) {
            if (userInitiated) {
                showSyncIndicatorState = true
            }
            return
        }

        activeSyncJob = lifecycleScope.launch {
            errorState = null
            var indicatorShownAt = 0L
            val delayIndicatorJob = if (userInitiated) {
                indicatorShownAt = System.currentTimeMillis()
                showSyncIndicatorState = true
                null
            } else {
                // 300ms / 400ms anti-flicker loading delay on open (`meon-ui-ux` motion-and-states rule)
                launch {
                    delay(300L)
                    indicatorShownAt = System.currentTimeMillis()
                    showSyncIndicatorState = true
                }
            }

            // Always pass forceRefresh = true so both app-open and button-tap fetch live Mac quota.
            val result = WatchQuotaRepository.fetchLatest(this@MainActivity, forceRefresh = true)
            delayIndicatorJob?.cancel()

            if (indicatorShownAt > 0L) {
                val elapsed = System.currentTimeMillis() - indicatorShownAt
                if (elapsed < 400L) {
                    delay(400L - elapsed)
                }
            }
            showSyncIndicatorState = false

            statusState = result.status
            if (result.payload != null) {
                payloadState = result.payload
            }
            errorState = if (result.ok) null else result.error
        }
    }

    private fun pairWithCode(code: String) {
        activeSyncJob?.cancel()
        activeSyncJob = lifecycleScope.launch {
            errorState = null
            showSyncIndicatorState = true
            val res = WatchQuotaRepository.pairWithCode(this@MainActivity, code)
            res.fold(
                onSuccess = { newStatus ->
                    statusState = newStatus
                    showSyncIndicatorState = false
                    activeSyncJob = null
                    triggerSync(userInitiated = true)
                },
                onFailure = { err ->
                    showSyncIndicatorState = false
                    errorState = err.message ?: "配对失败"
                },
            )
        }
    }
}
