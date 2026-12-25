package dev.aarso.brwsr.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.hypot

class CoreTest {
    private val ddg = SearchEngine.DuckDuckGo

    @Test fun urlInputResolves() {
        assertEquals("https://example.com", UrlInput.resolve("example.com", ddg))
        assertEquals("https://example.com/a?b=1", UrlInput.resolve(" example.com/a?b=1 ", ddg))
        assertEquals("http://localhost:8080", UrlInput.resolve("localhost:8080", ddg))
        assertEquals("http://192.168.1.1", UrlInput.resolve("192.168.1.1", ddg))
        assertEquals("https://x.org", UrlInput.resolve("https://x.org", ddg))
        assertEquals("https://duckduckgo.com/?q=hello+world", UrlInput.resolve("hello world", ddg))
        assertEquals("https://duckduckgo.com/?q=kotlin", UrlInput.resolve("kotlin", ddg))
        assertEquals("https://duckduckgo.com/?q=3.14", UrlInput.resolve("3.14", ddg))
        assertEquals("https://duckduckgo.com/?q=what%3A+is", UrlInput.resolve("what: is", ddg))
        assertEquals("", UrlInput.resolve("   ", ddg))
    }

    @Test fun typedCodeAndFilesAreSearchedForNotRun() {
        for (t in listOf("javascript:alert(1)", "file:///sdcard/a.html", "data:text/html,hi", "content://x/1", "intent://x")) {
            assertTrue(t, UrlInput.resolve(t, ddg).startsWith("https://duckduckgo.com/?q="))
        }
        assertEquals("about:blank", UrlInput.resolve("about:blank", ddg))
    }

    @Test fun otherAppsCanOnlyHandOverWebAddresses() {
        assertEquals("https://x.org/a", UrlInput.fromOutside("Look at this: https://x.org/a.", ddg))
        assertEquals("https://example.com", UrlInput.fromOutside("example.com", ddg))
        assertEquals("https://duckduckgo.com/?q=two+words", UrlInput.fromOutside("two words", ddg))
        for (t in listOf("javascript:alert(1)", "file:///data/data/dev.aarso.brwsr/files/history.json", "about:blank")) {
            assertTrue(t, UrlInput.fromOutside(t, ddg).startsWith("https://duckduckgo.com/?q="))
        }
        assertEquals("", UrlInput.fromOutside("  ", ddg))
    }

    @Test fun onlyAGuessedSchemeCountsAsGuessed() {
        assertTrue(UrlInput.schemeWasGuessed("example.com", UrlInput.resolve("example.com", ddg)))
        assertTrue(!UrlInput.schemeWasGuessed("https://example.com", UrlInput.resolve("https://example.com", ddg)))
        assertTrue(!UrlInput.schemeWasGuessed("two words", UrlInput.resolve("two words", ddg)))
    }

    @Test fun hosts() {
        assertEquals("example.co.uk", Hosts.registrable("a.b.example.co.uk"))
        assertEquals("example.com", Hosts.registrable("cdn.example.com"))
        assertEquals("news.ycombinator.com", Hosts.hostOf("https://www.news.ycombinator.com/x"))
        assertTrue(Hosts.isThirdParty("cdn.other.com", "www.site.com"))
        assertEquals(listOf("a.b.com", "b.com", "com"), Hosts.suffixes("a.b.com").toList())
    }

    @Test fun everyAddressTheBrowserOpensNamesItsSite() {
        for (u in listOf(
            "https://shop.example.com/x?a=1|2", "https://shop.example.com/?q={id}", "https://shop.example.com/a^b", "https://shop.example.com/a b\"<>`",
            "https://shop.example.com?x=[1]&y=100%", "https://shop.example.com#a#b", "https://me:pa%7Css@shop.example.com:8443/x",
            "HTTPS://WWW.Shop.Example.com./", "https:/shop.example.com/x", "https:\\\\shop.example.com\\@other.com/", "https://sh%6Fp.example.com",
        )) assertEquals(u, "shop.example.com", Hosts.hostOf(u))
        assertEquals("my_shop.example.com", Hosts.hostOf("https://my_shop.example.com/x"))
        assertEquals("xn--bcher-kva.example", Hosts.hostOf("https://b\u00fccher.example/x"))
        assertEquals("[::1]", Hosts.hostOf("http://[::1]:8080/x"))
        assertEquals("192.168.1.1", Hosts.hostOf("http://192.168.1.1:81/x"))
        for (u in listOf("", "null", "about:blank", "javascript:alert(1)", "data:text/html,//x.com", "https://", "example.com/x")) {
            assertEquals(u, null, Hosts.hostOf(u))
        }
    }

    @Test fun aPagesOwnJumpShowsItsAddressOnlyOnceItHasArrived() {
        val here = PageAddress().asking("https://a.com/").arriving("https://a.com/")
        val jumping = here.leaving(isRedirect = false)
        assertEquals("https://a.com/", jumping.shown)
        assertEquals("https://a.com/", jumping.leaving(isRedirect = true).shown)
        assertEquals("https://b.com/", jumping.arriving("https://b.com/").shown)
        // Nothing ever answered.
        assertEquals("https://a.com/", jumping.settled().shown)
    }

    @Test fun whatTheUserAsksForShowsAtOnce() {
        assertEquals("https://b.com/", PageAddress().asking("https://b.com/").shown)
        val asked = PageAddress(arrived = "https://a.com/").asking("https://b.com/")
        assertEquals("https://b.com/", asked.shown)
        // Passed on by b.com's server: still the address asked for, until the new page is there.
        assertEquals("https://b.com/", asked.leaving(isRedirect = true).shown)
        assertEquals("https://c.com/", asked.leaving(isRedirect = true).arriving("https://c.com/").shown)
        // The page on the screen set off somewhere of its own accord: its own address comes back.
        assertEquals("https://a.com/", asked.leaving(isRedirect = false).shown)
        // It was a file, or was stopped.
        assertEquals("https://a.com/", asked.settled().shown)
        assertEquals(null, PageAddress().asking("https://b.com/f.zip").settled().shown)
        assertTrue(PageAddress.same("https://B.com", "https://b.com/"))
        assertTrue(!PageAddress.same(null, null))
    }

    @Test fun cornersSnap() {
        assertEquals(Corner.TopLeft, Corner.nearest(10f, 10f, 100f, 200f))
        assertEquals(Corner.BottomRight, Corner.nearest(90f, 190f, 100f, 200f))
        assertEquals(Corner.BottomLeft, Corner.nearest(40f, 120f, 100f, 200f))
    }

    @Test fun joystickHasDeadzoneAndCurve() {
        assertEquals(0f to 0f, Joystick.velocity(5f, 0f, 100f, 1000f))
        val (half, _) = Joystick.velocity(50f, 0f, 100f, 1000f)
        val (full, _) = Joystick.velocity(100f, 0f, 100f, 1000f)
        assertEquals(1000f, full, 0.01f)
        assertTrue(half in 1f..400f) // curve: half push is well under half speed
        val (cx, cy) = Joystick.clamp(300f, 400f, 100f)
        assertEquals(100f, hypot(cx, cy), 0.01f)
    }

    @Test fun trackballDecays() {
        var v = 2000f
        repeat(120) { v = Trackball.decay(v, 1 / 60f) }
        assertEquals(0f, v, 0f)
    }

    @Test fun puckZones() {
        val s = 200f
        assertEquals(PuckZone.Center, PuckLayout.zoneAt(100f, 100f, s))
        assertEquals(PuckZone.Top, PuckLayout.zoneAt(100f, 5f, s))
        assertEquals(PuckZone.Bottom, PuckLayout.zoneAt(100f, 195f, s))
        assertEquals(PuckZone.Left, PuckLayout.zoneAt(5f, 100f, s))
        assertEquals(PuckZone.Right, PuckLayout.zoneAt(195f, 100f, s))
        assertEquals(PuckZone.Outside, PuckLayout.zoneAt(2f, 2f, s))
    }

    @Test fun wallGeometryIsSymmetric() {
        assertEquals(0f, Wall.curvedYaw(1, 3), 0f)
        assertEquals(-Wall.curvedYaw(0, 4), Wall.curvedYaw(3, 4), 0.001f)
        val l = Wall.coverflow(-2f)
        val r = Wall.coverflow(2f)
        assertEquals(-l.yaw, r.yaw, 0.001f)
        assertEquals(0f, Wall.coverflow(0f).yaw, 0f)
        assertTrue(abs(Wall.carouselAngle(0, 4, 0f)) < 0.001f)
        assertEquals(90f, Wall.carouselAngle(1, 4, 0f), 0.001f)
    }

    @Test fun pinchInFiresOnceWhenClosed() {
        val p = PinchIn()
        p.begin(400f)
        assertTrue(!p.update(380f))
        assertTrue(!p.update(300f))     // 75% — not far enough
        assertTrue(p.update(280f))      // 70%
        assertTrue(!p.update(100f))     // already fired this gesture
        p.begin(400f); assertTrue(p.update(200f)) // a new gesture can fire again
    }

    @Test fun pinchInIgnoresSpreadAndUnarmedAndTinyStarts() {
        val p = PinchIn()
        p.begin(300f); assertTrue(!p.update(600f))           // pinch OUT never fires
        p.begin(300f, armed = false); assertTrue(!p.update(50f)) // zoomed in: the page owns the pinch
        p.begin(60f); assertTrue(!p.update(10f))             // fingers touching: not a pinch
    }

    @Test fun wallDensityFollowsThePinch() {
        assertEquals(3, WallDensity.colsFor(3, 1f))
        assertTrue(WallDensity.colsFor(3, 0.5f) > 3)   // fingers together: denser
        assertTrue(WallDensity.colsFor(3, 2f) < 3)     // fingers apart: sparser
        assertEquals(WallDensity.MAX, WallDensity.colsFor(5, 0.1f))
        assertEquals(WallDensity.MIN, WallDensity.colsFor(2, 10f))
        assertTrue(WallDensity.refreshMillis(6) > WallDensity.refreshMillis(2))
    }

    @Test fun orbPullDirectionsAndArming() {
        assertEquals(PullDir.Left, OrbPull.direction(-30f, 4f))
        assertEquals(PullDir.Right, OrbPull.direction(30f, -4f))
        assertEquals(PullDir.Down, OrbPull.direction(3f, 40f))
        assertEquals(PullDir.Up, OrbPull.direction(3f, -40f))
        assertTrue(!OrbPull.armed(OrbPull.ARM_DP - 1f, true))
        assertTrue(OrbPull.armed(OrbPull.ARM_DP, true))
        assertTrue(!OrbPull.armed(500f, false))
        assertEquals(OrbPull.MAX_OFFSET_DP, OrbPull.offset(1000f, true), 0.001f)
        assertEquals(OrbPull.DISABLED_MAX_DP, OrbPull.offset(1000f, false), 0.001f)
    }

    @Test fun orbPullsDoWhatTheyShould() {
        assertEquals(OrbAction.Back, OrbActions.of(PullDir.Left, canGoBack = true))
        assertEquals(OrbAction.Wall, OrbActions.of(PullDir.Left, canGoBack = false))
        assertEquals(OrbAction.Forward, OrbActions.of(PullDir.Right, canGoBack = true))
        assertEquals(OrbAction.Reload, OrbActions.of(PullDir.Down, canGoBack = true))
        assertEquals(OrbAction.Share, OrbActions.of(PullDir.Up, canGoBack = true))
        assertTrue(!OrbActions.enabled(PullDir.Right, onPage = true, canGoForward = false))
        assertTrue(OrbActions.enabled(PullDir.Right, onPage = true, canGoForward = true))
        PullDir.entries.forEach { assertTrue(!OrbActions.enabled(it, onPage = false, canGoForward = true)) }
    }

    @Test fun everyPullCanBeReachedInEveryCornerAtEveryInset() {
        val orb = 54f
        for (c in Corner.entries) for (d in PullDir.entries) {
            var inset = OrbMargins.MIN_DP
            while (inset <= OrbMargins.MAX_DP) {
                val arm = OrbPull.armDistance(d, c, inset, orb)
                val towardEdge = (d == PullDir.Right && c.isRight) || (d == PullDir.Left && !c.isRight) ||
                    (d == PullDir.Down && c.isBottom) || (d == PullDir.Up && !c.isBottom)
                if (towardEdge) assertTrue("$c $d $inset", arm < inset + orb / 2f) else assertEquals(OrbPull.ARM_DP, arm, 0f)
                assertTrue(arm > 30f) // never so short that a nudge fires it
                inset += 4f
            }
        }
    }

    @Test fun orbInsetIsOneSymmetricValue() {
        assertTrue(OrbMargins.INSET_DP in OrbMargins.MIN_DP..OrbMargins.MAX_DP)
        // Room for a full pull toward the near edge: the orb travels at most MAX_OFFSET_DP.
        assertTrue(OrbMargins.INSET_DP > OrbPull.MAX_OFFSET_DP * 0.9f)
    }
}
