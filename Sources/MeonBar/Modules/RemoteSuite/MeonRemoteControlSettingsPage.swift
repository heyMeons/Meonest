import AppKit
import Carbon
import MeonBarModulesCore
import SwiftUI

struct MeonRemoteControlSettingsPage: View {
    @ObservedObject var store: MeonRemoteSuiteStore

    @State private var hostNameDraft = ""
    @State private var isEditingHostName = false
    @State private var unlockPasswordDraft = ""
    @State private var showUnlockPassword = false
    @State private var isSavingUnlockPassword = false
    @State private var relayClaimDraft = ""
    @State private var copiedDoctor = false

    private static let idleMinuteChoices: [Int] = [1, 3, 5, 10, 15, 30, 60]

    var body: some View {
        let snap = store.rcSnapshot

        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            if let notice = store.lastNotice {
                Text(notice)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, MeonSettingsMetrics.cardInset)
            }

            // 1. Service & Permissions
            MeonSettingsSection(title: "服务与权限") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "远控服务",
                        subtitle: snap.daemonOnline ? "运行中" : "已停用",
                        symbol: "bolt.horizontal.circle.fill",
                        iconColor: Color(nsColor: .systemCyan)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { store.daemonEnabled },
                            set: { store.setDaemonEnabled($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "本机名称",
                        symbol: "desktopcomputer",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        HStack(spacing: 6) {
                            TextField(
                                snap.shownName.isEmpty ? "Mac" : snap.shownName,
                                text: $hostNameDraft,
                                onEditingChanged: { editing in
                                    isEditingHostName = editing
                                }
                            )
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 156)
                            .onSubmit {
                                store.setHostName(hostNameDraft)
                                isEditingHostName = false
                            }

                            if isEditingHostName || (!hostNameDraft.isEmpty && hostNameDraft != snap.rawName && hostNameDraft != snap.shownName) {
                                Button("保存") {
                                    store.setHostName(hostNameDraft)
                                    isEditingHostName = false
                                }
                            }
                        }
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "屏幕录制权限",
                        subtitle: snap.screenRecordingGranted ? nil : "用于向控制端传输画面",
                        symbol: "rectangle.dashed.badge.record",
                        iconColor: Color(nsColor: snap.screenRecordingGranted ? .systemGreen : .systemOrange)
                    ) {
                        permissionControl(granted: snap.screenRecordingGranted, kind: "screen")
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "辅助功能权限",
                        subtitle: snap.accessibilityGranted ? nil : "用于响应远程鼠标与键盘操作",
                        symbol: "cursorarrow.click.2",
                        iconColor: Color(nsColor: snap.accessibilityGranted ? .systemGreen : .systemOrange)
                    ) {
                        permissionControl(granted: snap.accessibilityGranted, kind: "input")
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "锁屏时允许本人设备连入",
                        symbol: "lock.display",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { snap.allowControlWhenLocked },
                            set: { store.setAllowControlWhenLocked($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(!snap.daemonOnline)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "连入时自动解锁屏幕",
                        subtitle: "仅对免确认设备生效；重启后首次登录仍需本机输入",
                        symbol: "key.fill",
                        iconColor: Color(nsColor: (snap.unlockPausedFailed || snap.unlockNeedsRebind) ? .systemOrange : .systemMint)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { snap.autoUnlockEnabled },
                            set: { store.setAutoUnlock($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(!snap.daemonOnline)
                    }

                    if snap.autoUnlockEnabled || snap.hasUnlockPassword || snap.unlockPausedFailed || snap.unlockNeedsRebind {
                        MeonSettingsDivider()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                unlockPasswordStatusBadge(snap)
                                Spacer()
                                Button(store.isTestingAutoUnlock ? "测试中…" : "测试自动解锁") {
                                    store.testAutoUnlock()
                                }
                                .controlSize(.small)
                                .disabled(
                                    !snap.daemonOnline
                                        || !snap.hasUnlockPassword
                                        || snap.unlockNeedsRebind
                                        || store.isTestingAutoUnlock
                                )

                                if snap.hasUnlockPassword {
                                    Button("清除") {
                                        unlockPasswordDraft = ""
                                        showUnlockPassword = false
                                        store.clearUnlockPassword()
                                    }
                                    .controlSize(.small)
                                    .disabled(!snap.daemonOnline || store.isTestingAutoUnlock)
                                }
                            }

                            HStack(spacing: 8) {
                                MeonASCIIPasswordField(
                                    placeholder: "输入本机锁屏密码",
                                    text: $unlockPasswordDraft,
                                    isRevealed: showUnlockPassword,
                                    isEnabled: snap.daemonOnline && !isSavingUnlockPassword,
                                    onSubmit: {
                                        submitUnlockPassword()
                                    }
                                )
                                .frame(height: 22)

                                Button {
                                    showUnlockPassword.toggle()
                                } label: {
                                    Image(systemName: showUnlockPassword ? "eye.slash" : "eye")
                                        .font(.system(size: 12, weight: .medium))
                                        .frame(width: 20, height: 18)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .help(showUnlockPassword ? "隐藏密码" : "显示密码（远控输入时可核对首字母大小写）")
                                .disabled(!snap.daemonOnline)

                                Button(isSavingUnlockPassword ? "校验中…" : "保存至钥匙串") {
                                    submitUnlockPassword()
                                }
                                .controlSize(.small)
                                .disabled(unlockPasswordDraft.isEmpty || isSavingUnlockPassword || !snap.daemonOnline)
                            }
                        }
                        .padding(.horizontal, MeonSettingsMetrics.iconInset)
                        .padding(.vertical, 10)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "插电保持在线",
                        subtitle: "熄屏后主机保持待命，拔电自动恢复休眠",
                        symbol: "cup.and.saucer.fill",
                        iconColor: Color(nsColor: .systemTeal)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { snap.stayAwake },
                            set: { store.setStayAwake($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(!snap.daemonOnline)
                    }
                }
            }

            // 2. File Transfer & AI Agent Skills
            MeonSettingsSection(title: "文件与 AI 工具") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "接收文件目录",
                        subtitle: snap.fileSaveDir.isEmpty ? "~/Downloads" : snap.fileSaveDir,
                        symbol: "folder.fill",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        HStack(spacing: 6) {
                            Button("打开") {
                                store.openFileSaveDirectory()
                            }
                            Button("更改…") {
                                store.chooseFileSaveDirectory()
                            }
                            .disabled(!snap.daemonOnline)
                        }
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "Claude Code & Codex 远控 Skill",
                        subtitle: skillSubtitle(snap.skillState),
                        symbol: "sparkles.rectangle.stack.fill",
                        iconColor: Color(nsColor: .systemPurple)
                    ) {
                        HStack(spacing: 8) {
                            if snap.skillState == "installed" {
                                Label("已安装", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color(nsColor: .systemGreen))
                                Button("卸载") {
                                    store.uninstallAISkills()
                                }
                                .disabled(!snap.daemonOnline)
                            } else {
                                Button(snap.skillState == "outdated" ? "更新 Skill" : "一键安装") {
                                    store.installAISkills()
                                }
                                .disabled(!snap.daemonOnline)
                            }
                        }
                    }
                }
            }

            // 3. Hardware Display & Sleep Guard Options
            MeonSettingsSection(title: "显示器与熄屏") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "外接屏静止熄屏时长",
                        symbol: "moon.zzz.fill",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        Picker("", selection: Binding(
                            get: {
                                Self.idleMinuteChoices.contains(store.config.idleMinutes)
                                    ? store.config.idleMinutes
                                    : 5
                            },
                            set: { store.setIdleMinutes($0) }
                        )) {
                            ForEach(Self.idleMinuteChoices, id: \.self) { mins in
                                Text("\(mins) 分钟").tag(mins)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "测试熄屏效果",
                        subtitle: "15 秒后自动点亮，移动鼠标或按键立即退出",
                        symbol: "sparkles.tv",
                        iconColor: Color(nsColor: .systemGray)
                    ) {
                        Button("测试 15 秒") {
                            store.testBlackoutNow()
                        }
                    }
                }
            }

            // 4. Relays, LAN Discovery & Network Diagnostics
            MeonSettingsSection(title: "网络与中转") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "局域网自动发现",
                        symbol: "wifi",
                        iconColor: Color(nsColor: .systemGreen)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { snap.lanVisible },
                            set: { store.setLANVisible($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(!snap.daemonOnline)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "公网备用中转",
                        subtitle: "直连受阻时自动切换备用通道",
                        symbol: "globe.asia.australia.fill",
                        iconColor: Color(nsColor: .systemTeal)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { snap.publicRelays },
                            set: { store.setPublicRelays($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .disabled(!snap.daemonOnline)
                    }

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("自建中转服务器")
                                .font(MeonSettingsMetrics.titleFont)
                                .foregroundStyle(.primary)
                            Spacer()
                            if !snap.relays.isEmpty {
                                Button("重新测速") {
                                    store.probeRelays()
                                }
                                .controlSize(.small)
                            }
                        }

                        HStack(spacing: 8) {
                            TextField("粘贴中转认领码 rcr1…", text: $relayClaimDraft)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                                .onSubmit {
                                    submitRelayClaim()
                                }

                            Button("绑定中转") {
                                submitRelayClaim()
                            }
                            .controlSize(.small)
                            .disabled(relayClaimDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !snap.daemonOnline)
                        }

                        if !snap.relays.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(snap.relays) { relay in
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(relay.isHealthy ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange))
                                            .frame(width: 6.5, height: 6.5)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(relay.primaryURL)
                                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                                .lineLimit(1)
                                            Text(relay.statusText)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        if relay.state != "home" {
                                            Button("设为主节点") {
                                                store.setPrimaryRelay(relay)
                                            }
                                            .controlSize(.small)
                                        } else {
                                            Button("自动择优") {
                                                store.clearPrimaryRelay()
                                            }
                                            .controlSize(.small)
                                        }

                                        Button("移除") {
                                            store.removeRelay(relay)
                                        }
                                        .controlSize(.small)
                                    }
                                    .padding(.vertical, 3)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, MeonSettingsMetrics.iconInset)
                    .padding(.vertical, 12)

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            MeonSettingsBadgeIcon(
                                symbol: "waveform.path.ecg",
                                color: Color(nsColor: .systemOrange),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("网络连通性诊断")
                                .font(MeonSettingsMetrics.titleFont)
                            Spacer()
                            if let report = store.doctorReport, !report.isEmpty {
                                Button(copiedDoctor ? "已复制" : "复制报告") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(report, forType: .string)
                                    copiedDoctor = true
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                                        copiedDoctor = false
                                    }
                                }
                                .controlSize(.small)
                            }
                            Button(store.isRunningDoctor ? "检测中…" : "运行自检") {
                                store.runNetworkDoctor()
                            }
                            .controlSize(.small)
                            .disabled(store.isRunningDoctor)
                        }

                        if let report = store.doctorReport, !report.isEmpty {
                            ScrollView(.vertical, showsIndicators: true) {
                                Text(report)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .padding(8)
                            }
                            .frame(height: 120)
                            .background(
                                Color(nsColor: .textBackgroundColor).opacity(0.55),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                        }
                    }
                    .padding(.horizontal, MeonSettingsMetrics.iconInset)
                    .padding(.vertical, 12)
                }
            }
        }
        .onAppear {
            hostNameDraft = snap.rawName.isEmpty ? snap.shownName : snap.rawName
            store.setSettingsVisible(true)
        }
        .onDisappear {
            unlockPasswordDraft = ""
            showUnlockPassword = false
            store.setSettingsVisible(false)
        }
        .onChange(of: snap.shownName) { _, newValue in
            if !isEditingHostName {
                hostNameDraft = snap.rawName.isEmpty ? newValue : snap.rawName
            }
        }
    }

    @ViewBuilder
    private func permissionControl(granted: Bool, kind: String) -> some View {
        if granted {
            Label("已授权", systemImage: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemGreen))
        } else {
            HStack(spacing: 6) {
                Button("请求授权") {
                    store.requestPermission(kind)
                }
                Button("系统设置") {
                    store.openPermissionSettings(kind)
                }
            }
        }
    }

    private func skillSubtitle(_ state: String) -> String {
        switch state {
        case "installed":
            return "已写入 ~/.claude/skills 与 ~/.agents/skills"
        case "outdated":
            return "检测到旧版 Skill 定义，建议一键更新至当前版本"
        default:
            return "安装后可让 Claude Code 与 Codex 直接调用受控远程终端"
        }
    }

    @ViewBuilder
    private func unlockPasswordStatusBadge(_ snap: RCSnapshot) -> some View {
        if snap.unlockNeedsRebind {
            Label("远控引擎已更新，请重新输入一次密码并点击「保存至钥匙串」（免系统弹窗）", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemOrange))
        } else if snap.unlockPausedFailed {
            Label("上次自动解锁未通过，请点右侧眼睛核对密码后重新保存", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemOrange))
        } else if snap.hasUnlockPassword {
            Label("已存入钥匙串（本机密码已校验）", systemImage: "checkmark.circle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemGreen))
        } else {
            Label("未设置密码", systemImage: "exclamationmark.circle")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(nsColor: .systemOrange))
        }
    }

    private func submitUnlockPassword() {
        guard !unlockPasswordDraft.isEmpty, !isSavingUnlockPassword else { return }
        let password = unlockPasswordDraft
        isSavingUnlockPassword = true
        store.saveUnlockPassword(password) { ok in
            isSavingUnlockPassword = false
            if ok {
                unlockPasswordDraft = ""
                showUnlockPassword = false
            }
        }
    }

    private func submitRelayClaim() {
        let code = relayClaimDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        store.claimRelay(code)
        relayClaimDraft = ""
    }
}

// MARK: - ASCII-Locked AppKit Password Field (Prevents WeType / Pinyin IME Hijacking)

private enum MeonASCIIInputSourceSwitcher {
    static func currentSource() -> TISInputSource? {
        TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
    }

    static func sourceID(_ src: TISInputSource) -> String? {
        guard let ptr = TISGetInputSourceProperty(src, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    static func isPureASCIILayout(_ src: TISInputSource) -> Bool {
        guard let kindPtr = TISGetInputSourceProperty(src, kTISPropertyInputSourceType) else {
            return false
        }
        let kind = Unmanaged<CFString>.fromOpaque(kindPtr).takeUnretainedValue()
        return CFEqual(kind, kTISTypeKeyboardLayout)
    }

    /// Switches active input source to the user's ASCII-capable keyboard layout (e.g. `ABC`)
    /// before the first keystroke so third-party IMEs like `WeType` never enter Pinyin composition.
    /// Returns the previous input source if a switch occurred so it can be restored on blur.
    static func activateASCIILayout() -> TISInputSource? {
        guard let cur = currentSource() else { return nil }
        if isPureASCIILayout(cur) {
            return nil
        }
        guard let ascii = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return nil
        }
        TISSelectInputSource(ascii)
        return cur
    }

    static func enforceASCIIWhileFocused() {
        guard let cur = currentSource(), !isPureASCIILayout(cur) else { return }
        if let ascii = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() {
            TISSelectInputSource(ascii)
        }
    }

    static func restore(_ saved: TISInputSource?) {
        guard let saved else { return }
        TISSelectInputSource(saved)
    }
}

private final class MeonASCIISecureTextField: NSSecureTextField {
    var onFocusBegan: (() -> Void)?
    var onFocusEnded: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        onFocusBegan?()
        let ok = super.becomeFirstResponder()
        if let editor = currentEditor() as? NSTextView {
            configureASCIIEditor(editor)
        }
        return ok
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        onFocusEnded?()
    }
}

private final class MeonASCIIPlainTextField: NSTextField {
    var onFocusBegan: (() -> Void)?
    var onFocusEnded: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        onFocusBegan?()
        let ok = super.becomeFirstResponder()
        if let editor = currentEditor() as? NSTextView {
            configureASCIIEditor(editor)
        }
        return ok
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        onFocusEnded?()
    }
}

private func configureASCIIEditor(_ editor: NSTextView) {
    editor.isAutomaticQuoteSubstitutionEnabled = false
    editor.isAutomaticDashSubstitutionEnabled = false
    editor.isAutomaticTextReplacementEnabled = false
    editor.isAutomaticSpellingCorrectionEnabled = false
    editor.isContinuousSpellCheckingEnabled = false
    editor.isGrammarCheckingEnabled = false
    editor.inputContext?.discardMarkedText()
}

final class MeonASCIIPasswordContainerView: NSView {
    fileprivate let secureField = MeonASCIISecureTextField()
    fileprivate let plainField = MeonASCIIPlainTextField()

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 22)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupField(secureField)
        setupField(plainField)
        plainField.isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupField(_ field: NSTextField) {
        field.bezelStyle = .roundedBezel
        field.isBordered = true
        field.isBezeled = true
        field.drawsBackground = true
        field.font = .systemFont(ofSize: 12)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.lineBreakMode = .byTruncatingHead
        if #available(macOS 10.12.2, *) {
            field.isAutomaticTextCompletionEnabled = false
        }
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor),
            field.trailingAnchor.constraint(equalTo: trailingAnchor),
            field.topAnchor.constraint(equalTo: topAnchor),
            field.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
}

struct MeonASCIIPasswordField: NSViewRepresentable {
    let placeholder: String
    @Binding var text: String
    let isRevealed: Bool
    let isEnabled: Bool
    let onSubmit: () -> Void

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: MeonASCIIPasswordField
        weak var container: MeonASCIIPasswordContainerView?
        private var savedInputSource: TISInputSource?
        private var isSwitchingRevealMode = false
        private var isFocused = false

        init(_ parent: MeonASCIIPasswordField) {
            self.parent = parent
        }

        deinit {
            if let saved = savedInputSource {
                savedInputSource = nil
                if Thread.isMainThread {
                    MeonASCIIInputSourceSwitcher.restore(saved)
                }
            }
        }

        func handleFocusBegan() {
            isFocused = true
            if savedInputSource == nil {
                savedInputSource = MeonASCIIInputSourceSwitcher.activateASCIILayout()
            } else {
                MeonASCIIInputSourceSwitcher.enforceASCIIWhileFocused()
            }
        }

        func handleFocusEnded() {
            guard !isSwitchingRevealMode else { return }
            isFocused = false
            if let saved = savedInputSource {
                savedInputSource = nil
                MeonASCIIInputSourceSwitcher.restore(saved)
            }
        }

        func syncRevealMode(on view: MeonASCIIPasswordContainerView, revealed: Bool) {
            let targetVisible: NSTextField = revealed ? view.plainField : view.secureField
            let targetHidden: NSTextField = revealed ? view.secureField : view.plainField
            guard targetVisible.isHidden else { return }

            let hadFocus: Bool = {
                guard let win = view.window, let resp = win.firstResponder else { return false }
                if resp === targetHidden { return true }
                if let tv = resp as? NSTextView, tv.delegate === targetHidden {
                    return true
                }
                return isFocused
            }()

            isSwitchingRevealMode = true
            targetVisible.stringValue = targetHidden.stringValue
            targetVisible.isHidden = false
            targetHidden.isHidden = true
            if hadFocus, let win = view.window {
                win.makeFirstResponder(targetVisible)
                if let editor = targetVisible.currentEditor() as? NSTextView {
                    configureASCIIEditor(editor)
                    let end = (targetVisible.stringValue as NSString).length
                    editor.selectedRange = NSRange(location: end, length: 0)
                }
            }
            isSwitchingRevealMode = false
        }

        func controlTextDidChange(_ obj: Notification) {
            MeonASCIIInputSourceSwitcher.enforceASCIIWhileFocused()
            guard let field = obj.object as? NSTextField else { return }
            field.currentEditor()?.inputContext?.discardMarkedText()
            let sanitized = field.stringValue.filter { $0 != "\r" && $0 != "\n" && $0 != "\0" }
            if sanitized != field.stringValue {
                field.stringValue = sanitized
            }
            if let view = container {
                if field === view.secureField && view.plainField.stringValue != sanitized {
                    view.plainField.stringValue = sanitized
                } else if field === view.plainField && view.secureField.stringValue != sanitized {
                    view.secureField.stringValue = sanitized
                }
            }
            if parent.text != sanitized {
                parent.text = sanitized
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            return false
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> MeonASCIIPasswordContainerView {
        let view = MeonASCIIPasswordContainerView()
        context.coordinator.container = view
        let coord = context.coordinator

        for field in [view.secureField, view.plainField] as [NSTextField] {
            field.delegate = coord
            field.placeholderString = placeholder
            field.stringValue = text
            field.isEnabled = isEnabled
        }
        view.secureField.onFocusBegan = { [weak coord] in coord?.handleFocusBegan() }
        view.secureField.onFocusEnded = { [weak coord] in coord?.handleFocusEnded() }
        view.plainField.onFocusBegan = { [weak coord] in coord?.handleFocusBegan() }
        view.plainField.onFocusEnded = { [weak coord] in coord?.handleFocusEnded() }

        coord.syncRevealMode(on: view, revealed: isRevealed)
        return view
    }

    func updateNSView(_ nsView: MeonASCIIPasswordContainerView, context: Context) {
        context.coordinator.parent = self
        for field in [nsView.secureField, nsView.plainField] as [NSTextField] {
            if field.placeholderString != placeholder {
                field.placeholderString = placeholder
            }
            if field.isEnabled != isEnabled {
                field.isEnabled = isEnabled
            }
            if field.stringValue != text {
                field.stringValue = text
            }
        }
        context.coordinator.syncRevealMode(on: nsView, revealed: isRevealed)
    }
}
