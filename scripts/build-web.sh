#!/bin/sh
# Compiles the game to docs/emberwick.wasm with Embedded Swift.
#
# Needs a swift.org toolchain (Xcode's cannot target WebAssembly) and the Swift
# SDK for WebAssembly of exactly the same version. See the README.
#
#   SWIFT    the swift command to use       (default: swift)
#   SCRATCH  where to put build products    (default: .build/web)
set -eu
cd "$(dirname "$0")/.."
SWIFT=${SWIFT:-swift}
SCRATCH=${SCRATCH:-.build/web}

sdk=$("$SWIFT" sdk list 2>/dev/null | grep -E 'wasm-embedded$' | tail -n 1 || true)
if [ -z "$sdk" ]; then
    echo "No embedded WebAssembly SDK found. Install one with: swift sdk install <url>" >&2
    exit 1
fi
echo "Building with $sdk"

# A "reactor" is a library the page calls into, not a program that runs and exits.
EMBERWICK_WEB=1 "$SWIFT" build -c release --swift-sdk "$sdk" --product EmberwickWeb --scratch-path "$SCRATCH" \
    -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor -Xlinker -lswiftUnicodeDataTables

built=$SCRATCH/release/EmberwickWeb.wasm
if command -v wasm-opt >/dev/null; then
    # Only features every current browser has.
    wasm-opt -O3 --strip-debug --strip-producers \
        --enable-bulk-memory --enable-mutable-globals --enable-nontrapping-float-to-int \
        --enable-sign-ext --enable-multivalue --enable-reference-types \
        "$built" -o docs/emberwick.wasm
else
    echo "wasm-opt not found (brew install binaryen): the file will be several times larger" >&2
    cp "$built" docs/emberwick.wasm
fi
chmod 644 docs/emberwick.wasm
echo "docs/emberwick.wasm: $(wc -c < docs/emberwick.wasm) bytes, $(gzip -9c docs/emberwick.wasm | wc -c) gzipped"
