# Handover: reading tracker — requirements and designs, before any code

Written 2026-12-02 by a cloud session, for a Claude Code session on Marco's Mac that
has Mobbin, Stitch and more context. Read this first, then the three files it points to.

## Where things stand

**Nothing is implemented. Nothing is approved.** There is a proposal in three parts,
all on branch `claude/elegant-euler-9krrd5` (pushed, no pull request, not merged):

| What | File |
|---|---|
| Spec: research, design, features, open decisions, sources | `docs/superpowers/specs/2026-12-02-reading-tracker-design.md` |
| Screens: 8 iPhone, 3 Mac, as one HTML page (open in a browser) | `docs/superpowers/designs/2026-12-02-reading-tracker-mockups.html` |
| Stages, pull requests, releases | `docs/superpowers/plans/2026-12-02-reading-tracker-roadmap.md` |

The same screens are published at https://claude.ai/artifact/5hfH7d2jhTVrdmYsFV3dkq
(private to Marco). The HTML file in the repository is the copy to edit.

## Your job in the next session

Marco wants to **rework the requirements and the designs before implementation
starts.** So:

1. Work through the requirements with him. He has not answered the open decisions
   below and has only seen the first proposal. Expect the spec to change.
2. Redo the screens with real references (Mobbin) and proper design tooling (Stitch).
   The current mock-ups are a first sketch made without either.
3. Update the spec, the designs and the roadmap so the three agree.
4. **Do not write app code** until Marco approves the spec and the designs. The roadmap
   then gets a step-by-step plan for Stage 0, in the format of the existing plans in
   `docs/superpowers/plans/`.

## What Marco asked for, in his words (Slovak, translated)

An app for tracking books:

- links to where they are stored
- links to audiobooks
- extend the audiobooks with ordinary books, and build tracking into it
- what I learned — research / TL;DR
- what belongs under which topic
- reminders to keep my reading streak, as Duolingo has
- so that I stay with reading and continue
- I photograph a page with an interesting thought and it is saved through an
  image-to-text model

Later, in order: he asked for designs for a **macOS app too, in the same repository**
(done, three windows); then for the implementation to be cut into **stages and small
units, easy to review and release** (the roadmap); then for this handover.

## Decided

- A Mac app is in scope, same repository. (Marco, 2026-12-02)
- Research first, then spec with sources, then designs and feature list, then
  implementation only after approval. (Marco's stated order)
- Work in small reviewable units with a release per stage. (Marco)

## Not decided — ask, do not assume

The spec and roadmap were written on the recommended answer to each. None is confirmed.

1. **Part of Audiobookify, or new apps beside it?** Audiobookify is built for one
   non-technical reader: four choices, no settings window, no jargon (`CLAUDE.md`).
   This feature set is for Marco himself and adds many controls. Recommended: two new
   apps (iPhone, Mac) in the same workspace, sharing the audiobook library. Everything
   in the roadmap after pull request 0.3 depends on this.
2. **"Rešerš / TL;DR" — about his own notes, or about the book?** The spec assumes a
   summary built from his saved passages. A briefing about a book before reading it is a
   different feature and needs the network.
3. **May anything leave the device?** The spec assumes not, apart from looking a book
   up when adding it. A cloud vision model would read Slovak pages better than Apple's
   recogniser; his original wording was "image to text model", which may mean he
   expects one. Worth asking directly.

Smaller choices made without asking, to confirm in passing: the working name ("reader",
"Čitateľský denník"); a day counts from 5 minutes; the day ends at 03:00; two spare
days; reminders at most twice a day and on one device only; Mac screens built inside
each stage straight after the iPhone's.

## What to distrust

- **The sources are mostly unverified.** The cloud session's network blocked nearly
  every source site. Facts marked [S] in the spec were read from search-result extracts,
  not the pages. Only a few Apple developer pages and two GitHub pages were opened ([V]).
  If you can reach the web, re-check what a decision rests on — above all the Duolingo
  figures, Apple Books' defaults, and whether Apple's text recognition now knows Slovak.
  On a Mac, ask the system directly (`supportedRecognitionLanguages`) rather than read
  about it.
- **Nothing was measured.** Two measurements gate work and are in the roadmap: Slovak
  and Czech ISBN coverage of the book catalogues (before the barcode path), and
  recognition accuracy on 20 photographed pages (before the capture screen).
- **No Swift was built.** The cloud environment has no `swift`, `xcodebuild` or
  `xcodegen`. The architecture in the roadmap (a `ReadingKit` library beside
  `AudiobookifyKit`; a second app reading Audiobookify's iCloud folder and key-value
  store) is reasoning from the code, untested. Stage 0 exists to test it.
- **The mock-ups were never looked at rendered.** Layout faults are possible. The books
  and passages in them are invented examples.

## Using Mobbin and Stitch

The cloud session had neither, so no tool names or commands are given here; use what
your session lists.

**References worth pulling from Mobbin, per screen:**

| Screen | Look at | For |
|---|---|---|
| Today | Duolingo, Apple Fitness, Streaks, Headway | how a streak, the week and one next action share a screen |
| Spare days, repair, a broken run | Duolingo (streak freeze, repair), Snapchat | wording and tone when a day is missed |
| Reminder set-up, permission | Duolingo, Headspace, Finch | asking for notifications after value, not before |
| Books list, statuses | StoryGraph, Fable, Goodreads, Apple Books, Letterboxd | status tabs versus shelves; showing several forms of one book |
| Book page | Apple Books, Audible, Kindle, Spotify audiobooks | progress, formats, "continue" |
| Add a book | StoryGraph, Bookly, Vivino (scan) | barcode, search and manual entry as equals |
| Saving a thought | Readwise, Basmo, Apple Notes scan, Google Lens, Day One | photograph → select lines → correct → save |
| Summary, look-back | Readwise daily review, Day One, Notion | recall first, then the passages |
| Topics | Readwise tags, Bear, Raindrop, Obsidian | flat many-to-many topics, a topic's page |
| Overview | Apple Books Year in Review, Kindle Reading Insights, Strava, Spotify Wrapped | week and year |
| Mac windows | Apple Notes, Mail, Bear, Things, Books for Mac | three columns; a writing view with a side panel; a menu-bar item |

**For Stitch:** generate per screen from the spec's Design section, not from the
mock-ups' looks. Carry these constraints into every prompt:

- iPhone, iOS 26 and later; Mac, native three-column window. System components first.
- A book's screens take their colour from its cover (`ios/Audiobookify/Sources/Look.swift`);
  the existing iPhone app is the visual neighbour to match
  (`ios/Audiobookify/Sources/Views/`).
- Slovak first, English second. Slovak words run long; design for them.
- No jargon in anything shown: no file paths, model names, language codes.
- One primary action per screen. A streak that never shows a bare zero.

Keep what comes out of Stitch in `docs/superpowers/designs/`, beside the HTML sketch,
and say in the spec which file is current.

## The design in one paragraph

A book is the work and has one or more forms — an audiobook made in Audiobookify, an
audiobook elsewhere, an e-book, paper — each saying where it is. One progress line and
one status per book. Reading and listening are logged as sessions; a day counts from
five minutes; the run has spare days and can be repaired. Reminders are local, few and
quiet. A page is photographed, lines chosen, text corrected and saved as a passage with
its photo. Each book has a page of what was taken from it; a daily card asks for recall
before showing passages. Topics are a flat list across books and passages. Everything
is files in iCloud, one folder per book, exportable as Markdown.

## What the repository already gives

- The audiobook library, one folder per book with a manifest and a stable id
  (`kit/Sources/AudiobookifyKit/Library/`).
- Listening marks merged field by field between devices
  (`kit/Sources/AudiobookifyKit/Listening/ListeningRecord.swift`) — the pattern proposed
  for the reading records.
- The Slovak repair for text recognised as Czech (`cli/audiobookify/ocr.py`,
  `repair_slovak`), to be ported.
- Genre shelves, favourites, finished marks and resume places in the iPhone app.
- Working rules: `AGENTS.md` (test first, behaviour-named tests) and `CLAUDE.md` (facts
  that cost debugging time; numbers in docs only from a run).

## A first message for the new session

> Read `docs/superpowers/2026-12-02-reading-tracker-handover.md` and the three files it
> lists, on branch `claude/elegant-euler-9krrd5`. Do not implement anything. First ask
> me the three open decisions, one at a time. Then, screen by screen, pull references
> from Mobbin, propose changes to the requirements, and produce new designs in Stitch.
> Keep the spec, the designs and the roadmap in agreement as we go.
