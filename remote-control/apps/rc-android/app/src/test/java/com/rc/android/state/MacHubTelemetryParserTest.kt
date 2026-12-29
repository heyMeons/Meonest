package com.rc.android.state

import com.rc.android.model.DeviceItem
import com.rc.android.model.LiveStats
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MacHubTelemetryParserTest {
    @Test fun parsesRealWatchQuotaSnapshotAndEvaluatesLinkHealth() {
        val sample = """
            {
              "hostName": "MacBook Pro 14",
              "generatedAtEpochMs": 1798306127862,
              "activeTaskCount": 2,
              "attentionTaskCount": 1,
              "activeTasks": [
                {
                  "id": "agy:1",
                  "providerId": "antigravity",
                  "providerShort": "AGY",
                  "providerName": "Antigravity",
                  "title": "自定义遥控器延迟优化",
                  "state": "waitingApproval",
                  "stateLabel": "待确认",
                  "needsAttention": true,
                  "updatedAtEpochMs": 1798306124000
                }
              ],
              "providers": [
                {
                  "id": "antigravity:u",
                  "providerId": "antigravity",
                  "displayName": "Antigravity",
                  "shortLabel": "AGY",
                  "primaryDisplayText": "88%",
                  "secondaryDisplayText": "5d",
                  "bottleneckPercent": 88.4,
                  "paceText": "结余 +9%",
                  "tier": "healthy",
                  "isRunning": true,
                  "isPrimary": true,
                  "pools": [
                    {"id": "g", "title": "Gemini", "bottleneckPercent": 88.4, "fiveHourPercent": 91.6},
                    {"id": "c", "title": "Claude/GPT", "bottleneckPercent": 0.6, "fiveHourPercent": 100}
                  ]
                }
              ]
            }
        """.trimIndent()

        val parsed = MacHubTelemetryParser.parse(sample)
        assertNotNull(parsed)
        assertEquals("MacBook Pro 14", parsed!!.hostName)
        assertEquals(2, parsed.activeTaskCount)
        assertEquals(1, parsed.attentionTaskCount)
        assertEquals(1, parsed.activeTasks.size)
        assertTrue(parsed.activeTasks.first().needsAttention)
        assertEquals(2, parsed.providers.first().pools.size)

        val lanDevice = DeviceItem(
            id = "mac1", shortId = "mac1", name = "Mac", status = "online",
            rttMs = 6, path = "direct", onLan = true, remembered = true, error = "",
        )
        val lanHealth = MacHubTelemetryParser.evaluateLinkHealth(lanDevice, LiveStats(), isEn = false)
        assertEquals("局域网直连", lanHealth.routeLabel)
        assertEquals("流畅", lanHealth.qualityLabel)
        assertEquals(LinkHealthTier.Excellent, lanHealth.tier)

        val slowRelay = lanDevice.copy(onLan = false, path = "relay", rttMs = 112)
        val slowHealth = MacHubTelemetryParser.evaluateLinkHealth(slowRelay, LiveStats(), isEn = false)
        assertEquals("自建中转", slowHealth.routeLabel)
        assertEquals("延迟偏高", slowHealth.qualityLabel)
        assertEquals(LinkHealthTier.Elevated, slowHealth.tier)
        assertFalse(MacHubTelemetryParser.formatRelativeAge(1798306127862L, 1798306135000L, isEn = false).isEmpty())
    }
}
