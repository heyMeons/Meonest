package com.rc.android.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Message
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.PermissionRequest
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.BookmarkAdd
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Fullscreen
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.WifiOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.rc.android.state.AgentToolItem
import com.rc.android.state.AgentToolsStore
import com.rc.android.state.extractAgentUrl
import kotlinx.coroutines.delay

/**
 * Full-screen in-app Agent Web remote-control workspace powered by Android System WebView:
 * - Persists first-party Google Account (`ServiceLogin`) cookies & DOM storage across restarts
 *   so signing in once inside Remote Control stays signed in permanently.
 * - Supports WebRTC (`agy-desktop-rtc` data channels), `<input type="file">` uploads, microphone
 *   permission forwarding for Voice Mode, `window.open` navigation handoff, and keyboard `imePadding`.
 * - Compact `46.dp` Quiet Chrome top bar (`×` close, live title, optional pin-session, copy link,
 *   reload, external-browser fallback, and one-tap Fullscreen button).
 * - True edge-to-edge Fullscreen state: hides both the `46.dp` header bar and Android system status /
 *   bottom gesture bars with zero floating exit-button clutter; a single side-edge Back swipe restores
 *   the top status bar and header bar cleanly.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun AgentWebScreen(
    tool: AgentToolItem,
    isFullscreen: Boolean = false,
    onFullscreenChange: (Boolean) -> Unit = {},
    onShowToast: (String) -> Unit,
    onClose: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val haptics = LocalHapticFeedback.current
    val savedTools by AgentToolsStore.items.collectAsState()

    var webViewRef by remember { mutableStateOf<WebView?>(null) }
    var canGoBack by remember { mutableStateOf(false) }
    var isLoading by remember { mutableStateOf(true) }
    var loadProgress by remember { mutableIntStateOf(12) }
    var pageTitle by remember(tool.id) { mutableStateOf(tool.name) }
    var currentUrl by remember(tool.id) { mutableStateOf(tool.url) }
    var copiedJustNow by remember { mutableStateOf(false) }
    var pinnedJustNow by remember { mutableStateOf(false) }
    var hadMainFrameError by remember(tool.id) { mutableStateOf(false) }
    var loadErrorDetail by remember(tool.id) { mutableStateOf<String?>(null) }

    var pendingFileCallback by remember { mutableStateOf<ValueCallback<Array<Uri>>?>(null) }
    var pendingAudioRequest by remember { mutableStateOf<PermissionRequest?>(null) }

    val fileChooserLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenMultipleDocuments(),
    ) { uris ->
        val cb = pendingFileCallback
        pendingFileCallback = null
        cb?.onReceiveValue(uris.toTypedArray())
    }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        val req = pendingAudioRequest
        pendingAudioRequest = null
        if (req != null) {
            runCatching {
                if (granted) {
                    req.grant(arrayOf(PermissionRequest.RESOURCE_AUDIO_CAPTURE))
                } else {
                    req.deny()
                }
            }
        }
    }

    LaunchedEffect(copiedJustNow) {
        if (copiedJustNow) {
            delay(1_350L)
            copiedJustNow = false
        }
    }

    LaunchedEffect(pinnedJustNow) {
        if (pinnedJustNow) {
            delay(1_350L)
            pinnedJustNow = false
        }
    }

    // In Fullscreen: first side-swipe Back exits fullscreen and brings back top status bar & header bar.
    // In Normal mode: Back steps back inside WebView history first, then exits cleanly to Devices list.
    BackHandler {
        if (isFullscreen) {
            onFullscreenChange(false)
        } else {
            val wv = webViewRef
            if (wv != null && wv.canGoBack()) {
                wv.goBack()
            } else {
                runCatching { CookieManager.getInstance().flush() }
                onClose()
            }
        }
    }

    DisposableEffect(tool.id) {
        onDispose {
            pendingFileCallback?.onReceiveValue(null)
            pendingFileCallback = null
            runCatching { pendingAudioRequest?.deny() }
            pendingAudioRequest = null
            runCatching { CookieManager.getInstance().flush() }
            webViewRef?.let { wv ->
                wv.stopLoading()
                wv.destroy()
            }
            webViewRef = null
        }
    }

    val normalizedLiveUrl = remember(currentUrl) { extractAgentUrl(currentUrl) }
    val canPinCurrentUrl = normalizedLiveUrl != null &&
        !normalizedLiveUrl.startsWith("https://accounts.google.com", ignoreCase = true) &&
        !normalizedLiveUrl.equals(tool.url, ignoreCase = true) &&
        savedTools.none { it.url.equals(normalizedLiveUrl, ignoreCase = true) }

    val bgArgb = if (c.isDark) android.graphics.Color.parseColor("#0D0E10") else android.graphics.Color.parseColor("#F5F5F7")
    val animatedProgress by animateFloatAsState(
        targetValue = (loadProgress.coerceIn(5, 100) / 100f),
        animationSpec = tween(160),
        label = "agentWebProgress",
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(c.bg)
            .then(
                if (isFullscreen) {
                    Modifier
                } else {
                    Modifier
                        .statusBarsPadding()
                        .navigationBarsPadding()
                },
            )
            .imePadding(),
    ) {
        // Quiet 46dp native header bar (completely hidden in immersive fullscreen)
        AnimatedVisibility(
            visible = !isFullscreen,
            enter = fadeIn(tween(150)) + expandVertically(tween(190), expandFrom = Alignment.Top),
            exit = fadeOut(tween(120)) + shrinkVertically(tween(170), shrinkTowards = Alignment.Top),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(c.bg),
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    // Top-left `×` always returns immediately to Remote Control device list
                    Box(
                        modifier = Modifier
                            .size(40.dp)
                            .clip(CircleShape)
                            .liquidPress(pressedScale = 0.90f) {
                                runCatching { CookieManager.getInstance().flush() }
                                onClose()
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(32.dp)
                                .clip(CircleShape)
                                .background(c.navBtnBg),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Close,
                                contentDescription = s.close,
                                tint = c.label,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }

                    Text(
                        text = pageTitle.ifBlank { tool.name },
                        color = c.label,
                        fontSize = 14.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        if (canPinCurrentUrl || pinnedJustNow) {
                            LiquidNavCircleButton(
                                onClick = {
                                    val targetUrl = normalizedLiveUrl ?: return@LiquidNavCircleButton
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    val customTitle = pageTitle.trim().takeIf {
                                        it.isNotEmpty() &&
                                            !it.equals("Antigravity", ignoreCase = true) &&
                                            !it.contains("Google Accounts", ignoreCase = true)
                                    }.orEmpty()
                                    if (AgentToolsStore.saveOrImport(context, targetUrl, customTitle) != null) {
                                        pinnedJustNow = true
                                        onShowToast(s.agentAddedToast)
                                    }
                                },
                                contentDescription = s.agentAddDesc,
                                size = 34.dp,
                            ) {
                                Icon(
                                    imageVector = if (pinnedJustNow) Icons.Rounded.Check else Icons.Rounded.BookmarkAdd,
                                    contentDescription = null,
                                    tint = if (pinnedJustNow) c.greenText else c.label,
                                    modifier = Modifier.size(15.5.dp),
                                )
                            }
                        }

                        LiquidNavCircleButton(
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                val target = normalizedLiveUrl ?: tool.url
                                copyAgentLinkToClipboard(clipboard, target)
                                copiedJustNow = true
                                onShowToast(s.agentLinkCopied)
                            },
                            contentDescription = s.agentMenuCopyLink,
                            size = 34.dp,
                        ) {
                            Icon(
                                imageVector = if (copiedJustNow) Icons.Rounded.Check else Icons.Rounded.ContentCopy,
                                contentDescription = null,
                                tint = if (copiedJustNow) c.greenText else c.label,
                                modifier = Modifier.size(15.dp),
                            )
                        }

                        LiquidNavCircleButton(
                            onClick = {
                                val wv = webViewRef ?: return@LiquidNavCircleButton
                                if (isLoading) {
                                    wv.stopLoading()
                                    isLoading = false
                                } else {
                                    hadMainFrameError = false
                                    loadErrorDetail = null
                                    if (wv.url.isNullOrBlank() || wv.url?.startsWith("chrome-error://") == true) {
                                        wv.loadUrl(normalizedLiveUrl ?: tool.url)
                                    } else {
                                        wv.reload()
                                    }
                                }
                            },
                            contentDescription = if (isLoading) {
                                if (s.isEn) "Stop loading" else "停止加载"
                            } else {
                                s.fileRefresh
                            },
                            size = 34.dp,
                        ) {
                            Icon(
                                imageVector = if (isLoading) Icons.Rounded.Close else Icons.Rounded.Refresh,
                                contentDescription = null,
                                tint = c.label,
                                modifier = Modifier.size(15.5.dp),
                            )
                        }

                        LiquidNavCircleButton(
                            onClick = {
                                val target = normalizedLiveUrl ?: tool.url
                                AgentToolsStore.launchExternal(context, target)
                            },
                            contentDescription = s.agentWebOpenExternal,
                            size = 34.dp,
                        ) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Rounded.OpenInNew,
                                contentDescription = null,
                                tint = c.label2,
                                modifier = Modifier.size(15.dp),
                            )
                        }

                        LiquidNavCircleButton(
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onFullscreenChange(true)
                            },
                            contentDescription = s.agentFullscreenDesc,
                            size = 34.dp,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Fullscreen,
                                contentDescription = null,
                                tint = c.label,
                                modifier = Modifier.size(17.dp),
                            )
                        }
                    }
                }

                if (isLoading) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(2.dp)
                            .background(c.separator),
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxHeight()
                                .fillMaxWidth(animatedProgress)
                                .background(c.accent),
                        )
                    }
                } else {
                    HairlineDivider()
                }
            }
        }

        // Edge-to-edge WebView stage
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .background(c.bg),
        ) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    WebView(ctx).apply {
                        layoutParams = ViewGroup.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.MATCH_PARENT,
                        )
                        setBackgroundColor(bgArgb)
                        isFocusable = true
                        isFocusableInTouchMode = true
                        setOnTouchListener { v, ev ->
                            if (
                                (ev.action == android.view.MotionEvent.ACTION_DOWN ||
                                    ev.action == android.view.MotionEvent.ACTION_UP) &&
                                !v.hasFocus()
                            ) {
                                v.requestFocus()
                            }
                            false
                        }

                        val cookieMgr = CookieManager.getInstance()
                        cookieMgr.setAcceptCookie(true)
                        cookieMgr.setAcceptThirdPartyCookies(this, true)

                        settings.apply {
                            javaScriptEnabled = true
                            domStorageEnabled = true
                            databaseEnabled = true
                            mediaPlaybackRequiresUserGesture = false
                            javaScriptCanOpenWindowsAutomatically = true
                            setSupportMultipleWindows(true)
                            loadWithOverviewMode = true
                            useWideViewPort = true
                            builtInZoomControls = true
                            displayZoomControls = false
                            cacheMode = WebSettings.LOAD_DEFAULT
                            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                        }

                        setDownloadListener { url, _, _, _, _ ->
                            if (url.startsWith("http://", true) || url.startsWith("https://", true)) {
                                AgentToolsStore.launchExternal(ctx, url)
                            }
                        }

                        webViewClient = object : WebViewClient() {
                            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                                isLoading = true
                                canGoBack = view?.canGoBack() == true
                                if (!url.isNullOrBlank() && url != "about:blank" && !url.startsWith("chrome-error://")) {
                                    hadMainFrameError = false
                                    loadErrorDetail = null
                                    currentUrl = url
                                }
                            }

                            override fun onPageFinished(view: WebView?, url: String?) {
                                isLoading = false
                                canGoBack = view?.canGoBack() == true
                                if (!url.isNullOrBlank() && url != "about:blank" && !url.startsWith("chrome-error://")) {
                                    currentUrl = url
                                }
                                if (!hadMainFrameError) {
                                    loadErrorDetail = null
                                    view?.title?.trim()?.takeIf { it.isNotEmpty() && !it.startsWith("http") }?.let {
                                        pageTitle = it
                                    }
                                }
                                runCatching { CookieManager.getInstance().flush() }
                            }

                            override fun onReceivedError(
                                view: WebView?,
                                request: WebResourceRequest?,
                                error: WebResourceError?,
                            ) {
                                if (request?.isForMainFrame == true) {
                                    hadMainFrameError = true
                                    isLoading = false
                                    loadErrorDetail = error?.description?.toString()?.takeIf { it.isNotBlank() }
                                }
                            }

                            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) {
                                canGoBack = view?.canGoBack() == true
                                if (!url.isNullOrBlank() && url != "about:blank" && !url.startsWith("chrome-error://")) {
                                    currentUrl = url
                                }
                            }

                            override fun shouldOverrideUrlLoading(
                                view: WebView?,
                                request: WebResourceRequest?,
                            ): Boolean {
                                val uri = request?.url ?: return false
                                val scheme = uri.scheme?.lowercase().orEmpty()
                                if (scheme == "http" || scheme == "https") {
                                    return false
                                }
                                // Non-HTTP schemes (`intent://`, `mailto:`, `tel:`): hand off safely
                                runCatching {
                                    val external = if (scheme == "intent") {
                                        Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME).apply {
                                            addCategory(Intent.CATEGORY_BROWSABLE)
                                            component = null
                                            selector = null
                                        }
                                    } else {
                                        Intent(Intent.ACTION_VIEW, uri)
                                    }
                                    ctx.startActivity(external)
                                }
                                return true
                            }
                        }

                        webChromeClient = object : WebChromeClient() {
                            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                                loadProgress = newProgress
                                if (newProgress >= 100) {
                                    isLoading = false
                                }
                            }

                            override fun onReceivedTitle(view: WebView?, title: String?) {
                                val clean = title?.trim().orEmpty()
                                if (clean.isNotEmpty() && !clean.startsWith("http")) {
                                    pageTitle = clean
                                }
                            }

                            override fun onShowFileChooser(
                                webView: WebView?,
                                filePathCallback: ValueCallback<Array<Uri>>?,
                                fileChooserParams: FileChooserParams?,
                            ): Boolean {
                                pendingFileCallback?.onReceiveValue(null)
                                pendingFileCallback = filePathCallback
                                val mimeTypes = fileChooserParams?.acceptTypes
                                    ?.map { it.trim() }
                                    ?.filter { it.isNotEmpty() && it.contains('/') }
                                    ?.toTypedArray()
                                    ?.takeIf { it.isNotEmpty() }
                                    ?: arrayOf("*/*")
                                return try {
                                    fileChooserLauncher.launch(mimeTypes)
                                    true
                                } catch (_: Exception) {
                                    pendingFileCallback = null
                                    filePathCallback?.onReceiveValue(null)
                                    false
                                }
                            }

                            override fun onPermissionRequest(request: PermissionRequest?) {
                                if (request == null) return
                                val originScheme = request.origin?.scheme?.lowercase().orEmpty()
                                val resources = request.resources ?: emptyArray()
                                if (originScheme == "https" && PermissionRequest.RESOURCE_AUDIO_CAPTURE in resources) {
                                    val hasMic = ContextCompat.checkSelfPermission(
                                        ctx,
                                        Manifest.permission.RECORD_AUDIO,
                                    ) == PackageManager.PERMISSION_GRANTED
                                    if (hasMic) {
                                        request.grant(arrayOf(PermissionRequest.RESOURCE_AUDIO_CAPTURE))
                                    } else {
                                        pendingAudioRequest?.deny()
                                        pendingAudioRequest = request
                                        micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                    }
                                } else {
                                    request.deny()
                                }
                            }

                            override fun onCreateWindow(
                                view: WebView?,
                                isDialog: Boolean,
                                isUserGesture: Boolean,
                                resultMsg: Message?,
                            ): Boolean {
                                val parentView = view ?: return false
                                val transport = resultMsg?.obj as? WebView.WebViewTransport ?: return false
                                val popup = WebView(parentView.context)
                                popup.webViewClient = object : WebViewClient() {
                                    override fun shouldOverrideUrlLoading(
                                        v: WebView?,
                                        req: WebResourceRequest?,
                                    ): Boolean {
                                        val targetUri = req?.url
                                        if (targetUri != null) {
                                            val s = targetUri.scheme?.lowercase().orEmpty()
                                            if (s == "http" || s == "https") {
                                                parentView.loadUrl(targetUri.toString())
                                            } else {
                                                runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, targetUri)) }
                                            }
                                        }
                                        v?.destroy()
                                        return true
                                    }
                                }
                                transport.webView = popup
                                resultMsg.sendToTarget()
                                return true
                            }
                        }

                        webViewRef = this
                        loadUrl(tool.url)
                    }
                },
                update = { wv ->
                    wv.setBackgroundColor(bgArgb)
                },
            )

            if (hadMainFrameError) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(c.bg)
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                        .padding(horizontal = 28.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    LiquidIconTile(
                        icon = Icons.Rounded.WifiOff,
                        tint = c.label2,
                        size = 48.dp,
                        cornerRadius = 14.dp,
                    )
                    Spacer(Modifier.height(14.dp))
                    Text(
                        text = s.agentWebLoadErrorTitle,
                        color = c.label,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        textAlign = TextAlign.Center,
                    )
                    loadErrorDetail?.let { detail ->
                        Spacer(Modifier.height(6.dp))
                        Text(
                            text = detail,
                            color = c.label3,
                            fontSize = 12.sp,
                            fontFamily = FontFamily.Monospace,
                            textAlign = TextAlign.Center,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.height(18.dp))
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        LiquidRowPillButton(
                            text = s.agentWebLoadErrorRetry,
                            primary = true,
                            onClick = {
                                hadMainFrameError = false
                                loadErrorDetail = null
                                val wv = webViewRef
                                if (wv != null) {
                                    if (wv.url.isNullOrBlank() || wv.url?.startsWith("chrome-error://") == true) {
                                        wv.loadUrl(normalizedLiveUrl ?: tool.url)
                                    } else {
                                        wv.reload()
                                    }
                                }
                            },
                        )
                        LiquidRowPillButton(
                            text = s.agentWebOpenExternal,
                            primary = false,
                            onClick = {
                                val target = normalizedLiveUrl ?: tool.url
                                AgentToolsStore.launchExternal(context, target)
                            },
                        )
                    }
                }
            }
        }
    }
}
