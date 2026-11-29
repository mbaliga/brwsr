# Privacy Policy — brwsr

> **Draft for owner review.** Working copy of the hosted page, describing what the source
> does as read on 2026-11-29, not a release build. Re-check it against the release you
> publish and against `play-console.md`. Intended URL:
> **https://asystemofcells.com/brwsr/privacy** (the owner must publish it).

**Last updated: 29 November 2026**

brwsr is a web browser for Android (package `dev.aarso.brwsr`) made by **A System of Cells**.

## The short version

A System of Cells receives nothing from the app. We run no server that the app talks to, and
the app has no accounts, no advertising, no analytics and no tracking.

Like any browser, brwsr sends your requests to the websites you choose to visit, and those
sites receive what any website receives (your IP address, your request, cookies they set).
That is data the **websites** collect, under their own policies. It is not collected by us or
by the app, and the app does not control it.

## What the app itself sends

| To | What | When |
|---|---|---|
| The sites you visit, and the resources their pages load | Ordinary web requests, made by Android's WebView | When you open or load a page |
| Your chosen search engine (DuckDuckGo by default; Startpage, Brave, Google or Kagi) | The text you typed as a search | When you submit a search |
| Filter-list publishers (easylist.to, ublockorigin.github.io, adguardteam.github.io, pgl.yoyo.org, raw.githubusercontent.com, secure.fanboy.co.nz, malware-filter.gitlab.io) | A plain HTTPS request with the user agent "brwsr". No browsing data. They can see your IP address | At app start when lists are missing or older than 4 days, and when you tap Update lists now or switch a list on or off |

Nothing is sent to us. The address bar suggestions come only from the sites stored on your
phone; no suggestion request is made.

**Request headers.** If "Send Global Privacy Control" is on (the default), the app adds
`Sec-GPC: 1` and `DNT: 1` to pages it loads itself (typed addresses, the landing wall,
restored tabs), and makes the page-readable value `navigator.globalPrivacyControl` true.
Sites may ignore it. Pages reached by clicking a link do not get the added headers.

## What is stored on your phone

In the app's private storage:

- A list of sites you have visited: host, the site's root address, page title, visit count
  and time of last visit
- A small picture of the top of a page you visited, and the site's icon, per site (the
  picture can include whatever was on screen, such as a signed-in page)
- The addresses of your open tabs, so they reopen
- Your settings, per-site settings (including elements you hid and CSS you wrote), and the
  downloaded filter lists
- What the Android WebView keeps: cookies, local storage, cache and similar site data

There is no private (incognito) mode. The app has no password manager or form-fill of its
own, and nothing is stored in a cloud: the app turns Android cloud backup off. Android's
own autofill, if you have enabled a service, is outside the app.

**Deleting it.** Settings, Clear browsing data removes cookies, web storage, the cache, each
tab's back list, and the visited-sites list with its pictures and icons (the landing wall
returns to its starting sites). It does not remove your per-site settings or your list of open
tabs while they are open. Android's Clear storage for brwsr, or uninstalling, removes
everything. Files you download are saved in your Downloads folder by Android's download
manager and are not removed by either.

## Permissions

| Permission | Why |
|---|---|
| `INTERNET` | Load pages and download filter lists |
| `ACCESS_NETWORK_STATE` | Declared by the app; not used by its code |
| `WRITE_EXTERNAL_STORAGE` (Android 9 and older only) | Save downloads |

Sites cannot use your location, camera or microphone through brwsr: those requests are
always denied. brwsr asks for no contacts, files, camera, microphone or location permission.
Pop-ups not started by a tap are blocked, third-party cookies are off for new tabs by
default, and unsafe mixed content is not allowed.

## Safe browsing and certificates

The app does not turn off Android WebView's own protections, and does not accept invalid
certificates. How those work is decided by the WebView on your phone, which is updated by
Google through Android, not by this app.

## Crash reports

If the app crashes, the next launch shows a recovery screen. The report holds the time,
thread, error type and message as the exception states it (an error message can occasionally
contain a web address), the stack trace, app version, package name, how the app was installed,
device make and model, Android version, and free and total memory. It is kept in the app's
private storage, up to 50 recent reports are kept, and the error is also written to the
system log. The app sends no crash report itself. A report leaves your phone only if you tap
Copy, Save file, Email, WhatsApp or share on that screen. If your phone shares usage and
diagnostics, Android and Google Play may collect crash data separately; the app does not
control that. The screen's Reset button wipes all of the app's stored data after you confirm.

## Children

brwsr is a general web browser and is not directed at children. It can reach any site on the
web, including sites meant for adults. A System of Cells collects no personal information
from anyone, including children.

## Changes

If this policy changes, the date above changes and the new text is published at this URL.

## Contact

**A System of Cells**, brwsr@asystemofcells.com
