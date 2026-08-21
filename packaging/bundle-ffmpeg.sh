#!/bin/bash
# Copy ffmpeg and ffprobe into the bundle along with every non-system library
# they need, rewriting each install name to @executable_path so nothing reaches
# back out to /opt/homebrew at run time.
set -euo pipefail

APP="${1:?usage: bundle-ffmpeg.sh /path/to/Audiobookify.app}"
DEST="$APP/Contents/Resources/ffmpeg"
LIBS="$DEST/lib"

rm -rf "$DEST"; mkdir -p "$LIBS"

for tool in ffmpeg ffprobe; do
    src=$(command -v "$tool") || { echo "!! $tool not on PATH"; exit 1; }
    cp "$src" "$DEST/$tool"
    chmod u+w "$DEST/$tool"
done

echo "==> Collecting the dependency closure"
python3 - "$DEST" <<'PY'
import os, shutil, subprocess, sys

dest = sys.argv[1]
libs = os.path.join(dest, "lib")

def deps(binary):
    out = subprocess.run(["otool", "-L", binary], capture_output=True, text=True).stdout
    found = []
    for line in out.splitlines()[1:]:
        path = line.strip().split(" ")[0]
        if path.startswith(("/usr/lib/", "/System/", "@")):
            continue
        found.append(path)
    return found

copied, queue = {}, [os.path.join(dest, t) for t in ("ffmpeg", "ffprobe")]
while queue:
    binary = queue.pop()
    for path in deps(binary):
        name = os.path.basename(path)
        if name in copied:
            continue
        target = os.path.join(libs, name)
        if os.path.exists(path):
            shutil.copy2(path, target)
            os.chmod(target, 0o755)
            copied[name] = target
            queue.append(target)

print(f"    {len(copied)} libraries")

# ffmpeg/ffprobe look in ../Resources/ffmpeg/lib; the libraries look beside
# themselves. Both end up entirely inside the bundle.
for tool in ("ffmpeg", "ffprobe"):
    binary = os.path.join(dest, tool)
    subprocess.run(["install_name_tool", "-add_rpath", "@executable_path/lib", binary],
                   capture_output=True)
    for path in deps(binary):
        subprocess.run(["install_name_tool", "-change", path,
                        "@rpath/" + os.path.basename(path), binary], check=True)

for name, target in copied.items():
    subprocess.run(["install_name_tool", "-id", "@rpath/" + name, target], check=True)
    subprocess.run(["install_name_tool", "-add_rpath", "@loader_path"], capture_output=True)
    subprocess.run(["install_name_tool", "-add_rpath", "@loader_path", target],
                   capture_output=True)
    for path in deps(target):
        subprocess.run(["install_name_tool", "-change", path,
                        "@rpath/" + os.path.basename(path), target], check=True)
PY

echo "==> Verifying nothing still points outside the bundle"
leaks=$(find "$DEST" -type f -perm +111 -exec otool -L {} \; 2>/dev/null \
        | grep -E "^\s+/(opt|usr/local)" | sort -u || true)
if [ -n "$leaks" ]; then
    echo "!! still referencing paths outside the bundle:"; echo "$leaks"; exit 1
fi
echo "==> ffmpeg bundled: $(du -sh "$DEST" | cut -f1)"
