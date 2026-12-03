# Reading tracker: every book in one place, a streak, and what I took from it

Status: **proposal, 2026-12-02. Not approved. Nothing is implemented.**
Asked for by Marco. **Screens (source of truth): `docs/superpowers/designs/stitch/README.md`** — Stitch projects for the current iPhone and Mac apps (from code) and the new screens in the same style. Research and reasoning per screen: `docs/superpowers/designs/2026-12-02-reading-tracker-design-v2.md`.
(also https://claude.ai/artifact/5hfH7d2jhTVrdmYsFV3dkq). Handover: `docs/superpowers/2026-12-02-reading-tracker-handover.md`.

## How far to trust this document

Three research passes were run on 2026-12-02. This session's network blocked almost
every source site, so **most facts below were read from search-result extracts of the
cited page, not from the page itself.** Each fact carries a mark:

- **[V]** the page was opened and read
- **[S]** search extract of the cited URL only — a lead, not yet verified
- **[I]** inference or a design decision of this spec
- **[R]** already recorded in this repository

Nothing was measured here. Per the project rule, no number in this document may be
copied into `CLAUDE.md` until it comes from a run of our own. To verify the [S] items
first-hand, the hosts in "Sources" must be allowed in the environment's network settings.

## What was asked

1. Track books, and where each one is kept (links).
2. Links to the audiobooks.
3. Extend the audiobook library with ordinary books, and track them together.
4. What I learned from a book: research / TL;DR.
5. What belongs under which topic.
6. Reminders that keep a reading streak alive, as Duolingo does.
7. Stay with reading and keep going.
8. Photograph a page with an interesting thought; the app saves it as text.

## What the market does

| Finding | Mark | Source |
|---|---|---|
| Every tracker has the same core: statuses (want / reading / finished), progress in pages or %, a yearly goal, basic statistics, notes | [S][I] | 20, 22, 24 |
| Goodreads has no "gave up" shelf, and added half stars only in 2026; both were complaints for years | [S] | 7, 8, 9 |
| StoryGraph has a built-in "did not finish" with pages read, and goals in books, pages or hours | [S] | 20, 21 |
| Kindle counts only Amazon's books in its statistics; Storytel leaves out uploaded books. Lock-in is the recurring complaint | [S][I] | 1, 2, 19 |
| One position across the text and the audio of the same book exists only inside one shop: Amazon "Read & Listen", Spotify "Page Match" | [S] | 3, 18 |
| A session timer that yields pace and time-to-finish: Bookly, Bookmory, Kobo | [S] | 13, 25, 27 |
| Kobo counts a book finished at 90% or when marked by hand | [S] | 14 |
| Apple Books: daily goal defaults to 5 minutes, yearly goal to 3 books; e-books and audiobooks both count; goals can be switched off | [S] | 11, 44, 45 |
| Fable reports average streaks of 29 days (its own figure) | [S] | 29 |
| Users of Hardcover asked for streaks, and in the same thread asked for a way to turn them off because they cause stress | [S] | 30 |
| Readwise captures paper-book quotes from a photo: select the passage with a finger, or let it find marker-highlighted text | [S] | 60, 28 |
| Basmo and Bookmory offer scan-a-page quotes; Bookmory charges for it | [S] | 62, 63 |
| No independent retention data was found for any reading app; all figures are the vendors' own | — | — |

**Reading of this [I]:** the basic tracker is solved and crowded. What nobody offers
outside a shop is the thing asked for here: *one book, whichever form it is in, counted
together* — paper, e-book, an audiobook we made ourselves — with the listener's own
notes on top. That is the differentiator, and Audiobookify already owns half of it:
the audiobook library, the place in each book, and marks shared between devices [R].

## What keeps a habit going

| Finding | Mark | Source |
|---|---|---|
| Duolingo: letting the streak continue without meeting the full daily goal raised day-14 retention by 3.3% | [S] | 32 |
| Duolingo: a learner who reaches 7 days is 2.4× more likely to come back the next day | [S] | 33 |
| Duolingo: two "streak freezes" can be held; a home-screen widget goes with much better retention (observational) | [S] | 34, 36 |
| Duolingo: the late-evening "save your streak" notification was the first large retention win | [S] | 39 |
| Habits take a median of 66 days to form (range 18–254); **missing one day did not materially hurt** | [S] | 48 |
| "After I ___, I will ___" plans have a medium-to-large effect on reaching a goal (94 tests, d = .65) | [S] | 50 |
| A *broken* streak lowers the chance of continuing, more so when it is one's own fault, less so when it can be repaired; win-back nudges after a break mostly fail | [S] | 51, 52 |
| Goals with a few "skip" days in reserve are kept longer than strict ones | [S] | 54, 55 |
| iOS keeps at most 64 pending local notifications per app | [S] | 57 |
| "Time Sensitive" is for things needing attention within the hour, never for nudges | [S] | 58 |
| The "23.5 hours after the last session" timing often attributed to Duolingo could not be traced to Duolingo | unverified | — |

**Reading of this [I]:** a streak works, and a streak that punishes does harm. The
evidence points the same way from both sides: a tiny daily threshold, spare days in
reserve, a way to repair, and silence rather than nagging after a break.

## Photographing a page

| Finding | Mark | Source |
|---|---|---|
| Apple's text recognition has **no Slovak** as of iOS 27; Czech is supported (accurate mode) | [V] third-party table | 64, 65 |
| The Mac app already reads Slovak scans as Czech and repairs `l' t' d'` → `ľ ť ď`: 88.3% → 94.2% of words, on a synthetic fixture | [R] | CLAUDE.md, `ocr.py` |
| Apple publishes no fixed language list; the device must be asked (`supportedRecognitionLanguages`) | [V] | 68, 69 |
| `RecognizeDocumentsRequest` (iOS 26+) returns paragraphs and lines, which suits a book page. The iPhone app already requires iOS 26 | [V][R] | 69, 70 |
| One developer reports recognition accuracy falling sharply on iOS 27 devices; unanswered by Apple | [V] single report | 71 |
| iOS 27's on-device language model accepts images | [V] | 72 |
| Google's on-device recogniser lists Slovak; Tesseract for iOS has had no release since 2021 | [S] | 73, 74 |

**Reading of this [I]:** recognise on the device with Apple's Vision, treating Slovak
as Czech and porting the existing repair pass to the kit. Measure on real photographed
Slovak pages on a real iPhone *before* building the screen — the regression report and
our own "Vision has no Slovak" history both say not to assume. Always keep the photo
beside the text, so a bad reading is never a lost thought.

## Remembering, summaries, topics

| Finding | Mark | Source |
|---|---|---|
| Recalling from memory beats re-reading after a week (61% vs 40% retained) | [S] | 75, 76 |
| Readwise's daily review resurfaces a few saved passages a day on a simple decaying schedule | [S] | 78 |
| Forte: do not push every note through every stage; summarise only what is revisited | [S] | 79 |
| Fable's generated reader summaries made offensive remarks and were withdrawn (Jan 2025) | [S] | 81, 82 |
| Kindle's "Ask this Book" is contested by the Authors Guild as unlicensed | [S] | 83 |
| Goodreads: one exclusive status plus free many-to-many shelves | [S] | 87 |
| Readwise exports Markdown with a stable id per passage, so re-export does not duplicate | [S] | 88, 89 |
| Open Library needs no key (1 request/s, 3 with an identifying header). Google Books needs a key. No figures exist for Slovak or Czech coverage | [S] | 91, 92 |
| Only Spotify documents its links. Apple Books has `ibooks://assetid/…` for shop books. Kindle's scheme is undocumented and reported ignored on iOS. None found for Audible or Libby | [S] | 95–98 |

**Reading of this [I]:** the summary of a book should be *mine* — written by me, or
drafted only from my own saved passages and notes, never from the book's text and never
a judgement of me. Topics are a flat list that a book or a passage can carry several of,
kept apart from status. A link to where a book lives is something I paste; schemes that
other apps do not document cannot be relied on.

---

## Design

### 1. One book, several forms

A **book** is the work. It has one or more **forms**, and each form says where it is:

| Form | Where it is | Opens with |
|---|---|---|
| Audiobook made here | the library folder (by manifest `id`) [R] | the player |
| Audiobook elsewhere | a pasted link (Audible, Spotify, Storytel…) | that link |
| E-book | a pasted link, or a file picked from Files | the link, or the file |
| Paper | words: "shelf in the study", "lent to Peter" | — |

- Every audiobook already in the library appears as a book without doing anything.
  "Add the paper copy" joins a form to it; it never makes a second book.
- One progress line per book, from 0 to 1. Paper and e-book: the page I am on, of the
  total. Audio: the place the player already remembers [R]. The furthest form wins.
- Status, exactly one: **Want to read · Reading · Finished · Set aside**. "Set aside"
  keeps the page reached. Finished is set by hand, or offered at 90% (Kobo's rule).
- Adding a book: scan the barcode on the back, search by title, or type it in. Typing
  it in with a photo of the cover is a first-class path, not a fallback, because Slovak
  coverage of the catalogues is unknown.

### 2. Reading days and the streak

- A **session** is some reading at a time: started and stopped with a timer, or logged
  afterwards ("read to page 142", "about 20 minutes"). Listening in the player is
  recorded as sessions automatically.
- **A day counts with 5 minutes** of reading or listening, or any logged page. A
  personal goal (say 20 minutes) is shown beside it and never breaks the streak.
- The day ends at **03:00**, so reading past midnight belongs to the evening.
- **Two spare days** are held, used automatically on a missed day, and earned back one
  per seven days read.
- A missed day beyond the spares can be **repaired within 48 hours** by reading today.
- Shown together, always: current run, longest run, total days read. A broken run never
  shows as zero with nothing beside it.
- First marker at **7 days**, then 14, 30, 66, 100, 365.
- The streak can be switched off. Sessions and statistics stay.
- Past days can be corrected (I read on the train and forgot to log it).

### 3. Reminders

Local notifications only; no server, no account.

- Asked for after the first logged session, with one sentence of our own first.
- Set-up is one sentence: "After **dinner** I read for 5 minutes, around **20:00**."
  That time is the daily reminder.
- At most **two a day**: the reminder at the chosen time, and one "keep your run"
  message at 21:00 only if the day is not done and a run of two or more is at stake.
  Neither is sent once the day is done.
- After a run breaks: one kind message the next day, then nothing until I come back.
- Scheduled seven days ahead and rebuilt on every launch and every session.
- A home-screen and lock-screen widget: the run, today done or not, the book I am in.

### 4. Saving a thought

From the book's page, or from one button on the front page (the book is the one I am
reading):

1. Photograph the page.
2. The text appears over the photo; drag a finger across the lines wanted.
3. Correct the text if needed; add the page number (read from the page when found).
4. Save. The passage keeps its photo.

A passage can also be typed or dictated. Each passage can carry a note of my own and
topics. Recognition runs on the phone; nothing leaves it.

### 5. What I took from it

Each book has one page:

- **In three sentences** — mine.
- **What changed for me** — mine.
- **Passages** — everything saved, in page order.
- **Draft it for me** (optional, later milestone): proposes the three sentences from my
  own passages and notes only, each sentence pointing at the passages it came from,
  marked as a draft until I edit or accept it.

**Daily look-back:** one card a day. First a question — "What do you remember from
*Title*?" — then three to five saved passages. "Keep showing" or "seen enough" on each
sets when it returns. It counts toward nothing and never nags.

### 6. Topics

- A flat list, aimed at 10–20. A book or a passage can carry several.
- Suggested when a book is added (from its catalogue subjects), confirmed with a tap.
- A topic's page gathers its books and, across all of them, its passages — the answer to
  "what do I know about this".
- The existing genre shelves [R] stay as they are; a topic is not a genre.

### 7. Where it is kept

- One folder per book in the app's iCloud folder, as audiobooks are [R]: a small JSON
  file (forms, status, progress, sessions, summary, passages) and the photographs.
  Fields merge one by one between devices, the later change winning, as listening marks
  do today [R].
- Not the key-value store that holds listening marks: it is limited to 1 MB in total,
  and passages with photographs would exhaust it.
- **Export:** one Markdown file per book with a stable id per passage, at any time.
  **Import:** a Goodreads export file.
- Looking a book up in a catalogue is the only time the network is used, and only when
  adding a book. Converting, reading, logging and capturing all work offline.

## Features, in the order they would be built

| # | Milestone | Contains | Answers request |
|---|---|---|---|
| M1 | **Books and where they are** | books with forms and links; statuses; page progress; add by barcode, search or hand; existing audiobooks appear by themselves | 1, 2, 3 |
| M2 | **Reading days** | timer and quick log; listening counted; the streak with spares and repair; reminders; widget; week and year view | 6, 7 |
| M3 | **Saving a thought** | photo → text → passage; typed and dictated passages; notes | 8 |
| M4 | **Topics** | topics on books and passages; topic pages; suggestions | 5 |
| M5 | **What I took from it** | the book's summary page; daily look-back; Markdown export | 4 |
| M6 | Later | drafted summary; year in review; Goodreads import | 4 |

**Mac (decided by Marco, 2026-12-02): a Mac app is part of this, in the same
repository.** Each milestone's logic lives in the kit and is shared; the Mac's screens
follow the iPhone's inside the same milestone. What the Mac is for [I]:

- Three columns: statuses and topics, the list, the book.
- Writing: the summary on the left, my passages on the right, drag one into the notes.
- Search across books and passages; select several passages and give them a topic.
- The run in the menu bar, with "I read" (to which page, or how many minutes) without
  opening the window.
- Capture is secondary: a page photographed with the iPhone straight into the Mac, or an
  image file. The phone remains where pages are photographed.
- A book whose e-book is a file can be handed to Audiobookify to be made into an
  audiobook; the result joins the same book as another form.
- Reminders arrive on one device at a time, never twice.

Each milestone is usable alone and ends with its own results note, as the iPhone
milestones did.

**Before M3, a measurement:** 20 photographed pages (10 Slovak, 10 English) from real
books, recognised on a real iPhone, words correct counted — with and without the repair
pass. **Before M1's barcode path:** 50 ISBNs from Slovak and Czech books on the shelf
against Open Library and Google Books.

## Not in it

Friends, sharing, clubs, reviews, recommendations, a shop, ratings shown to anyone
else, reading e-books inside the app, leagues or points, summaries generated from a
book's own text.

## Decisions for Marco

1. **Inside Audiobookify, or a second app beside it?** Audiobookify is built for one
   non-technical reader, with four choices and no settings window. This feature set is
   for a different reader and brings many controls. *Recommended:* a second iPhone app
   in the same workspace, built on the kit, that reads the same library and listening
   marks (same team, shared iCloud folder). Audiobookify stays as simple as it is;
   the audiobooks still appear in both. The alternative — one more tab in Audiobookify,
   hidden until switched on — is less work and breaks the "no settings" rule.
2. **"Rešerš / TL;DR": about my notes, or about the book?** This spec assumes a summary
   built from my own passages. A briefing *about* a book before reading it (what it
   argues, whether it is worth the time) is a different feature and needs a model with
   knowledge of the book, which means the network.
3. **May anything leave the phone?** On-device only is assumed. Allowing a cloud model
   as an opt-in "fix this text" or "draft it" step would improve Slovak recognition and
   drafts, at the cost of sending the page or the notes out.
4. ~~iPhone only at first?~~ **Decided: the Mac app is in scope, same repository.**
   Decision 1 applies to it equally: a new window in the Mac Audiobookify, or an app
   beside it.

## Sources

Marks as above. Numbers match the tables.

**Market**
1. Good e-Reader, Kindle Reading Insights — https://goodereader.com/blog/kindle/kindle-reading-insights-is-an-excellent-system-that-monitors-reading-habits [S]
2. The eBook Reader Blog, Reading Insights and the Kindle Challenge — https://blog.the-ebook-reader.com/2025/01/06/free-prime-ebooks-reading-insights-and-the-neverending-kindle-challenge/ [S]
3. Audible Help, Listen with Whispersync for Voice — https://help.audible.com/s/article/listen-with-whispersync-for-voice [S]
4. Audible Help, View your listening stats — https://help.audible.com/s/article/view-your-listening-stats [S]
7. Book Riot, The current state and future of Goodreads — https://bookriot.com/future-of-goodreads/ [S]
8. Book Riot, Goodreads adds half and quarter stars — https://bookriot.com/goodreads-half-star-ratings/ [S]
9. MakeUseOf, 6 reasons to stop using Goodreads — https://www.makeuseof.com/6-reasons-why-you-should-stop-using-goodreads/ [S]
11. Apple Support, Set reading goals in Books on Mac — https://support.apple.com/guide/books/ibks7c41beea/mac [S]
13. Good e-Reader, Do reading statistics matter on e-readers — https://goodereader.com/blog/electronic-readers/do-reading-statistics-matter-on-e-readers [S]
14. Kobo, Your reading activity explained — https://www.kobo.com/blog/https-news.kobo.com-your-reading-activity-explained [S]
18. Spotify Newsroom, Page Match — https://newsroom.spotify.com/2026-02-05/bookshop-partnership-page-match-announcement/ [S]
19. Storytel Support, Listening goal — https://support.storytel.com/hc/id/articles/360020528479-Listening-goal [S]
20. Book Riot, The StoryGraph review — https://bookriot.com/storygraph-review/ [S]
21. App Store, StoryGraph — https://apps.apple.com/app/1570489264 [S]
22. TechCrunch, 5 best apps to track reading — https://techcrunch.com/2026/10/25/5-best-apps-track-reading-discover-new-books/ [S]
24. Literal, Best book tracking apps (a competitor's own page) — https://literal.club/best-book-tracking-apps [S]
25. App Store, Bookly — https://apps.apple.com/us/app/id1085047737 [S]
27. App Store, Bookmory — https://apps.apple.com/us/app/id1515533482 [S]
28. App Store, Readwise — https://apps.apple.com/app/id1476885528 [S]
29. Fable, 2026 State of Reading report (vendor's own figures) — https://fable.co/blog/2026-state-of-reading-report [S]
30. Hardcover roadmap, Reading streaks — https://roadmap.hardcover.app/feature-requests/posts/reading-streaks [S]

**Habit**
32. Duolingo, Improving the streak — https://blog.duolingo.com/improving-the-streak [S]
33. Duolingo, How the streak builds habit — https://blog.duolingo.com/how-duolingo-streak-builds-habit [S]
34. Duolingo, How streaks keep learners committed — https://making.duolingo.com/how-streaks-keep-duolingo-learners-committed-to-their-language-goals [S]
36. Duolingo, Widget feature — https://blog.duolingo.com/widget-feature [S]
39. Lenny's Newsletter, How Duolingo reignited user growth (via secondary summaries) — https://www.lennysnewsletter.com/p/how-duolingo-reignited-user-growth [S]
40. Yancey & Settles, A Sleeping, Recovering Bandit Algorithm (KDD 2020) — https://research.duolingo.com/papers/yancey.kdd20.pdf [S]
44. Apple Support, Set reading goals in Books (iPhone) — https://support.apple.com/guide/iphone/set-reading-goals-iph6013e96f4/ios [S]
45. Gadget Hacks, Apple Books reading goals — https://ios.gadgethacks.com/how-to/become-better-reader-using-apple-books-reading-goals-0235619 [S]
46. StoryGraph, How to fix your streak — https://thestorygraph.freshdesk.com/support/solutions/articles/79000145752-how-to-fix-your-streak [S]
48. UCL, How long does it take to form a habit? (Lally et al. 2010) — https://www.ucl.ac.uk/news/2009/aug/how-long-does-it-take-form-habit [S]
50. Gollwitzer & Sheeran 2006, Implementation intentions and goal achievement — https://www.socmot.uni-konstanz.de/publications/implementation-intentions-and-goal-achievement-meta-analysis-effects-and-processes [S]
51. CU Boulder on Silverman & Barasch 2023, "On or Off Track" — https://www.colorado.edu/business/news/2023/04/20/research-streaks-marketing-tech-barasch [S]
52. Psychology Today, How broken streaks sap motivation — https://www.psychologytoday.com/us/blog/ulterior-motives/202306/how-broken-streaks-sap-motivation [S]
54. Sharif & Shu 2017, emergency reserves — https://escholarship.org/uc/item/3vm2h8gj [S]
55. Knowledge at Wharton, emergency reserves — https://knowledge.wharton.upenn.edu/podcast/knowledge-at-wharton-podcast/emergency-reserve-can-help-us-reach-goals/ [S]
57. Apple Developer Forums, 64-notification limit — https://developer.apple.com/forums/thread/811171 [S]
58. Apple HIG, Managing notifications — https://developer.apple.com/design/human-interface-guidelines/managing-notifications [S]

**Capture, memory, topics**
60. Readwise docs, Import from physical books — https://docs.readwise.io/readwise/docs/importing-highlights/ocr [S]
62. Goodreads vs StoryGraph vs Bookly vs Basmo, 2026 — https://bestbooktracker.com/goodreads-vs-storygraph-vs-bookly-vs-basmo [S]
63. Bookmory reviews — https://justuseapp.com/en/app/1515533482/bookmory-reading-tracker/reviews [S]
64. mkyt/OCRmyPDF-AppleOCR, language table "as of macOS 27" — https://github.com/mkyt/ocrmypdf-AppleOCR [V]
65. findit-studio/avanalyze PR #41 — https://github.com/findit-studio/avanalyze/pull/41 [V]
68. Apple Developer Forums, Vision OCR missing Swedish — https://developer.apple.com/forums/thread/765905 [V]
69. Apple, RecognizeDocumentsRequest — https://developer.apple.com/documentation/vision/recognizedocumentsrequest [V]
70. WWDC25 session 272, Read documents using the Vision framework — https://developer.apple.com/videos/play/wwdc2025/272/ [V]
71. Apple Developer Forums, iOS 27 regression in the accurate model — https://developer.apple.com/forums/thread/851862 [V]
72. WWDC26 session 241, Foundation Models — https://developer.apple.com/videos/play/wwdc2026/241/ [V]
73. Google ML Kit, Text Recognition v2 languages — https://developers.google.com/ml-kit/vision/text-recognition/v2/languages [S]
74. SwiftyTesseract README — https://github.com/SwiftyTesseract/SwiftyTesseract/blob/develop/README.md [S]
75. Roediger & Karpicke 2006, Test-enhanced learning — https://pubmed.ncbi.nlm.nih.gov/16507066/ [S]
76. WashU, Repeated test-taking better for retention — https://source.washu.edu/2006/03/repeated-testtaking-better-for-retention-than-repeated-studying-research-shows/ [S]
78. Readwise docs, Reviewing highlights — https://docs.readwise.io/readwise/docs/faqs/reviewing-highlights [S]
79. Forte Labs, Progressive Summarization — https://fortelabs.com/blog/progressive-summarization/ [S]
81. AOL, Fable and its offensive AI reader summaries — https://www.aol.com/fable-embroiled-controversy-over-offensive-002814367.html [S]
82. AI Incident Database, report 4414 — https://incidentdatabase.ai/reports/4414 [S]
83. Authors Guild, statement on Kindle "Ask this Book" — https://authorsguild.org/news/statement-on-amazon-kindle-ask-this-book-ai-feature/ [S]
87. StoryGraph, bulk import template — https://thestorygraph.freshdesk.com/support/solutions/articles/79000146300-bulk-import-template [S]
88. Readwise, customise the Markdown export — https://help.readwise.io/article/121-how-can-i-customize-the-markdown-export [S]
89. Readwise docs, Obsidian export — https://docs.readwise.io/readwise/docs/exporting-highlights/obsidian [S]
91. Open Library, Developer Center — https://openlibrary.org/developers/api [S]
92. Google, Books API — https://developers.google.com/books/docs/v1/using [S]
95. Spotify for Developers, iOS content linking — https://developer.spotify.com/documentation/ios/tutorials/content-linking [S]
96. Apple, Books asset guide (`ibooks://`) — https://help.apple.com/itc/booksassetguide/en.lproj/itcbbced2d49.html [S]
97. Apple Developer Forums, Does iBooks support a URL scheme — https://developer.apple.com/forums/thread/77176 [S]
98. Stack Overflow mirror, Open a specific book on Kindle — https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/56322483/how-to-open-specific-book-on-kindle-by-objective-c [S]
