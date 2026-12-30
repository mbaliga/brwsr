package dev.aarso.brwsr.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.aarso.brwsr.core.WallDensity
import dev.aarso.brwsr.core.Corner
import dev.aarso.brwsr.core.OrbMargins
import dev.aarso.brwsr.core.SearchEngine
import dev.aarso.brwsr.core.WallStyle
import dev.aarso.brwsr.data.FilterListCatalog
import dev.aarso.brwsr.data.FontChoice
import dev.aarso.brwsr.data.Hand
import dev.aarso.brwsr.data.PuckMode
import dev.aarso.brwsr.data.Settings
import dev.aarso.brwsr.data.SiteRule
import dev.aarso.brwsr.data.TextCase
import kotlinx.coroutines.delay
import java.text.DateFormat
import java.util.Date

/** A bottom sheet over a dimmed page. */
@Composable
fun Sheet(title: String, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = .6f))
                .clickable(remember { MutableInteractionSource() }, null, onClick = onDismiss),
        )
        BoxWithConstraints(
            Modifier.align(Alignment.BottomCenter).windowInsetsPadding(WindowInsets.safeDrawing).imePadding().padding(10.dp),
        ) {
            Panel(Modifier.widthIn(max = 640.dp).fillMaxWidth().heightIn(max = maxHeight * .88f)) {
                Row(Modifier.fillMaxWidth().padding(start = 18.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(title, color = Ink.Text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Box(Modifier.size(44.dp).clip(CircleShape).clickable(onClick = onDismiss), contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.Close, "Close", tint = Ink.TextDim)
                    }
                }
                Column(Modifier.verticalScroll(rememberScrollState()), content = content)
            }
        }
    }
}

/** Per-site look: presets, zapped elements, and a CSS editor (site or all sites). */
@Composable
fun CustomizeSheet(
    host: String,
    rule: SiteRule,
    globalCss: String,
    prefill: String?,
    onRule: ((SiteRule) -> SiteRule) -> Unit,
    onTextZoom: (Int) -> Unit,
    onGlobalCss: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var global by remember { mutableStateOf(false) }
    var siteCss by remember(host) {
        mutableStateOf(if (prefill != null) (rule.css.trimEnd() + "\n\n$prefill {\n  \n}\n").trimStart() else rule.css)
    }
    // Zappr's "Style" arrives with a selector: persist the new block straight away.
    LaunchedEffect(prefill) { if (prefill != null) onRule { it.copy(css = siteCss) } }
    Sheet(host, onDismiss) {
        SectionLabel("Look")
        ToggleRow("Dark", rule.dark) { v -> onRule { it.copy(dark = v) } }
        ToggleRow("Unstick", rule.unstick, detail = "Un-pin sticky headers and nag bars") { v -> onRule { it.copy(unstick = v) } }
        ToggleRow("Hide images", rule.hideImages) { v -> onRule { it.copy(hideImages = v) } }
        SectionLabel("Colours")
        SwatchRow("Page", PAGE_COLOURS, rule.background) { c -> onRule { it.copy(background = c) } }
        SwatchRow("Text", TEXT_COLOURS, rule.textColor) { c -> onRule { it.copy(textColor = c) } }
        SwatchRow("Links", LINK_COLOURS, rule.linkColor) { c -> onRule { it.copy(linkColor = c) } }
        SectionLabel("Font")
        Segmented(FontChoice.entries, rule.font, { it.label }, { f -> onRule { it.copy(font = f) } })
        SectionLabel("Case")
        Segmented(TextCase.entries, rule.textCase, { it.label }, { c -> onRule { it.copy(textCase = c) } })
        SectionLabel("Text size  ${rule.textZoom}%")
        Slider(
            value = rule.textZoom.toFloat(), onValueChange = { onTextZoom((it / 5).toInt() * 5) }, valueRange = 50f..200f,
            colors = SliderDefaults.colors(thumbColor = Ink.Light, activeTrackColor = Ink.Accent, inactiveTrackColor = Ink.Groove),
            modifier = Modifier.padding(horizontal = 18.dp),
        )

        if (rule.zaps.isNotEmpty() || rule.textZaps.isNotEmpty()) {
            SectionLabel("Zapped")
            rule.zaps.forEach { sel ->
                RemovableRow(sel) { onRule { r -> r.copy(zaps = r.zaps - sel) } }
            }
            rule.textZaps.forEach { tz ->
                RemovableRow("“${tz.text}”" + if (tz.up > 0) "  ↑${tz.up}" else "") { onRule { r -> r.copy(textZaps = r.textZaps - tz) } }
            }
        }

        SectionLabel("CSS")
        Segmented(listOf(false, true), global, { if (it) "All sites" else "This site" }, { global = it })
        val text = if (global) globalCss else siteCss
        BasicTextField(
            value = text,
            onValueChange = {
                if (global) onGlobalCss(it) else { siteCss = it; onRule { r -> r.copy(css = it) } }
            },
            textStyle = TextStyle(color = Ink.Text, fontSize = 13.sp, fontFamily = Ink.Mono, lineHeight = 19.sp),
            cursorBrush = SolidColor(Ink.Accent),
            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.None),
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 140.dp)
                .padding(horizontal = 14.dp, vertical = 6.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(Ink.Groove)
                .padding(14.dp),
            decorationBox = { inner ->
                if (text.isEmpty()) Text("body { max-width: 40em; margin: auto }", color = Ink.TextFaint, fontSize = 13.sp, fontFamily = Ink.Mono)
                inner()
            },
        )
        Text(
            "Applies live as you type.",
            color = Ink.TextFaint, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 18.dp, vertical = 2.dp),
        )
        MenuRow("Reset this site", onClick = { siteCss = ""; onRule { SiteRule(cookies = it.cookies) }; onTextZoom(100) })
        Spacer(Modifier.size(8.dp))
    }
}

private val PAGE_COLOURS = listOf("#000000", "#14141A", "#1B2430", "#2A2320", "#FBF6EC", "#E9EEF2", "#FFFFFF")
private val TEXT_COLOURS = listOf("#ECE8E4", "#BDB7B1", "#A8C7A0", "#E8C07D", "#5A4636", "#2B3440", "#111111")
private val LINK_COLOURS = listOf("#A593FF", "#6FB7E9", "#6CC9A1", "#E0941A", "#E5564B", "#3B4FC4", "#1F6F54")

/** A colour for one part of the page. The first spot, a slash, is the site's own. */
@Composable
private fun SwatchRow(label: String, colours: List<String>, selected: String, onPick: (String) -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(start = 18.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, color = Ink.Text, fontSize = 15.sp, modifier = Modifier.widthIn(min = 56.dp))
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceBetween) {
            (listOf("") + colours).forEach { c ->
                val on = c.equals(selected, ignoreCase = true)
                Box(
                    Modifier.size(34.dp, 44.dp)
                        .clickable(onClickLabel = if (c.isEmpty()) "Site's own" else c) { onPick(c) }
                        .semantics { this.selected = on; contentDescription = if (c.isEmpty()) "$label: site's own" else "$label: $c" },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        Modifier.size(if (on) 28.dp else 22.dp).clip(CircleShape)
                            .background(if (c.isEmpty()) Ink.Groove else Color(android.graphics.Color.parseColor(c)))
                            .border(if (on) 2.dp else 1.dp, if (on) Ink.Accent else Ink.Edge, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) { if (c.isEmpty()) Text("/", color = Ink.TextDim, fontSize = 12.sp) }
                }
            }
        }
    }
}

@Composable
private fun RemovableRow(text: String, onRemove: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(start = 18.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, color = Ink.Text, fontSize = 13.sp, fontFamily = Ink.Mono, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Box(Modifier.size(44.dp).clip(CircleShape).clickable(onClick = onRemove), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Close, "Remove", tint = Ink.TextDim, modifier = Modifier.size(18.dp))
        }
    }
}

/** One distance, applied equally to the side and the bottom/top edge. */
@Composable
private fun InsetSlider(dp: Float, onChange: (Float) -> Unit) {
    Column(Modifier.padding(horizontal = 18.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Same on both edges", color = Ink.Text, fontSize = 15.sp)
            Text("${dp.toInt()} dp", color = Ink.TextDim, fontSize = 12.sp, fontFamily = Ink.Mono)
        }
        Slider(
            value = dp, onValueChange = onChange, valueRange = OrbMargins.MIN_DP..OrbMargins.MAX_DP,
            colors = SliderDefaults.colors(thumbColor = Ink.Accent, activeTrackColor = Ink.Accent, inactiveTrackColor = Ink.Groove),
        )
    }
}

/** The parts of Settings that something outside can open it at. */
enum class SettingsPart { Blocking, Data }

/** A section's name that scrolls itself, and what follows it, into view when [here]. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun SectionLabel(text: String, here: Boolean) {
    val spot = remember { BringIntoViewRequester() }
    val below = with(LocalDensity.current) { 320.dp.toPx() }
    LaunchedEffect(here) {
        if (!here) return@LaunchedEffect
        delay(60) // the sheet has to be laid out first
        spot.bringIntoView(Rect(0f, 0f, 1f, below))
    }
    Box(Modifier.bringIntoViewRequester(spot)) { SectionLabel(text) }
}

@Composable
fun SettingsSheet(
    settings: Settings,
    ruleCount: Int,
    updating: Boolean,
    listError: String?,
    blockedTotal: Long,
    onUpdateLists: () -> Unit,
    onListsChanged: () -> Unit,
    onRejectCookies: (Boolean) -> Unit,
    onBlockThirdParty: (Boolean) -> Unit,
    onClearBrowsing: () -> Unit,
    onDismiss: () -> Unit,
    part: SettingsPart? = null,
) {
    Sheet("Settings", onDismiss) {
        SectionLabel("Orb")
        Segmented(
            Corner.entries, settings.orbCorner,
            { when (it) { Corner.TopLeft -> "↖"; Corner.TopRight -> "↗"; Corner.BottomLeft -> "↙"; Corner.BottomRight -> "↘" } },
            { settings.orbCorner = it },
        )
        SectionLabel("Orb distance from the edge")
        InsetSlider(settings.orbInsetDp) { settings.orbInsetDp = it }
        ToggleRow("Full screen", settings.immersive, detail = "Hide the status and navigation bars") { settings.immersive = it }

        SectionLabel("Open pages per row")
        Segmented((WallDensity.MIN..WallDensity.MAX).toList(), settings.wallCols, { it.toString() }, { settings.wallCols = it })
        SectionLabel("Landing (no pages open)")
        Segmented(WallStyle.entries, settings.wallStyle, { it.label.substringBefore(' ') }, { settings.wallStyle = it })

        SectionLabel("Search")
        Segmented(SearchEngine.entries, settings.searchEngine, { it.label.take(10) }, { settings.searchEngine = it })
        ToggleRow(
            "Suggestions while typing", settings.webSuggestions,
            detail = "Sends the words you type to ${settings.searchEngine.label}. Never addresses",
        ) { settings.webSuggestions = it }

        SectionLabel("Blocking", here = part == SettingsPart.Blocking)
        ToggleRow("Reject all cookies", settings.rejectCookies, detail = "Allow them per site, from the site's menu", onChange = onRejectCookies)
        ToggleRow("Block ads & trackers", settings.adblock, detail = "$ruleCount rules · $blockedTotal blocked this session") { settings.adblock = it }
        ToggleRow("Clear ad spaces & cookie pop-ups", settings.cosmetic, detail = "Hides them, and answers cookie pop-ups with no") { settings.cosmetic = it }
        ToggleRow("Block pop-ups", settings.blockPopups) { settings.blockPopups = it }
        ToggleRow("Block third-party cookies", settings.blockThirdPartyCookies, detail = "On the sites where cookies are allowed", onChange = onBlockThirdParty)
        ToggleRow("Send Global Privacy Control", settings.sendGpc) { settings.sendGpc = it }

        SectionLabel("Filter lists")
        FilterListCatalog.all.forEach { spec ->
            ToggleRow(spec.title, spec.id in settings.enabledLists, detail = spec.what) { on ->
                settings.enabledLists = if (on) settings.enabledLists + spec.id else settings.enabledLists - spec.id
                onListsChanged()
            }
        }
        val updated = settings.listsUpdatedAt.takeIf { it > 0 }?.let { DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(it)) }
        MenuRow(
            if (updating) "Updating…" else "Update lists now",
            detail = listError ?: updated?.let { "Updated $it" },
            onClick = if (updating) null else onUpdateLists,
        )

        SectionLabel("Desktop mode puck")
        Segmented(Hand.entries, settings.hand, { "${it.name} hand" }, { settings.hand = it; settings.puckX = -1f })
        Segmented(PuckMode.entries, settings.puckMode, { it.label }, { settings.puckMode = it })

        SectionLabel("Data", here = part == SettingsPart.Data)
        var clearing by remember { mutableStateOf(0) } // 0 idle, 1 asked, 2 done
        MenuRow(
            when (clearing) { 1 -> "Tap again to clear"; 2 -> "Cleared"; else -> "Clear browsing data" },
            detail = "History, landing sites, cookies, site storage, cache. Open pages and per-site changes stay",
            onClick = if (clearing == 2) null else ({ if (clearing == 0) clearing = 1 else { onClearBrowsing(); clearing = 2 } }),
        )
        Row(Modifier.fillMaxWidth().padding(18.dp), horizontalArrangement = Arrangement.Center) {
            Text("brwsr", color = Ink.TextFaint, fontSize = 12.sp)
        }
    }
}
