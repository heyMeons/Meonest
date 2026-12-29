package com.meon.watch.complication

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.meon.watch.MainActivity
import com.meon.watch.R
import com.meon.watch.model.WatchQuotaFormatters
import com.meon.watch.state.WatchQuotaRepository
import kotlin.math.roundToInt

class MeonQuotaComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? {
        return buildComplicationData(
            type = type,
            shortLabel = "AGY",
            valuePercent = 76f,
            displayText = "76%",
            tapIntent = null,
        )
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        // Strict on-demand policy: watch face complication reads local disk snapshot in 0ms
        // and updates via push whenever the app pulls (zero background periodic network wakes).
        val (status, payload) = WatchQuotaRepository.initAndReadCache(applicationContext)

        val tapIntent = PendingIntent.getActivity(
            applicationContext,
            0,
            Intent(applicationContext, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val hero = payload?.heroProvider
        if (hero == null) {
            return buildComplicationData(
                type = request.complicationType,
                shortLabel = "AI",
                valuePercent = 0f,
                displayText = if (status.paired) "--" else "未绑",
                tapIntent = tapIntent,
            )
        }

        val pct = hero.bottleneckPercent
        return if (pct != null) {
            val clamped = pct.coerceIn(0.0, 100.0).toFloat()
            buildComplicationData(
                type = request.complicationType,
                shortLabel = hero.shortLabel,
                valuePercent = clamped,
                displayText = "${clamped.roundToInt()}%",
                tapIntent = tapIntent,
            )
        } else {
            val tokText = WatchQuotaFormatters.formatCompactTokens(
                if (hero.todayTokens > 0) hero.todayTokens else payload.aggregateTodayTokens
            )
            buildComplicationData(
                type = request.complicationType,
                shortLabel = hero.shortLabel,
                valuePercent = 50f,
                displayText = tokText,
                tapIntent = tapIntent,
            )
        }
    }

    private fun buildComplicationData(
        type: ComplicationType,
        shortLabel: String,
        valuePercent: Float,
        displayText: String,
        tapIntent: PendingIntent?,
    ): ComplicationData? {
        val monoImage = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_quota_complication)
        ).build()
        val desc = PlainComplicationText.Builder("$shortLabel 余量 $displayText").build()
        val text = PlainComplicationText.Builder(displayText).build()
        val title = PlainComplicationText.Builder(shortLabel).build()

        return when (type) {
            ComplicationType.RANGED_VALUE -> {
                RangedValueComplicationData.Builder(
                    value = valuePercent.coerceIn(0f, 100f),
                    min = 0f,
                    max = 100f,
                    contentDescription = desc,
                )
                    .setText(text)
                    .setTitle(title)
                    .setMonochromaticImage(monoImage)
                    .setTapAction(tapIntent)
                    .build()
            }
            ComplicationType.SHORT_TEXT -> {
                ShortTextComplicationData.Builder(
                    text = text,
                    contentDescription = desc,
                )
                    .setTitle(title)
                    .setMonochromaticImage(monoImage)
                    .setTapAction(tapIntent)
                    .build()
            }
            else -> null
        }
    }
}
