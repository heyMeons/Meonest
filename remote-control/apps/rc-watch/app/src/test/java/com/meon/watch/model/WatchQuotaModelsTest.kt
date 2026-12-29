package com.meon.watch.model

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

class WatchQuotaModelsTest {

    @Test
    fun parsesPayloadSortsSecondaryProvidersByTightestBottleneckAndFormatsMetrics() {
        val raw = """
            {
              "schemaVersion": 1,
              "generatedAtEpochMs": 1797670000000,
              "hostName": "MacBook Pro 14",
              "primaryProviderId": "antigravity",
              "aggregateTodayTokens": 612400,
              "aggregateThirtyDayTokens": 18650000,
              "aggregateCostUSD30d": 12.6,
              "activeTaskCount": 1,
              "attentionTaskCount": 1,
              "activeTasks": [
                {
                  "id": "s1",
                  "providerId": "codex",
                  "providerShort": "CDX",
                  "providerName": "Codex",
                  "title": "重构远控卡片",
                  "state": "waitingApproval",
                  "stateLabel": "待审批",
                  "needsAttention": true,
                  "updatedAtEpochMs": 1797669990000
                }
              ],
              "providers": [
                {
                  "id": "antigravity",
                  "providerId": "antigravity",
                  "shortLabel": "AGY",
                  "displayName": "Antigravity",
                  "planName": "Pro",
                  "isPrimary": true,
                  "isRunning": true,
                  "tier": "healthy",
                  "primaryDisplayText": "72%",
                  "secondaryDisplayText": "3d",
                  "bottleneckPercent": 72.0,
                  "bottleneckWindowKind": "5h",
                  "fiveHourPercent": 72.0,
                  "fiveHourResetEpochMs": 1797677200000,
                  "weeklyPercent": 84.0,
                  "weeklyResetEpochMs": 1797929200000,
                  "paceStatus": "surplus",
                  "paceText": "结余 +9%",
                  "projectionText": "预计可撑至重置",
                  "resetCredits": 2,
                  "todayTokens": 430000,
                  "thirtyDayTokens": 12500000,
                  "costUSD30d": 12.6,
                  "statusText": "已连接",
                  "pools": [
                    { "id": "p1", "title": "Gemini", "fiveHourPercent": 72.0, "weeklyPercent": 84.0, "bottleneckPercent": 72.0 },
                    { "id": "p2", "title": "Claude/GPT", "weeklyPercent": 91.0, "bottleneckPercent": 91.0 }
                  ]
                },
                {
                  "id": "claude",
                  "providerId": "claude",
                  "shortLabel": "CLD",
                  "displayName": "Claude Code",
                  "isPrimary": false,
                  "isRunning": false,
                  "tier": "healthy",
                  "primaryDisplayText": "88%",
                  "secondaryDisplayText": "4d",
                  "bottleneckPercent": 88.0,
                  "todayTokens": 42000,
                  "thirtyDayTokens": 2100000,
                  "costUSD30d": 0.0,
                  "statusText": "已连接",
                  "pools": []
                },
                {
                  "id": "codex",
                  "providerId": "codex",
                  "shortLabel": "CDX",
                  "displayName": "Codex",
                  "isPrimary": false,
                  "isRunning": true,
                  "tier": "warning",
                  "primaryDisplayText": "34%",
                  "secondaryDisplayText": "2h",
                  "bottleneckPercent": 34.0,
                  "todayTokens": 140400,
                  "thirtyDayTokens": 4050000,
                  "costUSD30d": 0.0,
                  "statusText": "已同步",
                  "pools": []
                }
              ]
            }
        """.trimIndent()

        val parsed = WatchQuotaFormatters.parsePayload(JSONObject(raw))
        assertNotNull(parsed.heroProvider)
        assertEquals("AGY", parsed.heroProvider?.shortLabel)
        assertEquals(2, parsed.heroProvider?.pools?.size)

        // Codex (34%) must sort ahead of Claude Code (88%) in secondary cards
        val secondaries = parsed.secondaryProviders
        assertEquals(2, secondaries.size)
        assertEquals("CDX", secondaries[0].shortLabel)
        assertEquals(QuotaTier.WARNING, secondaries[0].tier)
        assertEquals("CLD", secondaries[1].shortLabel)

        assertEquals("612K", WatchQuotaFormatters.formatCompactTokens(parsed.aggregateTodayTokens))
        assertEquals("18.7M", WatchQuotaFormatters.formatCompactTokens(parsed.aggregateThirtyDayTokens))
        assertEquals("$12.6", WatchQuotaFormatters.formatUsd(parsed.aggregateCostUSD30d))
        assertEquals("2小时", WatchQuotaFormatters.formatResetCountdown(1797677200000L, 1797670000000L))
        assertEquals("MacBook Pro 14", WatchQuotaFormatters.cleanHostName("📍 MacBook Pro 14"))
        assertEquals("Mac", WatchQuotaFormatters.cleanHostName("📍 "))
        assertEquals("刚刚", WatchQuotaFormatters.formatRelativeSyncAge(1797670000000L, 1797670020000L))
    }
}
