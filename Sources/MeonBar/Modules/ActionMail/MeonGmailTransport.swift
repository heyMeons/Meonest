import Foundation
import MeonBarModulesCore
import Network

enum ActionMailTransportError: LocalizedError {
    case missingCredentials
    case connectionFailed(String)
    case authenticationFailed(String)
    case commandFailed(String)
    case timeout

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "请先配置 Gmail 邮箱与 16 位应用专用密码"
        case let .connectionFailed(msg):
            return "连接邮件服务器失败：\(msg)"
        case let .authenticationFailed(msg):
            return "登录校验未通过（请确认已开启 Google 两步验证并使用 16 位应用专用密码）：\(msg)"
        case let .commandFailed(msg):
            return "邮件操作未完成：\(msg)"
        case .timeout:
            return "连接邮件服务器超时，请稍后重试"
        }
    }
}

// MARK: - Single-Hop Redirect Inspector (Unwraps click.figma.com -> www.figma.com/design/...)

private final class SingleHopRedirectStopper: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

// MARK: - Low-Level TLS Line & Byte Socket (NWConnection)

private final class ActionMailTLSSession: @unchecked Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "local.meon.meonbar.actionmail.tls")
    private var buffer = Data()
    private var isClosed = false

    init(host: String, port: UInt16) throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw ActionMailTransportError.connectionFailed("端口无效 (\(port))")
        }
        let tlsOptions = NWProtocolTLS.Options()
        let params = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        self.connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
    }

    func connect(timeoutSeconds: TimeInterval = 12) async throws {
        final class ResumeGate: @unchecked Sendable {
            private let lock = NSLock()
            private var resumed = false
            func tryResume(_ block: () -> Void) {
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                block()
            }
        }
        let gate = ResumeGate()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    gate.tryResume { cont.resume() }
                case let .failed(err):
                    gate.tryResume { cont.resume(throwing: ActionMailTransportError.connectionFailed(err.localizedDescription)) }
                case .cancelled:
                    gate.tryResume { cont.resume(throwing: ActionMailTransportError.connectionFailed("连接已取消")) }
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeoutSeconds) { [weak self] in
                gate.tryResume {
                    self?.connection.cancel()
                    cont.resume(throwing: ActionMailTransportError.timeout)
                }
            }
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
    }

    func send(_ string: String) async throws {
        guard let data = string.data(using: .utf8) else { return }
        try await sendData(data)
    }

    func sendData(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { err in
                if let err {
                    cont.resume(throwing: ActionMailTransportError.connectionFailed(err.localizedDescription))
                } else {
                    cont.resume()
                }
            })
        }
    }

    func readLine(timeoutSeconds: TimeInterval = 20) async throws -> String {
        let crlf = Data([0x0D, 0x0A])
        let lf = Data([0x0A])
        while true {
            if let r = buffer.range(of: crlf) {
                let lineData = buffer.subdata(in: 0..<r.lowerBound)
                buffer.removeSubrange(0..<r.upperBound)
                return String(decoding: lineData, as: UTF8.self)
            }
            if let r = buffer.range(of: lf) {
                let lineData = buffer.subdata(in: 0..<r.lowerBound)
                buffer.removeSubrange(0..<r.upperBound)
                return String(decoding: lineData, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            }
            let chunk = try await receiveChunk(timeoutSeconds: timeoutSeconds)
            buffer.append(chunk)
        }
    }

    func readExactBytes(_ count: Int, timeoutSeconds: TimeInterval = 25) async throws -> Data {
        guard count > 0 else { return Data() }
        while buffer.count < count {
            let chunk = try await receiveChunk(timeoutSeconds: timeoutSeconds)
            buffer.append(chunk)
        }
        let slice = buffer.subdata(in: 0..<count)
        buffer.removeSubrange(0..<count)
        return slice
    }

    private func receiveChunk(timeoutSeconds: TimeInterval) async throws -> Data {
        final class ChunkGate: @unchecked Sendable {
            private let lock = NSLock()
            private var done = false
            func tryComplete(_ block: () -> Void) {
                lock.lock()
                defer { lock.unlock() }
                guard !done else { return }
                done = true
                block()
            }
        }
        let gate = ChunkGate()
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { content, _, isComplete, error in
                if let error {
                    gate.tryComplete {
                        cont.resume(throwing: ActionMailTransportError.connectionFailed(error.localizedDescription))
                    }
                    return
                }
                if let content, !content.isEmpty {
                    gate.tryComplete { cont.resume(returning: content) }
                } else if isComplete {
                    gate.tryComplete {
                        cont.resume(throwing: ActionMailTransportError.connectionFailed("服务器已断开连接"))
                    }
                }
            }
            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                gate.tryComplete {
                    cont.resume(throwing: ActionMailTransportError.timeout)
                }
            }
        }
    }
}

// MARK: - Gmail IMAP, SMTP & OpenAI-Compatible AI Client

actor MeonGmailTransport {
    struct SpecialMailboxes: Sendable {
        var allMail: String = "[Gmail]/All Mail"
        var trash: String = "[Gmail]/Trash"
    }

    private var cachedMailboxes: SpecialMailboxes?

    // MARK: - Daily Recent Inbox Sync

    func fetchRecentInboxMessages(
        config: MeonActionMailConfig,
        appPassword: String,
        maxMessages: Int = 70
    ) async throws -> [ActionMailRawMessage] {
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)

        if cachedMailboxes == nil {
            cachedMailboxes = try? await discoverSpecialMailboxes(session: session, tag: nextTag(&seq))
        }

        _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "EXAMINE INBOX")

        let sinceDate = Calendar(identifier: .gregorian).date(byAdding: .day, value: -config.lookbackDays, to: Date()) ?? Date().addingTimeInterval(-14 * 86400)
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "dd-MMM-yyyy"
        let sinceStr = fmt.string(from: sinceDate)

        let searchLines = try await runSimpleCommand(
            session: session,
            tag: nextTag(&seq),
            command: "UID SEARCH SINCE \(sinceStr)"
        )
        var uids: [UInt64] = []
        for line in searchLines where line.uppercased().hasPrefix("* SEARCH") {
            let parts = line.dropFirst("* SEARCH".count).split(separator: " ")
            for p in parts {
                if let uid = UInt64(p) { uids.append(uid) }
            }
        }

        let recentUIDs = Array(uids.sorted(by: >).prefix(maxMessages))
        guard !recentUIDs.isEmpty else {
            _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
            return []
        }

        var fetched: [ActionMailRawMessage] = []
        let chunkSize = 18
        var idx = 0
        while idx < recentUIDs.count {
            let end = min(idx + chunkSize, recentUIDs.count)
            let batch = recentUIDs[idx..<end]
            let csv = batch.map(String.init).joined(separator: ",")
            let batchMsgs = try await fetchMessageBatch(session: session, tag: nextTag(&seq), uidCSV: csv)
            fetched.append(contentsOf: batchMsgs)
            idx = end
        }

        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
        return fetched.sorted { $0.receivedAt > $1.receivedAt }
    }

    // MARK: - Fast Full Historical Inbox Header Stream Scan (4,500+ emails in seconds)

    func fetchAllInboxHeadersForHistoricalAudit(
        includeArchivedAllMail: Bool,
        config: MeonActionMailConfig,
        appPassword: String,
        onProgress: @Sendable @escaping (_ scanned: Int, _ total: Int) -> Void
    ) async throws -> (mailbox: String, messages: [ActionMailRawMessage]) {
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)

        let boxes: SpecialMailboxes
        if let cached = cachedMailboxes {
            boxes = cached
        } else {
            let discovered = (try? await discoverSpecialMailboxes(session: session, tag: nextTag(&seq))) ?? SpecialMailboxes()
            cachedMailboxes = discovered
            boxes = discovered
        }

        let targetMailbox = includeArchivedAllMail ? boxes.allMail : "INBOX"
        do {
            _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "EXAMINE \(imapQuoted(targetMailbox))")
        } catch {
            _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "EXAMINE INBOX")
        }
        let searchLines = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID SEARCH ALL")

        var allUIDs: [UInt64] = []
        for line in searchLines where line.uppercased().hasPrefix("* SEARCH") {
            for p in line.dropFirst("* SEARCH".count).split(separator: " ") {
                if let uid = UInt64(p) { allUIDs.append(uid) }
            }
        }
        allUIDs.sort(by: >)
        let total = allUIDs.count
        onProgress(0, total)

        guard total > 0 else {
            _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
            return (targetMailbox, [])
        }

        var collected: [ActionMailRawMessage] = []
        collected.reserveCapacity(total)
        let batchSize = 220
        var idx = 0
        while idx < total {
            try Task.checkCancellation()
            let end = min(idx + batchSize, total)
            let csv = allUIDs[idx..<end].map(String.init).joined(separator: ",")
            let batch = try await fetchHeaderOnlyBatch(session: session, tag: nextTag(&seq), uidCSV: csv)
            collected.append(contentsOf: batch)
            idx = end
            onProgress(idx, total)
        }

        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
        return (targetMailbox, collected)
    }

    // MARK: - Archive & Move to Trash (Reversible 30-day Gmail Trash)

    func archiveMessages(
        uids: [UInt64],
        sourceMailbox: String = "INBOX",
        config: MeonActionMailConfig,
        appPassword: String,
        onProgress: (@Sendable (_ done: Int, _ total: Int) -> Void)? = nil
    ) async throws {
        let unique = Array(Set(uids)).sorted()
        guard !unique.isEmpty else { return }
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)
        let isInbox = sourceMailbox.uppercased() == "INBOX"
        _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "SELECT \(isInbox ? "INBOX" : imapQuoted(sourceMailbox))")

        let chunkSize = 300
        var idx = 0
        while idx < unique.count {
            let end = min(idx + chunkSize, unique.count)
            let csv = unique[idx..<end].map(String.init).joined(separator: ",")
            if isInbox {
                _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID STORE \(csv) +FLAGS.SILENT (\\Seen \\Deleted)")
                _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID EXPUNGE \(csv)")
            } else {
                // In [Gmail]/All Mail, NEVER set \Deleted (which trashes); remove \Inbox label and mark \Seen!
                _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID STORE \(csv) +FLAGS.SILENT (\\Seen)")
                _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID STORE \(csv) -X-GM-LABELS (\\Inbox)")
            }
            idx = end
            onProgress?(idx, unique.count)
        }
        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
    }

    func moveMessagesToTrash(
        uids: [UInt64],
        sourceMailbox: String = "INBOX",
        config: MeonActionMailConfig,
        appPassword: String,
        onProgress: (@Sendable (_ done: Int, _ total: Int) -> Void)? = nil
    ) async throws {
        let unique = Array(Set(uids)).sorted()
        guard !unique.isEmpty else { return }
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)

        let boxes: SpecialMailboxes
        if let cached = cachedMailboxes {
            boxes = cached
        } else {
            let discovered = (try? await discoverSpecialMailboxes(session: session, tag: nextTag(&seq))) ?? SpecialMailboxes()
            cachedMailboxes = discovered
            boxes = discovered
        }

        let isInbox = sourceMailbox.uppercased() == "INBOX"
        _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "SELECT \(isInbox ? "INBOX" : imapQuoted(sourceMailbox))")

        let quotedTrash = imapQuoted(boxes.trash)
        let chunkSize = 250
        var idx = 0
        while idx < unique.count {
            let end = min(idx + chunkSize, unique.count)
            let csv = unique[idx..<end].map(String.init).joined(separator: ",")
            _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID STORE \(csv) +FLAGS.SILENT (\\Seen)")
            do {
                _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID MOVE \(csv) \(quotedTrash)")
            } catch {
                // Fallback if server lacks RFC 6851 MOVE: COPY to Trash then remove from INBOX
                _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID COPY \(csv) \(quotedTrash)")
                _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID STORE \(csv) +FLAGS.SILENT (\\Deleted)")
                _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID EXPUNGE \(csv)")
            }
            idx = end
            onProgress?(idx, unique.count)
        }
        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
    }

    func restoreMessageToInbox(
        uid: UInt64,
        subject: String,
        config: MeonActionMailConfig,
        appPassword: String
    ) async throws {
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)
        let boxes: SpecialMailboxes
        if let cached = cachedMailboxes {
            boxes = cached
        } else {
            let discovered = (try? await discoverSpecialMailboxes(session: session, tag: nextTag(&seq))) ?? SpecialMailboxes()
            cachedMailboxes = discovered
            boxes = discovered
        }

        _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "SELECT \(imapQuoted(boxes.allMail))")
        let safeAscii = subject.filter { $0.isASCII && $0 != "\"" && $0 != "\\" }.trimmingCharacters(in: .whitespaces)
        if !safeAscii.isEmpty {
            let searchLines = (try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID SEARCH SUBJECT \(imapQuoted(String(safeAscii.prefix(32))))")) ?? []
            if let lastHit = searchLines
                .first(where: { $0.uppercased().hasPrefix("* SEARCH") })?
                .dropFirst("* SEARCH".count)
                .split(separator: " ")
                .compactMap({ UInt64($0) })
                .max() {
                _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "UID COPY \(lastHit) INBOX")
            }
        } else {
            _ = uid
        }
        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")
    }

    func fetchFullMessagePDFPayloads(
        uid: UInt64,
        config: MeonActionMailConfig,
        appPassword: String
    ) async throws -> [(filename: String, data: Data)] {
        let email = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !email.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.imapHost, port: config.imapPort)
        defer { session.close() }
        try await session.connect()
        _ = try await session.readLine()

        var seq = 1
        try await imapLogin(session: session, tag: nextTag(&seq), email: email, password: password)
        _ = try await runSimpleCommand(session: session, tag: nextTag(&seq), command: "EXAMINE INBOX")

        let msgs = try await fetchMessageBatch(session: session, tag: nextTag(&seq), uidCSV: "\(uid)", maxBytes: nil)
        _ = try? await runSimpleCommand(session: session, tag: nextTag(&seq), command: "LOGOUT")

        var results: [(String, Data)] = []
        for m in msgs {
            for part in m.pdfParts {
                if let b64 = part.inlineBase64,
                   let decoded = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
                   !decoded.isEmpty {
                    results.append((part.filename, decoded))
                }
            }
        }
        return results
    }

    // MARK: - Redirect Unwrapper for Figma Desktop Deep Link

    func resolveFirstRedirectLocation(_ url: URL) async -> URL? {
        guard let host = url.host?.lowercased(), host.contains("click.figma.com") else {
            return url
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 0.65
        cfg.timeoutIntervalForResource = 0.65
        let session = URLSession(configuration: cfg, delegate: SingleHopRedirectStopper(), delegateQueue: nil)
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        guard let (_, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (300...399).contains(http.statusCode),
              let loc = http.value(forHTTPHeaderField: "Location"),
              let resolved = URL(string: loc, relativeTo: url)?.absoluteURL else {
            return nil
        }
        return resolved
    }

    // MARK: - SMTP Confirmed Reply & Mailto Unsubscribe

    func sendSMTPMail(
        to recipient: String,
        subject: String,
        body: String,
        inReplyTo: String? = nil,
        references: String? = nil,
        config: MeonActionMailConfig,
        appPassword: String
    ) async throws {
        let fromEmail = config.accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        guard !fromEmail.isEmpty, !password.isEmpty else {
            throw ActionMailTransportError.missingCredentials
        }

        let session = try ActionMailTLSSession(host: config.smtpHost, port: config.smtpPort)
        defer { session.close() }
        try await session.connect()

        try await expectSMTPReply(session: session, expectedPrefix: "220")
        try await session.send("EHLO localhost\r\n")
        try await expectSMTPReply(session: session, expectedPrefix: "250")

        let authRaw = "\0\(fromEmail)\0\(password)"
        let authB64 = Data(authRaw.utf8).base64EncodedString()
        try await session.send("AUTH PLAIN \(authB64)\r\n")
        try await expectSMTPReply(session: session, expectedPrefix: "235")

        try await session.send("MAIL FROM:<\(fromEmail)>\r\n")
        try await expectSMTPReply(session: session, expectedPrefix: "250")

        try await session.send("RCPT TO:<\(recipient)>\r\n")
        try await expectSMTPReply(session: session, expectedPrefix: "250")

        try await session.send("DATA\r\n")
        try await expectSMTPReply(session: session, expectedPrefix: "354")

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"

        let subjB64 = Data(subject.utf8).base64EncodedString()
        let bodyB64 = Data(body.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn])

        var headers: [String] = [
            "From: <\(fromEmail)>",
            "To: <\(recipient)>",
            "Subject: =?UTF-8?B?\(subjB64)?=",
            "Date: \(dateFmt.string(from: Date()))",
            "Message-ID: <\(UUID().uuidString.lowercased())@meonbar.local>",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64",
        ]
        if let inReplyTo, !inReplyTo.isEmpty {
            headers.append("In-Reply-To: \(inReplyTo)")
        }
        if let references, !references.isEmpty {
            headers.append("References: \(references)")
        }

        let payload = headers.joined(separator: "\r\n") + "\r\n\r\n" + bodyB64 + "\r\n.\r\n"
        try await session.send(payload)
        try await expectSMTPReply(session: session, expectedPrefix: "250")
        try? await session.send("QUIT\r\n")
    }

    // MARK: - RFC 8058 One-Click Unsubscribe

    func executeRFC8058OneClickUnsubscribe(url: URL) async throws {
        let session = URLSession(configuration: .ephemeral)
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data("List-Unsubscribe=One-Click".utf8)
        let (_, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw ActionMailTransportError.commandFailed("退订接口返回 HTTP \(http.statusCode)")
        }
    }

    // MARK: - L1 OpenAI-Compatible Endpoint (AIHubMix / DeepSeek / OpenRouter / OpenAI)

    func enrichHumanCandidateWithOpenAICompatible(
        message: ActionMailRawMessage,
        baseURL: String,
        apiKey: String,
        model: String
    ) async -> ActionMailAIEnrichment? {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty,
              let endpoint = MeonActionMailConfig.resolveChatCompletionsURL(baseURL: baseURL) else {
            return nil
        }

        let systemPrompt = """
        你是一个高效的个人邮件行动分拣助手。只输出严格的 JSON 对象，不要输出 Markdown 代码块或任何解释：
        {"category":"need_reply"|"critical_notice"|"routine_ignore","summary":"24字内的核心行动诉求摘要","suggestedReplies":["简短得体的肯定回复","简短得体的改期或婉拒"]}
        """
        let userContent = """
        发件人: \(message.displaySender) <\(message.senderEmail)>
        主题: \(message.subject)
        正文摘录: \(String(message.bodyText.prefix(700)))
        """

        var reqObj: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userContent],
            ],
            "temperature": 0.2,
            "max_tokens": 900,
        ]
        if MeonActionMailConfig.shouldDisableThinking(model: model, baseURL: baseURL) {
            reqObj["thinking"] = ["type": "disabled"]
        }

        guard let bodyData = try? JSONSerialization.data(withJSONObject: reqObj) else { return nil }
        var req = URLRequest(url: endpoint, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = bodyData

        let session = URLSession(configuration: .ephemeral)
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              http.statusCode == 200,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let msgObj = choices.first?["message"] as? [String: Any],
              let rawText = msgObj["content"] as? String else {
            return nil
        }

        let cleanedJSON = MeonActionMailConfig.extractModelJSONObject(rawText)
        guard let jsonData = cleanedJSON.data(using: .utf8),
              let enriched = try? JSONDecoder().decode(ActionMailAIEnrichment.self, from: jsonData) else {
            return nil
        }
        return enriched
    }

    func testOpenAICompatibleEndpoint(
        baseURL: String,
        apiKey: String,
        model: String
    ) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw ActionMailTransportError.commandFailed("请先输入 API Key")
        }
        guard let endpoint = MeonActionMailConfig.resolveChatCompletionsURL(baseURL: baseURL) else {
            throw ActionMailTransportError.commandFailed("接口地址格式无效")
        }

        let start = CFAbsoluteTimeGetCurrent()
        var reqObj: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": "Reply with OK"]],
            "max_tokens": 64,
        ]
        if MeonActionMailConfig.shouldDisableThinking(model: model, baseURL: baseURL) {
            reqObj["thinking"] = ["type": "disabled"]
        }
        let bodyData = try JSONSerialization.data(withJSONObject: reqObj)
        var req = URLRequest(url: endpoint, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = bodyData

        let session = URLSession(configuration: .ephemeral)
        let (data, resp) = try await session.data(for: req)
        let ms = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000).rounded())
        guard let http = resp as? HTTPURLResponse else {
            throw ActionMailTransportError.commandFailed("未收到有效 HTTP 响应")
        }
        if http.statusCode != 200 {
            let errSnippet = String(decoding: data.prefix(160), as: UTF8.self)
            throw ActionMailTransportError.commandFailed("HTTP \(http.statusCode)：\(errSnippet)")
        }
        return "连通正常 · \(ms) ms"
    }

    // MARK: - IMAP Protocol Internals

    private func nextTag(_ counter: inout Int) -> String {
        defer { counter += 1 }
        return String(format: "A%04d", counter)
    }

    private func imapQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private func imapLogin(session: ActionMailTLSSession, tag: String, email: String, password: String) async throws {
        try await session.send("\(tag) LOGIN \(imapQuoted(email)) \(imapQuoted(password))\r\n")
        while true {
            let line = try await session.readLine()
            if line.hasPrefix("\(tag) ") {
                let rest = line.dropFirst(tag.count + 1)
                if rest.uppercased().hasPrefix("OK") {
                    return
                }
                throw ActionMailTransportError.authenticationFailed(String(rest))
            }
        }
    }

    private func runSimpleCommand(session: ActionMailTLSSession, tag: String, command: String) async throws -> [String] {
        try await session.send("\(tag) \(command)\r\n")
        var untagged: [String] = []
        while true {
            let line = try await session.readLine()
            if line.hasPrefix("\(tag) ") {
                let rest = line.dropFirst(tag.count + 1)
                if rest.uppercased().hasPrefix("OK") {
                    return untagged
                }
                throw ActionMailTransportError.commandFailed("\(command) -> \(rest)")
            }
            untagged.append(line)
        }
    }

    private func discoverSpecialMailboxes(session: ActionMailTLSSession, tag: String) async throws -> SpecialMailboxes {
        let lines = try await runSimpleCommand(session: session, tag: tag, command: "LIST \"\" \"*\"")
        var boxes = SpecialMailboxes()
        for line in lines where line.uppercased().hasPrefix("* LIST") {
            let lower = line.lowercased()
            guard let name = extractLastQuotedString(in: line) else { continue }
            if lower.contains("\\all") {
                boxes.allMail = name
            } else if lower.contains("\\trash") {
                boxes.trash = name
            }
        }
        return boxes
    }

    private func extractLastQuotedString(in line: String) -> String? {
        guard let endQuote = line.lastIndex(of: "\""), endQuote > line.startIndex else { return nil }
        let prefix = line[..<endQuote]
        guard let startQuote = prefix.lastIndex(of: "\"") else { return nil }
        return String(line[line.index(after: startQuote)..<endQuote])
    }

    private func fetchHeaderOnlyBatch(
        session: ActionMailTLSSession,
        tag: String,
        uidCSV: String
    ) async throws -> [ActionMailRawMessage] {
        let cmd = "\(tag) UID FETCH \(uidCSV) (UID FLAGS INTERNALDATE X-GM-MSGID X-GM-THRID BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE LIST-UNSUBSCRIBE LIST-UNSUBSCRIBE-POST PRECEDENCE)])\r\n"
        try await session.send(cmd)

        var results: [ActionMailRawMessage] = []
        while true {
            let line = try await session.readLine()
            if line.hasPrefix("\(tag) ") {
                let rest = line.dropFirst(tag.count + 1)
                if rest.uppercased().hasPrefix("OK") {
                    break
                }
                throw ActionMailTransportError.commandFailed("FETCH HEADERS -> \(rest)")
            }

            if line.uppercased().contains("FETCH ("),
               let literalBytes = parseTrailingLiteralSize(line) {
                let headerData = try await session.readExactBytes(literalBytes)
                _ = try await session.readLine() // closing ')'

                if let parsed = buildHeaderOnlyMessage(metaLine: line, headerData: headerData) {
                    results.append(parsed)
                }
            }
        }
        return results
    }

    private func fetchMessageBatch(
        session: ActionMailTLSSession,
        tag: String,
        uidCSV: String,
        maxBytes: Int? = 65_536
    ) async throws -> [ActionMailRawMessage] {
        let bodySpec = maxBytes.map { "BODY.PEEK[]<0.\($0)>" } ?? "BODY.PEEK[]"
        let cmd = "\(tag) UID FETCH \(uidCSV) (UID FLAGS INTERNALDATE X-GM-MSGID X-GM-THRID \(bodySpec))\r\n"
        try await session.send(cmd)

        var results: [ActionMailRawMessage] = []
        while true {
            let line = try await session.readLine()
            if line.hasPrefix("\(tag) ") {
                let rest = line.dropFirst(tag.count + 1)
                if rest.uppercased().hasPrefix("OK") {
                    break
                }
                throw ActionMailTransportError.commandFailed("FETCH -> \(rest)")
            }

            if line.uppercased().contains("FETCH ("),
               let literalBytes = parseTrailingLiteralSize(line) {
                let rawRFC822Data = try await session.readExactBytes(literalBytes)
                _ = try await session.readLine()

                if let parsed = buildRawMessage(metaLine: line, rfc822Data: rawRFC822Data) {
                    results.append(parsed)
                }
            }
        }
        return results
    }

    private func parseTrailingLiteralSize(_ line: String) -> Int? {
        guard line.hasSuffix("}"),
              let openBrace = line.lastIndex(of: "{") else {
            return nil
        }
        let numStr = line[line.index(after: openBrace)..<line.index(before: line.endIndex)]
        return Int(numStr)
    }

    private func buildHeaderOnlyMessage(metaLine: String, headerData: Data) -> ActionMailRawMessage? {
        guard let uidStr = captureMeta(#"\bUID\s+(\d+)"#, in: metaLine),
              let uid = UInt64(uidStr) else {
            return nil
        }
        let flagsBlock = captureMeta(#"\bFLAGS\s*\(([^)]*)\)"#, in: metaLine) ?? ""
        let isUnread = !flagsBlock.lowercased().contains("\\seen")
        let gmMsgDec = captureMeta(#"\bX-GM-MSGID\s+(\d+)"#, in: metaLine)
        let gmMsgHex = gmMsgDec.flatMap(UInt64.init).map { String($0, radix: 16, uppercase: false) }
        let gmThrID = captureMeta(#"\bX-GM-THRID\s+(\d+)"#, in: metaLine)
        let internalDateStr = captureMeta(#"\bINTERNALDATE\s+"([^"]+)""#, in: metaLine)
        let receivedAt = parseIMAPInternalDate(internalDateStr) ?? Date()

        let headerBlock = String(data: headerData, encoding: .utf8)
            ?? String(data: headerData, encoding: .isoLatin1)
            ?? String(decoding: headerData, as: UTF8.self)
        let headers = MeonMailMIMEParser.parseHeaders(headerBlock)
        let from = MeonMailMIMEParser.parseFromHeader(headers["from"] ?? "")
        let subject = MeonMailMIMEParser.decodeRFC2047(headers["subject"] ?? "")

        return ActionMailRawMessage(
            uid: uid,
            gmailMessageHexID: gmMsgHex,
            gmailThreadID: gmThrID,
            senderName: from.name,
            senderEmail: from.email,
            subject: subject,
            bodyText: "",
            receivedAt: receivedAt,
            isUnread: isUnread,
            listUnsubscribeHeader: headers["list-unsubscribe"],
            listUnsubscribePostHeader: headers["list-unsubscribe-post"],
            precedenceHeader: headers["precedence"]
        )
    }

    private func buildRawMessage(metaLine: String, rfc822Data: Data) -> ActionMailRawMessage? {
        guard let uidStr = captureMeta(#"\bUID\s+(\d+)"#, in: metaLine),
              let uid = UInt64(uidStr) else {
            return nil
        }
        let flagsBlock = captureMeta(#"\bFLAGS\s*\(([^)]*)\)"#, in: metaLine) ?? ""
        let isUnread = !flagsBlock.lowercased().contains("\\seen")

        let gmMsgDec = captureMeta(#"\bX-GM-MSGID\s+(\d+)"#, in: metaLine)
        let gmMsgHex: String? = {
            guard let dec = gmMsgDec, let val = UInt64(dec) else { return nil }
            return String(val, radix: 16, uppercase: false)
        }()
        let gmThrID = captureMeta(#"\bX-GM-THRID\s+(\d+)"#, in: metaLine)

        let internalDateStr = captureMeta(#"\bINTERNALDATE\s+"([^"]+)""#, in: metaLine)
        let receivedAt = parseIMAPInternalDate(internalDateStr) ?? Date()

        let rawString = String(data: rfc822Data, encoding: .utf8)
            ?? String(data: rfc822Data, encoding: .isoLatin1)
            ?? String(decoding: rfc822Data, as: UTF8.self)
        let normalized = rawString.replacingOccurrences(of: "\r\n", with: "\n")

        let headerBlock: String
        let bodyBlock: String
        if let split = normalized.range(of: "\n\n") {
            headerBlock = String(normalized[..<split.lowerBound])
            bodyBlock = String(normalized[split.upperBound...])
        } else {
            headerBlock = normalized
            bodyBlock = ""
        }

        let headers = MeonMailMIMEParser.parseHeaders(headerBlock)
        let from = MeonMailMIMEParser.parseFromHeader(headers["from"] ?? "")
        let subject = MeonMailMIMEParser.decodeRFC2047(headers["subject"] ?? "")
        let parsedBody = MeonMailMIMEParser.parseMIMEContent(
            rawBody: bodyBlock,
            contentTypeHeader: headers["content-type"],
            transferEncodingHeader: headers["content-transfer-encoding"]
        )

        return ActionMailRawMessage(
            uid: uid,
            gmailMessageHexID: gmMsgHex,
            gmailThreadID: gmThrID,
            senderName: from.name,
            senderEmail: from.email,
            subject: subject,
            bodyText: parsedBody.plainText,
            extractedLinks: parsedBody.links,
            pdfParts: parsedBody.pdfParts,
            receivedAt: receivedAt,
            isUnread: isUnread,
            listUnsubscribeHeader: headers["list-unsubscribe"],
            listUnsubscribePostHeader: headers["list-unsubscribe-post"],
            precedenceHeader: headers["precedence"],
            messageIDHeader: headers["message-id"],
            referencesHeader: headers["references"]
        )
    }

    private func parseIMAPInternalDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        for pattern in ["dd-MMM-yyyy HH:mm:ss Z", "d-MMM-yyyy HH:mm:ss Z"] {
            fmt.dateFormat = pattern
            if let d = fmt.date(from: raw) { return d }
        }
        return nil
    }

    private func captureMeta(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2,
              m.range(at: 1).location != NSNotFound else {
            return nil
        }
        return ns.substring(with: m.range(at: 1))
    }

    private func expectSMTPReply(session: ActionMailTLSSession, expectedPrefix: String) async throws {
        var collected: [String] = []
        while true {
            let line = try await session.readLine()
            collected.append(line)
            if line.count < 4 || line[line.index(line.startIndex, offsetBy: 3)] != "-" {
                if line.hasPrefix(expectedPrefix) {
                    return
                }
                throw ActionMailTransportError.commandFailed(collected.joined(separator: " | "))
            }
        }
    }
}
