import Foundation
import AudiobookifyKit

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

let voiceNoon = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 2, hour: 14, minute: 10))!
let voiceCostLines = [
    VoiceChoice.natural.costLine(workSeconds: 16200, measured: true, reason: "measured", now: voiceNoon, calendar: .current),
    VoiceChoice.natural.costLine(workSeconds: 16200, measured: false, reason: "not_installed", now: voiceNoon, calendar: .current),
    VoiceChoice.quick.costLine(workSeconds: 600, measured: false, reason: "failed", now: voiceNoon, calendar: .current),
]

print("\n=== no jargon in user-facing strings ===")
let banned = ["piper", "onnx", "kokoro", "mlx", "espeak", "sidecar", "python", "json", "stdout",
              "omnivoice", "torch", "qwen"]
let strings = [PlainError.converterUnavailable, .converterStopped, .unsupportedFile,
               .appleBooksMissing, .notAJoinedFile, .joinedFileMissing,
               .appleBooksRefused]
    .flatMap { [$0.message, $0.suggestion] }
    + [AppleBooks.addButtonTitle, Phrasing.chapterPlace(number: 2, of: 3),
       ChapterActions.sendToPhone, ChapterActions.showInFinder,
       ChapterActions.wholeAudiobook]
    + ReadingSpeed.allCases.map(\.label)
    + OutputStyle.allCases.flatMap { [$0.label, $0.explanation] }
    + VoiceChoice.allCases.flatMap { [$0.label, $0.blurb] }
    + VoiceText.all
    + voiceCostLines
let listeningErrors: [PlainError] = [.nothingToPlay, .audioFileMissing, .couldNotPlay]
let listeningStrings: [String] = [ChapterActions.playChapter, ChapterActions.playFromStart,
                                  ChapterActions.pause, ChapterActions.resume,
                                  ChapterActions.previous, ChapterActions.next,
                                  ChapterActions.nowPlaying, ChapterActions.whereYouAre,
                                  ChapterActions.addFavourite, ChapterActions.removeFavourite,
                                  ChapterActions.favourites, ChapterActions.listenedTo,
                                  ChapterActions.markListened, ChapterActions.markNotListened,
                                  ChapterActions.markChapterListened,
                                  ChapterActions.markChapterNotListened,
                                  ChapterActions.back15, ChapterActions.forward15, ChapterActions.speed,
                                  ChapterActions.more, ChapterActions.goToAudiobook, ChapterActions.nothingPlaying,
                                  ChapterActions.chapters, ChapterActions.volume]
    + listeningErrors.flatMap { [$0.message, $0.suggestion] }
for text in strings + listeningStrings {
    let lower = text.lowercased()
    check("clean: \"\(text)\"", !banned.contains { lower.contains($0) })
}

for error in [PlainError.nothingToPlay, .audioFileMissing, .couldNotPlay] {
    check("listening problem says what to do: \(error.message)", !error.suggestion.isEmpty)
}

print("\n=== how a chapter is described ===")

check("a chapter says where it sits in the book",
      Phrasing.chapterPlace(number: 2, of: 3) == "Chapter 2 of 3")
check("a book with a single chapter does not count it",
      Phrasing.chapterPlace(number: 1, of: 1) == "The whole audiobook")

print("\n=== chapters inside an audiobook ===")

let chaptersJSON = #"""
{"event":"library","directory":"/Users/x/Music/Audiobookify","books":[
 {"title":"Poznámky z ciest","author":"A. Writer",
  "folder":"/Users/x/Music/Audiobookify/Poznámky z ciest","kind":"chapters",
  "chapter_count":3,"total_seconds":720.0,"created":"2026-08-25",
  "audio_files":["01 Prvá.mp3","02 Druhá.mp3","03 Tretia.mp3"],
  "chapters":[{"title":"Prvá kapitola","seconds":240.0,"file":"01 Prvá.mp3"},
              {"title":"Druhá kapitola","seconds":240.0,"file":"02 Druhá.mp3"},
              {"title":"Tretia kapitola","seconds":240.0,"file":"03 Tretia.mp3"}]},
 {"title":"Alica","author":"Lewis Carroll",
  "folder":"/Users/x/Music/Audiobookify/Alica","kind":"single",
  "chapter_count":1,"total_seconds":300.0,"created":"2026-08-25",
  "audio_files":["Alica.m4b"],
  "chapters":[{"title":"Alica","seconds":300.0,"file":"Alica.m4b"}]}]}
"""#

guard case .library(let listing)? = decode(chaptersJSON) else {
    check("a library with chapters decodes", false); exit(1)
}
let manyChapters = listing.books[0]
let oneFile = listing.books[1]

check("a chapter carries the title the reader sees",
      manyChapters.chapters.first?.title == "Prvá kapitola")
check("a chapter knows which file it is",
      manyChapters.chapters.first?.file == "01 Prvá.mp3")
check("a chapter resolves to a real path inside the book's folder",
      manyChapters.chapters.first?.url(in: manyChapters).path
      == "/Users/x/Music/Audiobookify/Poznámky z ciest/01 Prvá.mp3")

check("an older converter that sends no chapters still decodes",
      decode(#"{"event":"library","directory":"/d","books":[{"title":"T","author":"A","folder":"/f","kind":"chapters","chapter_count":2,"total_seconds":1.0,"created":"c"}]}"#) != nil)

check("a book of chapters can be opened up", manyChapters.hasChaptersToShow)
check("a joined audiobook has nothing to open up", !oneFile.hasChaptersToShow)

print("\n=== choosing a chapter in the sidebar ===")

MainActor.assumeIsolated {
    let model = ConversionModel()
    model.receiveForTesting(.library(listing))

    model.choose(manyChapters)
    check("opening a book of chapters lands on its first chapter",
          model.selection == .chapter(book: manyChapters, index: 0))
    check("the whole audiobook is still what the sidebar highlights as open",
          model.selectedBook == manyChapters)

    model.choose(oneFile)
    check("a joined audiobook opens to itself, not to a chapter",
          model.selection == .book(oneFile))

    model.selection = .chapter(book: manyChapters, index: 1)
    check("the chosen chapter is the one the detail pane will show",
          model.selectedChapter?.title == "Druhá kapitola")
    check("its place in the book is known", model.selectedChapterNumber == 2)

    model.showWholeAudiobook()
    check("stepping back up selects the whole audiobook",
          model.selection == .book(manyChapters))
}

print("\n=== what can be done with one chapter ===")

check("one chapter goes to the phone as itself",
      Sharing.shareableItem(from: [manyChapters.chapters[0].url(in: manyChapters).path])?
        .lastPathComponent == "01 Prvá.mp3")

if case .notPossible(let why) = AppleBooks.readinessForChapter(of: manyChapters) {
    check("Apple Books explains that it needs one joined file",
          why == .notAJoinedFile && !why.suggestion.isEmpty)
} else { check("a lone chapter cannot go to Apple Books", false) }
check("a chapter inside a joined book offers the whole joined file instead",
      AppleBooks.readinessForChapter(of: oneFile) != .notPossible(.notAJoinedFile))

print("\n=== a failure while the library is showing ===")

func book(kind: String) -> SidecarEvent.Library.Book {
    let json = """
    {"title":"Alicine dobrodružstvá","author":"Lewis Carroll",\
    "folder":"/Users/x/Music/Audiobookify/Alicine dobrodružstvá","kind":"\(kind)",\
    "chapter_count":2,"total_seconds":600.0,"created":"2026-08-22"}
    """
    return try! JSONDecoder().decode(SidecarEvent.Library.Book.self,
                                     from: Data(json.utf8))
}


MainActor.assumeIsolated {
    // The share button looked dead: packaging failed, the model set the problem
    // screen, and the problem screen is unreachable whenever an audiobook is
    // selected because the library pane wins the detail area. The error existed
    // and had nowhere to appear.
    do {
        let model = ConversionModel()
        model.selection = .book(book(kind: "single"))
        model.receiveForTesting(.failed(.unsupportedFile))

        check("a failure reaches the reader as an alert on the library pane",
              model.libraryProblem == .unsupportedFile)
        if case .problem = model.screen {
            check("the library pane is not replaced by the problem screen", false)
        } else {
            check("the library pane is not replaced by the problem screen", true)
        }
    }

    do {
        let model = ConversionModel()
        model.selection = nil
        model.receiveForTesting(.failed(.unsupportedFile))

        if case .problem(let shown) = model.screen {
            check("with no audiobook selected the problem screen still shows",
                  shown == .unsupportedFile)
        } else {
            check("with no audiobook selected the problem screen still shows", false)
        }
        check("no stray alert is left behind", model.libraryProblem == nil)
    }
}

print("\n=== adding a finished audiobook to Apple Books ===")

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
    check("status is the time left and when it will be ready",
          JobPhrasing.status(j, now: voiceNoon, calendar: .current) == "About 2 minutes left · ready around 14:11")
} else { check("running job decodes", false) }

if let j = job(#"{"id":"j","state":"converting","title":"K","fraction":0.31,"seconds_remaining":null,"message":"Getting the voice ready, 31%"}"#) {
    check("a first download says how far it has got, not just Starting",
          JobPhrasing.status(j) == "Getting the voice ready, 31%")
} else { check("downloading job decodes", false) }
if let j = job(#"{"id":"j","state":"converting","title":"K","fraction":0,"seconds_remaining":null,"message":"Waiting for the other book to finish"}"#) {
    check("a Natural book waiting for the other one says so",
          JobPhrasing.status(j) == "Waiting for the other book to finish")
} else { check("waiting-for-gpu job decodes", false) }
if let j = job(#"{"id":"j","state":"converting","title":"K","fraction":0,"seconds_remaining":null,"message":""}"#) {
    check("with no time and no message it is Starting", JobPhrasing.status(j) == "Starting")
} else { check("bare converting job decodes", false) }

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

let lanes = [#"{"id":"n1","state":"queued","title":"A","queue_position":1,"lane":"gpu"}"#,
             #"{"id":"q1","state":"queued","title":"B","queue_position":1,"lane":"cpu"}"#,
             #"{"id":"n2","state":"queued","title":"C","queue_position":2,"lane":"gpu"}"#].compactMap(job)
check("each line numbers its own waiting books",
      ConversionModel.placesInLine(lanes) == [1, 1, 2])
check("an older converter's job waits in the shared line",
      job(#"{"id":"j","state":"queued","title":"K"}"#)?.lane == "cpu")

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
          Phrasing.summary(listing.books[0]) == "2 chapters · 3 minutes")
    check("a single-file book does not claim chapters",
          !Phrasing.summary(listing.books[1]).contains("chapter"))
} else { check("library decodes", false) }

if case .library(let empty)? = decode(#"{"event":"library","directory":"/x","books":[]}"#) {
    check("an empty library decodes", empty.books.isEmpty)
} else { check("empty library decodes", false) }

check("durations read as words, never a clock",
      !Phrasing.duration(3661).contains(":"))
check("one hour", Phrasing.duration(3600) == "1 hour")
check("hours and minutes", Phrasing.duration(9000) == "2 hours 30 min")
check("a very short book", Phrasing.duration(20) == "under a minute")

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
print("\n=== listening: next, previous, where we are ===")

do {
    let folder = URL(fileURLWithPath: "/Users/x/Music/Audiobookify/Kniha")
    let files = (1...3).map { folder.appendingPathComponent("0\($0).mp3") }
    let chapters = PlaybackQueue(marks: files.enumerated().map {
        PlaybackQueue.Mark(file: $0.element, start: 0, title: "Kapitola \($0.offset + 1)")
    }, current: 1)

    check("next goes to the following chapter", chapters.next() == 2)
    check("there is no next after the last chapter",
          PlaybackQueue(marks: chapters.marks, current: 2).next() == nil)
    check("previous just inside the restart point goes back one",
          chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold) == 0)
    check("previous just past the restart point starts the chapter again",
          chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold + 0.1) == 1)
    check("a file that is not in the book belongs to no chapter",
          chapters.mark(in: folder.appendingPathComponent("elsewhere.mp3"), at: 5) == nil)
    check("previous early in a chapter goes back one",
          chapters.previous(elapsedInMark: 1) == 0)
    check("previous well into a chapter starts it again",
          chapters.previous(elapsedInMark: 40) == 1)
    check("previous on the first chapter starts it again",
          PlaybackQueue(marks: chapters.marks, current: 0).previous(elapsedInMark: 1) == 0)
    check("a chapter file is found by its file",
          chapters.mark(in: files[2], at: 12) == 2)

    let joined = folder.appendingPathComponent("Kniha.m4b")
    let markers = PlaybackQueue(marks: [0.0, 300, 900].enumerated().map {
        PlaybackQueue.Mark(file: joined, start: $0.element, title: "Kapitola \($0.offset + 1)")
    }, current: 0)
    check("in one joined file, the chapter follows the time",
          markers.mark(in: joined, at: 450) == 1)
    check("landing a hair before a chapter's start counts as that chapter",
          markers.mark(in: joined, at: 299.9) == 1)
    check("but well before it is still the chapter before",
          markers.mark(in: joined, at: 299) == 0)
    check("the last chapter runs to the end",
          markers.mark(in: joined, at: 5000) == 2)
    check("time into a chapter is counted from its start",
          markers.elapsed(inMark: 1, at: 450) == 150)
    check("a chapter's length ends where the next begins",
          markers.duration(ofMark: 1, fileDuration: 1200) == 600)
    check("the last chapter's length ends with the file",
          markers.duration(ofMark: 2, fileDuration: 1200) == 300)
    check("an out-of-range chapter is refused, not a crash",
          PlaybackQueue(marks: markers.marks, current: 9).current == 2)
    check("dragging to a point in a chapter lands at that time in the file",
          markers.time(inMark: 1, elapsed: 100, fileDuration: 1200) == 400)
    check("dragging past the end of a chapter stays inside it",
          markers.time(inMark: 1, elapsed: 9999, fileDuration: 1200) < 900)
    check("dragging to the very end stays in the chapter, not the next one",
          markers.mark(in: joined, at: markers.time(inMark: 1, elapsed: 600,
                                                    fileDuration: 1200)) == 1)
    check("dragging before the start lands on the start",
          markers.time(inMark: 1, elapsed: -5, fileDuration: 1200) == 300)
    check("with the file length not known yet, the drag is still honoured",
          markers.time(inMark: 2, elapsed: 50, fileDuration: 0) == 950)
    check("in a joined file, the end of the file is the end of the book",
          markers.nextStartsNewFile == false && chapters.nextStartsNewFile == true)
    check("an empty queue has nothing to play",
          PlaybackQueue(marks: [], current: 0).next() == nil)
}

print("\n=== how finished is said ===")
check("a finished row says so first, in words",
      Phrasing.withFinished("12 minutes", isFinished: true) == "Listened to · 12 minutes")
check("an unfinished row is unchanged",
      Phrasing.withFinished("12 minutes", isFinished: false) == "12 minutes")

print("\n=== where the listener is ===")
check("minutes and seconds of the chapter",
      Phrasing.position(elapsed: 185, length: 760) == "3:05 of 12:40")
check("an hour-long chapter shows its hours",
      Phrasing.position(elapsed: 3725, length: 4000) == "1:02:05 of 1:06:40")
check("a length not known yet shows only where we are",
      Phrasing.position(elapsed: 12, length: 0) == "0:12")
check("nonsense time is not shown as nonsense",
      Phrasing.position(elapsed: .nan, length: .infinity) == "0:00")

print("\n=== the sidebar follows what is playing ===")
MainActor.assumeIsolated {
    let json = """
    {"title":"Kniha","author":"A","folder":"/x/Kniha","kind":"chapters",\
    "chapter_count":3,"total_seconds":90.0,"created":"2026-09-28","chapters":[\
    {"title":"Prvá","seconds":30,"file":"01.mp3"},{"title":"Druhá","seconds":30,"file":"02.mp3"},\
    {"title":"Tretia","seconds":30,"file":"03.mp3"}]}
    """
    let playing = try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(json.utf8))
    let model = ConversionModel()

    model.selection = .chapter(book: playing, index: 0)
    model.follow(playingChapter: 1, of: playing.id, from: 0)
    check("looking at the chapter that was playing, the page moves with it",
          model.selection == .chapter(book: playing, index: 1))

    model.follow(playingChapter: 0, of: playing.id, from: 1)
    check("going back a chapter moves the page back too",
          model.selection == .chapter(book: playing, index: 0))

    model.selection = .chapter(book: playing, index: 2)
    model.follow(playingChapter: 1, of: playing.id, from: 0)
    check("reading another chapter's page, playing on does not pull it away",
          model.selection == .chapter(book: playing, index: 2))

    model.selection = .book(playing)
    model.follow(playingChapter: 2, of: playing.id, from: 1)
    check("looking at the whole audiobook, the view stays put",
          model.selection == .book(playing))

    model.selection = nil
    model.follow(playingChapter: 2, of: playing.id, from: 1)
    check("making a new audiobook, playing on does not interrupt", model.selection == nil)

    model.selection = .chapter(book: playing, index: 0)
    model.follow(playingChapter: 1, of: "/x/Another book", from: 0)
    check("another book playing does not move this one",
          model.selection == .chapter(book: playing, index: 0))
    model.follow(playingChapter: 7, of: playing.id, from: 0)
    check("a chapter that does not exist is ignored",
          model.selection == .chapter(book: playing, index: 0))
}

print("\n=== favourites and finished ===")
do {
    func book(_ title: String, files: [String], folder: String = "/Users/a/Music/Audiobookify/X",
              created: String = "2026-09-01") -> SidecarEvent.Library.Book {
        let chapters = files.map { #"{"title":"\#($0)","seconds":60,"file":"\#($0)"}"# }
            .joined(separator: ",")
        let json = #"{"title":"\#(title)","author":"Dobšinský","folder":"\#(folder)","kind":"chapters","chapter_count":\#(files.count),"total_seconds":120,"created":"\#(created)","chapters":[\#(chapters)]}"#
        return try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(json.utf8))
    }
    let povesti = book("Povesti", files: ["01.mp3", "02.mp3"])

    check("the same book on another Mac is the same book",
          ListeningKey.book(povesti)
            == ListeningKey.book(book("Povesti", files: ["01.mp3", "02.mp3"],
                                      folder: "/Users/b/Music/Audiobookify/X")))
    check("a different book is a different book",
          ListeningKey.book(povesti) != ListeningKey.book(book("Rozprávky", files: ["01.mp3"],
                                                              folder: "/a/Rozprávky")))
    check("two untitled books do not share their marks",
          ListeningKey.book(book("Audiobook", files: ["01 Part 1.mp3"], folder: "/a/Audiobook"))
            != ListeningKey.book(book("Audiobook", files: ["01 Part 1.mp3"],
                                      folder: "/a/Audiobook (2)")))
    let stamped = try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(
        #"{"id":"7f3c","title":"Audiobook","author":"Unknown","folder":"/a/Audiobook","kind":"chapters","chapter_count":1,"total_seconds":60,"created":"x","chapters":[]}"#.utf8))
    let reusedName = try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(
        #"{"id":"a91e","title":"Audiobook","author":"Unknown","folder":"/a/Audiobook","kind":"chapters","chapter_count":1,"total_seconds":60,"created":"y","chapters":[]}"#.utf8))
    check("a book made later under a reused folder name does not inherit marks",
          ListeningKey.book(stamped) != ListeningKey.book(reusedName))
    let copied = try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(
        #"{"id":"7f3c","title":"Audiobook","author":"Unknown","folder":"/b/Renamed","kind":"chapters","chapter_count":1,"total_seconds":60,"created":"x","chapters":[]}"#.utf8))
    check("a copied or renamed folder keeps its marks", ListeningKey.book(stamped) == ListeningKey.book(copied))
    check("a book made before ids existed still has a key of its own",
          ListeningKey.book(povesti).hasPrefix("book:"))
    let long = book(String(repeating: "Prostonárodné slovenské povesti ", count: 6),
                    files: ["01.mp3"],
                    folder: "/a/" + String(repeating: "Prostonárodné slovenské povesti ", count: 6))
    check("a key fits iCloud's limit however long the title",
          ListeningKey.book(long).utf8.count <= 64)

    var record = ListeningRecord()
    check("a new book is not a favourite", !record.isFavourite)
    check("a new book is not finished", !record.isFinished(povesti))

    record = record.finishing(chapter: "01.mp3", at: 10)
    check("finishing one chapter marks that chapter", record.isFinished(chapter: "01.mp3"))
    check("but not the book while a chapter is left", !record.isFinished(povesti))
    record = record.finishing(chapter: "02.mp3", at: 11)
    check("every chapter finished is the book finished", record.isFinished(povesti))

    let unmarked = record.unfinishing(chapter: "02.mp3", at: 12)
    check("marking a chapter as not finished un-finishes the book too",
          !unmarked.isFinished(povesti) && unmarked.isFinished(chapter: "01.mp3"))

    let whole = ListeningRecord().finishingBook(povesti, at: 20)
    check("marking the whole book finishes every chapter",
          whole.isFinished(chapter: "01.mp3") && whole.isFinished(chapter: "02.mp3"))
    check("marking the whole book not finished clears every chapter",
          !whole.unfinishingBook(povesti, at: 21).isFinished(chapter: "01.mp3"))

    let loved = ListeningRecord().favouriting(true, at: 5)
    check("a book can be made a favourite", loved.isFavourite)
    check("and stops being one", !loved.favouriting(false, at: 6).isFavourite)

    let older = ListeningRecord().favouriting(true, at: 100)
    let newer = ListeningRecord().favouriting(false, at: 200)
    check("between two Macs, the later change wins", !older.merged(with: newer).isFavourite)
    check("whichever side it arrives from", !newer.merged(with: older).isFavourite)

    let macA = ListeningRecord().finishing(chapter: "03.mp3", at: 100)
    let macB = ListeningRecord().favouriting(true, at: 200)
    for merged in [macA.merged(with: macB), macB.merged(with: macA)] {
        check("one Mac's favourite does not wipe the other's listened chapter",
              merged.isFavourite && merged.isFinished(chapter: "03.mp3"))
    }
    let unmarked2 = macA.unfinishing(chapter: "03.mp3", at: 300)
    check("a later 'not listened to' from another Mac still wins",
          !macA.merged(with: unmarked2).isFinished(chapter: "03.mp3")
          && !unmarked2.merged(with: macA).isFinished(chapter: "03.mp3"))
    let tieA = ListeningRecord().favouriting(true, at: 50)
    let tieB = ListeningRecord().favouriting(false, at: 50)
    check("two Macs changing at the same moment agree on the result",
          tieA.merged(with: tieB) == tieB.merged(with: tieA))

    check("a record survives being saved and read back",
          ListeningRecord.decode(whole.encoded()) == whole)
    check("damaged saved data reads as a fresh record, not a crash",
          ListeningRecord.decode(Data("not json".utf8)) == nil)
    check("a book with no chapters is never finished",
          !ListeningRecord().finishing(chapter: "x", at: 1).isFinished(book("E", files: [])))
}

print("\n=== remembered on this Mac, shared through iCloud ===")
final class MemoryShelf: ListeningShelf {
    var values: [String: Data] = [:]
    func data(forKey key: String) -> Data? { values[key] }
    func set(_ data: Data, forKey key: String) { values[key] = data }
    var keys: [String] { Array(values.keys) }
}
MainActor.assumeIsolated {
    let json = #"{"title":"Povesti","author":"Dobšinský","folder":"/a/Povesti","kind":"chapters","chapter_count":2,"total_seconds":120,"created":"x","chapters":[{"title":"1","seconds":60,"file":"01.mp3"},{"title":"2","seconds":60,"file":"02.mp3"}]}"#
    let povesti = try! JSONDecoder().decode(SidecarEvent.Library.Book.self, from: Data(json.utf8))
    let key = ListeningKey.book(povesti)
    var clock = 1000.0
    let local = MemoryShelf(), cloud = MemoryShelf()
    let store = ListeningStore(local: local, cloud: cloud, now: { clock })

    store.setFavourite(true, for: povesti)
    check("a favourite is kept on this Mac", local.values[key] != nil)
    check("and handed to iCloud", cloud.values[key] == local.values[key])
    check("and shows straight away", store.isFavourite(povesti))

    clock += 1
    store.finished(chapter: "01.mp3", of: povesti)
    check("listening to the end marks the chapter", store.isFinished(chapter: "01.mp3", of: povesti))
    clock += 1
    store.setFinished(true, for: povesti)
    check("marking the book finishes it", store.isFinished(povesti))

    let reopened = ListeningStore(local: local, cloud: MemoryShelf(), now: { clock })
    check("everything is still there after quitting", reopened.isFinished(povesti)
          && reopened.isFavourite(povesti))

    let otherMac = ListeningRecord().favouriting(false, at: clock + 50)
    cloud.values[key] = otherMac.encoded()
    store.cloudChanged(keys: [key])
    check("a later change from another Mac arrives", !store.isFavourite(povesti))
    check("without losing what this Mac had listened to", store.isFinished(povesti))
    check("and is kept on this Mac too",
          ListeningRecord.decode(local.values[key]!).map { !$0.isFavourite } == true)
    check("and what this Mac adds is handed back to iCloud",
          ListeningRecord.decode(cloud.values[key]!)?.isFinished(povesti) == true)

    cloud.values[key] = ListeningRecord().favouriting(true, at: 1).encoded()
    store.cloudChanged(keys: [key])
    check("an older change from another Mac does not undo a newer one here",
          !store.isFavourite(povesti))

    cloud.values["book:elsewhere|x"] = Data("garbage".utf8)
    store.cloudChanged(keys: ["book:elsewhere|x"])
    check("damaged data from iCloud is ignored, not a crash", !store.isFavourite(povesti))

    let emptyCloud = MemoryShelf()
    emptyCloud.values[key] = ListeningRecord().favouriting(true, at: 99999).encoded()
    let fresh = ListeningStore(local: MemoryShelf(), cloud: emptyCloud, now: { clock })
    check("a new Mac picks up what iCloud already has", fresh.isFavourite(povesti))

    let offline = MemoryShelf()
    offline.values[key] = ListeningRecord().favouriting(true, at: 5).encoded()
    let lateCloud = MemoryShelf()
    _ = ListeningStore(local: offline, cloud: lateCloud, now: { clock })
    check("what was kept before iCloud was on is handed to it at launch",
          lateCloud.values[key] != nil)

    let newerApp = MemoryShelf()
    newerApp.values[key] = Data(#"{"a format":"from a newer version"}"#.utf8)
    _ = ListeningStore(local: offline, cloud: newerApp, now: { clock })
    check("iCloud data this version cannot read is left alone, not overwritten",
          newerApp.values[key] == Data(#"{"a format":"from a newer version"}"#.utf8))
}

check("installation check does not crash",
      Sharing.isLocalSendInstalled == Sharing.isLocalSendInstalled)

print("\n=== the library in iCloud ===")
do {
    let kitBook = LibraryBook(stableID: "abc", title: "Povesti", author: "A", folder: URL(fileURLWithPath: "/x/Povesti"),
                              kind: "chapters", chapterCount: 2, totalSeconds: 120, created: "2026-09-29T07:00:00+00:00",
                              chapters: [LibraryChapter(title: "Úvod", seconds: 60, file: "01 Úvod.m4a"),
                                         LibraryChapter(title: "Soľ", seconds: 60, file: "02 Soľ.m4a")])
    let mac = MacLibrary.book(kitBook)
    check("a kit book is the same book on the Mac", ListeningKey.book(mac) == ListeningKey.book(kitBook))
    check("with its chapters and files", mac.chapters.map(\.file) == ["01 Úvod.m4a", "02 Soľ.m4a"])
    check("and its folder", mac.folder == "/x/Povesti")

    let old = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let cloud = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    try! FileManager.default.createDirectory(at: old.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
    try! Data().write(to: old.appendingPathComponent("Povesti/01 A.mp3"))
    let first = MacLibrary.moveIn(from: old, to: .cloud(cloud), defaults: defaults)
    check("the Mac's books move into iCloud once, and it says so", first == Wording.movedToICloud)
    check("the book is there", LibraryListing.list(cloud).count == 1)
    check("and it is not said again", MacLibrary.moveIn(from: old, to: .cloud(cloud), defaults: defaults) == nil)
    check("without iCloud nothing moves and it says so once",
          MacLibrary.moveIn(from: old, to: .onDevice(old), defaults: UserDefaults(suiteName: UUID().uuidString)!) == Wording.iCloudOffMac)
}

print("\n=== a finished book never stays in staging ===")
do {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let staging = root.appendingPathComponent("Staging"), music = root.appendingPathComponent("Music")
    let cloud = root.appendingPathComponent("Cloud")
    try! FileManager.default.createDirectory(at: staging.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
    try! Data().write(to: staging.appendingPathComponent("Povesti/01 A.mp3"))
    try! FileManager.default.createDirectory(at: staging.appendingPathComponent(".Iná-7-working"), withIntermediateDirectories: true)
    try! Data().write(to: staging.appendingPathComponent(".Iná-7-working/001.wav"))
    _ = MacLibrary.open(location: .cloud(cloud), music: music, staging: staging,
                        defaults: UserDefaults(suiteName: UUID().uuidString)!)
    check("a book the app never moved is published at launch", LibraryListing.list(cloud).map(\.title) == ["Povesti"])
    check("a conversion still being written stays where it is",
          FileManager.default.fileExists(atPath: staging.appendingPathComponent(".Iná-7-working/001.wav").path))
}

print("\n=== a joined book's chapters on the Mac ===")

MainActor.assumeIsolated {
    let file = "Povesti.m4b"
    let joined = LibraryBook(stableID: "j1", title: "Povesti", author: "A", folder: URL(fileURLWithPath: "/x/Povesti"),
                             kind: "single", chapterCount: 2, totalSeconds: 120, created: "2026-09-29T07:00:00+00:00",
                             chapters: [LibraryChapter(title: "Povesti", seconds: 120, file: file)],
                             cover: URL(fileURLWithPath: "/x/Povesti/cover.jpg"),
                             playableChapters: [LibraryChapter(title: "Úvod", seconds: 60, file: file),
                                                LibraryChapter(title: "Soľ", seconds: 60, file: file)])
    let mac = MacLibrary.book(joined)
    check("a joined book keeps its one file", mac.chapters.map(\.file) == [file])
    check("and the chapters inside it", mac.playableChapters.map(\.title) == ["Úvod", "Soľ"])
    check("so it can be opened up", mac.hasChaptersToShow)
    check("and its cover comes along", mac.cover?.lastPathComponent == "cover.jpg")

    let model = ConversionModel()
    model.choose(mac)
    check("opening it lands on its first chapter", model.selection == .chapter(book: mac, index: 0))
    model.selection = .chapter(book: mac, index: 1)
    check("a chapter page shows the chapter inside the file", model.selectedChapter?.title == "Soľ")
    model.follow(playingChapter: 0, of: mac.id, from: 1)
    check("and follows what is playing inside the file", model.selection == .chapter(book: mac, index: 0))

    let decoded = oneFile
    check("a book from the converter's listing has its files as its chapters",
          decoded.playableChapters == decoded.chapters && decoded.cover == nil)
}

print("\n=== the cover in the player bar ===")

do {
    let folder = URL(fileURLWithPath: "/library/Povesti")
    check("a book with no cover file has none",
          BookCover.file(in: folder, exists: { _ in false }) == nil)
    check("a png cover is found",
          BookCover.file(in: folder, exists: { $0.hasSuffix("cover.png") })?.lastPathComponent == "cover.png")
    check("with both, the jpg wins, as on the iPhone",
          BookCover.file(in: folder, exists: { _ in true })?.lastPathComponent == "cover.jpg")
}

print("\n=== the player bar ===")

do {
    check("silent shows a speaker crossed out", Playbar.volumeSymbol(0) == "speaker.slash.fill")
    check("quiet shows one wave", Playbar.volumeSymbol(0.2) == "speaker.wave.1.fill")
    check("middling shows two", Playbar.volumeSymbol(0.5) == "speaker.wave.2.fill")
    check("loud shows three", Playbar.volumeSymbol(1) == "speaker.wave.3.fill")

    check("under the title, who wrote it and the chapter playing",
          Playbar.subtitle(author: "Pavol Dobšinský", chapter: "Soľ", book: "Povesti")
          == "Pavol Dobšinský · Soľ")
    check("an author nobody knows is left out",
          Playbar.subtitle(author: "Unknown", chapter: "Soľ", book: "Povesti") == "Soľ"
          && Playbar.subtitle(author: "", chapter: "Soľ", book: "Povesti") == "Soľ")
    check("a chapter named like the book is not said twice",
          Playbar.subtitle(author: "Pavol Dobšinský", chapter: "Povesti", book: "Povesti")
          == "Pavol Dobšinský")
    check("with neither, nothing is under the title",
          Playbar.subtitle(author: "Unknown", chapter: nil, book: "Povesti") == nil)

    check("a click halfway along lands halfway through",
          Playbar.seconds(atX: 50, width: 100, length: 600) == 300)
    check("past either end stays inside the chapter",
          Playbar.seconds(atX: -10, width: 100, length: 600) == 0
          && Playbar.seconds(atX: 140, width: 100, length: 600) == 600)
    check("a line with no width goes nowhere", Playbar.seconds(atX: 5, width: 0, length: 600) == 0)
    check("the line shows how far along", Playbar.fraction(elapsed: 150, length: 600) == 0.25)
    check("and never runs past its end, or before a length is known",
          Playbar.fraction(elapsed: 700, length: 600) == 1 && Playbar.fraction(elapsed: 5, length: 0) == 0)

    let folder = URL(fileURLWithPath: "/x/Kniha")
    let queue = PlaybackQueue(marks: (0..<3).map {
        PlaybackQueue.Mark(file: folder.appendingPathComponent("0\($0).mp3"), start: 0, title: "K\($0)")
    }, current: 1)
    check("the chapter list is offered for a book of chapters", Playbar.showsChapters(queue))
    check("but not for one long chapter",
          !Playbar.showsChapters(PlaybackQueue(marks: [queue.marks[0]], current: 0)))
    check("next is offered before the last chapter", Playbar.canGoNext(queue))
    check("but not on it", !Playbar.canGoNext(queue.moved(to: 2)))
    check("the favourite item says what it will do",
          Playbar.favouriteAction(isFavourite: false) == ChapterActions.addFavourite
          && Playbar.favouriteAction(isFavourite: true) == ChapterActions.removeFavourite)
}

print("\n=== choosing a voice ===")

func freshDefaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }
do {
    check("first time is Natural",
          VoiceMemory(defaults: freshDefaults()).choice(for: .slovak, offered: [.natural, .quick]) == .natural)
    let memory = VoiceMemory(defaults: freshDefaults())
    memory.set(.expressive, for: .english)
    check("remembered for English",
          memory.choice(for: .english, offered: [.natural, .quick, .expressive]) == .expressive)
    check("Slovak keeps its own", memory.choice(for: .slovak, offered: [.natural, .quick]) == .natural)
    memory.set(.expressive, for: .slovak)
    check("a voice not offered falls back to Natural",
          memory.choice(for: .slovak, offered: [.natural, .quick]) == .natural)
    memory.set(.quick, for: .english)
    check("Quick is remembered", memory.choice(for: .english, offered: [.natural, .quick, .expressive]) == .quick)
    check("the key is per language", memory.defaults.string(forKey: "voice.en") == "quick")

    if case .estimate(let voice, let seconds, let measured, let reason, let id)? =
        decode(#"{"event":"estimate","voice":"natural","work_seconds":16200,"measured":true,"reason":"measured","id":"r1"}"#) {
        check("estimate decodes", voice == "natural" && seconds == 16200 && measured && reason == "measured" && id == "r1")
    } else { check("estimate decodes", false) }
    if case .estimate(_, _, let measured, let reason, let id)? =
        decode(#"{"event":"estimate","voice":"quick","work_seconds":90.5,"measured":false,"reason":"not_installed"}"#) {
        check("an estimate without an id still decodes", !measured && reason == "not_installed" && id == nil)
    } else { check("estimate without id decodes", false) }

    let statusJSON = #"{"event":"status","installed":["sk"],"ready":{"sk":true},"voices":{"sk":[{"voice":"natural","installed":false,"download_mb":3000},{"voice":"quick","installed":true,"download_mb":0}],"en":[{"voice":"natural","installed":false,"download_mb":353},{"voice":"quick","installed":true,"download_mb":63},{"voice":"expressive","installed":false,"download_mb":3000}]}}"#
    if case .status(let status)? = decode(statusJSON) {
        check("the Slovak voices come in the order sent", status.voices[.slovak]?.map(\.choice) == [.natural, .quick])
        check("the English voices come in the order sent",
              status.voices[.english]?.map(\.choice) == [.natural, .quick, .expressive])
        check("installed and size decode",
              status.voices[.english]?[0].installed == false && status.voices[.english]?[0].downloadMB == 353
              && status.voices[.slovak]?[1].installed == true)
    } else { check("status with voices decodes", false) }
    if case .status(let status)? = decode(#"{"event":"status","installed":[],"ready":{}}"#) {
        check("an older status has no voices", status.voices.isEmpty)
    } else { check("older status decodes", false) }

    check("clock time", Phrasing.readyAround(seconds: 16200, now: voiceNoon, calendar: .current) == "ready around 18:40")
    check("past midnight says tomorrow",
          Phrasing.readyAround(seconds: 11 * 3600, now: voiceNoon, calendar: .current) == "ready tomorrow around 1:10")
    var englishCalendar = Calendar(identifier: .gregorian)
    englishCalendar.locale = Locale(identifier: "en_US")
    check("later today has only a clock",
          Phrasing.readyAround(seconds: 3600, now: voiceNoon, calendar: englishCalendar) == "ready around 15:10")
    check("tomorrow says tomorrow with a clock",
          Phrasing.readyAround(seconds: 20 * 3600, now: voiceNoon, calendar: englishCalendar) == "ready tomorrow around 10:10")
    check("three days away names the day, without a clock",
          Phrasing.readyAround(seconds: 3 * 24 * 3600, now: voiceNoon, calendar: englishCalendar) == "ready on Monday")
    var slovakCalendar = Calendar(identifier: .gregorian)
    slovakCalendar.locale = Locale(identifier: "sk_SK")
    check("the day is named in the calendar's language",
          Phrasing.readyAround(seconds: 3 * 24 * 3600, now: voiceNoon, calendar: slovakCalendar)
          == "ready on \(slovakCalendar.weekdaySymbols[1])")
    print("  humanise(16200) = \(Estimate.humanise(16200))")
    check("Natural cost line",
          voiceCostLines[0] == "This book: about 4 hours and 30 minutes · ready around 18:40")
    check("not installed says the exact time comes later",
          voiceCostLines[1] == "This book: about 4 hours and 30 minutes · ready around 18:40. Exact time after the download.")
    check("a failed test is a plain guess", voiceCostLines[2] == "This book: about 10 minutes · ready around 14:20")
    check("while a Natural book runs the estimate is a plain about line",
          VoiceChoice.natural.costLine(workSeconds: 16200, measured: false, reason: "busy", now: voiceNoon, calendar: .current)
          == "This book: about 4 hours and 30 minutes · ready around 18:40")
    check("short work is said plainly",
          VoiceChoice.quick.costLine(workSeconds: 20, measured: true, reason: "measured", now: voiceNoon, calendar: .current)
          == "This book: less than a minute · ready around 14:10")
    check("over an hour asks to leave the Mac on", VoiceText.needsPower(workSeconds: 3601))
    check("an hour or less does not", !VoiceText.needsPower(workSeconds: 3600))
    check("3 GB", Phrasing.size(megabytes: 3000) == "3 GB")
    check("350 MB", Phrasing.size(megabytes: 353) == "350 MB")
    check("60 MB", Phrasing.size(megabytes: 63) == "60 MB")
    check("1.5 GB", Phrasing.size(megabytes: 1500) == "1.5 GB")
    check("the Listen file", VoiceText.listenFile(.natural, .slovak) == "natural-sk")

    MainActor.assumeIsolated {
    let model = ConversionModel()
    model.voiceMemory = VoiceMemory(defaults: freshDefaults())
    model.receiveForTesting(decode(statusJSON)!)
    model.spokenLanguage = .slovak
    check("the model offers what the sidecar sent", model.offered == [.natural, .quick])
    check("the model starts on Natural", model.voice == .natural)
    check("Natural is not installed", model.offer(for: .natural)?.installed == false)
    model.spokenLanguage = .english
    check("English offers three", model.offered == [.natural, .quick, .expressive])
    let est = #"{"event":"estimate","voice":"natural","work_seconds":100,"measured":true,"reason":"measured","id":"%@"}"#
    model.receiveForTesting(decode(String(format: est, "stale"))!)
    check("an answer to no request is ignored", model.estimates.isEmpty)
    model.beginEstimatesForTesting(id: "r2")
    model.receiveForTesting(decode(String(format: est, "r1"))!)
    check("an answer to an older request is ignored", model.estimates.isEmpty)
    model.receiveForTesting(decode(String(format: est, "r2"))!)
    check("the latest answer is kept", model.estimates[.natural] == VoiceEstimate(seconds: 100, measured: true, reason: "measured"))
    model.beginEstimatesForTesting(id: "r3")
    check("a new request clears the old answers", model.estimates.isEmpty)
    model.receiveForTesting(decode(#"{"event":"estimate_error","id":"r2","message":"x"}"#)!)
    check("a failure for an older request is ignored", !model.estimateFailed)
    model.receiveForTesting(decode(#"{"event":"estimate_error","id":"r3","message":"x"}"#)!)
    check("an estimate failure is kept for the cards", model.estimateFailed)
    if case .problem = model.screen { check("an estimate failure never replaces her screen", false) }
    else { check("an estimate failure never replaces her screen", true) }
    model.beginEstimatesForTesting(id: "r4")
    check("a new request clears the failure", !model.estimateFailed)
    }
}

print("=== the phone's books, made on the Mac ===")

MainActor.assumeIsolated {
    let fm = FileManager.default
    let library = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let staging = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    func ask(_ id: String, chapters: [Int]? = nil, speed: String = "normal") -> (URL, HandOffRequest) {
        let folder = HandOff.folder(for: id, in: library)
        try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try! Data("# Kniha".utf8).write(to: folder.appendingPathComponent("kniha.md"))
        let request = HandOffRequest(id: id, file: "kniha.md", chapters: chapters, language: "sk", speed: speed,
                                     singleFile: true, requestedAt: 1)
        try! HandOff.write(request, named: HandOff.requestFile, in: folder)
        return (folder, request)
    }
    let (folder, request) = ask("abc", chapters: [0], speed: "slower")

    var submitted: [(id: String, book: URL, request: HandOffRequest)] = []
    var cancelled: [String] = []
    let watcher = FolderRequestWatcher(library: library)
    let phone = PhoneRequests(library: library, staging: staging, watcher: watcher,
                              submit: { submitted.append(($0, $1, $2)) }, cancel: { cancelled.append($0) },
                              now: { Date(timeIntervalSince1970: 500) })
    phone.start()

    check("a request is claimed", HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder)?.updatedAt == 500)
    check("it is made with her choices", submitted.first?.request == request && submitted.first?.id == "abc")
    check("from a copy of its own", submitted.first.map { $0.book.path.hasPrefix(staging.path) } == true)
    check("its job says From iPhone", phone.isFromPhone("abc"))
    watcher.refresh()
    check("a request is made once", submitted.count == 1)

    phone.progress("abc", fraction: 0.4)
    phone.renewClaims()
    check("the claim carries how far", HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder)?.fraction == 0.4)

    phone.failed("abc", message: "m", suggestion: "s")
    check("a failure is written for the phone",
          HandOff.read(HandOffFailure.self, named: HandOff.failedFile, in: folder) == HandOffFailure(message: "m", suggestion: "s"))
    watcher.refresh()
    check("a failed request is not taken again", submitted.count == 1)

    let (other, _) = ask("def")
    watcher.refresh()
    try! fm.removeItem(at: other)
    watcher.refresh()
    check("a request the phone took back is stopped here", cancelled == ["def"])

    let (done, _) = ask("ghi")
    watcher.refresh()
    phone.finished("ghi")
    check("a finished request's folder is removed", !fm.fileExists(atPath: done.path))

    let (stopped, _) = ask("jkl")
    watcher.refresh()
    phone.stoppedHere("jkl")
    check("stopping a phone's book on the Mac writes failed.json",
          HandOff.read(HandOffFailure.self, named: HandOff.failedFile, in: stopped)?.message == Wording.stoppedOnMac)
    check("a book of the Mac's own is not from the phone", !phone.isFromPhone("job-1"))

    // The converter stopped: the Mac lets go, its claims go stale, and the phone takes the books back.
    var clock = 1_000.0
    let quiet = FolderRequestWatcher(library: library)
    let dropping = PhoneRequests(library: library, staging: staging, watcher: quiet, submit: { _, _, _ in },
                                 cancel: { _ in }, now: { Date(timeIntervalSince1970: clock) })
    let (left, _) = ask("mno")
    dropping.start()
    check("taken before the converter stops", dropping.isFromPhone("mno"))
    dropping.letGoAll()
    clock = 2_000
    dropping.renewClaims()
    quiet.refresh()
    check("a book let go is no longer renewed",
          HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: left)?.updatedAt == 1_000)
    check("nor claimed again", !dropping.isFromPhone("mno"))
    check("the phone is told to make it itself", fm.fileExists(atPath: left.appendingPathComponent(HandOff.returnedFile).path))
    _ = ask("pqr")
    quiet.refresh()
    dropping.letGo("pqr")
    quiet.refresh()
    check("one book let go is not claimed again", !dropping.isFromPhone("pqr"))

    // Seen on the Mac: the phone took the book back, iCloud removed its files, the folder stayed with the claim.
    var stops: [String] = []
    let left2 = FolderRequestWatcher(library: library)
    let orphaned = PhoneRequests(library: library, staging: staging, watcher: left2, submit: { _, _, _ in },
                                 cancel: { stops.append($0) }, now: { Date(timeIntervalSince1970: 500) })
    let (husk, _) = ask("stu")
    orphaned.start()
    try! fm.removeItem(at: husk.appendingPathComponent(HandOff.requestFile))
    try! fm.removeItem(at: husk.appendingPathComponent("kniha.md"))
    left2.refresh()
    check("a request whose files are gone is stopped here", stops.contains("stu"))
    check("and its leftover folder is cleared", !fm.fileExists(atPath: husk.path))
}

print("=== the Mac's voices, told to the phone ===")
if case .status(let status)? = decode(#"{"event":"status","installed":[],"ready":{"sk":true},"voices":{"en":[{"voice":"natural","installed":true,"download_mb":353},{"voice":"quick","installed":true,"download_mb":63},{"voice":"expressive","installed":false,"download_mb":3000}],"sk":[{"voice":"natural","installed":false,"download_mb":3000},{"voice":"quick","installed":true,"download_mb":63}]},"paces":{"natural-en":0.012}}"#) {
    check("the status carries the Mac's paces", status.paces == ["natural-en": 0.012])
    let report = MacVoicesReport.make(status)
    check("an installed voice with a pace", report["natural-en"] == MacVoice(installed: true, secondsPerCharacter: 0.012))
    check("a voice not installed yet", report["expressive-en"] == MacVoice(installed: false, secondsPerCharacter: nil))
    check("every offered voice is listed", report.count == 5)
} else { check("status with paces decodes", false) }
if case .status(let old)? = decode(#"{"event":"status","installed":[],"ready":{"sk":true}}"#) {
    check("an older converter sends no paces", old.paces.isEmpty)
} else { check("an older status decodes", false) }

print("=== what follows a status ===")
check("the first ready status checks for updates", ConversionModel.afterStatus(voicesReady: true, checkedUpdates: false) == .checkForUpdates)
check("a later status, asked for a new pace, does not reach the network",
      ConversionModel.afterStatus(voicesReady: true, checkedUpdates: true) == .nothing)
check("no voice ready yet fetches one", ConversionModel.afterStatus(voicesReady: false, checkedUpdates: false) == .prepareVoices)

print("\n\(failures == 0 ? "ALL PASSED" : "\(failures) FAILURES")")
exit(failures == 0 ? 0 : 1)
