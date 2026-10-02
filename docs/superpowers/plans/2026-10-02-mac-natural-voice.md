# Mac Voices Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On the Mac, she picks a voice per book — Slovak: Natural (OmniVoice, default) or Quick (Piper); English: Natural (Kokoro, default), Quick (Piper) or Expressive (OmniVoice) — seeing a live, measured making time for this book on this Mac.

**Architecture:** All voice logic stays in Python (AGENTS.md: the Swift app never picks a voice). New `omni.py` (OmniVoice) and `kokoro.py` (Kokoro) wrap each engine behind the same `say_preset / sample_rate / name` shape as Piper's `Speaker`; `voicechoice.engine_for(choice, language)` maps a choice to an engine and `synth.speaker_for` builds it. The sidecar gains a `voice` and `natural_steps` field on `convert`, a `voices` list on `prepare`, and a new `estimate` command that times a test passage. The Mac app adds one Voice line and a sheet in `BookReadyView`, remembers the pick per language, and passes the steps setting from `defaults`.

**Tech Stack:** Python 3.12, piper-tts 1.7, kokoro-onnx (fp32 v1.0), omnivoice 0.2.1 + torch 2.8.0 + torchaudio 2.8.0 + transformers 5.3.0 (MPS), SwiftUI (macOS), XCTest-free `app/Tests/main.swift` assertions, pytest.

**Spec:** `docs/superpowers/specs/2026-10-02-voice-choice-design.md`

## Global Constraints

- Voice names she sees: **Natural**, **Quick**, **Expressive** (English only). No model, library or file names in any text she sees (the no-jargon test gains `omnivoice`, `kokoro`, `torch`, `qwen`).
- Engines: sk quick=piper, natural=omnivoice; en quick=piper, natural=kokoro, expressive=omnivoice. Slovak has no Expressive.
- First-time choice on the Mac: **Natural**. Remembered per language afterwards.
- Kokoro: `kokoro-v1.0.onnx` (fp32, 325 MB; int8 is slower on Apple CPUs) + `voices-v1.0.bin` (28 MB) from the kokoro-onnx `model-files-v1.0` release, voice `af_heart`, `lang="en-us"`, 4 ONNX threads, 24000 Hz; downloaded on first use.
- Natural voice: designed once per language with instruct `female, middle-aged, low pitch` (English adds `american accent`), then cloned for every chunk.
- Natural steps: **16** by default; `defaults write com.marcomruz.audiobookify naturalSteps <n>` changes it; the app sends it with every `convert` and `estimate`.
- Exact pins: `omnivoice==0.2.1`, `torch==2.8.0`, `torchaudio==2.8.0`, `transformers==5.3.0` (newer torch/transformers segfault while loading on macOS).
- OmniVoice weights: `k2-fsa/OmniVoice` at revision `c5fdb5ccb189668d56333f77ba2629f4cd7535f4`, about 3 GB, downloaded on her first Natural book into the voices folder.
- Device: `mps` with `torch.float16`; fall back to `cpu`/`float32` when MPS is unavailable.
- OmniVoice books (sk Natural, en Expressive) are made one at a time (GPU bound); Piper and Kokoro keep two workers.
- Times she sees use the existing `estimate.humanise` wording plus a clock time ("ready around 18:40").
- Every Python module stays under 400 lines; `sidecar.py` (550 today) gets no new logic beyond routing.
- Tests that load the real OmniVoice model run outside the command sandbox (its loader needs threads and semaphores the sandbox blocks) and skip when the weights are not installed.

## Review Focus

- A Natural book on a Mac without the weights, offline → plain error naming the download, not a crash; Quick still works.
- The steps setting changed between the estimate and the book → both use the value sent with each request; nothing cached across requests.
- Cancel during a Natural chunk → the job stops at the next chunk like Quick does, and the GPU lock is released for the next book.
- An estimate requested while a Natural book is being made → the estimate waits for the GPU lock instead of running two models at once; the sheet shows "Working out how long…" meanwhile.
- A very short book (one chapter, under the test passage length) → the estimate times the whole text and still answers.
- She switches the book's language from Slovak to English on the confirm screen → the Voice line shows English's choices, her remembered English pick, and fresh times.

---

## File Structure

| File | Responsibility |
|---|---|
| `cli/audiobookify/voicechoice.py` (new) | The three choices, choice→engine per language, steps default, speed mappings |
| `cli/audiobookify/omni.py` (new) | OmniVoice weights install, reference voice, `OmniSpeaker` |
| `cli/audiobookify/kokoro.py` (new) | Kokoro files install, `KokoroSpeaker` |
| `cli/audiobookify/timing.py` (new) | Test passage, work-time arithmetic, chip fallback |
| `cli/audiobookify/synth.py` | `speaker_for(language, voice, …)` |
| `cli/audiobookify/jobs.py` | `Job.voice`, `Job.natural_steps` |
| `cli/audiobookify/sidecar.py` | Route `voice`, `natural_steps`, `prepare.voices`, `estimate` |
| `cli/pyproject.toml` | `natural` optional extra with exact pins |
| `app/Audiobookify/Models/VoiceChoice.swift` (new) | `VoiceChoice` enum, card wording, remembered pick |
| `app/Audiobookify/Models/SidecarEvent.swift` | `.estimate` event |
| `app/Audiobookify/Services/Sidecar.swift` | `estimate(...)`, `voice`/`natural_steps` on `convert` |
| `app/Audiobookify/Models/ConversionModel.swift` | `voice`, `estimates`, `naturalSteps`, ready-around |
| `app/Audiobookify/Views/VoiceSheet.swift` (new) | One card per voice offered, with Listen |
| `app/Audiobookify/Views/BookReadyView.swift` | The Voice line |
| `app/Audiobookify/Resources/Listen/*.m4a` (new) | 10 s samples, made by `samples/voice/make-listen-samples.py` |
| `packaging/bundle-sidecar.sh`, `packaging/sign.sh` | Ship and sign the natural extra |

---

### Task 1: The voice choices and the engine behind each

**Files:**
- Create: `cli/audiobookify/voicechoice.py`
- Test: `cli/tests/test_voicechoice.py`

**Interfaces:**
- Produces: `QUICK = "quick"`, `NATURAL = "natural"`, `EXPRESSIVE = "expressive"`; `PIPER = "piper"`, `KOKORO = "kokoro"`, `OMNIVOICE = "omnivoice"`; `offered(language: str) -> tuple[str, ...]` (Natural first); `engine_for(choice: str, language: str) -> str`; `resolve_choice(name: str | None, language: str) -> str` (default `NATURAL`); `DEFAULT_NATURAL_STEPS = 16`; `resolve_steps(value) -> int`; `omni_speed(preset: str) -> float`; `kokoro_speed(preset: str) -> float`.

- [ ] **Step 1: Write the failing test**

```python
from audiobookify.voicechoice import (DEFAULT_NATURAL_STEPS, EXPRESSIVE, KOKORO, NATURAL,
                                      OMNIVOICE, PIPER, QUICK, engine_for, kokoro_speed,
                                      offered, omni_speed, resolve_choice, resolve_steps)


def test_slovak_offers_natural_and_quick_and_english_adds_expressive():
    assert offered("sk") == (NATURAL, QUICK)
    assert offered("en") == (NATURAL, QUICK, EXPRESSIVE)


def test_each_choice_is_read_by_the_engine_marco_chose():
    assert engine_for(NATURAL, "sk") == OMNIVOICE
    assert engine_for(NATURAL, "en") == KOKORO
    assert engine_for(EXPRESSIVE, "en") == OMNIVOICE
    assert engine_for(QUICK, "sk") == engine_for(QUICK, "en") == PIPER


def test_an_unknown_missing_or_unoffered_choice_is_natural():
    assert resolve_choice(None, "sk") == NATURAL
    assert resolve_choice("robot", "en") == NATURAL
    assert resolve_choice(" Quick ", "sk") == QUICK
    assert resolve_choice("expressive", "sk") == NATURAL, "Slovak has no Expressive"


def test_steps_default_to_sixteen_and_refuse_nonsense():
    assert DEFAULT_NATURAL_STEPS == 16
    assert resolve_steps(None) == 16
    assert resolve_steps("32") == 32
    assert resolve_steps(0) == 16
    assert resolve_steps(500) == 64
    assert resolve_steps("many") == 16


def test_both_new_engines_keep_the_speed_presets_in_order():
    for speed in (omni_speed, kokoro_speed):
        assert speed("slower") < speed("normal") < speed("faster")
        assert speed("unknown") == speed("normal")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_voicechoice.py -q`
Expected: FAIL with `ModuleNotFoundError: No module named 'audiobookify.voicechoice'`

- [ ] **Step 3: Write minimal implementation**

```python
"""Which voice reads a book, and which engine is behind it, per language."""

from __future__ import annotations

QUICK, NATURAL, EXPRESSIVE = "quick", "natural", "expressive"
PIPER, KOKORO, OMNIVOICE = "piper", "kokoro", "omnivoice"

#: Chosen by Marco, 2026-10-02. Natural first: it is the first-time choice on the Mac.
ENGINES = {
    "sk": {NATURAL: OMNIVOICE, QUICK: PIPER},
    "en": {NATURAL: KOKORO, QUICK: PIPER, EXPRESSIVE: OMNIVOICE},
}
DEFAULT_CHOICE = NATURAL

#: OmniVoice refines its sound in passes. 16 sounded right to Marco on
#: 2026-10-02 at half the time of 32; `defaults write ... naturalSteps` changes it.
DEFAULT_NATURAL_STEPS = 16
MAX_NATURAL_STEPS = 64

#: OmniVoice and Kokoro take a rate (larger is faster), unlike Piper's length scale.
#: "normal" is each model's own pace; the other two are judged by ear.
OMNI_SPEEDS = {"slower": 0.88, "normal": 1.0, "faster": 1.12}
KOKORO_SPEEDS = {"slower": 0.88, "normal": 1.0, "faster": 1.12}


def _engines(language: str) -> dict[str, str]:
    return ENGINES.get(language, ENGINES["en"])


def offered(language: str) -> tuple[str, ...]:
    return tuple(_engines(language))


def engine_for(choice: str, language: str) -> str:
    return _engines(language)[resolve_choice(choice, language)]


def resolve_choice(name: str | None, language: str) -> str:
    value = (name or "").strip().lower()
    return value if value in _engines(language) else DEFAULT_CHOICE


def resolve_steps(value) -> int:
    try:
        steps = int(value)
    except (TypeError, ValueError):
        return DEFAULT_NATURAL_STEPS
    if steps < 1:
        return DEFAULT_NATURAL_STEPS
    return min(steps, MAX_NATURAL_STEPS)


def omni_speed(preset: str) -> float:
    return OMNI_SPEEDS.get((preset or "").strip().lower(), OMNI_SPEEDS["normal"])


def kokoro_speed(preset: str) -> float:
    return KOKORO_SPEEDS.get((preset or "").strip().lower(), KOKORO_SPEEDS["normal"])
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd cli && .venv/bin/python -m pytest tests/test_voicechoice.py -q`
Expected: 5 passed

- [ ] **Step 5: Commit**

```bash
git add cli/audiobookify/voicechoice.py cli/tests/test_voicechoice.py
git commit -m "feat(cli): Natural, Quick and Expressive, and the engine behind each"
```

---

### Task 2: OmniVoice weights install with progress

**Files:**
- Create: `cli/audiobookify/omni.py`
- Modify: `cli/pyproject.toml` (optional extra)
- Test: `cli/tests/test_omni_install.py`

**Interfaces:**
- Consumes: `voices._download_file(url, destination, on_bytes)` (existing, writes `.part` then renames, raises on truncation).
- Produces: `NATURAL_REPO = "k2-fsa/OmniVoice"`, `NATURAL_REVISION`, `natural_dir(voice_dir: Path) -> Path`, `is_natural_installed(voice_dir) -> bool`, `install_natural(voice_dir, on_bytes=None, list_files=None, download=None) -> Path`. `on_bytes(done: int, total: int)` sums all files.

- [ ] **Step 1: Write the failing test**

```python
from pathlib import Path

from audiobookify.omni import install_natural, is_natural_installed, natural_dir

FILES = [("config.json", 10), ("model.safetensors", 1000), ("audio_tokenizer/model.safetensors", 500)]


def fake_download(written):
    def download(url, destination, on_bytes=None):
        size = dict(FILES)[url.split("/resolve/")[1].split("/", 1)[1]]
        Path(destination).parent.mkdir(parents=True, exist_ok=True)
        Path(destination).write_bytes(b"x" * size)
        if on_bytes:
            on_bytes(size, size)
        written.append(url)
    return download


def test_the_natural_voice_is_installed_with_one_progress_over_all_files(tmp_path):
    seen, written = [], []
    install_natural(tmp_path, on_bytes=lambda done, total: seen.append((done, total)),
                    list_files=lambda: FILES, download=fake_download(written))
    assert is_natural_installed(tmp_path)
    assert seen[-1] == (1510, 1510)
    assert all(total == 1510 for _done, total in seen)
    assert (natural_dir(tmp_path) / "audio_tokenizer" / "model.safetensors").exists()


def test_a_cut_download_leaves_it_not_installed(tmp_path):
    def broken(url, destination, on_bytes=None):
        raise OSError("connection reset")
    try:
        install_natural(tmp_path, list_files=lambda: FILES, download=broken)
    except OSError:
        pass
    assert not is_natural_installed(tmp_path)


def test_an_installed_voice_is_not_fetched_again(tmp_path):
    written = []
    install_natural(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    install_natural(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    assert len(written) == len(FILES)
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_omni_install.py -q`
Expected: FAIL with `ModuleNotFoundError: No module named 'audiobookify.natural'`

- [ ] **Step 3: Write minimal implementation**

```python
"""The Natural voice: OmniVoice, run on the Mac's GPU.

Loaded only for Natural books, so Quick never pays for torch's import.
"""

from __future__ import annotations

import json
import urllib.request
from pathlib import Path
from typing import Callable

from .voices import _download_file

NATURAL_REPO = "k2-fsa/OmniVoice"
#: Pinned: the reference voice is designed from these weights, and a newer
#: snapshot could change how every later chunk sounds.
NATURAL_REVISION = "c5fdb5ccb189668d56333f77ba2629f4cd7535f4"
#: Written last, so a folder without it was never finished.
COMPLETE_MARK = ".complete"


def natural_dir(voice_dir: Path) -> Path:
    return Path(voice_dir) / "natural"


def is_natural_installed(voice_dir: Path) -> bool:
    return (natural_dir(voice_dir) / COMPLETE_MARK).exists()


def _list_files() -> list[tuple[str, int]]:
    url = f"https://huggingface.co/api/models/{NATURAL_REPO}/tree/{NATURAL_REVISION}?recursive=1"
    with urllib.request.urlopen(url, timeout=30) as response:
        entries = json.load(response)
    return [(entry["path"], int(entry.get("size") or 0))
            for entry in entries if entry.get("type") == "file"]


def install_natural(voice_dir: Path, on_bytes: Callable[[int, int], None] | None = None,
                    list_files: Callable[[], list[tuple[str, int]]] = _list_files,
                    download=_download_file) -> Path:
    target = natural_dir(voice_dir)
    if is_natural_installed(voice_dir):
        return target
    files = list_files()
    total = sum(size for _path, size in files)
    done = 0
    for path, size in files:
        url = f"https://huggingface.co/{NATURAL_REPO}/resolve/{NATURAL_REVISION}/{path}"
        before = done

        def report(file_done: int, _file_total: int | None, before=before) -> None:
            if on_bytes:
                on_bytes(before + file_done, total)

        download(url, target / path, on_bytes=report)
        done = before + size
    (target / COMPLETE_MARK).write_text(NATURAL_REVISION)
    return target
```

Check `voices._download_file`'s real signature first (`sed -n 163,217p cli/audiobookify/voices.py`) and match its parameter names in `install_natural` and in the test's `fake_download`.

Add the extra to `cli/pyproject.toml`:

```toml
[project.optional-dependencies]
# Exact pins: newer torch/transformers segfault while loading OmniVoice on macOS (2026-10-02).
natural = ["omnivoice==0.2.1", "torch==2.8.0", "torchaudio==2.8.0", "transformers==5.3.0"]
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd cli && .venv/bin/python -m pytest tests/test_omni_install.py -q`
Expected: 3 passed

- [ ] **Step 5: Commit**

```bash
git add cli/audiobookify/omni.py cli/tests/test_omni_install.py cli/pyproject.toml
git commit -m "feat(cli): the Natural voice downloads once, with one progress bar"
```

---

### Task 3: OmniSpeaker with one narrator per language

**Files:**
- Modify: `cli/audiobookify/omni.py`
- Test: `cli/tests/test_omni_speaker.py`

**Interfaces:**
- Consumes: Task 1 `omni_speed`, `resolve_steps`; Task 2 `natural_dir`, `is_natural_installed`.
- Produces: `class OmniSpeaker(language: str, voice_dir: Path, steps: int, load_model=None)` with `.name: str`, `.sample_rate: int`, `.say(text: str, speed_preset: str) -> np.ndarray`; `REFERENCE_TEXT: dict[str, str]`; `DESIGN: dict[str, str]`.

Note the different second argument: Piper's `say` takes a length scale, Natural's takes the preset name. Task 4 makes `speaker_for` hide that by giving both a `say_preset(text, preset)` method.

- [ ] **Step 1: Write the failing test**

```python
import numpy as np

from audiobookify.omni import DESIGN, OmniSpeaker

class FakeModel:
    sampling_rate = 24000

    def __init__(self):
        self.calls = []

    def generate(self, text, language=None, instruct=None, voice_clone_prompt=None,
                 num_step=None, speed=None, **kwargs):
        self.calls.append(dict(text=text, language=language, instruct=instruct,
                               prompt=voice_clone_prompt, steps=num_step, speed=speed, **kwargs))
        return [np.ones(2400, dtype=np.float32) * 0.1]

    def create_voice_clone_prompt(self, ref_audio, ref_text):
        return ("prompt", ref_text)


def make(tmp_path, steps=16, model=None):
    model = model or FakeModel()
    (tmp_path / "natural").mkdir(exist_ok=True)
    (tmp_path / "natural" / ".complete").write_text("x")
    return OmniSpeaker("sk", tmp_path, steps=steps, load_model=lambda _dir: model), model


def test_the_narrator_is_designed_once_and_kept(tmp_path):
    speaker, model = make(tmp_path)
    assert model.calls[0]["instruct"] == DESIGN["sk"]
    assert (tmp_path / "natural" / "reference-sk.wav").exists()
    again, model2 = make(tmp_path)
    assert all(call["instruct"] is None for call in model2.calls), "the kept narrator is reused"


def test_every_chunk_is_spoken_by_the_same_narrator_at_the_chosen_steps(tmp_path):
    speaker, model = make(tmp_path, steps=32)
    samples = speaker.say("Dobrý deň.", "normal")
    call = model.calls[-1]
    assert call["prompt"] is not None and call["instruct"] is None
    assert call["steps"] == 32 and call["language"] == "sk"
    assert samples.dtype == np.float32 and len(samples) == 2400
    assert speaker.sample_rate == 24000


def test_our_own_pauses_are_the_only_silence(tmp_path):
    speaker, model = make(tmp_path)
    speaker.say("Dobrý deň.", "normal")
    assert model.calls[-1]["pad_duration"] == 0.0


def test_without_the_download_it_says_so_plainly(tmp_path):
    from audiobookify.errors import VoiceMissingError
    try:
        OmniSpeaker("sk", tmp_path, steps=16, load_model=lambda _d: FakeModel())
    except VoiceMissingError as error:
        assert "download" in error.suggestion.lower()
    else:
        raise AssertionError("expected VoiceMissingError")
```

Before writing it, check `cli/audiobookify/errors.py` for the existing missing-voice error class and its fields (`grep -n "class" cli/audiobookify/errors.py`), and use that class name and its `message`/`suggestion` attributes instead of `VoiceMissingError` if it is called something else.

- [ ] **Step 2: Run test to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_omni_speaker.py -q`
Expected: FAIL with `ImportError: cannot import name 'OmniSpeaker'`

- [ ] **Step 3: Write minimal implementation** (append to `omni.py`)

```python
import numpy as np

from .errors import VoiceMissingError
from .voicechoice import omni_speed, resolve_steps

#: One fixed sentence per language makes the narrator; every book clones it.
REFERENCE_TEXT = {
    "sk": "Keď sa ráno zobudil, slnko už svietilo cez okno a vonku bolo počuť vtáky.",
    "en": "When he woke up in the morning, the sun was already shining through the window.",
}
DESIGN = {
    "sk": "female, middle-aged, low pitch",
    "en": "female, middle-aged, low pitch, american accent",
}
#: The narrator is designed at full quality once; books may use fewer steps.
DESIGN_STEPS = 32
SEED = 7


def _load_model(directory: Path):
    import torch
    from omnivoice import OmniVoice

    if torch.backends.mps.is_available():
        return OmniVoice.from_pretrained(str(directory), device_map="mps", dtype=torch.float16)
    return OmniVoice.from_pretrained(str(directory), device_map="cpu", dtype=torch.float32)


class OmniSpeaker:
    """OmniVoice reading as one narrator per language."""

    def __init__(self, language: str, voice_dir: Path, steps: int, load_model=_load_model) -> None:
        if not is_natural_installed(voice_dir):
            raise VoiceMissingError()
        self.language = language if language in REFERENCE_TEXT else "en"
        self.name = f"natural-{self.language}"
        self.steps = resolve_steps(steps)
        self._model = load_model(natural_dir(voice_dir))
        self.sample_rate = int(self._model.sampling_rate)
        reference = self._reference(natural_dir(voice_dir))
        self._prompt = self._model.create_voice_clone_prompt(
            ref_audio=(reference, self.sample_rate), ref_text=REFERENCE_TEXT[self.language])

    def _reference(self, directory: Path):
        import soundfile as sf

        path = directory / f"reference-{self.language}.wav"
        if path.exists():
            audio, _rate = sf.read(str(path), dtype="float32")
            return _as_tensor(audio)
        _seed(SEED)
        audio = self._model.generate(text=REFERENCE_TEXT[self.language], language=self.language,
                                     instruct=DESIGN[self.language], num_step=DESIGN_STEPS)[0]
        sf.write(str(path), audio, self.sample_rate)
        return _as_tensor(audio)

    def say(self, text: str, speed_preset: str) -> np.ndarray:
        audio = self._model.generate(text=text, language=self.language,
                                     voice_clone_prompt=self._prompt, num_step=self.steps,
                                     speed=omni_speed(speed_preset), pad_duration=0.0)[0]
        return np.asarray(audio, dtype=np.float32).reshape(-1)


def _as_tensor(audio):
    try:
        import torch
        return torch.tensor(np.asarray(audio, dtype=np.float32)).unsqueeze(0)
    except ImportError:  # tests run without torch
        return np.asarray(audio, dtype=np.float32)[None, :]


def _seed(seed: int) -> None:
    try:
        import torch
        torch.manual_seed(seed)
    except ImportError:
        pass
```

Add `soundfile` to the main dependencies in `pyproject.toml` if `import soundfile` fails in `cli/.venv` (`.venv/bin/python -c "import soundfile"`).

- [ ] **Step 4: Run test to verify it passes**

Run: `cd cli && .venv/bin/python -m pytest tests/test_omni_speaker.py -q`
Expected: 4 passed

- [ ] **Step 5: Real-model check (outside the sandbox, weights installed)**

```bash
cd cli && uv pip install --python .venv/bin/python -e ".[natural]"
.venv/bin/python -c "
from pathlib import Path
from audiobookify.omni import install_natural, OmniSpeaker
from audiobookify.voices import VOICE_DIR
install_natural(VOICE_DIR, on_bytes=lambda d,t: None)
import time; s = OmniSpeaker('sk', VOICE_DIR, steps=16)
t = time.time(); a = s.say('Rozhodovanie nie je len otázka logiky.', 'normal')
print(len(a)/s.sample_rate, 's audio in', round(time.time()-t, 2), 's')"
```
Expected: about 2–4 s of audio in roughly half that time on the M5. Record the numbers in the commit message.

- [ ] **Step 6: Commit**

```bash
git add cli/audiobookify/omni.py cli/tests/test_omni_speaker.py cli/pyproject.toml
git commit -m "feat(cli): the Natural voice reads every book as one narrator"
```

---

### Task 3b: KokoroSpeaker for English Natural

**Files:**
- Create: `cli/audiobookify/kokoro.py`
- Modify: `cli/pyproject.toml` (`kokoro-onnx` in the main dependencies, pinned to the version installed)
- Test: `cli/tests/test_kokoro.py`

**Interfaces:**
- Consumes: Task 1 `kokoro_speed`; `voices._download_file`; `synth.resolve_espeak_data_dir`; the existing missing-voice error from Task 3.
- Produces: `KOKORO_FILES: dict[str, str]` (file name → URL), `kokoro_dir(voice_dir) -> Path`, `is_kokoro_installed(voice_dir) -> bool`, `install_kokoro(voice_dir, on_bytes=None, download=_download_file) -> Path`, `class KokoroSpeaker(voice_dir: Path, load=None)` with `.name = "kokoro-en"`, `.sample_rate = 24000`, `say_preset(text, preset) -> np.ndarray`.

- [ ] **Step 1: Write the failing test**

```python
import numpy as np

from audiobookify.kokoro import KOKORO_FILES, KokoroSpeaker, install_kokoro, is_kokoro_installed


class FakeKokoro:
    def __init__(self):
        self.calls = []

    def create(self, text, voice, speed, lang):
        self.calls.append(dict(text=text, voice=voice, speed=speed, lang=lang))
        return np.ones(2400, dtype=np.float32) * 0.2, 24000


def fake_download(url, destination, on_bytes=None):
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(b"x" * 10)
    if on_bytes:
        on_bytes(10, 10)


def test_both_files_are_fetched_once_with_one_progress(tmp_path):
    seen = []
    install_kokoro(tmp_path, on_bytes=lambda d, t: seen.append((d, t)), download=fake_download)
    assert is_kokoro_installed(tmp_path)
    assert seen[-1] == (20, 20)
    assert set(KOKORO_FILES) == {"kokoro-v1.0.onnx", "voices-v1.0.bin"}


def test_english_is_read_in_the_chosen_voice_and_speed(tmp_path):
    install_kokoro(tmp_path, download=fake_download)
    fake = FakeKokoro()
    speaker = KokoroSpeaker(tmp_path, load=lambda _dir: fake)
    samples = speaker.say_preset("Hello there.", "faster")
    assert fake.calls[-1]["voice"] == "af_heart" and fake.calls[-1]["lang"] == "en-us"
    assert fake.calls[-1]["speed"] > 1.0
    assert samples.dtype == np.float32 and speaker.sample_rate == 24000


def test_without_the_download_it_says_so_plainly(tmp_path):
    try:
        KokoroSpeaker(tmp_path, load=lambda _d: FakeKokoro())
    except Exception as error:
        assert "download" in getattr(error, "suggestion", "").lower()
    else:
        raise AssertionError("expected the missing-voice error")
```

Sizes are not known before the request, so `install_kokoro` sums `Content-Length` as each file starts; the fake reports 10 bytes per file, hence 20 at the end. Check `_download_file`'s callback arguments and adapt the summing to them.

- [ ] **Step 2: Run test to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_kokoro.py -q`
Expected: FAIL with `ModuleNotFoundError: No module named 'audiobookify.kokoro'`

- [ ] **Step 3: Implement**

```python
"""Kokoro: the Natural English voice on the Mac, on the CPU."""

from __future__ import annotations

from pathlib import Path

import numpy as np

from .voicechoice import kokoro_speed
from .voices import _download_file

RELEASE = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
#: fp32, not int8: int8 measured 0.42 against fp32's 0.19 on an M5 CPU (2026-10-02).
KOKORO_FILES = {name: RELEASE + name for name in ("kokoro-v1.0.onnx", "voices-v1.0.bin")}
VOICE = "af_heart"
THREADS = 4


def kokoro_dir(voice_dir: Path) -> Path:
    return Path(voice_dir) / "kokoro"


def is_kokoro_installed(voice_dir: Path) -> bool:
    return all((kokoro_dir(voice_dir) / name).exists() for name in KOKORO_FILES)


def install_kokoro(voice_dir: Path, on_bytes=None, download=_download_file) -> Path:
    target = kokoro_dir(voice_dir)
    done_before = [0]
    for name, url in KOKORO_FILES.items():
        if (target / name).exists():
            continue
        offset = done_before[0]
        last = [0]

        def report(done, total, offset=offset):
            last[0] = done
            if on_bytes:
                on_bytes(offset + done, offset + (total or done))

        download(url, target / name, on_bytes=report)
        done_before[0] = offset + last[0]
    return target


def _load(directory: Path):
    import onnxruntime as ort
    from kokoro_onnx import Kokoro

    options = ort.SessionOptions()
    options.intra_op_num_threads = THREADS
    session = ort.InferenceSession(str(directory / "kokoro-v1.0.onnx"), options,
                                   providers=["CPUExecutionProvider"])
    return Kokoro.from_session(session, str(directory / "voices-v1.0.bin"))


class KokoroSpeaker:
    def __init__(self, voice_dir: Path, load=_load) -> None:
        from .errors import VoiceMissingError
        if not is_kokoro_installed(voice_dir):
            raise VoiceMissingError()
        self.name = "kokoro-en"
        self.sample_rate = 24000
        self._kokoro = load(kokoro_dir(voice_dir))

    def say_preset(self, text: str, preset: str) -> np.ndarray:
        audio, _rate = self._kokoro.create(text, voice=VOICE, speed=kokoro_speed(preset), lang="en-us")
        return np.asarray(audio, dtype=np.float32).reshape(-1)
```

The progress summing in `install_kokoro` above reports a growing total, which the test's final `(20, 20)` accepts. Use the same missing-voice error class name as Task 3.

kokoro-onnx finds espeak-ng through `espeakng_loader`, whose wheel lacks `phontab` (seen 2026-10-02). Before loading, point it at the data the app already ships: set `EspeakConfig(data_path=resolve_espeak_data_dir())` if `kokoro_onnx` exposes it (`grep -rn "data_path\|EspeakConfig" .venv/lib/python3.12/site-packages/kokoro_onnx`), otherwise set `ESPEAK_DATA_PATH` in the environment before import.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd cli && .venv/bin/python -m pytest tests/test_kokoro.py -q`
Expected: 3 passed

- [ ] **Step 5: Real-model check**

```bash
cd cli && .venv/bin/python -c "
import time
from audiobookify.kokoro import install_kokoro, KokoroSpeaker
from audiobookify.voices import VOICE_DIR
install_kokoro(VOICE_DIR)
s = KokoroSpeaker(VOICE_DIR); t = time.time(); a = s.say_preset('An API gateway sits at the edge of your system.', 'normal')
print(len(a)/24000, 's audio in', round(time.time()-t, 2), 's')"
```
Expected: about 3 s of audio in about 0.6 s on the M5 (factor ~0.19). Record the numbers in the commit message.

- [ ] **Step 6: Commit**

```bash
git add cli/audiobookify/kokoro.py cli/tests/test_kokoro.py cli/pyproject.toml
git commit -m "feat(cli): Kokoro reads English Natural on the Mac"
```

---

### Task 4: The sidecar makes a book in the chosen voice

**Files:**
- Modify: `cli/audiobookify/synth.py` (add `speaker_for`, `GPU`, `Speaker.say_preset`)
- Modify: `cli/audiobookify/jobs.py` (`Job.voice`, `Job.natural_steps`)
- Modify: `cli/audiobookify/sidecar.py` (`_convert`, `_speaker`, `_run_job`, `_synthesise`, `_status`, `_prepare`)
- Test: `cli/tests/test_voice_routing.py`, `cli/tests/test_sidecar.py` (one new case)

**Interfaces:**
- Consumes: Tasks 1, 2, 3, 3b.
- Produces: `synth.speaker_for(language, choice, directory, allow_download, steps)` returning a Piper `Speaker`, `KokoroSpeaker` or `OmniSpeaker`, all with `say_preset(text: str, preset: str) -> np.ndarray`, `sample_rate`, `name`; `synth.GPU: threading.Lock`; `synth.uses_gpu(choice, language) -> bool`. Sidecar `convert` accepts `voice` and `natural_steps`. `status` gains `voices{sk: [{voice, installed, download_mb}], en: [...]}`, in `offered()` order (Natural first); `download_mb` is 3000 for OmniVoice, 353 for Kokoro, 63 for Piper. `prepare` accepts `voices: [{language, voice}]` and emits `preparing{language, voice, downloaded_bytes, total_bytes, fraction}` then `prepared{language, voice}`. Job dicts carry `voice`.

- [ ] **Step 1: Write the failing tests**

`cli/tests/test_voice_routing.py`:

```python
import threading

from audiobookify import synth
from audiobookify.voicechoice import EXPRESSIVE, NATURAL, QUICK


def builders(monkeypatch, made):
    monkeypatch.setattr(synth.Speaker, "for_language", classmethod(
        lambda cls, lang, d, allow_download=True, on_progress=None: made.append(("piper", lang)) or "piper"))
    monkeypatch.setattr(synth, "_kokoro_speaker", lambda d: made.append(("kokoro",)) or "kokoro")
    monkeypatch.setattr(synth, "_omni_speaker", lambda lang, d, steps: made.append(("omni", lang, steps)) or "omni")


def test_each_choice_is_built_from_its_engine(monkeypatch, tmp_path):
    made = []
    builders(monkeypatch, made)
    assert synth.speaker_for("sk", NATURAL, tmp_path, True, 16) == "omni"
    assert synth.speaker_for("en", NATURAL, tmp_path, True, 16) == "kokoro"
    assert synth.speaker_for("en", EXPRESSIVE, tmp_path, True, 32) == "omni"
    assert synth.speaker_for("sk", QUICK, tmp_path, True, 16) == "piper"
    assert made == [("omni", "sk", 16), ("kokoro",), ("omni", "en", 32), ("piper", "sk")]


def test_only_omnivoice_waits_for_the_gpu():
    assert isinstance(synth.GPU, type(threading.Lock()))
    assert synth.uses_gpu(NATURAL, "sk") and synth.uses_gpu(EXPRESSIVE, "en")
    assert not synth.uses_gpu(NATURAL, "en") and not synth.uses_gpu(QUICK, "sk")
```

In `cli/tests/test_sidecar.py`, beside the existing offline missing-voice test (find it with `grep -n "def test_.*offline" cli/tests/test_sidecar.py` and reuse its fixtures and wait helper):

```python
def test_a_natural_book_without_its_download_offline_says_so_plainly(sidecar_offline, sample_markdown):
    sidecar_offline.send({"command": "convert", "input": str(sample_markdown), "language": "sk",
                          "voice": "natural", "allow_download": False})
    job = sidecar_offline.wait_for_job_state("failed")
    assert job["voice"] == "natural"
    assert "download" in job["error"]["suggestion"].lower()
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd cli && .venv/bin/python -m pytest tests/test_voice_routing.py -q`
Expected: FAIL with `AttributeError: module 'audiobookify.synth' has no attribute 'speaker_for'`

- [ ] **Step 3: Implement**

In `synth.py`:

```python
import threading

from .voicechoice import KOKORO, OMNIVOICE, engine_for

#: OmniVoice fills the GPU; two books at once would only make both slower.
GPU = threading.Lock()


def _kokoro_speaker(directory: Path):
    from .kokoro import KokoroSpeaker
    return KokoroSpeaker(directory)


def _omni_speaker(language: str, directory: Path, steps: int):
    from .omni import OmniSpeaker
    return OmniSpeaker(language, directory, steps=steps)


def uses_gpu(choice: str, language: str) -> bool:
    return engine_for(choice, language) == OMNIVOICE


def speaker_for(language: str, choice: str, directory: Path, allow_download: bool, steps: int):
    engine = engine_for(choice, language)
    if engine == OMNIVOICE:
        return _omni_speaker(language, directory, steps)
    if engine == KOKORO:
        return _kokoro_speaker(directory)
    return Speaker.for_language(language, directory, allow_download=allow_download)
```

Add to `Speaker`: `def say_preset(self, text, preset): return self.say(text, resolve_speed(preset))`. Add to `OmniSpeaker`: `def say_preset(self, text, preset): return self.say(text, preset)`.

In `jobs.py`: `voice: str = "natural"` and `natural_steps: int = 16` on `Job` and in `as_dict`.

In `sidecar.py`:
- `_convert`: `voice=request.get("voice")` stored raw; `_run_job` resolves it with `resolve_choice(job.voice, book.language)` once the language is known, and updates the job with the resolved value. `natural_steps=resolve_steps(request.get("natural_steps"))`.
- `_speaker(language, choice, steps, allow_download)`: cache key `(language, choice, steps)`; builds with `speaker_for`.
- Before building: if the engine is Kokoro or OmniVoice and it is not installed, `allow_download=False` raises the plain missing-voice error; otherwise install with `install_kokoro` / `install_omni` and job messages "Getting the voice ready" plus the byte fraction.
- `_run_job`: `gate = synth.GPU if synth.uses_gpu(choice, book.language) else contextlib.nullcontext()`; `with gate:` around `_synthesise`. While waiting for the lock the job message is "Waiting for the other book to finish".
- `_synthesise`: take `preset` (the job's speed name) instead of `length_scale`; call `speaker.say_preset(text, preset)`.
- `_status`: add `voices` as described in Interfaces (Quick = the Piper voice for that language installed; OmniVoice installed once for both languages).
- `_prepare`: for each `{language, voice}` in `request.get("voices") or []`, install the engine's files with the same throttled progress callback the Piper path uses, then emit `prepared{language, voice}`.

- [ ] **Step 4: Run the whole Python suite**

Run: `cd cli && .venv/bin/python -m pytest tests -q`
Expected: all pass (459 before this plan, plus the new ones)

- [ ] **Step 5: Commit**

```bash
git add cli/audiobookify/synth.py cli/audiobookify/jobs.py cli/audiobookify/sidecar.py cli/tests/test_voice_routing.py cli/tests/test_sidecar.py
git commit -m "feat(cli): a book is made in the voice she picked"
```

---

### Task 5: Live making-time estimate

**Files:**
- Create: `cli/audiobookify/timing.py`
- Modify: `cli/audiobookify/sidecar.py` (`estimate` command, routed only)
- Test: `cli/tests/test_timing.py`, `cli/tests/test_sidecar.py` (one case)

**Interfaces:**
- Consumes: Task 1 `offered`, `engine_for`; Task 4 `speaker_for`, `GPU`, `uses_gpu`; `Book`, `chunk_text`, `speak`.
- Produces: `passage_for(book, language, limit=400) -> str`; `work_seconds(total_characters, test_characters, test_seconds) -> float`; `fallback_factor(engine: str, chip: str, steps: int) -> float` (seconds of work per second of audio, used only before an engine is installed); sidecar command `estimate{input, chapters?, speed?, language?, natural_steps?}` → one event per offered choice: `estimate{voice, work_seconds, measured: bool}`.

- [ ] **Step 1: Write the failing tests**

```python
from audiobookify.book import Book, Chapter
from audiobookify.timing import fallback_factor, passage_for, work_seconds
from audiobookify.voicechoice import KOKORO, OMNIVOICE


def test_work_scales_from_the_test_passage_to_the_whole_book():
    assert work_seconds(total_characters=100_000, test_characters=400, test_seconds=2.0) == 500.0


def test_a_book_shorter_than_the_passage_is_timed_whole():
    book = Book(title="T", author="A", language="sk",
                chapters=[Chapter(title="Jedna", text="Krátky text.")])
    assert passage_for(book, "sk") == "Krátky text."


def test_the_passage_is_whole_sentences_from_the_first_real_chapter():
    text = "Prvá veta je tu. " * 60
    book = Book(title="T", author="A", language="sk", chapters=[Chapter(title="Jedna", text=text)])
    passage = passage_for(book, "sk", limit=400)
    assert 0 < len(passage) <= 400 and passage.endswith(".")


def test_before_any_measurement_an_m5_is_quicker_than_an_m1():
    assert fallback_factor(OMNIVOICE, "Apple M5", 16) < fallback_factor(OMNIVOICE, "Apple M1", 16)
    assert fallback_factor(KOKORO, "Apple M5", 16) < fallback_factor(KOKORO, "Apple M1", 16)


def test_more_steps_cost_proportionally_more():
    assert fallback_factor(OMNIVOICE, "Apple M5", 32) == 2 * fallback_factor(OMNIVOICE, "Apple M5", 16)
    assert fallback_factor(KOKORO, "Apple M5", 32) == fallback_factor(KOKORO, "Apple M5", 16), "Kokoro has no steps"
```

Check `Book`/`Chapter` constructor fields in `cli/audiobookify/book.py` before running; add whatever required fields exist (e.g. `was_scanned`) to the test's `Book(...)` calls.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd cli && .venv/bin/python -m pytest tests/test_timing.py -q`
Expected: FAIL with `ModuleNotFoundError: No module named 'audiobookify.timing'`

- [ ] **Step 3: Implement**

```python
"""How long making a book takes on this Mac, measured, not guessed."""

from __future__ import annotations

from .book import Book
from .chunking import chunk_text

from .voicechoice import KOKORO, OMNIVOICE, PIPER

#: Seconds of work per second of audio, measured 2026-10-02 on an M5 (OmniVoice at 16 steps).
M5_FACTORS = {PIPER: 0.021, KOKORO: 0.19, OMNIVOICE: 0.5}
#: Unmeasured older chips: cautious until a live test replaces it.
OLDER_CHIP_SLOWDOWN = 3.0
#: The app's measured reading pace (sidecar.estimated_seconds): 5 chars/word, 173 wpm.
CHARACTERS_PER_AUDIO_SECOND = 5.0 * 173.0 / 60.0


def passage_for(book: Book, language: str, limit: int = 400) -> str:
    for chapter in book.chapters:
        passage = ""
        for chunk in chunk_text(chapter.text, language=language):
            candidate = (passage + " " + chunk.text).strip()
            if passage and len(candidate) > limit:
                return passage
            passage = candidate
        if passage:
            return passage[:limit] if len(passage) > limit else passage
    return ""


def work_seconds(total_characters: int, test_characters: int, test_seconds: float) -> float:
    if test_characters <= 0:
        return 0.0
    return total_characters / test_characters * test_seconds


def fallback_factor(engine: str, chip: str, steps: int) -> float:
    base = M5_FACTORS[engine] * (1 if "M5" in chip else OLDER_CHIP_SLOWDOWN)
    return base * steps / 16 if engine == OMNIVOICE else base
```

Sidecar `_estimate(request)` runs on a worker (like `_convert`), never on the dispatcher:
1. `book = self._parse(request["input"])`, `select_chapters(book.chapters, request.get("chapters"))`, total characters = sum of chunk lengths.
2. For each `choice in offered(language)`: if its engine is installed, build it with `speaker_for`, do one warm-up `say_preset(".", speed)`, then time `say_preset(passage, speed)` (inside `with GPU:` when `uses_gpu(choice, language)`); emit `estimate{voice: choice, work_seconds, measured: true}`.
3. Not installed: `audio_seconds = total / CHARACTERS_PER_AUDIO_SECOND`, `work = audio_seconds × fallback_factor(engine, chip, steps)` where `chip = subprocess.run(["sysctl", "-n", "machdep.cpu.brand_string"], capture_output=True, text=True).stdout`; emit `measured: false`.

Sidecar test (real process): `estimate` on the sample Markdown with `voice` defaults → an `estimate` event with `voice == "quick"`, `measured is True`, `work_seconds > 0`, and a natural one (measured false when the weights are absent in the test voice dir).

- [ ] **Step 4: Run the whole Python suite**

Run: `cd cli && .venv/bin/python -m pytest tests -q`
Expected: all pass

- [ ] **Step 5: Commit**

```bash
git add cli/audiobookify/timing.py cli/audiobookify/sidecar.py cli/tests/test_timing.py cli/tests/test_sidecar.py
git commit -m "feat(cli): how long a book takes is timed on this Mac"
```

---

### Task 6: Mac app — the Voice line and sheet

**Files:**
- Create: `app/Audiobookify/Models/VoiceChoice.swift`, `app/Audiobookify/Views/VoiceSheet.swift`
- Modify: `app/Audiobookify/Models/SidecarEvent.swift`, `app/Audiobookify/Services/Sidecar.swift`, `app/Audiobookify/Models/ConversionModel.swift`, `app/Audiobookify/Views/BookReadyView.swift`, `app/project.yml` (new files in the `AudiobookifyChecks` sources if that target lists files)
- Test: `app/Tests/main.swift`

**Interfaces:**
- Consumes: sidecar `estimate{voice, work_seconds, measured}`, `status.voices`, `convert.voice`, `convert.natural_steps`, `prepare.voices`.
- Produces: `enum VoiceChoice: String { case natural, quick, expressive }` with `label`, `blurb`, `costLine(workSeconds:measured:now:calendar:) -> String`; `VoiceOffer { choice, installed, downloadMB }` decoded from `status.voices`; `VoiceMemory(defaults:)` with `choice(for: BookLanguage, offered: [VoiceChoice]) -> VoiceChoice`, `set(_:for:)`; `ConversionModel.voice`, `.estimates: [VoiceChoice: (seconds: Double, measured: Bool)]`, `.naturalSteps: Int`; `Phrasing.readyAround(seconds:now:calendar:) -> String`.

- [ ] **Step 1: Write the failing checks** in `app/Tests/main.swift` (follow the file's existing `check(...)` style):

```swift
// Voice choice
check(VoiceMemory(defaults: freshDefaults()).choice(for: .slovak, offered: [.natural, .quick]) == .natural, "first time is Natural")
let memory = VoiceMemory(defaults: freshDefaults())
memory.set(.expressive, for: .english)
check(memory.choice(for: .english, offered: [.natural, .quick, .expressive]) == .expressive, "remembered for English")
check(memory.choice(for: .slovak, offered: [.natural, .quick]) == .natural, "Slovak keeps its own")
memory.set(.expressive, for: .slovak)
check(memory.choice(for: .slovak, offered: [.natural, .quick]) == .natural, "a voice not offered falls back to Natural")
check(SidecarEvent.decode(#"{"event":"estimate","voice":"natural","work_seconds":16200,"measured":true}"#)
      == .estimate(voice: "natural", workSeconds: 16200, measured: true), "estimate decodes")
let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 2, hour: 14, minute: 10))!
check(Phrasing.readyAround(seconds: 16200, now: noon, calendar: .current) == "ready around 18:40", "clock time")
check(VoiceChoice.natural.costLine(workSeconds: 16200, measured: true, now: noon, calendar: .current)
      == "This book: about 4½ hours · ready around 18:40", "Natural cost line")
check(VoiceChoice.natural.costLine(workSeconds: 16200, measured: false, now: noon, calendar: .current)
      .contains("Exact time after the download"), "unmeasured says so")
for text in VoiceChoice.allCases.flatMap({ [$0.label, $0.blurb] }) {
    check(!["omnivoice", "torch", "qwen", "piper", "kokoro"].contains { text.lowercased().contains($0) }, "no jargon: \(text)")
}
```

Use the file's existing helpers for decoding and fresh `UserDefaults` (`grep -n "func check\|UserDefaults(suiteName" app/Tests/main.swift`); match the exact `humanise` wording the kit produces for 16,200 s (run `Estimate.humanise(16200)` in a check first and paste its output into the expected string).

- [ ] **Step 2: Run to verify they fail**

Run: `cd app && ./run-tests.sh`
Expected: build FAILS with `cannot find 'VoiceMemory' in scope`

- [ ] **Step 3: Implement**

`VoiceChoice.swift`:

```swift
import Foundation
import AudiobookifyKit

/// Which voice reads the book, as she sees it. The engines' names never appear.
enum VoiceChoice: String, CaseIterable, Identifiable, Sendable {
    case natural, quick, expressive
    var id: String { rawValue }

    var label: String {
        switch self { case .natural: "Natural"; case .quick: "Quick"; case .expressive: "Expressive" }
    }
    var blurb: String {
        switch self {
        case .natural: "Sounds like a person reading."
        case .quick: "Clear, a little machine-like."
        case .expressive: "The most lively reading, and the slowest."
        }
    }

    func costLine(workSeconds: Double, measured: Bool, now: Date, calendar: Calendar) -> String {
        let time = "This book: \(Estimate.humanise(workSeconds)) · \(Phrasing.readyAround(seconds: workSeconds, now: now, calendar: calendar))"
        return measured ? time : time + ". Exact time after the download."
    }
}

/// Her pick, per language. Natural until she chooses otherwise.
struct VoiceMemory {
    let defaults: UserDefaults
    func choice(for language: BookLanguage, offered: [VoiceChoice]) -> VoiceChoice {
        let kept = defaults.string(forKey: "voice.\(language.rawValue)").flatMap(VoiceChoice.init(rawValue:))
        return kept.flatMap { offered.contains($0) ? $0 : nil } ?? .natural
    }
    func set(_ choice: VoiceChoice, for language: BookLanguage) {
        defaults.set(choice.rawValue, forKey: "voice.\(language.rawValue)")
    }
}
```

Adjust `Estimate.humanise` usage to whatever the kit exposes (`grep -n "static func humanise" kit/Sources/AudiobookifyKit/Narration/Estimate.swift`).

`Phrasing.readyAround` (in the app's `Phrasing` extension or `ConversionModel.swift` beside `timeRemaining`):

```swift
static func readyAround(seconds: Double, now: Date, calendar: Calendar) -> String {
    let done = now.addingTimeInterval(seconds)
    let parts = calendar.dateComponents([.hour, .minute], from: done)
    let clock = String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    return calendar.isDate(done, inSameDayAs: now) ? "ready around \(clock)" : "ready tomorrow around \(clock)"
}
```

`SidecarEvent`: add `case estimate(voice: String, workSeconds: Double, measured: Bool)` decoded from `event == "estimate"`.

`Sidecar.swift`: `convert(... voice: String, naturalSteps: Int)` adds `"voice"` and `"natural_steps"`; new `func estimate(url: URL, chapters: [Int], speed: String, naturalSteps: Int) throws` sends `["command": "estimate", "input": …, "chapters": …, "speed": …, "natural_steps": …]`; `prepare(language: String, voice: String)` sends `["command": "prepare", "voices": [["language": language, "voice": voice]]]`. `SidecarEvent.status` decodes `voices` into `[BookLanguage: [VoiceOffer]]`.

`ConversionModel`:
- `var voice: VoiceChoice` loaded from `VoiceMemory` whenever `spokenLanguage` changes; setting it saves.
- `var naturalSteps: Int { let v = UserDefaults.standard.integer(forKey: "naturalSteps"); return v > 0 ? v : 16 }`.
- `var estimates: [VoiceChoice: (seconds: Double, measured: Bool)] = [:]`; cleared and re-requested (`estimate(...)`) when the Voice sheet opens and when chapters/speed change while it is open.
- `handle(.estimate)` fills `estimates`.
- `var offers: [BookLanguage: [VoiceOffer]]` from `status`; `offered` for the current language is `offers[spokenLanguage].map(\.choice)`.
- `convert()` passes `voice.rawValue` and `naturalSteps`. A voice not installed yet is fetched by the sidecar inside the job (Task 4), so the job row shows "Getting the voice ready" with its progress; nothing extra is needed here.
- The time-left line appends `Phrasing.readyAround` (JobRow / the existing `timeRemaining` text).

`VoiceSheet.swift`: a sheet with a title "Choose a voice" and one card per offered `VoiceOffer`, in the order the sidecar sent: a radio-style selected marker, `label` in `.headline`, `blurb`, the cost line or "Working out how long…" while `estimates[choice] == nil`; when the work is over an hour, an extra line "Leave the Mac on and plugged in."; when not installed, "First time: a \(Phrasing.size(megabytes: offer.downloadMB)) download." (3000 → "3 GB", 353 → "350 MB"); a small `.bordered` "Listen" button playing `Bundle.main.url(forResource: "\(choice.rawValue)-\(language.rawValue)", withExtension: "m4a", subdirectory: "Listen")` with `AVAudioPlayer`. Tapping the card selects; a "Done" button closes.

`BookReadyView.options`: after the Reading speed picker add

```swift
LabeledContent("Voice") {
    Button("\(model.voice.label) ›") { showsVoices = true }.buttonStyle(.link)
}
.sheet(isPresented: $showsVoices) { VoiceSheet(model: model) }
```

with `@State private var showsVoices = false`.

- [ ] **Step 4: Run checks and build**

Run: `cd app && ./run-tests.sh && xcodebuild -project Audiobookify.xcodeproj -scheme "Audiobookify Mac" -configuration Debug -derivedDataPath build build | grep -E "error:|BUILD"`
Expected: all checks pass; `** BUILD SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add app/
git commit -m "feat(mac): she picks a voice, with the time it takes"
```

---

### Task 7: Listen samples

**Files:**
- Create: `samples/voice/make-listen-samples.py`, `app/Audiobookify/Resources/Listen/{natural,quick}-{sk,en}.m4a` and `expressive-en.m4a`
- Modify: `app/project.yml` (resources), regenerate with `xcodegen generate`

- [ ] **Step 1: Write the script** (packaging-style asset, no TDD): it uses `synth.speaker_for` for every `offered(language)` choice in both languages on two fixed sentences per language (the `REFERENCE_TEXT` sentence plus one more), adds the `PAUSE_AFTER_SENTENCE` gap, writes WAV, and encodes `ffmpeg -i in.wav -c:a aac -b:a 64k out.m4a`. Keep each under 12 s.

- [ ] **Step 2: Run it (outside the sandbox, Kokoro and OmniVoice installed)**

Run: `cd cli && .venv/bin/python ../samples/voice/make-listen-samples.py`
Expected: five `.m4a` files (natural/quick × sk/en, expressive-en), each 6–12 s (`ffprobe -v error -show_entries format=duration -of csv=p=0 <file>`), each under 150 KB.

- [ ] **Step 3: Add to the app and verify the bundle**

Add `Audiobookify/Resources/Listen` as a folder resource in `app/project.yml`, `xcodegen generate`, build, then `ls build/Build/Products/Debug/Audiobookify.app/Contents/Resources/Listen`.
Expected: the five files.

- [ ] **Step 4: Commit**

```bash
git add samples/voice/make-listen-samples.py app/Audiobookify/Resources/Listen app/project.yml app/Audiobookify.xcodeproj
git commit -m "feat(mac): a short sample of each voice to listen to"
```

---

### Task 8: Ship it — bundle, sign, test the bundled app

**Files:**
- Modify: `packaging/bundle-sidecar.sh`, `packaging/sign.sh`, `packaging/README.md`, `CLAUDE.md`

- [ ] **Step 1: Install the extra lean**: `omnivoice` declares `gradio`, `tensorboardx`, `webdataset` it does not need for inference. Install with `uv pip install --python .venv/bin/python --no-deps omnivoice==0.2.1` plus `torch==2.8.0 torchaudio==2.8.0 transformers==5.3.0 accelerate librosa soundfile pydub` and confirm `OmniSpeaker` still loads (Task 3 Step 5 command). Record which extra packages were actually needed in the `natural` extra.

- [ ] **Step 2: Bundle**: confirm `kokoro-onnx`, `onnxruntime` and `espeakng_loader` are in `cli/.venv`, and that the bundled Kokoro finds espeak data through the short-path mirror (Task 3b); run `packaging/build-release.sh`; prune `torch/include`, `torch/share`, `*/tests` in `bundle-sidecar.sh`; measure `du -sh` of the app and the DMG.

- [ ] **Step 3: Sign**: make sure `sign.sh` signs every `.so` and `.dylib` under `site-packages/torch` (they are many); then `codesign --verify --deep --strict dist/Audiobookify.app`.
Expected: no output (valid).

- [ ] **Step 4: Test the bundled sidecar, nothing leaking from the shell**

```bash
env -i HOME="$HOME" PATH="dist/Audiobookify.app/Contents/Resources/ffmpeg:/usr/bin:/bin" \
  dist/Audiobookify.app/Contents/Resources/sidecar/bin/python3 -m audiobookify.sidecar <<'EOF'
{"command":"status"}
{"command":"estimate","input":"/Users/marcomruz/development/tts-app/fixtures/reading/books/ukazka.md","natural_steps":16}
{"command":"quit"}
EOF
```
Expected: `status` with every voice `true`; one `estimate` event per offered voice for the book's language, all `measured: true`.

- [ ] **Step 5: Make real books in the bundled app** (`ukazka.md` Slovak Natural, and an English Markdown file in Natural and Expressive), check the artefact: `ffprobe` shows AAC/MP3 at 24000 Hz mono; `ffmpeg -i <file> -af ebur128 -f null -` shows about −18 LUFS.

- [ ] **Step 6: Docs**: update `CLAUDE.md` (engines per choice and language, the pins and why; the `synth.py` docstring line "Piper replaced Kokoro because Kokoro has no Slovak voice" gains that Kokoro is back for English Natural), `packaging/README.md` (new sizes from Step 2, OmniVoice CC-BY-NC weights, Kokoro Apache-2.0 and kokoro-onnx MIT in the licence table).

- [ ] **Step 7: Commit**

```bash
git add packaging/ CLAUDE.md cli/pyproject.toml
git commit -m "build: the Mac app ships the Natural voice"
```
