package dev.aarso.brwsr.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SiteRuleTest {
    @Test fun cookiesAreRefusedUntilAllowed() {
        assertFalse(SiteRule().cookies)
        assertTrue(SiteRule().isEmpty)
        assertFalse(SiteRule(cookies = true).isEmpty)
    }

    /** Otherwise allowing cookies on a subdomain would hide the changes made to its parent site. */
    @Test fun switchesThatLiveOutsideThePageDoNotCountAsChangingIt() {
        assertFalse(SiteRule(cookies = true, desktop = true, jsOff = true, textZoom = 130).changesPage)
        assertTrue(SiteRule(background = "#112233").changesPage)
        assertTrue(SiteRule(textCase = TextCase.Upper).changesPage)
        assertTrue(SiteRule(zaps = listOf(".x"), cookies = true).changesPage)
        assertTrue(SiteRule(adblockOff = true).changesPage)
    }
}
