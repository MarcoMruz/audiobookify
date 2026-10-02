# Phase 4 — packaging, signing, notarising

```bash
./build-release.sh                     # team-signed (Apple Development), with iCloud; runs on Macs registered to the team
SIGN_IDENTITY=- ./build-release.sh     # ad-hoc: no iCloud, structure check only
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build-release.sh
./notarize.sh ../dist/Audiobookify.dmg # needs AC_KEYCHAIN_PROFILE
```

Result: `dist/Audiobookify.dmg` — **353 MB**, containing a **1.1 GB** app (1174 MB)
that needs nothing installed on the target Mac. Measured 2026-10-02, with the
Natural voice's engine (torch) inside; the voices themselves download on first use.

The build leaves the app in `app/build-release/Build/Products/Release/`. To test it,
`ditto` it to `dist/Audiobookify.app` and run it from there.

The disk image holds **the app and an Applications shortcut, and nothing else**.
No installer script, no readme. That is the pattern every Mac user already
recognises, and anything extra — especially a script that opens a Terminal —
reads as untrustworthy, which is the opposite of what an installer should do.

The drag is also load-bearing technically: macOS *translocates* a quarantined
app launched from where it was downloaded, running it from a randomised
read-only path that breaks the converter's relative paths. Moving the app in
Finder is precisely what tells macOS not to do that.

| Step | Script |
|---|---|
| 1. Build the app | `xcodebuild`, inside `build-release.sh` |
| 2. Bundle Python + converter | `bundle-sidecar.sh` |
| 3. Bundle ffmpeg + its libraries | `bundle-ffmpeg.sh` |
| 4. Sign every nested binary, then the app | `sign.sh` |
| 5. Build the disk image | `build-dmg.sh` |
| 6. Notarise and staple | `notarize.sh` |

---

## What is actually inside the app

| Component | Version | Licence | Why it's there |
|---|---|---|---|
| **CPython** (python-build-standalone) | 3.12.13 | PSF-2.0 | Runs the converter. Relocatable, so it can just be copied in. |
| **piper-tts** | 1.7.0 | **GPL-3.0-or-later** | Speech synthesis. |
| **espeak-ng** (inside the piper wheel) | bundled | **GPL-3.0-or-later** | Turns Slovak text into phonemes. |
| **sk_SK-lili-medium** voice | — | model trained on a **CC0** dataset | The Slovak voice. Downloaded on first run, not bundled. |
| **onnxruntime** | 1.30.0 | MIT | Runs the Piper and Kokoro voice models. |
| **kokoro-onnx** | 0.6.1 | MIT | English Natural voice. |
| **Kokoro-82M** weights (`kokoro-v1.0.onnx`, `voices-v1.0.bin`) | v1.0 | Apache-2.0 | English Natural. Downloaded on first use (353 MB), not bundled. |
| **espeakng-loader** | 0.2.4 | wheel declares none; carries espeak-ng (GPL-3.0-or-later) | Kokoro's phonemiser; data is read from the short-path copy. |
| **omnivoice** | 0.2.1 | Apache-2.0 (code) | Slovak Natural and English Expressive. Installed `--no-deps`: its gradio, tensorboardx and webdataset are demo/training only. |
| **OmniVoice** weights (`k2-fsa/OmniVoice`) | rev `c5fdb5c` | **CC-BY-NC** | Downloaded on first Natural Slovak or Expressive book (about 3 GB), not bundled. Non-commercial only, which this project is. |
| **torch** / **torchaudio** | 2.8.0 / 2.8.0 | BSD-3-Clause / BSD-2-Clause | Runs OmniVoice on the GPU (MPS). Pinned: newer builds segfault while loading on macOS. |
| **transformers** | 5.3.0 | Apache-2.0 | OmniVoice's model code. Pinned with torch. |
| **accelerate** · **librosa** · **pydub** | 1.15.0 · 1.0.0 · 0.25.1 | Apache-2.0 · ISC · MIT | What OmniVoice inference imports. librosa brings numba/llvmlite (BSD), scipy and scikit-learn (BSD-3). |
| **numpy** | 2.5.2 | BSD-3-Clause | Audio arrays. |
| **lxml** | 6.1.2 | BSD-3-Clause | EPUB parsing. |
| **pypdf** | 6.16.1 | BSD-3-Clause | PDF text extraction. |
| **markdown-it-py** | 4.2.0 | MIT | Markdown parsing. |
| **mdurl** | 0.1.2 | MIT | Required by markdown-it-py. |
| **pyobjc** | 12.2.2 | MIT | Vision OCR and Core Graphics. |
| **ffmpeg + ffprobe** | 8.1.1 | **GPL-3.0** (see below) | Loudness, MP3/AAC encoding, M4B chapters. |

### ffmpeg's bundled libraries

17 shared libraries travel with ffmpeg:

`libavcodec` `libavdevice` `libavfilter` `libavformat` `libavutil`
`libswresample` `libswscale` — LGPL-2.1+ core, **but see the build flags**
`libmp3lame` (LGPL-2.1) · `libopus` (BSD-3) · `libdav1d` (BSD-2) ·
`libSvtAv1Enc` (BSD-3) · `libvpx` (BSD-3) · `libvmaf` (BSD-2) ·
`libssl` `libcrypto` (Apache-2.0) · **`libx264` (GPL-2.0+)** ·
**`libx265` (GPL-2.0+)**

The bundled ffmpeg reports `--enable-gpl --enable-version3 --enable-libx264
--enable-libx265`, which makes **the whole ffmpeg binary GPL-3.0**.

Under the earlier closed, commercial plan this was a blocker and the fix was an
LGPL rebuild. **This project is open source, non-commercial and GPL-3.0, so no
rebuild is needed** — GPL ffmpeg can be shipped as-is.

If it is ever worth slimming down: `x264` and `x265` are H.264/H.265 *video*
encoders that an audiobook app never invokes. Rebuilding ffmpeg without
`--enable-gpl`, `--enable-libx264` and `--enable-libx265`, keeping
`--enable-libmp3lame`, would produce an LGPL-2.1 binary and save roughly 12 MB.
Optional, not required.

### The licence this project must carry

`piper-tts` and `espeak-ng` are GPL-3.0-or-later and are linked into the running
process. **The app must therefore be released under GPL-3.0-or-later**, which
`LICENSE` at the repository root already is.

The practical consequence, stated plainly: this codebase cannot later be closed
or sold without replacing the speech engine.

---

## Two bugs that only exist in a packaged build

Both were found by running the bundled app, and neither can reproduce in
development. They are the reason this pipeline is scripted rather than done by
hand.

### 1. espeak-ng silently stops working when the path is too long

espeak-ng keeps its data directory in a **fixed 160-byte buffer**. Give it
anything longer and it does not fail loudly — it falls back to the absolute path
compiled into the library on whatever CI machine built the wheel, cannot find
its phoneme tables there, prints one line to stderr, and produces **no audio at
all**.

The natural location inside the bundle is 171 characters:

```
…/Audiobookify.app/Contents/Resources/sidecar/lib/python3.12/site-packages/piper/espeak-ng-data
```

Measured: 171 characters failed, 96 worked, 8 worked.

**Fix:** `bundle-sidecar.sh` places a second, shallow copy at
`Contents/Resources/espeak-ng-data`, and `synth.resolve_espeak_data_dir()`
prefers whichever candidate is under 150 characters — mirroring the data to a
short path as a last resort if the user has installed the app somewhere very
deep. Pinned by tests in `cli/tests/test_synth.py`.

### 2. Python broke its own code signature on first run

Importing a module writes `__pycache__/*.pyc` next to it. Inside a signed
bundle that adds files to a sealed resource directory, and macOS then reports
**"a sealed resource is missing or invalid"** — the app is signed on Monday and
refuses to launch on Tuesday.

**Fix:** bytecode is pre-compiled *before* signing, so the `.pyc` files are part
of the seal, and the sidecar runs with `PYTHONDONTWRITEBYTECODE=1` so nothing
new is written. Verified: a full conversion now leaves
`codesign --verify --deep --strict` passing.

---

## Signing

Order is not negotiable. Signatures nest, so everything inside must be signed
**before** the thing containing it. Signing the `.app` first and its libraries
afterwards silently invalidates the outer signature.

`sign.sh` walks the bundle deepest-first, signs each Mach-O individually, then
signs the app. **613 nested binaries** are signed this way (2026-10-02), including
all 11 Mach-O files under `site-packages/torch` (8 `.so`/`.dylib` and 3 tools in
`torch/bin`), each with the team identity and the hardened runtime.

It deliberately does **not** use `codesign --deep` on the app. `--deep`
re-signs nested code with the outer entitlements, which is wrong, and Apple's
own guidance is that it is for testing only.

Without `SIGN_IDENTITY` the script ad-hoc signs and says so loudly. Ad-hoc is
enough to prove the bundle's structure is correct — and it did catch both bugs
above — but it will **not** pass Gatekeeper on another Mac and cannot be
notarised.

## Sending the build to someone else

`build-dmg.sh` produces `dist/Audiobookify.dmg` (353 MB) containing exactly two
items:

| Item | Why |
| --- | --- |
| `Audiobookify.app` | The app. |
| `Applications` symlink | Somewhere to drag it. |

Nothing else. The image opens to a laid-out Finder window — icon view, 128 px
icons, app on the left, Applications on the right — written into the image's
`.DS_Store` at build time. That is the pattern every Mac user already knows, and
it is the whole install.

An earlier version of this image also carried a `.command` installer script and
a readme. **Both were removed.** A script that opens a Terminal window looks
untrustworthy, which is the opposite of what an installer should convey — and it
could not work anyway: its job was to clear the quarantine flag, but the script
was itself quarantined, so double-clicking it produced "unidentified developer"
and it never ran. The fix could not fix itself.

The drag matters technically too: macOS **translocates** a quarantined app
launched from where it was downloaded, running it from a randomised read-only
path that breaks the converter's relative paths. Moving the app in Finder is
exactly what tells macOS not to do that.

### Architecture is enforced by the build, not by a script

The removed installer checked for Apple Silicon at runtime. The app is now built
`ARCHS = arm64`, so **macOS itself** refuses to launch it on an Intel Mac, with
its own clear message. That is better than a script check in every way: it
cannot be bypassed, it needs no Terminal, and it happens before any of our code
runs. `LSMinimumSystemVersion` covers the macOS 14 floor the same way.

### Gatekeeper still blocks it elsewhere — that is the notarisation gap

Removing the installer does not change this, and no installer could have fixed
it properly. An **ad-hoc signature cannot pass Gatekeeper on any machine but the
one that built it.** A recipient will see "cannot be opened because it is from
an unidentified developer" and must clear the flag by hand:

```bash
xattr -dr com.apple.quarantine /Applications/Audiobookify.app
```

Notarising removes that step and the warning entirely. Until then, this build is
for machines you control.

### First launch can take minutes, and that is expected

On the first launch from a freshly downloaded image, macOS scans the whole
bundle before letting anything run. Measured here: **over 7 minutes**, stalled
in `dyld` before any of our code executed. The second launch took under 20
seconds. Nothing in the app can narrate this, because the app has not started
yet — worth knowing so a silent stall is not mistaken for a hang.

---

## Verified

| Check | Result |
|---|---|
| Full pipeline runs end to end | ✅ |
| Bundled Python runs the converter with no repo present | ✅ 3.12.13 |
| Bundled ffmpeg runs detached from Homebrew | ✅ 8.1.1, `libmp3lame` + `aac` present |
| Nothing references `/opt/homebrew` or `/usr/local` | ✅ enforced by `bundle-ffmpeg.sh` |
| Conversion using **only** the bundle | ✅ 23.8× realtime, valid M4B, Slovak chapter markers |
| Natural/Expressive voices from the bundle under `env -i` (2026-10-02) | ✅ sk Natural, en Natural, en Expressive: MP3, 24000 Hz mono, −18.2 to −18.9 LUFS |
| `estimate` from the bundle under `env -i` | ✅ every offered voice `measured: true` (sk 2, en 3) |
| Bundle cannot import the dev tree | ✅ editable-install `.pth` stripped by `bundle-sidecar.sh` |
| `codesign --verify --deep --strict` | ✅ passes |
| Signature survives a real conversion | ✅ no "file added" |
| DMG mounts, app inside verifies | ✅ |
| DMG contains only the app + Applications shortcut | ✅ |
| Finder window layout saved into the image | ✅ |
| Drag to /Applications, launch, clean exit | ✅ signature intact |
| Gatekeeper | ❌ expected — ad-hoc, needs Developer ID |
| Notarisation | ⛔ not possible without the certificate |

## Still open

2. **Apple Silicon only, and now says so properly.** The bundled Python and
   ffmpeg are arm64, so the app is built `ARCHS = arm64` too. An Intel Mac gets
   macOS's own "not compatible" message instead of launching and failing deep
   inside the converter. Supporting Intel would need arm64+x86_64 copies of
   both.
3. **App Sandbox is off**, with the reasoning in
   `app/Audiobookify/Audiobookify.entitlements`. Now that the real bundle layout
   exists and nested binaries are signed individually, turning it on and adding
   `com.apple.security.inherit` is a tractable next step.
4. **1.1 GB is large.** Largest parts of `site-packages` (2026-10-02): `torch`
   322 MB (after pruning `include/` and `share/`), `llvmlite` 124 MB (via
   librosa → numba), `transformers` 98 MB, `onnxruntime` 79 MB, `scipy` 69 MB,
   `piper` 46 MB, `sympy` 42 MB, `sklearn` 34 MB. Replacing OmniVoice's librosa
   use would drop llvmlite, numba and scikit-learn.
5. **Gatekeeper still blocks it on another Mac.** This is the notarisation gap,
   not an installer problem: an ad-hoc signature cannot pass Gatekeeper
   anywhere but the machine that built it. Until a Developer ID certificate
   exists, a recipient must clear the quarantine flag by hand:
   `xattr -dr com.apple.quarantine /Applications/Audiobookify.app`.
   Notarising removes that step entirely.
