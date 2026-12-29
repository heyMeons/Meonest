package com.rc.android.state

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class AgentToolsStoreTest {

    @Test
    fun extractsAndNormalizesOfficialAntigravityAndCliLinks() {
        assertEquals(
            "https://antigravity.google.com",
            extractAgentUrl("https://antigravity.google.com/"),
        )
        assertEquals(
            "https://antigravity.google.com",
            extractAgentUrl("antigravity.google.com"),
        )

        val cliPaste = """
            Remote control on for this session.
            Hostname: macbook-pro-14-local-bright-vector
            Open https://antigravity.google.com/r/inst_98a7b6c5?p=c%2Ffd594327 on another device to continue this conversation.
        """.trimIndent()
        val url = extractAgentUrl(cliPaste)
        assertEquals(
            "https://antigravity.google.com/r/inst_98a7b6c5?p=c%2Ffd594327",
            url,
        )
        assertEquals(
            "macbook-pro-14-local-bright-vector",
            inferAgentName(url!!, cliPaste),
        )
    }

    @Test
    fun rejectsDeviceCodesAndUnsafeSchemes() {
        assertNull(extractAgentUrl("rc1qv8x92abcde"))
        assertNull(extractAgentUrl("rcr1xyz987654"))
        assertNull(extractAgentUrl("javascript:alert(1)"))
        assertNull(extractAgentUrl("file:///sdcard/Download/a.html"))
        assertNull(extractAgentUrl("https://user:pass@antigravity.google.com"))
        assertNull(extractAgentUrl("   "))
    }

    @Test
    fun formatsAccountAndInstanceSubtitlesCleanly() {
        assertEquals(
            "Google 账号直连",
            formatAgentSubtitle("https://antigravity.google.com", isEn = false),
        )
        assertEquals(
            "Google Account",
            formatAgentSubtitle("https://antigravity.google.com", isEn = true),
        )
        assertEquals(
            "Antigravity 实例 · devbox-swi…",
            formatAgentSubtitle("https://antigravity.google.com/r/devbox-swift-falcon?p=1", isEn = false),
        )
        assertEquals(
            "192.0.2.18:4400",
            formatAgentSubtitle("http://192.0.2.18:4400/", isEn = false),
        )
    }

    @Test
    fun upsertDeduplicatesByUrlSupportsEditingAndRoundTripsPersistence() {
        val seed = AgentToolsStore.defaultSeedItems()
        assertEquals(1, seed.size)
        assertEquals("Antigravity", seed.first().name)
        assertEquals(AGY_DASHBOARD_URL, seed.first().url)

        // Importing duplicate dashboard URL updates name instead of creating a second row.
        val (deduped, updatedSeed) = upsertAgentToolList(
            current = seed,
            rawInput = "https://antigravity.google.com/",
            customName = "AGY 主控台",
        )!!
        assertEquals(1, deduped.size)
        assertEquals("AGY 主控台", updatedSeed.name)

        // Importing an instance URL appends a second entry.
        val (withInstance, instItem) = upsertAgentToolList(
            current = deduped,
            rawInput = "https://antigravity.google.com/r/mbp14-work",
        )!!
        assertEquals(2, withInstance.size)
        assertEquals("Antigravity · mbp14-work", instItem.name)

        // Editing the second entry updates it in place.
        val (edited, editedItem) = upsertAgentToolList(
            current = withInstance,
            rawInput = "https://antigravity.google.com/r/mbp14-work?p=main",
            customName = "MacBook Pro 14",
            editingId = instItem.id,
        )!!
        assertEquals(2, edited.size)
        assertEquals("MacBook Pro 14", editedItem.name)
        assertEquals("https://antigravity.google.com/r/mbp14-work?p=main", edited[1].url)

        // Persistence round-trip preserves exact entries and strips any malformed lines.
        val encoded = serializeAgentTools(edited)
        val decoded = deserializeAgentTools(encoded + "\nmalformed_line\nid\tname\tjavascript:bad")
        assertNotNull(decoded)
        assertEquals(edited, decoded)
    }
}
