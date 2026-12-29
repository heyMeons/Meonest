package com.rc.android.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import com.rc.android.model.AppLanguage
import java.util.Locale

@Immutable
data class RcStrings(
    val isEn: Boolean,

    // Common
    val back: String,
    val close: String,
    val cancel: String,
    val confirm: String,
    val retry: String,
    val settings: String,
    val rotateScreen: String,
    val savedTick: String,

    // Settings
    val secAppearance: String,
    val themeTitle: String,
    val themeSystem: String,
    val themeLight: String,
    val themeDark: String,
    val langTitle: String,
    val langSystem: String,
    val langZh: String,
    val langEn: String,
    val secThisDevice: String,
    val deviceNameLabel: String,
    val deviceIdLabel: String,
    val copyBtn: String,
    val copiedTick: String,
    val deviceNameFootnote: String,
    val secPrimaryRelay: String,
    val relayAuto: String,
    val relayPrimaryFootnote: String,
    val relayAutoFootnote: String,
    val secNetwork: String,
    val netCheckTitle: String,
    val netCheckIdle: String,
    val netCheckRunning: String,
    val netCheckFailedPrefix: String,
    val netCheckStart: String,
    val netCheckBusy: String,
    val netCheckExpand: String,
    val netCheckCollapse: String,
    val netCheckRetest: String,
    val netCheckCopyReport: String,
    val netCheckFootnote: String,
    val secAbout: String,
    val updIdle: String,
    val updChecking: String,
    val updUpToDate: String,
    val updFoundPrefix: String,
    val updDownloadingPrefix: String,
    val updReadySuffix: String,
    val updFailedPrefix: String,
    val updCheckBtn: String,
    val updCheckingBtn: String,
    val updRecheckBtn: String,
    val updNowBtn: String,
    val updUpdatingBtn: String,
    val updInstallBtn: String,

    // Devices Home
    val addComputerDesc: String,
    val pullToRefresh: String,
    val releaseToRefresh: String,
    val scanningLan: String,
    val availableComputers: String,
    val offlineComputers: String,
    val scanningLanEmpty: String,
    val unitDevices: String,
    val homeFootnote: String,
    val initFailedPrefix: String,
    val statusAsking: String,
    val statusSentRemember: String,
    val statusChecking: String,
    val statusUnreachable: String,
    val statusRefused: String,
    val statusOffline: String,
    val statusWaking: String,
    val statusTryingDirect: String,
    val statusDirect: String,
    val statusLanDirect: String,
    val statusRelay: String,
    val statusLan: String,
    val btnRefuse: String,
    val btnAgree: String,
    val btnRemember: String,
    val btnWake: String,
    val btnWaking: String,
    val menuRename: String,
    val menuForget: String,
    val menuRemove: String,
    val menuRecheck: String,
    val menuWake: String,
    val addSheetTitle: String,
    val scanHeroTitle: String,
    val scanHeroSubtitle: String,
    val addSheetOr: String,
    val pastePlaceholder: String,
    val pasteFromClipboard: String,
    val btnAdd: String,

    // QR Scanner
    val scannerTitle: String,
    val scannerTorch: String,
    val scannerAlignHint: String,
    val scannerInvalidCode: String,
    val scannerRecognized: String,
    val scannerPhotoPicker: String,
    val scannerSwitchPaste: String,
    val scannerPermTitle: String,
    val scannerPermSubtitle: String,
    val scannerPermGrant: String,
    val scannerNoQrInPhoto: String,

    // Hub
    val hubAllApps: String,
    val hubEnterFullscreen: String,
    val hubTapFullscreen: String,
    val hubMinimized: String,
    val hubWaitingWindows: String,
    val hubConnecting: String,
    val hubWaitingConsent: String,
    val hubLoadingFrame: String,
    val hubDisconnected: String,
    val hubReconnect: String,
    val hubWaitingDirect: String,
    val hubConnected: String,
    val hubConnFailed: String,
    val monPrimary: String,
    val monScreen: String,
    val monVirtual: String,
    val monKindPersistent: String,
    val monKindTemp: String,
    val monKindAuto: String,
    val closeVirtualDisplay: String,
    val privacyScreen: String,
    val privacyActive: String,
    val privacyStarting: String,
    val privacyStopping: String,
    val privacyTimeout: String,
    val privacyOnDesc: String,
    val privacyOffDesc: String,
    val privacyActiveBtn: String,
    val privacyTurnOnBtn: String,
    val privacyNoPerm: String,
    val privacyAutoEnable: String,
    val lockOnDisconnect: String,
    val lockOnDisconnectForcedDesc: String,
    val createVirtualDisplay: String,

    // Fullscreen
    val fsTrackpad: String,
    val fsDirectTouch: String,
    val fsKeyboard: String,
    val fsGamepad: String,
    val fsMenu: String,
    val gamepadDriverMissing: String,
    val gamepadDriverInstalling: String,
    val gamepadDriverInstalled: String,
    val gamepadDriverFailed: String,
    val btnInstallGamepadDriver: String,
    val fsDisconnect: String,
    val fsDisplay: String,
    val fsQuality: String,
    val fsResolution: String,
    val fsFps: String,
    val fsBitrate: String,
    val fsAuto: String,
    val fsNative: String,
    val fsAudio: String,
    val fsPhoneSpeaker: String,
    val fsPcVolume: String,
    val fsLossless: String,
    val fsStereo: String,
    val fsMono: String,
    val fsRelayOnly: String,
    val fsStatsHud: String,
    val fsReturnHub: String,
    // Fullscreen Control Center (P2 1+4)
    val fsCurrentDisplay: String,
    val fsManage: String,
    val fsHostSpeaker: String,
    val fsStreamToPhone: String,
    val fsNavDisplayTitle: String,
    val fsNavDisplaySub: String,
    /** [fsNavDisplaySub] for a Mac host (no virtual displays). */
    val fsNavDisplaySubMac: String,
    /** [fsNavDisplayTitle] for a Mac host. */
    val fsNavDisplayTitleMac: String,
    val fsNavQualityTitle: String,
    val fsNavQualitySub: String,
    val fsNavGamepadTitle: String,
    val fsNavGamepadSub: String,
    val fsNavSecurityTitle: String,
    val fsNavSecuritySub: String,
    val fsStateOn: String,
    val fsStateOff: String,
    val fsPrivacyOnShort: String,
    val fsSystemControlShort: String,
    val fsAllDisplays: String,
    val fsCurrentBadge: String,
    val fsInUse: String,
    val fsSwitch: String,
    val fsRemove: String,
    val fsBitrateLimit: String,
    val fsChromaTitle: String,
    val fsChromaSave: String,
    val fsChromaSharp: String,
    val fsRelayOnlyTitle: String,
    val fsRelayOnlySub: String,
    val fsShowStatsHudTitle: String,
    val fsAudioSubTitle: String,
    val fsAudioCodec: String,
    val fsAudioChannel: String,
    val fsAudioStd: String,
    val fsAudioLosslessShort: String,
    val fsShowGamepad: String,
    val fsShowGamepadSub: String,
    val fsEditGamepadLayout: String,
    val fsEditGamepadLayoutHint: String,
    val fsGpOpacity: String,
    val fsGpButtonHaptic: String,
    val fsGpGameRumble: String,
    val fsGpHapticStyle: String,
    val fsGpStickEdge: String,
    val fsGpStickEdgeSub: String,
    val fsGpDriverTitle: String,
    val fsGpDriverReadySub: String,
    val fsGpDriverReadyBadge: String,
    val fsGpDriverMissingSub: String,
    val fsGpDriverInstallingSub: String,
    val fsGpDriverFailedSub: String,
    val fsGpDriverUnknownSub: String,
    val fsGpDriverOldBadge: String,
    val fsPrivacyLockedBadge: String,
    val fsPrivacyForcedLockSub: String,
    val fsLockOnDiscNormalSub: String,
    /** [fsLockOnDiscNormalSub] for a Mac host. */
    val fsLockOnDiscMacSub: String,
    val fsSendCtrlAltDel: String,
    val fsSecurityScreenHint: String,
    val fsSentCtrlAltDel: String,
    /** Mac host: the security page's Force Quit (⌥⌘Esc) instead of Ctrl+Alt+Del. */
    val fsForceQuitMac: String,
    val fsSentForceQuitMac: String,
    val fsDisconnectRemote: String,

    // Virtual Display & MainActivity
    val vdModalTitle: String,
    val vdModeAuto: String,
    val vdModeCustom: String,
    val vdCreateBtn: String,
    val vdNoDisplayTitle: String,
    /** Under [vdNoDisplayTitle] for a Mac host, which has no virtual displays. */
    val vdNoDisplayMacHint: String,
    val vdNoDriverTitle: String,
    val vdInstallingDriver: String,
    val vdInstallDriverBtn: String,
    val vdDriverFailed: String,
    val toastBackAgain: String,
    val toastRechecking: String,
    val toastWakeSent: String,
    val incomingAskTitleFmt: String,
    val incomingAskSubtitle: String,
) {
    // File transfer
    fun fileSendTo(count: Int) = if (isEn) "Send to a computer ($count)" else "发送 $count 项到电脑"
    val fileOffline get() = if (isEn) "No computers found yet" else "暂未发现在线电脑"
    val fileRefresh get() = if (isEn) "Refresh" else "刷新"
    val fileSend get() = if (isEn) "Files" else "文件"
    val textTile get() = if (isEn) "Text" else "文字"
    val textSend get() = if (isEn) "Send" else "发送"
    fun textSendTo(name: String) = if (isEn) "Send text to $name" else "发文字给 $name"
    val textChooseTarget get() = if (isEn) "Send text to a computer" else "发送文字到电脑"
    val textInvalid get() = if (isEn) "Enter valid text up to 64 KiB" else "请输入有效文字，最多 64 KiB"
    val textOpenLink get() = if (isEn) "Open link" else "打开链接"
    val textReceived get() = if (isEn) "Incoming text" else "收到文字"
    fun textFrom(name: String) = if (isEn) "Text from $name" else "$name 发来文字"
    val textInputPlaceholder get() = if (isEn) "Enter text or link to send" else "输入要发送的文字或链接"
    val textTapToPreview get() = if (isEn) "Tap to preview" else "点按查看全文"
    val textPreviewTitle get() = if (isEn) "Received text" else "收到的文字"
    val textActionFailed get() = if (isEn) "Action failed. Try again." else "操作失败，请重试"
    val textReceiptFailed get() = if (isEn) "Could not send receipt" else "未能确认收件"
    val fileIncomingSection get() = if (isEn) "Transfers" else "收发记录"
    val fileConfirmCountdown get() = if (isEn) "Expires in 30s" else "30 秒后自动取消"
    val fileChooseDeviceHint get() = if (isEn) "Choose an online computer" else "选择一台在线电脑"
    val fileRunning get() = if (isEn) "Transferring" else "传输中"
    val fileComplete get() = if (isEn) "Completed" else "已完成"
    fun fileOpenFailed(reason: String?) = if (isEn) "Cannot open: $reason" else "无法打开：$reason"
    val fileNoViewer get() = if (isEn) "No app can open this item. Find it in Files." else "没有应用可打开此项，请在系统文件管理器中查看"
    val fileOpen get() = if (isEn) "Open" else "打开"
    val fileNoItems get() = if (isEn) "Nothing to send" else "没有可发送的内容"
    val fileUnreadable get() = if (isEn) "Cannot read selected files" else "无法读取所选文件"
    fun fileSkipped(count: Int) = if (isEn) "Skipped: $count unreadable" else "跳过 $count 个无法读取的文件"
    val fileCacheError get() = if (isEn) "Cannot create a temporary folder" else "无法创建缓存目录"
    val fileStartError get() = if (isEn) "Could not start the transfer" else "未能启动文件传输"
    val fileFailed get() = if (isEn) "Transfer failed" else "传输失败"
    fun fileTransferError(reason: String?) =
        if (reason.isNullOrBlank()) fileFailed else if (isEn) "$fileFailed: $reason" else "$fileFailed：$reason"
    fun fileSaveError(reason: String?) = if (isEn) "Save failed: $reason" else "保存失败：$reason"
    val fileSending get() = if (isEn) "Transferring" else "正在传输"
    fun fileSendingTo(name: String) = if (isEn) "Sending to $name" else "发送至 $name"
    fun filePreparingTo(name: String) = if (isEn) "Preparing for $name" else "准备发送至 $name"
    fun fileSentTo(name: String) = if (isEn) "Sent to $name" else "已发送至 $name"
    fun fileSentToast(label: String, name: String) =
        if (isEn) "Sent $label to $name" else "已发送 $label 到 $name"
    val filePreparingShort get() = if (isEn) "Preparing" else "准备中"
    val filePreparingReading get() = if (isEn) "Reading files…" else "正在读取文件…"
    val fileSendingWaiting get() = if (isEn) "Sending…" else "发送中…"
    fun fileUploadQueueExtra(extraCount: Int) =
        if (isEn) "+$extraCount more" else "另有 $extraCount 项"
    val fileNotification get() = if (isEn) "Transfer in progress" else "传输中"

    // Redesigned Hub & SMS OTP Quick-Fill
    val hubContinueFullscreen get() = if (isEn) "Resume Fullscreen" else "继续全屏桌面"
    val hubDisconnectShort get() = if (isEn) "Disconnect" else "断开"
    val hubSessionLiveBadge get() = if (isEn) "Session active" else "会话在线"
    val hubSectionAi get() = if (isEn) "Mac AI Cockpit" else "Mac AI 状态"
    val hubAiTasksTitle get() = if (isEn) "AI Tasks" else "AI 任务"
    val hubAiQuotaTitle get() = if (isEn) "AI Quota" else "AI 额度"
    val hubAiIdleText get() = if (isEn) "No running AI tasks right now" else "当前没有运行中的 AI 任务"
    val hubAiAllIdleBadge get() = if (isEn) "Idle" else "空闲"
    fun hubAiRunningBadge(count: Int) = if (isEn) "$count running" else "$count 运行中"
    fun hubAiAttentionBadge(count: Int) = if (isEn) "$count waiting" else "$count 待确认"
    val hubAiSyncing get() = if (isEn) "Syncing Mac AI snapshot…" else "正在同步 Mac AI 状态…"
    val hubAiUnavailable get() = if (isEn) "No MeonBar snapshot detected on Mac" else "未检测到 Mac 端 MeonBar 快照"
    val hubAiRetry get() = if (isEn) "Refresh" else "重试"
    val hubSectionTransfer get() = if (isEn) "Quick Transfer" else "快传与文件"
    val hubActionSendFile get() = if (isEn) "Send Files" else "发文件"
    val hubActionSendClipboard get() = if (isEn) "Clipboard" else "推剪贴板"
    val hubActionSendText get() = if (isEn) "Send Text" else "发文字"
    val hubActionBrowseFiles get() = if (isEn) "Mac Files" else "浏览电脑"
    val hubClipboardEmpty get() = if (isEn) "Clipboard is empty" else "手机剪贴板为空"
    fun hubClipboardSent(name: String) = if (isEn) "Sent clipboard to $name" else "已推送剪贴板到 $name"
    val hubSectionControls get() = if (isEn) "Quick Controls" else "实机快控"
    val hubDisplayOrientTitle get() = if (isEn) "Mac Display Orientation" else "Mac 虚拟屏方向"
    val hubDisplayOrientSub get() = if (isEn) "Switch Mac virtual display orientation without opening desktop" else "无需进桌面即可快速切换虚拟屏方向"
    val hubOrientLandscape get() = if (isEn) "Landscape" else "横屏"
    val hubOrientPortrait get() = if (isEn) "Portrait" else "竖屏"
    val hubOrientRestore get() = if (isEn) "Restore" else "还原"
    val hubLockMacTitle get() = if (isEn) "Lock Mac Now" else "立即锁屏 Mac"
    val hubLockMacSub get() = if (isEn) "Same as ⌃⌘Q without opening the desktop" else "等同 ⌃⌘Q，无需进入桌面"
    val hubLockMacBtn get() = if (isEn) "Lock" else "锁屏"
    val hubActionLandscapeSent get() = if (isEn) "Switched Mac to landscape" else "已切换 Mac 为横屏"
    val hubActionPortraitSent get() = if (isEn) "Switched Mac to portrait" else "已切换 Mac 为竖屏"
    val hubActionRestoreSent get() = if (isEn) "Restored Mac display" else "已还原 Mac 原始分辨率"
    val hubActionLockSent get() = if (isEn) "Locked Mac screen" else "已锁屏 Mac"
    val hubDisplayOrientShort get() = if (isEn) "Virtual Display" else "虚拟屏"
    val hubLockMacShort get() = if (isEn) "Lock Mac" else "锁屏"
    fun hubAiAttentionBanner(count: Int) =
        if (isEn) "$count AI tasks waiting for approval" else "$count 项 AI 任务待确认"
    val hubAiOfflineCacheBadge get() = if (isEn) "Cached" else "离线缓存"
    val scannerScanShort get() = if (isEn) "Scan QR" else "扫一扫"
    val fsConnectingBackHub get() = if (isEn) "Back to Hub" else "返回工作台"
    val fileTargetOffline get() = if (isEn) "This computer is offline. Turn it on before sending." else "目标电脑未在线，请开机后再发"
    val fileReceiveTitle get() = if (isEn) "Accept these files?" else "接收这些文件？"
    val fileReceive get() = if (isEn) "Receive" else "接收"
    val fileInstall get() = if (isEn) "Install" else "安装"
    val apkPackageFallbackVersion get() = if (isEn) "APK Package" else "APK 安装包"
    fun apkReceivingPct(pct: Int) = if (isEn) "Receiving $pct%" else "接收中 $pct%"
    val apkReceivingPreparing get() = if (isEn) "Receiving…" else "接收中…"
    val apkReadyStatus get() = if (isEn) "Downloaded" else "已下载"
    val apkBubblePending get() = if (isEn) "Receive" else "待接收"
    val apkBubbleReady get() = if (isEn) "Install" else "待安装"
    val apkBubbleRetry get() = if (isEn) "Retry" else "重试"
    val fsNavGeneralTitle get() = if (isEn) "General" else "通用设置"
    val secControl get() = if (isEn) "Touch & Gestures" else "触控与手势"
    val pinchZoomTitle get() = if (isEn) "Two-Finger Pinch Zoom" else "双指缩放画面"
    val pinchZoomSubtitle get() = if (isEn) {
        "Lock canvas scale when off to prevent accidental zoom on two-finger right-click"
    } else {
        "关闭后锁定画面比例，防止双指轻点右键时误触发缩放"
    }
    val foldableLaptopAutoTitle get() = if (isEn) {
        "Auto Foldable Laptop Mode"
    } else {
        "折叠屏转向/半折自动笔记本模式"
    }
    val foldableLaptopAutoSubtitle get() = if (isEn) {
        "Split 50/50 into top desktop and bottom full keyboard + trackpad on fold or rotation"
    } else {
        "折叠屏屏幕转向或半折悬停时，自动切换上桌面、下键盘与触控板五五分屏"
    }

    // Hub offline / wake / reconnect availability states
    val hubStatusOffline get() = if (isEn) "Computer is offline" else "电脑已离线"
    val hubStatusUnreachable get() = if (isEn) "Unable to reach computer" else "无法连接电脑"
    val hubStatusRefused get() = if (isEn) "Connection refused by computer" else "对方拒绝连接"
    val hubStatusWaking get() = if (isEn) "Waking computer…" else "正在唤醒电脑…"
    val hubStatusChecking get() = if (isEn) "Checking connection…" else "正在检测连接…"
    val hubStatusRemoved get() = if (isEn) "Computer removed" else "该电脑已移除"
    val hubBadgeOffline get() = if (isEn) "Offline" else "离线"
    val hubBadgeUnreachable get() = if (isEn) "No response" else "未响应"
    val hubBadgeRefused get() = if (isEn) "Refused" else "已拒绝"
    val hubBadgeWaking get() = if (isEn) "Waking" else "唤醒中"
    val hubBadgeChecking get() = if (isEn) "Checking" else "检测中"
    val hubBadgeRemoved get() = if (isEn) "Removed" else "已失效"
    val hubBadgeDisconnected get() = if (isEn) "Disconnected" else "会话已断开"
    val hubBadgeConnecting get() = if (isEn) "Connecting" else "连接中"
    val hubWakeBtn get() = if (isEn) "Wake Computer" else "唤醒电脑"
    val hubWakeRetryBtn get() = if (isEn) "Wake Again" else "再次唤醒"
    val hubWakingBtn get() = if (isEn) "Waking…" else "正在唤醒…"
    val hubRetryConnBtn get() = if (isEn) "Retry Connection" else "重试连接"
    val hubBackToDevicesBtn get() = if (isEn) "Back to Computers" else "返回设备列表"
    val hubCancelConnectBtn get() = if (isEn) "Cancel" else "取消"
    val hubWakeTimedOutHint get() = if (isEn) {
        "Computer did not come online yet. Check power or network."
    } else {
        "未检测到电脑上线，请检查电源或网络"
    }
    val hubNoWakeUnrememberedHint get() = if (isEn) {
        "Trust each other while online to enable remote wake"
    } else {
        "需在电脑在线时互点「记住」才能远程唤醒"
    }
    val hubNoWakeNoMacHint get() = if (isEn) {
        "Connect once while online to enable remote wake automatically"
    } else {
        "在线连接一次后自动支持远程唤醒"
    }
    val hubDeviceRemovedHint get() = if (isEn) {
        "This computer was removed or unpaired"
    } else {
        "该设备已被移除或取消配对"
    }
    val hubAiOfflineHint get() = if (isEn) {
        "Computer offline · syncs automatically once back online"
    } else {
        "电脑离线，上线后自动同步"
    }
    val hubActionOfflineWakeToast get() = if (isEn) {
        "Computer is offline. Wake it above first."
    } else {
        "电脑已离线，请先在上方唤醒电脑"
    }
    val hubActionOfflineToast get() = if (isEn) {
        "Computer is offline. Wait for it to come back online."
    } else {
        "电脑已离线，请待其上线后重试"
    }
    val hubBrowseNeedRememberToast get() = if (isEn) {
        "Trust this computer or open fullscreen first to browse files"
    } else {
        "需先互点「记住」或进入全屏后浏览文件"
    }

    // Unified bottom-right keyboard orb (tap: floating keyboard, long-press + slide left: system IME)
    val kbOrbFloatingLabel get() = if (isEn) "Floating Keyboard" else "悬浮键盘"
    val kbOrbSystemImeLabel get() = if (isEn) "System Keyboard" else "系统输入法"
    val kbOrbCancelLabel get() = if (isEn) "Release to cancel" else "松手取消"
    val kbOrbToggleDesc get() = if (isEn) {
        "Tap for floating keyboard, hold and slide left for system keyboard"
    } else {
        "单击悬浮键盘，长按向左滑唤起系统输入法"
    }
    val kbOrbShortcutBarBtn get() = if (isEn) "Open Shortcut Bar" else "打开快捷键盘条"

    // Design compliance & safety confirmations
    val forgetConfirmTitle get() = if (isEn) "Forget this computer?" else "忘记这台电脑？"
    fun forgetConfirmMessage(name: String) = if (isEn) {
        "You will need to pair with \"$name\" again to connect or wake it remotely."
    } else {
        "移除后需重新配对才能连接或远程唤醒「$name」"
    }
    val forgetConfirmBtn get() = if (isEn) "Forget Computer" else "忘记此电脑"
    val fsHintRdpFallback get() = if (isEn) {
        "Remote desktop is locked or switched to an RDP session"
    } else {
        "电脑已锁屏或被远程桌面接管，请在电脑端确认"
    }
    val fsHintMacPermFallback get() = if (isEn) {
        "Mac needs Screen Recording or Accessibility permission"
    } else {
        "请在 Mac 系统设置中授予屏幕录制与辅助功能权限"
    }
    val fileBrowserClearFilter get() = if (isEn) "Clear Filter" else "清空筛选"
    fun fileBrowserNoMatch(query: String) = if (isEn) {
        "No files matching \"$query\""
    } else {
        "未找到包含「$query」的文件"
    }
    val agentWebLoadErrorTitle get() = if (isEn) "Page failed to load" else "页面加载失败"
    val agentWebLoadErrorRetry get() = if (isEn) "Reload" else "重新加载"
    val agentWebOpenExternal get() = if (isEn) "Open in Browser" else "外部浏览器打开"
    fun filePendingSummary(name: String, count: Int, size: String) =
        if (isEn) "$name · $count to receive · $size" else "$name · 待收 $count 项 · $size"
    fun fileReceived(name: String) = if (isEn) "Received: $name" else "已接收：$name"

    fun countDevices(n: Int): String = if (isEn) "$n" else "$n $unitDevices"
    fun incomingAskTitle(name: String): String =
        if (isEn) "\"$name\" wants to remember this device" else "「$name」想记住这台手机"
    fun monitorTitle(index: Int, primary: Boolean, isVirtual: Boolean, slot: Int): String = when {
        isVirtual -> if (slot > 0) "$monVirtual $slot" else "$monVirtual ${index + 1}"
        primary -> "$monPrimary ${index + 1}"
        else -> "$monScreen ${index + 1}"
    }
    fun monitorDisplayName(m: com.rc.android.model.MonitorInfo): String =
        if (m.hasHardwareModelName) {
            m.name.trim()
        } else {
            monitorTitle(m.index, m.primary, m.isVirtual, m.slot)
        }
    fun monitorKind(kind: Int): String = when (kind) {
        1 -> monKindPersistent
        2 -> monKindTemp
        3 -> monKindAuto
        else -> ""
    }
}

val ZhRcStrings = RcStrings(
    isEn = false,
    back = "返回",
    close = "关闭",
    cancel = "取消",
    confirm = "确定",
    retry = "重试",
    settings = "设置",
    rotateScreen = "切换横竖屏",
    savedTick = "✓ 已保存",

    secAppearance = "外观与语言",
    themeTitle = "外观主题",
    themeSystem = "跟随系统",
    themeLight = "浅色",
    themeDark = "深色",
    langTitle = "语言",
    langSystem = "跟随系统",
    langZh = "中文",
    langEn = "English",
    secThisDevice = "本机",
    deviceNameLabel = "设备名称",
    deviceIdLabel = "设备 ID",
    copyBtn = "复制",
    copiedTick = "✓ 已复制",
    deviceNameFootnote = "电脑上看到的这台手机的名称，留空则使用手机型号；设备 ID 可用于批量部署免确认授权",
    secPrimaryRelay = "首选中转",
    relayAuto = "不设首选（自动）",
    relayPrimaryFootnote = "走中转时固定走首选；它不可用时自动换到别的中转，恢复后再换回",
    relayAutoFootnote = "每次连接自动选最快的自建中转，变慢时中途换",
    secNetwork = "网络",
    netCheckTitle = "网络检测",
    netCheckIdle = "检测当前网络、IPv6、NAT 与中转连通性",
    netCheckRunning = "正在检测，约 3~5 秒…",
    netCheckFailedPrefix = "检测失败：",
    netCheckStart = "开始检测",
    netCheckBusy = "检测中…",
    netCheckExpand = "展开 ▾",
    netCheckCollapse = "收起 ▴",
    netCheckRetest = "重测",
    netCheckCopyReport = "复制诊断报告",
    netCheckFootnote = "仅作只读检测，不会修改手机网络设置",
    secAbout = "关于",
    updIdle = "手动检查，不会主动打扰",
    updChecking = "正在检查更新…",
    updUpToDate = "已是最新版本",
    updFoundPrefix = "发现新版本 v",
    updDownloadingPrefix = "正在下载 v",
    updReadySuffix = " 已下载",
    updFailedPrefix = "更新失败：",
    updCheckBtn = "检查更新",
    updCheckingBtn = "检查中…",
    updRecheckBtn = "再次检查",
    updNowBtn = "立即更新",
    updUpdatingBtn = "更新中…",
    updInstallBtn = "安装",

    addComputerDesc = "添加电脑（长按直接扫码）",
    pullToRefresh = "下拉刷新",
    releaseToRefresh = "松手刷新",
    scanningLan = "正在扫描局域网…",
    availableComputers = "发现设备",
    offlineComputers = "离线",
    scanningLanEmpty = "正在扫描局域网内的电脑…",
    unitDevices = "台",
    homeFootnote = "下拉刷新局域网电脑 · 远程连接点右上角 +（长按直接扫码）",
    initFailedPrefix = "初始化失败：",
    statusAsking = "请求互相记住",
    statusSentRemember = "已发送记住请求 · 等待电脑端同意",
    statusChecking = "检测连接中…",
    statusUnreachable = "无法连接",
    statusRefused = "对方拒绝连接",
    statusOffline = "离线",
    statusWaking = "正在唤醒，等待电脑上线…",
    statusTryingDirect = "正在尝试直连",
    statusDirect = "直连",
    statusLanDirect = "局域网直连",
    statusRelay = "中转",
    statusLan = "局域网",
    btnRefuse = "拒绝",
    btnAgree = "同意",
    btnRemember = "记住",
    btnWake = "唤醒",
    btnWaking = "唤醒中…",
    menuRename = "重命名",
    menuForget = "忘记此电脑",
    menuRemove = "从列表移除",
    menuRecheck = "重新检测连接",
    menuWake = "远程唤醒电脑",
    addSheetTitle = "添加电脑或中转",
    scanHeroTitle = "扫一扫连接",
    scanHeroSubtitle = "对准电脑屏幕二维码，或从相册选择图片",
    addSheetOr = "或粘贴文字连接码 / 中转码",
    pastePlaceholder = "粘贴 rc1… 连接码或 rcr1… 中转码",
    pasteFromClipboard = "从剪贴板粘贴",
    btnAdd = "添加",

    scannerTitle = "扫一扫",
    scannerTorch = "手电筒",
    scannerAlignHint = "对准电脑上的连接二维码（也支持中转码）",
    scannerInvalidCode = "这不是 Meonow 连接码",
    scannerRecognized = "识别成功 · 正在添加…",
    scannerPhotoPicker = "相册选图",
    scannerSwitchPaste = "手动粘贴码",
    scannerPermTitle = "需要相机权限以扫描二维码",
    scannerPermSubtitle = "你也可以直接从相册选图，无需相机权限",
    scannerPermGrant = "授权相机",
    scannerNoQrInPhoto = "图片中未识别到有效的连接二维码",

    hubAllApps = "全部",
    hubEnterFullscreen = "进入全屏",
    hubTapFullscreen = "轻点进入全屏",
    hubMinimized = "已最小化",
    hubWaitingWindows = "等待同步运行中窗口（点上方画面直接进入桌面）",
    hubConnecting = "连接中…",
    hubWaitingConsent = "等待电脑允许…",
    hubLoadingFrame = "正在加载画面…",
    hubDisconnected = "连接已断开",
    hubReconnect = "重新连接",
    hubWaitingDirect = "等待直连恢复…",
    hubConnected = "已连接",
    hubConnFailed = "连接失败",
    monPrimary = "主屏",
    monScreen = "屏幕",
    monVirtual = "虚拟屏",
    monKindPersistent = "常驻",
    monKindTemp = "临时",
    monKindAuto = "自动",
    closeVirtualDisplay = "关闭虚拟屏",
    privacyScreen = "隐私屏",
    privacyActive = "隐私屏已开启",
    privacyStarting = "正在开启…",
    privacyStopping = "正在关闭…",
    privacyTimeout = "主机尚未确认，请重试",
    privacyOnDesc = "断开后将自动锁定对方电脑",
    privacyOffDesc = "开启后，对方屏幕不再显示桌面",
    privacyActiveBtn = "关闭",
    privacyTurnOnBtn = "开启",
    privacyNoPerm = "仅免确认设备（我的设备）可用",
    privacyAutoEnable = "连接此电脑时自动开启",
    lockOnDisconnect = "断开后自动锁屏",
    lockOnDisconnectForcedDesc = "隐私屏开启期间自动生效",
    createVirtualDisplay = "新建虚拟屏",

    fsTrackpad = "触控板",
    fsDirectTouch = "直触",
    fsKeyboard = "键盘",
    fsGamepad = "手柄",
    fsMenu = "更多",
    gamepadDriverMissing = "电脑未安装虚拟手柄驱动，手柄输入暂不可用",
    gamepadDriverInstalling = "正在电脑端安装虚拟手柄驱动…",
    gamepadDriverInstalled = "手柄驱动已安装",
    gamepadDriverFailed = "手柄驱动安装失败",
    btnInstallGamepadDriver = "安装手柄驱动",
    fsDisconnect = "断开连接",
    fsDisplay = "显示器",
    fsQuality = "画质",
    fsResolution = "分辨率",
    fsFps = "帧率",
    fsBitrate = "码率",
    fsAuto = "自动",
    fsNative = "原生",
    fsAudio = "声音",
    fsPhoneSpeaker = "手机播放",
    fsPcVolume = "电脑音量",
    fsLossless = "无损 PCM",
    fsStereo = "立体声",
    fsMono = "单声道",
    fsRelayOnly = "仅走中转",
    fsStatsHud = "状态浮窗",
    fsReturnHub = "返回导播台",
    fsCurrentDisplay = "当前显示器",
    fsManage = "管理",
    fsHostSpeaker = "对方扬声器",
    fsStreamToPhone = "传回手机",
    fsNavDisplayTitle = "显示器与虚拟屏",
    fsNavDisplaySub = "切屏 · 新建或移除虚拟屏",
    fsNavDisplaySubMac = "切换 Mac 的显示器",
    fsNavDisplayTitleMac = "显示器",
    fsNavQualityTitle = "画面与连接方式",
    fsNavQualitySub = "分辨率 · 帧率 · 码率 · 文字清晰",
    fsNavGamepadTitle = "虚拟手柄与键位",
    fsNavGamepadSub = "Xbox 叠加层 · 自定义按键布局",
    fsNavSecurityTitle = "安全与隐私",
    fsNavSecuritySub = "隐私屏 · 自动锁屏 · 系统控制",
    fsStateOn = "已开启",
    fsStateOff = "已关闭",
    fsPrivacyOnShort = "隐私屏开",
    fsSystemControlShort = "系统控制",
    fsAllDisplays = "所有显示器",
    fsCurrentBadge = "当前",
    fsInUse = "使用中",
    fsSwitch = "切换",
    fsRemove = "移除",
    fsBitrateLimit = "码率上限",
    fsChromaTitle = "色彩与流量",
    fsChromaSave = "省流模式",
    fsChromaSharp = "文字清晰 (4:4:4)",
    fsRelayOnlyTitle = "只走中转节点",
    fsRelayOnlySub = "弱网或校园网直连失败时开启",
    fsShowStatsHudTitle = "左上角显示帧率与延迟",
    fsAudioSubTitle = "音频编码与声道",
    fsAudioCodec = "编码格式",
    fsAudioChannel = "声道",
    fsAudioStd = "标准",
    fsAudioLosslessShort = "无损",
    fsShowGamepad = "显示虚拟手柄",
    fsShowGamepadSub = "Xbox 360 映射（9 组可调键位 · 横竖屏独立）",
    fsEditGamepadLayout = "编辑按键布局",
    fsEditGamepadLayoutHint = "拖动 · 大小 · 显隐 · 重置",
    fsGpOpacity = "整体透明度",
    fsGpButtonHaptic = "按键触感强度",
    fsGpGameRumble = "游戏震动反馈",
    fsGpHapticStyle = "按键触感手感",
    fsGpStickEdge = "摇杆边缘轻触反馈",
    fsGpStickEdgeSub = "推至满偏时轻微震动提示",
    fsGpDriverTitle = "ViGEm 虚拟手柄驱动",
    fsGpDriverReadySub = "主机已就绪，支持游戏直连",
    fsGpDriverReadyBadge = "已就绪",
    fsGpDriverMissingSub = "主机尚未安装驱动，点击一键安装",
    fsGpDriverInstallingSub = "正在电脑端安装虚拟手柄驱动…",
    fsGpDriverFailedSub = "驱动安装失败，请点击重试",
    fsGpDriverUnknownSub = "对方电脑版本较旧，请先更新电脑端",
    fsGpDriverOldBadge = "版本较旧",
    fsPrivacyLockedBadge = "已锁定",
    fsPrivacyForcedLockSub = "隐私屏开启时强制锁定，防止断开泄露",
    fsLockOnDiscNormalSub = "断开远程会话时自动锁定 Windows",
    fsLockOnDiscMacSub = "断开远程会话时自动锁定 Mac",
    fsSendCtrlAltDel = "发送 Ctrl + Alt + Del",
    fsSecurityScreenHint = "安全界面",
    fsSentCtrlAltDel = "已发送 Ctrl + Alt + Del",
    fsForceQuitMac = "强制退出应用",
    fsSentForceQuitMac = "已发送 ⌥⌘Esc（强制退出应用）",
    fsDisconnectRemote = "断开远程连接",

    vdModalTitle = "新建虚拟屏",
    vdModeAuto = "自动适配手机",
    vdModeCustom = "自定义",
    vdCreateBtn = "创建",
    vdNoDisplayTitle = "对方没有可用显示器",
    vdNoDisplayMacHint = "Mac 没有可用的屏幕：请唤醒 Mac 或连接显示器，画面会自动恢复",
    vdNoDriverTitle = "对方没有显示器，且未安装虚拟屏驱动",
    vdInstallingDriver = "正在远程安装虚拟屏驱动…",
    vdInstallDriverBtn = "远程安装",
    vdDriverFailed = "虚拟屏驱动安装失败",
    toastBackAgain = "再滑一次断开并返回电脑列表",
    toastRechecking = "正在重新检测连接…",
    toastWakeSent = "已发送远程唤醒指令，等待电脑上线…",
    incomingAskTitleFmt = "「%s」想记住这台手机",
    incomingAskSubtitle = "同意后，这台电脑以后可以直接连接",
)

val EnRcStrings = RcStrings(
    isEn = true,
    back = "Back",
    close = "Close",
    cancel = "Cancel",
    confirm = "Confirm",
    retry = "Retry",
    settings = "Settings",
    rotateScreen = "Rotate",
    savedTick = "✓ Saved",

    secAppearance = "Appearance & Language",
    themeTitle = "Theme",
    themeSystem = "Auto",
    themeLight = "Light",
    themeDark = "Dark",
    langTitle = "Language",
    langSystem = "Auto",
    langZh = "中文",
    langEn = "English",
    secThisDevice = "This Device",
    deviceNameLabel = "Device Name",
    deviceIdLabel = "Device ID",
    copyBtn = "Copy",
    copiedTick = "✓ Copied",
    deviceNameFootnote = "Name shown on computers (blank uses phone model); Device ID can be used with `set allow`",
    secPrimaryRelay = "Primary Relay",
    relayAuto = "Auto (Fastest)",
    relayPrimaryFootnote = "Uses this relay first; automatically fails over if unreachable",
    relayAutoFootnote = "Automatically selects the fastest self-hosted relay",
    secNetwork = "Network",
    netCheckTitle = "Network Diagnostics",
    netCheckIdle = "Check network, IPv6, NAT, and relay reachability",
    netCheckRunning = "Running diagnostics (~3–5s)…",
    netCheckFailedPrefix = "Failed: ",
    netCheckStart = "Run Check",
    netCheckBusy = "Checking…",
    netCheckExpand = "Show ▾",
    netCheckCollapse = "Hide ▴",
    netCheckRetest = "Retest",
    netCheckCopyReport = "Copy Report",
    netCheckFootnote = "Read-only diagnostics; never changes device network settings",
    secAbout = "About",
    updIdle = "Manual check only",
    updChecking = "Checking for updates…",
    updUpToDate = "Up to date",
    updFoundPrefix = "Update available v",
    updDownloadingPrefix = "Downloading v",
    updReadySuffix = " ready",
    updFailedPrefix = "Update failed: ",
    updCheckBtn = "Check Update",
    updCheckingBtn = "Checking…",
    updRecheckBtn = "Check Again",
    updNowBtn = "Update Now",
    updUpdatingBtn = "Updating…",
    updInstallBtn = "Install",

    addComputerDesc = "Add computer (long-press to scan QR)",
    pullToRefresh = "Pull to refresh",
    releaseToRefresh = "Release to refresh",
    scanningLan = "Scanning local network…",
    availableComputers = "Discovered Devices",
    offlineComputers = "Offline",
    scanningLanEmpty = "Scanning for computers on LAN…",
    unitDevices = "",
    homeFootnote = "Pull to refresh LAN · Tap + to connect remotely (long-press to scan)",
    initFailedPrefix = "Init failed: ",
    statusAsking = "Wants to remember each other",
    statusSentRemember = "Request sent · waiting for approval",
    statusChecking = "Checking connection…",
    statusUnreachable = "Unreachable",
    statusRefused = "Connection refused",
    statusOffline = "Offline",
    statusWaking = "Waking, waiting for computer…",
    statusTryingDirect = "Trying direct…",
    statusDirect = "Direct",
    statusLanDirect = "LAN Direct",
    statusRelay = "Relay",
    statusLan = "LAN",
    btnRefuse = "Decline",
    btnAgree = "Accept",
    btnRemember = "Trust",
    btnWake = "Wake",
    btnWaking = "Waking…",
    menuRename = "Rename",
    menuForget = "Forget Computer",
    menuRemove = "Remove",
    menuRecheck = "Retry Connection",
    menuWake = "Wake Computer",
    addSheetTitle = "Add Computer or Relay",
    scanHeroTitle = "Scan QR Code",
    scanHeroSubtitle = "Point at a desktop QR code or pick an image from Photos",
    addSheetOr = "Or paste a connection / relay code",
    pastePlaceholder = "Paste rc1… or rcr1… code",
    pasteFromClipboard = "Paste",
    btnAdd = "Add",

    scannerTitle = "Scan QR",
    scannerTorch = "Flashlight",
    scannerAlignHint = "Align desktop connection or relay QR code in frame",
    scannerInvalidCode = "Not a Meonow QR code",
    scannerRecognized = "Recognized · adding…",
    scannerPhotoPicker = "Photos",
    scannerSwitchPaste = "Paste Code",
    scannerPermTitle = "Camera permission required",
    scannerPermSubtitle = "Or pick an image directly from Photos without camera access",
    scannerPermGrant = "Allow Camera",
    scannerNoQrInPhoto = "No valid Meonow QR code found in image",

    hubAllApps = "All",
    hubEnterFullscreen = "Fullscreen",
    hubTapFullscreen = "Tap for Fullscreen",
    hubMinimized = "Minimized",
    hubWaitingWindows = "Waiting for windows (tap preview above for desktop)",
    hubConnecting = "Connecting…",
    hubWaitingConsent = "Waiting for desktop approval…",
    hubLoadingFrame = "Loading video…",
    hubDisconnected = "Disconnected",
    hubReconnect = "Reconnect",
    hubWaitingDirect = "Reconnecting direct…",
    hubConnected = "Connected",
    hubConnFailed = "Connection failed",
    monPrimary = "Main",
    monScreen = "Display",
    monVirtual = "Virtual",
    monKindPersistent = "Pinned",
    monKindTemp = "Temp",
    monKindAuto = "Auto",
    closeVirtualDisplay = "Close virtual display",
    privacyScreen = "Privacy Screen",
    privacyActive = "Privacy screen on",
    privacyStarting = "Turning on…",
    privacyStopping = "Turning off…",
    privacyTimeout = "No confirmation from host. Try again.",
    privacyOnDesc = "Locks the remote PC on disconnect",
    privacyOffDesc = "Hides the desktop on the remote screen",
    privacyActiveBtn = "Turn off",
    privacyTurnOnBtn = "Turn On",
    privacyNoPerm = "Available only for auto-accept devices",
    privacyAutoEnable = "Auto-enable on connect",
    lockOnDisconnect = "Lock PC on disconnect",
    lockOnDisconnectForcedDesc = "Always on while privacy screen is active",
    createVirtualDisplay = "New virtual display",

    fsTrackpad = "Trackpad",
    fsDirectTouch = "Touch",
    fsKeyboard = "Keyboard",
    fsGamepad = "Gamepad",
    fsMenu = "More",
    gamepadDriverMissing = "Virtual gamepad driver not installed on PC",
    gamepadDriverInstalling = "Installing gamepad driver on PC…",
    gamepadDriverInstalled = "Gamepad driver installed",
    gamepadDriverFailed = "Gamepad driver install failed",
    btnInstallGamepadDriver = "Install Driver",
    fsDisconnect = "Disconnect",
    fsDisplay = "Display",
    fsQuality = "Quality",
    fsResolution = "Resolution",
    fsFps = "Frame Rate",
    fsBitrate = "Bitrate",
    fsAuto = "Auto",
    fsNative = "Native",
    fsAudio = "Audio",
    fsPhoneSpeaker = "Device Audio",
    fsPcVolume = "Host Volume",
    fsLossless = "Lossless PCM",
    fsStereo = "Stereo",
    fsMono = "Mono",
    fsRelayOnly = "Relay Only",
    fsStatsHud = "Stats Overlay",
    fsReturnHub = "Stage",
    fsCurrentDisplay = "Current Display",
    fsManage = "Manage",
    fsHostSpeaker = "Host Speaker",
    fsStreamToPhone = "Stream to Phone",
    fsNavDisplayTitle = "Displays & Virtual",
    fsNavDisplaySub = "Switch · Create or remove virtual",
    fsNavDisplaySubMac = "Switch the Mac's displays",
    fsNavDisplayTitleMac = "Displays",
    fsNavQualityTitle = "Picture & Connection",
    fsNavQualitySub = "Resolution · FPS · Bitrate · Sharp text",
    fsNavGamepadTitle = "Virtual Gamepad",
    fsNavGamepadSub = "Xbox overlay · Custom layout",
    fsNavSecurityTitle = "Security & Privacy",
    fsNavSecuritySub = "Privacy screen · Auto-lock · Controls",
    fsStateOn = "On",
    fsStateOff = "Off",
    fsPrivacyOnShort = "Privacy On",
    fsSystemControlShort = "Controls",
    fsAllDisplays = "All Displays",
    fsCurrentBadge = "Active",
    fsInUse = "Active",
    fsSwitch = "Switch",
    fsRemove = "Remove",
    fsBitrateLimit = "Max Bitrate",
    fsChromaTitle = "Color & Data",
    fsChromaSave = "Data Saver",
    fsChromaSharp = "Sharp Text (4:4:4)",
    fsRelayOnlyTitle = "Relay Only",
    fsRelayOnlySub = "Use when direct connection fails",
    fsShowStatsHudTitle = "Show FPS & latency in top-left",
    fsAudioSubTitle = "Audio Codec & Channels",
    fsAudioCodec = "Codec",
    fsAudioChannel = "Channels",
    fsAudioStd = "Standard",
    fsAudioLosslessShort = "Lossless",
    fsShowGamepad = "Show Virtual Gamepad",
    fsShowGamepadSub = "Xbox 360 layout (9 groups · per orientation)",
    fsEditGamepadLayout = "Edit Button Layout",
    fsEditGamepadLayoutHint = "Drag · Size · Visibility · Reset",
    fsGpOpacity = "Overall Transparency",
    fsGpButtonHaptic = "Button Haptics",
    fsGpGameRumble = "Game Rumble",
    fsGpHapticStyle = "Haptic Feel",
    fsGpStickEdge = "Stick Edge Tick",
    fsGpStickEdgeSub = "Subtle tick when reaching stick edge",
    fsGpDriverTitle = "ViGEm Gamepad Driver",
    fsGpDriverReadySub = "Host ready for direct game input",
    fsGpDriverReadyBadge = "Ready",
    fsGpDriverMissingSub = "Not installed on host; tap to install",
    fsGpDriverInstallingSub = "Installing driver on remote PC…",
    fsGpDriverFailedSub = "Installation failed, tap to retry",
    fsGpDriverUnknownSub = "Remote PC is on an older version",
    fsGpDriverOldBadge = "Outdated",
    fsPrivacyLockedBadge = "Locked",
    fsPrivacyForcedLockSub = "Forced on while privacy screen is active",
    fsLockOnDiscNormalSub = "Automatically lock Windows on disconnect",
    fsLockOnDiscMacSub = "Automatically lock the Mac on disconnect",
    fsSendCtrlAltDel = "Send Ctrl + Alt + Del",
    fsSecurityScreenHint = "Security",
    fsSentCtrlAltDel = "Sent Ctrl + Alt + Del",
    fsForceQuitMac = "Force Quit Apps",
    fsSentForceQuitMac = "Sent ⌥⌘Esc (Force Quit)",
    fsDisconnectRemote = "Disconnect Session",

    vdModalTitle = "New Virtual Display",
    vdModeAuto = "Match Phone",
    vdModeCustom = "Custom",
    vdCreateBtn = "Create",
    vdNoDisplayTitle = "No display available on host",
    vdNoDisplayMacHint = "Wake the Mac or connect a display; the picture comes back on its own",
    vdNoDriverTitle = "No display and virtual driver not installed",
    vdInstallingDriver = "Installing virtual display driver…",
    vdInstallDriverBtn = "Install Driver",
    vdDriverFailed = "Driver installation failed",
    toastBackAgain = "Swipe again to disconnect",
    toastRechecking = "Rechecking connection…",
    toastWakeSent = "Wake signal sent, waiting for computer…",
    incomingAskTitleFmt = "\"%s\" wants to remember this device",
    incomingAskSubtitle = "Once accepted, this computer can connect directly",
)

val LocalRcStrings = staticCompositionLocalOf { ZhRcStrings }

object RcL10n {
    val current: RcStrings
        @Composable get() = LocalRcStrings.current
}

fun resolveRcStrings(lang: AppLanguage): RcStrings = when (lang) {
    AppLanguage.Zh -> ZhRcStrings
    AppLanguage.En -> EnRcStrings
    AppLanguage.System -> if (Locale.getDefault().language.startsWith("zh", ignoreCase = true)) {
        ZhRcStrings
    } else {
        EnRcStrings
    }
}

val RcStrings.publicRelaysTitle: String
    get() = if (isEn) "Public Relays" else "公共中转"

val RcStrings.publicRelaysSubtitle: String
    get() = if (isEn) "Use public overseas nodes when no self-hosted relay is set" else "无自建中转时使用海外公共节点辅助连接"

val RcStrings.agentToolsSection: String
    get() = if (isEn) "Agent Tools" else "Agent 工具"

val RcStrings.agentAddDesc: String
    get() = if (isEn) "Import or add Agent link" else "导入或添加 Agent 链接"

val RcStrings.agentSheetAddTitle: String
    get() = if (isEn) "Add Agent Tool" else "添加 Agent 工具"

val RcStrings.agentSheetEditTitle: String
    get() = if (isEn) "Edit Agent Tool" else "编辑 Agent 工具"

val RcStrings.agentPresetAgyAccount: String
    get() = if (isEn) "Antigravity Account Hub" else "Antigravity 账号总控台"

val RcStrings.agentUrlPlaceholder: String
    get() = if (isEn) "Paste https://antigravity.google.com/… link" else "粘贴 https://antigravity.google.com/… 链接"

val RcStrings.agentNamePlaceholder: String
    get() = if (isEn) "Name (optional)" else "名称（留空自动识别）"

val RcStrings.agentBtnSave: String
    get() = if (isEn) "Save" else "保存"

val RcStrings.agentBtnConnect: String
    get() = if (isEn) "Connect" else "打开远控"

val RcStrings.agentMenuCopyLink: String
    get() = if (isEn) "Copy Link" else "复制链接"

val RcStrings.agentMenuEdit: String
    get() = if (isEn) "Edit" else "编辑"

val RcStrings.agentLinkCopied: String
    get() = if (isEn) "Link copied" else "已复制链接"

val RcStrings.agentAddedToast: String
    get() = if (isEn) "Added to Agent Tools" else "已添加到 Agent 工具"

val RcStrings.agentInvalidUrl: String
    get() = if (isEn) "Enter a valid http(s) link" else "请输入有效的 http(s) 链接"

val RcStrings.agentFullscreenDesc: String
    get() = if (isEn) "Enter fullscreen" else "全屏沉浸浏览"

val RcStrings.fileBubbleReady: String
    get() = if (isEn) "Open" else "待打开"

val RcStrings.lockNoticeNeedsRebindTitle: String
    get() = if (isEn) "Auto-unlock password needs re-saving" else "更新后未重设自动解锁密码"

val RcStrings.lockNoticeNeedsRebindDetail: String
    get() = if (isEn) {
        "Enter password now, then re-save in Meonest"
    } else {
        "直接输入密码，解锁后在 Meonest 重存"
    }

val RcStrings.lockNoticeUnlockFailedTitle: String
    get() = if (isEn) "Previous auto-unlock failed" else "上次自动解锁未通过"

val RcStrings.lockNoticeUnlockFailedDetail: String
    get() = if (isEn) {
        "Enter password now, then re-verify in Meonest"
    } else {
        "直接输入密码，解锁后在 Meonest 核对"
    }

val RcStrings.lockNoticeNoAccessibilityTitle: String
    get() = if (isEn) "Accessibility permission required" else "缺少辅助功能权限，暂无法远程输入"

val RcStrings.lockNoticeNoAccessibilityDetail: String
    get() = if (isEn) {
        "Unlock on Mac first and enable Accessibility"
    } else {
        "请先在 Mac 解锁并开启辅助功能"
    }

fun RcStrings.incomingFilesTitle(count: Int): String =
    if (isEn) "$count Files" else "$count 个文件"

fun RcStrings.incomingFilesMeta(count: Int, extTag: String?, senderName: String?): String {
    val cleanSender = senderName?.trim()?.takeIf { it.isNotEmpty() }
    val cleanExt = extTag?.trim()?.takeIf { it.isNotEmpty() }
    return when {
        count > 1 && cleanSender != null -> if (isEn) "$cleanSender · $count files" else "$cleanSender · $count 个文件"
        count > 1 -> if (isEn) "$count files" else "$count 个文件"
        cleanExt != null && cleanSender != null -> "$cleanExt · $cleanSender"
        cleanExt != null -> if (isEn) "$cleanExt File" else "$cleanExt 文件"
        cleanSender != null -> cleanSender
        else -> if (isEn) "File Transfer" else "文件传输"
    }
}
