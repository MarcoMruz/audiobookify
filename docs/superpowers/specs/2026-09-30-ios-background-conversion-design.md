# iPhone: conversion in the background, with progress and a "ready" notice

Status: design, 2026-09-30. Part of Milestone 5 (background conversion).

## What she gets

- She taps **Make the audiobook** and leaves the app. The book keeps being made.
- The Lock Screen and the notification area show iOS's own progress for it:
  "Making “Malý princ”", with a bar.
- When it is done, a notification: "“Malý princ” is ready. Tap to listen."
  Tapping it opens the app and plays the book from where she left off.
- If iOS stops the work early, nothing is lost: "Paused making “Malý princ”.
  Open Audiobookify to carry on." Opening the app starts it again.

Chosen by Marco on 2026-09-30: iOS's system progress, not our own Live Activity.

## Facts this rests on (iOS 26.5 SDK, BackgroundTasks headers)

- `BGContinuedProcessingTaskRequest(identifier:title:subtitle:)` can be submitted
  only while the app is in the foreground. The identifier must match a wildcard in
  `BGTaskSchedulerPermittedIdentifiers`, e.g. `com.marcomruz.audiobookify.convert.*`.
- Its handler can be registered at any time (it is exempt from the "before launch
  finishes" rule). Registering one identifier twice kills the app.
- The task must report progress through `task.progress`. A task that looks stalled
  is expired. `updateTitle(_:subtitle:)` changes the text of the system's Live Activity.
- The system may expire it at any time, for system conditions or because she stopped
  it from that UI. `expirationHandler` is the only signal, and it does not say which.
- The default strategy is `.queue`: under load, the task may start a little later.

## Design

### 1. One background task per batch

`BackgroundConversion` submits one task when the queue goes from idle to busy while
the app is in the foreground. That is the Make tap. The task lives until the queue is
empty. A book that starts after she has left cannot submit its own task, so one task
covers every book in the queue:

- Title: `Wording.makingBook(title)`, "Making “X”". Subtitle: waiting count, e.g.
  "2 more waiting", or empty.
- Progress: `completedUnitCount` / `totalUnitCount` = the current book's
  `ConversionProgress.fraction` × 1000. It restarts per book with the new title,
  because the converter's fraction is per book and that is what the time left
  describes.
- The queue emptying ends the task with `setTaskCompleted(success:)`: true if the
  last book is done, false if it failed.

If she opens the app while a task is running, nothing changes. If the queue is busy
and no task is running (after an expiry, or a submit that failed), the next time the
app is active it submits a new one.

### 2. Expiry pauses the book

The expiration handler calls `ConversionQueue.pause()`:

- The running conversion is cancelled and its job goes back to the front, `.waiting`.
  Its request and source copy are kept. Today the run closure deletes the source in
  a `defer`, even on cancel. That moves to done/failed/stopped only.
- The queue does not start the next book while paused. `resume()` clears the pause,
  and runs when the app becomes active and a new task is submitted.
- The notice "Paused making “X”. Open Audiobookify to carry on." is sent.
- The paused book starts again from the beginning. A half-made book is not resumed
  mid-way; resuming by chapter is later M5 work.

The in-app Stop still stops for good (`.stopped`, source deleted), as today.

### 3. Notices

`ConversionNotices` uses `UNUserNotificationCenter`. All wording is in `Wording`, with
the no-jargon test.

| When | Sent only if | Text |
|---|---|---|
| A book is done | the app is not active | "“X” is ready." / "Tap to listen." |
| A book failed | the app is not active | "Couldn't make “X”." / the converter's message |
| Paused on expiry | always (the app is in the background) | "Paused making “X”." / "Open Audiobookify to carry on." |

- A finished notice carries the book's folder name in `userInfo`. Tapping it: the
  delegate hands the folder to `AppModel`, which waits for the library to list it
  (iCloud may take a moment), then calls `play(book)`. If the book never shows up
  within 10 s, it opens the All tab and does nothing else.
- A failed or paused notice opens the app on the All tab, where the job rows are.
- In the foreground, no banner (`willPresent` returns no options). The rows already
  show the result.

### 4. Permission

`requestAuthorization(options: [.alert, .sound])` is asked once, on the first Make
tap, just before the task is submitted. If she refuses, conversion and the system
progress still work; only the notices are missing. The app never asks again.

### 5. Units

| Unit | Kind | Job |
|---|---|---|
| `BackgroundProgress` (pure) | struct | queue state → title, subtitle, units, "should end" and success |
| `NoticePlan` (pure) | enum func | job finished / paused + app active? → which notice, or none |
| `BackgroundConversion` | class | register/submit/update/expire; talks to `BGTaskScheduler` through a small protocol so tests fake it |
| `ConversionNotices` | class | permission, send, tap routing; `UNUserNotificationCenter` behind a protocol |
| `ConversionQueue` (kit) | changed | `pause()`, `resume()`, `isPaused`; `onPaused` callback; requeue at front |
| `AppModel` | changed | wires them; `open(noticeFolder:)` for the tap; source deletion moves |
| `Info.plist` | changed | `BGTaskSchedulerPermittedIdentifiers: [com.marcomruz.audiobookify.convert.*]` |

No widget extension, no new entitlement, no push.

## Tests

- **Kit:** `pause()` puts the running job at the front as waiting, keeps its request,
  and starts nothing until `resume()`. A late progress report after pause does not
  reopen the job. Stop still stops.
- **App unit:**
  - `BackgroundProgress`: titles, subtitle counts, 0/500/1000 units, end with success
    true/false.
  - `NoticePlan`: all three rows of the table, foreground and background.
  - `BackgroundConversion` with a fake scheduler: one submit per batch, none while one
    runs, a resubmit on active after expiry, expiry calls pause and sends the notice.
  - `AppModel`: the source copy survives a pause and is deleted on done/stop; a
    notice tap plays the book once the library lists it.
- **UI (simulator):** make a book, background the app, bring it back: the job
  finished or is still making, never lost.
- **On the iPhone (manual, results in `2026-09-30-ios-background-results.md`):**
  1. Make a book and lock the phone: the Lock Screen shows the progress.
  2. Wait for the ready notice and tap it: the book plays.
  3. Stop it from the system UI: the paused notice appears; open the app: it starts again.
  4. A long English book in the background: record memory, and whether iOS expired it.

## Risks

- **Memory:** a background app is the first thing iOS kills. English speech holds
  about 1.7 MB per character of the sentence being spoken (1.46 GB at 770 characters,
  measured in M2). A kill is not an expiry: there is no handler and no notice, and the
  job would be lost. Mitigation: on launch, a leftover working folder with a request
  saved beside it is requeued. The request is written as JSON next to the source copy
  when a job starts. This is part of this work, because without it a kill loses the
  book silently.
- **Stalls:** the converter reports progress per chunk, several times a second on a
  normal book. A very long sentence could look stalled. This will be measured on the
  device (check 4).

## Not in this work

- Our own Live Activity or Dynamic Island design.
- Resuming a book mid-way (by chapter).
- Voice downloads in the background (still foreground only).

---

## Addendum, 2026-09-30: a paused book carries on where it stopped

Seen on Marco's iPhone: iOS let a long book run for about 15 minutes in the background,
then ended the task at 12 %. Starting again from 0 % throws that work away. Marco chose
resuming **mid-chapter**, not from the last finished chapter.

### What she gets

- After a pause, or after iOS closes the app, the book picks up at the sentence it
  reached. The bar resumes at, say, 12 %, not 0 %.
- At most the sentence being spoken when it stopped is spoken again.
- The paused notice and its explanation say "carries on from where it stopped",
  not "started again from the beginning".

### How

- **The work lives with the job.** The converter's working folder for a queued book is
  `Queue/<id>/work/`, not `Working/`. The app gives the converter that folder and a fixed
  job id, so a restart finds the same folder.
- **Kept on a cancel.** The converter removes its working folder when the book is made
  or fails, never on a cancel. An in-app Stop still removes everything: the job folder
  goes, and the work inside it with it.
- **A checkpoint after every chunk.** `work/resume.json`, written atomically:
  - the chapters already finished, with their seconds;
  - the chapter in progress, with the chunk position reached, its sample count, and the
    characters spoken so far across the book.
  In "separate chapters" mode, a finished chapter's audio file is already in `work/book/`.
  In "one file" mode, its PCM spool stays in `work/pcm/`.
- **Resuming.**
  - Finished chapters are skipped, and their seconds come from the checkpoint.
  - The chapter in progress reopens its spool and cuts it back to the checkpoint's
    sample count, which drops anything written after the last checkpoint.
  - Its loudness is measured again from the samples on disk. The meter's own state is
    not saved, and a meter fed the 16-bit samples differs from the original by far less
    than 0.1 LU.
  - Speech starts at the next chunk.
  - One-file mode: finished spools are reopened read-only, and each is measured again
    for the joined gain.
- **Progress and time left.** Characters done start from the checkpoint. The rate
  behind the estimate counts only characters spoken since the restart, so time left
  is not over-optimistic.
- **A checkpoint that doesn't fit** (unreadable, from a different plan, or pointing
  past the book) is discarded, and the book starts from the beginning. It is never an
  error.

### Tests

- **Kit, with a fake voice:**
  - Cancel part-way through the second chapter and convert again with the same working
    folder. The voice hears only the chunks after the checkpoint, and each chunk is
    spoken exactly once overall, except the one in flight.
  - The result matches an uninterrupted conversion: same chapter count and titles, same
    seconds to the sample, loudness within 0.1 LU.
  - The same in one-file mode.
  - A corrupt `resume.json` starts from the beginning.
  - A spool longer than its checkpoint is cut back to it.
- **App:**
  - A paused job's `work/` survives, and the relaunch or resume passes the same folder.
  - A Stop removes it.
  - The paused wording says it carries on.
