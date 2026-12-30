# brwsr

A fast, minimal browser. Android first; iOS / iPadOS later.

<img src="art/icon-512.png" width="96" alt="brwsr icon">

## The wall

Opening brwsr shows a wall of the pages you have open: a flat grid, edge to edge, each page with
its address on a gradient along the bottom. There is no tab strip; the wall is the switcher.

- **Pinch** for more or fewer pages per row (1 to 6). **Tap** a page to open it, **×** to close it.
- **Pinch in** on a page, at its smallest zoom, to come back to the wall.
- The cards are live: the page in front refreshes, then the others take turns.
- After a restart your pages are cards at once, and each loads when you open it.

With nothing open, the wall shows the sites you visit most (long-press to pin or remove). It uses
the same flat grid, or in Settings a curved wall, Coverflow or a carousel.

## The orb

On a page the only UI is a single **orb** in a corner, the same distance from the side as from the
bottom. It shows the site's icon, and a ring that fills while the page loads.

- **Pull** it: left = back, right = forward, down = reload, up = share. It turns violet and shows
  the action when letting go will fire it. Back with nothing behind the page goes to the wall.
- **Tap** it for the address bar and the menu.
- **Hold, then drag** it to another corner; it remembers.

The address bar finds open pages first, then history, then suggestions from the chosen search
engine. Words are sent for suggestions; anything that reads as an address is not. Off in Settings.

The menu holds **Read mode**, **Zappr**, **Customize**, **Nakd**, **Desktop site**, **Block ads &
trackers**, **Allow cookies**, **JavaScript**, **Pin to landing** and **Settings**.

Not there yet: anything on holding a link, find in page, a password box for addresses that ask for
one before the page opens (some routers do), and saving files a page makes itself.

## Refused by default

- **Cookies**, all of them, until you allow a site from its menu. Android has one cookie switch per
  app, so it follows the page in front ([`CookieGate`](app/src/main/java/dev/aarso/brwsr/web/CookieGate.kt)):
  what a background page slips in while you are on an allowed site is deleted when you leave it.
  Local storage is not blocked.
- **Cookie pop-ups**: hidden, and the common consent tools answered with their own reject button.
  Never an accept.
- **Ads and trackers**, in the network with EasyList, EasyPrivacy, uBlock filters, uBlock Privacy,
  AdGuard DNS, Peter Lowe's list, StevenBlack hosts, Fanboy Annoyances and URLhaus. A built-in
  list ([`builtin.txt`](app/src/main/assets/filters/builtin.txt)) is in force before the first page opens,
  offline too; the downloaded lists join a moment later, once they have been read. They refresh
  every 4 days, or on demand. Requests from service workers go through the same filter.
- **Ad spaces**: site-specific rules, plus the generic ones served the way uBlock does it. The page
  reports the classes and ids it has, and only rules that can match are injected.
- **Pop-ups** without a tap, pop-ups that lead to an ad domain, and jumps to ad domains that no one
  tapped for (server redirects are let through).
- **Location, camera, microphone**, with no way to allow them.

Global Privacy Control is on: `navigator.globalPrivacyControl` on every page, and the `Sec-GPC` and
`DNT` headers on pages opened from the app itself. Tapped links don't carry the headers.

The engine ([`FilterEngine`](app/src/main/java/dev/aarso/brwsr/adblock/FilterEngine.kt)) understands
hosts files, `||domain^`, wildcard/anchor/separator patterns, `/regex/`, `@@` exceptions,
`$third-party`, `$domain=`, kinds of request (`$script`, `$~image`), and `##` / `#@#` cosmetic rules.
Android doesn't say what a request is for, so the kind is read from its `Accept` header and file
ending ([`RequestKind`](app/src/main/java/dev/aarso/brwsr/adblock/RequestKind.kt)). Where that leaves a
doubt, a rule for some kinds only lets the request through. Rules it can't honour (scriptlets,
`$redirect`, `$csp`, procedural selectors) are skipped.

## Security

- When a page sends itself somewhere, the address, the icon and the site's switches stay with the page
  on the screen until the new one has arrived. An address you asked for shows at once.
- A bad certificate is never opened, and there is no button to go on. If the address asked for was
  plain http, the page over http is still offered.
- Public http addresses are tried over https first. If that fails, a page explains it, and the plain
  page opens only on a tap. Local and private addresses, and ones with a port number, are left on http.
- `javascript:`, `file:`, `content:` and `data:` are never loaded, from the address bar, a page or
  another app. Links to other apps need a tap; a page's `intent:` may name an app and an address,
  and nothing else in it is kept.
- Downloads ask first. File names are cleaned.
- Pages can call two functions ([`JsBridge`](app/src/main/java/dev/aarso/brwsr/web/JsBridge.kt)), which need a
  secret they don't have. A site's own rule is only ever sent to that site, so a page can't read
  off which others you have changed.
- Only the page you are looking at may show a dialog, open a window or another app.
- No cloud backup and no copy to a new phone. Addresses are stripped from crash reports.

## Zappr

An inspect-element view for getting rid of things. Open it from the site menu, then:

- **Tap** any element — it's outlined with its tag/class and size.
- **↑ / ↓** walk to the parent / back down.
- **Zap** hides it on this site, for good. **Zap all alike** hides every element of the same kind.
- **Style** opens the CSS editor with a ready-made rule for that element.
- **🔍 Search** by CSS selector (`.promo`, `aside`) or by **text** (`Sponsored`) — every match is
  outlined; **Wider/Narrower** pick how many ancestors around the text to take; **Zap all**
  saves it. Text zaps keep working on content that loads later (infinite feeds).

Zapped elements are listed in **Customize**, where each can be un-zapped.

## Customize

Per site, kept on the phone: **colours** for the page, text and links, **font**, **text size**,
**case**, **Dark** (a smart invert that leaves images alone), **Unstick** (un-pin sticky headers and
restore scrolling), **Hide images**, and a **CSS editor** that applies as you type. A second tab
holds CSS for **all sites**.

## Read mode

Only the article, as plain type on a dark sheet over the page. It is rebuilt from known tags, with
no scripts, styles or handlers of the page's. Back, or the menu, leaves it.

## Nakd

The old "strip this page of its CSS" bookmarklet, built in: removes every stylesheet,
`<style>` and inline style (and keeps removing any the page adds later), leaving only a tiny
guard so images don't overflow the screen. Tap once for this page, or **Always** for the site.

## Desktop mode — the trackball puck

Turning on **Desktop site** switches to a desktop user agent and a 1280px layout, and brings
up a cursor and a **puck**:

```
        ┌── scroll wheel (drag along it)
     ╱▔▔▔▔▔╲
   ╱ ╲ ═══ ╱ ╲
  │ L │ ◉ │ R │   ◉ centre: joystick or trackball; tap = click
   ╲ ╱  ☰  ╲ ╱    L/R: mouse buttons (primary ● on the left for right hands)
     ╲▁▁▁▁▁╱      ☰: drag to move · tap for puck settings · pinch to resize
```

- **Joystick**: push the centre; speed grows with how far you push.
- **Trackball**: roll the centre; it keeps rolling and slows down.
- Hold the primary button and steer to **drag** (select text, move sliders).
- **Right / left handed**: mirrors the buttons and moves the puck to that side.
- The cursor sends real mouse events — hover works, right-click opens the page's context
  menu, and the wheel scrolls whatever is under the cursor.

## Build

```bash
git submodule update --init          # shared-libraries (crash recovery)
./gradlew :app:testDebugUnitTest     # blocking, addresses, link safety, suggestions, orb, wall
./gradlew :app:assembleDebug
```

Requires JDK 17 and an Android SDK (`local.properties` → `sdk.dir`, or `ANDROID_HOME`).
AGP is pinned to **8.9.1** to match `shared-libraries` (Gradle rejects mixed AGP versions in
one composite build).

Injected-script tests (headless Chromium):

```bash
cd tools/js-test && npm install && npx playwright install chromium && node injected-scripts.test.js
```

The filter speed test runs against real lists if you fetch them into `app/build/filter-cache/`
(it is skipped otherwise, so CI never touches the network in unit tests).

CI builds a debug APK on every push and publishes `main` to the **brwsr-latest** prerelease.

**Signed release (Play upload)** builds the minified release. Run by hand or on a `v*` tag, it signs
with the upload key from the `BRWSR_UPLOAD_KEYSTORE_B64`, `BRWSR_UPLOAD_KEYSTORE_PASSWORD`,
`BRWSR_UPLOAD_KEY_ALIAS` and `BRWSR_UPLOAD_KEY_PASSWORD` secrets (or the older `ANDROID_` names). On a pull request it only proves the build.
Store texts are in `fastlane/`, the Play answers and privacy policy in `docs/store/`.

### Layout

| Path | |
|---|---|
| `app/src/main/java/dev/aarso/brwsr/core/` | Pure logic: addresses, link safety, suggestions, history search, orb, wall, puck maths |
| `…/adblock/` | `FilterEngine` (pure) and `FilterLists` (download, cache, compile, swap) |
| `…/data/` | Settings, per-site rules, history, top sites |
| `…/web/` | `Browser` (pages, WebView, blocking, injection), `CookieGate`, `SuggestClient`, `JsBridge`, `MouseInjector` |
| `…/ui/` | Orb & pill, site menu, wall, puck, Zappr bar, sheets, problem page, download bar |
| `…/widget/` | Home screen widgets ([`docs/WIDGETS.md`](docs/WIDGETS.md)) |
| `app/src/main/assets/js/` | `page.js` (document-start: cosmetic CSS, zaps, site look, cookie pop-ups, Nakd, GPC), `zappr.js`, `reader.js`, `desktop.js` |
| `art/` | App icon source + generator |
| `shared-libraries/` | Submodule — `com.asystemofcells:crash-recovery` and `:widget-kit` |

## Icon

The launcher icon is the artwork in `art/icon-512.png`. `art/make_icon.py` renders every density; it
draws a recreation unless the original is saved as `art/icon-source.png`.

## Not yet verified on a device

Built and tested without an Android device or emulator: unit tests, lint, the minified release build
and the injected scripts (in headless Chromium) are checked by CI. The list to go through on a phone
is [`DEVICE_CHECKS.md`](DEVICE_CHECKS.md).
