import AppKit
import Combine
import Foundation
import MeonBarModulesCore
import SQLite3

@MainActor
final class MeonSystemMonitorStore: ObservableObject {
    @Published private(set) var snapshot: SysMonitorSnapshot = .empty
    @Published private(set) var isConnected = false
    @Published private(set) var lastNotice: String?
    @Published private(set) var lastError: String?

    private final class TitleLookupCache: @unchecked Sendable {
        private let lock = NSLock()
        private var codexModifiedAt: Date?
        private var codexByteCount: UInt64 = 0
        private var codexTitlesByID: [String: String] = [:]
        private var negativeUntilByID: [String: Date] = [:]

        func filterNegative(ids: Set<String>, now: Date = Date()) -> Set<String> {
            lock.lock()
            defer { lock.unlock() }
            return ids.filter { cid in
                guard let until = negativeUntilByID[cid.lowercased()] else { return true }
                if now >= until {
                    negativeUntilByID.removeValue(forKey: cid.lowercased())
                    return true
                }
                return false
            }
        }

        func recordNegative(ids: Set<String>, ttl: TimeInterval = 60.0, now: Date = Date()) {
            guard !ids.isEmpty else { return }
            lock.lock()
            defer { lock.unlock() }
            if negativeUntilByID.count > 256 {
                negativeUntilByID = negativeUntilByID.filter { $0.value > now }
            }
            let exp = now.addingTimeInterval(ttl)
            for id in ids {
                negativeUntilByID[id.lowercased()] = exp
            }
        }

        func clearNegative(id: String) {
            lock.lock()
            defer { lock.unlock() }
            negativeUntilByID.removeValue(forKey: id.lowercased())
        }

        func codexTitles(codexURL: URL) -> [String: String] {
            let fm = FileManager.default
            guard let attrs = try? fm.attributesOfItem(atPath: codexURL.path) else {
                return [:]
            }
            let mod = attrs[.modificationDate] as? Date
            let bytes = (attrs[.size] as? NSNumber)?.uint64Value ?? 0

            lock.lock()
            if mod != nil, mod == codexModifiedAt, bytes == codexByteCount {
                let hit = codexTitlesByID
                lock.unlock()
                return hit
            }
            lock.unlock()

            guard let text = try? String(contentsOf: codexURL, encoding: .utf8) else {
                return [:]
            }
            var parsed: [String: String] = [:]
            for line in text.split(whereSeparator: \.isNewline) {
                guard let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let cid = (obj["id"] as? String)?.lowercased(),
                      !cid.isEmpty,
                      let name = (obj["thread_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty else { continue }
                parsed[cid] = name
            }

            lock.lock()
            codexModifiedAt = mod
            codexByteCount = bytes
            codexTitlesByID = parsed
            lock.unlock()
            return parsed
        }
    }

    nonisolated private static let titleLookupCache = TitleLookupCache()

    private var helper: MeonJSONLHelperProcess?
    private var sessionTitleCache: [String: String] = [:]
    private var noticeDismissTask: Task<Void, Never>?
    private var isProbing = false
    private var wantsDaemon = false

    func start(spawnDaemon: Bool = true) {
        wantsDaemon = spawnDaemon
        if spawnDaemon {
            launchDaemon()
        } else {
            probeOnce()
        }
    }

    func stop() {
        wantsDaemon = false
        noticeDismissTask?.cancel()
        noticeDismissTask = nil
        helper?.stop()
        helper = nil
        isConnected = false
    }

    func probeOnce() {
        guard !isProbing else { return }
        guard let url = MeonHelperLocator.binaryURL(named: "sys-monitor") else {
            lastError = "未找到 sys-monitor 助手"
            return
        }
        isProbing = true
        let parentPID = ProcessInfo.processInfo.processIdentifier
        let cachedKeys = Set(sessionTitleCache.keys)
        Task.detached(priority: .utility) {
            let data = MeonHelperProcess.runBoundedProbe(
                url: url,
                arguments: ["--probe", "--parent-pid", "\(parentPID)"],
                timeout: 4.0
            )
            let parsed: SysMonitorSnapshot? = {
                guard let data,
                      let line = data.split(separator: 0x0A).first.map({ Data($0) }),
                      let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
                    return nil
                }
                return MeonSystemMonitorParser.parseMetrics(jsonObject: obj)
            }()

            var resolvedTitles: [String: String] = [:]
            if let parsed {
                let rawUnresolved = Set(
                    parsed.sessionProcs
                        .map { $0.conversationId.lowercased() }
                        .filter { !$0.isEmpty && !cachedKeys.contains($0) }
                )
                let dueUnresolved = Self.titleLookupCache.filterNegative(ids: rawUnresolved)
                if !dueUnresolved.isEmpty {
                    resolvedTitles = Self.resolveConversationTitles(ids: dueUnresolved)
                }
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isProbing = false
                guard let parsed else { return }
                for (k, v) in resolvedTitles { self.sessionTitleCache[k] = v }
                self.applySnapshot(parsed)
            }
        }
    }

    func refreshNow() {
        if let helper, helper.isRunning {
            helper.send(["cmd": "probe"])
        } else if wantsDaemon {
            launchDaemon()
        } else {
            probeOnce()
        }
    }

    func seedPreviewTelemetryIfEmpty() {
        guard snapshot.cpuTempC == nil && snapshot.cpuPercent == 0 else { return }
        snapshot = SysMonitorSnapshot(
            chipName: snapshot.chipName.isEmpty ? "Apple M4 Max" : snapshot.chipName,
            cpuCores: 16,
            perfCores: 12,
            effCores: 4,
            uptimeSeconds: 318_420,
            cpuPercent: 38,
            cpuUserPercent: 27,
            cpuSysPercent: 11,
            loadAverage: [3.42, 2.86, 2.51],
            cpuTempC: 61,
            gpuTempC: 54,
            gpuPercent: 32,
            gpuRendererPercent: 23,
            gpuMemUsedBytes: 2_684_354_560,
            fanRPMs: [1840],
            systemWatts: 21.8,
            adapterWatts: 96.0,
            memUsedBytes: 24_696_061_952,
            memTotalBytes: 38_654_705_664,
            memAppBytes: 14_817_637_171,
            memWiredBytes: 6_442_450_944,
            memCompressedBytes: 3_435_973_837,
            memCachedBytes: 5_153_960_755,
            swapUsedBytes: 536_870_912,
            swapTotalBytes: 2_147_483_648,
            memPressure: "normal",
            diskFreeBytes: 214_800_000_000,
            diskStrictFreeBytes: 186_400_000_000,
            diskPurgeableBytes: 28_400_000_000,
            diskSystemBytes: 21_600_000_000,
            diskTotalBytes: 494_384_795_648,
            diskUsedPercent: 62,
            netRxBytesPerSec: 3_460_300,
            netTxBytesPerSec: 286_720,
            batteryPresent: true,
            batteryPercent: 80,
            batteryHealthPercent: 94,
            batteryCycleCount: 86,
            batteryTempC: 32.4,
            chargeState: "obc-hold",
            topCpu: snapshot.topCpu.isEmpty ? [
                SysProcessItem(name: "Antigravity", cpuPercent: 18.4, gpuPercent: 6.2, memBytes: 2_362_232_012, pids: [4120], canKill: true),
                SysProcessItem(name: "Figma", cpuPercent: 11.2, gpuPercent: 14.5, memBytes: 3_113_851_289, pids: [3892], canKill: true),
                SysProcessItem(name: "Google Chrome", cpuPercent: 6.8, gpuPercent: 3.1, memBytes: 4_187_593_113, pids: [2910], canKill: true),
                SysProcessItem(name: "WindowServer", cpuPercent: 4.9, gpuPercent: 8.4, memBytes: 912_261_120, pids: [418], canKill: false),
            ] : snapshot.topCpu,
            topMem: snapshot.topMem.isEmpty ? [
                SysProcessItem(name: "Google Chrome", cpuPercent: 6.8, gpuPercent: 3.1, memBytes: 4_187_593_113, pids: [2910], canKill: true),
                SysProcessItem(name: "Figma", cpuPercent: 11.2, gpuPercent: 14.5, memBytes: 3_113_851_289, pids: [3892], canKill: true),
                SysProcessItem(name: "Antigravity", cpuPercent: 18.4, gpuPercent: 6.2, memBytes: 2_362_232_012, pids: [4120], canKill: true),
                SysProcessItem(name: "WeChat", cpuPercent: 1.4, gpuPercent: 0.4, memBytes: 1_288_490_188, pids: [3105], canKill: true),
            ] : snapshot.topMem,
            sessionProcs: snapshot.sessionProcs
        )
    }

    func forceQuitGroup(_ group: SysProcessItem) {
        forceQuit(item: group)
    }

    func forceQuit(item: SysProcessItem) {
        guard item.canKill,
              !MeonSystemMonitorParser.isProtectedProcessName(item.name) else {
            setNotice("受保护的系统或核心进程，禁止强退")
            return
        }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let targetPIDs = item.pids.filter { $0 > 1 && $0 != selfPID }
        guard !targetPIDs.isEmpty else { return }
        if helper == nil && wantsDaemon {
            launchDaemon()
        }
        helper?.send([
            "cmd": "force-quit",
            "name": item.name,
            "pids": targetPIDs.map { Int($0) },
        ])
    }

    func killSessionProc(_ item: SysSessionProcItem) {
        guard item.canKill,
              !MeonSystemMonitorParser.isProtectedProcessName(item.label) else {
            setNotice("受保护的进程，禁止关闭")
            return
        }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let targetPIDs = item.pids.filter { $0 > 1 && $0 != selfPID }
        guard !targetPIDs.isEmpty else { return }
        if helper == nil && wantsDaemon {
            launchDaemon()
        }
        helper?.send([
            "cmd": "kill-session-proc",
            "conversationId": item.conversationId,
            "pids": targetPIDs.map { Int($0) },
            "label": item.label,
        ])
    }

    private func launchDaemon() {
        if let existing = helper, !existing.isRunning {
            helper = nil
        }
        guard helper == nil, let url = MeonHelperLocator.binaryURL(named: "sys-monitor") else {
            if helper == nil { lastError = "未找到 sys-monitor 助手" }
            return
        }
        let pid = ProcessInfo.processInfo.processIdentifier
        let proc = MeonJSONLHelperProcess(
            binaryURL: url,
            arguments: ["--daemon", "--parent-pid", "\(pid)", "--interval", "8", "--menubar", "0"]
        )
        proc.onMessage = { [weak self] obj in
            Task { @MainActor [weak self] in
                self?.handleMessage(obj)
            }
        }
        proc.onTermination = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.helper === proc {
                    self.helper = nil
                }
                self.isConnected = false
            }
        }
        if proc.start() {
            helper = proc
            isConnected = true
        } else {
            lastError = "启动 sys-monitor 失败"
        }
    }

    private func handleMessage(_ obj: [String: Any]) {
        let type = obj["type"] as? String ?? ""
        if type == "metrics" || obj["cpu"] != nil {
            if let parsed = MeonSystemMonitorParser.parseMetrics(jsonObject: obj) {
                applySnapshot(parsed)
                isConnected = true
                lastError = nil

                let uncached = Set(
                    parsed.sessionProcs
                        .filter { $0.conversationTitle.isEmpty && !$0.conversationId.isEmpty }
                        .map { $0.conversationId.lowercased() }
                        .filter { sessionTitleCache[$0] == nil }
                )
                let dueLookup = Self.titleLookupCache.filterNegative(ids: uncached)
                if !dueLookup.isEmpty {
                    Task.detached(priority: .utility) {
                        let resolved = Self.resolveConversationTitles(ids: dueLookup)
                        guard !resolved.isEmpty else { return }
                        await MainActor.run { [weak self] in
                            guard let self else { return }
                            for (k, v) in resolved { self.sessionTitleCache[k] = v }
                            self.applySnapshot(self.snapshot)
                        }
                    }
                }
            }
        } else if type == "force-quit-result" || type == "session-kill-result" {
            let ok = (obj["ok"] as? Bool) ?? false
            let msg = (obj["message"] as? String) ?? (obj["error"] as? String) ?? (ok ? "操作完成" : "操作失败")
            setNotice(msg)
            if ok { refreshNow() }
        }
    }

    private func setNotice(_ message: String, durationSeconds: Double = 3.5) {
        noticeDismissTask?.cancel()
        lastNotice = message
        noticeDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self, self.lastNotice == message else { return }
            self.lastNotice = nil
        }
    }

    private func applySnapshot(_ raw: SysMonitorSnapshot) {
        let updatedProcs = raw.sessionProcs.map { proc -> SysSessionProcItem in
            var copy = proc
            let lower = copy.conversationId.lowercased()
            if !lower.isEmpty, let cached = sessionTitleCache[lower] {
                copy.conversationTitle = cached
            } else if copy.conversationTitle.isEmpty && !copy.conversationId.isEmpty {
                copy.conversationTitle = "未命名会话 (\(copy.conversationId.prefix(8)))"
            }
            return copy
        }
        let enriched = raw.updatingSessionProcs(updatedProcs)
        if enriched != snapshot {
            snapshot = enriched
        }
    }

    nonisolated private static func isSafeConversationID(_ cid: String) -> Bool {
        !cid.isEmpty && !cid.contains("/") && !cid.contains("\\") && !cid.contains("..") && !cid.contains("\0")
    }

    nonisolated private static func openReadOnlySQLite(dbURL: URL) -> OpaquePointer? {
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return nil }
        var db: OpaquePointer?
        let primaryFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        if sqlite3_open_v2(dbURL.path, &db, primaryFlags, nil) == SQLITE_OK, let opened = db {
            sqlite3_busy_timeout(opened, 200)
            return opened
        }
        if let failed = db {
            sqlite3_close(failed)
            db = nil
        }
        let fallbackURI = dbURL.absoluteString + "?immutable=1"
        let uriFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        if sqlite3_open_v2(fallbackURI, &db, uriFlags, nil) == SQLITE_OK, let opened = db {
            sqlite3_busy_timeout(opened, 200)
            return opened
        }
        if let db { sqlite3_close(db) }
        return nil
    }

    nonisolated private static func sqliteTableColumns(db: OpaquePointer, table: String) -> Set<String> {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(\(table));", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return []
        }
        defer { sqlite3_finalize(stmt) }
        var cols = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let namePtr = sqlite3_column_text(stmt, 1) {
                cols.insert(String(cString: namePtr).lowercased())
            }
        }
        return cols
    }

    nonisolated private static func resolveConversationTitles(ids: Set<String>) -> [String: String] {
        guard !ids.isEmpty else { return [:] }
        var resolved: [String: String] = [:]
        let safeLowerIDs = Set(
            ids.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
               .filter { isSafeConversationID($0) }
        )
        guard !safeLowerIDs.isEmpty else { return [:] }
        let home = FileManager.default.homeDirectoryForCurrentUser

        // 1. Batch lookup in Antigravity SQLite (supports both root conversations and subagents)
        let dbURL = home.appendingPathComponent(".gemini/antigravity/conversation_summaries.db")
        if let db = openReadOnlySQLite(dbURL: dbURL) {
            defer { sqlite3_close(db) }
            let csCols = sqliteTableColumns(db: db, table: "conversation_summaries")
            let cpCols = sqliteTableColumns(db: db, table: "conversation_parents")
            let cpChildCol = cpCols.contains("child_conversation_id")
                ? "child_conversation_id"
                : (cpCols.contains("conversation_id") ? "conversation_id" : nil)
            let cpParentCol = cpCols.contains("parent_conversation_id")
                ? "parent_conversation_id"
                : (cpCols.contains("parent_id") ? "parent_id" : nil)

            let orderedIDs = Array(safeLowerIDs)
            let placeholders = orderedIDs.map { _ in "?" }.joined(separator: ", ")
            let sql: String
            if let cpChildCol, let cpParentCol {
                let cpJoin = csCols.contains("id")
                    ? "(lower(cp.\(cpChildCol)) = lower(cs.conversation_id) OR lower(cp.\(cpChildCol)) = lower(CAST(cs.id AS TEXT)))"
                    : "lower(cp.\(cpChildCol)) = lower(cs.conversation_id)"
                let parentJoin = csCols.contains("id")
                    ? "(lower(parent.conversation_id) = lower(coalesce(nullif(trim(cs.parent_conversation_id), ''), trim(CAST(cp.\(cpParentCol) AS TEXT)))) OR lower(CAST(parent.id AS TEXT)) = lower(coalesce(nullif(trim(cs.parent_conversation_id), ''), trim(CAST(cp.\(cpParentCol) AS TEXT)))))"
                    : "lower(parent.conversation_id) = lower(coalesce(nullif(trim(cs.parent_conversation_id), ''), trim(CAST(cp.\(cpParentCol) AS TEXT))))"
                sql = """
                SELECT cs.conversation_id,
                       substr(coalesce(nullif(trim(cs.title), ''), cs.preview), 1, 120),
                       trim(cs.agent_name),
                       substr(coalesce(nullif(trim(parent.title), ''), parent.preview), 1, 100)
                FROM conversation_summaries cs
                LEFT JOIN conversation_parents cp ON \(cpJoin)
                LEFT JOIN conversation_summaries parent ON \(parentJoin)
                WHERE lower(cs.conversation_id) IN (\(placeholders));
                """
            } else {
                sql = """
                SELECT cs.conversation_id,
                       substr(coalesce(nullif(trim(cs.title), ''), cs.preview), 1, 120),
                       trim(cs.agent_name),
                       substr(coalesce(nullif(trim(parent.title), ''), parent.preview), 1, 100)
                FROM conversation_summaries cs
                LEFT JOIN conversation_summaries parent
                  ON lower(parent.conversation_id) = lower(trim(cs.parent_conversation_id))
                WHERE lower(cs.conversation_id) IN (\(placeholders));
                """
            }

            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
                defer { sqlite3_finalize(stmt) }
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                for (idx, cid) in orderedIDs.enumerated() {
                    sqlite3_bind_text(stmt, Int32(idx + 1), cid, -1, transient)
                }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let cid = (sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? "").lowercased()
                    guard !cid.isEmpty else { continue }
                    let rawTitle = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
                    let cleanTitle = rawTitle.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                    let agentName = (sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let rawParentTitle = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
                    let cleanParentTitle = rawParentTitle.split(whereSeparator: \.isWhitespace).joined(separator: " ")

                    if !cleanParentTitle.isEmpty {
                        let role = agentName.isEmpty ? "子 Agent" : agentName
                        resolved[cid] = "\(cleanParentTitle) · \(role)"
                    } else if !cleanTitle.isEmpty {
                        resolved[cid] = cleanTitle
                    }
                }
            }
        }

        // 2. Fallback to mtime-cached Codex ~/.codex/session_index.jsonl
        var remaining = safeLowerIDs.subtracting(resolved.keys)
        if !remaining.isEmpty {
            let codexURL = home.appendingPathComponent(".codex/session_index.jsonl")
            let codexMap = titleLookupCache.codexTitles(codexURL: codexURL)
            for cid in Array(remaining) {
                if let name = codexMap[cid] {
                    resolved[cid] = name
                    remaining.remove(cid)
                }
            }
        }

        // 3. Fallback to brain metadata.json (strictly sanitized against path traversal)
        let brainRoot = home.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true).standardizedFileURL
        for cid in Array(remaining) where isSafeConversationID(cid) {
            let brainMeta = brainRoot
                .appendingPathComponent(cid, isDirectory: true)
                .appendingPathComponent(".system_generated/logs/metadata.json")
                .standardizedFileURL
            guard brainMeta.path.hasPrefix(brainRoot.path + "/") else { continue }
            if let data = try? Data(contentsOf: brainMeta),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let title = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !title.isEmpty {
                resolved[cid] = title
                remaining.remove(cid)
            }
        }

        for hit in resolved.keys {
            titleLookupCache.clearNegative(id: hit)
        }
        if !remaining.isEmpty {
            titleLookupCache.recordNegative(ids: remaining, ttl: 60.0)
        }

        return resolved
    }
}
