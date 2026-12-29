package com.rc.android.ui

import com.rc.android.model.AppLanguage
import com.rc.android.model.HINT_LOCKED
import com.rc.android.model.HINT_LOCK_NEEDS_REBIND
import com.rc.android.model.HINT_LOCK_UNLOCK_FAILED
import com.rc.android.model.HINT_MAC_PERMISSION
import com.rc.android.model.HINT_NO_DISPLAY
import com.rc.android.model.HINT_RDP
import com.rc.android.model.isAdvisoryLockHint
import com.rc.android.model.isBlockingHint
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LockScreenGlassNoticeTest {

    private val zhStrings = resolveRcStrings(AppLanguage.Zh)
    private val enStrings = resolveRcStrings(AppLanguage.En)

    @Test
    fun advisoryLockHintsAreNonBlockingAndPreserveLiveStream() {
        assertTrue(isAdvisoryLockHint(HINT_LOCK_NEEDS_REBIND))
        assertTrue(isAdvisoryLockHint(HINT_LOCK_UNLOCK_FAILED))
        assertFalse(isAdvisoryLockHint(0))
        assertFalse(isAdvisoryLockHint(HINT_NO_DISPLAY))
        assertFalse(isAdvisoryLockHint(HINT_LOCKED))

        assertFalse(isBlockingHint(0, hostMac = true, hasFirstFrame = true))
        assertFalse(isBlockingHint(HINT_LOCK_NEEDS_REBIND, hostMac = true, hasFirstFrame = true))
        assertFalse(isBlockingHint(HINT_LOCK_UNLOCK_FAILED, hostMac = true, hasFirstFrame = true))
        assertFalse(isBlockingHint(HINT_LOCK_NEEDS_REBIND, hostMac = true, hasFirstFrame = false))

        assertTrue(isBlockingHint(HINT_NO_DISPLAY, hostMac = true, hasFirstFrame = true))
        assertTrue(isBlockingHint(HINT_RDP, hostMac = false, hasFirstFrame = true))
        assertTrue(isBlockingHint(HINT_MAC_PERMISSION, hostMac = true, hasFirstFrame = false))

        // On Mac with live lock-screen video, missing Accessibility degrades to a non-blocking glass notice;
        // on Windows without service (no frame), HINT_LOCKED stays blocking.
        assertFalse(isBlockingHint(HINT_LOCKED, hostMac = true, hasFirstFrame = true))
        assertTrue(isBlockingHint(HINT_LOCKED, hostMac = false, hasFirstFrame = false))
    }

    @Test
    fun resolveLockNoticeSpecMapsAllStatesInZhAndEn() {
        assertNull(resolveLockNoticeSpec(0, hostMac = true, hasFirstFrame = true, strings = zhStrings))
        assertNull(resolveLockNoticeSpec(HINT_NO_DISPLAY, hostMac = true, hasFirstFrame = true, strings = zhStrings))
        assertNull(resolveLockNoticeSpec(HINT_LOCKED, hostMac = false, hasFirstFrame = true, strings = zhStrings))
        assertNull(resolveLockNoticeSpec(HINT_LOCKED, hostMac = true, hasFirstFrame = false, strings = zhStrings))

        val rebindZh = resolveLockNoticeSpec(HINT_LOCK_NEEDS_REBIND, hostMac = true, hasFirstFrame = true, strings = zhStrings)
        assertNotNull(rebindZh)
        assertEquals(LockNoticeKind.NeedsRebind, rebindZh!!.kind)
        assertTrue(rebindZh.title.contains("更新后"))
        assertTrue(rebindZh.detail.contains("Meonest"))

        val failedEn = resolveLockNoticeSpec(HINT_LOCK_UNLOCK_FAILED, hostMac = true, hasFirstFrame = true, strings = enStrings)
        assertNotNull(failedEn)
        assertEquals(LockNoticeKind.UnlockFailed, failedEn!!.kind)
        assertTrue(failedEn.detail.contains("Meonest"))

        val noAxZh = resolveLockNoticeSpec(HINT_LOCKED, hostMac = true, hasFirstFrame = true, strings = zhStrings)
        assertNotNull(noAxZh)
        assertEquals(LockNoticeKind.MacNoAccessibility, noAxZh!!.kind)
        assertTrue(noAxZh.title.contains("辅助功能"))
    }
}
