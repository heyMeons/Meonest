import Combine
import Foundation

/// 设置窗口左侧分栏导航项（纯 Foundation/Combine，供单测目标共享编译）。
enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case meonBar
    case aiProviders
    case remoteControl
    case actionMail
    case advanced
    case diagnostics
    case about

    var id: String { rawValue }

    static let navigationGroups: [[SettingsTab]] = [
        [.general, .meonBar, .advanced, .aiProviders, .remoteControl, .actionMail],
        [.diagnostics, .about],
    ]

    var title: String {
        switch self {
        case .general: return String(localized: "General")
        case .meonBar: return "外观与动效"
        case .aiProviders: return "AI 工具"
        case .remoteControl: return "远控"
        case .actionMail: return "邮件"
        case .advanced: return "底栏布局"
        case .diagnostics: return String(localized: "Diagnostics")
        case .about: return String(localized: "About")
        }
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape.fill"
        case .meonBar: return "paintbrush.fill"
        case .aiProviders: return "cpu.fill"
        case .remoteControl: return "display.2"
        case .actionMail: return "tray.full.fill"
        case .advanced: return "dock.rectangle"
        case .diagnostics: return "stethoscope"
        case .about: return "info.circle.fill"
        }
    }
}

@MainActor
final class SettingsTabState: ObservableObject {
    @Published var selected: SettingsTab
    @Published var advancedSettingsExpanded = false
    @Published private(set) var historyBack: [SettingsTab] = []
    @Published private(set) var historyForward: [SettingsTab] = []

    init(initial: SettingsTab = .general) {
        self.selected = initial
    }

    var canGoBack: Bool { !historyBack.isEmpty }
    var canGoForward: Bool { !historyForward.isEmpty }

    func visit(_ tab: SettingsTab) {
        guard tab != selected else { return }
        historyBack.append(selected)
        selected = tab
        historyForward.removeAll()
    }

    func goBack() {
        guard let prev = historyBack.popLast() else { return }
        historyForward.append(selected)
        selected = prev
    }

    func goForward() {
        guard let next = historyForward.popLast() else { return }
        historyBack.append(selected)
        selected = next
    }
}

@MainActor
final class DiagnosticsSession: ObservableObject {
    struct Request: Equatable {
        let generation: UInt64
        let includesTitles: Bool
    }

    @Published private(set) var includesTitles = false
    @Published private(set) var isCollecting = false
    @Published private(set) var collectionFailed = false
    @Published private(set) var report: String?
    @Published private(set) var collectedAt: Date?
    @Published private(set) var showsCopied = false
    private var generation: UInt64 = 0
    private var copiedToken: UInt64 = 0
    private var isOpen = true
    @Published private(set) var issueRows: [IssueLogEntry] = []
    @Published var issuesExpanded = false

    func loadIssues(from log: IssueLog = .shared) {
        issueRows = IssueList.rows(log.entries())
    }

    func setIncludesTitles(_ value: Bool) {
        guard value != includesTitles else { return }
        includesTitles = value
        invalidate()
    }

    func begin() -> Request? {
        guard isOpen, !isCollecting else { return nil }
        generation &+= 1
        copiedToken &+= 1
        report = nil
        collectedAt = nil
        showsCopied = false
        collectionFailed = false
        isCollecting = true
        return Request(generation: generation, includesTitles: includesTitles)
    }

    @discardableResult
    func complete(_ request: Request, text: String) -> Bool {
        guard isOpen, isCollecting, request.generation == generation, request.includesTitles == includesTitles else { return false }
        isCollecting = false
        guard !text.isEmpty else {
            collectionFailed = true
            return true
        }
        report = text
        collectedAt = Date()
        return true
    }

    func collect(using collector: (Bool, @escaping (String) -> Void) -> Void) {
        guard let request = begin() else { return }
        collector(request.includesTitles) { [weak self] text in
            self?.complete(request, text: text)
        }
    }

    func canSendFeedback(includingDiagnostics: Bool) -> Bool {
        !includingDiagnostics || (isOpen && !isCollecting && !collectionFailed && report != nil)
    }

    func discardReport() {
        invalidate()
    }

    func markCopied() {
        copiedToken &+= 1
        let token = copiedToken
        showsCopied = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self, self.copiedToken == token else { return }
            self.showsCopied = false
        }
    }

    func close() {
        isOpen = false
        includesTitles = false
        invalidate()
    }

    private func invalidate() {
        generation &+= 1
        copiedToken &+= 1
        isCollecting = false
        collectionFailed = false
        report = nil
        collectedAt = nil
        showsCopied = false
    }
}

@MainActor
final class FeedbackDraftState: ObservableObject {
    @Published var message = ""
    @Published var contact = ""
    @Published var category: FeedbackCategory = .bug
    @Published var attachments: [FeedbackAttachment] = []
    @Published var includesDiagnostics = false

    func clear() {
        message = ""
        contact = ""
        category = .bug
        attachments = []
        includesDiagnostics = false
    }
}
