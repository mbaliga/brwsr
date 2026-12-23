package dev.aarso.brwsr.ui

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.aarso.brwsr.core.ThemeColors
import dev.aarso.brwsr.core.ThemeFile
import dev.aarso.brwsr.data.Settings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What came out of the file the person picked. */
private sealed interface Picked {
    data class Theme(val theme: ThemeFile, val text: String) : Picked
    data class Problem(val reason: String) : Picked
}

/**
 * Colours for brwsr's own interface, from a file. A file is never put on straight away: its name,
 * colours and whole text show first, and it is worn only after "Use it".
 */
@Composable
internal fun ThemeRows(settings: Settings) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var picked by remember { mutableStateOf<Picked?>(null) }
    // Any type: a .json file arrives as application/json, text/plain or octet-stream depending on who serves it.
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch { picked = readTheme(context, uri) }
    }
    val active = remember(settings.themeJson) { ThemeFile.parseOrNull(settings.themeJson) }
    fun wear(json: String) {
        settings.themeJson = json
        Ink.wear(ThemeFile.parseOrNull(json))
        picked = null
    }

    MenuRow(
        active?.name ?: "Theme file",
        detail = if (active == null) "Colours from a file. One made for Fotoz, Runout or Fylz works too" else "Tap to choose another",
        onClick = { picker.launch(arrayOf("*/*")) },
    )
    if (active != null) MenuRow("Back to brwsr's own colours", onClick = { wear("") })

    when (val p = picked) {
        null -> Unit
        is Picked.Problem -> MenuRow("brwsr can't use this file", detail = p.reason, onClick = { picked = null })
        is Picked.Theme -> {
            Swatches(p.theme.dark)
            Text(
                p.text, color = Ink.Text, fontSize = 12.sp, fontFamily = Ink.Mono, softWrap = false,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 6.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Ink.Groove)
                    .heightIn(max = 220.dp)
                    .verticalScroll(rememberScrollState())
                    .horizontalScroll(rememberScrollState())
                    .padding(14.dp),
            )
            MenuRow(
                "Use ${p.theme.name}",
                detail = if (p.theme.hardToRead) "Some text may be hard to read in these colours" else "brwsr is always dark, so it uses the dark half",
                onClick = { wear(p.text) },
            )
            MenuRow("Cancel", onClick = { picked = null })
        }
    }
}

/** The dark half, side by side. The text below lists it, so screen readers skip this. */
@Composable
private fun Swatches(colors: ThemeColors) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp).clip(RoundedCornerShape(12.dp)).clearAndSetSemantics {}) {
        listOf(colors.background, colors.surface, colors.surfaceVariant, colors.onSurface, colors.primary).forEach {
            Box(Modifier.weight(1f).height(32.dp).background(Color(it)))
        }
    }
}

private suspend fun readTheme(context: Context, uri: Uri): Picked = withContext(Dispatchers.IO) {
    val read = runCatching {
        context.contentResolver.openInputStream(uri)?.use { input ->
            // One byte past the limit is enough to know it is too large.
            val bytes = ByteArray(ThemeFile.MAX_BYTES + 1)
            var size = 0
            while (size < bytes.size) {
                val n = input.read(bytes, size, bytes.size - size)
                if (n < 0) break
                size += n
            }
            String(bytes, 0, size, Charsets.UTF_8).removePrefix("\uFEFF") to size
        }
    }.getOrNull()
    when {
        read == null -> Picked.Problem("The file couldn't be opened")
        read.second > ThemeFile.MAX_BYTES -> Picked.Problem("It is too large to be a theme file")
        else -> when (val result = ThemeFile.parse(read.first)) {
            is ThemeFile.Result.Valid -> Picked.Theme(result.theme, read.first)
            is ThemeFile.Result.Invalid -> Picked.Problem(result.reason)
        }
    }
}
