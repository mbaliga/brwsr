# Home screen widgets

Five widgets. All resize both ways, from one row (110 x 40 dp) up, follow light and dark, large text and a screen reader, and ask for no permission.

| Widget | Shows | Data | Press |
|---|---|---|---|
| Search | The search engine in use | Settings | Opens the wall with the address bar and keyboard. Buttons: Search, Pages, Blocking |
| Open pages | How many pages are open; after Show, their titles and sites | The addresses kept for the next start, titles from history | A title opens that page. Pages opens the wall |
| Your sites | How many sites you pinned or visited; after Show, their names | The landing wall's sites, pinned first. The ones brwsr starts out with are not counted | A name opens that site |
| Blocking | How many requests were blocked on the latest day, and what is refused: ads and trackers, cookies, pop-ups | Settings, sites allowed cookies, and one date with one number | Opens Settings at Blocking |
| Kept on phone | Pages in history, open pages, sites visited, sites allowed cookies, sites you changed | Counts of what the app stores | Clear… opens Settings at Data, which asks before it clears |

## Privacy

- Titles, names and addresses stay hidden until you press **Show** on that widget. Each placed widget has its own switch. Hide puts them away.
- Show and Hide need two rows. A widget shrunk to one row keeps its last choice: make it taller to change it.
- While hidden, the launcher is given only a count. When shown, a press carries a short fingerprint of the address, never the address.
- brwsr has no private pages, no bookmarks and no list of downloads, so no widget speaks of them.
- The blocked count is one date and one number. The next day replaces it, and Clear browsing data removes it. The date is shown above it, and always read aloud; a widget one line tall has room for the number only. It never says "today".
- Nothing is deleted from a widget.

## How it works

- `widget/Widgets.kt` says what each widget shows; `widget/WidgetState.kt` works it out with no Android in it, and is tested. Sizes and colours are `widget-kit`'s, from Shared-Libraries-asoc.
- No timer. A widget is redrawn when history, sites, site rules, the open pages or a setting it shows is stored (`BrwsrApp.redrawWidgets`), and not at all when none is placed.
- A press opens the app with a word from a fixed list (`WidgetAsk`). Anything else is ignored. A page or site that is no longer there opens the wall.
- Drawing a widget starts the app's process, so the filter lists are now read and refreshed when the browser opens, not when the process starts.

## Checked, and not

Pictures at every size come from Shared-Libraries-asoc's `widget-bench`, on an emulator with made-up pages. Still to see on a phone: [`DEVICE_CHECKS.md`](../DEVICE_CHECKS.md), item 13.
