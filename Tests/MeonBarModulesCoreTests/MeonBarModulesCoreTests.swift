import Foundation
import MeonBarModulesCore

private func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    if actual != expected {
        fatalError("Assertion failed at \(file):\(line) \(message): got \(actual), expected \(expected)")
    }
}

private func assertTrue(_ cond: Bool, _ message: String = "", file: StaticString = #file, line: UInt = #line) {
    if !cond {
        fatalError("Assertion failed at \(file):\(line) \(message)")
    }
}

@main
struct MeonBarModulesCoreSelfTests {
    static func main() {
        testLayoutConfigDefaults()
        testLayoutConfigZoneDeduplicationAndAgentEnablement()
        testAntigravityQuotaAndUsageParsing()
        testMultiAccountAntigravityIDUniquenessAndSingleUsage()
        testCodexSessionTelemetryParsing()
        testQuotaViewCodexUsageCacheParsing()
        testAgentSocketEventAndSessionIndexParsing()
        testSystemMonitorParsingAndFormatting()
        testRemoteSuiteLogicAndSettingsImport()
        testSessionAdmissionStartsEmptyWhenAllBaselineSessionsAreQuiet()
        testSessionAdmissionAdmitsActiveAtLaunchAndPromotesToCompleted()
        testSessionAdmissionAdmitsNewlyCreatedAndReawakenedSessions()
        testCodexZeroTranscriptByteCountAdmissionIsolationAndSocketExpiry()
        testAntigravityTranscriptExtractsUpdateFocusDetail()
        testAIQuotaRunningProviderFilter()
        testAIQuotaConnectedProvidersAndDSHAndExpiredReset()
        testSystemMonitorTelemetryOrbVisualMapping()
        testAIQuotaTileVisualMapping()
        testParseISO8601Fast()
        testRemoteControlSnapshotAndFileJobsParsing()
        testSpringMotionKinematicsAndReversalContinuity()
        testStackedDeckKinematicsContinuityAndBounds()
        testActionMailMIMEAndUnsubscribeParsing()
        testActionMailFourLayerClassifierAndDeduplication()
        testActionMailFigmaTrackingLinkAndHistoricalAudit()
        testFreeCrossZoneReorderWaveMagnificationAndMiMoThinking()
        testUnifiedSlotOrderExpandingWaveAndExtendedSysMonitor()
        testWatchQuotaPayloadExportAndAccountMasking()
        testUURemoteSessionTracker()
        print("MeonBarModulesCoreSelfTests: 29/29 suites PASSED")
    }

    static func testLayoutConfigDefaults() {
        let cfg = MeonBarLayoutConfig.default
        assertEqual(cfg.leftWidgets, [.aiActivity, .aiQuota])
        assertEqual(cfg.rightWidgets, [.actionMail, .systemMonitor, .remoteSuite])
        assertEqual(cfg.autoPopupLiveAlerts, true)
        assertEqual(cfg.autoPopupDurationSeconds, 5)
        assertEqual(cfg.randomizeProgressEffect, true)
        assertEqual(cfg.progressEffect, .quantumNoise)
        assertEqual(cfg.dockIconEffect, .stateSmoke)
        assertEqual(MeonTaskProgressEffect.allCases.count, 8)
        assertEqual(MeonTaskProgressEffect.stateSmoke.shaderIndex, 0)
        assertEqual(MeonTaskProgressEffect.diamondFront.shaderIndex, 1)
        assertEqual(MeonTaskProgressEffect.quantumNoise.shaderIndex, 2)
        assertEqual(MeonTaskProgressEffect.liquidWave.shaderIndex, 3)
        assertEqual(MeonTaskProgressEffect.honeycomb.shaderIndex, 4)
        assertEqual(MeonTaskProgressEffect.fiberThreads.shaderIndex, 5)
        assertEqual(MeonTaskProgressEffect.auroraCurtain.shaderIndex, 6)
        assertEqual(MeonTaskProgressEffect.pulseMatrix.shaderIndex, 7)

        var assigner = MeonTaskEffectAssigner()
        let concurrentIDs = ["s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8"]
        assigner.reconcile(activeSessionIDs: concurrentIDs)
        let assignedSet = Set(concurrentIDs.map { assigner.resolvedEffect(forSessionID: $0, config: cfg) })
        assertEqual(assignedSet.count, 8, "8 concurrent active tasks should receive 8 distinct effects without collision")
        let s1First = assigner.resolvedEffect(forSessionID: "s1", config: cfg)
        assigner.reconcile(activeSessionIDs: concurrentIDs)
        assertEqual(assigner.resolvedEffect(forSessionID: "s1", config: cfg), s1First, "Running task effect must stay stable mid-turn")
        assigner.reconcile(activeSessionIDs: [])
        assigner.reconcile(activeSessionIDs: ["s1"])
        assertTrue(assigner.resolvedEffect(forSessionID: "s1", config: cfg) != s1First, "Next active turn for same session should pick a fresh non-repeating effect")
        var fixedCfg = cfg
        fixedCfg.randomizeProgressEffect = false
        fixedCfg.progressEffect = .honeycomb
        assertEqual(assigner.resolvedEffect(forSessionID: "s1", config: fixedCfg), .honeycomb)
        assertEqual(cfg.surfaceMaterial, .liquidGlass)
        assertTrue(abs(cfg.glassDegree - 0.45) < 0.001)
        assertTrue(abs(cfg.glassTint - 0.18) < 0.001)
        assertEqual(cfg.hookSocketEnabled, true)
        assertEqual(MeonAgentID.allCases.count, 18)
        assertEqual(MeonBarLayoutConfig.clampDegree(0.05), 0.2)
        assertEqual(MeonBarLayoutConfig.clampDegree(0.99), 0.8)
        assertEqual(MeonBarLayoutConfig.clampTint(-0.2), 0.0)
        assertEqual(MeonBarLayoutConfig.clampTint(0.9), 0.55)
        assertEqual(MeonBarLayoutConfig.clampDuration(1), 3)
        assertEqual(MeonBarLayoutConfig.clampDuration(30), 15)
        assertEqual(MeonWidgetID.aiActivity.zone, .left)
        assertEqual(MeonWidgetID.aiQuota.zone, .left)
        assertEqual(MeonWidgetID.actionMail.zone, .right)
        assertEqual(MeonWidgetID.systemMonitor.zone, .right)
        assertEqual(MeonWidgetID.remoteSuite.zone, .right)

        let legacyJSON = #"{"leftWidgets":["aiActivity"],"rightWidgets":["remoteSuite"],"autoPopupLiveAlerts":false}"#.data(using: .utf8)!
        let decoded = try? JSONDecoder().decode(MeonBarLayoutConfig.self, from: legacyJSON)
        assertEqual(decoded?.progressEffect, .quantumNoise)
        assertEqual(decoded?.dockIconEffect, .stateSmoke)
        assertEqual(decoded?.surfaceMaterial, .liquidGlass)
        assertEqual(decoded?.autoPopupDurationSeconds, 5)
        assertEqual(decoded?.enabledAgentIDs, MeonAgentID.defaultEnabledIDs)
    }

    static func testLayoutConfigZoneDeduplicationAndAgentEnablement() {
        let malformedJSON = #"""
        {
          "leftWidgets": ["aiActivity", "aiActivity", "remoteSuite", "aiQuota"],
          "rightWidgets": ["aiActivity", "systemMonitor", "systemMonitor", "remoteSuite"],
          "enabledAgentIDs": ["antigravity", "claudeCode", "claudeCode"],
          "inlineApprovalAgentIDs": ["codex", "cursor"]
        }
        """#.data(using: .utf8)!
        let decoded = try? JSONDecoder().decode(MeonBarLayoutConfig.self, from: malformedJSON)
        assertTrue(decoded != nil, "Expected malformed layout JSON to decode cleanly")
        // Cross-zone placement is now allowed (remoteSuite placed on left stays on left, deduplicated from right)
        assertEqual(decoded?.leftWidgets, [.aiActivity, .remoteSuite, .aiQuota])
        assertEqual(decoded?.rightWidgets, [.systemMonitor])
        assertEqual(decoded?.enabledAgentIDs, ["antigravity", "claudeCode"])

        if let cfg = decoded {
            assertEqual(cfg.isAgentEnabled(id: "antigravity"), true)
            assertEqual(cfg.isAgentEnabled(id: "claudeCode"), true)
            assertEqual(cfg.isAgentEnabled(id: "claude"), true)
            assertEqual(cfg.isAgentEnabled(provider: .claude), true)
            assertEqual(cfg.isAgentEnabled(id: "codex"), false)
            assertEqual(cfg.isAgentEnabled(provider: .codex), false)

            assertEqual(cfg.isInlineApprovalEnabled(id: "codex"), true)
            // Cursor does not support inline approval even if listed in inlineApprovalAgentIDs
            assertEqual(cfg.isInlineApprovalEnabled(id: "cursor"), false)
            assertEqual(cfg.isInlineApprovalEnabled(id: "antigravity"), false)
        }
    }

    static func testAntigravityQuotaAndUsageParsing() {
        let quotaJSON = """
        {
          "user@example.com": {
            "email": "user@example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {
                "groupName": "Gemini Models",
                "bucketId": "gemini-5h",
                "window": "5h",
                "remainingPercent": 97.9,
                "resetTimeMs": 1797239093000
              },
              {
                "groupName": "Claude and GPT models",
                "bucketId": "3p-weekly",
                "window": "weekly",
                "remainingPercent": 12.5,
                "resetTimeMs": 1797576873000
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let now = Date(timeIntervalSince1970: 1797223028.0)
        let usageJSON = """
        [
          {"timestampMs": 1797220000000, "inputTokens": 2000, "cacheReadTokens": 8000, "outputTokens": 500},
          {"timestampMs": 1790000000000, "inputTokens": 99999, "cacheReadTokens": 0, "outputTokens": 0}
        ]
        """.data(using: .utf8)!

        let usage = MeonAIQuotaParser.parseAntigravityUsageHistory(data: usageJSON, now: now)
        assertEqual(usage.todayTokens, 10500)
        assertEqual(usage.requestCount30d, 1)
        assertEqual(usage.dailyHistory.count, 98)
        assertEqual(usage.dailyHistory.last?.tokens, 10500)

        let snaps = MeonAIQuotaParser.parseAntigravityQuotaSnapshots(data: quotaJSON, usageSummary: usage)
        assertEqual(snaps.count, 1)
        assertEqual(snaps[0].id, "antigravity:user@example.com")
        assertEqual(snaps[0].windows.count, 2)
        // Secondary Claude/GPT (`3p-weekly` = 12.5%) stays in `windows` / `quotaModelGroups` for popover detail,
        // while primary quota (`worstAlertLevel`, `primaryFiveHour`, `primaryWeekly`, dock tile) tracks Gemini only.
        assertEqual(snaps[0].worstAlertLevel, .normal)
        assertTrue(abs((snaps[0].primaryFiveHour?.remainingPercent ?? 0) - 97.9) < 0.01)
        assertEqual(snaps[0].primaryWeekly, nil)
        assertEqual(snaps[0].quotaTileVisual(now: now).primaryText, "98%")
        assertTrue(abs((snaps[0].quotaModelGroups.last?.weeklyWindow?.remainingPercent ?? 0) - 12.5) < 0.01)
    }

    static func testMultiAccountAntigravityIDUniquenessAndSingleUsage() {
        let multiJSON = """
        {
          "acct_a": {
            "email": "Alice@Example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 84.0}
            ]
          },
          "acct_b": {
            "email": "Bob@Example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 62.0}
            ]
          },
          "acct_c_dup": {
            "email": "alice@example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 41.0}
            ]
          }
        }
        """.data(using: .utf8)!

        let sharedUsage = AIUsageSummary(
            todayTokens: 50_000,
            thirtyDayTokens: 1_200_000,
            estimatedCostUSD30d: 4.5,
            requestCount30d: 18,
            dailyHistory: [AIDailyTokenBucket(dayKey: "2026-12-14", tokens: 50_000)]
        )
        let snaps = MeonAIQuotaParser.parseAntigravityQuotaSnapshots(data: multiJSON, usageSummary: sharedUsage)
        assertEqual(snaps.count, 3)
        assertEqual(Set(snaps.map(\.id)).count, 3, "Each multi-account snapshot must have a unique ID")
        assertEqual(snaps[0].id, "antigravity:alice@example.com")
        assertEqual(snaps[1].id, "antigravity:bob@example.com")
        assertEqual(snaps[2].id, "antigravity:alice@example.com#1")

        // Empty accountLabel keeps bare provider.rawValue
        let noLabel = AIProviderQuotaSnapshot(provider: .codex, accountLabel: nil)
        assertEqual(noLabel.id, "codex")

        // Global workspace usageSummary attached ONLY to primary/first account
        assertEqual(snaps[0].isSecondaryAccount, false)
        assertEqual(snaps[1].isSecondaryAccount, true)
        assertEqual(snaps[2].isSecondaryAccount, true)
        assertEqual(snaps.reduce(0) { $0 + $1.usageSummary.todayTokens }, 50_000)
        assertEqual(snaps.reduce(0) { $0 + $1.usageSummary.thirtyDayTokens }, 1_200_000)
        assertTrue(abs(snaps.reduce(0.0) { $0 + $1.usageSummary.estimatedCostUSD30d } - 4.5) < 0.001)
    }

    static func testCodexSessionTelemetryParsing() {
        let now = MeonAgentActivityParser.parseISO8601Fast("2026-12-14T12:00:00Z")!
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        let jsonl = """
        {"timestamp":"2026-12-14T04:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":123456}},"rate_limits":{"plan_type":"plus","primary":{"used_percent":25.0,"resets_at":1797240000},"secondary":{"used_percent":40.0,"resets_at":1797500000},"credits":{"balance":"2"}}}}
        """
        let snap = MeonAIQuotaParser.parseCodexSessionTelemetry(jsonlText: jsonl, now: now, calendar: utcCal)
        assertTrue(snap != nil)
        assertEqual(snap?.planName, "Plus")
        assertTrue(abs((snap?.primaryFiveHour?.remainingPercent ?? 0) - 75.0) < 0.01)
        assertTrue(abs((snap?.primaryWeekly?.remainingPercent ?? 0) - 60.0) < 0.01)
        assertEqual(snap?.resetCreditsAvailable, 2)
        assertEqual(snap?.usageSummary.todayTokens, 123456)
        assertEqual(snap?.usageSummary.thirtyDayTokens, 123456)

        // Old rollout from 5 days ago must NOT credit todayTokens, only thirtyDayTokens
        let fiveDaysOldSnap = MeonAIQuotaParser.parseCodexSessionTelemetry(
            jsonlText: jsonl,
            now: now.addingTimeInterval(5 * 86400),
            calendar: utcCal
        )
        assertEqual(fiveDaysOldSnap?.usageSummary.todayTokens, 0)
        assertEqual(fiveDaysOldSnap?.usageSummary.thirtyDayTokens, 123456)

        // Rollout older than 30 days credits neither todayTokens nor thirtyDayTokens
        let staleSnap = MeonAIQuotaParser.parseCodexSessionTelemetry(
            jsonlText: jsonl,
            now: now.addingTimeInterval(45 * 86400),
            calendar: utcCal
        )
        assertEqual(staleSnap?.usageSummary.todayTokens, 0)
        assertEqual(staleSnap?.usageSummary.thirtyDayTokens, 0)
    }

    static func testQuotaViewCodexUsageCacheParsing() {
        // 2026-12-14T08:40:23Z: falls on calendar date 2026-12-14 in UTC-8, UTC, and UTC+8
        let now = Date(timeIntervalSinceReferenceDate: 818_930_423.0)
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
        // Real UTC midnight (00:00:00Z) timestamps as written by QuotaView
        let todayUTCRef = utcCal.startOfDay(for: now).timeIntervalSinceReferenceDate
        let twoDaysAgoUTCRef = todayUTCRef - 2 * 86_400.0
        let reset5hRef = now.addingTimeInterval(5_400).timeIntervalSinceReferenceDate
        let resetWeekRef = now.addingTimeInterval(4 * 86_400).timeIntervalSinceReferenceDate

        let cacheJSON = """
        {
          "quotas": {
            "acct-1": {
              "planType": "plus",
              "lastUpdatedAt": \(now.timeIntervalSinceReferenceDate),
              "quotaWindows": [
                {"id": "codex.rateWindow.primary", "windowDurationMinutes": 300, "remainingPercent": 82, "usedPercent": 18, "resetsAt": \(reset5hRef)},
                {"id": "codex.rateWindow.secondary", "windowDurationMinutes": 10080, "remainingPercent": 64, "usedPercent": 36, "resetsAt": \(resetWeekRef)}
              ]
            }
          },
          "accounts": {
            "acct-1": {
              "lifetime": 194891910,
              "days": [
                {"date": \(twoDaysAgoUTCRef), "tokens": 13477669},
                {"date": \(todayUTCRef), "tokens": 332315}
              ]
            }
          }
        }
        """.data(using: .utf8)!

        for tzOffsetHours in [-8, 0, 8] {
            var localCal = Calendar(identifier: .gregorian)
            localCal.timeZone = TimeZone(secondsFromGMT: tzOffsetHours * 3600)!
            let snap = MeonAIQuotaParser.parseQuotaViewCodexUsageCache(
                data: cacheJSON,
                accountLabel: "user@example.com",
                now: now,
                calendar: localCal
            )
            assertTrue(snap != nil, "Expected snapshot for UTC\(tzOffsetHours)")
            assertEqual(snap?.accountLabel, "user@example.com")
            assertEqual(snap?.planName, "Plus")
            assertEqual(snap?.windows.map(\.windowKind), ["weekly", "5h"])
            assertTrue(abs((snap?.primaryWeekly?.remainingPercent ?? 0) - 64.0) < 0.01)
            assertTrue(abs((snap?.primaryFiveHour?.remainingPercent ?? 0) - 82.0) < 0.01)
            assertEqual(snap?.usageSummary.todayTokens, 332_315, "UTC midnight todayTokens mismatch at UTC\(tzOffsetHours)")
            assertEqual(snap?.usageSummary.thirtyDayTokens, 13_477_669 + 332_315)
            assertEqual(snap?.usageSummary.dailyHistory.count, 98)
            assertEqual(snap?.usageSummary.dailyHistory.last?.dayKey, "2026-12-14")
            assertEqual(snap?.usageSummary.dailyHistory.last?.tokens, 332_315)
        }
    }

    static func testAgentSocketEventAndSessionIndexParsing() {
        let evtJSON = """
        {"provider":"codex","eventID":"req-1","awaitDecision":true,"payload":{"session_id":"sess-42","hook_event_name":"ApprovalRequest","session_title":"Build MeonBar","tool_name":"Bash","command":"swift test","term_program":"iTerm.app"}}
        """.data(using: .utf8)!
        let evt = MeonAgentActivityParser.parseSocketEvent(data: evtJSON)
        assertEqual(evt?.sessionID, "sess-42")
        assertEqual(evt?.provider, .codex)
        assertEqual(evt?.agentID, .codex)
        assertEqual(evt?.requestID, "req-1")
        assertEqual(evt?.awaitDecision, true)
        assertEqual(evt?.toolName, "Bash")
        assertEqual(evt?.jumpBundleID, "com.googlecode.iterm2")

        let indexNow = MeonAgentActivityParser.parseISO8601Fast("2026-12-14T04:01:00.000Z")!
        let index = """
        {"id":"abc-1","thread_name":"设计三段式底栏","updated_at":"2026-12-14T04:00:00.000Z"}
        {"id":"abc-2","thread_name":"历史会话","updated_at":"2026-12-14T01:00:00.000Z"}
        """
        let sessions = MeonAgentActivityParser.parseCodexSessionIndex(jsonlText: index, now: indexNow)
        assertEqual(sessions.count, 2)
        assertEqual(sessions[0].title, "设计三段式底栏")
        assertEqual(sessions[0].state, .running)
        assertEqual(sessions[1].state, .idle)

        let agyLog = """
        {"type":"USER_INPUT","created_at":"2026-12-14T06:00:00Z","content":"整理资料"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T06:00:01Z","model":"gemini-2.5-pro","input_tokens":10000,"cache_read_tokens":50000,"output_tokens":440,"tool_calls":[{"name":"read_file","arguments":"{}"}]}
        {"type":"GENERIC","created_at":"2026-12-14T06:00:11Z","content":"file body"}
        """
        let metrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(jsonlText: agyLog, isRunningHint: true)
        assertEqual(metrics.model, "gemini-2.5-pro")
        assertEqual(metrics.totalTokens, 60440)
        assertEqual(metrics.detail, "调用 read_file")
        assertTrue(abs((metrics.outputRateTokPerSec ?? 0) - 44.0) < 0.1)

        // Regression test for 999 tok/s bug: 1s gap before PLANNER_RESPONSE start must NOT inflate tok/s;
        // output duration is measured forward to the following GENERIC step (3893 tok / 34s ~= 114.5 tok/s).
        let burstLog = """
        {"type":"USER_INPUT","created_at":"2026-12-14T07:57:36Z","content":"check speed"}
        {"type":"GENERIC","created_at":"2026-12-14T07:58:59Z","content":"tool output"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T07:59:00Z","model":"gemini-2.5-pro","input_tokens":2735,"cache_read_tokens":249350,"output_tokens":3893,"content":"**汇总文档**，准备更新说明","tool_calls":[{"name":"run_command","arguments":"{}"}]}
        {"type":"GENERIC","created_at":"2026-12-14T07:59:34Z","content":"done"}
        """
        let burstMetrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(jsonlText: burstLog, isRunningHint: true)
        assertEqual(burstMetrics.detail, "汇总文档，准备更新说明")
        assertTrue((burstMetrics.outputRateTokPerSec ?? 0) > 113.0 && (burstMetrics.outputRateTokPerSec ?? 0) < 116.0)

        // Trailing response without next row falls back to transcriptModifiedAt.
        let trailingMod = ISO8601DateFormatter().date(from: "2026-12-14T06:00:11Z")!
        let trailingLog = """
        {"type":"USER_INPUT","created_at":"2026-12-14T06:00:00Z","content":"final reply"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T06:00:01Z","model":"gemini-2.5-pro","input_tokens":1000,"cache_read_tokens":0,"output_tokens":500,"content":"完成输出"}
        """
        let trailingMetrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(
            jsonlText: trailingLog,
            isRunningHint: true,
            transcriptModifiedAt: trailingMod
        )
        assertTrue(abs((trailingMetrics.outputRateTokPerSec ?? 0) - 50.0) < 0.1)
        assertEqual(MeonAgentActivityParser.outputRateSymbolName(for: 10), "tortoise.circle")
        assertEqual(MeonAgentActivityParser.outputRateSymbolName(for: 44), "hare.circle")
        assertEqual(MeonAgentActivityParser.outputRateSymbolName(for: 80), "car.circle")
        assertEqual(MeonAgentActivityParser.outputRateSymbolName(for: 140), "airplane.circle")
        let refNow = Date(timeIntervalSince1970: 1_800_000_000)
        assertEqual(MeonAgentActivityParser.formatElapsed(since: refNow.addingTimeInterval(-30), now: refNow), "<1m")
        assertEqual(MeonAgentActivityParser.formatElapsed(since: refNow.addingTimeInterval(-600), now: refNow), "10m")
        // Completed sessions freeze elapsed duration at updatedAt - startedAt
        assertEqual(
            MeonAgentActivityParser.formatSessionElapsed(
                startedAt: refNow.addingTimeInterval(-180),
                updatedAt: refNow,
                state: .completed,
                now: refNow.addingTimeInterval(3600)
            ),
            "3m"
        )
    }

    static func testParseISO8601Fast() {
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        let d1 = MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15.125Z")
        let ref1 = isoFrac.date(from: "2026-12-14T08:30:15.125Z")
        assertTrue(d1 != nil && ref1 != nil && abs(d1!.timeIntervalSince(ref1!)) < 0.002)

        let d2 = MeonAgentActivityParser.parseISO8601Fast("2026-12-14T16:30:15+08:00")
        let ref2 = isoPlain.date(from: "2026-12-14T16:30:15+08:00")
        assertTrue(d2 != nil && ref2 != nil && abs(d2!.timeIntervalSince(ref2!)) < 0.001)

        let d3 = MeonAgentActivityParser.parseISO8601Fast("2026-12-14 08:30:15Z")
        let ref3 = isoPlain.date(from: "2026-12-14T08:30:15Z")
        assertTrue(d3 != nil && ref3 != nil && abs(d3!.timeIntervalSince(ref3!)) < 0.001)

        // Valid leap day
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2024-02-29T12:00:00Z") != nil)

        // Invalid calendar dates & trailing garbage must return nil
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-02-31T08:30:15Z") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2025-02-29T08:30:15Z") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-04-31T08:30:15Z") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15Zgarbage") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15.123Zextra") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15.") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15+08:") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("not-a-date") == nil)
        assertTrue(MeonAgentActivityParser.parseISO8601Fast("") == nil)
    }

    static func testSystemMonitorParsingAndFormatting() {
        let obj: [String: Any] = [
            "chipName": "Apple M4 Max",
            "cpu": ["totalPercent": 24.5, "tempC": 62.0, "gpuTempC": 55.0],
            "gpu": ["totalPercent": 31.5, "rendererPercent": 22.0, "inUseMemBytes": 1_073_741_824],
            "fans": [["rpm": 1200]],
            "power": ["systemWatts": 18.4, "adapterWatts": 96.0],
            "memory": ["usedBytes": 17_179_869_184, "totalBytes": 34_359_738_368, "compressedBytes": 1_073_741_824, "swapUsedBytes": 0, "pressure": "normal"],
            "disk": ["freeBytes": 200_000_000_000, "totalBytes": 1_000_000_000_000, "usedPercent": 80.0],
            "battery": ["present": true, "percent": 88, "healthPercent": 96, "chargeState": "obc-hold"],
            "topCpu": [["name": "swift-frontend", "cpuPercent": 120.0, "gpuPercent": 0.0, "memBytes": 536_870_912, "pids": [101], "canKill": true]],
            "topMem": [],
            "sessionProcs": [["conversationId": "conv-1", "command": "node vite --port 5174", "cpuPercent": 2.0, "gpuPercent": 0.0, "memBytes": 104_857_600, "pids": [202], "canKill": true]]
        ]
        let snap = MeonSystemMonitorParser.parseMetrics(jsonObject: obj)
        assertTrue(snap != nil)
        assertEqual(snap?.chipName, "Apple M4 Max")
        assertTrue(abs((snap?.gpuPercent ?? 0) - 31.5) < 0.1)
        assertTrue(abs((snap?.gpuRendererPercent ?? 0) - 22.0) < 0.1)
        assertEqual(snap?.gpuMemUsedBytes, 1_073_741_824)
        assertTrue(abs((snap?.memUsedPercent ?? 0) - 50.0) < 0.1)
        assertEqual(snap?.topCpu.first?.name, "swift-frontend")
        assertEqual(snap?.sessionProcs.first?.label, "vite (:5174)")
    }

    static func testRemoteSuiteLogicAndSettingsImport() {
        assertEqual(MeonRemoteSuiteLogic.clampDimension(2365, hiDPI: true), 2364)
        assertEqual(MeonRemoteSuiteLogic.suiteLevel(activeCount: 0), .off)
        assertEqual(MeonRemoteSuiteLogic.suiteLevel(activeCount: 2), .partial)
        assertEqual(MeonRemoteSuiteLogic.suiteLevel(activeCount: 3), .allOn)

        assertEqual(MeonRemoteSuiteLogic.parseSleepDisabledFromPmset("System-wide power settings:\n SleepDisabled        1\n"), true)
        assertEqual(MeonRemoteSuiteLogic.parseOnACFromPmsetBatt("Now drawing from 'AC Power'\n -InternalBattery-0\t100%"), true)

        let mtSettings = """
        {
          "remoteDisplay": {"enabled": true, "idleMinutes": 15, "mode": "blackout", "keepAwake": false},
          "virtualDisplay": {"autoFollowUU": true, "displayMode": "virtual-only", "width": 2364, "height": 1672, "hiDPI": true, "devices": [{"name": "Xiaomi 18 Fold", "kind": "mobile", "enabled": true, "width": 2364, "height": 1672, "hiDPI": true, "refreshRate": 60}]}
        }
        """.data(using: .utf8)!
        let cfg = MeonRemoteSuiteLogic.parseMeonToolsSettings(data: mtSettings)
        assertEqual(cfg?.idleMinutes, 15)
        assertEqual(cfg?.virtualDisplayMode, "virtual-only")
        assertEqual(cfg?.devices.first?.name, "Xiaomi 18 Fold")
    }

    static func testSessionAdmissionStartsEmptyWhenAllBaselineSessionsAreQuiet() {
        let launch = Date(timeIntervalSince1970: 1_800_000_000)
        var tracker = MeonSessionAdmissionTracker(launchDate: launch)
        let quiet: [MeonObservedSessionCandidate] = (1...3).map { idx in
            let offset = -Double(idx) * 3600.0
            let updatedAt = launch.addingTimeInterval(offset)
            let item = AgentSessionItem(
                id: "agy:quiet-\(idx)",
                provider: .antigravity,
                title: "静默历史会话 \(idx)",
                state: .idle,
                updatedAt: updatedAt
            )
            return MeonObservedSessionCandidate(
                item: item,
                isActivelyRunningNow: false,
                activityWatermark: updatedAt,
                transcriptByteCount: UInt64(idx) * 1024
            )
        }
        assertEqual(tracker.reconcile(candidates: quiet, liveSocketSessions: [:]), [])
        assertEqual(tracker.reconcile(candidates: quiet, liveSocketSessions: [:]), [])
    }

    static func testSessionAdmissionAdmitsActiveAtLaunchAndPromotesToCompleted() {
        let launch = Date(timeIntervalSince1970: 1_800_000_000)
        var tracker = MeonSessionAdmissionTracker(launchDate: launch)
        let activeItem = AgentSessionItem(
            id: "agy:active-1",
            provider: .antigravity,
            title: "运行中任务",
            state: .thinking,
            updatedAt: launch
        )
        let quietItem = AgentSessionItem(
            id: "agy:quiet-1",
            provider: .antigravity,
            title: "历史静默任务",
            state: .idle,
            updatedAt: launch.addingTimeInterval(-7200)
        )
        let pass1 = tracker.reconcile(
            candidates: [
                MeonObservedSessionCandidate(item: activeItem, isActivelyRunningNow: true, activityWatermark: launch, transcriptByteCount: 2048),
                MeonObservedSessionCandidate(item: quietItem, isActivelyRunningNow: false, activityWatermark: quietItem.updatedAt, transcriptByteCount: 512),
            ],
            liveSocketSessions: [:]
        )
        assertEqual(pass1.map(\.id), ["agy:active-1"])
        assertEqual(pass1.first?.state, .thinking)

        let finishedPassive = AgentSessionItem(
            id: "agy:active-1",
            provider: .antigravity,
            title: "运行中任务",
            state: .idle,
            updatedAt: launch.addingTimeInterval(20)
        )
        let pass2 = tracker.reconcile(
            candidates: [
                MeonObservedSessionCandidate(item: finishedPassive, isActivelyRunningNow: false, activityWatermark: launch.addingTimeInterval(20), transcriptByteCount: 4096),
                MeonObservedSessionCandidate(item: quietItem, isActivelyRunningNow: false, activityWatermark: quietItem.updatedAt, transcriptByteCount: 512),
            ],
            liveSocketSessions: [:]
        )
        assertEqual(pass2.map(\.id), ["agy:active-1"])
        assertEqual(pass2.first?.state, .completed)
    }

    static func testSessionAdmissionAdmitsNewlyCreatedAndReawakenedSessions() {
        let launch = Date(timeIntervalSince1970: 1_800_000_000)
        var tracker = MeonSessionAdmissionTracker(launchDate: launch)
        let quietOld = AgentSessionItem(
            id: "agy:old-1",
            provider: .antigravity,
            title: "旧会话",
            state: .idle,
            updatedAt: launch.addingTimeInterval(-1000)
        )
        let untouchedOld = AgentSessionItem(
            id: "agy:old-2",
            provider: .antigravity,
            title: "未动旧会话",
            state: .idle,
            updatedAt: launch.addingTimeInterval(-5000)
        )

        // Launch baseline -> 0 admitted
        assertEqual(
            tracker.reconcile(
                candidates: [
                    MeonObservedSessionCandidate(item: quietOld, isActivelyRunningNow: false, activityWatermark: quietOld.updatedAt, transcriptByteCount: 1000),
                    MeonObservedSessionCandidate(item: untouchedOld, isActivelyRunningNow: false, activityWatermark: untouchedOld.updatedAt, transcriptByteCount: 1000),
                ],
                liveSocketSessions: [:]
            ),
            []
        )

        // Subagent wakes old-1, and brand-new session created after launch
        let wokenOld = AgentSessionItem(
            id: "agy:old-1",
            provider: .antigravity,
            title: "旧会话",
            state: .thinking,
            updatedAt: launch.addingTimeInterval(15),
            subagents: [
                AgentSubagentItem(id: "sub-1", parentID: "agy:old-1", provider: .antigravity, name: "browser", state: .running, updatedAt: launch.addingTimeInterval(15))
            ]
        )
        let brandNew = AgentSessionItem(
            id: "agy:new-1",
            provider: .antigravity,
            title: "新建会话",
            state: .running,
            updatedAt: launch.addingTimeInterval(12)
        )
        let wokenSnap = MeonObservedSessionCandidate(item: wokenOld, isActivelyRunningNow: false, activityWatermark: launch.addingTimeInterval(15), transcriptByteCount: 1200)
        let newSnap = MeonObservedSessionCandidate(item: brandNew, isActivelyRunningNow: true, activityWatermark: launch.addingTimeInterval(12), transcriptByteCount: 500)
        let untouchedSnap = MeonObservedSessionCandidate(item: untouchedOld, isActivelyRunningNow: false, activityWatermark: untouchedOld.updatedAt, transcriptByteCount: 1000)

        let pass2 = tracker.reconcile(candidates: [wokenSnap, newSnap, untouchedSnap], liveSocketSessions: [:])
        assertEqual(Set(pass2.map(\.id)), Set(["agy:old-1", "agy:new-1"]))

        // Dismiss new-1 after completion -> stays dismissed until updated again
        tracker.dismiss(
            ids: ["agy:new-1"],
            latestSnapshots: ["agy:new-1": .init(activityWatermark: launch.addingTimeInterval(12), transcriptByteCount: 500)]
        )
        let completedNew = AgentSessionItem(id: "agy:new-1", provider: .antigravity, title: "新建会话", state: .idle, updatedAt: launch.addingTimeInterval(12))
        let pass3 = tracker.reconcile(
            candidates: [
                wokenSnap,
                MeonObservedSessionCandidate(item: completedNew, isActivelyRunningNow: false, activityWatermark: launch.addingTimeInterval(12), transcriptByteCount: 500),
                untouchedSnap,
            ],
            liveSocketSessions: [:]
        )
        assertEqual(pass3.map(\.id), ["agy:old-1"])
    }

    static func testCodexZeroTranscriptByteCountAdmissionIsolationAndSocketExpiry() {
        let launch = Date(timeIntervalSince1970: 1_800_000_000)
        var tracker = MeonSessionAdmissionTracker(launchDate: launch)

        let oldCodexCandidates: [MeonObservedSessionCandidate] = (1...5).map { idx in
            let ts = launch.addingTimeInterval(-Double(idx) * 1800.0)
            let item = AgentSessionItem(
                id: "codex:hist-\(idx)",
                provider: .codex,
                title: "历史 Codex \(idx)",
                state: .idle,
                updatedAt: ts
            )
            return MeonObservedSessionCandidate(
                item: item,
                isActivelyRunningNow: false,
                activityWatermark: ts,
                transcriptByteCount: 0
            )
        }

        assertEqual(tracker.reconcile(candidates: oldCodexCandidates, liveSocketSessions: [:], now: launch), [])

        // Appending 1 new active Codex session keeps historical sessions' transcriptByteCount == 0, so none of the 5 old sessions wake up
        let newCodex = MeonObservedSessionCandidate(
            item: AgentSessionItem(
                id: "codex:new-live",
                provider: .codex,
                title: "新建 Codex 任务",
                state: .running,
                updatedAt: launch.addingTimeInterval(10)
            ),
            isActivelyRunningNow: true,
            activityWatermark: launch.addingTimeInterval(10),
            transcriptByteCount: 0
        )
        let afterNew = tracker.reconcile(
            candidates: [newCodex] + oldCodexCandidates,
            liveSocketSessions: [:],
            now: launch.addingTimeInterval(10)
        )
        assertEqual(afterNew.map(\.id), ["codex:new-live"])

        // Socket-only .running session expires after 15 minutes without updates
        let sockRunning = AgentSessionItem(
            id: "claude:sock-1",
            provider: .claude,
            title: "Claude CLI",
            state: .running,
            updatedAt: launch.addingTimeInterval(20)
        )
        let within15m = tracker.reconcile(
            candidates: oldCodexCandidates,
            liveSocketSessions: ["claude:sock-1": sockRunning],
            now: launch.addingTimeInterval(20 + 600)
        )
        assertEqual(within15m.map(\.id), ["claude:sock-1"])

        let after16m = tracker.reconcile(
            candidates: oldCodexCandidates,
            liveSocketSessions: ["claude:sock-1": sockRunning],
            now: launch.addingTimeInterval(20 + 16 * 60)
        )
        assertEqual(after16m, [])
    }

    static func testAntigravityTranscriptExtractsUpdateFocusDetail() {
        let log = """
        {"type":"USER_INPUT","created_at":"2026-12-14T07:00:00Z","content":"fix popover height"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T07:00:08Z","model":"gemini-2.5-pro","tool_calls":[{"name":"update_focus","arguments":{"focus":"Inspecting popups and QuotaView logic"}},{"name":"read_file","arguments":"{}"}]}
        """
        let metrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(jsonlText: log, isRunningHint: true)
        assertEqual(metrics.detail, "Inspecting popups and QuotaView logic")
        assertEqual(metrics.inferredState, .running)
    }

    static func testAIQuotaRunningProviderFilter() {
        let all: [AIProviderQuotaSnapshot] = [
            AIProviderQuotaSnapshot(provider: .antigravity, windows: [
                AIQuotaWindow(id: "agy-5h", label: "Gemini 5h", windowKind: "5h", remainingPercent: 88, resetAt: nil)
            ], isAvailable: true),
            AIProviderQuotaSnapshot(provider: .codex, windows: [
                AIQuotaWindow(id: "cdx-5h", label: "5h 窗口", windowKind: "5h", remainingPercent: 72, resetAt: nil)
            ], isAvailable: true),
            AIProviderQuotaSnapshot(provider: .claude, windows: [], isAvailable: true),
            AIProviderQuotaSnapshot(provider: .openCode, windows: [], isAvailable: true),
        ]

        // Only Antigravity open -> only Antigravity shown
        let single = MeonAIQuotaFilter.visibleRunningSnapshots(
            all: all,
            runningProviders: [.antigravity],
            primaryProvider: .codex
        )
        assertEqual(single.map(\.provider), [.antigravity])

        // Multiple open -> primary sorted first
        let multi = MeonAIQuotaFilter.visibleRunningSnapshots(
            all: all,
            runningProviders: [.antigravity, .claude, .codex],
            primaryProvider: .codex
        )
        assertEqual(multi.map(\.provider), [.codex, .antigravity, .claude])
    }

    static func testAIQuotaConnectedProvidersAndDSHAndExpiredReset() {
        // 1. All 18 MeonAgentID cases map 1:1 to AIProviderKind and include com.deepseek.dsh
        assertEqual(AIProviderKind.allCases.count, 18)
        assertTrue(MeonAgentID.dsh.detectAppBundleIDs.contains("com.deepseek.dsh"))
        for agent in MeonAgentID.allCases {
            guard let qp = agent.quotaProvider else {
                fatalError("Missing quotaProvider for \(agent)")
            }
            assertEqual(MeonAgentID.from(provider: qp), agent)
        }

        // 2. visibleConnectedSnapshots keeps enabled offline connected Agents visible when only Antigravity is running
        let all: [AIProviderQuotaSnapshot] = [
            AIProviderQuotaSnapshot(
                provider: .antigravity,
                windows: [AIQuotaWindow(id: "agy-5h", label: "Gemini 5h", windowKind: "5h", remainingPercent: 95, resetAt: nil)],
                usageSummary: AIUsageSummary(todayTokens: 120_000, thirtyDayTokens: 18_000_000, estimatedCostUSD30d: 4.2, requestCount30d: 20),
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .codex,
                windows: [AIQuotaWindow(id: "cdx-5h", label: "Codex 5h", windowKind: "5h", remainingPercent: 100, resetAt: nil)],
                usageSummary: AIUsageSummary(todayTokens: 0, thirtyDayTokens: 327_000_000, estimatedCostUSD30d: 0, requestCount30d: 38),
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .dsh,
                usageSummary: AIUsageSummary(todayTokens: 0, thirtyDayTokens: 11_700_000, estimatedCostUSD30d: 0, requestCount30d: 12),
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .openCode,
                usageSummary: AIUsageSummary(todayTokens: 0, thirtyDayTokens: 33_000_000, estimatedCostUSD30d: 0, requestCount30d: 1),
                isAvailable: true
            ),
            // Uninstalled & not running -> must NOT clutter AI Usage
            AIProviderQuotaSnapshot(
                provider: .cursor,
                statusText: "未安装",
                isAvailable: false
            ),
            // Disabled by user -> must NOT appear
            AIProviderQuotaSnapshot(
                provider: .claude,
                isAvailable: true
            ),
        ]

        let visible = MeonAIQuotaFilter.visibleConnectedSnapshots(
            all: all,
            runningProviders: [.antigravity],
            primaryProvider: .codex,
            enabledProviders: [.antigravity, .codex, .dsh, .openCode, .cursor]
        )
        assertEqual(visible.map(\.provider), [.codex, .antigravity, .dsh, .openCode])

        // 3. Expired cached quota window resets cleanly to 100% and formatResetCountdown avoids perpetual "即将重置"
        let obs = Date(timeIntervalSince1970: 1_797_000_000)
        let expired5h = obs.addingTimeInterval(3_600)
        let futureWeek = obs.addingTimeInterval(5 * 86_400)
        let now = obs.addingTimeInterval(2 * 86_400)

        let staleSnap = AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: "user@example.com",
            planName: "Plus",
            windows: [
                AIQuotaWindow(id: "cdx-w", label: "Codex 周限", windowKind: "weekly", remainingPercent: 64, resetAt: futureWeek),
                AIQuotaWindow(id: "cdx-5h", label: "Codex 5h", windowKind: "5h", remainingPercent: 32, resetAt: expired5h),
            ],
            observedAt: obs,
            isAvailable: true
        )
        let normalized = staleSnap.normalizedForCurrentTime(now: now)
        assertTrue(abs((normalized.primaryFiveHour?.remainingPercent ?? 0) - 100.0) < 0.01)
        assertEqual(normalized.primaryFiveHour?.resetAt, nil)
        assertTrue(abs((normalized.primaryWeekly?.remainingPercent ?? 0) - 64.0) < 0.01)
        assertEqual(normalized.primaryWeekly?.resetAt, futureWeek)
        assertEqual(MeonAIQuotaParser.formatResetCountdown(resetAt: expired5h, now: now), "已重置")
        assertEqual(normalized.quotaTileVisual(now: now).primaryText, "64%")
        assertEqual(normalized.quotaTileVisual(now: now).secondaryText, "3d")

        // 4. 30-day token-only tile visual when todayTokens == 0
        let thirtyDayOnlySnap = AIProviderQuotaSnapshot(
            provider: .openCode,
            usageSummary: AIUsageSummary(todayTokens: 0, thirtyDayTokens: 33_055_513, estimatedCostUSD30d: 0, requestCount30d: 1),
            isAvailable: true
        )
        let thirtyTile = thirtyDayOnlySnap.quotaTileVisual(now: now)
        assertEqual(thirtyTile.tier, .tokenOnly)
        assertEqual(thirtyTile.primaryText, "33M")
        assertEqual(thirtyTile.secondaryText, "30天")

        // 5. DSH session_projcache parser
        let dshJSON = """
        {
          "version": 7,
          "record": {
            "identity": {"formatVersion": 4, "createdAt": 1795367730000},
            "rows": {
              "tokenUsage": {
                "ver": 2,
                "val": {
                  "totals": {
                    "uncachedInputTokens": 115000,
                    "outputTokens": 3700,
                    "cacheReadTokens": 492300,
                    "cacheWriteTokens": 1000
                  }
                }
              },
              "timeContext": {
                "ver": 3,
                "val": {"lastMessageTime": 1795368000000}
              }
            }
          }
        }
        """.data(using: .utf8)!
        let dshParsed = MeonAIQuotaParser.parseDSHProjectedSessionUsage(data: dshJSON)
        assertEqual(dshParsed?.totalTokens, 612_000)
        assertEqual(dshParsed?.observedAt, Date(timeIntervalSince1970: 1_795_368_000))

        // 6. Official Codex `wham/usage` live endpoint parser & bottleneck dock-tile selection
        let whamNow = Date(timeIntervalSince1970: 1_797_400_623)
        let whamJSON = """
        {
          "plan_type": "plus",
          "rate_limit": {
            "allowed": true,
            "limit_reached": false,
            "primary_window": {
              "used_percent": 0,
              "limit_window_seconds": 18000,
              "reset_after_seconds": 18000,
              "reset_at": 1797418623
            },
            "secondary_window": {
              "used_percent": 12,
              "limit_window_seconds": 604800,
              "reset_after_seconds": 429138,
              "reset_at": 1797829760
            }
          },
          "credits": {
            "has_credits": false,
            "balance": "0"
          }
        }
        """.data(using: .utf8)!
        guard let whamSnap = MeonAIQuotaParser.parseCodexWhamUsageResponse(
            data: whamJSON,
            accountLabel: "user@example.com",
            now: whamNow
        ) else {
            fatalError("Expected wham/usage JSON to parse")
        }
        assertEqual(whamSnap.planName, "Plus")
        assertEqual(whamSnap.windows.map(\.windowKind), ["weekly", "5h"])
        assertTrue(abs((whamSnap.primaryWeekly?.remainingPercent ?? 0) - 88.0) < 0.01)
        assertEqual(whamSnap.primaryWeekly?.resetAt, Date(timeIntervalSince1970: 1_797_829_760))
        assertTrue(abs((whamSnap.primaryFiveHour?.remainingPercent ?? 0) - 100.0) < 0.01)
        assertEqual(whamSnap.primaryFiveHour?.resetAt, nil, "Unstarted 0%-used 5h window must not emit a static 5h countdown")

        // Dock tile picks the more constrained weekly window (88% / 4d) rather than idle 5h 100%
        let whamTile = whamSnap.quotaTileVisual(now: whamNow)
        assertEqual(whamTile.primaryText, "88%")
        assertEqual(whamTile.secondaryText, "4d")

        // 7. Antigravity account switch resolves ONLY the single active account (never alphabetical 'a' < 'b' ghost row)
        let switchedSnapshotsJSON = """
        {
          "alice@example.com": {
            "email": "alice@example.com",
            "observedAt": 1797404797229,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "g-w", "window": "weekly", "remainingPercent": 50.6},
              {"groupName": "Gemini Models", "bucketId": "g-5h", "window": "5h", "remainingPercent": 84.5}
            ]
          },
          "bob@example.com": {
            "email": "bob@example.com",
            "observedAt": 1797408855453,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "g-w", "window": "weekly", "remainingPercent": 50.7},
              {"groupName": "Gemini Models", "bucketId": "g-5h", "window": "5h", "remainingPercent": 83.7}
            ]
          }
        }
        """.data(using: .utf8)!
        let timelineJSON = """
        [
          {"email": "alice@example.com", "sinceMs": 0},
          {"email": "bob@example.com", "sinceMs": 1797404851231}
        ]
        """.data(using: .utf8)!
        let sharedAGYUsage = AIUsageSummary(todayTokens: 203_500_000, thirtyDayTokens: 1_680_000_000, estimatedCostUSD30d: 454.5, requestCount30d: 120)

        let activeOnly = MeonAIQuotaParser.resolveActiveAntigravitySnapshot(
            snapshotsData: switchedSnapshotsJSON,
            timelineData: timelineJSON,
            usageSummary: sharedAGYUsage
        )
        assertEqual(activeOnly?.accountLabel, "bob@example.com")
        assertEqual(activeOnly?.isSecondaryAccount, false)
        assertEqual(activeOnly?.usageSummary.todayTokens, 203_500_000)
        assertTrue(abs((activeOnly?.primaryFiveHour?.remainingPercent ?? 0) - 83.7) < 0.01)

        // Fallback without timeline file still picks newest observedAt ("bob@example.com"), never alphabetical
        let activeWithoutTimeline = MeonAIQuotaParser.resolveActiveAntigravitySnapshot(
            snapshotsData: switchedSnapshotsJSON,
            timelineData: nil,
            usageSummary: sharedAGYUsage
        )
        assertEqual(activeWithoutTimeline?.accountLabel, "bob@example.com")

        // Brand-new account switch recorded in timeline before first quota sample flushes
        let brandNewTimelineJSON = """
        [
          {"email": "bob@example.com", "sinceMs": 1797404851231},
          {"email": "charlie@example.com", "sinceMs": 1797410000000}
        ]
        """.data(using: .utf8)!
        let freshSwitchSnap = MeonAIQuotaParser.resolveActiveAntigravitySnapshot(
            snapshotsData: switchedSnapshotsJSON,
            timelineData: brandNewTimelineJSON,
            usageSummary: sharedAGYUsage
        )
        assertEqual(freshSwitchSnap?.accountLabel, "charlie@example.com")
        assertEqual(freshSwitchSnap?.windows.isEmpty, true)

        // 8. Weekly pace summary (day N/7, bar tick, surplus/deficit, daily budget, endurance) & multi-pool Gemini + Claude/GPT grouping
        let paceNow = Date(timeIntervalSince1970: 1_797_410_000)
        let reset1d22h = paceNow.addingTimeInterval(1 * 86_400 + 22 * 3_600)
        guard let surplusPace = AIWeeklyPaceSummary.compute(
            remainingPercent: 50.7,
            resetAt: reset1d22h,
            cycleDays: 7,
            now: paceNow
        ) else {
            fatalError("Expected weekly pace summary for active weekly window")
        }
        assertEqual(surplusPace.dayIndex, 6)
        assertEqual(surplusPace.totalCycleDays, 7)
        assertEqual(surplusPace.dayProgressText, "第 6 / 7 天")
        assertEqual(surplusPace.expectedRemainingPercent, 27)
        assertTrue(abs(surplusPace.tickPositionFraction - (46.0 / 168.0)) < 0.005)
        assertEqual(surplusPace.status, .surplus)
        assertEqual(surplusPace.balanceText, "结余 +23%")
        assertEqual(surplusPace.budgetText, "后续日均 26%/天")
        assertEqual(surplusPace.willLastUntilReset, true)
        assertEqual(surplusPace.projectionText, "预计可撑至重置")

        // Deficit / fast-burn weekly pace
        let reset4d12h = paceNow.addingTimeInterval(4.5 * 86_400)
        let deficitPace = AIWeeklyPaceSummary.compute(
            remainingPercent: 18.0,
            resetAt: reset4d12h,
            cycleDays: 7,
            now: paceNow
        )
        assertEqual(deficitPace?.dayIndex, 3)
        assertEqual(deficitPace?.status, .deficit)
        assertEqual(deficitPace?.balanceText, "超支 -46%")
        assertEqual(deficitPace?.willLastUntilReset, false)
        assertEqual(deficitPace?.projectionText, "预计约 13 小时耗尽")

        // Untouched 100% weekly quota suppresses pace footer
        assertTrue(AIWeeklyPaceSummary.compute(remainingPercent: 100.0, resetAt: reset4d12h, now: paceNow) == nil)

        // Antigravity multi-pool groups-only JSON (`Gemini` + `Claude/GPT`)
        let multiPoolJSON = """
        {
          "alice@example.com": {
            "email": "alice@example.com",
            "observedAt": 1797410963510,
            "groups": [
              {
                "displayName": "Gemini Models",
                "buckets": [
                  {"bucketId": "gemini-weekly", "window": "weekly", "remainingPercent": 50.4, "resetTimeMs": 1797576873000},
                  {"bucketId": "gemini-5h", "window": "5h", "remainingPercent": 97.9, "resetTimeMs": 1797428461000}
                ]
              },
              {
                "displayName": "Claude and GPT models",
                "buckets": [
                  {"bucketId": "3p-weekly", "window": "weekly", "remainingPercent": 100, "resetTimeMs": null},
                  {"bucketId": "3p-5h", "window": "5h", "remainingPercent": 100, "resetTimeMs": null}
                ]
              }
            ]
          }
        }
        """.data(using: .utf8)!
        let multiPoolSnap = MeonAIQuotaParser.resolveActiveAntigravitySnapshot(
            snapshotsData: multiPoolJSON,
            timelineData: nil
        )
        let modelGroups = multiPoolSnap?.quotaModelGroups ?? []
        assertEqual(modelGroups.count, 2)
        assertEqual(modelGroups[0].title, "Gemini")
        assertEqual(modelGroups[0].isUntouched, false)
        assertEqual(modelGroups[1].title, "Claude/GPT")
        assertEqual(modelGroups[1].isUntouched, true)
    }

    static func testSystemMonitorTelemetryOrbVisualMapping() {
        func makeSnap(cpu: Double, temp: Double?, memPressure: String = "normal") -> SysMonitorSnapshot {
            SysMonitorSnapshot(
                chipName: "Apple M1 Pro",
                cpuPercent: cpu,
                cpuTempC: temp,
                gpuTempC: nil,
                fanRPMs: [],
                systemWatts: nil,
                adapterWatts: nil,
                memUsedBytes: 8_000_000_000,
                memTotalBytes: 16_000_000_000,
                memCompressedBytes: 0,
                swapUsedBytes: 0,
                memPressure: memPressure,
                diskFreeBytes: 100_000_000_000,
                diskTotalBytes: 500_000_000_000,
                diskUsedPercent: 80,
                batteryPresent: true,
                batteryPercent: 90,
                batteryHealthPercent: 95,
                chargeState: "ac",
                topCpu: [],
                topMem: [],
                sessionProcs: []
            )
        }

        let cool = makeSnap(cpu: 18.4, temp: 46.2).telemetryOrbVisual
        assertEqual(cool.tier, .cool)
        assertEqual(cool.temperatureText, "46°")
        assertEqual(cool.cpuPercentText, "18%")

        let moderate = makeSnap(cpu: 45.0, temp: 62.0).telemetryOrbVisual
        assertEqual(moderate.tier, .moderate)
        assertEqual(moderate.temperatureText, "62°")
        assertEqual(moderate.cpuPercentText, "45%")

        let warm = makeSnap(cpu: 68.0, temp: 72.0).telemetryOrbVisual
        assertEqual(warm.tier, .warm)
        assertEqual(warm.temperatureText, "72°")
        assertEqual(warm.cpuPercentText, "68%")

        let hotByCPU = makeSnap(cpu: 91.0, temp: 60.0).telemetryOrbVisual
        assertEqual(hotByCPU.tier, .hot)

        let hot = makeSnap(cpu: 35.0, temp: 86.0, memPressure: "critical").telemetryOrbVisual
        assertEqual(hot.tier, .hot)
        assertEqual(hot.temperatureText, "86°")

        let noTemp = makeSnap(cpu: 120.0, temp: nil).telemetryOrbVisual
        assertEqual(noTemp.temperatureText, nil)
        assertEqual(noTemp.cpuPercentText, "100%")
        assertTrue(noTemp.cpuFraction <= 1.0 && noTemp.motionSpeed <= 1.21)
    }

    static func testAIQuotaTileVisualMapping() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        let healthySnap = AIProviderQuotaSnapshot(
            provider: .antigravity,
            windows: [
                AIQuotaWindow(id: "5h", label: "5h", windowKind: "5h", remainingPercent: 88.2, resetAt: now.addingTimeInterval(5_400)),
                AIQuotaWindow(id: "w", label: "Weekly", windowKind: "weekly", remainingPercent: 92, resetAt: nil),
            ],
            isAvailable: true
        )
        let healthy = healthySnap.quotaTileVisual(now: now)
        assertEqual(healthy.provider, .antigravity)
        assertEqual(healthy.tier, .healthy)
        assertEqual(healthy.primaryText, "88%")
        assertEqual(healthy.secondaryText, "1h")
        assertTrue(abs(healthy.fillFraction - 0.882) < 0.001)

        let warningSnap = AIProviderQuotaSnapshot(
            provider: .codex,
            windows: [
                AIQuotaWindow(id: "5h", label: "5h", windowKind: "5h", remainingPercent: 45.0, resetAt: now.addingTimeInterval(1_800)),
            ],
            isAvailable: true
        )
        let warning = warningSnap.quotaTileVisual(now: now)
        assertEqual(warning.tier, .warning)
        assertEqual(warning.primaryText, "45%")
        assertEqual(warning.secondaryText, "30m")

        let boundaryHealthySnap = AIProviderQuotaSnapshot(
            provider: .codex,
            windows: [
                AIQuotaWindow(id: "5h", label: "5h", windowKind: "5h", remainingPercent: 50.0, resetAt: now.addingTimeInterval(1_800)),
            ],
            isAvailable: true
        )
        assertEqual(boundaryHealthySnap.quotaTileVisual(now: now).tier, .healthy)

        let criticalSnap = AIProviderQuotaSnapshot(
            provider: .claude,
            windows: [
                AIQuotaWindow(id: "5h", label: "5h", windowKind: "5h", remainingPercent: 9.0, resetAt: now.addingTimeInterval(40)),
            ],
            isAvailable: true
        )
        let critical = criticalSnap.quotaTileVisual(now: now)
        assertEqual(critical.tier, .critical)
        assertEqual(critical.primaryText, "9%")
        assertEqual(critical.secondaryText, "<1m")
        assertTrue(abs(critical.fillFraction - 0.10) < 0.001)

        let weeklyOnlySnap = AIProviderQuotaSnapshot(
            provider: .codex,
            windows: [
                AIQuotaWindow(id: "w", label: "Weekly", windowKind: "weekly", remainingPercent: 74.0, resetAt: now.addingTimeInterval(172_800)),
            ],
            isAvailable: true
        )
        let weeklyOnly = weeklyOnlySnap.quotaTileVisual(now: now)
        assertEqual(weeklyOnly.tier, .healthy)
        assertEqual(weeklyOnly.primaryText, "74%")
        assertEqual(weeklyOnly.secondaryText, "2d")

        let tokenSnap = AIProviderQuotaSnapshot(
            provider: .openCode,
            windows: [],
            usageSummary: AIUsageSummary(todayTokens: 1_250_000, thirtyDayTokens: 2_500_000, estimatedCostUSD30d: 0, requestCount30d: 10),
            isAvailable: true
        )
        let tokenOnly = tokenSnap.quotaTileVisual(now: now)
        assertEqual(tokenOnly.tier, .tokenOnly)
        assertEqual(tokenOnly.primaryText, "1.2M")
        assertEqual(tokenOnly.secondaryText, "今日")

        let idle = MeonQuotaTileVisual.from(snapshot: nil, fallbackProvider: .dsh, now: now)
        assertEqual(idle.provider, .dsh)
        assertEqual(idle.tier, .idle)
        assertEqual(idle.primaryText, "--")
        assertEqual(idle.secondaryText, "DSH")

        // Antigravity dock tile & alert level MUST strictly reflect Gemini primary quota, never Claude/GPT (`3p-*`) or Argon
        let agyDepletedClaudeSnap = AIProviderQuotaSnapshot(
            provider: .antigravity,
            accountLabel: "user@example.com",
            windows: [
                // Even if Claude/GPT appears before Gemini and sits at 0% (6d reset), dock tile ignores it
                AIQuotaWindow(
                    id: "user@example.com:3p-weekly",
                    label: "Claude/GPT 周限",
                    windowKind: "weekly",
                    remainingPercent: 0,
                    resetAt: now.addingTimeInterval(6 * 86_400),
                    groupKey: "claude",
                    groupTitle: "Claude/GPT"
                ),
                AIQuotaWindow(
                    id: "user@example.com:argon-5h",
                    label: "Argon 5h",
                    windowKind: "5h",
                    remainingPercent: 4,
                    resetAt: now.addingTimeInterval(3_600),
                    groupKey: "argon",
                    groupTitle: "Argon"
                ),
                AIQuotaWindow(
                    id: "user@example.com:gemini-weekly",
                    label: "Gemini 周限",
                    windowKind: "weekly",
                    remainingPercent: 78.4,
                    resetAt: now.addingTimeInterval(2 * 86_400),
                    groupKey: "gemini",
                    groupTitle: "Gemini"
                ),
                AIQuotaWindow(
                    id: "user@example.com:gemini-5h",
                    label: "Gemini 5h",
                    windowKind: "5h",
                    remainingPercent: 96.7,
                    resetAt: now.addingTimeInterval(10_800),
                    groupKey: "gemini",
                    groupTitle: "Gemini"
                ),
            ],
            isAvailable: true
        )
        let agyTile = agyDepletedClaudeSnap.quotaTileVisual(now: now)
        assertEqual(agyTile.tier, .healthy, "Depleted Claude/GPT or Argon pool must not turn Antigravity dock tile critical")
        assertEqual(agyTile.primaryText, "78%")
        assertEqual(agyTile.secondaryText, "2d")
        assertEqual(agyDepletedClaudeSnap.worstAlertLevel, .normal)
        assertTrue(abs((agyDepletedClaudeSnap.primaryWeekly?.remainingPercent ?? 0) - 78.4) < 0.01)
        assertTrue(abs((agyDepletedClaudeSnap.primaryFiveHour?.remainingPercent ?? 0) - 96.7) < 0.01)
        assertEqual(agyDepletedClaudeSnap.quotaModelGroups.first?.title, "Gemini")

        // Antigravity snapshot that ONLY carries a secondary Claude/GPT bucket must not impersonate Gemini quota on tile
        let agyClaudeOnlySnap = AIProviderQuotaSnapshot(
            provider: .antigravity,
            windows: [
                AIQuotaWindow(
                    id: "user@example.com:3p-weekly",
                    label: "Claude/GPT 周限",
                    windowKind: "weekly",
                    remainingPercent: 0,
                    resetAt: now.addingTimeInterval(6 * 86_400),
                    groupKey: "claude",
                    groupTitle: "Claude/GPT"
                ),
            ],
            usageSummary: AIUsageSummary(todayTokens: 320_000, thirtyDayTokens: 5_000_000, estimatedCostUSD30d: 1.2, requestCount30d: 8),
            isAvailable: true
        )
        assertTrue(agyClaudeOnlySnap.primaryQuotaWindows.isEmpty)
        let agyClaudeOnlyTile = agyClaudeOnlySnap.quotaTileVisual(now: now)
        assertEqual(agyClaudeOnlyTile.tier, .tokenOnly)
        assertEqual(agyClaudeOnlyTile.primaryText, "320K")
        assertEqual(agyClaudeOnlySnap.worstAlertLevel, .normal)

        // Codex auxiliary Spark / Code Review limits do not override Codex's main quota on dock tile
        let codexWithSparkSnap = AIProviderQuotaSnapshot(
            provider: .codex,
            windows: [
                AIQuotaWindow(id: "codex:spark", label: "Codex Spark", windowKind: "sparkWeekly", remainingPercent: 0, resetAt: now.addingTimeInterval(86_400)),
                AIQuotaWindow(id: "codex:weekly", label: "Codex 周限", windowKind: "weekly", remainingPercent: 84, resetAt: now.addingTimeInterval(3 * 86_400)),
                AIQuotaWindow(id: "codex:5h", label: "Codex 5h", windowKind: "5h", remainingPercent: 95, resetAt: now.addingTimeInterval(7_200)),
            ],
            isAvailable: true
        )
        let codexMainTile = codexWithSparkSnap.quotaTileVisual(now: now)
        assertEqual(codexMainTile.tier, .healthy)
        assertEqual(codexMainTile.primaryText, "84%")
        assertEqual(codexMainTile.secondaryText, "3d")
    }

    static func testRemoteControlSnapshotAndFileJobsParsing() {
        let rawTSV = [
            "ok\tme\t0101010101010101010101010101010101010101010101010101010101010101",
            "files-supported",
            "file-text",
            "files-active",
            "privacy-on",
            "perm\t1\t0",
            "skill\tinstalled",
            "settings\tMeon MacBook Pro\t\t1\t1\t0\t1\t1\tauto\t0\tauto\tauto\tauto\t0\t/Users/demo/Downloads",
            "relay\twss://relay.meon.dev\thome\t\t14",
            "hosting\t0202020202020202020202020202020202020202020202020202020202020202\tXiaomi 18 Fold",
            "viewing\t0303030303030303030303030303030303030303030303030303030303030303\tStudio 工作站\tconnected",
            "asking\tGuest MacBook",
            "notice\t7\t已复制连接码",
            "code\t8a4f21c09e12b304\t15\trc1q9x7m4k2p8v5n3j6h1g0f4d2s8a7w9e3r5t6y2u1",
            "dev\tbbb222\t1\t0\t-\toffline\t0\t-\t0\tOffline MacBook\t-\t0\t2\t1.3.3\t3\t1\t0",
            "dev\taaa111\t1\t1\tlan\tonline\t2\tdirect\t1\tXiaomi 18 Fold\t-\t1\t3\t1.3.3\t1\t0\t0",
            "vdriver\tinstalled\t3544\t2508\t60\t",
            "vdisp\t1\tvd-1\t7340192\t3544\t2508\t60\t3\tpersistent\tlocal\tMeon\t0\t",
            "maindisp\t1772\t1254\t3544\t2508\t60\t1\t3544\t2508\t1\t60\t1\t1\t1\t5120\t2880",
        ].joined(separator: "\n")

        let snap = RCProtocolParser.parseSnapshot(rawTSV)
        assertEqual(snap.daemonOnline, true)
        assertEqual(snap.meID, "0101010101010101010101010101010101010101010101010101010101010101")
        assertEqual(snap.shownName, "Meon MacBook Pro")
        assertEqual(snap.filesSupported, true)
        assertEqual(snap.hasUnreadText, true)
        assertEqual(snap.filesActive, true)
        assertEqual(snap.privacyActive, true)
        assertEqual(snap.screenRecordingGranted, true)
        assertEqual(snap.accessibilityGranted, false)
        assertEqual(snap.skillState, "installed")
        assertEqual(snap.allowControlWhenLocked, true)
        assertEqual(snap.autoUnlockEnabled, false)
        assertEqual(snap.hasUnlockPassword, false)
        assertEqual(snap.unlockPausedFailed, false)
        assertEqual(snap.fileSaveDir, "/Users/demo/Downloads")
        assertEqual(snap.relays.count, 1)
        assertEqual(snap.relays.first?.rttMs, 14)
        assertEqual(snap.networkSummaryText, "自建中转就绪 · 14ms")
        assertEqual(snap.hosting?.peerName, "Xiaomi 18 Fold")
        assertEqual(snap.viewing.first?.stateLabel, "远控中")
        assertEqual(snap.activeSessionCount, 2)
        assertEqual(snap.askingRememberFrom, "Guest MacBook")
        assertEqual(snap.noticeSeq, 7)
        assertEqual(snap.noticeText, "已复制连接码")
        assertEqual(snap.codes.count, 1)
        assertTrue(snap.codes[0].compactDisplay.contains("…"))

        // Online + autoAccept device sorted ahead of offline device
        assertEqual(snap.devices.count, 2)
        assertEqual(snap.devices[0].name, "Xiaomi 18 Fold")
        assertEqual(snap.devices[0].symbolName, "iphone")
        assertEqual(snap.devices[0].isMobileDevice, true)
        assertEqual(snap.devices[0].supportsRemoteHost, false)
        assertEqual(snap.devices[0].connectionBadgeText, "局域网直连 2ms")
        assertEqual(snap.devices[1].name, "Offline MacBook")
        assertEqual(snap.devices[1].symbolName, "laptopcomputer")
        assertEqual(snap.devices[1].isMobileDevice, false)
        assertEqual(snap.devices[1].supportsRemoteHost, true)
        assertEqual(snap.devices[1].canWake, true)
        assertEqual(snap.devices[1].isWaking, false)
        assertEqual(snap.devices[1].connectionBadgeText, "离线")

        let wakingSnap = RCProtocolParser.parseSnapshot(
            "dev\tbbb222\t1\t0\t-\toffline\t0\t-\t0\tOffline MacBook\t-\t0\t2\t1.3.3\t3\t1\t1"
        )
        assertEqual(wakingSnap.devices.first?.canWake, true)
        assertEqual(wakingSnap.devices.first?.isWaking, true)
        assertEqual(wakingSnap.devices.first?.connectionBadgeText, "正在唤醒…")

        let tabletItem = RCDeviceItem(
            id: "ccc333",
            listed: true,
            autoAccept: false,
            source: "-",
            status: "online",
            rttMs: 5,
            pathKind: "direct",
            onLAN: true,
            name: "iPad Pro",
            remember: "-",
            isPhone: false,
            form: 4,
            version: "1.3.3",
            platform: 0
        )
        assertEqual(tabletItem.symbolName, "ipad")
        assertEqual(tabletItem.supportsRemoteHost, false)

        let desktopItem = RCDeviceItem(
            id: "ddd444",
            listed: true,
            autoAccept: true,
            source: "-",
            status: "online",
            rttMs: 4,
            pathKind: "relay",
            onLAN: false,
            name: "Mac Studio",
            remember: "-",
            isPhone: false,
            form: 1,
            version: "1.3.3",
            platform: 3
        )
        assertEqual(desktopItem.symbolName, "desktopcomputer")
        assertEqual(desktopItem.supportsRemoteHost, true)

        assertEqual(snap.vdisplays.count, 1)
        assertEqual(snap.vdisplays[0].kindBadge, "常驻")
        assertEqual(snap.mainDisplay?.atTarget, true)
        assertEqual(snap.mainDisplay?.canRestore, true)
        assertEqual(snap.mainDisplay?.targetWorkspaceSummary, "等效视野 1772×1254 · Retina 2x")

        let presets = RCResolutionPreset.allPresets(maxNativeW: 5120, maxNativeH: 2880)
        assertEqual(presets.filter(\.isFoldableGroup).count, 5)
        assertEqual(presets.first?.pixelW, 3544)
        assertEqual(presets.last?.title, "5K 原生")

        let jobsJSON = """
        {
          "peer-a": [
            {"id": "101", "label": "Archive.zip", "bytes_done": 1000, "bytes_total": 1000, "state": "Complete"},
            {"id": 102, "label": "Design.fig", "bytes_done": 250, "bytes_total": 1000, "state": "Running"}
          ]
        }
        """.data(using: .utf8)!
        let jobs = RCProtocolParser.parseFileJobsJSON(jobsJSON)
        assertEqual(jobs.count, 2)
        assertEqual(jobs[0].label, "Design.fig")
        assertEqual(jobs[0].isActive, true)
        assertTrue(abs(jobs[0].progressFraction - 0.25) < 0.001)
        assertEqual(jobs[1].isActive, false)
        assertTrue(abs(jobs[1].progressFraction - 1.0) < 0.001)

        // Visual equivalence ignores connection-code age ticks and <3ms RTT noise
        var minorTickSnap = snap
        minorTickSnap.codes[0] = RCConnectionCode(
            token: snap.codes[0].token,
            ageSeconds: snap.codes[0].ageSeconds + 1,
            fullCode: snap.codes[0].fullCode
        )
        minorTickSnap.relays[0] = RCRelayItem(
            urlsCSV: snap.relays[0].urlsCSV,
            state: snap.relays[0].state,
            standInVia: snap.relays[0].standInVia,
            rttMs: 16
        )
        assertEqual(snap.isVisuallyEquivalent(to: minorTickSnap), true)

        var significantSnap = snap
        significantSnap.relays[0] = RCRelayItem(
            urlsCSV: snap.relays[0].urlsCSV,
            state: snap.relays[0].state,
            standInVia: snap.relays[0].standInVia,
            rttMs: 22
        )
        assertEqual(snap.isVisuallyEquivalent(to: significantSnap), false)

        var hostingClearedSnap = snap
        hostingClearedSnap.hosting = nil
        assertEqual(snap.isVisuallyEquivalent(to: hostingClearedSnap), false)

        // Keychain auto-unlock & allowControlWhenLocked (`settings` col 6) TSV parsing
        let unlockOKSnap = RCProtocolParser.parseSnapshot(
            [
                "ok\tsettings\tStudio Mac\t\t1\t1\t0\t0\t1\tauto\t0\tauto\tauto\tauto\t0\t/Users/demo/Downloads",
                "unlock\t1\t1\t0",
            ].joined(separator: "\n")
        )
        assertEqual(unlockOKSnap.allowControlWhenLocked, false)
        assertEqual(unlockOKSnap.autoUnlockEnabled, true)
        assertEqual(unlockOKSnap.hasUnlockPassword, true)
        assertEqual(unlockOKSnap.unlockPausedFailed, false)
        assertEqual(unlockOKSnap.unlockNeedsRebind, false)

        let unlockPausedSnap = RCProtocolParser.parseSnapshot("unlock\t1\t1\t1\t0\n")
        assertEqual(unlockPausedSnap.allowControlWhenLocked, true)
        assertEqual(unlockPausedSnap.autoUnlockEnabled, true)
        assertEqual(unlockPausedSnap.hasUnlockPassword, true)
        assertEqual(unlockPausedSnap.unlockPausedFailed, true)
        assertEqual(unlockPausedSnap.unlockNeedsRebind, false)
        assertEqual(unlockOKSnap.isVisuallyEquivalent(to: unlockPausedSnap), false)

        let unlockRebindSnap = RCProtocolParser.parseSnapshot("unlock\t1\t1\t0\t1\n")
        assertEqual(unlockRebindSnap.autoUnlockEnabled, true)
        assertEqual(unlockRebindSnap.hasUnlockPassword, true)
        assertEqual(unlockRebindSnap.unlockPausedFailed, false)
        assertEqual(unlockRebindSnap.unlockNeedsRebind, true)
        assertEqual(unlockOKSnap.isVisuallyEquivalent(to: unlockRebindSnap), false)
    }

    static func testSpringMotionKinematicsAndReversalContinuity() {
        // 1. Underdamped dock expand (-76pt -> 0pt): brisk lift + delicate ~2pt elastic crest + clean settle
        let expand = MeonSpringSolver(from: -76.0, to: 0.0, parameters: .dockExpand)
        let s0 = expand.evaluate(at: 0.0)
        assertEqual(s0.value, -76.0)
        assertEqual(s0.isSettled, false)

        let s100ms = expand.evaluate(at: 0.10)
        assertTrue(s100ms.value > -36.0 && s100ms.value < -15.0, "Dock expand should rise >52% within 100ms, got \(s100ms.value)")
        assertTrue(s100ms.velocity > 300.0)
        let s140ms = expand.evaluate(at: 0.14)
        assertTrue(s140ms.value > -16.0, "Dock expand should rise >79% within 140ms, got \(s140ms.value)")

        var maxCrest = -100.0
        for step in 1...60 {
            let sample = expand.evaluate(at: Double(step) * 0.01)
            if sample.value > maxCrest { maxCrest = sample.value }
        }
        assertTrue(maxCrest > 0.8 && maxCrest < 4.5, "Expected subtle tactile overshoot (~2pt), got \(maxCrest)")

        let settled = expand.evaluate(at: 0.85)
        assertEqual(settled.isSettled, true)
        assertEqual(settled.value, 0.0)
        assertEqual(settled.velocity, 0.0)

        // 2. Mid-retract interruption preserves continuous position and downward momentum before elastic rebound
        let retract = MeonSpringSolver(from: 0.0, to: -76.0, parameters: .dockRetract)
        let midRetract = retract.evaluate(at: 0.09)
        assertTrue(midRetract.value < -20.0 && midRetract.value > -70.0)
        assertTrue(midRetract.velocity < -80.0)

        let reversedExpand = MeonSpringSolver(
            from: midRetract.value,
            to: 0.0,
            initialVelocity: midRetract.velocity,
            parameters: .dockExpand
        )
        let reversalStart = reversedExpand.evaluate(at: 0.001)
        assertTrue(abs(reversalStart.value - midRetract.value) < 1.0, "Reversal must have zero positional jump")
        assertTrue(reversalStart.velocity < 0.0, "Initial momentum should smoothly cushion downward travel first")
        let reversalSettled = reversedExpand.evaluate(at: 0.90)
        assertEqual(reversalSettled.isSettled, true)
        assertEqual(reversalSettled.value, 0.0)

        // 3. Critically damped & overdamped regimes + Core Animation parameter mapping
        let critical = MeonSpringSolver(from: 100.0, to: 0.0, parameters: MeonSpringParameters(response: 0.25, dampingRatio: 1.0))
        assertEqual(critical.evaluate(at: 0.80).isSettled, true)
        let overdamped = MeonSpringSolver(from: 100.0, to: 0.0, parameters: MeonSpringParameters(response: 0.25, dampingRatio: 1.35))
        assertEqual(overdamped.evaluate(at: 0.95).isSettled, true)
        assertTrue(MeonSpringParameters.popoverExpand.caStiffness > 200.0)
        assertTrue(MeonSpringParameters.popoverExpand.caDamping > 15.0)

        // 4. Synchronized opacity dissolution reaches 0 cleanly before orderOut
        assertEqual(MeonSpringSolver.expandOpacity(startOpacity: 0.2, elapsed: 0.0), 0.2)
        assertEqual(MeonSpringSolver.expandOpacity(startOpacity: 0.2, elapsed: 0.20, fadeDuration: 0.18), 1.0)
        assertEqual(MeonSpringSolver.retractOpacity(startOpacity: 1.0, progressTowardHidden: 0.0), 1.0)
        assertEqual(MeonSpringSolver.retractOpacity(startOpacity: 1.0, progressTowardHidden: 0.95), 0.0)
    }

    static func testStackedDeckKinematicsContinuityAndBounds() {
        // 1. Safe bidirectional modulo wrap for forward auto-cycle and reverse trackpad scroll
        assertEqual(MeonStackedDeckKinematics.sessionIndex(forToken: 0, activeCount: 3), 0)
        assertEqual(MeonStackedDeckKinematics.sessionIndex(forToken: 4, activeCount: 3), 1)
        assertEqual(MeonStackedDeckKinematics.sessionIndex(forToken: -1, activeCount: 3), 2)
        assertEqual(MeonStackedDeckKinematics.sessionIndex(forToken: -4, activeCount: 3), 2)

        // 2. Visible token ordering (back-to-front) at rest and mid-transition
        assertEqual(MeonStackedDeckKinematics.visibleTokens(cursor: 0.0, activeCount: 1), [0])
        assertEqual(MeonStackedDeckKinematics.visibleTokens(cursor: 0.0, activeCount: 2), [1, 0])
        assertEqual(MeonStackedDeckKinematics.visibleTokens(cursor: 0.0, activeCount: 4), [2, 1, 0])
        assertEqual(MeonStackedDeckKinematics.visibleTokens(cursor: 0.35, activeCount: 3), [3, 2, 1, 0])

        // 3. C⁰ continuity across focal plane d = 0 (zero seam on subtle spring overshoot)
        let nearNeg = MeonStackedDeckKinematics.evaluatePose(depth: -0.0001, activeCount: 3)
        let atZero = MeonStackedDeckKinematics.evaluatePose(depth: 0.0, activeCount: 3)
        let nearPos = MeonStackedDeckKinematics.evaluatePose(depth: 0.0001, activeCount: 3)
        assertTrue(abs(nearNeg.yOffset - atZero.yOffset) < 0.01)
        assertTrue(abs(nearPos.yOffset - atZero.yOffset) < 0.01)
        assertTrue(abs(nearNeg.scale - atZero.scale) < 0.001)
        assertTrue(abs(nearPos.scale - atZero.scale) < 0.001)
        assertTrue(abs(nearNeg.opacity - 1.0) < 0.001 && abs(nearPos.opacity - 1.0) < 0.001)

        // 4. Clean dissolution at exit (d <= -0.72) and rear spawn (d == maxBack + 1)
        let exited = MeonStackedDeckKinematics.evaluatePose(depth: -0.73, activeCount: 3)
        assertEqual(exited.opacity, 0.0)
        let rearSpawn3 = MeonStackedDeckKinematics.evaluatePose(depth: 3.0, activeCount: 3)
        assertEqual(rearSpawn3.opacity, 0.0)
        let rearSpawn2 = MeonStackedDeckKinematics.evaluatePose(depth: 2.0, activeCount: 2)
        assertEqual(rearSpawn2.opacity, 0.0)

        // 5. Pixel geometry inside 54pt Dock bar (36pt stacked card, center = 27pt, bottom dot at 46..50pt)
        let p0 = MeonStackedDeckKinematics.evaluatePose(depth: 0.0, activeCount: 3)
        let p1 = MeonStackedDeckKinematics.evaluatePose(depth: 1.0, activeCount: 3)
        let p2 = MeonStackedDeckKinematics.evaluatePose(depth: 2.0, activeCount: 3)
        let top0 = 27.0 + p0.yOffset - 18.0 * p0.scale
        let bot0 = 27.0 + p0.yOffset + 18.0 * p0.scale
        let top1 = 27.0 + p1.yOffset - 18.0 * p1.scale
        let top2 = 27.0 + p2.yOffset - 18.0 * p2.scale
        assertTrue(bot0 <= 46.05, "Front card bottom (\(bot0)) must not collide with 46pt indicator dot")
        assertTrue((top0 - top1) >= 2.6 && (top0 - top1) <= 4.0, "Back card 1 lip step should be ~3pt, got \(top0 - top1)")
        assertTrue((top1 - top2) >= 2.0 && (top1 - top2) <= 3.5, "Back card 2 lip step should be ~2.5pt, got \(top1 - top2)")
        assertTrue(top2 >= 3.5, "Deepest resting lip (\(top2)) must leave clean headroom below 0pt Dock top rim")
        assertEqual(p1.contentOpacity, 0.0, "Back card text must stay hidden at rest")

        let hovered2 = MeonStackedDeckKinematics.evaluatePose(depth: 2.0, activeCount: 3, hoverFan: 1.0)
        let hoveredTop2 = 27.0 + hovered2.yOffset - 18.0 * hovered2.scale
        assertTrue(hoveredTop2 >= 2.2, "Hovered fan lip (\(hoveredTop2)) must remain inside 54pt Dock bar")
        assertTrue(hoveredTop2 < top2 - 1.0, "Hover should visibly fan back cards upward")
    }

    static func testActionMailMIMEAndUnsubscribeParsing() {
        // 1. Multi-chunk UTF-8 Base64 & Quoted-Printable RFC 2047 decoding
        let partA = Data("【示例餐饮".utf8).base64EncodedString()
        let partB = Data("电子发票】".utf8).base64EncodedString()
        let encodedSubj = "=?UTF-8?B?\(partA)?= =?UTF-8?B?\(partB)?="
        assertEqual(MeonMailMIMEParser.decodeRFC2047(encodedSubj), "【示例餐饮电子发票】")

        let jpB64 = Data("|ローチケ|抽選結果のお知らせ".utf8).base64EncodedString()
        let cleanJP = MeonMailMIMEParser.decodeRFC2047("=?UTF-8?B?\(jpB64)?=")
        assertEqual(cleanJP, "|ローチケ|抽選結果のお知らせ")

        let fromParsed = MeonMailMIMEParser.parseFromHeader("=?UTF-8?B?576O5Zui55S156Wo5bmz5Y+w?= <it_fapiao@meituan.com>")
        assertEqual(fromParsed.name, "美团电票平台")
        assertEqual(fromParsed.email, "it_fapiao@meituan.com")

        // 2. RFC 8058 One-Click vs Web-only unsubscribe
        let oneClick = MeonMailMIMEParser.parseUnsubscribeDirective(
            listUnsubscribe: "<mailto:unsub@trip.com>, <https://newsletter.trip.com/unsub?id=1>",
            listUnsubscribePost: "List-Unsubscribe=One-Click"
        )
        assertEqual(oneClick, .rfc8058OneClick(URL(string: "https://newsletter.trip.com/unsub?id=1")!))
        assertEqual(oneClick?.supportsSilentOneClick, true)

        let webOnly = MeonMailMIMEParser.parseUnsubscribeDirective(
            listUnsubscribe: "<https://eventgo.ca/unsubscribe?u=abc>",
            listUnsubscribePost: nil
        )
        assertEqual(webOnly, .webPage(URL(string: "https://eventgo.ca/unsubscribe?u=abc")!))
        assertEqual(webOnly?.supportsSilentOneClick, false)

        // 3. Multipart MIME with HTML links and PDF attachment
        let rawMIME = """
        --bound123
        Content-Type: text/html; charset="UTF-8"
        Content-Transfer-Encoding: quoted-printable

        <html><body><p>请点击激活账号</p><a href=3D"https://acme.example.com/verify?token=3Dxyz">确认邮箱</a></body></html>
        --bound123
        Content-Type: application/pdf; name="invoice_383.pdf"
        Content-Disposition: attachment; filename="invoice_383.pdf"
        Content-Transfer-Encoding: base64

        JVBERi0xLjQK
        --bound123--
        """
        let parsed = MeonMailMIMEParser.parseMIMEContent(
            rawBody: rawMIME,
            contentTypeHeader: #"multipart/mixed; boundary="bound123""#
        )
        assertTrue(parsed.plainText.contains("请点击激活账号"))
        assertEqual(parsed.links.first?.url, URL(string: "https://acme.example.com/verify?token=xyz"))
        assertEqual(parsed.pdfParts.count, 1)
        assertEqual(parsed.pdfParts.first?.filename, "invoice_383.pdf")
        assertEqual(parsed.pdfParts.first?.sectionID, "2")

        // 4. App Password whitespace stripping
        assertEqual(MeonActionMailConfig.sanitizeAppPassword("abcd efgh ijkl mnop\n"), "abcdefghijklmnop")
    }

    static func testActionMailFourLayerClassifierAndDeduplication() {
        let now = Date(timeIntervalSince1970: 1_797_520_000)

        let messages: [ActionMailRawMessage] = [
            // 1. Numeric OTP
            ActionMailRawMessage(
                uid: 101,
                senderName: "demo-auth",
                senderEmail: "auth@demo.example.com",
                subject: "[123456]示例登录验证码",
                bodyText: "您的登录验证码为 123456，5分钟内有效。",
                receivedAt: now.addingTimeInterval(-60)
            ),
            // 2. Alphanumeric temp login code
            ActionMailRawMessage(
                uid: 102,
                senderName: "demoapp",
                senderEmail: "no-reply@demoapp.example.com",
                subject: "Your demoapp temp login code is DemoToken123456",
                bodyText: "Use this code to sign in.",
                receivedAt: now.addingTimeInterval(-120)
            ),
            // 3. Magic Link activation
            ActionMailRawMessage(
                uid: 103,
                senderName: "Acme Cloud",
                senderEmail: "updates@acme.example.com",
                subject: "确认你的邮箱 · Acme Cloud",
                bodyText: "Click to confirm",
                extractedLinks: [ExtractedMailLink(label: "确认邮箱", url: URL(string: "https://acme.example.com/confirm?k=1")!)],
                receivedAt: now.addingTimeInterval(-300)
            ),
            // 4. Two Figma comments on the same file -> should collapse into 1 digest card with figma:// deep link
            ActionMailRawMessage(
                uid: 201,
                senderName: "Alex Chen via Figma",
                senderEmail: "comments-abc@email.figma.com",
                subject: "Alex Chen mentioned you in Acme_Design_System",
                bodyText: "@Meon check header spacing",
                extractedLinks: [ExtractedMailLink(label: "Open in Figma", url: URL(string: "https://www.figma.com/design/ExampleKey99/Acme_Design_System?node-id=1-2")!)],
                receivedAt: now.addingTimeInterval(-600)
            ),
            ActionMailRawMessage(
                uid: 202,
                senderName: "Figma",
                senderEmail: "comments-abc@email.figma.com",
                subject: "3 new comments in Acme_Design_System",
                bodyText: "More comments",
                extractedLinks: [ExtractedMailLink(label: "Open in Figma", url: URL(string: "https://www.figma.com/design/ExampleKey99/Acme_Design_System?node-id=1-3")!)],
                receivedAt: now.addingTimeInterval(-900)
            ),
            // 5. Figma Full Seat request -> paid seat warning
            ActionMailRawMessage(
                uid: 203,
                senderName: "Figma",
                senderEmail: "no-reply@email.figma.com",
                subject: "Reminder: Jordan Lee is requesting a Full seat",
                bodyText: "Approve seat upgrade",
                receivedAt: now.addingTimeInterval(-1200)
            ),
            // 6. Electronic Invoice -> Invoice drawer with extracted merchant & amount
            ActionMailRawMessage(
                uid: 301,
                senderName: "美团电票平台",
                senderEmail: "it_fapiao@meituan.com",
                subject: "【电子发票】示例餐饮管理有限公司（发票金额：383.40元）",
                bodyText: "请下载电子发票 PDF",
                pdfParts: [ActionMailPDFPart(sectionID: "2", filename: "fapiao.pdf")],
                receivedAt: now.addingTimeInterval(-3600)
            ),
            // 7. Taobao actionable return vs completed refund (completed refund must auto-mute!)
            ActionMailRawMessage(
                uid: 401,
                senderName: "淘宝网",
                senderEmail: "service@smtp.mail.taobao.com",
                subject: "卖家同意协议，需要您退货",
                bodyText: "请及时退货并填写物流单号",
                receivedAt: now.addingTimeInterval(-4000)
            ),
            ActionMailRawMessage(
                uid: 402,
                senderName: "淘宝网",
                senderEmail: "news@new.mail.taobao.com",
                subject: "极速退款成功请注意查收",
                bodyText: "退款已原路退回",
                receivedAt: now.addingTimeInterval(-4100)
            ),
            // 8. Terms of Service update -> auto-muted
            ActionMailRawMessage(
                uid: 501,
                senderName: "Figma",
                senderEmail: "support+notifications@figma.com",
                subject: "We’re updating Figma’s Terms of Service",
                bodyText: "Updated terms",
                receivedAt: now.addingTimeInterval(-5000)
            ),
            // 9. Travel / Concert lottery vs Travel marketing newsletter
            ActionMailRawMessage(
                uid: 601,
                senderName: "lt-mail",
                senderEmail: "lt-mail@l-tike.com",
                subject: "|ローチケ|抽選結果のお知らせ",
                bodyText: "Booking ID: LTK992817",
                receivedAt: now.addingTimeInterval(-6000)
            ),
            ActionMailRawMessage(
                uid: 602,
                senderName: "Trip.com",
                senderEmail: "trip.com@newsletter.trip.com",
                subject: "雙12第2週開始：免費預訂日韓酒店",
                bodyText: "Promo",
                receivedAt: now.addingTimeInterval(-6100),
                listUnsubscribeHeader: "<https://newsletter.trip.com/unsub>",
                listUnsubscribePostHeader: "List-Unsubscribe=One-Click"
            ),
        ]

        let snap = MeonActionMailClassifier.classify(messages: messages, now: now)

        assertEqual(snap.ephemeralCards.count, 3)
        assertEqual(snap.ephemeralCards[0].payload, .verificationCode(code: "123456"))
        assertEqual(snap.ephemeralCards[1].payload, .verificationCode(code: "DemoToken123456"))
        if case let .magicLink(url, _) = snap.ephemeralCards[2].payload {
            assertEqual(url.absoluteString, "https://acme.example.com/confirm?k=1")
        } else {
            assertTrue(false, "Expected magicLink payload")
        }

        // Decision cards: 1 Figma Full seat (critical) + 1 Taobao return (critical) + 1 collapsed Figma comment card (2 UIDs)
        assertEqual(snap.decisionCards.count, 3)
        assertTrue(snap.hasCriticalDecision)
        let figmaDigest = snap.decisionCards.first {
            if case .figmaCommentDigest = $0.kind { return true }
            return false
        }
        assertEqual(figmaDigest?.uids, [201, 202])
        if case let .figmaCommentDigest(fileName, actor, count, desktopURL, _) = figmaDigest?.kind {
            assertEqual(fileName, "Acme_Design_System")
            assertEqual(actor, "Alex Chen")
            assertEqual(count, 2)
            assertEqual(desktopURL?.scheme, "figma")
        } else {
            assertTrue(false, "Expected figmaCommentDigest")
        }

        // Invoice drawer
        assertEqual(snap.invoices.count, 1)
        assertEqual(snap.invoices.first?.merchant, "示例餐饮管理有限公司")
        assertEqual(snap.invoices.first?.amountText, "¥383.40")

        // Travel drawer (only l-tike lottery, NOT Trip.com newsletter!)
        assertEqual(snap.travelItems.count, 1)
        assertEqual(snap.travelItems.first?.referenceCode, "LTK992817")

        // Subscription drawer (Trip.com RFC 8058 One-Click)
        assertEqual(snap.subscriptionGroups.count, 1)
        assertEqual(snap.oneClickUnsubscribeGroups.count, 1)

        // Auto-muted noise (Taobao completed refund + Figma ToS update)
        assertEqual(snap.autoMutedItems.count, 2)

        // Dock badge ONLY counts ephemeral (3) + decision (3) = 6, ignoring invoices/travel/subs/noise!
        assertEqual(snap.dockActionBadgeCount, 6)
    }

    static func testActionMailFigmaTrackingLinkAndHistoricalAudit() {
        let now = Date(timeIntervalSince1970: 1_797_520_000)

        // 1. Real Figma email with click.figma.com tracking links (logo link first, "View in Figma" CTA second, unsubscribe last)
        let figmaLinks: [ExtractedMailLink] = [
            ExtractedMailLink(label: "", url: URL(string: "https://click.figma.com/ls/click?upn=logo123")!),
            ExtractedMailLink(label: "View in Figma", url: URL(string: "https://click.figma.com/ls/click?upn=targetCommentCTA")!),
            ExtractedMailLink(label: "Unsubscribe", url: URL(string: "https://click.figma.com/ls/click?upn=unsub999")!),
        ]
        let chosen = MeonActionMailClassifier.selectPrimaryFigmaActionURL(from: figmaLinks)
        assertEqual(chosen?.absoluteString, "https://click.figma.com/ls/click?upn=targetCommentCTA")

        let shareMsg = ActionMailRawMessage(
            uid: 9967,
            senderName: "Figma",
            senderEmail: "support+notifications@figma.com",
            subject: #"You can now view the "Acme_Design_System" file"#,
            bodyText: "Alex Chen left a comment",
            extractedLinks: figmaLinks,
            receivedAt: now.addingTimeInterval(-300)
        )
        let snap = MeonActionMailClassifier.classify(messages: [shareMsg], now: now)
        assertEqual(snap.decisionCards.count, 1)
        if case let .figmaCommentDigest(fileName, _, _, _, webURL) = snap.decisionCards.first?.kind {
            assertEqual(fileName, "Acme_Design_System")
            assertEqual(webURL?.absoluteString, "https://click.figma.com/ls/click?upn=targetCommentCTA")
        } else {
            assertTrue(false, "Expected figmaCommentDigest with View in Figma CTA URL")
        }

        // 2. OpenAI-compatible URL normalization & legacy JSON backward compatibility
        assertEqual(
            MeonActionMailConfig.resolveChatCompletionsURL(baseURL: "https://aihubmix.com/v1")?.absoluteString,
            "https://aihubmix.com/v1/chat/completions"
        )
        assertEqual(
            MeonActionMailConfig.resolveChatCompletionsURL(baseURL: "https://api.deepseek.com/")?.absoluteString,
            "https://api.deepseek.com/v1/chat/completions"
        )
        let legacyCfgJSON = #"{"accountEmail":"alice@example.com","enableGeminiEnrichment":false}"#.data(using: .utf8)!
        let migratedCfg = try? JSONDecoder().decode(MeonActionMailConfig.self, from: legacyCfgJSON)
        assertEqual(migratedCfg?.accountEmail, "alice@example.com")
        assertEqual(migratedCfg?.enableAIEnrichment, false)
        assertEqual(migratedCfg?.aiBaseURL, "https://aihubmix.com/v1")

        // 3. Full historical inbox audit separates 4 cleanup buckets while protecting invoices, travel & fresh items
        let historyCorpus: [ActionMailRawMessage] = [
            // Protected: electronic invoice
            ActionMailRawMessage(uid: 1, senderName: "美团电票", senderEmail: "it_fapiao@meituan.com", subject: "【电子发票】餐饮（发票金额：181.00元）", bodyText: "", receivedAt: now.addingTimeInterval(-90 * 86400)),
            // Protected: concert lottery result
            ActionMailRawMessage(uid: 2, senderName: "l-tike", senderEmail: "lt-mail@l-tike.com", subject: "|ローチケ|抽選結果のお知らせ", bodyText: "", receivedAt: now.addingTimeInterval(-200 * 86400)),
            // Protected: fresh OTP (< 24h)
            ActionMailRawMessage(uid: 3, senderName: "Acme Auth", senderEmail: "auth@acme.example.com", subject: "登录验证码 123456", bodyText: "", receivedAt: now.addingTimeInterval(-600)),
            // Bucket 1: Historical marketing
            ActionMailRawMessage(uid: 4, senderName: "Shutterstock", senderEmail: "shutterstock@e.shutterstock.com", subject: "您错过了太多！", bodyText: "", receivedAt: now.addingTimeInterval(-400 * 86400)),
            // Bucket 2: Expired OTP (> 24h)
            ActionMailRawMessage(uid: 5, senderName: "demo-auth", senderEmail: "auth@demo.example.com", subject: "[654321]示例登录验证码", bodyText: "", receivedAt: now.addingTimeInterval(-10 * 86400)),
            // Bucket 3: Terms update
            ActionMailRawMessage(uid: 6, senderName: "Dropbox", senderEmail: "no-reply@dropbox.com", subject: "服务条款及隐私政策更新", bodyText: "", receivedAt: now.addingTimeInterval(-30 * 86400)),
            // Bucket 4: Stale Figma comment (> 30d)
            ActionMailRawMessage(uid: 7, senderName: "Figma", senderEmail: "comments-old@email.figma.com", subject: "3 new comments in Mobile_App_3.0", bodyText: "", receivedAt: now.addingTimeInterval(-120 * 86400)),
        ]
        let audit = MeonActionMailClassifier.auditHistoricalInbox(messages: historyCorpus, now: now)
        assertEqual(audit.totalScanned, 7)
        assertEqual(audit.protectedCount, 3)
        assertEqual(audit.totalCleanableMessages, 4)
        assertEqual(audit.buckets.count, 4)
    }

    static func testFreeCrossZoneReorderWaveMagnificationAndMiMoThinking() {
        // 1. Free cross-zone movement & custom rank persistence across toggle off/on
        var cfg = MeonBarLayoutConfig.default
        cfg.moveWidget(.actionMail, to: .left, at: 1)
        assertEqual(cfg.leftWidgets, [.aiActivity, .actionMail, .aiQuota])
        assertEqual(cfg.rightWidgets, [.systemMonitor, .remoteSuite])

        cfg.reorderWidget(.aiQuota, relativeTo: .aiActivity, after: false)
        assertEqual(cfg.leftWidgets, [.aiQuota, .aiActivity, .actionMail])

        // Disabling and re-enabling preserves both custom Left side and exact rank index
        cfg.setWidget(.actionMail, enabled: false)
        assertEqual(cfg.leftWidgets, [.aiQuota, .aiActivity])
        assertEqual(cfg.zone(of: .actionMail), .left)
        cfg.setWidget(.actionMail, enabled: true)
        assertEqual(cfg.leftWidgets, [.aiQuota, .aiActivity, .actionMail])

        // 2. macOS native Dock raised-cosine wave magnification invariants
        let centers: [CGFloat] = [30, 72, 114, 156, 198]
        let poses = DockWaveMagnificationMath.evaluate(
            pointerX: 114,
            restCenters: centers,
            baseIconSize: 40,
            maxIconSize: 60,
            waveStrength: 1.0
        )
        assertEqual(poses.count, 5)
        // Hovered icon at index 2 hits exact peak 60/40 = 1.5x and sits fixed directly under cursor (offsetX == 0)
        assertTrue(abs(poses[2].scale - 1.5) < 0.001)
        assertTrue(abs(poses[2].offsetX) < 0.001)
        // Immediate neighbors magnify symmetrically and part outward without overlap
        assertTrue(poses[1].scale > 1.2 && poses[1].scale < 1.5)
        assertTrue(abs(poses[1].scale - poses[3].scale) < 0.001)
        assertTrue(poses[1].offsetX < -4.0)
        assertTrue(poses[3].offsetX > 4.0)
        assertTrue(abs(poses[1].offsetX + poses[3].offsetX) < 0.001)

        // Wide multi-window titled pill caps lateral scale cleanly
        let widePoses = DockWaveMagnificationMath.evaluate(
            pointerX: 140,
            restCenters: [40, 140],
            restWidths: [40, 160],
            baseIconSize: 40,
            maxIconSize: 60,
            waveStrength: 1.0
        )
        assertTrue(abs(widePoses[1].scale - 1.125) < 0.001)

        // 3. Xiaomi MiMo thinking disable detection & <think> block stripping
        assertTrue(MeonActionMailConfig.shouldDisableThinking(model: "mimo-v2.6-flash", baseURL: "https://aihubmix.com/v1"))
        assertTrue(MeonActionMailConfig.shouldDisableThinking(model: "custom-flash", baseURL: "https://api.xiaomimimo.com/v1"))
        assertTrue(!MeonActionMailConfig.shouldDisableThinking(model: "gpt-4o-mini", baseURL: "https://aihubmix.com/v1"))

        let rawThinkOutput = """
        <think>
        用户收到来自设计师的邮件，需要确认周四评审时间...
        </think>
        ```json
        {"category":"need_reply","summary":"确认周四设计稿评审时间","suggestedReplies":["好的，周四下午见"]}
        ```
        """
        let cleaned = MeonActionMailConfig.extractModelJSONObject(rawThinkOutput)
        let decodedAI = try? JSONDecoder().decode(ActionMailAIEnrichment.self, from: Data(cleaned.utf8))
        assertEqual(decodedAI?.category, .needReply)
        assertEqual(decodedAI?.summary, "确认周四设计稿评审时间")
    }

    static func testUnifiedSlotOrderExpandingWaveAndExtendedSysMonitor() {
        // 1. Unified Dock slot ordering across widgets, shelf, pinned folders, and Trash
        var cfg = MeonBarLayoutConfig.default
        assertEqual(cfg.leftSlotOrder, [.widget(.aiActivity), .widget(.aiQuota), .shelf])
        assertEqual(cfg.rightSlotOrder, [.widget(.actionMail), .widget(.systemMonitor), .widget(.remoteSuite), .trash])

        cfg.reconcilePinnedFolders(["/Users/demo/Downloads", "/Users/demo/Documents"], trashBeforeFoldersHint: false)
        assertEqual(
            cfg.rightSlotOrder,
            [
                .widget(.actionMail),
                .widget(.systemMonitor),
                .widget(.remoteSuite),
                .folder("/Users/demo/Downloads"),
                .folder("/Users/demo/Documents"),
                .trash,
            ]
        )

        // Move Shelf to Right (after ActionMail) and move Downloads folder to Left (before AIQuota)
        cfg.reorderSlot(.shelf, relativeTo: .widget(.actionMail), after: true)
        cfg.reorderSlot(.folder("/Users/demo/Downloads"), relativeTo: .widget(.aiQuota), after: false)
        assertEqual(
            cfg.leftSlotOrder,
            [.widget(.aiActivity), .folder("/Users/demo/Downloads"), .widget(.aiQuota)]
        )
        assertEqual(
            cfg.rightSlotOrder,
            [
                .widget(.actionMail),
                .shelf,
                .widget(.systemMonitor),
                .widget(.remoteSuite),
                .folder("/Users/demo/Documents"),
                .trash,
            ]
        )
        assertEqual(cfg.orderedFolderPaths, ["/Users/demo/Downloads", "/Users/demo/Documents"])

        // Round-trip JSON persistence preserves custom unified slots
        let encoded = try! JSONEncoder().encode(cfg)
        let roundTrip = try! JSONDecoder().decode(MeonBarLayoutConfig.self, from: encoded)
        assertEqual(roundTrip.leftSlotOrder, cfg.leftSlotOrder)
        assertEqual(roundTrip.rightSlotOrder, cfg.rightSlotOrder)

        // 2. Expanding strip wave magnification math (cursor fixed-point + zero-clipping expansion)
        let centers: [CGFloat] = [30, 72, 114, 156, 198]
        let exp = DockWaveMagnificationMath.evaluateExpandingStrip(
            pointerX: 114,
            restCenters: centers,
            baseIconSize: 40,
            maxIconSize: 60,
            waveStrength: 1.0
        )
        assertEqual(exp.poses.count, 5)
        assertTrue(exp.totalExpansion > 20.0)
        assertTrue(abs((exp.leftExpansion + exp.rightExpansion) - exp.totalExpansion) < 0.001)
        // Center hovered icon shifts inside leading-anchored strip by exactly `leftExpansion`,
        // so when the panel simultaneously shifts left by `-leftExpansion`, screen delta is 0.00!
        assertTrue(abs(exp.poses[2].offsetX - exp.leftExpansion) < 0.001)
        assertTrue(exp.poses[0].offsetX >= 0)
        assertTrue(exp.poses[4].offsetX <= exp.totalExpansion + 0.001)
        assertTrue(exp.cumulativeOffset(at: 93) > 0 && exp.cumulativeOffset(at: 93) < exp.totalExpansion)

        // 3. Extended system monitor telemetry parsing, rate/uptime formatting, and session proc updating
        assertEqual(MeonSystemMonitorParser.formatRate(0), "0 KB/s")
        assertEqual(MeonSystemMonitorParser.formatRate(512 * 1024), "512 KB/s")
        assertEqual(MeonSystemMonitorParser.formatRate(3.5 * 1_048_576), "3.5 MB/s")
        assertEqual(MeonSystemMonitorParser.formatUptime(30), "刚启动")
        assertEqual(MeonSystemMonitorParser.formatUptime(7_500), "2小时 5分")
        assertEqual(MeonSystemMonitorParser.formatUptime(180_000), "2天 2小时")

        let metricsObj: [String: Any] = [
            "chipName": "Apple M4 Max",
            "cpuCores": 16,
            "perfCores": 12,
            "effCores": 4,
            "uptimeSeconds": 180_000,
            "cpu": ["totalPercent": 36.5, "userPercent": 25.0, "sysPercent": 11.5, "loadAvg": [3.2, 2.8, 2.1], "tempC": 59.0],
            "gpu": ["totalPercent": 28.0, "rendererPercent": 21.0, "inUseMemBytes": 2_147_483_648, "tempC": 53.0],
            "memory": [
                "usedBytes": 24_000_000_000,
                "totalBytes": 36_000_000_000,
                "appBytes": 14_000_000_000,
                "wiredBytes": 6_000_000_000,
                "compressedBytes": 4_000_000_000,
                "cachedBytes": 5_000_000_000,
                "swapUsedBytes": 536_870_912,
                "swapTotalBytes": 2_147_483_648,
                "pressure": "normal",
            ],
            "disk": [
                "freeBytes": 220_000_000_000,
                "strictFreeBytes": 190_000_000_000,
                "purgeableBytes": 30_000_000_000,
                "systemBytes": 20_000_000_000,
                "totalBytes": 500_000_000_000,
                "usedPercent": 62.0,
            ],
            "network": ["rxBytesPerSec": 2_097_152.0, "txBytesPerSec": 262_144.0],
            "battery": ["present": true, "percent": 82, "healthPercent": 95, "cycleCount": 74, "tempC": 31.5, "chargeState": "obc-hold"],
            "power": ["systemWatts": 19.4, "adapterWatts": 96.0],
        ]
        let snap = MeonSystemMonitorParser.parseMetrics(jsonObject: metricsObj)
        assertTrue(snap != nil)
        assertEqual(snap?.perfCores, 12)
        assertEqual(snap?.effCores, 4)
        assertEqual(snap?.uptimeSeconds, 180_000)
        assertEqual(snap?.memAppBytes, 14_000_000_000)
        assertEqual(snap?.memWiredBytes, 6_000_000_000)
        assertEqual(snap?.memCachedBytes, 5_000_000_000)
        assertEqual(snap?.diskStrictFreeBytes, 190_000_000_000)
        assertEqual(snap?.diskPurgeableBytes, 30_000_000_000)
        assertEqual(snap?.diskSystemBytes, 20_000_000_000)
        assertEqual(snap?.batteryCycleCount, 74)
        let updated = snap!.updatingSessionProcs([
            SysSessionProcItem(
                conversationId: "c1",
                conversationTitle: "UI 巡检",
                runState: "running",
                label: "swift",
                command: "swift build",
                cpuPercent: 12.0,
                gpuPercent: 0,
                memBytes: 512_000_000,
                pids: [9999],
                canKill: true
            ),
        ])
        assertEqual(updated.perfCores, 12)
        assertEqual(updated.diskPurgeableBytes, 30_000_000_000)
        assertEqual(updated.sessionProcs.count, 1)
    }

    static func testWatchQuotaPayloadExportAndAccountMasking() {
        let now = Date(timeIntervalSince1970: 1_797_670_000)
        let reset5h = now.addingTimeInterval(2 * 3_600)
        let resetWeek = now.addingTimeInterval(3 * 86_400)
        let agy1 = AIProviderQuotaSnapshot(
            provider: .antigravity,
            accountLabel: "alice@example.com",
            planName: "Pro",
            windows: [
                AIQuotaWindow(id: "g-5h", label: "Gemini 5h", windowKind: "5h", remainingPercent: 64, resetAt: reset5h, groupKey: "gemini", groupTitle: "Gemini"),
                AIQuotaWindow(id: "g-wk", label: "Gemini 周限", windowKind: "weekly", remainingPercent: 72, resetAt: resetWeek, groupKey: "gemini", groupTitle: "Gemini"),
                AIQuotaWindow(id: "c-wk", label: "Claude/GPT 周限", windowKind: "weekly", remainingPercent: 85, resetAt: resetWeek, groupKey: "claude", groupTitle: "Claude/GPT"),
            ],
            usageSummary: AIUsageSummary(todayTokens: 420_000, thirtyDayTokens: 12_500_000, estimatedCostUSD30d: 9.8, requestCount30d: 31),
            resetCreditsAvailable: 2,
            observedAt: now,
            statusText: "已连接",
            isAvailable: true
        )
        let agy2 = AIProviderQuotaSnapshot(
            provider: .antigravity,
            accountLabel: "work.studio@company.com",
            planName: "Team",
            windows: [
                AIQuotaWindow(id: "g2-wk", label: "Gemini 周限", windowKind: "weekly", remainingPercent: 28, resetAt: resetWeek, groupKey: "gemini", groupTitle: "Gemini"),
            ],
            usageSummary: .empty,
            observedAt: now,
            statusText: "已连接",
            isAvailable: true,
            isSecondaryAccount: true
        )
        let cdx = AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: "alice@example.com",
            planName: "Plus",
            windows: [
                AIQuotaWindow(id: "cdx-5h", label: "Codex 5h", windowKind: "5h", remainingPercent: 41, resetAt: reset5h),
                AIQuotaWindow(id: "cdx-wk", label: "Codex 周限", windowKind: "weekly", remainingPercent: 55, resetAt: resetWeek),
            ],
            usageSummary: AIUsageSummary(todayTokens: 180_000, thirtyDayTokens: 6_100_000, estimatedCostUSD30d: 0, requestCount30d: 14),
            observedAt: now,
            statusText: "已同步",
            isAvailable: true
        )
        let sessions = [
            AgentSessionItem(id: "s1", provider: .antigravity, title: "实现腕表实时额度卡片", state: .running, updatedAt: now),
            AgentSessionItem(id: "s2", provider: .codex, title: "等待部署拍板", state: .waitingApproval, updatedAt: now.addingTimeInterval(-30)),
        ]

        let payload = MeonWatchQuotaPayload.build(
            visibleSnapshots: [agy1, cdx],
            allEnabledSnapshots: [agy1, agy2, cdx],
            primaryProvider: .antigravity,
            runningProviders: [.antigravity, .codex],
            aggregateTodayTokens: 600_000,
            aggregateThirtyDayTokens: 18_600_000,
            aggregateCostUSD30d: 9.8,
            sessions: sessions,
            hostName: "MacBook Pro 14",
            now: now
        )

        assertEqual(payload.schemaVersion, 1)
        assertEqual(payload.hostName, "MacBook Pro 14")
        assertEqual(payload.activeTaskCount, 1)
        assertEqual(payload.attentionTaskCount, 1)
        assertEqual(payload.activeTasks.first?.needsAttention, true)
        assertEqual(payload.providers.count, 3)
        assertEqual(payload.providers[0].isPrimary, true)
        assertEqual(payload.providers[0].accountHint, "alice")
        assertEqual(payload.providers[0].pools.count, 2)
        assertEqual(payload.providers[1].accountHint, nil)
        assertEqual(payload.providers[1].tier, "warning")
        assertEqual(payload.providers[2].accountHint, "work.studio")
        let encoded = String(data: (try? JSONEncoder().encode(payload)) ?? Data(), encoding: .utf8) ?? ""
        assertTrue(!encoded.contains("@example.com") && !encoded.contains("@company.com"), "Watch payload JSON must strip raw email domains")
    }

    static func testUURemoteSessionTracker() {
        var tracker = MeonUURemoteSessionTracker(disconnectDebounceTicks: 2)
        assertEqual(
            tracker.poll(probeConnected: false, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: false, rcDaemonOnline: true),
            []
        )
        assertEqual(
            tracker.poll(probeConnected: true, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: false, rcDaemonOnline: true),
            [.applyMainDisplay]
        )
        assertEqual(tracker.isConnected, true)
        assertEqual(tracker.ownsMainDisplayOverride, true)

        // Single disconnect blip does not restore yet
        assertEqual(
            tracker.poll(probeConnected: false, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: true, rcDaemonOnline: true),
            []
        )
        assertEqual(tracker.isConnected, true)

        // Second consecutive disconnect restores physical display
        assertEqual(
            tracker.poll(probeConnected: false, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: true, rcDaemonOnline: true),
            [.restoreMainDisplay]
        )
        assertEqual(tracker.isConnected, false)
        assertEqual(tracker.ownsMainDisplayOverride, false)

        // Adopts already-active RC Main Display mid-UU-session
        var adopted = MeonUURemoteSessionTracker(disconnectDebounceTicks: 1)
        assertEqual(
            adopted.poll(probeConnected: true, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: true, rcDaemonOnline: true),
            []
        )
        assertEqual(adopted.ownsMainDisplayOverride, true)
        assertEqual(
            adopted.poll(probeConnected: false, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: true, rcDaemonOnline: true),
            [.restoreMainDisplay]
        )

        // Manual restore suppresses re-apply within same session
        var manual = MeonUURemoteSessionTracker(disconnectDebounceTicks: 1)
        _ = manual.poll(probeConnected: true, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: false, rcDaemonOnline: true)
        manual.noteManualMainDisplayRestore()
        assertEqual(
            manual.poll(probeConnected: true, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 0, mainDisplayCanRestore: false, rcDaemonOnline: true),
            []
        )

        // Active Meonow session yields without conflict
        var yieldTracker = MeonUURemoteSessionTracker(disconnectDebounceTicks: 1)
        assertEqual(
            yieldTracker.poll(probeConnected: true, autoSwitchEnabled: true, hasExternalConflict: false, rcActiveSessions: 1, mainDisplayCanRestore: false, rcDaemonOnline: true),
            []
        )
    }
}
