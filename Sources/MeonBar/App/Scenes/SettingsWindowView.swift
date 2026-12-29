import MeonBarGlassBridge
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarIconSettingsActions {
    let choose: (@escaping (Result<MenuBarIconStore.ImportPreview, Error>) -> Void) -> Void
    let remove: (@escaping () -> Void) -> Void
}

struct SettingsWindowView: View {
    static let contentWidth: CGFloat = MeonSettingsMetrics.windowWidth

    @ObservedObject var store: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    @ObservedObject var menuBarIconStore: MenuBarIconStore
    @ObservedObject var coordinator: SettingsCoordinator
    @ObservedObject var licenseStore: LicenseStore
    @ObservedObject var meonHub: MeonBarHub
    @ObservedObject var tabState: SettingsTabState
    @ObservedObject var diagnostics: DiagnosticsSession
    let collectDiagnostics: (Bool, @escaping (String) -> Void) -> Void
    let onAddFolder: () -> Void
    let onShowWelcomeGuide: () -> Void
    let iconActions: MenuBarIconSettingsActions
    let onQuitRequested: (() -> Void)?

    @MainActor
    init(
        store: AppSettingsStore,
        pinnedFolderStore: PinnedFolderStore? = nil,
        menuBarIconStore: MenuBarIconStore,
        coordinator: SettingsCoordinator,
        licenseStore: LicenseStore,
        meonHub: MeonBarHub,
        tabState: SettingsTabState,
        feedbackDraft: FeedbackDraftState? = nil,
        diagnostics: DiagnosticsSession,
        collectDiagnostics: @escaping (Bool, @escaping (String) -> Void) -> Void,
        onAddFolder: @escaping () -> Void = {},
        onShowWelcomeGuide: @escaping () -> Void,
        iconActions: MenuBarIconSettingsActions,
        onQuitRequested: (() -> Void)? = nil
    ) {
        self.store = store
        self.pinnedFolderStore = pinnedFolderStore ?? PinnedFolderStore()
        self.menuBarIconStore = menuBarIconStore
        self.coordinator = coordinator
        self.licenseStore = licenseStore
        self.meonHub = meonHub
        self.tabState = tabState
        self.diagnostics = diagnostics
        self.collectDiagnostics = collectDiagnostics
        self.onAddFolder = onAddFolder
        self.onShowWelcomeGuide = onShowWelcomeGuide
        self.iconActions = iconActions
        self.onQuitRequested = onQuitRequested
    }

    var body: some View {
        SettingsWindowContent(
            store: store,
            pinnedFolderStore: pinnedFolderStore,
            menuBarIconStore: menuBarIconStore,
            coordinator: coordinator,
            licenseStore: licenseStore,
            meonHub: meonHub,
            tabState: tabState,
            diagnostics: diagnostics,
            collectDiagnostics: collectDiagnostics,
            onAddFolder: onAddFolder,
            onShowWelcomeGuide: onShowWelcomeGuide,
            iconActions: iconActions,
            onQuitRequested: onQuitRequested
        )
    }
}

struct SettingsWindowContent: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    @ObservedObject var menuBarIconStore: MenuBarIconStore
    @ObservedObject var coordinator: SettingsCoordinator
    @ObservedObject var licenseStore: LicenseStore
    @ObservedObject var meonHub: MeonBarHub
    @ObservedObject var tabState: SettingsTabState
    @ObservedObject var diagnostics: DiagnosticsSession
    let collectDiagnostics: (Bool, @escaping (String) -> Void) -> Void
    let onAddFolder: () -> Void
    let onShowWelcomeGuide: () -> Void
    let iconActions: MenuBarIconSettingsActions?
    let onQuitRequested: (() -> Void)?

    @MainActor
    init(
        store: AppSettingsStore,
        pinnedFolderStore: PinnedFolderStore? = nil,
        menuBarIconStore: MenuBarIconStore,
        coordinator: SettingsCoordinator,
        licenseStore: LicenseStore,
        meonHub: MeonBarHub,
        tabState: SettingsTabState,
        feedbackDraft: FeedbackDraftState? = nil,
        diagnostics: DiagnosticsSession,
        collectDiagnostics: @escaping (Bool, @escaping (String) -> Void) -> Void,
        onAddFolder: @escaping () -> Void = {},
        onShowWelcomeGuide: @escaping () -> Void,
        iconActions: MenuBarIconSettingsActions? = nil,
        onQuitRequested: (() -> Void)? = nil
    ) {
        self.store = store
        self.pinnedFolderStore = pinnedFolderStore ?? PinnedFolderStore()
        self.menuBarIconStore = menuBarIconStore
        self.coordinator = coordinator
        self.licenseStore = licenseStore
        self.meonHub = meonHub
        self.tabState = tabState
        self.diagnostics = diagnostics
        self.collectDiagnostics = collectDiagnostics
        self.onAddFolder = onAddFolder
        self.onShowWelcomeGuide = onShowWelcomeGuide
        self.iconActions = iconActions
        self.onQuitRequested = onQuitRequested
    }

    @State private var presentedAlert: SettingsAlert?
    @State private var menuBarIconImportPreview: MenuBarIconStore.ImportPreview?
    @State private var showsScrollReverserHelp = false
    @State private var showsQuitConfirmation = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: MeonSettingsMetrics.sidebarWidth)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(contrast == .increased ? 1.0 : 0.45))
                        .frame(width: contrast == .increased ? 1.0 : 0.5)
                        .allowsHitTesting(false)
                }

            ZStack(alignment: .top) {
                Rectangle()
                    .fill(MeonSettingsPalette.canvas)

                ScrollView(.vertical, showsIndicators: false) {
                    detailPage(for: tabState.selected)
                        .frame(maxWidth: MeonSettingsMetrics.contentMaxWidth, alignment: .topLeading)
                        .padding(.horizontal, MeonSettingsMetrics.contentInset)
                        .padding(.top, MeonSettingsMetrics.headerHeight + MeonSettingsMetrics.pageTopInset)
                        .padding(.bottom, MeonSettingsMetrics.pageBottomInset)
                        .frame(maxWidth: .infinity)
                        .id(tabState.selected)
                        .transition(.opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: tabState.selected)
                }

                navigationHeader
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { MeonSettingsSidebarBackdrop() }
        .frame(
            minWidth: MeonSettingsMetrics.windowWidth,
            idealWidth: MeonSettingsMetrics.windowWidth,
            maxWidth: MeonSettingsMetrics.windowWidth,
            minHeight: MeonSettingsMetrics.minWindowHeight,
            idealHeight: MeonSettingsMetrics.windowHeight
        )
        .ignoresSafeArea(.container, edges: .top)
        .onChange(of: tabState.selected) { _, next in
            coordinator.endLayoutEditing()
            if next == .diagnostics {
                diagnostics.loadIssues()
            }
        }
        .sheet(item: $menuBarIconImportPreview) { preview in
            MenuBarIconImportSheet(store: menuBarIconStore, preview: preview) {
                menuBarIconImportPreview = nil
            }
        }
        .alert("退出 Meonest？", isPresented: $showsQuitConfirmation) {
            Button("取消", role: .cancel) {}
            Button("退出", role: .destructive) {
                if let onQuitRequested {
                    onQuitRequested()
                } else {
                    AppDelegate.requestTermination()
                }
            }
        } message: {
            Text("底栏与后台监控将同步停止。")
        }
        .alert(item: $presentedAlert) { alert in
            guard let actionTitle = alert.actionTitle, let action = alert.action else {
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("好"))
                )
            }
            return Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                primaryButton: .default(Text(actionTitle), action: action),
                secondaryButton: .cancel(Text("稍后"))
            )
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: MeonSettingsMetrics.headerHeight)
                .accessibilityHidden(true)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 20) {
                    ForEach(Array(SettingsTab.navigationGroups.enumerated()), id: \.offset) { _, group in
                        VStack(spacing: 4) {
                            ForEach(group) { tab in
                                sidebarItem(tab)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }

            Spacer(minLength: 0)

            Button(role: .destructive) {
                showsQuitConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    Text("退出 Meonest")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "power")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }
            .buttonStyle(MeonSettingsDestructiveGlassButtonStyle())
            .padding([.horizontal, .bottom], MeonSettingsMetrics.quitButtonInset)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func sidebarItem(_ tab: SettingsTab) -> some View {
        let selected = tabState.selected == tab
        return Button {
            tabState.visit(tab)
        } label: {
            HStack(spacing: 10) {
                MeonSettingsBadgeIcon(symbol: tab.symbolName, color: color(for: tab), size: 20, style: .sidebar)
                Text(tab.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
        }
        .buttonStyle(MeonSettingsSidebarRowButtonStyle(selected: selected))
        .help(tab.title)
    }

    private func color(for tab: SettingsTab) -> Color {
        switch tab {
        case .general: return Color(nsColor: .systemTeal)
        case .meonBar: return Color(nsColor: .systemBlue)
        case .aiProviders: return Color(nsColor: .systemGreen)
        case .remoteControl: return Color(nsColor: .systemCyan)
        case .actionMail: return Color(nsColor: .systemMint)
        case .advanced: return Color(nsColor: .systemIndigo)
        case .diagnostics: return Color(nsColor: .systemOrange)
        case .about: return Color(nsColor: .systemGray)
        }
    }

    private var navigationHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                Button {
                    tabState.goBack()
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!tabState.canGoBack)
                .keyboardShortcut("[", modifiers: .command)

                Divider().frame(height: 14)

                Button {
                    tabState.goForward()
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!tabState.canGoForward)
                .keyboardShortcut("]", modifiers: .command)
            }
            .modifier(MeonSettingsHistoryCapsule(interactive: tabState.canGoBack || tabState.canGoForward))

            Text(tabState.selected.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)

            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: MeonSettingsMetrics.headerHeight)
        .background {
            ZStack {
                if !reduceTransparency {
                    Rectangle().fill(.regularMaterial)
                }
                Rectangle().fill(MeonSettingsPalette.canvas.opacity(reduceTransparency ? 1 : 0.78))
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.45))
                .frame(height: 0.5)
        }
    }

    @ViewBuilder
    private func detailPage(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            generalPane
        case .meonBar:
            MeonAppearanceSettingsPage(
                hub: meonHub,
                layoutStore: meonHub.layoutStore,
                settingsStore: store,
                pinnedFolderStore: pinnedFolderStore,
                windowLabelSection: { AnyView(windowLabelAppearanceRows) },
                menuBarIconStyleControls: { AnyView(menuBarIconControls) }
            )
        case .aiProviders:
            MeonAgentsSettingsPage(hub: meonHub, layoutStore: meonHub.layoutStore)
        case .remoteControl:
            MeonRemoteControlSettingsPage(store: meonHub.remoteSuiteStore)
        case .actionMail:
            MeonActionMailSettingsPage(store: meonHub.actionMailStore)
        case .advanced:
            dockLayoutPane
        case .diagnostics:
            diagnosticsPane
        case .about:
            aboutPane
        }
    }

    // MARK: - General

    private var generalPane: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonGeneralSettingsPage(
                hub: meonHub,
                settingsStore: store,
                launchAtLoginService: coordinator.launchService,
                nativeDockService: coordinator.dockPreferencesService,
                onShowWelcomeGuide: onShowWelcomeGuide,
                onRequestRestartForLanguage: {
                    presentedAlert = SettingsAlert(
                        title: "语言变更需重启生效",
                        message: "重启 Meonest 后切换为新语言。",
                        actionTitle: "立即重启",
                        action: { Self.relaunch() }
                    )
                }
            )

            MeonSettingsSection(title: "快捷键与鼠标滚轮") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(title: "显示/隐藏底栏快捷键", symbol: "command") {
                        hotKeyControls
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(title: "反转鼠标滚轮方向", symbol: "arrow.up.arrow.down") {
                        HStack(spacing: 10) {
                            Button { showsScrollReverserHelp = true } label: {
                                Image(systemName: "questionmark.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: $showsScrollReverserHelp, arrowEdge: .bottom) {
                                Text(scrollReverserHelp)
                                    .font(.callout)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(width: 300, alignment: .leading)
                                    .padding(14)
                            }

                            scrollReverserToggle
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Dock Layout & Window Labels

    private var dockLayoutPane: some View {
        MeonDockLayoutSettingsPage(
            hub: meonHub,
            layoutStore: meonHub.layoutStore,
            settingsStore: store,
            pinnedFolderStore: pinnedFolderStore,
            onAddFolder: onAddFolder
        )
    }

    @ViewBuilder
    private var windowLabelAppearanceRows: some View {
        MeonSettingsSymbolRow(title: "固定窗口标签宽度", symbol: "text.alignleft") {
            fixedWindowLabelWidthToggle
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        if store.fixedWindowLabelWidth {
            MeonSettingsDivider()
            windowLabelWidthControls
                .padding(.leading, MeonSettingsMetrics.iconInset + MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                .padding(.trailing, MeonSettingsMetrics.cardInset)
                .padding(.vertical, 10)
        }
    }

    // MARK: - Diagnostics

    private var diagnosticsPane: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonSettingsSection(title: "诊断报告") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "包含窗口标题",
                        subtitle: "采集当前窗口列表、权限与设置快照（主目录自动脱敏为 ~）。",
                        symbol: "text.magnifyingglass"
                    ) {
                        diagnosticsTitlesToggle
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        diagnosticsReportBox
                        diagnosticsActionRow
                    }
                    .padding(12)
                }
                .onAppear {
                    diagnostics.loadIssues()
                    if diagnostics.report == nil { refreshDiagnostics() }
                }
            }

            MeonSettingsSection(title: "事件日志") {
                MeonSettingsCard {
                    VStack(alignment: .leading, spacing: 8) {
                        if diagnostics.issueRows.isEmpty {
                            Text("过去两周内未发现任何异常事件。")
                                .font(MeonSettingsMetrics.detailFont)
                                .foregroundStyle(.secondary)
                        } else {
                            DisclosureGroup(isExpanded: $diagnostics.issuesExpanded) {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(Array(diagnostics.issueRows.prefix(20).enumerated()), id: \.offset) { _, entry in
                                        issueRow(entry)
                                    }
                                    if diagnostics.issueRows.count > 20 {
                                        Text("另有 \(diagnostics.issueRows.count - 20) 条记录 —「复制报告」包含完整明细。")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.top, 4)
                            } label: {
                                HStack {
                                    Text("事件日志")
                                        .font(MeonSettingsMetrics.titleFont)
                                    Spacer()
                                    Text("近两周 \(diagnostics.issueRows.count) 条")
                                        .font(MeonSettingsMetrics.detailFont)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    // MARK: - About

    private var aboutPane: some View {
        MeonAboutSettingsPage()
    }

    // MARK: - Subcontrols & Helpers

    private var menuBarIconControls: some View {
        HStack(spacing: 8) {
            ForEach(MenuBarIconChoice.allCases, id: \.self) { choice in
                let image = menuBarIconStore.assets.image(for: choice, custom: menuBarIconStore.state.customImage)
                SettingsChoiceCard(selected: menuBarIconStore.state.selection == choice) {
                    if choice == .custom, image == nil {
                        chooseMenuBarIcon()
                    } else {
                        menuBarIconStore.select(choice)
                    }
                } label: {
                    VStack(spacing: 5) {
                        if let image {
                            MenuBarIconGlyph(image: image)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 20, height: 20)
                                .accessibilityHidden(true)
                        }
                        menuBarIconTitle(choice)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                }
                .overlay(alignment: .topTrailing) {
                    if choice == .custom, image != nil {
                        Menu {
                            Button("更换图标…", action: chooseMenuBarIcon)
                            Button("移除图标", action: confirmRemoveMenuBarIcon)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .help("自定义图标选项")
                        .padding(2)
                    }
                }
            }
        }
        .disabled(menuBarIconStore.isBusy)
    }

    private func menuBarIconTitle(_ choice: MenuBarIconChoice) -> Text {
        switch choice {
        case .brand: return Text("品牌")
        case .wordmark: return Text("字标")
        case .text: return Text("文字")
        case .custom: return Text("自定义")
        }
    }

    private func chooseMenuBarIcon() {
        guard menuBarIconImportPreview == nil, presentedAlert == nil else { return }
        iconActions?.choose { result in
            handleMenuBarIconImport(result)
        }
    }

    private func confirmRemoveMenuBarIcon() {
        guard menuBarIconImportPreview == nil, presentedAlert == nil else { return }
        iconActions?.remove {
            presentedAlert = SettingsAlert(
                title: "无法移除图标",
                message: "未能删除已保存的自定义图标，当前图标保持不变。"
            )
        }
    }

    private func handleMenuBarIconImport(_ result: Result<MenuBarIconStore.ImportPreview, Error>) {
        switch result {
        case let .success(preview):
            menuBarIconImportPreview = preview
        case let .failure(error):
            let message: String
            switch error as? MenuBarIconImport.Failure {
            case .noVisibleShape:
                message = "未检测到清晰轮廓，请使用透明或纯色背景下的高对比度图标。"
            case .unsupportedSVG:
                message = "该 SVG 包含不支持的特性，请导出为轮廓化静态 SVG（不含外部资源），或改用 PNG。"
            case .sizeLimit:
                message = "图片文件过大或节点过于复杂，请导出较小尺寸的 PNG 或简化 SVG。"
            default:
                message = "无法读取该图片，请重新导出为 PNG / SVG 或选择其他文件。"
            }
            presentedAlert = SettingsAlert(title: "无法导入图标", message: message)
        }
    }

    private var fullscreenIntentToggle: some View {
        Toggle(
            "Predict full-screen transitions to prevent taskbar flicker",
            isOn: binding(
                get: { store.fullscreenIntentEnabled },
                set: store.setFullscreenIntentEnabled
            )
        )
    }

    private var drawerCapsuleAlwaysOpensDrawerToggle: some View {
        Toggle(
            "Clicking the drawer icon always opens the drawer",
            isOn: binding(
                get: { store.drawerCapsuleAlwaysOpensDrawer },
                set: store.setDrawerCapsuleAlwaysOpensDrawer
            )
        )
    }

    private var fixedWindowLabelWidthToggle: some View {
        Toggle("Fixed window label width", isOn: binding(
            get: { store.fixedWindowLabelWidth },
            set: coordinator.setFixedWindowLabelWidth
        ))
    }

    private var windowLabelWidthControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("标签宽度")
                Spacer(minLength: 8)
                Button("重置") { coordinator.setWindowLabelWidth(.default) }
                    .controlSize(.small)
                    .disabled(store.windowLabelWidth == .default)
            }
            HStack(spacing: 8) {
                Text("紧凑").font(.caption).fixedSize()
                WindowLabelWidthSlider(width: store.windowLabelWidth, coordinator: coordinator)
                    .frame(minWidth: 80, maxWidth: .infinity)
                    .frame(height: 26)
                Text("宽松").font(.caption).fixedSize()
            }
        }
    }

    private var fullscreenIntentNote: String {
        "为防止进入全屏时底栏短暂闪烁，Meonest 仅在本地识别绿色全屏按钮、⌃⌘F、⌃←/→ 与三指横滑空间手势以提前收起底栏，绝不记录或上传任何输入；关闭此开关将完全停用该监听。"
    }

    private func issueRow(_ entry: IssueLogEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(issueRowText(entry))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(entry.kind.statusLabel)
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func issueRowText(_ entry: IssueLogEntry) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return [formatter.string(from: entry.ts), AppDisplayNameResolver.displayName(for: entry.bundleID),
                entry.kind.sentence, String(format: String(localized: "%d times"), entry.count)].joined(separator: " · ")
    }

    private static let diagnosticsReportHeight: CGFloat = 200

    private var diagnosticsActionRow: some View {
        HStack(spacing: 12) {
            Text(diagnosticsStatusText)
                .font(.caption).foregroundStyle(.secondary)
            Button("重新采集", action: refreshDiagnostics)
                .disabled(diagnostics.isCollecting)
            Spacer()
            Button(action: copyDiagnostics) {
                if diagnostics.showsCopied {
                    Label("已复制", systemImage: "checkmark")
                } else {
                    Text("复制报告")
                }
            }
            .disabled(diagnostics.report == nil)
        }
    }

    private var diagnosticsStatusText: String {
        if diagnostics.collectionFailed {
            return "采集失败，请重试。"
        }
        guard !diagnostics.isCollecting, let collectedAt = diagnostics.collectedAt else {
            return "采集中…"
        }
        let time = DateFormatter.localizedString(from: collectedAt, dateStyle: .none, timeStyle: .short)
        return "采集于 \(time)"
    }

    private func refreshDiagnostics() {
        diagnostics.collect(using: collectDiagnostics)
    }

    private func copyDiagnostics() {
        guard let report = diagnostics.report else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        diagnostics.markCopied()
    }

    private static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [
            "-c",
            "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; /usr/bin/open \"$2\"",
            "--",
            "\(ProcessInfo.processInfo.processIdentifier)",
            Bundle.main.bundleURL.path
        ]
        try? p.run()
        AppDelegate.requestTermination()
    }

    @ViewBuilder
    private var hotKeyControls: some View {
        HStack(spacing: 10) {
            if store.edgeToggleShortcut != nil {
                Button("恢复默认") { applyShortcut(nil) }
            }
            HotKeyRecorder(
                currentGlyphs: store.edgeToggleShortcut?.glyphs
                    ?? GlobalHotKeyShortcut.edgeAutoHideMode.displayGlyphs,
                onRecord: { applyShortcut($0) },
                onRejectKey: {
                    presentedAlert = SettingsAlert(
                        title: "无法使用该快捷键",
                        message: "当前按键不支持设为全局快捷键。"
                    )
                }
            )
            .fixedSize()
        }
    }

    private var scrollReverserToggle: some View {
        Toggle(
            "Reverse mouse scroll direction",
            isOn: binding(get: { store.scrollReverserEnabled }, set: store.setScrollReverserEnabled)
        )
    }

    private var frontWindowBarToggle: some View {
        Toggle(
            "Mark the active window with a bar",
            isOn: binding(get: { store.frontWindowBar }, set: store.setFrontWindowBar)
        )
    }

    private var scrollReverserHelp: String {
        "全局反转外接鼠标滚轮滚动方向，不影响触控板与 Magic Mouse，仅在本地翻转滚轮方向数值，不记录或发送任何数据。若同时运行 Scroll Reverser 或 Mos 会相互抵消，请仅保留一个。"
    }

    private func applyShortcut(_ stored: StoredHotKeyShortcut?) {
        if case .failure(let error) = coordinator.applyEdgeToggleShortcut(stored) {
            presentedAlert = SettingsAlert(
                hotKeyError: error,
                attemptedGlyphs: stored?.glyphs ?? GlobalHotKeyShortcut.edgeAutoHideMode.displayGlyphs
            )
        }
    }

    private var diagnosticsTitlesToggle: some View {
        Toggle("Include Window Titles", isOn: Binding(
            get: { diagnostics.includesTitles },
            set: { diagnostics.setIncludesTitles($0); refreshDiagnostics() }
        ))
    }

    private var diagnosticsReportBox: some View {
        DiagnosticsReportTextView(text: diagnostics.report ?? "")
            .frame(height: Self.diagnosticsReportHeight)
            .overlay {
                if diagnostics.isCollecting {
                    ProgressView().controlSize(.small)
                }
            }
    }

    private func binding<Value>(
        get: @escaping () -> Value,
        set: @escaping (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}

private struct MenuBarIconGlyph: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .renderingMode(.template)
            .resizable()
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }
}

private struct MenuBarIconImportSheet: View {
    @ObservedObject var store: MenuBarIconStore
    let preview: MenuBarIconStore.ImportPreview
    let dismiss: () -> Void
    @State private var saveFailed = false

    var body: some View {
        VStack(spacing: 16) {
            Text("预览状态栏图标").font(.headline)
            HStack(spacing: 12) {
                sample("浅色模式", foreground: .black, background: Color(white: 0.95))
                sample("深色模式", foreground: .white, background: Color(white: 0.19))
            }
            HStack {
                Spacer()
                Button("取消", action: dismiss).keyboardShortcut(.cancelAction)
                Button("使用此图标", action: save).keyboardShortcut(.defaultAction)
            }
            .disabled(store.isBusy)
        }
        .frame(minWidth: 280)
        .padding(20)
        .onAppear { preview.timing.mark("preview sheet appeared") }
        .interactiveDismissDisabled(store.isBusy)
        .alert("无法导入图标", isPresented: $saveFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("无法保存自定义图标，当前图标保持不变。")
        }
    }

    private func sample(_ title: LocalizedStringKey, foreground: Color, background: Color) -> some View {
        VStack(spacing: 5) {
            MenuBarIconGlyph(image: preview.image)
                .foregroundStyle(foreground)
                .frame(width: 64, height: 32)
                .background(background, in: RoundedRectangle(cornerRadius: 6))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func save() {
        Task { @MainActor in
            do {
                try await store.saveImport(preview)
                dismiss()
            } catch is CancellationError {
                return
            } catch {
                saveFailed = true
            }
        }
    }
}

private struct SettingsChoiceCard<Content: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Content

    var body: some View {
        Button(action: action) {
            label()
                .padding(.horizontal, 10)
                .frame(minWidth: 64, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                        .opacity(selected ? 1 : 0)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SettingsAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let actionTitle: String?
    let action: (() -> Void)?

    init(title: String, message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    init(hotKeyError: HotKeyChangeError, attemptedGlyphs: String) {
        switch hotKeyError {
        case .rejected(.missingPrimaryModifier):
            self.init(
                title: String(localized: "Can’t Use This Shortcut"),
                message: String(localized: "Use at least one of Command, Control or Option.")
            )
        case .rejected(.unreliableModifiers):
            self.init(
                title: String(localized: "Can’t Use This Shortcut"),
                message: String(localized: "Option alone or Option-Shift is unreliable on macOS 15.")
            )
        case .rejected(.reservedBySystem):
            self.init(
                title: String(localized: "Can’t Use This Shortcut"),
                message: String(localized: "This combination belongs to macOS (⌥⌘D shows/hides the Dock; Control-Option is VoiceOver’s).")
            )
        case .rejected(.forbiddenKey):
            self.init(
                title: String(localized: "Can’t Use This Shortcut"),
                message: String(localized: "Escape and Delete can’t be the key.")
            )
        case .registrationFailed:
            self.init(
                title: String(localized: "Couldn’t Register the Shortcut"),
                message: String(
                    format: String(localized: "%@ is already taken by another app. The previous shortcut stays active."),
                    attemptedGlyphs
                )
            )
        }
    }
}

extension LicenseKind {
    var displayTitle: String {
        switch self {
        case .founding: return String(localized: "Founding User")
        case .paid: return String(localized: "Paid")
        }
    }
}

extension DiagnosticReport {
    static let reportedVariants = 0 ... 6

    static func collect(appVersion: String?) -> DiagnosticReport {
        let workspace = NSWorkspace.shared
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return DiagnosticReport(
            appVersion: appVersion,
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            hardwareModel: hardwareModel(),
            language: Bundle.main.preferredLocalizations.first ?? "en",
            appearance: "\(isDark ? "dark" : "light") (\(NSApp.appearance == nil ? "follows system" : "fixed"))",
            reduceTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            increaseContrast: workspace.accessibilityDisplayShouldIncreaseContrast,
            displays: NSScreen.screens.map {
                "\(Int($0.frame.width))x\(Int($0.frame.height))@\(Int($0.backingScaleFactor))x"
            },
            glassPath: glassPath(),
            glassComposite: glassComposite(),
            glassRefresh: TEDockGlassSupportsWindowStateRefresh()
                ? "supported" : "unsupported (no _windowChangedKeyState)",
            glassTint: UserDefaults.standard.object(forKey: "NSGlassTintAmount").map { "\($0)" },
            glassVariants: glassVariantReadings(),
            glassPanels: livePanelReadings(),
            glassPanelsAtFirstActivation: panelsAtFirstActivation
        )
    }

    private static func livePanelReadings() -> [GlassReading] {
        NSApp.windows
            .filter { $0 is DockLiquidGlassPanel }
            .map { window in
                GlassReading(
                    label: "\(Int(window.frame.width))x\(Int(window.frame.height))"
                        + (window.isVisible ? "" : " hidden"),
                    reading: window.contentView?.layer.flatMap { TEDockGlassDescribeLayer($0) },
                    state: glassState(of: window),
                    face: window.contentView?.layer.flatMap { TEDockGlassDescribeFace($0) }
                )
            }
    }

    private static var panelsAtFirstActivation: [GlassReading]?
    private static var firstActivationObserver: NSObjectProtocol?

    static func armFirstActivationSnapshot() {
        guard firstActivationObserver == nil, panelsAtFirstActivation == nil else { return }
        firstActivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            let panels = livePanelReadings()
            guard !panels.isEmpty else { return }
            panelsAtFirstActivation = panels
            if let observer = firstActivationObserver { NotificationCenter.default.removeObserver(observer) }
            firstActivationObserver = nil
        }
    }

    private static func glassState(of window: NSWindow) -> GlassState? {
        guard let variant = DockGlassPresentation.activeSystemVariant,
              let plate = DockGlassPresentation.systemVariantGlassViews(in: window).first,
              let reading = plate.layer.flatMap({ TEDockGlassDescribeLayer($0) }) else { return nil }
        let size = plate.bounds.size
        return classify(
            reading: reading,
            inactive: referenceReading(variant: variant, size: size, activePredicates: false),
            active: referenceReading(variant: variant, size: size, activePredicates: true)
        )
    }

    private static func referenceReading(variant: Int, size: NSSize, activePredicates: Bool) -> String? {
        guard #available(macOS 26.0, *), size.width > 0, size.height > 0 else { return nil }
        let frame = NSRect(origin: .zero, size: size)
        let window: NSWindow = activePredicates
            ? DockLiquidGlassPanel(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
            : NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let glass = NSGlassEffectView(frame: frame)
        glass.contentView = NSView(frame: frame)
        guard TEDockGlassSetSystemVariant(glass, variant) else { return nil }
        window.contentView = NSView(frame: frame)
        window.contentView?.addSubview(glass)
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        _ = TEDockGlassRefreshWindowState(glass)
        return glass.layer.flatMap { TEDockGlassDescribeLayer($0) }
    }

    private static func glassComposite() -> String {
        guard DockGlassPresentation.shouldAttemptTaskbarComposite else { return "off (frosted path)" }
        let backgrounds = NSApp.windows.filter { $0.contentView is DockTaskbarLiquidGlassBackgroundView }.count
        guard backgrounds > 0 else { return "down (bar on the frosted fallback)" }
        return "up (\(backgrounds) background panel\(backgrounds == 1 ? "" : "s"))"
    }

    private static func glassPath() -> String {
        guard DockGlassPresentation.shouldAttemptTaskbarComposite else { return "frosted" }
        if let variant = DockGlassPresentation.activeSystemVariant { return "variant \(variant)" }
        return DockGlassPresentation.configuration.systemVariant == nil
            ? "swiftui clear (variant switched off)"
            : "swiftui clear (no variant selector)"
    }

    private static func glassVariantReadings() -> [GlassReading] {
        guard TEDockGlassSupportsSystemVariant() else { return [] }
        return reportedVariants.map { GlassReading(label: "\($0)", reading: TEDockGlassDescribeVariant($0)) }
    }

    private static func hardwareModel() -> String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

private struct DiagnosticsReportTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.borderType = .bezelBorder
        if let textView = scrollView.documentView as? NSTextView {
            textView.isEditable = false
            textView.isSelectable = true
            textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            textView.textContainerInset = NSSize(width: 6, height: 6)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
        textView.scrollToBeginningOfDocument(nil)
    }
}
