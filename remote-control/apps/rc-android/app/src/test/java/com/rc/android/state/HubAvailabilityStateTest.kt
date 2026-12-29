package com.rc.android.state

import com.rc.android.model.DeviceItem
import com.rc.android.model.LiveStats
import com.rc.android.model.RcUiState
import com.rc.android.model.SessionPhase
import com.rc.android.ui.EnRcStrings
import com.rc.android.ui.ZhRcStrings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HubAvailabilityStateTest {
    private fun macDevice(
        status: String = "online",
        path: String = if (status == "online") "direct" else "none",
        rttMs: Int = if (status == "online") 6 else 0,
        onLan: Boolean = true,
        remembered: Boolean = true,
        canWake: Boolean = true,
        waking: Boolean = false,
        form: String = "laptop",
        error: String = "",
    ): DeviceItem = DeviceItem(
        id = "mac-1",
        shortId = "mac1",
        name = "MacBook Pro",
        form = form,
        status = status,
        rttMs = rttMs,
        path = path,
        onLan = onLan,
        remembered = remembered,
        error = error,
        canWake = canWake,
        waking = waking,
    )

    @Test
    fun sessionLiveCoversConnectedAndPausedDifferences() {
        val dev = macDevice(status = "online", path = "direct", rttMs = 6, onLan = true)
        val health = MacHubTelemetryParser.evaluateLinkHealth(dev, LiveStats(), isEn = false)

        val connected = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Connected,
            sessionMessage = "ignored while connected",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.SessionLive, connected.mode)
        assertEquals(ZhRcStrings.hubContinueFullscreen, connected.primaryLabel)
        assertEquals(HubHeroActionKind.EnterFullscreen, connected.primaryAction)
        assertTrue(connected.primaryEnabled)
        assertTrue(connected.isHostOnline)
        assertFalse(connected.dotBreathing)
        assertNull(connected.hintText)
        assertEquals(2, connected.badges.size)
        assertEquals(ZhRcStrings.hubSessionLiveBadge, connected.badges[1].text)

        val paused = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Paused,
            sessionMessage = "网络波动，等待直连恢复",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.SessionLive, paused.mode)
        assertTrue(paused.dotBreathing)
        assertEquals(HubHeroTone.Warning, paused.dotTone)
        assertEquals(ZhRcStrings.hubWaitingDirect, paused.badges[1].text)
        assertEquals("网络波动，等待直连恢复", paused.hintText)
    }

    @Test
    fun onlineReadyDifferentiatesIdleDisconnectedAndError() {
        val dev = macDevice(status = "online", path = "direct", rttMs = 8, onLan = true)
        val health = MacHubTelemetryParser.evaluateLinkHealth(dev, LiveStats(), isEn = false)

        val idle = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "stale idle msg",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OnlineReady, idle.mode)
        assertEquals(ZhRcStrings.hubEnterFullscreen, idle.primaryLabel)
        assertNull(idle.hintText)
        assertEquals(1, idle.badges.size)

        val disconnected = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Disconnected,
            sessionMessage = "手机在后台超过 3 分钟，已断开连接",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OnlineReady, disconnected.mode)
        assertEquals(ZhRcStrings.hubReconnect, disconnected.primaryLabel)
        assertEquals("手机在后台超过 3 分钟，已断开连接", disconnected.hintText)
        assertEquals(HubHeroTone.Neutral, disconnected.hintTone)
        assertTrue(disconnected.badges.any { it.text == ZhRcStrings.hubBadgeDisconnected })

        val error = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Error,
            sessionMessage = "连接被重置",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OnlineReady, error.mode)
        assertEquals(ZhRcStrings.hubReconnect, error.primaryLabel)
        assertEquals("连接被重置", error.hintText)
        assertEquals(HubHeroTone.Danger, error.hintTone)
    }

    @Test
    fun sessionConnectingShowsProgressAndCancelAction() {
        val dev = macDevice(status = "online")
        val health = MacHubTelemetryParser.evaluateLinkHealth(dev, LiveStats(), isEn = false)

        val connecting = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.Connecting,
            sessionMessage = "正在连接 MacBook Pro…",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.SessionConnecting, connecting.mode)
        assertFalse(connecting.primaryEnabled)
        assertTrue(connecting.primaryShowsProgress)
        assertEquals(HubHeroSecondaryKind.CancelConnect, connecting.secondaryAction)
        assertEquals(ZhRcStrings.hubConnecting, connecting.title)

        val consent = resolveHubHeroState(
            device = dev,
            deviceMissing = false,
            sessionPhase = SessionPhase.WaitingConsent,
            sessionMessage = "",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = EnRcStrings,
        )
        assertEquals(HubHeroMode.SessionConnecting, consent.mode)
        assertEquals(EnRcStrings.hubWaitingConsent, consent.title)
        assertEquals(HubHeroSecondaryKind.CancelConnect, consent.secondaryAction)
    }

    @Test
    fun wakingTakesPriorityAcrossOfflineUnreachableAndCheckingStatuses() {
        for (status in listOf("offline", "unreachable", "checking")) {
            val dev = macDevice(status = status, waking = true, canWake = true)
            val health = MacHubTelemetryParser.evaluateLinkHealth(dev, LiveStats(), isEn = false)
            val hero = resolveHubHeroState(
                device = dev,
                deviceMissing = false,
                sessionPhase = SessionPhase.Disconnected,
                sessionMessage = "old disconnect reason",
                linkHealth = health,
                checkingElapsedMs = 5_000L,
                wakeTimedOut = true,
                strings = ZhRcStrings,
            )
            assertEquals("status=$status should resolve to Waking", HubHeroMode.Waking, hero.mode)
            assertEquals(ZhRcStrings.hubStatusWaking, hero.title)
            assertEquals(ZhRcStrings.hubWakingBtn, hero.primaryLabel)
            assertFalse(hero.primaryEnabled)
            assertTrue(hero.primaryShowsProgress)
            assertTrue(hero.dotBreathing)
            assertNull(hero.hintText)
            assertFalse(hero.isHostOnline)
        }
    }

    @Test
    fun checkingLinkRespectsThreeSecondWakeGate() {
        val wakeable = macDevice(status = "checking", waking = false, canWake = true)
        val health = MacHubTelemetryParser.evaluateLinkHealth(wakeable, LiveStats(), isEn = false)

        val beforeGate = resolveHubHeroState(
            device = wakeable,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = health,
            checkingElapsedMs = HUB_CHECKING_WAKE_GATE_MS - 1L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.CheckingLink, beforeGate.mode)
        assertFalse(beforeGate.primaryEnabled)
        assertTrue(beforeGate.primaryShowsProgress)
        assertEquals(HubHeroSecondaryKind.None, beforeGate.secondaryAction)

        val afterGate = resolveHubHeroState(
            device = wakeable,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = health,
            checkingElapsedMs = HUB_CHECKING_WAKE_GATE_MS,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineWakeable, afterGate.mode)
        assertEquals(ZhRcStrings.hubWakeBtn, afterGate.primaryLabel)
        assertEquals(HubHeroActionKind.Wake, afterGate.primaryAction)
        assertEquals(HubHeroSecondaryKind.RetryIcon, afterGate.secondaryAction)
        assertTrue(afterGate.canWakeNow)

        // When cannot wake, checking >= 3s stays CheckingLink without exposing a fake wake button.
        val nonWakeable = macDevice(status = "checking", waking = false, canWake = false)
        val stillChecking = resolveHubHeroState(
            device = nonWakeable,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = health,
            checkingElapsedMs = HUB_CHECKING_WAKE_GATE_MS + 1_000L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.CheckingLink, stillChecking.mode)
        assertFalse(stillChecking.canWakeNow)
    }

    @Test
    fun offlineWakeableHandlesTimeoutHintPriorityAndUnreachableTone() {
        val offline = macDevice(status = "offline", canWake = true, waking = false)
        val health = MacHubTelemetryParser.evaluateLinkHealth(offline, LiveStats(), isEn = false)

        val normal = resolveHubHeroState(
            device = offline,
            deviceMissing = false,
            sessionPhase = SessionPhase.Disconnected,
            sessionMessage = "手机在后台超过 3 分钟，已断开连接",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineWakeable, normal.mode)
        assertEquals(ZhRcStrings.hubStatusOffline, normal.title)
        assertEquals(ZhRcStrings.hubWakeBtn, normal.primaryLabel)
        assertEquals("手机在后台超过 3 分钟，已断开连接", normal.hintText)
        assertEquals(HubHeroSecondaryKind.RetryIcon, normal.secondaryAction)
        assertTrue(normal.canWakeNow)

        val timedOut = resolveHubHeroState(
            device = offline.copy(status = "unreachable"),
            deviceMissing = false,
            sessionPhase = SessionPhase.Disconnected,
            sessionMessage = "旧的断开原因",
            linkHealth = health,
            checkingElapsedMs = 0L,
            wakeTimedOut = true,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineWakeable, timedOut.mode)
        assertEquals(HubHeroTone.Danger, timedOut.dotTone)
        assertEquals(ZhRcStrings.hubStatusUnreachable, timedOut.title)
        assertEquals(ZhRcStrings.hubWakeTimedOutHint, timedOut.hintText)
        assertEquals(ZhRcStrings.hubWakeRetryBtn, timedOut.primaryLabel)
        assertEquals(HubHeroActionKind.Wake, timedOut.primaryAction)
    }

    @Test
    fun offlineNoWakeMapsAllDegradationReasonsWithoutFakeWakeButton() {
        val unremembered = macDevice(status = "offline", remembered = false, canWake = false)
        val unremHero = resolveHubHeroState(
            device = unremembered,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = MacHubTelemetryParser.evaluateLinkHealth(unremembered, LiveStats(), isEn = false),
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineNoWake, unremHero.mode)
        assertEquals(ZhRcStrings.hubNoWakeUnrememberedHint, unremHero.hintText)
        assertEquals(ZhRcStrings.hubRetryConnBtn, unremHero.primaryLabel)
        assertEquals(HubHeroActionKind.Retry, unremHero.primaryAction)
        assertFalse(unremHero.canWakeNow)

        val noMac = macDevice(status = "unreachable", remembered = true, canWake = false)
        val noMacHero = resolveHubHeroState(
            device = noMac,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = MacHubTelemetryParser.evaluateLinkHealth(noMac, LiveStats(), isEn = false),
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineNoWake, noMacHero.mode)
        assertEquals(ZhRcStrings.hubNoWakeNoMacHint, noMacHero.hintText)
        assertEquals(HubHeroTone.Danger, noMacHero.dotTone)

        // Refused ALWAYS enters OfflineNoWake even when canWake == true.
        val refused = macDevice(status = "refused", remembered = true, canWake = true, error = "已被对方取消信任")
        val refusedHero = resolveHubHeroState(
            device = refused,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = MacHubTelemetryParser.evaluateLinkHealth(refused, LiveStats(), isEn = false),
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineNoWake, refusedHero.mode)
        assertEquals(ZhRcStrings.hubStatusRefused, refusedHero.title)
        assertEquals("已被对方取消信任", refusedHero.hintText)
        assertEquals(HubHeroActionKind.Retry, refusedHero.primaryAction)
        assertFalse(refusedHero.canWakeNow)

        // Non-computer (phone/tablet) never offers wake button.
        val phone = macDevice(status = "offline", form = "phone", canWake = true)
        val phoneHero = resolveHubHeroState(
            device = phone,
            deviceMissing = false,
            sessionPhase = SessionPhase.Idle,
            sessionMessage = "",
            linkHealth = MacHubTelemetryParser.evaluateLinkHealth(phone, LiveStats(), isEn = false),
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.OfflineNoWake, phoneHero.mode)
        assertFalse(phoneHero.canWakeNow)
    }

    @Test
    fun deviceRemovedOverridesStaleOnlineAndConnectedSnapshot() {
        val staleOnline = macDevice(status = "online", path = "direct", rttMs = 4)
        val hero = resolveHubHeroState(
            device = staleOnline,
            deviceMissing = true,
            sessionPhase = SessionPhase.Connected,
            sessionMessage = "",
            linkHealth = MacHubTelemetryParser.evaluateLinkHealth(staleOnline, LiveStats(), isEn = false),
            checkingElapsedMs = 0L,
            wakeTimedOut = false,
            strings = ZhRcStrings,
        )
        assertEquals(HubHeroMode.DeviceRemoved, hero.mode)
        assertEquals(ZhRcStrings.hubStatusRemoved, hero.title)
        assertEquals(ZhRcStrings.hubDeviceRemovedHint, hero.hintText)
        assertEquals(ZhRcStrings.hubBackToDevicesBtn, hero.primaryLabel)
        assertEquals(HubHeroActionKind.BackToDevices, hero.primaryAction)
        assertFalse(hero.isHostOnline)
        assertFalse(hero.canWakeNow)
    }

    @Test
    fun remoteActionGuardBlocksAllOfflineStatesAndRemovedDevices() {
        assertFalse(isHubRemoteActionReady(null, SessionPhase.Idle, deviceMissing = false))
        for (status in listOf("offline", "unreachable", "refused", "checking")) {
            val dev = macDevice(status = status)
            assertFalse(
                "status=$status must block remote actions",
                isHubRemoteActionReady(dev, SessionPhase.Idle, deviceMissing = false),
            )
            assertFalse(
                "status=$status waking must block remote actions",
                isHubRemoteActionReady(dev.copy(waking = true), SessionPhase.Disconnected, deviceMissing = false),
            )
        }

        val online = macDevice(status = "online")
        assertTrue(isHubRemoteActionReady(online, SessionPhase.Idle, deviceMissing = false))
        assertTrue(isHubRemoteActionReady(online, SessionPhase.Disconnected, deviceMissing = false))
        assertFalse(isHubRemoteActionReady(online, SessionPhase.Connected, deviceMissing = true))

        // Active Connected session stays ready if device is not removed.
        val transientOffline = macDevice(status = "checking")
        assertTrue(isHubRemoteActionReady(transientOffline, SessionPhase.Connected, deviceMissing = false))
    }

    @Test
    fun wakeTimeoutAndOnlineRecoveryEdgesBehaveDeterministically() {
        val t0 = 100_000L
        // Fast failure (< 15s) must not falsely mark wakeTimedOut.
        assertFalse(
            shouldMarkWakeTimedOut(
                prevWaking = true,
                curWaking = false,
                curOnline = false,
                wakeRequestedAtMs = t0,
                nowMs = t0 + 800L,
            ),
        )
        assertFalse(
            shouldMarkWakeTimedOut(
                prevWaking = true,
                curWaking = false,
                curOnline = false,
                wakeRequestedAtMs = t0,
                nowMs = t0 + HUB_WAKE_TIMEOUT_MIN_ELAPSED_MS - 1L,
            ),
        )
        // Full 15s+ wake expiration while still offline triggers timeout hint.
        assertTrue(
            shouldMarkWakeTimedOut(
                prevWaking = true,
                curWaking = false,
                curOnline = false,
                wakeRequestedAtMs = t0,
                nowMs = t0 + HUB_WAKE_TIMEOUT_MIN_ELAPSED_MS,
            ),
        )
        // Host coming online while waking finishes is success, not timeout.
        assertFalse(
            shouldMarkWakeTimedOut(
                prevWaking = true,
                curWaking = false,
                curOnline = true,
                wakeRequestedAtMs = t0,
                nowMs = t0 + 18_000L,
            ),
        )
        assertFalse(
            shouldMarkWakeTimedOut(
                prevWaking = true,
                curWaking = false,
                curOnline = false,
                wakeRequestedAtMs = null,
                nowMs = t0 + 20_000L,
            ),
        )

        // Online rising edge detection.
        assertTrue(shouldRecoverHubOnOnlineTransition(prevOnline = false, curOnline = true))
        assertFalse(shouldRecoverHubOnOnlineTransition(prevOnline = true, curOnline = true))
        assertFalse(shouldRecoverHubOnOnlineTransition(prevOnline = false, curOnline = false))
        assertFalse(shouldRecoverHubOnOnlineTransition(prevOnline = true, curOnline = false))
    }

    @Test
    fun evaluateLinkHealthNeverMisreportsOfflineDevicesAsCheckingOrLan() {
        val offlineOnLan = macDevice(status = "offline", path = "none", rttMs = 0, onLan = true)
        val zhOffline = MacHubTelemetryParser.evaluateLinkHealth(offlineOnLan, LiveStats(), isEn = false)
        assertEquals(LinkHealthTier.Offline, zhOffline.tier)
        assertEquals("电脑已离线", zhOffline.routeLabel)
        assertEquals("离线", zhOffline.qualityLabel)

        val enOffline = MacHubTelemetryParser.evaluateLinkHealth(offlineOnLan, LiveStats(), isEn = true)
        assertEquals(LinkHealthTier.Offline, enOffline.tier)
        assertEquals("Offline", enOffline.qualityLabel)

        val waking = offlineOnLan.copy(waking = true)
        val zhWaking = MacHubTelemetryParser.evaluateLinkHealth(waking, LiveStats(), isEn = false)
        assertEquals(LinkHealthTier.Checking, zhWaking.tier)
        assertEquals("唤醒中", zhWaking.qualityLabel)

        val refused = offlineOnLan.copy(status = "refused")
        val enRefused = MacHubTelemetryParser.evaluateLinkHealth(refused, LiveStats(), isEn = true)
        assertEquals(LinkHealthTier.Offline, enRefused.tier)
        assertEquals("Refused", enRefused.qualityLabel)
    }

    @Test
    fun withoutSessionClearsHubAvailabilityFlags() {
        val dirty = RcUiState(
            activeDeviceMissing = true,
            hubWakeTimedOutPeer = "mac-1",
        )
        val cleaned = dirty.withoutSession()
        assertFalse(cleaned.activeDeviceMissing)
        assertNull(cleaned.hubWakeTimedOutPeer)
    }

    @Test
    fun bilingualHubAndSafetyStringsAreNonBlankAndExclamationFree() {
        for (s in listOf(ZhRcStrings, EnRcStrings)) {
            val entries = listOf(
                s.hubStatusOffline,
                s.hubStatusUnreachable,
                s.hubStatusRefused,
                s.hubStatusWaking,
                s.hubStatusChecking,
                s.hubStatusRemoved,
                s.hubBadgeOffline,
                s.hubBadgeUnreachable,
                s.hubBadgeRefused,
                s.hubBadgeWaking,
                s.hubBadgeChecking,
                s.hubBadgeRemoved,
                s.hubBadgeDisconnected,
                s.hubBadgeConnecting,
                s.hubWakeBtn,
                s.hubWakeRetryBtn,
                s.hubWakingBtn,
                s.hubRetryConnBtn,
                s.hubBackToDevicesBtn,
                s.hubCancelConnectBtn,
                s.hubWakeTimedOutHint,
                s.hubNoWakeUnrememberedHint,
                s.hubNoWakeNoMacHint,
                s.hubDeviceRemovedHint,
                s.hubAiOfflineHint,
                s.hubActionOfflineWakeToast,
                s.hubActionOfflineToast,
                s.hubBrowseNeedRememberToast,
                s.forgetConfirmTitle,
                s.forgetConfirmMessage("MacBook Pro"),
                s.forgetConfirmBtn,
            )
            for (text in entries) {
                assertTrue("Expected non-blank copy", text.isNotBlank())
                assertFalse("Copy must not contain exclamation mark: $text", text.contains('!') || text.contains('！'))
            }
        }
    }
}
