#!/bin/bash
# Builds espeak-ng exactly as Piper does (same commit, same options) for the
# Mac, the iPhone and the iPhone simulator, and the data it reads at runtime.
set -euo pipefail
cd "$(dirname "$0")"
COMMIT=724808c
WORK="$PWD/build"
SRC="$WORK/espeak-ng"
OPTS=(-DBUILD_SHARED_LIBS=OFF -DUSE_ASYNC=OFF -DUSE_MBROLA=OFF -DUSE_LIBSONIC=OFF
      -DUSE_LIBPCAUDIO=OFF -DUSE_KLATT=OFF -DUSE_SPEECHPLAYER=OFF -DEXTRA_ru=ON
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON)

mkdir -p "$WORK"
[ -d "$SRC" ] || git clone https://github.com/espeak-ng/espeak-ng.git "$SRC"
git -C "$SRC" checkout --quiet "$COMMIT"

build() {  # name, extra cmake args...
  local name=$1; shift
  cmake -S "$SRC" -B "$WORK/$name" "${OPTS[@]}" "$@" \
        -DCMAKE_INSTALL_PREFIX="$WORK/$name/install" \
        "-DCMAKE_C_FLAGS=-D_FILE_OFFSET_BITS=64 -I$SRC/src/ucd-tools/src/include"
  cmake --build "$WORK/$name" --target espeak-ng ucd -j8
  # One library per slice: the ucd tables espeak-ng needs, merged in.
  libtool -static -o "$WORK/$name/libespeak-ng.a" \
    "$(find "$WORK/$name/src" -name 'libespeak-ng.a' | head -1)" \
    "$(find "$WORK/$name/src" -name 'libucd.a' | head -1)"
}

# The Mac build also compiles the voice data, which is the same on every platform.
build macos -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
cmake --build "$WORK/macos" -j8
cmake --install "$WORK/macos"
# On iOS CMake makes every executable an app bundle, and the command-line
# program's install rule then fails; only the library is built there anyway.
build ios -DCMAKE_MACOSX_BUNDLE=OFF -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
          -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DCMAKE_OSX_SYSROOT=iphoneos
build sim -DCMAKE_MACOSX_BUNDLE=OFF -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
          -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DCMAKE_OSX_SYSROOT=iphonesimulator

HEADERS="$WORK/headers"
rm -rf "$HEADERS" && mkdir -p "$HEADERS/espeak-ng"
cp "$SRC/src/include/espeak-ng/speak_lib.h" "$SRC/src/include/espeak-ng/espeak_ng.h" "$HEADERS/espeak-ng/"
cat > "$HEADERS/module.modulemap" <<'MAP'
module CEspeakNG {
    header "espeak-ng/speak_lib.h"
    link "espeak-ng"
    export *
}
MAP

rm -rf espeak-ng.xcframework
xcodebuild -create-xcframework \
  -library "$WORK/macos/libespeak-ng.a" -headers "$HEADERS" \
  -library "$WORK/ios/libespeak-ng.a" -headers "$HEADERS" \
  -library "$WORK/sim/libespeak-ng.a" -headers "$HEADERS" \
  -output espeak-ng.xcframework

# Only the files Slovak and English need. The full set is 20 MB.
DATA_SRC="$WORK/macos/install/share/espeak-ng-data"
DATA="../Sources/AudiobookifyKit/Resources/espeak-ng-data"
rm -rf "$DATA" && mkdir -p "$DATA"
cp "$DATA_SRC"/{phondata,phonindex,phontab,intonations,sk_dict,en_dict} "$DATA/"
cp -R "$DATA_SRC/lang" "$DATA_SRC/voices" "$DATA/"
echo "espeak-ng $COMMIT ready: $(du -sh espeak-ng.xcframework | cut -f1), data $(du -sh "$DATA" | cut -f1)"
