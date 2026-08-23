import Foundation

var failures = 0
func check(_ name: String, _ condition: Bool) {
    print("\(condition ? "  ok  " : "  FAIL") \(name)")
    if !condition { failures += 1 }
}

func decode(_ json: String) -> SidecarEvent? {
    try? JSONDecoder().decode(SidecarEvent.self, from: Data(json.utf8))
}

print("=== event decoding (real sidecar payloads) ===")

if case .ready(let v)? = decode(#"{"event":"ready","protocol":1}"#) {
    check("ready carries protocol version", v == 1)
} else { check("ready decodes", false) }

let parsedJSON = #"{"event":"parsed","title":"Alicine dobrodružstvá","author":"Lewis Carroll","chapters":2,"characters":2446,"language":"sk","scanned":false,"has_cover":false}"#
if case .parsed(let b)? = decode(parsedJSON) {
    check("title decodes with diacritics", b.title == "Alicine dobrodružstvá")
    check("chapters decode", b.chapters == 2)
    check("snake_case has_cover maps", b.hasCover == false)
    check("language decodes", b.language == "sk")
} else { check("parsed decodes", false) }

let progJSON = #"{"event":"progress","chapter":"Prvá kapitola","chapter_index":1,"chapter_count":2,"fraction":0.407,"seconds_remaining":94.2}"#
if case .progress(let p)? = decode(progJSON) {
    check("fraction decodes", abs(p.fraction - 0.407) < 0.0001)
    check("chapter_index maps to chapterIndex", p.chapterIndex == 1)
    check("seconds_remaining maps", p.secondsRemaining == 94.2)
} else { check("progress decodes", false) }

let nullEst = #"{"event":"progress","chapter":"x","chapter_index":1,"chapter_count":1,"fraction":0.0,"seconds_remaining":null}"#
if case .progress(let p)? = decode(nullEst) {
    check("null estimate becomes nil, not a crash", p.secondsRemaining == nil)
} else { check("progress with null estimate decodes", false) }

if case .failed(let e)? = decode(#"{"event":"error","message":"m","suggestion":"s"}"#) {
    check("error carries message and suggestion", e.message == "m" && e.suggestion == "s")
} else { check("error decodes", false) }

if case .failed(let e)? = decode(#"{"event":"error","message":"m"}"#) {
    check("error without suggestion still decodes", e.suggestion == "")
} else { check("error missing suggestion decodes", false) }

if case .unknown(let n)? = decode(#"{"event":"something_new_from_a_later_version"}"#) {
    check("unknown event degrades gracefully", n == "something_new_from_a_later_version")
} else { check("unknown event decodes", false) }

check("garbage does not decode", decode("not json") == nil)

print("\n=== voice download progress ===")

let prepJSON = #"{"event":"preparing","language":"sk","fraction":0.42,"downloaded_bytes":26000000,"total_bytes":62000000}"#
if case .preparing(let p)? = decode(prepJSON) {
    check("fraction decodes", p.fraction == 0.42)
    check("downloaded_bytes maps", p.downloadedBytes == 26000000)
    check("total_bytes maps", p.totalBytes == 62000000)
    check("detail reads as sizes, not a percentage",
          ConversionModel.downloadDetail(p) == "26 MB of 62 MB")
} else { check("preparing decodes", false) }

let noSize = #"{"event":"preparing","language":"sk","fraction":null,"downloaded_bytes":null,"total_bytes":null}"#
if case .preparing(let p)? = decode(noSize) {
    check("absent size decodes to nil, not a crash", p.fraction == nil)
    check("detail falls back to an explanation",
          ConversionModel.downloadDetail(p).contains("once"))
} else { check("preparing without sizes decodes", false) }

if case .preparing(let p)? = decode(#"{"event":"preparing","language":"sk"}"#) {
    check("a minimal preparing event still decodes", p.language == "sk")
} else { check("minimal preparing decodes", false) }

check("bytes render as whole megabytes", ConversionModel.megabytes(63_000_000) == "63 MB")
check("small downloads round sensibly", ConversionModel.megabytes(1_500_000) == "2 MB")

print("\n=== file acceptance ===")
check("accepts .epub", ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.epub")))
check("accepts .pdf", ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.pdf")))
check("accepts .md", ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.md")))
check("accepts .markdown", ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.markdown")))
check("accepts uppercase .MD", ConversionModel.isSupported(URL(fileURLWithPath: "/x/B.MD")))
check("accepts uppercase .EPUB", ConversionModel.isSupported(URL(fileURLWithPath: "/x/B.EPUB")))
check("rejects .txt", !ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.txt")))
check("rejects .mobi", !ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.mobi")))
check("rejects .docx", !ConversionModel.isSupported(URL(fileURLWithPath: "/x/b.docx")))
check("rejects no extension", !ConversionModel.isSupported(URL(fileURLWithPath: "/x/book")))

print("\n=== time phrasing matches the sidecar's rules ===")
let cases: [(Double?, String)] = [
    (nil, "Working out how long this will take"),
    (5, "Less than a minute left"),
    (60, "About a minute left"),
    (150, "About 3 minutes left"),
    (1800, "About 30 minutes left"),
    (3600, "About an hour left"),
    (5400, "About an hour and 30 minutes left"),
    (9000, "About 2 hours and 30 minutes left"),
]
for (input, expected) in cases {
    check("\(input.map { String($0) } ?? "nil") -> \(expected)",
          ConversionModel.timeRemaining(input) == expected)
}

print("\n=== no jargon in user-facing strings ===")
let banned = ["piper", "onnx", "kokoro", "mlx", "espeak", "sidecar", "python", "json", "stdout"]
let strings = [PlainError.converterUnavailable, .converterStopped, .unsupportedFile,
               .appleBooksMissing, .notAJoinedFile, .joinedFileMissing,
               .appleBooksRefused]
    .flatMap { [$0.message, $0.suggestion] }
    + [AppleBooks.addButtonTitle]
    + ReadingSpeed.allCases.map(\.label)
    + OutputStyle.allCases.flatMap { [$0.label, $0.explanation] }
for text in strings {
    let lower = text.lowercased()
    check("clean: \"\(text)\"", !banned.contains { lower.contains($0) })
}

print("\n=== adding a finished audiobook to Apple Books ===")

func book(kind: String) -> SidecarEvent.Library.Book {
    let json = """
    {"title":"Alicine dobrodružstvá","author":"Lewis Carroll",\
    "folder":"/Users/x/Music/Audiobookify/Alicine dobrodružstvá","kind":"\(kind)",\
    "chapter_count":2,"total_seconds":600.0,"created":"2026-08-22"}
    """
    return try! JSONDecoder().decode(SidecarEvent.Library.Book.self,
                                     from: Data(json.utf8))
}

check("the joined file is the one Apple Books can take",
      AppleBooks.audiobookFile(among: ["audiobook.json", "Alice.m4b"]) == "Alice.m4b")

check("a folder of chapters offers nothing to Apple Books",
      AppleBooks.audiobookFile(among: ["audiobook.json", "01 Prvá.mp3", "02 Druhá.mp3"]) == nil)

check("a zip beside the joined file does not win",
      AppleBooks.audiobookFile(among: ["Alice.zip", "Alice.m4b"]) == "Alice.m4b")

check("upper-case naming is still recognised",
      AppleBooks.audiobookFile(among: ["ALICE.M4B"]) == "ALICE.M4B")

check("the joined file is ready to add",
      AppleBooks.readiness(for: book(kind: "single"),
                           contents: ["Alice.m4b"],
                           booksInstalled: true)
      == .ready(URL(fileURLWithPath:
          "/Users/x/Music/Audiobookify/Alicine dobrodružstvá/Alice.m4b")))

if case .notPossible(let why) = AppleBooks.readiness(
    for: book(kind: "chapters"), contents: ["01 Prvá.mp3"], booksInstalled: true) {
    check("a folder of chapters explains itself and says what to do next",
          !why.message.isEmpty && !why.suggestion.isEmpty)
} else { check("a folder of chapters cannot be added", false) }

if case .notPossible(let why) = AppleBooks.readiness(
    for: book(kind: "single"), contents: ["Alice.m4b"], booksInstalled: false) {
    check("a missing Apple Books is a plain sentence, not a failure",
          why.message.contains("Apple Books"))
} else { check("no Apple Books means it cannot be added", false) }

if case .notPossible = AppleBooks.readiness(for: book(kind: "single"),
                                           contents: [], booksInstalled: true) {
    check("an audiobook whose file has vanished is not offered", true)
} else { check("a vanished file cannot be added", false) }

check("adding never overwrites: Apple Books keeps its own copy",
      AppleBooks.leavesTheOriginalWhereItIs)

print("\n=== conversion jobs ===")

func job(_ json: String) -> ConversionJob? {
    try? JSONDecoder().decode(ConversionJob.self, from: Data(json.utf8))
}

let running = #"""
{"id":"job-2","state":"converting","title":"Poznámky z ciest","author":"Marco",
 "chapter_count":2,"scanned":false,"fraction":0.42,"seconds_remaining":94.2,
 "message":"Reading Prvá cesta","outputs":[],"audio_seconds":0,
 "single_file":false,"error":null}
"""#
if let j = job(running) {
    check("job decodes", j.id == "job-2" && j.state == .converting)
    check("title keeps diacritics", j.title == "Poznámky z ciest")
    check("fraction maps", j.fraction == 0.42)
    check("a running job is not settled", !j.state.isSettled)
    check("a running job shows a bar", j.showsProgressBar)
    check("a running job can be stopped", j.canBeStopped)
    check("status is the time left", JobPhrasing.status(j) == "About 2 minutes left")
} else { check("running job decodes", false) }

if let j = job(#"{"id":"j","state":"queued","title":"K","fraction":0,"queue_position":2}"#) {
    check("a sparse job still decodes", j.state == .queued)
    check("a queued job shows no bar", !j.showsProgressBar)
    check("a queued job is marked as waiting", j.isWaiting)
    check("a queued job is not counted as running", !j.state.isRunning)
    check("a waiting job says where it is in line",
          JobPhrasing.status(j) == "Waiting — 2nd in line")
    check("the drawn position wins over a stale one from the converter",
          JobPhrasing.status(j, placeInLine: 1) == "Next to be made")
    check("queue_position maps", j.queuePosition == 2)
} else { check("queued job decodes", false) }

// The complaint this guards against: a waiting book presented as converting.
check("first in line is named, not numbered",
      JobPhrasing.placeInLine(1) == "Next to be made")
check("third", JobPhrasing.placeInLine(3) == "Waiting — 3rd in line")
check("further back", JobPhrasing.placeInLine(7) == "Waiting — 7th in line")
check("an unknown place still says waiting",
      JobPhrasing.placeInLine(0) == "Waiting")
for position in 0...7 {
    check("place \(position) never claims work is happening",
          !JobPhrasing.placeInLine(position).lowercased().contains("reading")
          && !JobPhrasing.placeInLine(position).lowercased().contains("making"))
}

if let j = job(#"{"id":"j","state":"converting","title":"K","fraction":0.3,"queue_position":0}"#) {
    check("a converting job is running", j.state.isRunning)
    check("and is not waiting", !j.isWaiting)
} else { check("converting job decodes", false) }

if let j = job(#"{"id":"j","state":"reading","title":"K","scanned":true,"fraction":0}"#) {
    check("a scanned book explains itself, without alarm",
          JobPhrasing.status(j).contains("scanned"))
    check("and is not treated as an error", j.state != .failed)
} else { check("scanned job decodes", false) }

let failed = #"""
{"id":"j","state":"failed","title":"K","fraction":0,
 "error":{"message":"This book is copy-protected, so it can't be opened.",
          "suggestion":"Try a different book."}}
"""#
if let j = job(failed) {
    check("a failed job is settled", j.state.isSettled)
    check("a failed job cannot be stopped", !j.canBeStopped)
    check("the reason is shown", JobPhrasing.status(j).contains("copy-protected"))
} else { check("failed job decodes", false) }

for (raw, settled) in [("done", true), ("cancelled", true), ("saving", false)] {
    if let j = job("{\"id\":\"j\",\"state\":\"\(raw)\",\"title\":\"K\",\"fraction\":1}") {
        check("\(raw) settled == \(settled)", j.state.isSettled == settled)
    } else { check("\(raw) decodes", false) }
}

if let j = job(#"{"id":"j","state":"something_new","title":"K","fraction":0.5}"#) {
    check("an unknown state is kept as running, not discarded", j.state == .converting)
} else { check("unknown state decodes", false) }

let listJSON = #"{"event":"jobs","jobs":[{"id":"a","state":"done","title":"A","fraction":1},{"id":"b","state":"queued","title":"B","fraction":0}]}"#
if case .jobs(let all)? = decode(listJSON) {
    check("a job snapshot decodes", all.count == 2)
    check("order is preserved", all.map(\.id) == ["a", "b"])
} else { check("jobs snapshot decodes", false) }

print("\n=== choosing chapters ===")

let parsedWithChapters = #"""
{"event":"parsed","title":"Kniha","author":"A","chapters":3,"characters":900,
 "language":"sk","scanned":false,"has_cover":false,
 "chapter_list":[
  {"index":0,"title":"Prvá","characters":300,"estimated_seconds":20.8},
  {"index":1,"title":"Druhá","characters":300,"estimated_seconds":20.8},
  {"index":2,"title":"Tretia","characters":300,"estimated_seconds":20.8}]}
"""#
if case .parsed(let b)? = decode(parsedWithChapters) {
    check("every chapter decodes", b.chapterList.count == 3)
    check("titles keep diacritics", b.chapterList[0].title == "Prvá")
    check("index maps", b.chapterList[2].index == 2)
    check("estimated_seconds maps", b.chapterList[0].estimatedSeconds == 20.8)
    check("identity is the index", b.chapterList[1].id == 1)
} else { check("parsed with chapters decodes", false) }

// An older converter sends no chapter_list; that must not break decoding.
let parsedNoList = #"{"event":"parsed","title":"K","author":"A","chapters":2,"characters":10,"language":"en","scanned":false,"has_cover":false}"#
if case .parsed(let b)? = decode(parsedNoList) {
    check("a missing chapter list decodes as empty, not a failure", b.chapterList.isEmpty)
} else { check("parsed without a chapter list decodes", false) }

// Top-level code in main.swift already runs on the main thread, so the
// main-actor model can be exercised directly.
MainActor.assumeIsolated {
    let json = #"""
    {"event":"parsed","title":"K","author":"A","chapters":3,"characters":900,
     "language":"sk","scanned":false,"has_cover":false,
     "chapter_list":[
      {"index":0,"title":"One","characters":300,"estimated_seconds":60},
      {"index":1,"title":"Two","characters":300,"estimated_seconds":60},
      {"index":2,"title":"Three","characters":300,"estimated_seconds":60}]}
    """#
    guard case .parsed(let book)? = decode(json) else {
        check("model fixture decodes", false); return
    }

    let model = ConversionModel()
    model.applyForTesting(book)

    check("everything is ticked when a book opens", model.chosenChapters.count == 3)
    check("convert is allowed", model.canConvert)
    check("estimate sums the ticked chapters", model.chosenSeconds == 180)

    model.toggle(book.chapterList[1])
    check("unticking removes just that one", model.chosenChapters == [0, 2])
    check("estimate follows the ticks", model.chosenSeconds == 120)

    model.toggle(book.chapterList[1])
    check("ticking again puts it back", model.chosenChapters == [0, 1, 2])

    model.chooseNoChapters()
    check("none clears the lot", model.chosenChapters.isEmpty)
    check("convert is refused with nothing ticked", !model.canConvert)

    model.chooseAllChapters()
    check("all restores every chapter", model.chosenChapters.count == 3)

    model.startOver()
    check("starting over forgets the chapters", model.allChapters.isEmpty)
    check("and cannot convert then", !model.canConvert)
}

print("\n=== chapter list height ===")

let pane: CGFloat = 600      // a typical detail pane

check("a short list takes only the room it needs",
      ChapterListLayout.height(forContent: 90, availableHeight: pane) == 90)
check("a long list is capped so the controls stay visible",
      ChapterListLayout.height(forContent: 4000, availableHeight: pane)
        == ChapterListLayout.capped(availableHeight: pane))
check("the cap leaves most of the pane to everything else",
      ChapterListLayout.capped(availableHeight: pane) < pane / 2)
check("never collapses before the rows are measured",
      ChapterListLayout.height(forContent: 0, availableHeight: pane)
        == ChapterListLayout.minimumHeight)
check("a nonsense measurement does not produce a nonsense box",
      ChapterListLayout.height(forContent: .infinity, availableHeight: pane)
        == ChapterListLayout.minimumHeight)
check("a negative measurement is ignored",
      ChapterListLayout.height(forContent: -20, availableHeight: pane)
        == ChapterListLayout.minimumHeight)

check("a taller window shows more of a long list",
      ChapterListLayout.capped(availableHeight: 900)
        > ChapterListLayout.capped(availableHeight: 500))
check("but never beyond a sensible maximum",
      ChapterListLayout.capped(availableHeight: 4000)
        == ChapterListLayout.absoluteMaximumHeight)
check("a very short window still gives the list something",
      ChapterListLayout.capped(availableHeight: 40) == ChapterListLayout.minimumHeight)
check("an unmeasured pane does not produce a huge box",
      ChapterListLayout.capped(availableHeight: 0) == ChapterListLayout.minimumHeight)

check("a short list does not claim to overflow",
      !ChapterListLayout.overflows(contentHeight: 90, availableHeight: pane))
check("a long list does overflow",
      ChapterListLayout.overflows(contentHeight: 4000, availableHeight: pane))

// Two chapters is about 60 pt of rows; fourteen is about 420.
check("a two-chapter book is not given a half-empty box",
      ChapterListLayout.height(forContent: 60, availableHeight: pane) == 60)
check("a fourteen-chapter book scrolls instead of pushing the button away",
      ChapterListLayout.overflows(contentHeight: 420, availableHeight: pane))

print("\n=== library ===")

let libJSON = #"""
{"event":"library","directory":"/x","books":[
 {"title":"Poznámky z ciest","author":"Marco","folder":"/x/Poznamky","kind":"chapters",
  "chapter_count":2,"total_seconds":161.0,"created":"2026-08-19T10:00:00+00:00"},
 {"title":"Whole Book","author":"A","folder":"/x/Whole","kind":"single",
  "chapter_count":1,"total_seconds":7200.0,"created":"2026-08-18T10:00:00+00:00"}]}
"""#
if case .library(let listing)? = decode(libJSON) {
    check("both books decode", listing.books.count == 2)
    check("diacritics survive", listing.books[0].title == "Poznámky z ciest")
    check("chapter_count maps", listing.books[0].chapterCount == 2)
    check("total_seconds maps", listing.books[1].totalSeconds == 7200.0)
    check("kind distinguishes single-file", listing.books[1].isSingleFile)
    check("chapters book is not single-file", !listing.books[0].isSingleFile)
    check("identity is the folder, which is unique",
          listing.books[0].id == "/x/Poznamky")
    check("summary names chapters and length",
          LibraryFormat.summary(listing.books[0]) == "2 chapters · 3 minutes")
    check("a single-file book does not claim chapters",
          !LibraryFormat.summary(listing.books[1]).contains("chapter"))
} else { check("library decodes", false) }

if case .library(let empty)? = decode(#"{"event":"library","directory":"/x","books":[]}"#) {
    check("an empty library decodes", empty.books.isEmpty)
} else { check("empty library decodes", false) }

check("durations read as words, never a clock",
      !LibraryFormat.duration(3661).contains(":"))
check("one hour", LibraryFormat.duration(3600) == "1 hour")
check("hours and minutes", LibraryFormat.duration(9000) == "2 hours 30 min")
check("a very short book", LibraryFormat.duration(20) == "under a minute")

print("\n=== sharing: picking what to hand to another app ===")
check("prefers the single m4b",
      Sharing.shareableItem(from: ["/a/Book.m4b"])?.lastPathComponent == "Book.m4b")
check("prefers the zip over the chapter folder",
      Sharing.shareableItem(from: ["/a/Book", "/a/Book.zip"])?.lastPathComponent == "Book.zip")
check("zip wins regardless of order",
      Sharing.shareableItem(from: ["/a/Book.zip", "/a/Book"])?.lastPathComponent == "Book.zip")
check("m4b beats a zip if somehow both exist",
      Sharing.shareableItem(from: ["/a/B.zip", "/a/B.m4b"])?.lastPathComponent == "B.m4b")
check("nothing to share yields nil", Sharing.shareableItem(from: []) == nil)
check("LocalSend bundle id matches their AppInfo.xcconfig",
      Sharing.localSendBundleIdentifier == "org.localsend.localsendApp")
check("installation check does not crash",
      Sharing.isLocalSendInstalled == Sharing.isLocalSendInstalled)

print("\n\(failures == 0 ? "ALL PASSED" : "\(failures) FAILURES")")
exit(failures == 0 ? 0 : 1)
