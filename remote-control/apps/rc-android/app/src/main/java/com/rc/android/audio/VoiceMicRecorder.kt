package com.rc.android.audio

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Process
import com.rc.android.nativebridge.RcNative
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.sqrt

/**
 * Low-latency mono PCM16 microphone capture for push-to-talk remote voice dictation.
 * Streams 20 ms chunks directly into [RcNative.nativeVoiceMicPushPcm] (Opus 48 kHz mono)
 * and exposes lock-free [currentLevel] (`0f..1f`) for UI coroutine sampling.
 */
internal class VoiceMicRecorder {
    private val active = AtomicBoolean(false)

    @Volatile
    private var worker: Thread? = null

    @Volatile
    var currentLevel: Float = 0f
        private set

    val isRecording: Boolean
        get() = active.get()

    @SuppressLint("MissingPermission")
    fun start(): Boolean {
        if (!active.compareAndSet(false, true)) {
            return true
        }
        if (!RcNative.nativeVoiceMicStart()) {
            active.set(false)
            return false
        }

        val recSetup = openBestAudioRecord()
        if (recSetup == null) {
            active.set(false)
            RcNative.nativeVoiceMicStop(true)
            return false
        }
        val (record, sampleRate) = recSetup
        // 20 ms chunk matching Opus frame duration (960 samples @ 48 kHz, 320 @ 16 kHz).
        val frameSamples = (sampleRate / 50).coerceAtLeast(160)
        currentLevel = 0f

        val thread = Thread(
            {
                Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
                val buf = ShortArray(frameSamples)
                var smoothedLevel = 0f
                try {
                    record.startRecording()
                    while (active.get()) {
                        val read = record.read(buf, 0, buf.size)
                        if (read > 0) {
                            RcNative.nativeVoiceMicPushPcm(buf, read, sampleRate)
                            var sumSq = 0.0
                            for (i in 0 until read) {
                                val norm = buf[i] / 32768.0
                                sumSq += norm * norm
                            }
                            val rms = sqrt(sumSq / read).toFloat()
                            val target = (rms * 4.2f).coerceIn(0f, 1f)
                            smoothedLevel = if (target > smoothedLevel) {
                                smoothedLevel * 0.35f + target * 0.65f
                            } else {
                                smoothedLevel * 0.72f + target * 0.28f
                            }
                            currentLevel = smoothedLevel
                        } else if (read < 0) {
                            break
                        }
                    }
                } catch (_: Throwable) {
                } finally {
                    try {
                        if (record.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                            record.stop()
                        }
                    } catch (_: Throwable) {
                    }
                    try {
                        record.release()
                    } catch (_: Throwable) {
                    }
                    currentLevel = 0f
                }
            },
            "rc-voice-mic",
        )
        worker = thread
        thread.start()
        return true
    }

    fun stop(cancel: Boolean = false) {
        if (!active.compareAndSet(true, false)) {
            return
        }
        val t = worker
        worker = null
        if (t != null && t !== Thread.currentThread()) {
            try {
                t.join(220L)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }
        RcNative.nativeVoiceMicStop(cancel)
        currentLevel = 0f
    }

    @SuppressLint("MissingPermission")
    private fun openBestAudioRecord(): Pair<AudioRecord, Int>? {
        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )
        val rates = intArrayOf(48_000, 16_000)
        for (src in sources) {
            for (rate in rates) {
                val minBuf = AudioRecord.getMinBufferSize(
                    rate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                )
                if (minBuf <= 0) continue
                val frameBytes = (rate / 50) * 2
                val bufBytes = maxOf(minBuf, frameBytes * 4)
                try {
                    val rec = AudioRecord(
                        src,
                        rate,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        bufBytes,
                    )
                    if (rec.state == AudioRecord.STATE_INITIALIZED) {
                        return rec to rate
                    }
                    rec.release()
                } catch (_: Throwable) {
                }
            }
        }
        return null
    }
}
