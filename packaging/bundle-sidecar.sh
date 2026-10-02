#!/bin/bash
# Put a self-contained Python and the converter inside the app bundle.
#
# uv installs CPython from python-build-standalone, which is relocatable (its
# binaries reference @rpath/libpython…, not an absolute path), so it can simply
# be copied into Resources and still run. That is the whole reason this is a
# copy rather than a freeze step.
set -euo pipefail

APP="${1:?usage: bundle-sidecar.sh /path/to/Audiobookify.app}"
HERE="$(cd "$(dirname "$0")" && pwd)"
CLI="$HERE/../cli"
DEST="$APP/Contents/Resources/sidecar"

BASE=$("$CLI/.venv/bin/python3" -c 'import sys; print(sys.base_prefix)')
echo "==> Python from: $BASE"

rm -rf "$DEST"
mkdir -p "$DEST"
# -L resolves symlinks so nothing points back outside the bundle.
cp -RL "$BASE/bin" "$BASE/lib" "$DEST/"

SITE="$DEST/lib/python3.12/site-packages"
rm -rf "$SITE"/* 2>/dev/null || true
cp -RL "$CLI/.venv/lib/python3.12/site-packages/." "$SITE/"

# The converter itself, so `python -m audiobookify.sidecar` resolves.
rm -rf "$DEST/audiobookify"
cp -R "$CLI/audiobookify" "$DEST/audiobookify"

# The dev venv installs the converter editable; its .pth would point the bundle back at the repo.
rm -rf "$SITE"/_editable_impl_audiobookify*.pth "$SITE"/__editable__*audiobookify* "$SITE"/audiobookify-*.dist-info

echo "==> Pruning things a shipped app never needs"
rm -rf "$SITE/PyObjCTest" "$SITE/pip" "$SITE/setuptools" "$SITE/pkg_resources"
# Headers and CMake files for building torch extensions; inference never reads them.
rm -rf "$SITE/torch/include" "$SITE/torch/share"
find "$DEST" -name "__pycache__" -type d -prune -exec rm -rf {} + 2>/dev/null || true
# A coding tool's session state (.omc) can sit beside the source; it is never shipped.
find "$DEST" -name ".omc" -type d -prune -exec rm -rf {} + 2>/dev/null || true
find "$DEST" -name "*.pyc" -delete 2>/dev/null || true
# (bytecode is regenerated below, before signing)
find "$DEST" -name "tests" -type d -path "*/site-packages/*" -prune -exec rm -rf {} + 2>/dev/null || true
rm -rf "$DEST/lib/python3.12/test" "$DEST/lib/python3.12/idlelib" \
       "$DEST/lib/python3.12/tkinter" "$DEST/lib/python3.12/turtledemo" \
       "$DEST/lib/python3.12/lib2to3" 2>/dev/null || true

# espeak-ng keeps its data directory in a fixed 160-byte buffer and silently
# falls back to a compiled-in CI path when given anything longer, producing no
# speech at all. The path inside site-packages is ~171 characters, so a shallow
# copy goes next to the sidecar where the path stays short.
echo "==> Placing espeak data at a short path"
SRC="$SITE/piper/espeak-ng-data"
if [ -d "$SRC" ]; then
    rm -rf "$APP/Contents/Resources/espeak-ng-data"
    cp -RL "$SRC" "$APP/Contents/Resources/espeak-ng-data"
    echo "    $(du -sh "$APP/Contents/Resources/espeak-ng-data" | cut -f1) at Contents/Resources/espeak-ng-data"
else
    echo "!! espeak-ng-data not found in site-packages"; exit 1
fi

# Pre-compile bytecode NOW, before signing.
#
# Otherwise the first run writes __pycache__/*.pyc into a bundle that has
# already been sealed, and macOS reports "a sealed resource is missing or
# invalid" -- the app is signed on Monday and broken on Tuesday. Compiling here
# means the .pyc files exist at signing time and are part of the seal, and the
# app also starts faster. The sidecar additionally runs with
# PYTHONDONTWRITEBYTECODE so nothing new is ever written inside the bundle.
echo "==> Pre-compiling bytecode so the signature stays sealed"
"$DEST/bin/python3" -m compileall -q -f "$DEST/lib/python3.12" "$DEST/audiobookify" \
    > /dev/null 2>&1 || true
echo "    $(find "$DEST" -name '*.pyc' | wc -l | tr -d ' ') .pyc files"

echo "==> Sidecar bundled: $(du -sh "$DEST" | cut -f1)"
