# brwsr beyond Android

The same browser on Ubuntu Touch, Linux, Windows, macOS, iPhone and iPad: the wall of open pages, the page
with nothing on it but the orb, cookies refused until you allow a site, ads and trackers blocked.

| Platform | Engine | Code | Made by CI |
|---|---|---|---|
| Ubuntu Touch 24.04 | Qt WebEngine 5.15 | `qt/`, `click/` | `.click` for arm64, reviewed |
| Linux | Qt WebEngine 6 (or 5.15) | `qt/` | `.deb` for Ubuntu 26.04, installed and started |
| Windows | Qt WebEngine 6 | `qt/` | Installer, **unsigned** |
| macOS | Qt WebEngine 6 | `qt/` | Disk image, **unsigned** |
| iPhone, iPad (iOS 17 and later) | WebKit | `apple/` | Simulator build, **unsigned** |

```
platforms/
  core/     the logic: addresses, link safety, the blocker, site rules, history, the orb's and wall's feel. C++17, no libraries.
  shared/   page scripts the other engines need besides the Android app's own
  qt/       one Qt Quick shell for Ubuntu Touch, Linux, Windows and macOS
  click/    the Ubuntu Touch package
  apple/    the SwiftUI app for iPhone and iPad
fixtures/   the cases both the Kotlin and the C++ logic must pass
```

The page scripts (`page.js`, `zappr.js`, `reader.js`) and the built-in block list are the Android app's own files,
taken from `app/src/main/assets` at build time. There are no copies to keep in step.

## Using it

As on Android. With a mouse, drag the orb; pulling it up copies the address (on a phone it shares). Ctrl and the
wheel, or a pinch, changes how many pages fit on a row. On the wall, just start typing.

| | |
|---|---|
| Ctrl L | Address |
| Ctrl T, Ctrl W, Ctrl Shift T | New page, close it, bring it back |
| Alt ↑ | The wall, and back |
| Alt ← → | Back, forward |
| Ctrl R | Reload |
| Ctrl Tab | Next page |
| Ctrl F | Find on page |
| Ctrl Shift R, Ctrl Shift X | Read mode, zap |
| Ctrl + − 0 | Page size, or pages to a row |

On a Mac and an iPad, Ctrl is ⌘ where that is the custom.

## What each engine enforces, and what it can't

Enforced by the engine itself, below anything a page can reach:

| | Qt WebEngine | WebKit (iPhone, iPad) |
|---|---|---|
| Ads and trackers | Every request, with all nine lists | WebKit's own rule lists, with six of the nine |
| Cookies | Asked for each one: refused unless the page's site is allowed, and always for third parties | Refused for the whole app while the page in front isn't allowed, and kept off the requests of any page that isn't |
| Local storage, IndexedDB, service workers | Refused with the cookies; pages get a storage that is forgotten with the page | **Not refused.** Thrown away at start and when you leave the app, for sites you haven't allowed |
| Bad certificates | Refused, with no way on | Refused, with no way on |
| https first | On every page, before the request is made | On every page brwsr or a link opens |
| Camera, microphone, screen | Denied | Denied |
| Location | Denied | Denied: the app never asks the system for it, and a page is told no at once |
| GPC and DNT headers | On every request | On pages opened from the app; tapped links don't carry them |
| Our scripts | In a world the page can't see | In a world the page can't see |

And plainly:

- **Ubuntu Touch's engine is old.** Qt WebEngine 5.15 is Chromium 87 with later security fixes carried back by its
  maintainers. Some sites will say the browser is out of date, and some won't work. brwsr can't change that; a
  system with Qt 6 can.
- **On Linux the engine is the system's.** It is as new as your distribution keeps it. Settings shows its version.
  The Windows and Mac builds carry their own, which is only updated when brwsr is.
- **Video on Windows and Mac.** The engine Qt ships there can't play H.264 or AAC, which some sites use and nothing
  else. On Linux and Ubuntu Touch the system's engine can.
- **A click made by a script looks like a click.** Qt doesn't say whether a person made it. So brwsr asks before
  opening another program, on Qt, every time.
- **On iPhone, `/regex/` rules and the three name-only lists** (AdGuard DNS, StevenBlack, URLhaus) are left out:
  WebKit can't express the first, and compiles the second on the phone.
- **Hiding is not blocking.** Ads that come from the site itself are hidden by our scripts, which need JavaScript on.
- The desktop puck, "Desktop site", the colour and CSS editors, and the curved walls are Android only for now.

Downloads: nothing reaches your Downloads folder until you say yes. On Qt the engine must be answered at once, so
the file is accepted into brwsr's own folder and paused there, and removed if you say no.

## Building

Core: `cmake -S platforms/core -B build/core && cmake --build build/core && ctest --test-dir build/core`

Qt, any desktop: `cmake -S platforms/qt -B build/qt -DBRWSR_TESTS=ON && cmake --build build/qt`, then
`build/qt/test_app` drives the real app against a small local site (`qt/tests/site.py`).

Ubuntu Touch: `clickable build --config platforms/click/clickable.yaml --arch arm64`

iPhone and iPad: open `apple/brwsr.xcodeproj`. The tests need `python3 platforms/qt/tests/site.py 18080 18443` running.

Names and versions live in one place each: `qt/CMakeLists.txt`, `apple/Config.xcconfig`. The id is the Android
app's, `dev.aarso.brwsr`, until that is decided otherwise.
