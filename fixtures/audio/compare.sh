#!/usr/bin/env bash
# Converts the same books with the Mac converter and the iPhone kit, then
# prints what ffprobe and ffmpeg's ebur128 say about each file.
#
#   bash fixtures/audio/compare.sh [book ...]
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
BOOKS=("$@")
[ ${#BOOKS[@]} -gt 0 ] || BOOKS=("$ROOT/samples/slovak.epub" "$ROOT/fixtures/reading/books/ukazka.md")

(cd "$ROOT/kit" && swift build -c release --product abk-convert >/dev/null)
IOS="$ROOT/kit/.build/release/abk-convert"
PY="$ROOT/cli/.venv/bin/python"

for book in "${BOOKS[@]}"; do
    name=$(basename "$book")
    (cd "$ROOT/cli" && "$PY" -m audiobookify.cli "$book" --out "$WORK/mac/$name" --offline >/dev/null)
    (cd "$ROOT/cli" && "$PY" -m audiobookify.cli "$book" --out "$WORK/mac-single/$name" --offline --m4b >/dev/null)
    "$IOS" "$book" --out "$WORK/ios/$name" 2>/dev/null >/dev/null
    "$IOS" "$book" --out "$WORK/ios-single/$name" --single 2>/dev/null >/dev/null
done

"$PY" - "$WORK" <<'EOF'
import json, re, subprocess, sys
from pathlib import Path

work = Path(sys.argv[1])

def probe(path):
    out = json.loads(subprocess.run(
        ["ffprobe", "-v", "error", "-show_chapters", "-show_streams", "-of", "json", str(path)],
        capture_output=True, text=True, check=True).stdout)
    audio = next(s for s in out["streams"] if s["codec_type"] == "audio")
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true",
                          "-f", "null", "-"], capture_output=True, text=True, check=True).stderr
    summary = err[err.rindex("Summary:"):]
    return {
        "codec": audio["codec_name"], "rate": int(audio["sample_rate"]), "channels": audio["channels"],
        "seconds": float(audio.get("duration", 0)),
        "lufs": float(re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summary).group(1)),
        "peak": float(re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summary).group(1)),
        "chapters": [(c["tags"].get("title", ""), float(c["start_time"])) for c in out.get("chapters", [])],
    }

def files(root, suffixes):
    return sorted(p for p in root.rglob("*") if p.suffix in suffixes and not p.name.startswith("."))

for book in sorted(p.name for p in (work / "mac").iterdir()):
    print(f"\n== {book}")
    mac = files(work / "mac" / book, {".mp3"})
    ios = files(work / "ios" / book, {".m4a"})
    print(f"chapter files: mac {len(mac)}, iphone {len(ios)}")
    for m, i in zip(mac, ios):
        a, b = probe(m), probe(i)
        print(f"  {i.name[:40]:<40} mac {a['seconds']:7.2f}s {a['lufs']:6.1f} LUFS {a['peak']:5.1f} dBTP"
              f" | iphone {b['codec']} {b['rate']} {b['channels']}ch {b['seconds']:7.2f}s"
              f" {b['lufs']:6.1f} LUFS {b['peak']:5.1f} dBTP")
    manifest = json.loads(next((work / "ios" / book).rglob("audiobook.json")).read_text())
    print("  manifest chapters:", [(c["title"], c["seconds"]) for c in manifest["chapters"]])

    [m] = files(work / "mac-single" / book, {".m4b"})
    [i] = files(work / "ios-single" / book, {".m4b"})
    a, b = probe(m), probe(i)
    single = json.loads(next((work / "ios-single" / book).rglob("audiobook.json")).read_text())
    starts, total = [], 0.0
    for c in single["chapters"]:
        starts.append(round(total, 2)); total += c["seconds"]
    print(f"joined: mac {a['seconds']:.2f}s {a['lufs']:.1f} LUFS {a['peak']:.1f} dBTP {len(a['chapters'])} chapters"
          f" | iphone {b['codec']} {b['rate']} {b['channels']}ch {b['seconds']:.2f}s {b['lufs']:.1f} LUFS"
          f" {b['peak']:.1f} dBTP {len(b['chapters'])} chapters")
    print("  mac chapters:   ", [t for t, _ in a["chapters"]])
    print("  iphone chapters:", [t for t, _ in b["chapters"]])
    print("  iphone starts vs manifest:", [(round(s, 2), m) for (_, s), m in zip(b["chapters"], starts)])
EOF
