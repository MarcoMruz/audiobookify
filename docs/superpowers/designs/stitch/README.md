# Stitch designs — source of truth

**This folder and the four Stitch projects below are the source of truth for the screens.** Plans and code follow them; a design change starts here (edit `screens.json`, regenerate, re-export), then the spec and the roadmap are updated to match.

- **Current** groups recreate what the code draws today, read from the SwiftUI files named per screen. If the code and a current screen disagree, the code wins and the screen is regenerated.
- **New** groups are the reading tracker, drawn with the same components as the current app. They are a proposal until Marco approves them; then they are binding for implementation.
- `screens.json` holds every prompt; `projects.json` maps each screen to its Stitch id. Exports `<group>/<id>-<name>.png|html` are local only (not committed); the pictures live in Stitch. Regenerate: delete the screen's entry in `projects.json`, then `python3 tools/generate.py B08` (reads the Stitch key from `~/.claude.json`).
- Stitch keeps the earlier version of a screen when it is edited. **Only the screen ids in these tables are current**; any other screen in a project is an old draft and can be deleted in Stitch.
- New screens are in English, like the current apps (all wording lives in `Wording.swift`). Slovak is the language of the books, not of the interface.
- `superseded-v2/` is the first Stitch pass (2026-12-02), made without the codebase. Do not build from it.

## Audiobookify iPhone — current (from code)

Stitch: https://stitch.withgoogle.com/projects/6946792323975891044

| Id | Screen | Mirrors | Stitch screen | File |
|---|---|---|---|---|
| A01 | Audiobooks — front page | ShelvesView.swift, MakingPanel, ShelfRow, MiniPlayer | `b8fe91a063b64d24adf856f2a96cd58c` | `ios-current/A01-audiobooks-front-page.png` |
| A02 | Shelf page | ShelfView.swift — BooksPage, ShelfHeader, BookTile | `310934aa7f694e0cb2b61cd95541454c` | `ios-current/A02-shelf-page.png` |
| A03 | Not finished tab | LibraryView.swift — List + BookRow | `9f57a59c5e0545f297c1f705521ac2d4` | `ios-current/A03-not-finished-tab.png` |
| A04 | Audiobook page | BookView.swift — CoverBackdrop, BookActions | `623b431501c3406790c6666ee4566c07` | `ios-current/A04-audiobook-page.png` |
| A05 | Full player | PlayerSheet.swift | `cd9b0980bd0d42ad873b111b31d26094` | `ios-current/A05-full-player.png` |
| A06 | Search | SearchView.swift, MainTabs search role | `21311ddb6d81409a8c4650855226674e` | `ios-current/A06-search.png` |
| A07 | Make the audiobook (confirm) | ConfirmView.swift — Form | `7a40acccb2684430bed1a207a0b48281` | `ios-current/A07-make-the-audiobook-confirm.png` |
| A08 | Choose a voice | VoiceSheet.swift | `6b86a8b63427464f9fad454ebc014754` | `ios-current/A08-choose-a-voice.png` |
| A09 | First run — getting the voice | SetupView.swift | `0e8666134c13436a9a67503a206239a2` | `ios-current/A09-first-run-getting-the-voice.png` |

## Reading tracker iPhone — new (to build)

Stitch: https://stitch.withgoogle.com/projects/7964971721412974736

This is a second app in the same family as Audiobookify and must look like it: same components (large titles, glass tab bar with a separate round search button, the tab bar's bottom-accessory mini bar, CoverBackdrop gradient on a book's page, rows of small round glass buttons with one larger round blue glass-prominent primary on the right, bordered-prominent full-width button for the main action of a list screen, inset grouped forms for entry, ShelfHeader colour gradient for a collection page, 140 pt cover shelves). Tabs: sun.max "Today", books.vertical "Books", number "Topics", chart.bar "Overview", plus the round glass search button. The streak colour is system orange #FF9500, used only for the streak. Passages are shown in New York serif (render with Newsreader).

| Id | Screen | Mirrors | Stitch screen | File |
|---|---|---|---|---|
| B01 | Today | new — ShelvesView + MakingPanel pattern | `7ce45fdc35304eb486a88125921275dc` | `ios-new/B01-today.png` |
| B02 | Streak | new — ShelfHeader + inset grouped list | `05a6314e1c3b47708ce2f8607e8529b6` | `ios-new/B02-streak.png` |
| B03 | Log reading | new — ConfirmView Form pattern | `104ee3bfabe94cb6a8f6e4b941e25c02` | `ios-new/B03-log-reading.png` |
| B04 | Reminder set-up | new — SetupView centred pattern | `860745a86c754cc1918b6997daefce82` | `ios-new/B04-reminder-set-up.png` |
| B05 | Lock screen and widgets | new — WidgetKit + notification | `1334db8edf8f4d61a67d9298462e5be4` | `ios-new/B05-lock-screen-and-widgets.png` |
| B06 | Books | new — ShelvesView pattern | `82de0ece23ee49ca90f9e3ed0395b24d` | `ios-new/B06-books.png` |
| B07 | A status shelf | new — BooksPage + ShelfHeader + BookTile | `19b0147f77d9454f83ac0ae8176fcaba` | `ios-new/B07-a-status-shelf.png` |
| B08 | Book page | new — BookView pattern | `113440bc8d5c45729b6549c8ed4bca23` | `ios-new/B08-book-page.png` |
| B09 | Add a book | new — sheet + Form | `b205e08bc8124cb2adef09a01a9766b8` | `ios-new/B09-add-a-book.png` |
| B10 | Photograph a page | new — PlayerSheet dark pattern | `9e97b8cc8e854e66b28c6578cd178204` | `ios-new/B10-photograph-a-page.png` |
| B11 | Choose the lines | new | `ff2b27db7fae42a3bfc759e573f627f8` | `ios-new/B11-choose-the-lines.png` |
| B12 | Correct and save | new — ConfirmView Form pattern | `7db2edc4b4b446d1b02a3109dea88055` | `ios-new/B12-correct-and-save.png` |
| B13 | Topic page | new — BooksPage + ShelfHeader | `5a2e8708a7654282b9babda792cf3d67` | `ios-new/B13-topic-page.png` |
| B14 | What I took from it | new — BookView + Form | `8d9bc49c5b244a7180234931b42e43cf` | `ios-new/B14-what-i-took-from-it.png` |
| B15 | Look back | new — SetupView centred pattern | `26f4d8407f744bd286b4bf5f538b8d7b` | `ios-new/B15-look-back.png` |
| B16 | Overview | new — inset grouped list | `e2ad2951ece84dee9433e88b92fe76f7` | `ios-new/B16-overview.png` |

## Audiobookify Mac — current (from code)

Stitch: https://stitch.withgoogle.com/projects/17470379180049780529

| Id | Screen | Mirrors | Stitch screen | File |
|---|---|---|---|---|
| C01 | Drop a book | ContentView.swift, LibrarySidebar.swift, DropZoneView.swift, NowPlayingBar.swift | `987896ecbec945b891f2242cef168c92` | `mac-current/C01-drop-a-book.png` |
| C02 | Book ready — choose and make | BookReadyView.swift | `43ab9e2767774331bb3ffee23389e0b3` | `mac-current/C02-book-ready-choose-and-make.png` |
| C03 | An audiobook | LibraryDetailView.swift, PlayerControls.swift, ListeningMarks.swift, NowPlayingBar.swift | `321561f28955420fb0419565db77c7b3` | `mac-current/C03-an-audiobook.png` |
| C04 | A chapter | ChapterDetailView.swift | `d8202af9a68a496eafd4551d311bb121` | `mac-current/C04-a-chapter.png` |
| C05 | Choose a voice | VoiceSheet.swift (Mac) | `65df2aadd8fe46d89c7b4cca59b55e44` | `mac-current/C05-choose-a-voice.png` |
| C06 | First run — getting the voice | SettingUpView.swift | `ca0ea00e39e24bc3b4f836a1b702ae4b` | `mac-current/C06-first-run-getting-the-voice.png` |

## Reading tracker Mac — new (to build)

Stitch: https://stitch.withgoogle.com/projects/4043126942136142307

A second Mac app in the same family as Audiobookify and built like it: NavigationSplitView with a source-list sidebar and a centred detail column, standard bordered buttons, and the floating regular-material capsule bar at the foot of the detail pane (here it carries the current book and a quick log instead of audio). The streak colour is system orange #FF9500, used only for the streak. Passages in New York serif (render with Newsreader).

| Id | Screen | Mirrors | Stitch screen | File |
|---|---|---|---|---|
| D01 | Library — a book | new — LibrarySidebar + LibraryDetailView pattern | `c864548a5f69441796932fd792f9a7c3` | `mac-new/D01-library-a-book.png` |
| D02 | What I took from it — writing | new | `6f717e6358ef4c68a38da5c75b085a30` | `mac-new/D02-what-i-took-from-it-writing.png` |
| D03 | Menu bar | new — MenuBarExtra | `fd13bb706ebd4c22b003cf3a73251108` | `mac-new/D03-menu-bar.png` |
| D04 | Today | new — detail column pattern | `a78942cf72084537a139440282257319` | `mac-new/D04-today.png` |
