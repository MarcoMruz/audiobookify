# Reading tracker — designs v2 (Mobbin-based)

> **Superseded for screens (2026-12-02):** the source of truth is now
> `docs/superpowers/designs/stitch/README.md` — four Stitch projects (iPhone current / new,
> Mac current / new) drawn from the SwiftUI code. This file keeps the Mobbin research and the
> reasoning behind each change; where it differs from the Stitch screens, Stitch wins.


Status: **proposal, 2026-12-02. Not approved.** Replaces the screen layout of
`2026-12-02-reading-tracker-mockups.html` (v1 sketch). The spec's rules are unchanged;
only the screens move. Assumes the spec's recommended answers to the three open decisions.

Stitch project: https://stitch.withgoogle.com/projects/12489923389010432852 (18 screens,
generated 2026-12-02). Exported screenshots and HTML: `docs/superpowers/designs/stitch/NN-*.png|html`.
These are the current designs; the v1 HTML sketch is superseded.

Known faults to fix in the next Stitch pass: a profile avatar appears top-right on several
screens (there are no accounts — remove it); 01 shows the title "Dnes" twice; 07's cover
art reads "Kniha Screen 07" and the nav bar says "Knihy" above a back button.

## What changed from v1, and why

| # | v1 problem | v2 change | Reference (Mobbin) |
|---|---|---|---|
| 1 | Today had two equal buttons ("Začať čítať", "Uložiť myšlienku") plus a look-back card: three asks on one screen | One primary button: **Čítať ďalej** on the current book. Saving a thought moves to a camera icon in the nav bar. Look-back sits below, quiet | [Blinkist book](https://mobbin.com/screens/6036fddd-f212-48b0-91c5-8b9f93495576), [Bloom streak](https://mobbin.com/screens/177c6522-6829-49a3-8ede-fddd53c7f2df) |
| 2 | The streak card took the top third of Today | Streak becomes a compact flame pill in the nav bar (number + spare days) and a week row; tapping it opens a **Streak** screen with the month calendar | [Me+ today](https://mobbin.com/screens/be193477-7417-4785-aa1b-3912902f4c8f), [Duolingo streak](https://mobbin.com/screens/b7578a37-b5f0-4921-a9c2-3b42bad94eb9) |
| 3 | "Prehľad" mixed streak, week and year | Split: **Streak** (run, spares, calendar, next marker) and **Prehľad** (year: books finished, hours, by form) | [Duolingo streak](https://mobbin.com/screens/b7578a37-b5f0-4921-a9c2-3b42bad94eb9), [Fable stats](https://mobbin.com/screens/f76cf0f3-138c-44d3-9f1f-c07cf9aa5d1c), [Deepstash habit](https://mobbin.com/screens/ff0d8d82-6b8a-469b-9db5-b05bc55a202e) |
| 4 | Logging reading had no screen | New **Zapísať čítanie** sheet: timer or "do strany ___" / "___ minút", one Save | [Fable track progress](https://mobbin.com/screens/39c6c8e1-2048-425b-af38-3ec8105a14dc) |
| 5 | Reminder set-up was a phone-frame caption, not a screen | New full screen with the one sentence ("Po **večeri** čítam 5 minút, okolo **20:00**") and one Continue; the system prompt follows it | [How We Feel](https://mobbin.com/screens/ed3aa779-3bca-4e78-91f9-2dfb1419d447), [Uxcel](https://mobbin.com/screens/4f92b924-44f1-4ae3-80f7-6ba30a68875b) |
| 6 | Books: four-way segmented control, cramped in Slovak ("Chcem čítať", "Odložené") | Scrollable status pills with counts, **Čítam** first; rows show forms as small icons, progress bar, "str. 142 / 310" | [Blinkist saved](https://mobbin.com/screens/7d3822a8-6e3c-4420-a3ae-d841377a8cb2), [Headway continue](https://mobbin.com/screens/1bb6ffd1-ea5b-4eb1-adc1-1fefe392da5c) |
| 7 | Book page listed everything with equal weight | Cover-tinted header (as Audiobookify's `Look.swift`), one **Pokračovať** button, then a card per form (where it is, open), then passages and summary | [Apple Books](https://mobbin.com/screens/1bb6ffd1-ea5b-4eb1-adc1-1fefe392da5c), [Deepstash](https://mobbin.com/screens/1abf10a4-c6d8-4434-969a-cef584cb4c6a) |
| 8 | Adding a book had no screen | New **Pridať knihu**: scanner fills the top, "Hľadať názov" and "Zadať ručne" below as equals | [Headway scan](https://mobbin.com/flows/ffb04a17-c5ec-41a7-a7fa-5b96315d3142) |
| 9 | Capture was one screen showing all four steps | Three screens: **camera** (page frame) → **choose lines** (drag highlight) → **correct & save** (text, page, book, topics, photo thumbnail) | [Speechify scan](https://mobbin.com/flows/90ce235a-e941-450a-98b3-37536fbb7ad6), [Headway highlight](https://mobbin.com/flows/137a6de0-b4ba-44a5-9ffc-bdf586b248a8) |
| 10 | Look-back was a card only | Own screen: question first, "Ukázať pasáže" reveals 3–5, "Ešte ukazovať / Stačilo" per passage | [Speak review](https://mobbin.com/screens/c1ddc996-0772-42ff-9e9d-66644ffa74d8) |
| 11 | Mac: three windows, generic | Kept three; library follows the Mail/Notes three-column pattern with a search field over books and passages | [Evernote](https://mobbin.com/screens/77b58346-67f9-4f5d-bd8c-4e2c837841ce), [Obvious](https://mobbin.com/screens/de872062-f844-4074-a46e-9dbee6506a4a) |

Rejected from the references: leagues, friends feeds, confetti, flame mascots, star
ratings, "summaries" of others' books (all out of scope in the spec).

## Usability gate (Krug, 5 rules)

| Rule | Verdict |
|---|---|
| Self-evident | Pass — each screen's title says what it is; Today's single button says what happens |
| Satisficing | Pass — the primary action is the largest thing on every screen |
| Clarity of copy | Pass — no jargon; Slovak labels checked for length (pills scroll, no truncation) |
| Progressive disclosure | Pass — streak details, passages and year stats sit one tap deeper |
| Scannable hierarchy | Pass — cover, title, progress; then everything else |

## Screen list (final, 18)

Tabs on iPhone: **Dnes · Knihy · Témy · Prehľad**. `v1` = existed in the sketch, `new` = added.

| # | Screen | Device | v1/new | Stage |
|---|---|---|---|---|
| 01 | Dnes (Today) | iPhone | v1 | 2 |
| 02 | Séria (Streak detail) | iPhone | new | 2 |
| 03 | Zapísať čítanie (log sheet) | iPhone | new | 2 |
| 04 | Pripomienka (reminder set-up) | iPhone | v1 | 2 |
| 05 | Lock screen: notification + widget | iPhone | v1 | 2 |
| 06 | Knihy (Books) | iPhone | v1 | 1 |
| 07 | Kniha (Book page) | iPhone | v1 | 1 |
| 08 | Pridať knihu (Add a book) | iPhone | new | 1 |
| 09 | Odfotiť stranu (camera) | iPhone | v1 (split) | 3 |
| 10 | Vybrať riadky (choose lines) | iPhone | v1 (split) | 3 |
| 11 | Opraviť a uložiť (correct & save) | iPhone | v1 (split) | 3 |
| 12 | Téma (Topic page) | iPhone | v1 | 4 |
| 13 | Čo som si odniesol (Book summary) | iPhone | v1 | 5 |
| 14 | Spomienka dňa (Look-back) | iPhone | new | 5 |
| 15 | Prehľad (Year) | iPhone | v1 (split) | 2 |
| 16 | Knižnica (three columns) | Mac | v1 | 1 |
| 17 | Písanie zhrnutia (writing) | Mac | v1 | 5 |
| 18 | Lišta (menu-bar popover) | Mac | v1 | 2 |

## Stitch

### Design system

- Light mode first (dark variant after approval). Roundness 12. Inter for UI; Newsreader
  (serif) only for passages and book titles on the summary.
- Seed `#1D5F8A` (ink blue). Streak amber `#C97A00`. A book's screens tint from its cover.
- designMd: "Native iOS 26 / macOS look: SF-like sans, system list rows, large titles,
  grouped inset cards, SF Symbols-style line icons, bottom tab bar with four tabs.
  Slovak UI copy; labels run long, never truncate. No mascots, confetti, leagues,
  ratings or social. One primary action per screen. A streak never shows a bare zero:
  always show longest run and total days beside it."

### Prompt prefix (every screen)

> iPhone app screen, iOS 26 native style, light mode. A personal reading tracker called
> "Čitateľský denník". All UI text in Slovak. One primary action. No jargon, no mascots.
> Example books: "Tiché návyky" (Jana Kováčová, 310 pages, cover deep green),
> "Mapa a krajina" (cover rust red), "Hlboká práca" (cover navy).

Mac prompts use: "macOS 26 native window, three-column NavigationSplitView, light mode" instead.

### Per-screen prompts

01 **Dnes** — Large title "Dnes". Top-right: amber flame pill "12" and a camera icon button. Week row Po–Ne as circles: Po–Ut filled amber, St dashed (spare day used), Št today outlined. Under it small grey "najdlhšie 31 · spolu 148 dní". Hero card tinted from the deep-green cover: cover, "Tiché návyky", "strana 142 z 310 · ešte asi 4 h", progress bar, full-width primary button "Čítať ďalej". Below, a quiet card "Spomienka dňa — Čo si pamätáš z knihy Mapa a krajina?" with chevron. Tab bar Dnes (selected), Knihy, Témy, Prehľad.

02 **Séria** — Nav title "Séria", back. Big "12 dní po sebe" with amber flame. Two stat tiles: "Najdlhšia 31", "Spolu 148". Row "Náhradné dni: 1 z 2" with two small shield icons, one empty, caption "Ďalší získaš o 3 dni". Month calendar "december 2026" with read days as a continuous amber band, spare day dashed. Progress bar to next marker "Ďalší míľnik: 14 dní". Footer link "Opraviť minulý deň". Switch row "Sledovať sériu" on.

03 **Zapísať čítanie** — Bottom sheet over Today. Title "Zapísať čítanie", book chip "Tiché návyky". Segmented "Stopky | Zapísať". Zapísať selected: two fields "Do strany [ 156 ]" and "alebo [ 20 ] minút", date "Dnes" with chevron. Primary button "Uložiť".

04 **Pripomienka** — Full screen, close X top-left, "Preskočiť" top-right. Headline "Kedy si nájdeš 5 minút?". One editable sentence in large type: "Po [večeri] čítam 5 minút, okolo [20:00]." with the bracketed words as tappable tokens. Small caption "Najviac dve správy denne. Keď máš deň splnený, nepríde nič." Primary button "Pokračovať" at bottom.

05 **Zamknutá obrazovka** — iOS lock screen, time 20:00. Notification "Čitateľský denník — Po večeri, 5 minút. Tiché návyky čakajú na strane 142." Below, a small rectangular lock-screen widget "🔥 12 · dnes ešte nie" and a home-screen medium widget preview with the cover and "12 dní po sebe".

06 **Knihy** — Large title "Knihy", search and "+" in nav. Horizontal pills: "Čítam 3" (selected), "Chcem čítať 14", "Prečítané 41", "Odložené 2". List rows: cover thumbnail, title, author, small form icons (headphones, book, paper), thin progress bar, "str. 142 / 310". One row marked "Audiokniha z Audiobookify" with headphones icon. Tab bar with Knihy selected.

07 **Kniha** — Header tinted deep green from the cover, large cover, title "Tiché návyky", author, status menu button "Čítam ▾". Progress "46 % · strana 142 z 310 · ešte asi 4 h" and primary "Pokračovať". Section "Kde ju mám": card rows "Audiokniha · v Audiobookify — Prehrať", "Papier · polica v pracovni", "E-kniha · odkaz — Otvoriť", and "+ Pridať podobu". Section "Pasáže 7" with two serif passage previews and page numbers. Section "Témy" chips "Návyky", "Psychológia".

08 **Pridať knihu** — Sheet. Top half live camera with a barcode frame and caption "Namier na čiarový kód na zadnej strane". Below two equal rows: "Hľadať podľa názvu" (search icon) and "Zadať ručne s fotkou obálky" (pencil icon). Close X.

09 **Odfotiť stranu** — Full-screen camera, dark. Book chip at top "Tiché návyky". Page-shaped frame with corner guides. Caption "Odfoť celú stranu". Shutter button center, "Napísať ručne" text button left.

10 **Vybrať riadky** — Photo of a book page (serif text) with recognised lines; three lines highlighted in soft yellow as if dragged with a finger. Hint at top "Potiahni prstom cez riadky, ktoré chceš". Bottom bar "3 riadky" and primary "Ďalej".

11 **Opraviť a uložiť** — Nav "Nová pasáž", "Uložiť" top-right as primary. Small photo thumbnail. Editable serif text field with the passage. Rows "Strana 142" (found on the page), "Kniha: Tiché návyky", "Moja poznámka" (empty placeholder), "Témy" chips "Návyky" + "Pridať".

12 **Téma** — Nav title "Návyky", "3 knihy · 18 pasáží". Horizontal row of three book covers. List of serif passages, each with book title and page in small grey. Tab bar with Témy selected.

13 **Čo som si odniesol** — Title "Mapa a krajina" with small cover. Section "V troch vetách" with three serif sentences written by the reader. Section "Čo sa u mňa zmenilo" one paragraph. Section "Pasáže 12" in page order. Secondary button "Exportovať do Markdownu".

14 **Spomienka dňa** — Card centered: small cover, "Čo si pamätáš z knihy Mapa a krajina?", a text field "Napíš, čo ti napadne…", primary "Ukázať pasáže". Below, collapsed state hint "3 pasáže". No counters, no score.

15 **Prehľad** — Large title "Prehľad", segmented "Týždeň | Rok", Rok selected. Big number "17 kníh v roku 2026". Bar chart by month. Split row "Papier 9 · E-kniha 3 · Audiokniha 5". Tile "212 hodín". Tile "Najdlhšia séria 31 dní". Tab bar with Prehľad selected.

16 **Mac — Knižnica** — Three columns. Sidebar: "Dnes", "Čítam 3", "Chcem čítať 14", "Prečítané 41", "Odložené 2", then "Témy": Návyky, Psychológia, Biznis. Middle: book list with covers and progress. Right: book detail like screen 07, with button "Vyrobiť audioknihu" on the e-book form. Toolbar search field "Hľadať v knihách a pasážach".

17 **Mac — Písanie zhrnutia** — Two panes in the detail: left an editor "V troch vetách" and "Čo sa u mňa zmenilo"; right a list of serif passages with drag handles, one being dragged into the editor. Toolbar button "Pridať z fotky".

18 **Mac — Lišta** — macOS menu bar with an amber flame "12" item; popover below it: "12 dní po sebe · dnes ešte nie", current book "Tiché návyky · str. 142", inline field "Prečítal som do strany [ ]" or "[ ] minút", primary "Zapísať".
