import Foundation
import MeonBarModulesCore
import Testing

@Suite("MeonBarModulesCore Unit Tests")
struct MeonBarCoreSwiftTests {
    @Test("Multi-account Antigravity snapshot IDs are unique and workspace usage is single-counted")
    func multiAccountAntigravityIDUniquenessAndSingleUsage() {
        let multiJSON = """
        {
          "acct_1": {
            "email": "Primary@Example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 91.0},
              {"groupName": "Claude and GPT models", "bucketId": "3p-weekly", "window": "weekly", "remainingPercent": 72.0}
            ]
          },
          "acct_2": {
            "email": "Secondary@Example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 54.0}
            ]
          },
          "acct_3_duplicate_label": {
            "email": "primary@example.com",
            "observedAt": 1797223028392,
            "buckets": [
              {"groupName": "Gemini Models", "bucketId": "gemini-5h", "window": "5h", "remainingPercent": 33.0}
            ]
          }
        }
        """.data(using: .utf8)!

        let usage = AIUsageSummary(
            todayTokens: 84_000,
            thirtyDayTokens: 2_400_000,
            estimatedCostUSD30d: 9.75,
            requestCount30d: 26,
            dailyHistory: [AIDailyTokenBucket(dayKey: "2026-12-14", tokens: 84_000)]
        )

        let snapshots = MeonAIQuotaParser.parseAntigravityQuotaSnapshots(data: multiJSON, usageSummary: usage)
        #expect(snapshots.count == 3)
        #expect(Set(snapshots.map(\.id)).count == 3)
        #expect(snapshots[0].id == "antigravity:primary@example.com")
        #expect(snapshots[1].id == "antigravity:secondary@example.com")
        #expect(snapshots[2].id == "antigravity:primary@example.com#1")

        // Empty or whitespace accountLabel keeps bare provider.rawValue
        let emptyLabelSnap = AIProviderQuotaSnapshot(provider: .codex, accountLabel: "  ")
        #expect(emptyLabelSnap.id == "codex")

        // Global workspace usageSummary must only be credited once on the primary snapshot
        #expect(!snapshots[0].isSecondaryAccount)
        #expect(snapshots[1].isSecondaryAccount)
        #expect(snapshots[2].isSecondaryAccount)
        #expect(snapshots[0].usageSummary.todayTokens == 84_000)
        #expect(snapshots[1].usageSummary == .empty)
        #expect(snapshots[2].usageSummary == .empty)
        #expect(snapshots.reduce(0) { $0 + $1.usageSummary.todayTokens } == 84_000)
        #expect(snapshots.reduce(0) { $0 + $1.usageSummary.thirtyDayTokens } == 2_400_000)
        #expect(abs(snapshots.reduce(0.0) { $0 + $1.usageSummary.estimatedCostUSD30d } - 9.75) < 0.001)
    }

    @Test("QuotaView Codex usage cache buckets UTC midnight dates accurately across non-UTC local timezones")
    func utcMidnightQuotaViewCodexUsageCacheBucketing() throws {
        // 2026-12-14T08:40:23Z falls on 2026-12-14 in UTC-8, UTC-5, UTC, and UTC+8
        let now = Date(timeIntervalSinceReferenceDate: 818_930_423.0)
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        let todayUTCRef = utcCal.startOfDay(for: now).timeIntervalSinceReferenceDate
        let twoDaysAgoUTCRef = todayUTCRef - 2 * 86_400.0
        let fortyDaysAgoUTCRef = todayUTCRef - 40 * 86_400.0
        let reset5hRef = now.addingTimeInterval(5_400).timeIntervalSinceReferenceDate
        let resetWeekRef = now.addingTimeInterval(4 * 86_400).timeIntervalSinceReferenceDate

        let cacheJSON = """
        {
          "quotas": {
            "acct-1": {
              "planType": "pro",
              "lastUpdatedAt": \(now.timeIntervalSinceReferenceDate),
              "quotaWindows": [
                {"id": "codex.rateWindow.primary", "windowDurationMinutes": 300, "remainingPercent": 82, "resetsAt": \(reset5hRef)},
                {"id": "codex.rateWindow.secondary", "windowDurationMinutes": 10080, "remainingPercent": 64, "resetsAt": \(resetWeekRef)}
              ]
            }
          },
          "accounts": {
            "acct-1": {
              "lifetime": 194891910,
              "days": [
                {"date": \(fortyDaysAgoUTCRef), "tokens": 500000},
                {"date": \(twoDaysAgoUTCRef), "tokens": 13477669},
                {"date": \(todayUTCRef), "tokens": 332315}
              ]
            }
          }
        }
        """.data(using: .utf8)!

        for offsetHours in [-8, -5, 0, 8, 9] {
            var localCal = Calendar(identifier: .gregorian)
            localCal.timeZone = try #require(TimeZone(secondsFromGMT: offsetHours * 3600))
            let snap = try #require(
                MeonAIQuotaParser.parseQuotaViewCodexUsageCache(
                    data: cacheJSON,
                    accountLabel: "user@example.com",
                    now: now,
                    calendar: localCal
                )
            )
            #expect(snap.id == "codex:user@example.com")
            #expect(snap.planName == "Pro")
            #expect(snap.usageSummary.todayTokens == 332_315)
            #expect(snap.usageSummary.thirtyDayTokens == 13_477_669 + 332_315)
            #expect(snap.usageSummary.dailyHistory.count == 98)
            #expect(snap.usageSummary.dailyHistory.last?.dayKey == "2026-12-14")
            #expect(snap.usageSummary.dailyHistory.last?.tokens == 332_315)
        }
    }

    @Test("Codex zero transcriptByteCount prevents 1 new session from admitting silent historical sessions")
    func codexAdmissionIsolationAndStaleSocketExpiration() {
        let launch = Date(timeIntervalSince1970: 1_800_000_000)
        var tracker = MeonSessionAdmissionTracker(launchDate: launch)

        let historical: [MeonObservedSessionCandidate] = (1...15).map { idx in
            let ts = launch.addingTimeInterval(-Double(idx) * 3600.0)
            let item = AgentSessionItem(
                id: "codex:old-\(idx)",
                provider: .codex,
                title: "Historical Codex \(idx)",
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

        // Baseline pass admits nothing when all 15 historical sessions are quiet
        #expect(tracker.reconcile(candidates: historical, liveSocketSessions: [:], now: launch).isEmpty)

        // One new Codex session arrives; historical candidates retain transcriptByteCount == 0
        let newCandidate = MeonObservedSessionCandidate(
            item: AgentSessionItem(
                id: "codex:fresh-1",
                provider: .codex,
                title: "Fresh Codex Task",
                state: .running,
                updatedAt: launch.addingTimeInterval(8)
            ),
            isActivelyRunningNow: true,
            activityWatermark: launch.addingTimeInterval(8),
            transcriptByteCount: 0
        )

        let admitted = tracker.reconcile(
            candidates: [newCandidate] + historical,
            liveSocketSessions: [:],
            now: launch.addingTimeInterval(8)
        )
        #expect(admitted.map(\.id) == ["codex:fresh-1"])

        // Stale socket-only .running session expires after 15 minutes without updates
        let sockSession = AgentSessionItem(
            id: "claude:sock-99",
            provider: .claude,
            title: "Claude CLI",
            state: .running,
            updatedAt: launch.addingTimeInterval(20)
        )
        let activeAt10m = tracker.reconcile(
            candidates: historical,
            liveSocketSessions: ["claude:sock-99": sockSession],
            now: launch.addingTimeInterval(20 + 10 * 60)
        )
        #expect(activeAt10m.map(\.id) == ["claude:sock-99"])

        let expiredAt16m = tracker.reconcile(
            candidates: historical,
            liveSocketSessions: ["claude:sock-99": sockSession],
            now: launch.addingTimeInterval(20 + 16 * 60)
        )
        #expect(expiredAt16m.isEmpty)
    }

    @Test("parseISO8601Fast rejects trailing garbage and invalid calendar dates")
    func parseISO8601FastValidation() throws {
        let validFrac = try #require(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15.125Z"))
        let validOffset = try #require(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T16:30:15.125+08:00"))
        #expect(abs(validFrac.timeIntervalSince(validOffset)) < 0.002)

        // Valid leap year Feb 29
        #expect(MeonAgentActivityParser.parseISO8601Fast("2024-02-29T23:59:59Z") != nil)

        // Invalid calendar overflow dates
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-02-31T08:30:15Z") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-02-29T08:30:15Z") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-11-31T00:00:00Z") == nil)

        // Trailing garbage or truncated timezone / fraction
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15Z-extra") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15+08:00junk") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15.Z") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15+08:") == nil)
        #expect(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T08:30:15") == nil)
    }

    @Test("MeonBarLayoutConfig deduplicates widgets across zones and evaluates agent enablement")
    func layoutConfigZoneDeduplicationAndAgentEnablement() throws {
        let json = #"""
        {
          "leftWidgets": ["aiActivity", "remoteSuite", "aiActivity", "aiQuota"],
          "rightWidgets": ["aiQuota", "systemMonitor", "remoteSuite", "systemMonitor"],
          "enabledAgentIDs": ["antigravity", "claudeCode", "openCode", "antigravity"],
          "inlineApprovalAgentIDs": ["antigravity", "cursor", "claudeCode"]
        }
        """#.data(using: .utf8)!

        let cfg = try JSONDecoder().decode(MeonBarLayoutConfig.self, from: json)
        #expect(cfg.leftWidgets == [.aiActivity, .remoteSuite, .aiQuota])
        #expect(cfg.rightWidgets == [.systemMonitor])
        #expect(Set(cfg.leftWidgets).isDisjoint(with: Set(cfg.rightWidgets)))
        #expect(cfg.enabledAgentIDs == ["antigravity", "claudeCode", "openCode"])

        #expect(cfg.isAgentEnabled(id: "antigravity"))
        #expect(cfg.isAgentEnabled(id: "claudeCode"))
        #expect(cfg.isAgentEnabled(id: "claude"))
        #expect(cfg.isAgentEnabled(provider: .openCode))
        #expect(!cfg.isAgentEnabled(id: "codex"))
        #expect(!cfg.isAgentEnabled(provider: .codex))

        #expect(cfg.isInlineApprovalEnabled(id: "antigravity"))
        #expect(cfg.isInlineApprovalEnabled(id: "claude"))
        #expect(!cfg.isInlineApprovalEnabled(id: "cursor"))
        #expect(!cfg.isInlineApprovalEnabled(id: "codex"))

        // Provider filter honors enabledProviders and keeps connected offline providers visible
        let allSnaps = [
            AIProviderQuotaSnapshot(provider: .antigravity, isAvailable: true),
            AIProviderQuotaSnapshot(provider: .codex, isAvailable: true),
            AIProviderQuotaSnapshot(provider: .claude, isAvailable: true),
            AIProviderQuotaSnapshot(provider: .cursor, isAvailable: false),
        ]
        let filtered = MeonAIQuotaFilter.visibleConnectedSnapshots(
            all: allSnaps,
            runningProviders: [.antigravity],
            primaryProvider: .codex,
            enabledProviders: [.antigravity, .claude, .cursor]
        )
        #expect(filtered.map(\.provider) == [.antigravity, .claude])
    }

    @Test("Transcript tail parser resets detail on USER_INPUT, tracks compacted tokens, and measures sub-second tok/s")
    func transcriptTailCompactionAndDetailReset() throws {
        let log = """
        {"type":"USER_INPUT","created_at":"2026-12-14T06:00:00Z","content":"turn 1"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T06:00:01Z","model":"gemini-2.5-pro","input_tokens":150000,"cache_read_tokens":50000,"output_tokens":500,"content":"Turn 1 old summary"}
        {"type":"USER_INPUT","created_at":"2026-12-14T06:05:00Z","content":"turn 2 after compact"}
        {"type":"PLANNER_RESPONSE","created_at":"2026-12-14T06:05:01.000Z","model":"gemini-2.5-pro","input_tokens":20000,"cache_read_tokens":5000,"output_tokens":50,"tool_calls":[{"name":"read_file","arguments":"{}"}]}
        {"type":"GENERIC","created_at":"2026-12-14T06:05:01.500Z","content":"ok"}
        """
        let metrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(jsonlText: log, isRunningHint: true)
        #expect(metrics.totalTokens == 25_050)
        #expect(metrics.detail == "调用 read_file")
        let rate = try #require(metrics.outputRateTokPerSec)
        #expect(abs(rate - 100.0) < 0.5)

        // Bare USER_INPUT at start of new turn clears stale previous-turn detail
        let newTurnOnly = log + "\n" + #"{"type":"USER_INPUT","created_at":"2026-12-14T06:06:00Z","content":"turn 3"}"#
        let resetMetrics = MeonAgentActivityParser.parseAntigravityTranscriptTail(jsonlText: newTurnOnly, isRunningHint: true)
        #expect(resetMetrics.detail == nil)
        #expect(resetMetrics.inferredState == .thinking)
    }

    @Test("Codex telemetry date windowing, protected process names, and RemoteSuite disconnect migration")
    func codexWindowingProtectedProcsAndRemoteSuiteMigration() throws {
        let now = try #require(MeonAgentActivityParser.parseISO8601Fast("2026-12-14T15:00:00Z"))
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        let jsonl = """
        {"timestamp":"2026-12-10T04:00:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":54321}},"rate_limits":{"plan_type":"plus","primary":{"used_percent":10.0,"resets_at":1797240000}}}}
        """
        let snap = try #require(MeonAIQuotaParser.parseCodexSessionTelemetry(jsonlText: jsonl, now: now, calendar: utcCal))
        #expect(snap.usageSummary.todayTokens == 0)
        #expect(snap.usageSummary.thirtyDayTokens == 54_321)

        // Protected process names cannot be killed
        for protectedName in ["MeonBar", "Tungsten Edge", "钨极", "Dock", "Finder", "sys-monitor", "display-guard", "virtual-display", "remote-control"] {
            #expect(MeonSystemMonitorParser.isProtectedProcessName(protectedName))
        }
        let parsedSys = try #require(MeonSystemMonitorParser.parseMetrics(jsonObject: [
            "topCpu": [["name": "MeonBar", "cpuPercent": Double.nan, "gpuPercent": Double.infinity, "memBytes": 1024, "pids": [99], "canKill": true]]
        ]))
        #expect(parsedSys.topCpu.first?.canKill == false)
        #expect(parsedSys.topCpu.first?.cpuPercent == 0)

        // RemoteSuiteConfig legacy "disconnect" migrates to "soft-disconnect"
        let legacyRemote = #"{"blackoutMode":"disconnect","autoSleepEnabled":true}"#.data(using: .utf8)!
        let decodedRemote = try JSONDecoder().decode(RemoteSuiteConfig.self, from: legacyRemote)
        #expect(decodedRemote.blackoutMode == "soft-disconnect")
    }

    @Test("Dock quota tile displays only the primary agent's primary quota pool (Gemini for Antigravity, never Claude/GPT)")
    func dockTileDisplaysOnlyPrimaryModelPoolForAgent() throws {
        let now = Date(timeIntervalSince1970: 1_797_518_315)
        let agyJSON = """
        {
          "acct": {
            "email": "user@example.com",
            "observedAt": 1797518315663,
            "groups": [
              {
                "displayName": "Claude and GPT models",
                "buckets": [
                  {"bucketId": "3p-weekly", "window": "weekly", "remainingPercent": 0, "resetTimeMs": 1798040600000}
                ]
              },
              {
                "displayName": "Gemini Models",
                "buckets": [
                  {"bucketId": "gemini-weekly", "window": "weekly", "remainingPercent": 62.0, "resetTimeMs": 1797691115000},
                  {"bucketId": "gemini-5h", "window": "5h", "remainingPercent": 96.7, "resetTimeMs": 1797532391000}
                ]
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let snap = try #require(
            MeonAIQuotaParser.resolveActiveAntigravitySnapshot(snapshotsData: agyJSON, timelineData: nil)
        )
        let tile = snap.quotaTileVisual(now: now)
        #expect(tile.provider == .antigravity)
        #expect(tile.tier == .healthy)
        #expect(tile.primaryText == "62%")
        #expect(tile.secondaryText == "2d")
        #expect(snap.worstAlertLevel == .normal)
        #expect(snap.quotaModelGroups.map { $0.title ?? "" } == ["Gemini", "Claude/GPT"])
    }

    @Test("ActionMail classifier separates OTP/MagicLink, collapses Figma file comments, extracts invoices, and mutes ToS/refunds")
    func actionMailClassifierEndToEnd() throws {
        let now = Date(timeIntervalSince1970: 1_797_520_000)
        let messages = [
            ActionMailRawMessage(
                uid: 11,
                senderName: "Acme HR",
                senderEmail: "hr@acme.example.com",
                subject: "Acme Portal 登录验证码",
                bodyText: "您的验证码：492018",
                receivedAt: now.addingTimeInterval(-30)
            ),
            ActionMailRawMessage(
                uid: 12,
                senderName: "百旺金穗云",
                senderEmail: "pdfts@fzt.shbwdzfp.com",
                subject: "您收到一张【示例餐饮管理有限公司】开具的发票【发票号码: 00000000000000000001】",
                bodyText: "价税合计：¥194.00",
                extractedLinks: [ExtractedMailLink(label: "下载PDF", url: URL(string: "https://shbwdzfp.com/dl.pdf")!)],
                receivedAt: now.addingTimeInterval(-600)
            ),
            ActionMailRawMessage(
                uid: 13,
                senderName: "Google Play",
                senderEmail: "googleplay-noreply@google.com",
                subject: "《Google Play 服务条款》更新",
                bodyText: "条款更新通知",
                receivedAt: now.addingTimeInterval(-1200)
            ),
        ]

        let snap = MeonActionMailClassifier.classify(messages: messages, now: now)
        #expect(snap.ephemeralCards.count == 1)
        #expect(snap.ephemeralCards.first?.payload == .verificationCode(code: "492018"))
        #expect(snap.invoices.count == 1)
        #expect(snap.invoices.first?.merchant == "示例餐饮管理有限公司")
        #expect(snap.invoices.first?.amountText == "¥194.00")
        #expect(snap.invoices.first?.invoiceNumber == "00000000000000000001")
        #expect(snap.autoMutedItems.count == 1)
        #expect(snap.dockActionBadgeCount == 1)
        #expect(MeonWidgetID.actionMail.zone == .right)
    }
}
