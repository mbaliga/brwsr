package dev.aarso.brwsr.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.toArgb
import dev.aarso.brwsr.core.ThemeColors
import dev.aarso.brwsr.core.ThemeFile
import dev.aarso.brwsr.core.contrast
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class InkTest {

    private val pondDark = ThemeColors(
        primary = 0xFF8FD9B0.toInt(), secondary = 0xFF8FC1D6.toInt(), tertiary = 0xFFE3C36B.toInt(),
        background = 0xFF0A1210.toInt(), surface = 0xFF111C18.toInt(), surfaceVariant = 0xFF1C2A25.toInt(),
        onBackground = 0xFFE6F2EB.toInt(), onSurface = 0xFFE6F2EB.toInt(),
    )
    private val pond = ThemeFile("Pond", light = pondDark.copy(primary = 0xFF2F6B4F.toInt()), dark = pondDark)

    @After
    fun ownColours() = Ink.wear(null)

    @Test
    fun `wears the dark half and takes it off again`() {
        Ink.wear(pond)
        assertEquals(Color(pondDark.background), Ink.Void)
        assertEquals(Color(pondDark.primary), Ink.Accent)
        assertEquals(Color(pondDark.onSurface), Ink.Text)
        Ink.wear(null)
        assertEquals(Color(0xFF000000), Ink.Void)
        assertEquals(Color(0xFF8E7BFF), Ink.Accent)
    }

    @Test
    fun `text reads on every panel made from the file`() {
        val ink = pondDark.toInk()
        for (ground in listOf(ink.void, ink.surface, ink.surfaceRaised, ink.surfaceHigh, ink.menu)) {
            for (text in listOf(ink.text, ink.textDim)) {
                assertTrue("$text on $ground", contrast(text.compositeOver(ground).toArgb(), ground.toArgb()) >= 4.5)
            }
        }
        assertTrue(contrast(ink.onAccent.toArgb(), ink.accent.toArgb()) >= 4.5)
    }
}
