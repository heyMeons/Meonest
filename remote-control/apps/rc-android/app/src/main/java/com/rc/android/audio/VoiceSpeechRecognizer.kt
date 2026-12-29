package com.rc.android.audio

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.Locale

enum class VoiceInputMode(val prefValue: String) {
    /** Prefer remote host virtual mic when an active desktop ASR app is ready; otherwise phone STT -> Unicode text. */
    Auto("auto"),
    /** Always recognize speech on the phone and inject Unicode text directly into the remote computer. */
    LocalStt("local"),
    /** Stream push-to-talk Opus audio to the remote Mac's virtual microphone + voice hotkey. */
    HostVirtualMic("host");

    companion object {
        fun fromPref(raw: String?): VoiceInputMode =
            entries.firstOrNull { it.prefValue == raw } ?: Auto
    }
}

object VoiceInputStore {
    private const val PREFS = "rc_voice_input_prefs"
    private const val KEY_MODE = "voice_input_mode"

    fun loadMode(context: Context): VoiceInputMode =
        VoiceInputMode.fromPref(
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_MODE, null),
        )

    fun saveMode(context: Context, mode: VoiceInputMode) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_MODE, mode.prefValue)
            .apply()
    }
}

/**
 * Dual-mode push-to-talk voice input controller shared across the floating right-edge voice
 * capsule, `MorphKeyboardBar`'s inline mic button, and `RemoteKeyBar`'s full-keyboard mic key.
 *
 * - When [hostVoiceMicSupported] is `true` (and mode is not [VoiceInputMode.LocalStt]), streams
 *   48 kHz Opus frames over `STREAM_VOICE_MIC` via [VoiceMicRecorder] to the remote Mac's active
 *   dictation assistant.
 * - Otherwise uses Android's on-device/system [SpeechRecognizer] on the main looper and injects
 *   recognized Unicode text directly into the focused remote window via `Msg::Text` (`onSendText`),
 *   working out-of-the-box on macOS, Windows, and Linux with zero desktop setup.
 */
class VoicePushToTalkController(
    private val appContext: Context,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val micRecorder = VoiceMicRecorder()

    var isRecording by mutableStateOf(false)
        private set

    var usingLocalStt by mutableStateOf(false)
        private set

    var voiceLevel by mutableFloatStateOf(0f)
        private set

    var liveTranscript by mutableStateOf("")
        private set

    private var recognizer: SpeechRecognizer? = null
    private var holdingLocal = false
    private var sessionId = 0
    private var latestPartial = ""
    private var committedInHold = false
    private var onSendTextCb: ((String) -> Unit)? = null
    private var onToastCb: ((String) -> Unit)? = null
    private var isEnCached = false

    private val levelPollRunnable = object : Runnable {
        override fun run() {
            if (!isRecording || usingLocalStt) return
            voiceLevel = micRecorder.currentLevel
            mainHandler.postDelayed(this, 33L)
        }
    }

    private var finalizeTimeoutRunnable: Runnable? = null

    fun resolveUseHostMic(mode: VoiceInputMode, hostVoiceMicSupported: Boolean): Boolean =
        when (mode) {
            VoiceInputMode.Auto -> hostVoiceMicSupported
            VoiceInputMode.LocalStt -> false
            VoiceInputMode.HostVirtualMic -> hostVoiceMicSupported
        }

    fun start(
        mode: VoiceInputMode,
        hostVoiceMicSupported: Boolean,
        isEn: Boolean,
        onSendText: (String) -> Unit,
        onShowToast: (String) -> Unit,
        onFallbackVoiceActivity: (() -> Boolean)? = null,
    ): Boolean {
        stop(cancel = true)
        isEnCached = isEn
        onSendTextCb = onSendText
        onToastCb = onShowToast

        val wantHostMic = resolveUseHostMic(mode, hostVoiceMicSupported)
        if (mode == VoiceInputMode.HostVirtualMic && !hostVoiceMicSupported) {
            onShowToast(
                if (isEn) {
                    "No virtual microphone found on remote host; switched to phone speech recognition"
                } else {
                    "被控端未安装虚拟麦克风，已自动使用备用手机语音识别"
                },
            )
        }

        if (wantHostMic) {
            val ok = micRecorder.start()
            if (ok) {
                usingLocalStt = false
                liveTranscript = ""
                isRecording = true
                voiceLevel = 0.1f
                mainHandler.post(levelPollRunnable)
                return true
            }
            // Fall through to local phone STT if QUIC voice stream cannot open yet.
        }

        return startLocalStt(isEn, onFallbackVoiceActivity, onShowToast)
    }

    private fun buildRecognizerIntent(): Intent =
        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault().toLanguageTag())
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 5_000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 4_000L)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, appContext.packageName)
        }

    private fun startLocalStt(
        isEn: Boolean,
        onFallbackVoiceActivity: (() -> Boolean)?,
        onShowToast: (String) -> Unit,
    ): Boolean {
        if (!SpeechRecognizer.isRecognitionAvailable(appContext)) {
            if (onFallbackVoiceActivity?.invoke() == true) {
                return false
            }
            onShowToast(
                if (isEn) {
                    "No system speech recognition service available; use your keyboard's voice key"
                } else {
                    "当前系统未启用语音识别服务，也可点开键盘栏「Aa」使用输入法自带语音"
                },
            )
            return false
        }

        val mySession = ++sessionId
        holdingLocal = true
        usingLocalStt = true
        latestPartial = ""
        committedInHold = false
        liveTranscript = ""
        voiceLevel = 0.12f
        isRecording = true

        val startOnMain = Runnable {
            if (sessionId != mySession || !holdingLocal) return@Runnable
            try {
                destroyRecognizerOnMain()
                val sr = SpeechRecognizer.createSpeechRecognizer(appContext)
                recognizer = sr
                sr.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {
                        if (sessionId != mySession) return
                    }

                    override fun onBeginningOfSpeech() {}

                    override fun onRmsChanged(rmsdB: Float) {
                        if (sessionId != mySession || !isRecording) return
                        voiceLevel = ((rmsdB + 2f) / 11f).coerceIn(0.08f, 1f)
                    }

                    override fun onBufferReceived(buffer: ByteArray?) {}

                    override fun onEndOfSpeech() {}

                    override fun onPartialResults(partialResults: Bundle?) {
                        if (sessionId != mySession) return
                        val text = partialResults
                            ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                            ?.firstOrNull()
                            ?.trim()
                            .orEmpty()
                        if (text.isNotEmpty()) {
                            latestPartial = text
                            liveTranscript = text
                        }
                    }

                    override fun onResults(results: Bundle?) {
                        if (sessionId != mySession) return
                        val text = results
                            ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                            ?.firstOrNull()
                            ?.trim()
                            ?.ifEmpty { null }
                            ?: latestPartial.trim().ifEmpty { null }
                        latestPartial = ""
                        if (!text.isNullOrEmpty()) {
                            committedInHold = true
                            onSendTextCb?.invoke(text)
                        }
                        if (holdingLocal) {
                            // User is still holding the button after a natural pause: seamlessly start next phrase.
                            liveTranscript = ""
                            runCatching { sr.startListening(buildRecognizerIntent()) }
                                .onFailure { finishLocalSession(mySession) }
                        } else {
                            finishLocalSession(mySession)
                        }
                    }

                    override fun onError(error: Int) {
                        if (sessionId != mySession) return
                        val salvaged = latestPartial.trim()
                        latestPartial = ""
                        if (salvaged.isNotEmpty()) {
                            committedInHold = true
                            onSendTextCb?.invoke(salvaged)
                        }
                        if (holdingLocal && (error == SpeechRecognizer.ERROR_NO_MATCH || error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT)) {
                            runCatching { sr.startListening(buildRecognizerIntent()) }
                                .onFailure { finishLocalSession(mySession) }
                            return
                        }
                        if (!committedInHold && salvaged.isEmpty()) {
                            when (error) {
                                SpeechRecognizer.ERROR_NO_MATCH,
                                SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                                    // Quietly dismiss if user released without speaking.
                                }
                                SpeechRecognizer.ERROR_NETWORK,
                                SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
                                SpeechRecognizer.ERROR_SERVER -> {
                                    onToastCb?.invoke(
                                        if (isEnCached) "Speech recognition network error"
                                        else "语音识别网络异常，请检查网络或使用输入法语音",
                                    )
                                }
                                else -> {
                                    if (onFallbackVoiceActivity?.invoke() != true) {
                                        onToastCb?.invoke(
                                            if (isEnCached) "Speech recognition unavailable (code $error)"
                                            else "系统语音识别暂不可用（错误码 $error），可打开输入法使用语音",
                                        )
                                    }
                                }
                            }
                        }
                        finishLocalSession(mySession)
                    }

                    override fun onEvent(eventType: Int, params: Bundle?) {}
                })
                sr.startListening(buildRecognizerIntent())
            } catch (_: Throwable) {
                if (onFallbackVoiceActivity?.invoke() != true) {
                    onToastCb?.invoke(
                        if (isEnCached) "Unable to start speech recognizer"
                        else "无法启动系统语音识别服务",
                    )
                }
                finishLocalSession(mySession)
            }
        }

        if (Looper.myLooper() == Looper.getMainLooper()) {
            startOnMain.run()
        } else {
            mainHandler.post(startOnMain)
        }
        return isRecording
    }

    fun stop(cancel: Boolean) {
        mainHandler.removeCallbacks(levelPollRunnable)
        finalizeTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        finalizeTimeoutRunnable = null

        if (!usingLocalStt) {
            if (isRecording) {
                micRecorder.stop(cancel = cancel)
            }
            isRecording = false
            voiceLevel = 0f
            liveTranscript = ""
            return
        }

        val activeSession = sessionId
        holdingLocal = false
        if (cancel) {
            sessionId++
            isRecording = false
            usingLocalStt = false
            voiceLevel = 0f
            liveTranscript = ""
            latestPartial = ""
            postOnMain { destroyRecognizerOnMain() }
            return
        }

        // Normal finger release: ask SpeechRecognizer to finalize the utterance and bound wait to 1.3s.
        voiceLevel = 0f
        postOnMain {
            if (sessionId != activeSession) return@postOnMain
            runCatching { recognizer?.stopListening() }
                .onFailure { finishLocalSession(activeSession) }
        }
        val timeout = Runnable {
            if (sessionId != activeSession) return@Runnable
            val salvaged = latestPartial.trim()
            latestPartial = ""
            if (salvaged.isNotEmpty()) {
                onSendTextCb?.invoke(salvaged)
            }
            finishLocalSession(activeSession)
        }
        finalizeTimeoutRunnable = timeout
        mainHandler.postDelayed(timeout, 1_300L)
    }

    fun release() {
        stop(cancel = true)
        postOnMain { destroyRecognizerOnMain() }
    }

    private fun finishLocalSession(targetSession: Int) {
        if (sessionId != targetSession) return
        finalizeTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        finalizeTimeoutRunnable = null
        holdingLocal = false
        isRecording = false
        usingLocalStt = false
        voiceLevel = 0f
        liveTranscript = ""
        latestPartial = ""
        postOnMain { destroyRecognizerOnMain() }
    }

    private fun destroyRecognizerOnMain() {
        val old = recognizer
        recognizer = null
        if (old != null) {
            runCatching { old.cancel() }
            runCatching { old.destroy() }
        }
    }

    private fun postOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }
}
