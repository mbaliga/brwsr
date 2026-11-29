# brwsr — Play Console answer sheet

> Only the **deltas** from `Personal-Tracker/store/HOUSE_DEFAULTS.md`.
>
> Drafted 2026-11-29 from the source on branch `claude/default-store-listings-u991hc`
> (`224d25d`), with the `shared-libraries` submodule checked out at its pin `6da7796`, and
> Google's Data safety help page (answer 10787469) fetched the same day. Nothing here has
> been built in release form or run on a device. The README itself says the wall direction,
> puck mouse events and thumbnail capture are unverified.

| | |
|---|---|
| applicationId | `dev.aarso.brwsr` (permanent once published) |
| Version | `0.1.0` (versionCode `1`), so the changelog file is `changelogs/1.txt` |
| minSdk / targetSdk / compileSdk | `26` / `36` / `36` |
| Category | **Tools** (owner may prefer Communication; see decisions) |
| Contact email | `brwsr@asystemofcells.com` |
| Website | `https://asystemofcells.com/brwsr` |
| Privacy policy | `https://asystemofcells.com/brwsr/privacy` (working copy: `privacy-policy.md`) |
| Title | `brwsr` (5 of 30) |
| Short description | "A web browser with no toolbar: one orb, built-in ad blocking, per-site controls." (80 of 80) |
| Full description | 3,877 of 4,000 characters, no em dashes |

**The owner must create, before submission:** the page at the privacy URL (it must return
200 to a logged-out reader), the website page, and the `brwsr@asystemofcells.com` mailbox
so that it delivers. None of these were checked and none exist as far as this repo shows.

## Blockers before the first upload

1. **No upload key.** Release signing reads `BRWSR_KEYSTORE_PATH`, `BRWSR_KEYSTORE_PASSWORD`,
   `BRWSR_KEY_ALIAS`, `BRWSR_KEY_PASSWORD`. If the path is unset the release build is
   **signed with the debug key**, which Play will not accept (`app/build.gradle.kts`).
   `release.yml` needs secrets `BRWSR_UPLOAD_KEYSTORE_B64`, `..._PASSWORD`, `BRWSR_UPLOAD_KEY_ALIAS`,
   `BRWSR_UPLOAD_KEY_PASSWORD`, and it fails the run if the bundle carries the debug key.
   Let Play manage the app signing key; keep this one as the upload key.
2. **R8 has never run.** Release is minified and shrunk, CI builds debug only, and the
   workflow comment says its first run is the first R8 build. `proguard-rules.pro` keeps only
   the `@JavascriptInterface` methods of `JsBridge`. Install the release APK and open pages
   before trusting it (Zappr and the cosmetic filter depend on that bridge).
3. **Debug APK and Play build share an applicationId**; uninstall the sideloaded
   `brwsr-latest` debug build before installing a Play build (it will not update over it).
4. **Store assets missing:** feature graphic and screenshots (`images/README.md`).
5. **Submodule** `shared-libraries` is needed to configure any Gradle task. At the pin it
   is crash-recovery **1.8.0**.

## App access

All functionality is available without special access: there are no accounts and no
credentials. Choose **All functionality is available without special access**. Give the
reviewer nothing else; they only need a network connection.

## Data safety

This is the part most likely to be answered wrongly, so the reasoning is written out.

What Google's page says (fetched 2026-11-29): "Collect" means transmitting data off the
device; "share" means transferring collected data to a third party. A webview in which users
are navigating the open web needs no declaration for data collected or shared there. The
page does not mention web browsers as such, and it lists "Web browsing history" as a data
type (information about the websites a user has visited).

**What the app itself stores, on the device only:** the list of visited sites (host, a root
URL, page title, visit count and last visit), a thumbnail and favicon per site, the URLs of
open tabs (so tabs reopen), per-site settings and Zappr rules, global CSS, settings, and
whatever the WebView stores (cookies, site storage, cache). Source: `TopSites.kt`,
`SiteRules.kt`, `Settings.kt`, `MainActivity.onPause`.

**What the app itself transmits, from the app and not from a page:**

| To | What | When |
|---|---|---|
| The nine filter-list publishers: `easylist.to`, `ublockorigin.github.io`, `adguardteam.github.io`, `pgl.yoyo.org`, `raw.githubusercontent.com`, `secure.fanboy.co.nz`, `malware-filter.gitlab.io` | A plain HTTPS GET with User-Agent `brwsr` and, once cached, `If-Modified-Since`. No browsing data. The host sees the phone's IP address | At app start if the lists are older than 4 days or none are cached, and on "Update lists now" or when a list is toggled in Settings (`FilterLists.kt`) |
| The search engine you chose | The text you type as a search | Only when you submit a search; this is the page load itself |
| The developer | **Nothing.** No analytics, crash reporting, telemetry or ad SDK is in the dependency list; the only non-AndroidX library is crash-recovery, which does no networking | Never |

Everything else is the WebView loading the pages you ask for, which falls under Google's
"open web" webview wording and is the user's direct request to a site.

**Recommended answers:**

| Question | Answer |
|---|---|
| Does the app collect or share any required user data types? | **No** is defensible, because the app itself sends nothing about the user to the developer or to a third party beyond the list downloads (which carry no user data) and the open-web page loads. **Owner decision (see below):** because Google does not address browsers directly, a conservative alternative is to declare **Web browsing history** as collected for App functionality, not shared, not ephemeral, required. The on-device history never leaves the phone, so the conservative answer overstates; choose consciously and make the policy match |
| Encrypted in transit | **Yes** for the app's own list downloads (HTTPS only). Pages loaded over `http://` are not encrypted; see the cleartext contradiction below. Answer conservatively if the form asks about pages |
| Data deletion | There is no account and the developer holds no data. In the app: Settings, Clear browsing data removes cookies, web storage, the cache, tab history lists and the top-sites list with thumbnails and icons. Per-site rules and the open-tab URL list are **not** cleared by it (see "Repo contradictions"). Uninstall or Android Clear storage removes everything. Do **not** tick "Users can request data deletion" as if there were an account |
| Ads / Advertising ID | **No** ads (no ad SDK, no `AD_ID`). The app blocks others' ads; it shows none |

"No data collected" must not be typed as a bare claim. In the policy and the answers keep
the distinction: the app collects nothing; the websites you visit receive what any website
receives, and this app does not control them.

### Safe Browsing, cookies, permission prompts (read from `Browser.kt`)

- **Safe Browsing:** the app does not set or disable it (`setSafeBrowsingEnabled` and the
  manifest opt-out are both absent), does not override `onSafeBrowsingHit`, and does not
  override `onReceivedSslError`, so WebView defaults apply: Safe Browsing follows the system
  WebView's own behaviour and invalid certificates are refused. That behaviour is
  Google's, not the app's, and is not claimed in the listing.
- **Cookies:** first-party cookies are accepted (WebView default); third-party cookies are
  off for each new WebView by default (`setAcceptThirdPartyCookies`), and changing the
  setting applies to new tabs only. Cookies are flushed on pause.
- **Site permissions:** `onPermissionRequest` always denies, and the geolocation prompt
  always answers "no", never remembered. There is no allow path. Mixed content is never
  allowed; file and content access are off; pop-ups need a user gesture; JavaScript can be
  turned off per site.
- **Downloads:** handed to Android's `DownloadManager`, which saves to the public Downloads
  folder and shows its own notification; the page's cookies for that URL are attached to the
  request.
- **Crash recovery (crash-recovery 1.8.0, default settings; `BrwsrApp` calls only
  `install`):** a crash report (time, thread, exception type and message up to 2,000
  characters, stack trace up to 64,000 characters, app version, package name, install
  source, device make and model, Android version, free and total memory) is written to the
  app's private storage, a history of up to 50 is kept, and the error is also written to
  the system log. No sanitiser is installed, so an exception message could contain a URL.
  Nothing is sent by the app; the report leaves only through Copy, Save file, Email,
  WhatsApp or the share sheet on the recovery screen. The default **Reset** wipes all of
  the app's data after a confirmation (it calls `clearApplicationUserData`, API 29 and up;
  on 26 to 28 it tells the user to use Android's Clear storage). The "set aside" mode is
  not enabled.

## Permissions

| Permission | Source | Why |
|---|---|---|
| `INTERNET` | app manifest | Load web pages; download filter lists |
| `ACCESS_NETWORK_STATE` | app manifest | **Not used by any app code** (no `ConnectivityManager`). Remove it, or keep it and say nothing; it is a normal permission either way |
| `WRITE_EXTERNAL_STORAGE`, `maxSdkVersion=28` | app manifest | Saving downloads on Android 8 and 9 |
| `dev.aarso.brwsr.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | normally merged from `androidx.core` | Expected, not seen: no build was run. Confirm on the release AAB |

No camera, microphone, location, contacts, notifications permission or `AD_ID` is declared.
All are normal permissions: no declaration form. The app is exported through `MainActivity`
only, with intent filters for `MAIN`, `VIEW` of `http` and `https` (BROWSABLE), `WEB_SEARCH`
and `SEND` of `text/plain`. Re-check the merged manifest on the release AAB.

## Target API

`targetSdk 36` meets Play's requirement (API 36 from 2026-08-31). Re-check the live rule at
submit time. Predictive back and edge-to-edge behaviour at 36 are device checks (the activity
calls `enableEdgeToEdge` and handles back in Compose).

## Target audience, content rating, UGC, ads, other App Content

- Target audience: **18 and over** (house default). Not designed for children.
- Ads: **No.** News, COVID, government, financial, health: **No.** Advertising ID: **No.**
- **Content rating questionnaire: this app differs from the house default.** The house
  default answers No to "unrestricted internet browsing". brwsr is a general web browser, so
  the honest answer is **Yes** to the question about unrestricted web access, and the
  user-generated-content questions follow the same logic: the app has no user-to-user
  features of its own, but it lets a user reach any site, including adult content and
  user-generated content. Answer the questionnaire literally and accept the resulting
  rating; IARC decides it, so do not promise a rating. Do not use the house "every question
  No" row for this app. Category: Utility, Productivity, Communication, or Other.
- **Play policy on WebView apps:** Google's Spam and Minimum Functionality policy rejects
  apps whose only job is to provide a WebView of a particular website. brwsr is a general
  browser with its own address field, tabs, search, blocking and per-site tools, so it is
  outside that wording, but say so plainly in review notes if asked: "general web browser,
  not a wrapper for one site".
- **Content the app cannot control:** the policy lists reporting and removal obligations for
  apps that host user-generated content. brwsr does not host any; it displays third-party
  sites. It has no report-content control. Record as an open question whether to add a
  "report a site" link or rely on Safe Browsing and the user's own judgement.
- **Default sites:** a new install seeds the wall with Wikipedia, DuckDuckGo, Hacker News,
  GitHub, Reddit, YouTube, Internet Archive and The Verge (`TopSites.seeds`). Reddit and
  YouTube host adult and user content; decide whether to keep them as seeds.

## Listing gate (claims that still need an owner device check)

All claims below are true of the source. None has been run. Do not upload until the owner
ticks each row or the sentence is cut.

| Listing claim | Check on a phone |
|---|---|
| One orb, drag to corner, tap for pill, long-press for tabs | Do all three; corner is remembered after restart |
| Pill: search engine choice, Go, menu | Search each engine; confirm Go loads |
| Landing wall, four layouts, thumbnails, pin/remove | Cycle layouts; thumbnails appear (README: capture unverified; curved-wall direction unverified) |
| Per-site switches remember their state | Toggle each, restart, revisit the site |
| Block ads & trackers works and per-site off reloads | Load an ad-heavy page with and without it; menu count shows blocked requests |
| Lists download and refresh | Settings shows rule count and "Updated" time; airplane mode shows the "Couldn't fetch" text |
| Pop-up blocking, ad-domain jump blocking, third-party cookies off | Test pages |
| Sites cannot use location, camera, microphone | Visit a geolocation test page |
| Global Privacy Control | `navigator.globalPrivacyControl` is true; the header is sent only on loads started from the app (typed or wall), not on link clicks (`loadUrl` extra headers apply to that request only). The listing says "sends the signal" without saying where; consider softening |
| Zappr tap, parent, zap-all-alike, search by text, un-zap in Customize | Run it on a real page |
| Customize: dark, unstick, hide images, font, text size, CSS editor | Each |
| Nakd once and always | Both |
| Desktop site and puck (README lists mouse events, right-click, wheel as unverified) | Joystick and trackball, buttons, scroll wheel, left-hand mirror |
| Downloads via Android's download manager | Download a file on Android 8, 10 and 14 if possible |
| Open links from other apps; share text to brwsr | Tap a link in another app; check the app chooser. "Set as default browser" is not claimed |
| Clear browsing data | Run it; confirm what is gone (see contradictions) |
| Tabs reopen after a restart | Force-stop and reopen |
| No private mode, no bookmarks screen, no extensions, no password manager | Confirmed absent by grep; confirm in use. Android autofill may still offer to save passwords through a system service; unverified |

Cut for lack of confirmation: any speed claim ("fast"), any rule count (it depends on
downloads), "pinch to open tabs" (code exists, behaviour unverified), "set as default
browser", the DNT claim, Safe Browsing, and "redirects into ad domains" (see below).

## Open owner decisions

1. **Data safety stance:** "No data collected" with the explanation above, or declare Web
   browsing history as a conservative answer. The policy text is written to work with either.
2. **Category:** Tools or Communication. (HOUSE_DEFAULTS has no browser row.)
3. **Content rating answers** for an open browser (above) and whether Reddit and YouTube stay
   as seeded wall entries.
4. **Report-a-site / safety link:** add one, or not.
5. **Public listing or sideload only**, and whether the account is personal or an
   organisation (a personal account created after 2023-11-13 must run a closed test with at
   least 12 testers for 14 days first; check the live rule).
6. **Title:** `brwsr` alone is minimal. Alternative within 30 characters: "brwsr: One-Orb Web Browser".
7. **Remove `ACCESS_NETWORK_STATE`** (unused) and whether to enable crash-recovery's
   set-aside reset instead of the wiping default. Code changes, not made here.

## Repo contradictions found

- README: "Global Privacy Control + DNT sent". The `Sec-GPC` and `DNT` headers go only with
  `loadUrl` in `Browser.load`, so only on pages started from the pill, wall or tab restore;
  link clicks and redirects carry no such header. The script property
  `navigator.globalPrivacyControl` is set on pages where the injected script runs.
- README: "redirects into ad domains without a tap blocked". The code
  (`shouldOverrideUrlLoading`) blocks main-frame navigations without a gesture to blocked
  domains but explicitly skips server redirects (`request.isRedirect.not()`). The listing says
  "page-started jumps", not redirects.
- README: "~300k rules". Not verifiable; depends on downloads. Not used.
- `libs.versions.toml` asks for `crash-recovery` **1.4.0**; the pinned submodule is **1.8.0**.
  Composite substitution means the build still resolves, but the file is stale. The
  `11bd779` commit message says the pin's "default reset" is unchanged.
- Cleartext: `UrlInput` turns `localhost` and IP addresses into `http://`, the orb draws a
  warning rim for `http://` pages, and `UrlInput` allows `http`, but the manifest sets no
  `usesCleartextTraffic` or network security config and the app targets 36, where cleartext
  is off by default. Whether WebView then refuses `http://` pages (typically
  `ERR_CLEARTEXT_NOT_PERMITTED`) needs a device check. The listing makes no http claim.
- The insecure-page warning is a rim colour only, with no glyph or label.
- "Clear browsing data" detail says "History, top sites, cookies, cache". It also resets the
  wall to the eight seeded sites (dropping pins), but leaves the open-tab list and
  per-site rules. Tab history is cleared per tab.
- `ACCESS_NETWORK_STATE` is declared but unused.
- The README calls the app "Android first; iOS / iPadOS later"; nothing here covers iOS.

## Pre-submit checklist

- [ ] Create the privacy URL, website page and mailbox; confirm 200 and delivery
- [ ] Create the upload keystore and the four GitHub secrets; run the Release workflow
- [ ] Install the release APK, run the Listing gate on a phone
- [ ] Inspect the release AAB: merged manifest, R8 output, 16 KB alignment
- [ ] Render the 1024x500 feature graphic; capture screenshots without real history
- [ ] Make the owner decisions above; fill the content rating literally
- [ ] Re-check the live target-API rule, Data safety wording and closed-test rule
