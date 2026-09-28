# Working rules

How to change this codebase. Project facts and architecture are in
**[CLAUDE.md](CLAUDE.md)**.

These rules are not generic. Every one of them exists because something here
went wrong without it, and the examples are real bugs from this repository.

---

## 1. Test-driven development

**Write the failing test first. Watch it fail. Then make it pass.**

The order matters because a test written after the code tends to assert what
the code does, not what it should do. A test that has never failed has proven
nothing.

```bash
cd cli && .venv/bin/python -m pytest tests/test_language.py -q   # RED
# ...implement...
cd cli && .venv/bin/python -m pytest tests/test_language.py -q   # GREEN
cd cli && .venv/bin/python -m pytest tests -q                    # nothing else broke
```

**Confirm it failed for the right reason.** A test that fails with `ImportError`
has not tested your logic. Read the failure before fixing it.

### This is not ceremony here — it works

- The `café` bug: a test asserting English text stays English **failed on the
  first run**, revealing that any English book containing an accented loanword
  would be read in a Slovak voice. Nobody would have noticed until a listener
  did.
- The Markdown chapter threshold: the test failure looked like a bad fixture.
  It was — *and* the threshold was genuinely wrong, swallowing legitimate
  192-character chapters. Investigating a "bad test" found a real defect.

**When a test fails, the test might be right.** Investigate before adjusting it.

### When TDD does not apply

Be honest rather than performative. Skip the red-green cycle for:

- documentation, comments, READMEs
- packaging scripts, build configuration
- pure exploration (spike it, then throw it away and TDD the real thing)

Everything else — parsing, detection, chunking, protocol handling, formatting,
error paths — gets a test first.

---

## 2. What to test

### Test behaviour, not implementation

```python
# Good: survives a rewrite of the internals.
def test_slovak_without_any_diacritics_is_still_detected():
    assert detect_language("Bol raz jeden mlady muz a ten sa vybral...") == SLOVAK

# Bad: breaks when you rename a helper, proves nothing about correctness.
def test_detect_calls_counter():
    ...
```

### Name the test after the behaviour

Read the test list aloud; it should describe the system.

```
test_a_single_quoted_slovak_word_does_not_flip_english
test_offline_mode_refuses_to_reach_for_the_network
test_a_failed_download_leaves_nothing_half_written
test_code_blocks_are_not_read_aloud
```

Not `test_detect_1`, `test_voices`, `test_edge_case`.

### Test the boundary, not the middle

`analyse_pages` is tested at `threshold - 1` and `threshold + 1`, not at 0 and
10,000. Bugs live at edges.

### Test the failure paths

Every error path a user can reach has a test asserting **both** that it raises
and that the message is plain language with a suggestion. A silent wrong answer
is worse than a crash.

### Pure functions exist so they can be tested

If logic is hard to test, that is a design signal, not a testing problem.
Extract it. `estimate.Progress`, `pdf.analyse_pages`, `language.detect_language`
and `markdown.chapter_level` are all pure precisely so they can be tested
without a subprocess, a model, or a file.

---

## 3. End-to-end tests

Unit tests do not catch integration bugs. This project's worst bugs were all at
boundaries, and all invisible to unit tests.

### Drive real processes, not mocks

`tests/test_sidecar.py` spawns an actual subprocess and talks JSON over real
pipes. Mocking that boundary would skip exactly what breaks: line buffering,
flushing, partial reads, and staying alive after an error.

### Verify the artefact, not the return code

"It said done" is not evidence. Check the file:

```bash
ffprobe -v error -show_entries stream=codec_name,channels,sample_rate ... out.mp3
ffprobe -v error -show_chapters ... out.m4b
ffmpeg -i out.mp3 -af ebur128 -f null -    # actual loudness
```

### Test the shipped artefact, not the dev tree

Both packaging bugs — espeak's path limit and the broken code signature — were
invisible until the bundled app ran. Before claiming a release works:

```bash
env -i HOME="$HOME" PATH="<bundle>/Contents/Resources/ffmpeg:/usr/bin:/bin" \
    "<bundle>/Contents/Resources/sidecar/bin/python3" -m audiobookify.sidecar
```

`env -i` is the point: it proves nothing leaks in from your shell.

### Prove negative claims

"It works offline" is a claim about what does *not* happen. Prove it:

```bash
env HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 ... <command>
```

---

## 4. Modular design

### One module, one job

Every file in `cli/audiobookify/` is under 400 lines and named for what it does.
If you cannot name a module in one noun, it is doing two things.

### Every parser returns the same shape

EPUB, PDF and Markdown all produce a `Book`. Adding a format means adding one
`extract_*` function and one line in two dispatchers — not touching synthesis,
audio or the UI.

### Extract shared logic on the second use, not the first

Markdown needed HTML-to-prose extraction that EPUB already had. That became
`htmltext.py`, used by both. One tested path beats two similar ones.

Do not abstract on the first use. Duplication is cheaper than the wrong
abstraction.

### Dependencies point one way

```
cli → nothing app-specific.     The converter must run headless.
app → the sidecar protocol.     The app owns no logic.
```

The Swift app never parses a book, never picks a voice, never touches ffmpeg. If
you find yourself adding logic to Swift, it probably belongs in Python where it
can be tested.

### Justify every dependency

`markdown-it-py` earned its place: MIT, 0.46 MB, one transitive dep, and it
replaced a parser we would otherwise hand-roll badly. `ebooklib` was rejected
outright — AGPL. Check licence, size, and transitive deps **before** adding.

---

## 5. Readability

### Comments explain *why*, never *what*

The code says what. Only a comment can say why.

```python
# Good — the reader cannot recover this from the code:
# espeak-ng stores its data directory in a fixed 160-byte buffer. Hand it a
# longer path and it silently falls back to a path compiled into the wheel.

# Useless:
# Set the espeak data directory
```

**A surprising line without a comment is a bug waiting to be "cleaned up" by
someone who does not know why it is there.**

### Name things as a person would say them

`resolve_espeak_data_dir`, `repair_slovak`, `shareableItem`, `voice_for_language`.
Not `process`, `handle`, `doWork`, `mgr`.

### Prefer a shape a reader can hold in their head

Small functions, early returns, no nesting past three levels. If a function
needs a comment to explain its *structure*, restructure it.

### Never write a number you have not measured

A comment claiming 97.8% accuracy was written before measuring. The real figure
was 94.16%. If you state a number in code, a comment, or a README, it comes from
a run you just did.

---

## 6. User-facing text

The reader is non-technical. This is enforced by a test, not just intended.

- No file paths, model names, voice IDs, language codes, library names.
- Every error: what happened, then what to do. Both in plain words.
- Coarse over precise: "About 3 minutes left", never "3:47". False precision
  invites watching a number that is a guess.
- Say nothing rather than something wrong: no time estimate is shown until
  enough work has happened to make an honest one.
- Present a decision already made, with a way to correct it — not a question.
  *"This book is in: Slovak"* + *"Change this if it doesn't sound right."*

---

## 7. Before saying it works

```bash
cd cli && .venv/bin/python -m pytest tests -q      # 425 passing
cd app && ./run-tests.sh                            # 285 assertions
cd app && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify \
    -configuration Debug -derivedDataPath build build
```

Then:

- [ ] the new test failed before the fix, for the right reason
- [ ] the whole suite passes, not just the new file
- [ ] plain-language message and suggestion on every reachable error
- [ ] any number quoted came from a run just performed
- [ ] touched packaging? tested the **bundled** app, not the dev tree
- [ ] `codesign --verify --deep --strict` still passes

**Report what actually happened.** If something is unverified, say so and say
why. "The UI was not verified by clicking, because this terminal has no
screen-recording permission" is a useful sentence. Silence is not.

---

## 8. Habits that caused real bugs here

| Habit | What it cost |
|---|---|
| Writing a number before measuring | A false 97.8% accuracy claim in a comment |
| Trusting a search summary | "Kokoro supports Slovak" — it does not |
| Assuming a default works everywhere | espeak's path limit; no audio in the bundle |
| Testing only in the dev tree | Code signature broken on first run |
| Treating a test failure as a bad test | Nearly missed a real threshold bug |
| Relative paths near a subprocess | ffmpeg concat resolved them against a temp dir |
| A single character deciding something | One `ď` sent an English book to the Slovak voice |

When something looks fine, ask what would have to be true for it to be broken —
then go and check that specific thing.
