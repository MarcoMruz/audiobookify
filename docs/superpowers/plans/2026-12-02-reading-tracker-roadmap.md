# Reading tracker: stages, pull requests and releases

Status: **proposal, 2026-12-02. Nothing is implemented.**
Spec: `docs/superpowers/specs/2026-12-02-reading-tracker-design.md`.
Screens: https://claude.ai/artifact/5hfH7d2jhTVrdmYsFV3dkq

This is the map, not the task list. Each stage gets its own step-by-step plan
(`docs/superpowers/plans/…`) when it starts, as the iPhone milestones did, and ends
with its own results note.

## Assumed until Marco says otherwise

The three open decisions of the spec are taken at their recommended answer. Stage 0's
first three pull requests do not depend on them; everything after 0.4 does.

1. Two new apps beside Audiobookify (iPhone and Mac), same repository and workspace.
2. Summaries come from my own passages, not from the book.
3. Nothing leaves the device, except looking a book up when adding it.

## How the work is cut

- **One pull request = one thing a reviewer can hold in the head.** Aim for under about
  400 changed lines, not counting recorded fixtures and the generated Xcode project.
- **Logic and screens never share a pull request.** Logic goes first, into a new
  `ReadingKit` library, with tests and no screens. Screens follow and contain no rules.
- **`ReadingKit` is a second library in `kit/Package.swift`**, depending on Foundation
  only. It does not link the voice or the audio code, so its tests build in seconds and
  the Audiobookify apps are untouched by it. The apps join it to the audiobook library
  through a small adapter.
- **Every pull request leaves `main` shippable.** The new apps are separate targets, so
  unfinished stages can merge without touching Audiobookify. No switches needed.
- **Each stage is a release** and is useful alone. Tag `reader-0.N`; installed the way
  Audiobookify is today.
- Repo rules hold: test first, behaviour-named tests, no jargon in what the reader sees,
  `xcodegen generate` after a `project.yml` edit, numbers in docs only from a run.

## What cannot be checked from a cloud session

**There is no Swift toolchain in the cloud environment these sessions run in** (checked
2026-12-02: no `swift`, `xcodebuild` or `xcodegen`). Swift written there is unbuilt and
untested until it runs on the Mac. So either the work is done in a session on the Mac,
or every pull request written in the cloud is marked "not built" and is not merged
until `swift test` and the app tests pass on the Mac. Device-only checks — photographed
pages, notifications, the widget, iCloud between two devices — need Marco's hands in
any case and are listed per stage.

---

## Stage 0 — Ground (no release)

| PR | Contains | Checked by |
|---|---|---|
| 0.1 | `ReadingKit` target. `Book`, `Form`, `Status` and the book's record as JSON, with field-by-field merge between devices (later change wins), modelled on `ListeningRecord` | kit tests: merge is the same in either order; an old record without a new field still reads |
| 0.2 | The store: one folder per book, written whole or not at all, names composed as the library's are; finds the iCloud folder or falls back to local | kit tests on a temporary folder |
| 0.3 | **Measurement:** 50 ISBNs of Slovak and Czech books against Open Library and Google Books. A script and a results note; decides which catalogue is asked first | results note with the counts |
| 0.4 | Two empty apps in the workspace (`ios/Reader`, `mac/Reader`), four empty tabs / three empty columns, entitlements for the shared iCloud folder, the no-jargon test, commands added to `CLAUDE.md` | both apps build and launch; **on device:** each sees the Audiobookify library folder |

Risk settled here: whether a second app of the same team can read Audiobookify's iCloud
folder and listening marks. If it cannot, decision 1 is reopened before any screen exists.

## Stage 1 — Books and where they are → `reader-0.1`

| PR | Contains | Checked by |
|---|---|---|
| 1.1 | Kit: status rules; one progress line (furthest form wins); "finished?" offered at 90% | kit tests |
| 1.2 | Kit: every audiobook in the library is a book (by manifest id); its listening place becomes progress; adding a paper copy joins, never duplicates | kit tests with library fixtures |
| 1.3 | Kit: catalogue lookup — ISBN check digit, the request, reading the answer; answers recorded as fixtures; plain-language errors | kit tests, offline |
| 1.4 | iPhone: Books tab with the four statuses | app tests + snapshot |
| 1.5 | iPhone: the book's page; forms; "Open" for links and files; "Play" hands over to Audiobookify | app tests; **on device:** links open |
| 1.6 | iPhone: add a book — barcode, search, by hand with a cover photo | **on device:** scan five books |
| 1.7 | Mac: the three-column window, same rules | app tests |
| 1.8 | Results note; tag | — |

## Stage 2 — Reading days → `reader-0.2`

| PR | Contains | Checked by |
|---|---|---|
| 2.1 | Kit: a session; the day that ends at 03:00; a day counts from 5 minutes or a logged page | kit tests incl. midnight and clock-change days |
| 2.2 | Kit: the run — spare days used and earned back, repair within 48 hours, markers at 7/14/30/66/100/365, longest and total | kit tests; the largest test file of the project |
| 2.3 | Kit: the reminder plan as pure data — given the state, which messages on which of the next seven days; never more than two a day; none once the day is done; one after a break, then silence | kit tests |
| 2.4 | Kit: listening in the player becomes sessions | kit tests |
| 2.5 | iPhone: Today — the run, the week, the current book, timer, quick log, correcting a past day | app tests + snapshot |
| 2.6 | iPhone: asking for notifications after the first session; the one-sentence set-up; scheduling the plan | **on device:** both messages arrive, neither after reading |
| 2.7 | iPhone: the widget | **on device** |
| 2.8 | Kit + both apps: week and year, pace, expected finish; Overview screens | kit tests; snapshots |
| 2.9 | Mac: Today, the menu-bar item with "I read"; reminders on one device only | **two devices** |
| 2.10 | Results note; tag | — |

## Stage 3 — Saving a thought → `reader-0.3`

| PR | Contains | Checked by |
|---|---|---|
| 3.0 | **Measurement, before anything else:** 20 photographed pages (10 Slovak, 10 English) recognised on an iPhone; words correct, with and without the repair. Under an agreed bar, the stage stops and decision 3 is reopened | results note |
| 3.1 | Kit: the passage (text, page, note, photo, how it was made) and its place in the book's folder | kit tests |
| 3.2 | Kit: the Slovak repair, ported from `ocr.repair_slovak`, Python recording the fixtures as for the reading code | parity tests |
| 3.3 | Kit: choosing lines — finger points to lines to text; words hyphenated across lines rejoined; page number found on the page | kit tests on recorded recognitions |
| 3.4 | iPhone: photograph → choose → correct → save | **on device** |
| 3.5 | iPhone: typed and dictated passages; my note; the book's passages in page order | app tests |
| 3.6 | Mac: passages column; add from a photo taken with the iPhone or from a file | **on device** |
| 3.7 | Results note; tag | — |

## Stage 4 — Topics → `reader-0.4`

| PR | Contains | Checked by |
|---|---|---|
| 4.1 | Kit: topics on books and passages; rename and merge that survive two devices; suggestions from a book's catalogue subjects | kit tests |
| 4.2 | Kit: search across books and passages | kit tests incl. Slovak without diacritics |
| 4.3 | iPhone: topic chips, a topic's page, the Topics tab | app tests + snapshot |
| 4.4 | Mac: topics in the sidebar; several passages to a topic at once; the search field | app tests |
| 4.5 | Results note; tag | — |

## Stage 5 — What I took from it → `reader-0.5`

| PR | Contains | Checked by |
|---|---|---|
| 5.1 | Kit: the book's summary (three sentences, what changed, notes) | kit tests |
| 5.2 | Kit: Markdown export, a stable id per passage, exporting twice changes nothing | golden-file tests |
| 5.3 | Kit: the daily look-back — which book today, which passages, when each returns | kit tests |
| 5.4 | iPhone: the summary page; the look-back card; export | app tests |
| 5.5 | Mac: the writing window — summary left, passages right, drag across | app tests |
| 5.6 | Results note; tag | — |

## Stage 6 — Later, each with its own short spec

Drafting the three sentences from my passages · the year in review · importing a
Goodreads file. None is planned in detail until Stage 5 has been lived with.

## Order and what waits on what

```
0.1 → 0.2 → 0.4 ─┬─ Stage 1 ── Stage 2 ──────────────┐
0.3 ─────────────┘        └─── Stage 3 ── Stage 4 ── Stage 5
```

Stage 3 needs only Stage 1, so capturing can be built before the streak if that is
wanted first. Stage 4 needs passages (3). Stage 5 needs both.

## Size, roughly

41 pull requests: 18 logic, 16 screens, 7 measurements and results notes. Not estimated in
days; the first stage will show the pace.
