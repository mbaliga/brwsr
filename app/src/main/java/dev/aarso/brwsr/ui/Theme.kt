package dev.aarso.brwsr.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.aarso.brwsr.core.ThemeColors
import dev.aarso.brwsr.core.ThemeFile
import dev.aarso.brwsr.core.inkOn
import dev.aarso.brwsr.core.mix

/** The colours of brwsr's own interface. The defaults are its palette: near-black materials, warm ink, one violet accent. */
data class InkColors(
    val void: Color = Color(0xFF000000),
    val near: Color = Color(0xFF0A0809),
    val raised: Color = Color(0xFF121212),
    val surface: Color = Color(0xFF16161A),
    val surfaceRaised: Color = Color(0xFF212128),
    val surfaceHigh: Color = Color(0xFF2C2C34),
    val groove: Color = Color(0xFF050506),
    val edge: Color = Color(0xFF3A3A44),
    val rim: Color = Color(0x29FFFFFF),
    val hairline: Color = Color(0x14FFFFFF),
    val text: Color = Color(0xEBECE8E4),
    val textDim: Color = Color(0x8AECE8E4),
    val textFaint: Color = Color(0x45ECE8E4),
    val accent: Color = Color(0xFF8E7BFF),
    val accentBright: Color = Color(0xFFA593FF),
    val onAccent: Color = Color(0xFF0A0809),
    val wall: List<Color> = listOf(Color(0xFF050506), Color(0xFF0C0C10), Color(0xFF020203)),
    /** Drop-down menus, which Material draws. */
    val menu: Color = Color(0xFF211F26),
)

/**
 * brwsr is always dark, so it wears the file's dark half: `background` behind everything, `surface`
 * and `surfaceVariant` for panels and controls, `onSurface` for text and `primary` for the accent.
 * The rest is mixed from those. `secondary`, `tertiary` and the light half are not used.
 */
fun ThemeColors.toInk(): InkColors {
    val ink = Color(onSurface)
    return InkColors(
        void = Color(background),
        near = Color(background),
        raised = Color(surface),
        surface = Color(surface),
        surfaceRaised = Color(mix(surface, surfaceVariant, .5f)),
        surfaceHigh = Color(surfaceVariant),
        groove = Color(background),
        edge = Color(mix(surfaceVariant, onSurface, .2f)),
        rim = ink.copy(alpha = .16f),
        hairline = ink.copy(alpha = .08f),
        text = ink,
        textDim = ink.copy(alpha = .65f),
        textFaint = ink.copy(alpha = .42f),
        accent = Color(primary),
        accentBright = Color(mix(primary, onSurface, .25f)),
        onAccent = Color(inkOn(primary)),
        wall = listOf(Color(background), Color(mix(background, surface, .5f)), Color(background)),
        menu = Color(mix(surface, surfaceVariant, .5f)),
    )
}

/** The palette in use. Reads are observed, so a new theme redraws what is on screen. */
object Ink {
    private var colors by mutableStateOf(InkColors())

    /** Wears [theme], or brwsr's own colours when null. */
    fun wear(theme: ThemeFile?) { colors = theme?.dark?.toInk() ?: InkColors() }

    val Void get() = colors.void
    val Near get() = colors.near
    val Raised get() = colors.raised
    val Surface get() = colors.surface
    val SurfaceRaised get() = colors.surfaceRaised
    val SurfaceHigh get() = colors.surfaceHigh
    val Groove get() = colors.groove
    val Edge get() = colors.edge
    val Rim get() = colors.rim
    val Hairline get() = colors.hairline
    val Text get() = colors.text
    val TextDim get() = colors.textDim
    val TextFaint get() = colors.textFaint
    val Accent get() = colors.accent
    val AccentBright get() = colors.accentBright
    val OnAccent get() = colors.onAccent
    val Wall get() = colors.wall
    val Menu get() = colors.menu

    // The same in every theme: the lit discs of the orb and puck, text over a page's picture, and warnings.
    val Light = Color(0xFFD9D9D9)
    val OnLight = Color(0xFF0A0809)
    val OnPicture = Color(0xEBECE8E4)
    val Danger = Color(0xFFE5564B)
    val Warning = Color(0xFFE0941A)
    val Mono = FontFamily.Monospace
}

@Composable
fun BrwsrTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Ink.Accent, onPrimary = Ink.OnAccent, secondary = Ink.AccentBright,
            background = Ink.Void, surface = Ink.Raised, onSurface = Ink.Text, onBackground = Ink.Text,
            surfaceVariant = Ink.SurfaceRaised, onSurfaceVariant = Ink.TextDim, outline = Ink.Edge,
            surfaceContainer = Ink.Menu, error = Ink.Danger,
        ),
        content = content,
    )
}

val PanelShape = RoundedCornerShape(22.dp)

/** A raised glass-dark panel — the one container shape used for menus and sheets. */
@Composable
fun Panel(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier
            .clip(PanelShape)
            .background(Brush.verticalGradient(listOf(Ink.SurfaceRaised, Ink.Surface)))
            .border(BorderStroke(1.dp, Ink.Hairline), PanelShape)
            .padding(vertical = 8.dp),
        content = content,
    )
}

@Composable
fun SectionLabel(text: String) {
    Text(
        text.uppercase(),
        style = TextStyle(fontSize = 11.sp, letterSpacing = 1.2.sp, fontWeight = FontWeight.SemiBold, color = Ink.TextFaint),
        modifier = Modifier.padding(start = 18.dp, end = 18.dp, top = 14.dp, bottom = 6.dp),
    )
}

@Composable
fun MenuRow(
    label: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable RowScope.() -> Unit)? = null,
    onClick: (() -> Unit)? = null,
) {
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = 18.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        leading?.invoke()
        Column(Modifier.weight(1f)) {
            Text(label, color = Ink.Text, fontSize = 15.sp)
            if (detail != null) Text(detail, color = Ink.TextDim, fontSize = 12.sp)
        }
        trailing?.invoke(this)
    }
}

@Composable
fun ToggleRow(label: String, checked: Boolean, detail: String? = null, onChange: (Boolean) -> Unit) {
    MenuRow(label, detail = detail, onClick = { onChange(!checked) }, trailing = {
        Switch(
            checked = checked, onCheckedChange = onChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Ink.OnAccent, checkedTrackColor = Ink.Accent,
                uncheckedThumbColor = Ink.TextDim, uncheckedTrackColor = Ink.Groove, uncheckedBorderColor = Ink.Edge,
            ),
        )
    })
}

/** A row of mutually exclusive pills. */
@Composable
fun <T> Segmented(options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .padding(horizontal = 14.dp, vertical = 4.dp)
            .clip(CircleShape)
            .background(Ink.Groove)
            .padding(3.dp),
    ) {
        options.forEach { o ->
            val on = o == selected
            Box(
                Modifier
                    .weight(1f)
                    .clip(CircleShape)
                    .background(if (on) Ink.SurfaceHigh else Color.Transparent)
                    .clickable { onSelect(o) }
                    .padding(vertical = 9.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(label(o), color = if (on) Ink.Text else Ink.TextDim, fontSize = 13.sp, maxLines = 1)
            }
        }
    }
}
