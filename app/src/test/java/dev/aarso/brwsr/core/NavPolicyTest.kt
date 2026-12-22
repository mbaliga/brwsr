package dev.aarso.brwsr.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NavPolicyTest {
    @Test fun pagesCanNeverReachFilesOrRunCodeThroughALink() {
        for (u in listOf(
            "javascript:alert(1)", " JavaScript:alert(1)", "data:text/html,x", "file:///data/data/x", "content://contacts/1",
            "blob:https://a.com/1", "view-source:https://a.com", "about:config", "no scheme at all", "",
        )) assertEquals(u, LinkKind.Blocked, NavPolicy.classify(u, hasGesture = true))
    }

    @Test fun otherAppsOpenOnlyForATap() {
        assertEquals(LinkKind.External, NavPolicy.classify("tel:123", hasGesture = true))
        assertEquals(LinkKind.External, NavPolicy.classify("intent://x#Intent;scheme=foo;end", hasGesture = true))
        assertEquals(LinkKind.Blocked, NavPolicy.classify("tel:123", hasGesture = false))
        assertEquals(LinkKind.Web, NavPolicy.classify("HTTPS://a.com", hasGesture = false))
    }

    @Test fun anIntentLinksFallbackMustBeAWebPage() {
        assertEquals("https://a.com/x", NavPolicy.safeFallback("https://a.com/x"))
        assertNull(NavPolicy.safeFallback("javascript:alert(document.cookie)"))
        assertNull(NavPolicy.safeFallback("file:///sdcard/x.html"))
        assertNull(NavPolicy.safeFallback(null))
    }

    @Test fun publicHttpIsUpgradedAndLocalIsNot() {
        assertEquals("https://example.com/a?b=http://c", NavPolicy.upgrade("http://example.com/a?b=http://c"))
        assertEquals("https://example.com", NavPolicy.upgrade("HTTP://example.com"))
        for (u in listOf(
            "https://example.com", "http://localhost/", "http://localhost:8080", "http://192.168.1.1/admin", "http://10.0.0.2",
            "http://172.20.0.1", "http://printer.local", "http://nas", "http://[::1]/", "http://example.com:8080/",
        )) assertNull(u, NavPolicy.upgrade(u))
        assertEquals("https://172.40.0.1/", NavPolicy.upgrade("http://172.40.0.1/"))
    }

    @Test fun siteScriptsRunOnTheirSiteOnly() {
        assertEquals(
            setOf("https://example.com", "http://example.com", "https://*.example.com", "http://*.example.com"),
            SiteOrigins.of("example.com"),
        )
        assertEquals(setOf("https://192.168.1.1", "http://192.168.1.1"), SiteOrigins.of("192.168.1.1"))
        assertEquals(setOf("https://localhost", "http://localhost"), SiteOrigins.of("localhost"))
        // A name that can't be written as a rule must give none, never one that matches everything.
        assertTrue(SiteOrigins.of("*").isEmpty())
        assertTrue(SiteOrigins.of("").isEmpty())
        assertTrue(SiteOrigins.of("[::1]").isEmpty())
    }

    @Test fun cookiesExpireEverywhereTheyCouldHaveBeenSet() {
        assertEquals(listOf("a", "b"), CookieText.names("a=1; b=x=y; a=2"))
        assertTrue(CookieText.names(null).isEmpty())
        val lines = CookieText.expire("sid", "shop.example.co.uk")
        assertEquals("sid=; Max-Age=0; Path=/", lines.first())
        assertTrue(lines.any { it.endsWith("Domain=shop.example.co.uk") })
        assertTrue(lines.any { it.endsWith("Domain=example.co.uk") })
        assertFalse(lines.any { it.endsWith("Domain=co.uk") })
    }

    @Test fun downloadNamesCannotClimbHideOrGrow() {
        assertEquals("passwd", DownloadName.clean("../../etc/passwd"))
        assertEquals("x.apk", DownloadName.clean("..\\..\\x.apk"))
        assertEquals("invoicefdp.exe", DownloadName.clean("invoice\u202Efdp.exe"))
        assertEquals("bashrc", DownloadName.clean(".bashrc"))
        assertEquals("download", DownloadName.clean("///"))
        assertEquals("a_b_.txt", DownloadName.clean("a:b?.txt"))
        val long = DownloadName.clean("n".repeat(400) + ".pdf")
        assertTrue(long.length <= 120 && long.endsWith(".pdf"))
        assertEquals("2.3 MB", DownloadName.size(2_300_000))
        assertNull(DownloadName.size(-1))
    }

    @Test fun crashReportsHoldNoAddresses() {
        assertEquals(
            "Bad url https://(address removed) in frame",
            Redact.urls("Bad url https://bank.example/account?id=9#x in frame"),
        )
        assertEquals("plain text", Redact.urls("plain text"))
    }
}
