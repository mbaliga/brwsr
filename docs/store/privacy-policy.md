# Privacy Policy — brwsr

> **Draft for owner review.** Working copy of the page to host at
> **https://asystemofcells.com/brwsr/privacy**. It describes what the code in this repository
> does. Re-check it against the release you publish and against `play-console.md`.

**Last updated: 22 December 2026**

brwsr is a web browser for Android (package `dev.aarso.brwsr`) made by **A System of Cells**.

## The short version

A System of Cells receives nothing from the app. We run no server that the app talks to, and
the app has no accounts, no advertising, no analytics and no tracking.

Like any browser, brwsr sends your requests to the websites you choose to visit, and those
sites receive what any website receives (your IP address, your request, cookies if you allowed
them). That is data the **websites** collect, under their own policies. It is not collected by
us, and the app does not control it.

## What the app sends

| To | What | When |
|---|---|---|
| The sites you visit, and the resources their pages load | Ordinary web requests, made by Android's WebView | When you open or load a page |
| Your chosen search engine (DuckDuckGo by default; Startpage, Brave, Google or Kagi) | The words you search for | When you submit a search |
| The same search engine (for Kagi, its suggestion address `kagisuggest.com`) | The words typed so far in the address bar, to get suggestions. Never something that reads as an address, and never your history or open pages. No cookies are sent. The engine sees your IP address | While you type, unless you turn off "Suggestions while typing" in Settings |
| Filter-list publishers (easylist.to, ublockorigin.github.io, adguardteam.github.io, pgl.yoyo.org, raw.githubusercontent.com, secure.fanboy.co.nz, malware-filter.gitlab.io) | A plain request for the list, with the user agent "brwsr". No browsing data. They see your IP address | At app start when lists are missing or older than 4 days, and when you update lists or switch one on or off |

Nothing is sent to us. Matches from your open pages and history are found on the phone.

**Request headers.** If "Send Global Privacy Control" is on (the default), the app adds
`Sec-GPC: 1` and `DNT: 1` to pages it loads itself (typed addresses, the wall), and makes the
page-readable value `navigator.globalPrivacyControl` true. Sites may ignore it. Pages reached by
tapping a link do not get the added headers. Android's WebView also
adds this app's package name to requests (`X-Requested-With`), so sites can tell which app you use.

## Cookies

brwsr refuses all cookies until you allow them, site by site, from the site's menu. While you are
on a site you have not allowed, nothing is stored and nothing stored earlier is sent. Android has
one cookie switch for a whole app, not one per page, so while you are on a site you **have**
allowed, another page still working in the background could store a cookie; the app deletes those
when you leave the allowed site or the app. On allowed sites, third-party cookies stay blocked
unless you change that in Settings. You can turn refusal off for all sites in Settings.

Refusing cookies does not refuse the other storage pages can use, such as local storage. Clear
browsing data removes it.

## What is stored on your phone

In the app's private storage:

- Your history: the address, title, visit count and time of last visit of up to 3,000 pages
- The sites you visit most, for the landing wall
- A small picture of the top of a page and the site's icon, per site (the picture can include
  whatever was on screen, such as a signed-in page)
- The addresses of your open pages, so they are there next time
- The latest day something was blocked and how many times, as one date and one number
- Your settings, your changes to individual sites (elements you hid, colours, fonts, CSS), and
  the downloaded filter lists
- What Android's WebView keeps: allowed cookies, local storage, cache and similar site data

There is no private (incognito) mode. The app has no password manager or form-fill of its own.
Home screen widgets, if you add them, show counts only; page titles and site names appear on a widget
only after you press Show on it. Nothing is stored in a cloud: the app opts out of Android's cloud backup and of copying its data
to a new phone. Android's own autofill, if you have enabled a service, is outside the app.

**Deleting it.** Settings, Clear browsing data removes history, the landing wall's sites with
their pictures and icons, cookies, site storage, the cache, the blocked count, and each page's back list. It keeps
your open pages and your changes to individual sites. Android's Clear storage for brwsr, or
uninstalling, removes everything. Files you save go to your Downloads folder and stay there.

## Permissions

| Permission | Why |
|---|---|
| `INTERNET` | Load pages, filter lists and suggestions |
| `ACCESS_NETWORK_STATE` | Lets WebView tell pages whether the phone is online |
| `WRITE_EXTERNAL_STORAGE` (Android 9 and older only) | Save downloads; asked for the first time you save one |

Sites cannot use your location, camera or microphone through brwsr: those requests are always
refused.

## Safe browsing and certificates

A page whose security certificate is not valid is not opened. Addresses without https are tried
over https first; if that fails, the app says so and opens the plain page only if you choose to.
Addresses on your own network, and ones with a port number, are opened as they are.

Google Safe Browsing, part of Android's WebView, is left on where the phone provides it. It checks addresses against lists of
dangerous sites and is run by Google under its own policy. The app opts out of the usage
statistics WebView would otherwise send to Google.

## Crash reports

If the app crashes, the next launch shows a recovery screen. The report holds the time, thread,
error type and message (web addresses in the message are removed), the stack trace, app version,
package name, how the app was installed, device make and model, Android version, and free and
total memory. It is kept in the app's private storage, up to 50 recent reports are kept, and the
error is also written to the system log. The app sends no crash report itself. A report leaves
your phone only if you tap Copy, Save file, Email, WhatsApp or share on that screen. If your
phone shares usage and diagnostics, Android and Google Play may collect crash data separately;
the app does not control that. The screen's Reset button wipes all of the app's stored data
after you confirm.

## Children

brwsr is a general web browser and is not directed at children. It can reach any site on the
web, including sites meant for adults. A System of Cells collects no personal information from
anyone, including children.

## Changes

If this policy changes, the date above changes and the new text is published at this URL.

## Contact

**A System of Cells**, brwsr@asystemofcells.com
