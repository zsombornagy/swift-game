#!/bin/sh
# Compiles the game to one Emberwick.exe for 64-bit Windows, on a Mac or on Linux. It needs nothing beside it.
#
# Needs a swift.org toolchain (Xcode's has no Embedded Swift for other systems), MinGW and Python. See the README.
#
#   SWIFTC   the Swift compiler to use      (default: swiftc)
#   CLANG    a clang that can target x86    (default: the one beside that compiler)
#   SCRATCH  where to put build products    (default: .build/windows)
set -eu
cd "$(dirname "$0")/.."
SWIFTC=${SWIFTC:-swiftc}
SCRATCH=${SCRATCH:-.build/windows}
MINGW=x86_64-w64-mingw32
CLANG=${CLANG:-$("$SWIFTC" -print-target-info 2>/dev/null | sed -n 's/.*"runtimeResourcePath" *: *"\(.*\)\/lib\/swift".*/\1/p')/bin/clang}
command -v $MINGW-gcc >/dev/null || { echo "MinGW not found. Install it with: brew install mingw-w64" >&2; exit 1; }
mkdir -p "$SCRATCH"

sdl=$SCRATCH/SDL2-2.32.10/$MINGW
if [ ! -d "$sdl" ]; then
    archive=SDL2-devel-2.32.10-mingw.tar.gz
    curl -fL -o "$SCRATCH/$archive" "https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/$archive"
    echo "83a5d74012311edc3c0d40ea6faecbe57ad692aa033fa5dc273cc937e3938ff2  $SCRATCH/$archive" | shasum -a 256 -c -
    tar xzf "$SCRATCH/$archive" -C "$SCRATCH"
fi

# There is no Embedded Swift for Windows. But there is one for bare x86-64 machines, and up to LLVM's own language the
# two hardly differ. So Swift goes that far, and clang makes the code for Windows out of it. That holds as long as the
# two sides only pass each other numbers and pointers, never structs and never C's `long`.
swift() {
    "$SWIFTC" -target x86_64-unknown-none-elf -enable-experimental-feature Embedded -wmo -O \
        -Xfrontend -disable-stack-protector -I Sources/CWindows -I "$SCRATCH" "$@"
}
# No file has a space in its name.
swift -module-name EmberwickCore -swift-version 6 -parse-as-library -emit-module -emit-module-path "$SCRATCH/EmberwickCore.swiftmodule" \
    $(find Sources/EmberwickCore -name '*.swift' | sort)
# This takes in whatever it uses of the core. The rules of Swift 6 would ask for the main actor, which this Swift does
# not have. There is one thread.
swift -module-name Emberwick -swift-version 5 -I Sources/CSDL2 -Xcc -I"$sdl/include/SDL2" Sources/Emberwick/*.swift \
    -emit-ir -o "$SCRATCH/Emberwick.ll"
sed '/^target datalayout/d; /^target triple/d' "$SCRATCH/Emberwick.ll" > "$SCRATCH/windows.ll"
"$CLANG" -target $MINGW -O2 -Wno-override-module -c "$SCRATCH/windows.ll" -o "$SCRATCH/Emberwick.o"

python3 scripts/make-icon.py "$SCRATCH/icon.ico"
echo '1 ICON "icon.ico"' > "$SCRATCH/icon.rc"
$MINGW-windres -I "$SCRATCH" "$SCRATCH/icon.rc" "$SCRATCH/icon.o"

$MINGW-gcc -static -mwindows -s -o "$SCRATCH/Emberwick.exe" \
    "$SCRATCH/Emberwick.o" "$SCRATCH/icon.o" "$sdl/lib/libSDL2.a" \
    -lm -ldinput8 -ldxguid -luser32 -lgdi32 -lwinmm -limm32 -lole32 -loleaut32 -lshell32 -lsetupapi -lversion -luuid -ladvapi32
echo "$SCRATCH/Emberwick.exe: $(wc -c < "$SCRATCH/Emberwick.exe") bytes"
