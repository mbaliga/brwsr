package dev.aarso.brwsr

import android.Manifest
import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebStorage
import android.webkit.WebViewDatabase
import android.widget.FrameLayout
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.graphics.toArgb
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.lifecycleScope
import dev.aarso.brwsr.core.ThemeFile
import dev.aarso.brwsr.core.luminance
import dev.aarso.brwsr.ui.BrwsrScreen
import dev.aarso.brwsr.ui.BrwsrTheme
import dev.aarso.brwsr.ui.Ink
import dev.aarso.brwsr.ui.ScreenActions
import dev.aarso.brwsr.web.Browser
import dev.aarso.brwsr.web.BrowserHost
import com.asystemofcells.crashrecovery.CrashRecovery

class MainActivity : ComponentActivity(), BrowserHost {
    private var browser: Browser? = null
    private var fileCallback: ValueCallback<Array<Uri>>? = null
    private var videoView: View? = null
    private var videoExit: (() -> Unit)? = null

    private val files = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        fileCallback?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(res.resultCode, res.data))
        fileCallback = null
    }

    private var afterStorage: (() -> Unit)? = null
    private val storage = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) afterStorage?.invoke()
        else Toast.makeText(this, "Allow storage to save downloads", Toast.LENGTH_SHORT).show()
        afterStorage = null
    }

    /** Back closes full-screen video before it means anything else. Added on entry, so it goes first. */
    private val videoBack = object : OnBackPressedCallback(true) {
        override fun handleOnBackPressed() = exitVideoFullscreen()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (CrashRecovery.maybeShowRecovery(this, appLabel = "brwsr")) return
        enableEdgeToEdge()
        val app = application as BrwsrApp
        val b = Browser(this, app.settings, app.rules, app.topSites, app.history, app.filters, lifecycleScope)
        b.host = this
        browser = b
        b.restore(app.settings.restoreUrls.lines().filter { it.isNotBlank() })
        // The link that started us was opened then; coming back from recents must not open it again.
        val replayed = savedInstanceState != null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!replayed) handleIntent(intent)

        Ink.wear(ThemeFile.parseOrNull(app.settings.themeJson))
        setContent {
            // The clock and battery sit on brwsr's own ground, whatever the phone's mode is.
            val lightGround = luminance(Ink.Void.toArgb()) > 0.18
            LaunchedEffect(lightGround) {
                WindowCompat.getInsetsController(window, window.decorView).apply {
                    isAppearanceLightStatusBars = lightGround
                    isAppearanceLightNavigationBars = lightGround
                }
            }
            BrwsrTheme {
                LaunchedEffect(app.settings.immersive) { applyImmersive(app.settings.immersive) }
                BrwsrScreen(
                    b,
                    ScreenActions(
                        share = ::share,
                        exit = { moveTaskToBack(true) },
                        clearBrowsingData = ::clearBrowsingData,
                    ),
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val b = browser ?: return
        when (intent?.action) {
            Intent.ACTION_VIEW -> intent.dataString?.let(b::openFromOutside)
            Intent.ACTION_WEB_SEARCH -> intent.getStringExtra(SearchManager.QUERY)?.let(b::openFromOutside)
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)?.let(b::openFromOutside)
        }
    }

    override fun onPause() {
        super.onPause()
        val b = browser ?: return
        (application as BrwsrApp).settings.restoreUrls = b.openUrls().joinToString("\n")
        b.pause()
        // Asking for the cookie store starts WebView, so only when a page has already done so.
        if (b.tabs.any { it.webViewOrNull != null }) CookieManager.getInstance().flush()
    }

    override fun onResume() {
        super.onResume()
        browser?.resume()
    }

    override fun onDestroy() {
        browser?.destroy()
        super.onDestroy()
    }

    // ---- BrowserHost -------------------------------------------------------------------

    override fun chooseFiles(intent: Intent, callback: ValueCallback<Array<Uri>>): Boolean {
        fileCallback?.onReceiveValue(null)
        fileCallback = callback
        return try { files.launch(intent); true } catch (_: ActivityNotFoundException) { fileCallback = null; false }
    }

    override fun launchExternal(intent: Intent): Boolean =
        try { startActivity(intent); true } catch (_: ActivityNotFoundException) { false } catch (_: SecurityException) { false }

    override fun enterVideoFullscreen(view: View, onExit: () -> Unit) {
        exitVideoFullscreen()
        videoView = view
        videoExit = onExit
        (window.decorView as ViewGroup).addView(
            view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
        )
        applyImmersive(true)
        onBackPressedDispatcher.addCallback(this, videoBack)
    }

    override fun exitVideoFullscreen() {
        val v = videoView ?: return
        (window.decorView as ViewGroup).removeView(v)
        videoView = null
        videoBack.remove()
        videoExit?.invoke()
        videoExit = null
        applyImmersive((application as BrwsrApp).settings.immersive)
    }

    override fun withDownloadAccess(run: () -> Unit) {
        val needed = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
        if (!needed) { run(); return }
        afterStorage = run
        storage.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
    }

    // ---- helpers -----------------------------------------------------------------------

    private fun applyImmersive(on: Boolean) {
        val c = WindowCompat.getInsetsController(window, window.decorView)
        if (on) {
            c.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            c.hide(WindowInsetsCompat.Type.systemBars())
        } else {
            c.show(WindowInsetsCompat.Type.systemBars())
        }
    }

    private fun share(url: String, title: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, url).putExtra(Intent.EXTRA_SUBJECT, title)
        launchExternal(Intent.createChooser(send, null))
    }

    private fun clearBrowsingData() {
        val b = browser ?: return
        CookieManager.getInstance().removeAllCookies(null)
        WebStorage.getInstance().deleteAllData()
        WebViewDatabase.getInstance(this).clearHttpAuthUsernamePassword()
        b.forgetPages()
        (application as BrwsrApp).topSites.clearAll()
        (application as BrwsrApp).history.clear()
    }
}
