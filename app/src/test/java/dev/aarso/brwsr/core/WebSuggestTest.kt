package dev.aarso.brwsr.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WebSuggestTest {
    @Test fun onlyWordsAreSentNeverAddresses() {
        assertTrue(WebSuggest.shouldAsk("kotlin"))
        assertTrue(WebSuggest.shouldAsk("what is 3.14 in fractions"))
        for (t in listOf("", " a ", "example.com", "exam.", "https://x", "http://a b", "me@home", "localhost:80", "a/b", "x".repeat(81))) {
            assertFalse(t, WebSuggest.shouldAsk(t))
        }
    }

    @Test fun requestsAreHttpsAndEncoded() {
        for (e in SearchEngine.entries) {
            val u = WebSuggest.requestUrl("a b&c", e)
            assertTrue(u, u.startsWith("https://") && u.contains("a+b%26c") && !u.contains("%s"))
        }
    }

    @Test fun readsTheOpenSearchShape() {
        assertEquals(listOf("kotlin android", "kotlin flow"), WebSuggest.parse("""["kotlin",["kotlin","kotlin android","kotlin flow"]]""", "kotlin"))
        assertEquals(
            listOf("caf\u00e9 \"x\""),
            WebSuggest.parse(""" [ "c" , [ "caf\u00e9 \"x\"" , "caf\u00e9 \"x\"" ] , [], {"google:suggesttype":["QUERY"]} ] """, "c"),
        )
        assertEquals(2, WebSuggest.parse("""["q",["a1","b1","c1"]]""", "q", limit = 2).size)
    }

    @Test fun anythingElseGivesNothing() {
        for (b in listOf("", "<html>", "{}", "[]", "[\"q\"]", "[\"q\",[]]", "[\"q\",[1,2]]", "[\"q\",[\"unterminated", "[\"q\",[\"\\u00")) {
            assertTrue(b, WebSuggest.parse(b, "q").isEmpty())
        }
    }
}
