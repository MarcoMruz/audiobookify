# Make it on the Mac when the Mac is there

Status: design, 2026-09-30. Chosen by Marco: hand-over through iCloud, not a direct Wi‑Fi link.

## What she gets

- She taps **Make the audiobook** on the iPhone as always. When her Mac has the app
  open, the Mac makes the book: about 45× real time, no memory limit, no background
  slowdown. She makes no choice.
- The phone's row says **"Being made on your Mac · 40 %"**, and the Mac's job board
  lists it as well.
- The finished book lands in the shared library and shows up on both devices.
- While her Mac is there, only the Mac makes the book, however slowly iCloud brings its news.
  Once the Mac is gone (asleep, app closed: not seen for 3 minutes) and has been quiet for
  3 minutes, the phone takes it back and makes it itself. Nothing is lost, and no notice is
  needed. (Changed 2026-10-02 after the two-device test: a slow iCloud made both devices
  make the same book.)

## Facts this rests on

- Both apps already share `iCloud Drive › Audiobookify` (`iCloud.com.marcomruz.audiobookify`)
  and the key-value store (same bundle id, team `TBW9DM524F`).
- The sidecar's `convert` already takes `input`, `output_dir`, `speed`, `single_file`,
  `language` and `chapters`, the same four choices the phone offers.
- The Mac app already publishes finished books into the iCloud library (M4).
- iCloud does not wake a suspended app. The phone learns of changes when it runs, and
  there is no push without a server.
- Her Mac must be registered on the team before its app can use iCloud (open M4 item).

## Design

### 1. Is the Mac there?

While it runs, the Mac app writes `macSeen = <now>` to the shared key-value store every
60 s. The phone counts the Mac as there when `macSeen` is under 3 minutes old. The
key-value store syncs in seconds to a minute, so the 3 minutes absorb a late sync.

### 2. The hand-over folder

`Audiobookify/.requests/<id>/` in the shared library. The library listings skip it,
because it is a dot-folder with no manifest.

| File | Written by | Holds |
|---|---|---|
| the book (`kniha.epub`) | phone | a copy of her book |
| `request.json` | phone, last | `id`, `file`, `chapters`, `language`, `speed`, `singleFile`, `requestedAt` |
| `claim.json` | Mac | `updatedAt`, `fraction`, rewritten every 30 s while making |
| `failed.json` | Mac | `message`, `suggestion`: the converter's own words |

- Everything is written with `NSFileCoordinator` and names are composed
  (`ComposedNames`), as the library already does.
- `request.json` is written last, so the Mac never sees a request without its book.

### 3. The phone

- `make()`: if the Mac is there and iCloud is on, write the request instead of
  converting. The job goes into the queue as `.onMac(fraction: Double?)`. The source
  copy stays in `Queue/<id>/` exactly as now, so taking it back needs nothing from iCloud.
- The phone reads the request folder through the `NSMetadataQuery` it already runs,
  widened to `.requests`:
  - `claim.json` present and fresh: shows "Being made on your Mac" with its fraction.
  - The book appears in the library (its manifest `id` is the request `id`): the job
    is done, and the phone removes `Queue/<id>/`.
  - `failed.json`: the job fails with the Mac's words, and the failed notice and alert
    work as they do today.
  - The Mac not seen, and no claim 3 minutes after `requestedAt` or a claim not updated
    for 3 minutes: the phone deletes the request folder (coordinated) and makes the book
    itself, from the front of its queue. While the Mac is seen, the phone waits.
  - `returned.json`: the Mac's converter could not take it; the phone makes it at once.
- A phone book being made on the Mac needs no background task on the phone, because
  there is nothing to compute. The phone's own conversions still use one.
- In "Being made on your Mac", Stop deletes the request folder. The Mac sees it gone
  and stops.

### 4. The Mac

- A watcher on `.requests` (metadata query, as the Mac already uses for the library)
  sees each new `request.json` and downloads its folder.
- It claims the request by writing `claim.json`, then checks the folder is still
  there. If the phone took it back in between, it gives up.
- It submits the book to the sidecar with the request's choices and `output_dir` = the
  library. The book's manifest `id` is set to the request `id`, so the phone can match it.
- While the book is being made, `claim.json` is rewritten every 30 s with the fraction.
- **Done:** the book is published as today, then the request folder is deleted. The Mac
  shows its usual notice.
- **Failed:** `failed.json` is written. The phone deletes the folder once it has shown
  the failure.
- **Folder gone while making:** she stopped it on the phone, or the phone took it back.
  The Mac cancels the job.
- Its job board lists the book like any other, with "From iPhone" under the title.

### 5. Wording (added to both apps' no-jargon lists)

- "Being made on your Mac"
- "From iPhone"
- The failure wording is the converter's, unchanged.

## Limits, said plainly

- **No "ready" notice on the phone while the phone app is closed**, because iCloud
  cannot wake it. The Mac shows its own notice, and the phone lists the book the next
  time she opens it. Showing it on the phone would need a notification server, which
  this app deliberately doesn't have.
- **A rare duplicate.** If the phone takes a book back just as a slow iCloud sync
  delivers the Mac's claim, both may make it, and she sees two copies. The folder check
  after claiming makes this unlikely. A second copy can be removed; nothing is lost.
- **Upload wait.** A large PDF takes a moment to reach the Mac through iCloud.

## Tests

- **Kit (pure):**
  - Presence: seen 2:59 ago → there; 3:01 → not there; nothing seen → not there.
  - Request state → job state: none / claimed with fraction / failed / book listed.
  - Take-back rule: unclaimed after 3 min, or claim stale 3 min.
  - `request.json` and `claim.json` round-trip, and a request missing a field is ignored.
- **iPhone:**
  - `make()` with the Mac there writes the request, the book copy before
    `request.json`, and queues `.onMac`.
  - A fake watcher's claim updates the row.
  - The book being listed ends the job.
  - `failed.json` gives the failed notice.
  - Take-back after 3 minutes starts a local conversion from `Queue/<id>/`.
  - Stop deletes the request.
- **Mac:**
  - A request in a temporary library is claimed and converted with its choices; the
    folder is deleted on done and `failed.json` written on failure.
  - A request whose folder vanishes after the claim is not converted.
- **Two devices (manual, results file):**
  1. Phone and Mac both on: a book made from the phone appears on both, made by the Mac.
  2. Mac app quit: the phone makes it itself after 3 minutes.
  3. Close the Mac lid mid-book: the phone takes it back.

## Not in this work

- A direct Wi‑Fi link, Bonjour, or a listening Mac.
- Sending a book to the Mac by hand (a button). It is automatic or nothing.
- Books opened on the Mac being made on the phone.
