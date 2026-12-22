package dev.aarso.brwsr.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.aarso.brwsr.core.UrlInput
import dev.aarso.brwsr.web.DownloadAsk
import dev.aarso.brwsr.web.PageProblem

/** Stands in for a page that couldn't, or shouldn't, be opened. The orb still works over it. */
@Composable
fun ProblemPage(problem: PageProblem, onRetry: () -> Unit, onContinue: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier.fillMaxSize().background(Ink.Near)
            // The page underneath must not feel these taps.
            .pointerInput(Unit) { detectTapGestures { } }
            .windowInsetsPadding(WindowInsets.safeDrawing),
        contentAlignment = Alignment.Center,
    ) {
        Column(Modifier.widthIn(max = 420.dp).padding(horizontal = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                when (problem.kind) {
                    PageProblem.Kind.Certificate -> "This may not be the real site"
                    PageProblem.Kind.NoHttps -> "No secure connection"
                    PageProblem.Kind.Failed -> "Nothing here"
                },
                color = Ink.Text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold,
            )
            Text(UrlInput.pretty(problem.url), color = Ink.TextDim, fontSize = 13.sp, fontFamily = Ink.Mono, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(
                when (problem.kind) {
                    PageProblem.Kind.Certificate -> "${problem.detail} brwsr didn't open it."
                    PageProblem.Kind.NoHttps -> "${problem.detail} doesn't answer over https. Without it, anyone on the network can read or change this page."
                    PageProblem.Kind.Failed -> problem.detail
                },
                color = Ink.Text, fontSize = 15.sp, lineHeight = 22.sp,
            )
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Chip("Try again", accent = true, onClick = onRetry)
                if (problem.canContinue) Chip("Open without https", onClick = onContinue)
            }
        }
    }
}

/** A page wants to save a file. Nothing is written until the user says so. */
@Composable
fun DownloadBar(ask: DownloadAsk, atTop: Boolean, onSave: () -> Unit, onCancel: () -> Unit) {
    Box(
        Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(12.dp),
        contentAlignment = if (atTop) Alignment.TopCenter else Alignment.BottomCenter,
    ) {
        Panel(Modifier.widthIn(max = 560.dp).fillMaxWidth()) {
            Column(Modifier.padding(horizontal = 18.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(ask.name, color = Ink.Text, fontSize = 15.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(listOfNotNull(ask.size, ask.from).joinToString("  ·  "), color = Ink.TextDim, fontSize = 12.sp, fontFamily = Ink.Mono)
            }
            Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Chip("Save", accent = true, onClick = onSave)
                Chip("Don't save", onClick = onCancel)
            }
        }
    }
}
