package com.meon.watch.ui

import android.view.HapticFeedbackConstants
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.meon.watch.model.QuotaTier
import com.meon.watch.model.WatchActiveTask
import com.meon.watch.model.WatchBridgeStatus
import com.meon.watch.model.WatchPoolItem
import com.meon.watch.model.WatchProviderQuota
import com.meon.watch.model.WatchQuotaFormatters
import com.meon.watch.model.WatchQuotaPayload
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs

@Composable
fun WatchQuotaScreen(
    status: WatchBridgeStatus,
    payload: WatchQuotaPayload?,
    showSyncIndicator: Boolean,
    errorMessage: String?,
    onRefresh: () -> Unit,
    onPairCode: (String) -> Unit,
) {
    val listState = rememberLazyListState()
    val focusRequester = remember { FocusRequester() }
    val coroutineScope = rememberCoroutineScope()
    val view = LocalView.current
    val density = LocalDensity.current
    val tickStepPx = remember(density) { with(density) { 36.dp.toPx() } }
    var rotaryAccumPx by remember { mutableFloatStateOf(0f) }

    var showPairingPanel by remember { mutableStateOf(false) }
    val expandedProviders = remember { mutableStateMapOf<String, Boolean>() }

    // Scroll indicator visibility: active during scroll + 750ms grace
    var showScrollArc by remember { mutableStateOf(false) }
    LaunchedEffect(listState.isScrollInProgress) {
        if (listState.isScrollInProgress) {
            showScrollArc = true
        } else {
            delay(750)
            showScrollArc = false
        }
    }

    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(HyperColors.Canvas)
            .onRotaryScrollEvent { event ->
                val delta = event.verticalScrollPixels
                rotaryAccumPx += delta
                if (abs(rotaryAccumPx) >= tickStepPx) {
                    rotaryAccumPx %= tickStepPx
                    view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                }
                showScrollArc = true
                coroutineScope.launch {
                    listState.scrollBy(delta)
                }
                true
            }
            .focusRequester(focusRequester)
            .focusable(),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            // 14dp left/right -> 212dp card width on 240dp circular screen; 28dp top / 60dp bottom circular chord clearance
            contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 28.dp, bottom = 60.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 1. Top Circular Safe-Zone Status Header (single row, max 168dp width)
            item(key = "header") {
                TopStatusHeader(
                    status = status,
                    payload = payload,
                    isSyncing = showSyncIndicator,
                    onTapRefresh = onRefresh,
                )
            }

            // Inline Error Banner (only if an error occurred; preserves all cached data below!)
            if (!errorMessage.isNullOrBlank() && status.paired) {
                item(key = "error_banner") {
                    InlineStatusBanner(
                        message = errorMessage,
                        onRetry = onRefresh,
                    )
                }
            }

            // Unpaired Initial Empty State (action-first, zero fluff)
            if (!status.paired && payload == null) {
                item(key = "unpaired_card") {
                    PairingCard(
                        status = status,
                        errorMessage = errorMessage,
                        isBusy = showSyncIndicator,
                        onSubmitCode = onPairCode,
                    )
                }
            } else if (payload != null) {
                val hero = payload.heroProvider

                // 2. Hero Focal Card (Primary AI Tool Quota + 5h/Weekly Dual Bars + Pace)
                if (hero != null) {
                    item(key = "hero_${hero.id}") {
                        HeroProviderCard(
                            provider = hero,
                            expanded = expandedProviders[hero.id] == true,
                            onToggleExpand = {
                                if (hero.pools.size > 1 || (hero.resetCredits ?: 0) > 0) {
                                    view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                                    val nextExpanded = !(expandedProviders[hero.id] ?: false)
                                    expandedProviders[hero.id] = nextExpanded
                                    if (nextExpanded) {
                                        coroutineScope.launch {
                                            delay(95)
                                            listState.animateScrollBy(with(density) { 52.dp.toPx() })
                                        }
                                    }
                                }
                            },
                        )
                    }
                }

                // 3. Live Agent Activity & Daily Token Telemetry Card
                item(key = "telemetry") {
                    TelemetrySummaryCard(payload = payload)
                }

                // 4. Secondary AI Provider Cards (sorted tightest bottleneck first)
                items(
                    items = payload.secondaryProviders,
                    key = { "prov_${it.id}" },
                ) { prov ->
                    SecondaryProviderCard(
                        provider = prov,
                        expanded = expandedProviders[prov.id] == true,
                        onToggleExpand = {
                            if (prov.pools.size > 1 || (prov.resetCredits ?: 0) > 0) {
                                view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                                expandedProviders[prov.id] = !(expandedProviders[prov.id] ?: false)
                            }
                        },
                    )
                }

                // 5. Bottom Native Pill Actions (26dp radius Xiaomi pill)
                item(key = "footer_actions") {
                    BottomActionPills(
                        isSyncing = showSyncIndicator,
                        pairingExpanded = showPairingPanel,
                        onRefresh = {
                            view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                            onRefresh()
                        },
                        onTogglePairing = {
                            view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                            showPairingPanel = !showPairingPanel
                        },
                    )
                }

                if (showPairingPanel) {
                    item(key = "pairing_drawer") {
                        PairingCard(
                            status = status,
                            errorMessage = null,
                            isBusy = showSyncIndicator,
                            onSubmitCode = onPairCode,
                        )
                    }
                }
            } else {
                // Paired, awaiting initial WAN snapshot
                item(key = "first_sync_card") {
                    HyperCard(minHeight = 84.dp, onClick = onRefresh) {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(
                                text = if (showSyncIndicator) "正在同步电脑额度…" else "点按拉取额度快照",
                                style = HyperTypography.CardTitle,
                                textAlign = TextAlign.Center,
                            )
                            Text(
                                text = status.hostName ?: "已配对 Mac",
                                style = HyperTypography.Caption,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }

        // Right-rim native Xiaomi curved scroll indicator
        HyperCurvedScrollIndicator(
            listState = listState,
            visible = showScrollArc,
        )
    }
}

@Composable
private fun TopStatusHeader(
    status: WatchBridgeStatus,
    payload: WatchQuotaPayload?,
    isSyncing: Boolean,
    onTapRefresh: () -> Unit,
) {
    val hostLabel = WatchQuotaFormatters.cleanHostName(payload?.hostName ?: status.hostName ?: "Meonest")
    val subLabel = when {
        isSyncing -> "同步中"
        payload != null -> WatchQuotaFormatters.formatRelativeSyncAge(payload.generatedAtEpochMs)
        status.paired -> status.pathBadgeText
        else -> "未配对"
    }

    // Single quiet breathing dot ONLY while actively syncing (meon-ui-ux rule: at most 1 loop indicator)
    val pulseAlpha = if (isSyncing) {
        val transition = rememberInfiniteTransition(label = "syncDot")
        val a by transition.animateFloat(
            initialValue = 0.35f,
            targetValue = 1.0f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 760),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "dotAlpha",
        )
        a
    } else {
        1.0f
    }

    val dotColor = when {
        isSyncing -> HyperColors.HyperBlue
        !status.paired -> HyperColors.ApricotAmber
        payload != null -> Color(0xFF32D74B)
        else -> HyperColors.TextMuted
    }

    val view = LocalView.current
    Row(
        modifier = Modifier
            .widthIn(max = 172.dp)
            .heightIn(min = 32.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color(0xFF16171A))
            .clickable(
                enabled = status.paired,
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = {
                    view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                    onTapRefresh()
                },
            )
            .padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        Box(
            modifier = Modifier
                .size(5.dp)
                .clip(CircleShape)
                .background(dotColor.copy(alpha = pulseAlpha)),
        )
        Spacer(Modifier.width(5.dp))
        Text(
            text = hostLabel,
            style = HyperTypography.Caption.copy(color = HyperColors.TextSecondary),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        Text(
            text = " · $subLabel",
            style = HyperTypography.Caption.copy(color = HyperColors.TextMuted),
            maxLines = 1,
            softWrap = false,
        )
        if (status.paired) {
            Spacer(Modifier.width(5.dp))
            HyperRefreshGlyph(
                tint = if (isSyncing) HyperColors.HyperBlue else HyperColors.TextSecondary,
                modifier = Modifier.size(11.dp),
            )
        }
    }
}

@Composable
private fun HeroProviderCard(
    provider: WatchProviderQuota,
    expanded: Boolean,
    onToggleExpand: () -> Unit,
) {
    val accent = HyperColors.accentFor(provider.tier)
    val badgeInk = HyperColors.badgeInkFor(provider.tier)
    val badgeBg = HyperColors.badgeSurfaceFor(provider.tier)
    val nowMs = System.currentTimeMillis()
    val isLargeFont = LocalDensity.current.fontScale >= 1.15f

    val heroValueText = if (provider.bottleneckPercent != null) {
        WatchQuotaFormatters.formatPercent(provider.bottleneckPercent)
    } else if (provider.todayTokens > 0L) {
        WatchQuotaFormatters.formatCompactTokens(provider.todayTokens)
    } else {
        provider.primaryDisplayText
    }

    val canExpand = provider.pools.size > 1 || (provider.resetCredits ?: 0) > 0

    HyperCard(
        minHeight = 96.dp,
        contentPadding = PaddingValues(horizontal = 13.dp, vertical = 12.dp),
        onClick = if (canExpand) onToggleExpand else null,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (isLargeFont) {
                // Large Font Responsive Degradation (>=1.15x): Single-column stack so brand & reset units never clip
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (provider.isRunning) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(HyperColors.HyperBlue),
                        )
                        Spacer(Modifier.width(6.dp))
                    }
                    Text(
                        text = provider.titleWithAccount,
                        style = HyperTypography.CardTitle,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = heroValueText,
                        style = HyperTypography.CardMetric.copy(
                            fontSize = 23.sp,
                            lineHeight = 26.sp,
                            color = if (provider.tier == QuotaTier.CRITICAL) HyperColors.AlertCoral else HyperColors.TextPrimary,
                        ),
                        maxLines = 1,
                        softWrap = false,
                    )
                }

                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (provider.fiveHourPercent != null) {
                        CompactWindowTrack(
                            label = "5h",
                            percent = provider.fiveHourPercent,
                            resetHint = WatchQuotaFormatters.formatResetCountdown(provider.fiveHourResetEpochMs, nowMs),
                            accent = HyperColors.accentFor(QuotaTier.fromWire(null, provider.fiveHourPercent)),
                        )
                    }
                    if (provider.weeklyPercent != null) {
                        CompactWindowTrack(
                            label = "周",
                            percent = provider.weeklyPercent,
                            resetHint = WatchQuotaFormatters.formatResetCountdown(provider.weeklyResetEpochMs, nowMs),
                            accent = HyperColors.accentFor(QuotaTier.fromWire(null, provider.weeklyPercent)),
                        )
                    }
                    if (provider.fiveHourPercent == null && provider.weeklyPercent == null) {
                        Text(
                            text = provider.statusText.ifBlank { "今日 ${WatchQuotaFormatters.formatCompactTokens(provider.todayTokens)}" },
                            style = HyperTypography.BodyStrong,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            } else {
                // Row 1: Provider identity + Running/Plan tag
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(badgeBg)
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    ) {
                        Text(
                            text = provider.shortLabel,
                            style = HyperTypography.Caption.copy(
                                color = badgeInk,
                                fontFamily = HyperTypography.MiSemiBold,
                                fontWeight = FontWeight.SemiBold,
                            ),
                            maxLines = 1,
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = provider.titleWithAccount,
                        style = HyperTypography.CardTitle,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    val rightTag = when {
                        provider.isRunning -> "运行中"
                        !provider.planName.isNullOrBlank() -> provider.planName
                        else -> null
                    }
                    if (rightTag != null) {
                        Spacer(Modifier.width(4.dp))
                        Text(
                            text = rightTag,
                            style = HyperTypography.Caption.copy(
                                color = if (provider.isRunning) HyperColors.HyperBlueInk else HyperColors.TextMuted,
                            ),
                            maxLines = 1,
                        )
                    }
                }

                // Row 2: Focal Hero Numeral + Dual 5h/Weekly Progress Tracks
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = heroValueText,
                        style = HyperTypography.HeroMetric.copy(
                            fontSize = 32.sp,
                            lineHeight = 34.sp,
                            color = if (provider.tier == QuotaTier.CRITICAL) HyperColors.AlertCoral else HyperColors.TextPrimary,
                        ),
                        maxLines = 1,
                        softWrap = false,
                    )

                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        if (provider.fiveHourPercent != null) {
                            CompactWindowTrack(
                                label = "5h",
                                percent = provider.fiveHourPercent,
                                resetHint = WatchQuotaFormatters.formatResetCountdown(provider.fiveHourResetEpochMs, nowMs),
                                accent = HyperColors.accentFor(QuotaTier.fromWire(null, provider.fiveHourPercent)),
                            )
                        }
                        if (provider.weeklyPercent != null) {
                            CompactWindowTrack(
                                label = "周",
                                percent = provider.weeklyPercent,
                                resetHint = WatchQuotaFormatters.formatResetCountdown(provider.weeklyResetEpochMs, nowMs),
                                accent = HyperColors.accentFor(QuotaTier.fromWire(null, provider.weeklyPercent)),
                            )
                        }
                        if (provider.fiveHourPercent == null && provider.weeklyPercent == null) {
                            Text(
                                text = provider.statusText.ifBlank { "今日 ${WatchQuotaFormatters.formatCompactTokens(provider.todayTokens)}" },
                                style = HyperTypography.BodyStrong,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }

            // Row 3: Quiet Weekly Pace / Projection Summary
            val footerParts = buildList {
                if (!provider.paceText.isNullOrBlank()) add(provider.paceText)
                if (!provider.projectionText.isNullOrBlank()) add(provider.projectionText)
                else if (!provider.budgetText.isNullOrBlank()) add(provider.budgetText)
                if (isEmpty() && provider.todayTokens > 0L) {
                    add("今日 ${WatchQuotaFormatters.formatCompactTokens(provider.todayTokens)} tok")
                }
            }
            if (footerParts.isNotEmpty()) {
                val footerColor = when (provider.paceStatus) {
                    "deficit" -> HyperColors.ApricotAmberInk
                    else -> HyperColors.TextMuted
                }
                Text(
                    text = footerParts.joinToString(if (isLargeFont) "\n" else " · "),
                    style = HyperTypography.Caption.copy(color = footerColor),
                    maxLines = if (isLargeFont) 2 else 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = if (isLargeFont) Modifier.padding(horizontal = 6.dp) else Modifier,
                )
            }

            // Progressive Disclosure: Multi-pool details (e.g. Gemini vs Claude/GPT vs Spark)
            AnimatedVisibility(
                visible = expanded && canExpand,
                enter = fadeIn(tween(160)) + expandVertically(tween(200, easing = HyperMotion.EaseOut)),
                exit = fadeOut(tween(110)) + shrinkVertically(tween(140, easing = HyperMotion.EaseExit)),
            ) {
                PoolBreakdownSection(
                    pools = provider.pools,
                    resetCredits = provider.resetCredits,
                )
            }
        }
    }
}

@Composable
private fun CompactWindowTrack(
    label: String,
    percent: Double,
    resetHint: String?,
    accent: Color,
) {
    val fraction = (percent.coerceIn(0.0, 100.0) / 100.0).toFloat()
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                style = HyperTypography.Caption.copy(color = HyperColors.TextSecondary),
                maxLines = 1,
            )
            Spacer(Modifier.width(6.dp))
            Spacer(Modifier.weight(1f))
            val meta = if (!resetHint.isNullOrBlank()) {
                "${WatchQuotaFormatters.formatPercent(percent)} · $resetHint"
            } else {
                WatchQuotaFormatters.formatPercent(percent)
            }
            Text(
                text = meta,
                style = HyperTypography.Caption.copy(color = HyperColors.TextMuted),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(HyperColors.TrackBg),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(fraction.coerceIn(0.03f, 1f))
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(2.dp))
                    .background(accent),
            )
        }
    }
}

@Composable
private fun TelemetrySummaryCard(payload: WatchQuotaPayload) {
    HyperCard(
        minHeight = 64.dp,
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 11.dp),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            // Active / Awaiting Approval Agent Tasks (shown prominently when non-empty)
            if (payload.activeTasks.isNotEmpty()) {
                val hasAttention = payload.attentionTaskCount > 0
                val statusTitle = when {
                    hasAttention && payload.activeTaskCount > 0 ->
                        "待确认 ${payload.attentionTaskCount} · 工作中 ${payload.activeTaskCount}"
                    hasAttention -> "待确认 ${payload.attentionTaskCount}"
                    else -> "Agent 工作中 ${payload.activeTaskCount}"
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(6.dp)
                            .clip(CircleShape)
                            .background(if (hasAttention) HyperColors.ApricotAmber else HyperColors.HyperBlue),
                    )
                    Text(
                        text = statusTitle,
                        style = HyperTypography.BodyStrong.copy(
                            color = if (hasAttention) HyperColors.ApricotAmberInk else HyperColors.TextPrimary,
                        ),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                payload.activeTasks.take(2).forEach { task ->
                    ActiveTaskLine(task)
                }

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(1.dp)
                        .background(HyperColors.Hairline),
                )
            }

            // 2-Column Token & Cost Telemetry (strictly tabular-nums, zero `$...` truncation)
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = "今日 Token",
                        style = HyperTypography.Caption,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(2.dp))
                    Text(
                        text = WatchQuotaFormatters.formatCompactTokens(payload.aggregateTodayTokens),
                        style = HyperTypography.CardMetric.copy(fontSize = 18.sp),
                        maxLines = 1,
                        softWrap = false,
                    )
                }
                Column(
                    modifier = Modifier.weight(1f),
                    horizontalAlignment = Alignment.End,
                ) {
                    val hasCost = payload.aggregateCostUSD30d >= 0.05
                    val rightHeader = if (hasCost) {
                        "30天 · ${WatchQuotaFormatters.formatCompactTokens(payload.aggregateThirtyDayTokens)}"
                    } else {
                        "30天累计"
                    }
                    val rightVal = if (hasCost) {
                        WatchQuotaFormatters.formatUsd(payload.aggregateCostUSD30d)
                    } else {
                        WatchQuotaFormatters.formatCompactTokens(payload.aggregateThirtyDayTokens)
                    }
                    Text(
                        text = rightHeader,
                        style = HyperTypography.Caption,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(2.dp))
                    Text(
                        text = rightVal,
                        style = HyperTypography.CardMetric.copy(
                            fontSize = 18.sp,
                            color = HyperColors.TextPrimary,
                        ),
                        maxLines = 1,
                        softWrap = false,
                    )
                }
            }
        }
    }
}

@Composable
private fun ActiveTaskLine(task: WatchActiveTask) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            text = task.providerShort,
            style = HyperTypography.Caption.copy(
                color = if (task.needsAttention) HyperColors.ApricotAmberInk else HyperColors.HyperBlueInk,
                fontFamily = HyperTypography.MiDemiBold,
            ),
            maxLines = 1,
        )
        Text(
            text = task.title,
            style = HyperTypography.Caption.copy(color = HyperColors.TextSecondary),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun SecondaryProviderCard(
    provider: WatchProviderQuota,
    expanded: Boolean,
    onToggleExpand: () -> Unit,
) {
    val accent = HyperColors.accentFor(provider.tier)
    val nowMs = System.currentTimeMillis()
    val rightValue = if (provider.bottleneckPercent != null) {
        WatchQuotaFormatters.formatPercent(provider.bottleneckPercent)
    } else if (provider.todayTokens > 0L) {
        WatchQuotaFormatters.formatCompactTokens(provider.todayTokens)
    } else if (provider.thirtyDayTokens > 0L) {
        WatchQuotaFormatters.formatCompactTokens(provider.thirtyDayTokens)
    } else {
        provider.primaryDisplayText
    }

    val subtitle = buildList {
        if (provider.fiveHourPercent != null) add("5h ${WatchQuotaFormatters.formatPercent(provider.fiveHourPercent)}")
        if (provider.weeklyPercent != null) add("周 ${WatchQuotaFormatters.formatPercent(provider.weeklyPercent)}")
        val rst = WatchQuotaFormatters.formatResetCountdown(provider.bottleneckResetEpochMs, nowMs)
        if (!rst.isNullOrBlank()) add("${rst}重置")
        if (isEmpty()) {
            if (!provider.paceText.isNullOrBlank()) add(provider.paceText)
            else if (provider.statusText.isNotBlank()) add(provider.statusText)
        }
    }.joinToString(" · ")

    val canExpand = provider.pools.size > 1 || (provider.resetCredits ?: 0) > 0

    HyperCard(
        minHeight = 62.dp,
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 10.dp),
        onClick = if (canExpand) onToggleExpand else null,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (provider.isRunning) {
                    Box(
                        modifier = Modifier
                            .size(5.dp)
                            .clip(CircleShape)
                            .background(HyperColors.HyperBlue),
                    )
                    Spacer(Modifier.width(5.dp))
                }
                Text(
                    text = provider.titleWithAccount,
                    style = HyperTypography.CardTitle,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    text = rightValue,
                    style = HyperTypography.CardMetric.copy(
                        color = when (provider.tier) {
                            QuotaTier.CRITICAL -> HyperColors.AlertCoral
                            QuotaTier.WARNING -> HyperColors.ApricotAmber
                            else -> HyperColors.TextPrimary
                        },
                    ),
                    maxLines = 1,
                )
            }

            if (provider.bottleneckPercent != null) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(4.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(HyperColors.TrackBg),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(provider.progressFraction.coerceIn(0.03f, 1f))
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(2.dp))
                            .background(accent),
                    )
                }
            }

            if (subtitle.isNotBlank()) {
                Text(
                    text = subtitle,
                    style = HyperTypography.Caption,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            AnimatedVisibility(
                visible = expanded && canExpand,
                enter = fadeIn(tween(150)) + expandVertically(tween(180, easing = HyperMotion.EaseOut)),
                exit = fadeOut(tween(110)) + shrinkVertically(tween(130, easing = HyperMotion.EaseExit)),
            ) {
                PoolBreakdownSection(
                    pools = provider.pools,
                    resetCredits = provider.resetCredits,
                )
            }
        }
    }
}

@Composable
private fun PoolBreakdownSection(
    pools: List<WatchPoolItem>,
    resetCredits: Int?,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp)
            .padding(top = 4.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(HyperColors.Hairline),
        )
        pools.forEach { pool ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = pool.title,
                    style = HyperTypography.Caption.copy(color = HyperColors.TextSecondary),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(8.dp))
                val detail = buildList {
                    if (pool.fiveHourPercent != null) add("5h ${WatchQuotaFormatters.formatPercent(pool.fiveHourPercent)}")
                    if (pool.weeklyPercent != null) add("周 ${WatchQuotaFormatters.formatPercent(pool.weeklyPercent)}")
                    if (isEmpty()) add(WatchQuotaFormatters.formatPercent(pool.bottleneckPercent))
                }.joinToString(" · ")
                Text(
                    text = detail,
                    style = HyperTypography.Caption,
                    maxLines = 1,
                )
            }
        }
        if (resetCredits != null && resetCredits > 0) {
            Text(
                text = "可用重置额度 $resetCredits 次",
                style = HyperTypography.Caption.copy(color = HyperColors.HyperBlueInk),
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun InlineStatusBanner(
    message: String,
    onRetry: () -> Unit,
) {
    HyperCard(
        minHeight = 48.dp,
        cornerRadius = 16.dp,
        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 9.dp),
        onClick = onRetry,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = message,
                style = HyperTypography.Caption.copy(color = HyperColors.ApricotAmberInk),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = "重试",
                style = HyperTypography.BodyStrong.copy(color = HyperColors.TextPrimary),
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun BottomActionPills(
    isSyncing: Boolean,
    pairingExpanded: Boolean,
    onRefresh: () -> Unit,
    onTogglePairing: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // Primary Xiaomi 26dp Pill Button (48dp touch height)
        HyperCard(
            modifier = Modifier.width(156.dp),
            cornerRadius = 26.dp,
            minHeight = 48.dp,
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp),
            onClick = onRefresh,
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) {
                HyperRefreshGlyph(
                    tint = if (isSyncing) HyperColors.HyperBlue else HyperColors.TextPrimary,
                    modifier = Modifier.size(15.dp),
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = if (isSyncing) "同步中…" else "刷新余量",
                    style = HyperTypography.BodyStrong.copy(color = HyperColors.TextPrimary),
                    maxLines = 1,
                )
            }
        }

        // Quiet secondary link for pairing / connection info (48dp touch height)
        Box(
            modifier = Modifier
                .heightIn(min = 44.dp)
                .clip(RoundedCornerShape(18.dp))
                .clickable(onClick = onTogglePairing)
                .padding(horizontal = 14.dp, vertical = 8.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = if (pairingExpanded) "收起连接信息" else "连接与配对",
                style = HyperTypography.Caption,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun PairingCard(
    status: WatchBridgeStatus,
    errorMessage: String?,
    isBusy: Boolean,
    onSubmitCode: (String) -> Unit,
) {
    var codeInput by remember { mutableStateOf("") }
    var localHint by remember { mutableStateOf<String?>(null) }

    HyperCard(
        minHeight = 110.dp,
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 12.dp),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = if (status.paired) "全网连接状态" else "绑定 Mac 远控",
                style = HyperTypography.CardTitle,
            )

            if (status.paired) {
                val rttSuffix = status.rttMs?.let { " · ${it}ms" } ?: ""
                Text(
                    text = "${status.hostName ?: "Mac"} · ${status.pathBadgeText}$rttSuffix",
                    style = HyperTypography.BodyStrong,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            } else {
                Text(
                    text = "粘贴电脑端 Meonest 生成的 rc1… 连接码即可打通全网访问",
                    style = HyperTypography.Caption.copy(color = HyperColors.TextSecondary),
                )
            }

            if (status.watchId.isNotBlank()) {
                Text(
                    text = "手表 ID · ${status.watchId.take(10)}",
                    style = HyperTypography.Caption,
                    maxLines = 1,
                )
            }

            // Input box for rc1... connection code
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 42.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color(0xFF151517))
                    .padding(horizontal = 10.dp, vertical = 10.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (codeInput.isEmpty()) {
                    Text(
                        text = if (status.paired) "换绑新 rc1… 连接码" else "输入 rc1… 连接码",
                        style = HyperTypography.Caption,
                        maxLines = 1,
                    )
                }
                BasicTextField(
                    value = codeInput,
                    onValueChange = {
                        codeInput = it
                        if (localHint != null) localHint = null
                    },
                    singleLine = true,
                    textStyle = HyperTypography.BodyStrong.copy(color = HyperColors.TextPrimary),
                    cursorBrush = SolidColor(HyperColors.HyperBlue),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(
                        onDone = {
                            if (codeInput.trim().startsWith("rc1")) {
                                onSubmitCode(codeInput.trim())
                            } else {
                                localHint = "连接码需以 rc1 开头"
                            }
                        },
                    ),
                    modifier = Modifier.fillMaxWidth(),
                )
            }

            val feedback = localHint ?: errorMessage
            if (!feedback.isNullOrBlank()) {
                Text(
                    text = feedback,
                    style = HyperTypography.Caption.copy(color = HyperColors.ApricotAmberInk),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 44.dp)
                    .clip(RoundedCornerShape(22.dp))
                    .background(HyperColors.HyperBlue)
                    .clickable(enabled = !isBusy) {
                        val trimmed = codeInput.trim()
                        if (!trimmed.startsWith("rc1")) {
                            localHint = "连接码需以 rc1 开头"
                        } else {
                            localHint = null
                            onSubmitCode(trimmed)
                        }
                    }
                    .padding(vertical = 10.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = if (isBusy) "连接中…" else "连接电脑",
                    style = HyperTypography.BodyStrong.copy(color = Color.White),
                    maxLines = 1,
                )
            }
        }
    }
}
