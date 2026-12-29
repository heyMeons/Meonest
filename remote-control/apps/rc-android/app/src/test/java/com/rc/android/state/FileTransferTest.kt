package com.rc.android.state

import android.content.Intent
import androidx.compose.runtime.mutableStateOf
import com.rc.android.model.AppLayer
import com.rc.android.ui.hasVisibleFilePendingEntries
import com.rc.android.ui.takeFileSendPeer
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class FileTransferTest {
    @Test fun startupCleanupLeavesActiveTransfersAndOtherCachesAlone() {
        val cache = java.nio.file.Files.createTempDirectory("file-transfer").toFile()
        try {
            val other = cache.resolve("other").apply { writeText("keep") }
            val root = cache.resolve("transfer")
            val part = root.resolve("job/.partial.rcpart")
            assertTrue(part.parentFile!!.mkdirs())
            part.writeText("partial")
            root.resolve("leftover").writeText("old")
            clearTransferCache(root, idle = false)
            assertTrue(part.exists())
            clearTransferCache(root, idle = true)
            assertTrue(root.list()!!.isEmpty())
            assertEquals("keep", other.readText())
        } finally {
            cache.deleteRecursively()
        }
    }

    @Test fun onlyBackgroundAppPostsIncomingTextNotification() {
        for (layer in AppLayer.values()) {
            assertFalse(shouldNotifyText(true, layer))
            assertTrue(shouldNotifyText(false, layer))
        }
    }

    @Test fun notificationRequiresAnUnlockedDeviceAndALiveTokenWithoutConsumingText() {
        val first = ReceivedText("peer", "job", "1", "hello")
        val link = ReceivedText("peer", "job", "2", "https://example.org")
        val queue = listOf(first, link)
        assertNull(queue.notificationText(link.token, true))
        assertNull(queue.notificationText(link.token, null))
        assertNull(queue.notificationText(null, false))
        assertNull(queue.notificationText(link.notificationTag, false))
        assertEquals(link, queue.notificationText(link.token, false))
        assertEquals(listOf(first, link), queue)
        assertNull((queue - link).notificationText(link.token, false))
    }

    @Test fun transferTextUsesUtf8BytesAndRejectsInvalidInput() {
        assertTrue(validTransferText("🚀".repeat(16_384)))
        assertFalse(validTransferText("🚀".repeat(16_384) + "x"))
        assertFalse(validTransferText("\uD800"))
        assertFalse(validTransferText("a\u0000b"))
        assertFalse(validTransferText("  \n"))
    }

    @Test fun onlyCompleteWebLinksCanBeOpened() {
        for (link in listOf("https://example.com/a:b?q=中文", "HTTP://localhost:8080/", "https://[::1]/")) {
            assertTrue(link, isWebLink(link))
        }
        for (text in listOf("https://", "https:///path", "see https://example.com", "https://a\n",
            "https://a b", "https://a\\b", "https://user@host", "https://a:70000", "file:///tmp", "intent://host")) {
            assertFalse(text, isWebLink(text))
        }
    }

    @Test fun shareIntentPrefersStreamsAndPreservesTextOnce() {
        val clip = listOf("https://example.org")
        assertEquals("https://example.org", sharedText(Intent.ACTION_SEND, false, clip.first(), clip))
        assertEquals("https://example.org", sharedText(Intent.ACTION_SEND, false, null, clip))
        assertEquals("A\nB", sharedText(Intent.ACTION_SEND_MULTIPLE, false, listOf("A", "B"), emptyList()))
        assertNull(sharedText(Intent.ACTION_SEND, true, "photo caption", clip))
        assertNull(sharedText(Intent.ACTION_VIEW, false, "ignore", clip))
    }

    @Test fun sanitizesDisplayNameWithoutLosingTheExtension() {
        assertEquals("shot_23_59_.jpg", transferFileName("album/shot:23:59\u0000.jpg"))
        assertEquals("_notes.txt", transferFileName("folder\\\u007fnotes.txt"))
        for (name in listOf(null, "", ".", "..", "   ")) assertEquals("file", transferFileName(name))
        assertEquals("application/vnd.android.package-archive", fileMime("test.APK"))
    }

    @Test fun takeFileSendPeerConsumesPendingPeerOnce() {
        val pendingPeer = mutableStateOf<String?>("device-A")
        assertEquals("device-A", takeFileSendPeer(pendingPeer))
        assertNull(takeFileSendPeer(pendingPeer))
    }

    @Test fun receiptsExcludeFailedFilesAndRetainPublishedOnesThroughCancellation() = runBlocking {
        val saved = mutableListOf<String>()
        val failures = mutableListOf<String?>()
        try {
            publishReceivedFiles(listOf("saved", "failed", "saved-after-failure", "cancel", "unattempted"), saved,
                publish = { path ->
                    if (path == "failed") throw IOException(path)
                    if (path == "cancel") throw CancellationException()
                },
                onFailure = { failures += it.message })
            fail("Cancellation was swallowed")
        } catch (_: CancellationException) {
            assertEquals(listOf("saved", "saved-after-failure"), saved)
            assertEquals(listOf("failed"), failures)
        }
    }

    @Test fun publishWithRollbackCancelsBeforeCommitAndReportsFailedDelete() = runBlocking {
        var committed = false
        var deleted = false
        var deleteFailed = false
        val job = kotlinx.coroutines.Job()
        try {
            kotlinx.coroutines.withContext(job) {
                publishWithRollback(
                    copy = { job.cancel() },
                    commit = {
                        committed = true
                        true
                    },
                    delete = {
                        deleted = true
                        0
                    },
                    onDeleteFailed = { deleteFailed = true },
                )
            }
            fail("Expected CancellationException")
        } catch (_: CancellationException) {
            assertFalse(committed)
            assertTrue(deleted)
            assertTrue(deleteFailed)
        }
    }

    @Test fun acknowledgeAndCleanupStillRunsCleanupWhenReceiptThrows() {
        var cleaned = false
        var errorMessage: String? = null
        val ok = acknowledgeAndCleanup(
            sendReceipt = { throw IllegalStateException("jni boom") },
            cleanup = { cleaned = true },
            onError = { errorMessage = it.message },
        )
        assertFalse(ok)
        assertTrue(cleaned)
        assertEquals("jni boom", errorMessage)
    }

    @Test fun staleClearedViewModelDoesNotNotifyWhenActiveOwnerIsForeground() {
        assertTrue(isUiForeground(ownerPresent = true, ownerInForeground = true, selfInForeground = false, selfCleared = true))
        assertFalse(isUiForeground(ownerPresent = true, ownerInForeground = false, selfInForeground = true, selfCleared = false))
        assertTrue(isUiForeground(ownerPresent = false, ownerInForeground = false, selfInForeground = true, selfCleared = false))
        assertFalse(isUiForeground(ownerPresent = false, ownerInForeground = false, selfInForeground = true, selfCleared = true))
    }

    @Test fun parsesApkFilenameNameVersionAndSelfAppIdentityCleanly() {
        val selfRelease = parseApkFilename("remote-control-1.3.16.apk")
        assertEquals("Meonow", selfRelease.appName)
        assertEquals("v1.3.16", selfRelease.versionLabel)
        assertTrue(selfRelease.isSelfApp)

        val selfPlain = parseApkFilename("remote-control.apk")
        assertEquals("Meonow", selfPlain.appName)
        assertNull(selfPlain.versionLabel)
        assertTrue(selfPlain.isSelfApp)

        val selfDup = parseApkFilename("remote-control-1.3.17 (2).apk")
        assertEquals("Meonow", selfDup.appName)
        assertEquals("v1.3.17", selfDup.versionLabel)
        assertTrue(selfDup.isSelfApp)

        val selfMeonow = parseApkFilename("Meonow-1.3.22.apk")
        assertEquals("Meonow", selfMeonow.appName)
        assertEquals("v1.3.22", selfMeonow.versionLabel)
        assertTrue(selfMeonow.isSelfApp)

        val thirdPartyAbi = parseApkFilename("clash-meta-2.11.4-arm64-v8a-release.apk")
        assertEquals("Clash Meta", thirdPartyAbi.appName)
        assertEquals("v2.11.4", thirdPartyAbi.versionLabel)
        assertFalse(thirdPartyAbi.isSelfApp)

        val thirdPartyBeta = parseApkFilename("Telegram_v11.5.2-beta1.apk")
        assertEquals("Telegram", thirdPartyBeta.appName)
        assertEquals("v11.5.2-beta1", thirdPartyBeta.versionLabel)
        assertFalse(thirdPartyBeta.isSelfApp)

        val cjkApp = parseApkFilename("微信_8.0.50_official.apk")
        assertEquals("微信", cjkApp.appName)
        assertEquals("v8.0.50", cjkApp.versionLabel)
        assertFalse(cjkApp.isSelfApp)
    }

    @Test fun detectsSingleApkOfferAndComputesClampedDownloadProgress() {
        val apkOffer = PendingFiles(
            batch = "b1",
            count = 1,
            bytes = 25_000_000L,
            confirm = false,
            textCount = 0,
            textPreview = null,
            files = listOf(PendingFileEntry("remote-control-1.3.16.apk", 25_000_000L)),
        )
        assertTrue(apkOffer.isSingleApk)
        assertEquals("remote-control-1.3.16.apk", apkOffer.singleApkEntry?.name)

        val mixedOffer = apkOffer.copy(
            count = 2,
            files = listOf(
                PendingFileEntry("remote-control-1.3.16.apk", 25_000_000L),
                PendingFileEntry("readme.txt", 120L),
            ),
        )
        assertFalse(mixedOffer.isSingleApk)
        assertTrue(mixedOffer.hasFiles)
        assertNull(mixedOffer.primaryApkEntry)

        val queuedMultiApkOffer = apkOffer.copy(
            count = 2,
            files = listOf(
                PendingFileEntry("remote-control-1.3.19.apk", 25_000_000L),
                PendingFileEntry("remote-control-1.3.20.apk", 25_100_000L),
            ),
        )
        assertTrue(queuedMultiApkOffer.hasFiles)
        assertEquals("remote-control-1.3.20.apk", queuedMultiApkOffer.primaryApkEntry?.name)

        val pureTextOffer = PendingFiles(
            batch = "b-text",
            count = 1,
            bytes = 12L,
            confirm = false,
            textCount = 1,
            textPreview = "hello",
            files = emptyList(),
        )
        assertFalse(pureTextOffer.hasFiles)

        val session = ApkInstallSession(
            peer = "peer-1",
            fileName = "remote-control-1.3.16.apk",
            totalBytes = 1000L,
            appName = "Meonow",
            versionLabel = "v1.3.16",
            isSelfApp = true,
            phase = ApkInstallPhase.Downloading(
                jobId = "j1",
                doneBytes = 420L,
                totalBytes = 1000L,
                startedAtMs = 10L,
            ),
        )
        assertEquals(0.42f, session.progressFraction, 0.0001f)
        assertEquals(0f, session.copy(phase = ApkInstallPhase.Pending("b1", false)).progressFraction, 0.0001f)
        assertEquals(0f, session.copy(phase = ApkInstallPhase.Failed("network")).progressFraction, 0.0001f)
    }

    @Test fun outboundUploadLabelProgressMonotonicityAndRateFormatting() {
        assertEquals("demo.mp4", formatTransferLabel("demo.mp4", 1, isEn = false))
        assertEquals("demo.mp4 等 3 个文件", formatTransferLabel("demo.mp4", 3, isEn = false))
        assertEquals("demo.mp4 + 2 more", formatTransferLabel("demo.mp4", 3, isEn = true))
        assertEquals("2 个文件", formatTransferLabel(null, 2, isEn = false))
        assertEquals("File", formatTransferLabel("  ", 1, isEn = true))

        val preparing = ActiveFileSend(
            peer = "mac-1",
            jobId = "job-1",
            label = "video.mov",
            count = 1,
            phase = FileSendPhase.Preparing,
            doneBytes = 800_000L,
            totalBytes = 1_000_000L,
            startedAtMs = 100L,
        )
        assertEquals(0.8f, preparing.progressFraction, 0.0001f)
        assertEquals(80, preparing.progressPercent)

        // Transitioning from Preparing -> Sending resets network bytes cleanly instead of inheriting staging bytes.
        val startedSending = mergeUploadProgress(preparing, doneBytes = 128_000L, totalBytes = 1_000_000L, nowMs = 500L)
        assertEquals(FileSendPhase.Sending, startedSending.phase)
        assertEquals(128_000L, startedSending.doneBytes)
        assertEquals(500L, startedSending.transferStartedAtMs)

        // Subsequent Sending progress is monotonic and clamped to totalBytes.
        val regressed = mergeUploadProgress(startedSending, doneBytes = 64_000L, totalBytes = 1_000_000L, nowMs = 900L)
        assertEquals(128_000L, regressed.doneBytes)
        assertEquals(500L, regressed.transferStartedAtMs)

        val overshoot = mergeUploadProgress(regressed, doneBytes = 1_200_000L, totalBytes = 1_000_000L, nowMs = 1500L)
        assertEquals(1_000_000L, overshoot.doneBytes)
        assertEquals(100, overshoot.progressPercent)

        val completed = overshoot.copy(phase = FileSendPhase.Completed, doneBytes = 0L, totalBytes = 0L)
        assertEquals(1f, completed.progressFraction, 0.0001f)

        assertNull(computeTransferBytesPerSec(32_000L, 1_000L))
        assertNull(computeTransferBytesPerSec(512_000L, 200L))
        assertEquals(2_000_000L, computeTransferBytesPerSec(2_000_000L, 1_000L))
        assertEquals("1.9 MB/s", formatTransferRate(2_000_000L))
        assertEquals("512 KB/s", formatTransferRate(512L * 1024L))
        assertEquals("800 B/s", formatTransferRate(800L))

        assertTrue(
            hasVisibleFilePendingEntries(
                devices = emptyList(),
                texts = emptyList(),
                pending = emptyMap(),
                busy = emptySet(),
                activePulls = emptyMap(),
                activeSends = mapOf(startedSending.jobId to startedSending),
                recent = null,
            ),
        )
    }
}
