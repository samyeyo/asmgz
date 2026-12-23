#!/bin/sh
# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License
set -eu

case "$(uname -s)" in
Linux) ;;
*)
    echo "bench.sh supports Linux x86-64 only" >&2
    exit 1
    ;;
esac
case "$(uname -m)" in
x86_64|amd64) ;;
*)
    echo "bench.sh supports Linux x86-64 only" >&2
    exit 1
    ;;
esac

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD=${ASMGZ_BENCH_DIR:-"${TMPDIR:-/tmp}/asmgz-bench"}
ZLIB_VER=1.3.1
MINIZ_VER=3.0.2
ZLIB_URL="https://github.com/madler/zlib/releases/download/v${ZLIB_VER}/zlib-${ZLIB_VER}.tar.gz"
MINIZ_URL="https://github.com/richgel999/miniz/releases/download/${MINIZ_VER}/miniz-${MINIZ_VER}.zip"
CC=${CC:-cc}
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}

for tool in "$CC" make as tar unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "missing required tool: $tool" >&2
        exit 1
    fi
done

download() {
    url=$1
    dest=$2
    if [ -f "$dest" ]; then
        return
    fi
    echo "Downloading $url" >&2
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 -o "$dest.part" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$dest.part" "$url"
    else
        echo "need curl or wget to download sources" >&2
        exit 1
    fi
    mv "$dest.part" "$dest"
}

mkdir -p "$BUILD"
ZLIB_TGZ="$BUILD/zlib-${ZLIB_VER}.tar.gz"
MINIZ_ZIP="$BUILD/miniz-${MINIZ_VER}.zip"
download "$ZLIB_URL" "$ZLIB_TGZ"
download "$MINIZ_URL" "$MINIZ_ZIP"

ZLIB_DIR="$BUILD/zlib-${ZLIB_VER}"
if [ ! -f "$ZLIB_DIR/libz.a" ]; then
    echo "Building zlib ${ZLIB_VER}" >&2
    rm -rf "$ZLIB_DIR"
    tar -xzf "$ZLIB_TGZ" -C "$BUILD"
    (cd "$ZLIB_DIR" && ./configure --static >/dev/null && make -j"$JOBS" libz.a >/dev/null)
fi

MINIZ_DIR="$BUILD/miniz-${MINIZ_VER}"
MINIZ_FLAGS="-DMINIZ_NO_ZLIB_COMPATIBLE_NAMES -DMINIZ_NO_ARCHIVE_APIS -DMINIZ_NO_STDIO"
if [ ! -f "$MINIZ_DIR/miniz.o" ]; then
    echo "Building miniz ${MINIZ_VER}" >&2
    rm -rf "$MINIZ_DIR"
    mkdir -p "$MINIZ_DIR"
    unzip -q -o "$MINIZ_ZIP" -d "$MINIZ_DIR"
    $CC -O2 $MINIZ_FLAGS -c "$MINIZ_DIR/miniz.c" -o "$MINIZ_DIR/miniz.o"
fi

echo "Building asmgz" >&2
"$ROOT/build.sh" >/dev/null

BENCH_BIN="$BUILD/bench_asmgz"
echo "Compiling benchmark" >&2
$CC -O2 -I"$ROOT/src" -I"$ZLIB_DIR" -I"$MINIZ_DIR" \
    "$ROOT/tests/bench.c" "$ROOT/build/linux-x86_64/libasmgz.a" "$MINIZ_DIR/miniz.o" "$ZLIB_DIR/libz.a" \
    -o "$BENCH_BIN"

echo "Running benchmark" >&2
cd "$ROOT"
"$BENCH_BIN" "$ROOT/README.md" "$MINIZ_VER"
