package com.rc.android.state

import com.rc.android.model.DeviceItem
import com.rc.android.model.SessionPhase
import com.rc.android.ui.RcStrings

internal const val HUB_CHECKING_WAKE_GATE_MS: Long = 3_000L
internal const val HUB_WAKE_TIMEOUT_MIN_ELAPSED_MS: Long = 15_000L

/**
 * Mutually exclusive availability / session states for the Hub hero card,
 * decoupling host reachability ([DeviceItem]) from video stream session state ([SessionPhase]).
 */
internal enum class HubHeroMode {
    SessionLive,
    OnlineReady,
    SessionConnecting,
    Waking,
    CheckingLink,
    OfflineWakeable,
    OfflineNoWake,
    DeviceRemoved,
}

internal enum class HubHeroTone {
    Positive,
    Accent,
    Warning,
    Danger,
    Neutral,
}

internal enum class HubHeroActionKind {
    EnterFullscreen,
    Wake,
    Retry,
    BackToDevices,
    None,
}

internal enum class HubHeroSecondaryKind {
    None,
    RetryIcon,
    CancelConnect,
}

internal data class HubHeroBadge(
    val text: String,
    val tone: HubHeroTone,
)

internal data class HubHeroPresentation(
    val mode: HubHeroMode,
    val title: String,
    val dotTone: HubHeroTone,
    val dotBreathing: Boolean,
    val badges: List<HubHeroBadge>,
    val hintText: String?,
    val hintTone: HubHeroTone,
    val primaryLabel: String,
    val primaryAction: HubHeroActionKind,
    val primaryEnabled: Boolean,
    val primaryShowsProgress: Boolean,
    val secondaryAction: HubHeroSecondaryKind,
    val canWakeNow: Boolean,
    val isHostOnline: Boolean,
)

private fun LinkHealthTier.toHeroTone(): HubHeroTone = when (this) {
    LinkHealthTier.Excellent -> HubHeroTone.Positive
    LinkHealthTier.Good -> HubHeroTone.Accent
    LinkHealthTier.Elevated -> HubHeroTone.Warning
    LinkHealthTier.Checking -> HubHeroTone.Neutral
    LinkHealthTier.Offline -> HubHeroTone.Neutral
}

private fun formatLinkLine(linkHealth: LinkHealthSummary): String = buildString {
    append(linkHealth.routeLabel)
    if (linkHealth.rttMs > 0) {
        append(" · ")
        append("${linkHealth.rttMs} ms")
    }
}

/**
 * Pure, zero-Android-dependency resolver mapping Hub host + session inputs into one of 8
 * explicit [HubHeroMode] presentations.
 */
internal fun resolveHubHeroState(
    device: DeviceItem,
    deviceMissing: Boolean,
    sessionPhase: SessionPhase,
    sessionMessage: String,
    linkHealth: LinkHealthSummary,
    checkingElapsedMs: Long,
    wakeTimedOut: Boolean,
    strings: RcStrings,
): HubHeroPresentation {
    val cleanSessionMsg = sessionMessage.trim().takeIf { it.isNotEmpty() }

    // 1. Highest priority: host was removed / unpaired (even if stale snapshot still claims online)
    if (deviceMissing) {
        return HubHeroPresentation(
            mode = HubHeroMode.DeviceRemoved,
            title = strings.hubStatusRemoved,
            dotTone = HubHeroTone.Danger,
            dotBreathing = false,
            badges = listOf(HubHeroBadge(strings.hubBadgeRemoved, HubHeroTone.Danger)),
            hintText = strings.hubDeviceRemovedHint,
            hintTone = HubHeroTone.Danger,
            primaryLabel = strings.hubBackToDevicesBtn,
            primaryAction = HubHeroActionKind.BackToDevices,
            primaryEnabled = true,
            primaryShowsProgress = false,
            secondaryAction = HubHeroSecondaryKind.None,
            canWakeNow = false,
            isHostOnline = false,
        )
    }

    // 2. Active connection / consent handshake in progress
    if (sessionPhase == SessionPhase.Connecting || sessionPhase == SessionPhase.WaitingConsent) {
        val label = if (sessionPhase == SessionPhase.WaitingConsent) {
            strings.hubWaitingConsent
        } else {
            strings.hubConnecting
        }
        return HubHeroPresentation(
            mode = HubHeroMode.SessionConnecting,
            title = label,
            dotTone = HubHeroTone.Warning,
            dotBreathing = true,
            badges = listOf(HubHeroBadge(strings.hubBadgeConnecting, HubHeroTone.Warning)),
            hintText = cleanSessionMsg?.takeIf { it != label },
            hintTone = HubHeroTone.Neutral,
            primaryLabel = label,
            primaryAction = HubHeroActionKind.None,
            primaryEnabled = false,
            primaryShowsProgress = true,
            secondaryAction = HubHeroSecondaryKind.CancelConnect,
            canWakeNow = false,
            isHostOnline = device.isOnline,
        )
    }

    // 3. Live remote session (Connected or Paused waiting for direct recovery)
    if (sessionPhase == SessionPhase.Connected || sessionPhase == SessionPhase.Paused) {
        val isPaused = sessionPhase == SessionPhase.Paused
        val linkTone = linkHealth.tier.toHeroTone()
        val badges = buildList {
            add(HubHeroBadge(linkHealth.qualityLabel, linkTone))
            if (isPaused) {
                add(HubHeroBadge(strings.hubWaitingDirect, HubHeroTone.Warning))
            } else {
                add(HubHeroBadge(strings.hubSessionLiveBadge, HubHeroTone.Positive))
            }
        }
        return HubHeroPresentation(
            mode = HubHeroMode.SessionLive,
            title = formatLinkLine(linkHealth),
            dotTone = if (isPaused) HubHeroTone.Warning else linkTone,
            dotBreathing = isPaused,
            badges = badges,
            hintText = if (isPaused) cleanSessionMsg else null,
            hintTone = HubHeroTone.Neutral,
            primaryLabel = strings.hubContinueFullscreen,
            primaryAction = HubHeroActionKind.EnterFullscreen,
            primaryEnabled = true,
            primaryShowsProgress = false,
            secondaryAction = HubHeroSecondaryKind.None,
            canWakeNow = false,
            isHostOnline = true,
        )
    }

    // 4. Host online and ready (Idle, Disconnected, or Error)
    if (device.isOnline) {
        val linkTone = linkHealth.tier.toHeroTone()
        val isDisconnectedOrError = sessionPhase == SessionPhase.Disconnected || sessionPhase == SessionPhase.Error
        val badges = buildList {
            add(HubHeroBadge(linkHealth.qualityLabel, linkTone))
            when (sessionPhase) {
                SessionPhase.Disconnected -> add(HubHeroBadge(strings.hubBadgeDisconnected, HubHeroTone.Neutral))
                SessionPhase.Error -> add(HubHeroBadge(strings.hubConnFailed, HubHeroTone.Danger))
                else -> Unit
            }
        }
        return HubHeroPresentation(
            mode = HubHeroMode.OnlineReady,
            title = formatLinkLine(linkHealth),
            dotTone = linkTone,
            dotBreathing = linkHealth.tier == LinkHealthTier.Checking,
            badges = badges,
            hintText = if (isDisconnectedOrError) cleanSessionMsg else null,
            hintTone = if (sessionPhase == SessionPhase.Error) HubHeroTone.Danger else HubHeroTone.Neutral,
            primaryLabel = if (isDisconnectedOrError) strings.hubReconnect else strings.hubEnterFullscreen,
            primaryAction = HubHeroActionKind.EnterFullscreen,
            primaryEnabled = true,
            primaryShowsProgress = false,
            secondaryAction = HubHeroSecondaryKind.None,
            canWakeNow = false,
            isHostOnline = true,
        )
    }

    // 5. Offline host actively being woken via WOL / self-hosted relay (overrides offline/unreachable/checking)
    if (device.waking) {
        return HubHeroPresentation(
            mode = HubHeroMode.Waking,
            title = strings.hubStatusWaking,
            dotTone = HubHeroTone.Warning,
            dotBreathing = true,
            badges = listOf(HubHeroBadge(strings.hubBadgeWaking, HubHeroTone.Warning)),
            hintText = null,
            hintTone = HubHeroTone.Neutral,
            primaryLabel = strings.hubWakingBtn,
            primaryAction = HubHeroActionKind.None,
            primaryEnabled = false,
            primaryShowsProgress = true,
            secondaryAction = HubHeroSecondaryKind.None,
            canWakeNow = false,
            isHostOnline = false,
        )
    }

    val wakeCapable = device.isComputer && device.canWake && device.status != "refused"

    // 6. Checking link (< 3s gate, or >= 3s when host cannot wake so we avoid flashing fake offline)
    if (device.status == "checking" && (checkingElapsedMs < HUB_CHECKING_WAKE_GATE_MS || !wakeCapable)) {
        return HubHeroPresentation(
            mode = HubHeroMode.CheckingLink,
            title = strings.hubStatusChecking,
            dotTone = HubHeroTone.Warning,
            dotBreathing = true,
            badges = listOf(HubHeroBadge(strings.hubBadgeChecking, HubHeroTone.Warning)),
            hintText = null,
            hintTone = HubHeroTone.Neutral,
            primaryLabel = "${strings.hubBadgeChecking}…",
            primaryAction = HubHeroActionKind.None,
            primaryEnabled = false,
            primaryShowsProgress = true,
            secondaryAction = HubHeroSecondaryKind.None,
            canWakeNow = false,
            isHostOnline = false,
        )
    }

    // 7. Offline / unreachable (or checking >= 3s) and wake-capable computer
    if (wakeCapable) {
        val isUnreachable = device.status == "unreachable"
        val tone = if (isUnreachable) HubHeroTone.Danger else HubHeroTone.Neutral
        val hintText = when {
            wakeTimedOut -> strings.hubWakeTimedOutHint
            else -> cleanSessionMsg
        }
        val hintTone = when {
            wakeTimedOut -> HubHeroTone.Warning
            sessionPhase == SessionPhase.Error && cleanSessionMsg != null -> HubHeroTone.Danger
            else -> HubHeroTone.Neutral
        }
        return HubHeroPresentation(
            mode = HubHeroMode.OfflineWakeable,
            title = if (isUnreachable) strings.hubStatusUnreachable else strings.hubStatusOffline,
            dotTone = tone,
            dotBreathing = false,
            badges = listOf(
                HubHeroBadge(
                    text = if (isUnreachable) strings.hubBadgeUnreachable else strings.hubBadgeOffline,
                    tone = tone,
                ),
            ),
            hintText = hintText,
            hintTone = hintTone,
            primaryLabel = if (wakeTimedOut) strings.hubWakeRetryBtn else strings.hubWakeBtn,
            primaryAction = HubHeroActionKind.Wake,
            primaryEnabled = true,
            primaryShowsProgress = false,
            secondaryAction = HubHeroSecondaryKind.RetryIcon,
            canWakeNow = true,
            isHostOnline = false,
        )
    }

    // 8. Offline / unreachable / refused and cannot be woken remotely
    val isRefused = device.status == "refused"
    val isUnreachable = device.status == "unreachable"
    val tone = if (isRefused || isUnreachable) HubHeroTone.Danger else HubHeroTone.Neutral
    val title = when {
        isRefused -> strings.hubStatusRefused
        isUnreachable -> strings.hubStatusUnreachable
        else -> strings.hubStatusOffline
    }
    val badgeText = when {
        isRefused -> strings.hubBadgeRefused
        isUnreachable -> strings.hubBadgeUnreachable
        else -> strings.hubBadgeOffline
    }
    val hintText = when {
        isRefused -> device.error.trim().takeIf { it.isNotEmpty() } ?: cleanSessionMsg
        !device.isComputer -> cleanSessionMsg
        !device.remembered -> strings.hubNoWakeUnrememberedHint
        !device.canWake -> strings.hubNoWakeNoMacHint
        else -> cleanSessionMsg
    }
    return HubHeroPresentation(
        mode = HubHeroMode.OfflineNoWake,
        title = title,
        dotTone = tone,
        dotBreathing = false,
        badges = listOf(HubHeroBadge(badgeText, tone)),
        hintText = hintText,
        hintTone = if (isRefused) HubHeroTone.Danger else HubHeroTone.Neutral,
        primaryLabel = strings.hubRetryConnBtn,
        primaryAction = HubHeroActionKind.Retry,
        primaryEnabled = true,
        primaryShowsProgress = false,
        secondaryAction = HubHeroSecondaryKind.None,
        canWakeNow = false,
        isHostOnline = false,
    )
}

/**
 * True only when remote host actions (file send, clipboard push, send text, remote file browser,
 * Mac display/lock controls) can actually reach the host. Local features (e.g. SMS OTP toggle)
 * remain independent of this guard.
 */
internal fun isHubRemoteActionReady(
    device: DeviceItem?,
    sessionPhase: SessionPhase,
    deviceMissing: Boolean = false,
): Boolean {
    if (deviceMissing || device == null) return false
    return device.isOnline || sessionPhase == SessionPhase.Connected
}

/**
 * Detects the wake-timeout falling edge (`waking: true -> false && !isOnline`) after at least
 * [minElapsedMs] since wake was requested, excluding fast packet failures (< 15s) where the
 * Rust engine already emitted an explicit notice.
 */
internal fun shouldMarkWakeTimedOut(
    prevWaking: Boolean,
    curWaking: Boolean,
    curOnline: Boolean,
    wakeRequestedAtMs: Long?,
    nowMs: Long,
    minElapsedMs: Long = HUB_WAKE_TIMEOUT_MIN_ELAPSED_MS,
): Boolean {
    if (!prevWaking || curWaking || curOnline) return false
    val startedAt = wakeRequestedAtMs ?: return false
    return (nowMs - startedAt) >= minElapsedMs
}

/**
 * Detects the offline -> online rising edge so Hub can clear stale wake timeouts, recover
 * from Error state, and silently refresh Mac AI telemetry.
 */
internal fun shouldRecoverHubOnOnlineTransition(
    prevOnline: Boolean,
    curOnline: Boolean,
): Boolean = !prevOnline && curOnline
