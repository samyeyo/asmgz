#!/bin/sh
# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
usage: ./build.sh [options]

Options:
  --target NAME        select target (default: host target)
                       win64, win32, winarm64, linux-x86_64, linux-i686,
                       linux-arm64, macos-arm64, ios-arm64, android-arm64
  --toolchain NAME     select tool set (default: auto)
                       auto, msvc, llvm, mingw, gnu, cc
  --fallback           use the CRC byte table (no hardware CRC check)
  --config             print detected platform, tools, and outputs
  --clean              remove output files for the selected target
  --install            build and install the header and libraries
  --uninstall          remove the installed header and libraries
  --help, -h           print this help

Environment:
  CC, AS, AR, LD       override tools used by the selected tool set
  ASFLAGS, CFLAGS, LDFLAGS
                       add assemble/compile flags or link flags
  TARGET, TOOLCHAIN    default values for --target and --toolchain
  PREFIX               install prefix (default: /usr/local)
  DESTDIR              staging directory added before PREFIX
  Install paths are $PREFIX/include/asmgz.h and $PREFIX/lib/libasmgz.*
EOF
}

UNAME_S=$(uname -s 2>/dev/null || echo unknown)
case "$UNAME_S" in
MINGW*|MSYS*|CYGWIN*)
    exec cmd //c build.bat "$@"
    ;;
esac

TARGET_ARG=${TARGET:-}
TOOLCHAIN_ARG=${TOOLCHAIN:-}
FALLBACK=0
CONFIG=0
CLEAN=0
INSTALL=0
UNINSTALL=0

while [ $# -gt 0 ]; do
    case "$1" in
    --target)
        [ $# -ge 2 ] || die "--target needs a value"
        TARGET_ARG=$2
        shift 2
        ;;
    --target=*)
        TARGET_ARG=${1#--target=}
        [ -n "$TARGET_ARG" ] || die "--target needs a value"
        shift
        ;;
    --toolchain)
        [ $# -ge 2 ] || die "--toolchain needs a value"
        TOOLCHAIN_ARG=$2
        shift 2
        ;;
    --toolchain=*)
        TOOLCHAIN_ARG=${1#--toolchain=}
        [ -n "$TOOLCHAIN_ARG" ] || die "--toolchain needs a value"
        shift
        ;;
    --fallback)
        FALLBACK=1
        shift
        ;;
    --config)
        CONFIG=1
        shift
        ;;
    --clean)
        CLEAN=1
        shift
        ;;
    --install)
        INSTALL=1
        shift
        ;;
    --uninstall)
        UNINSTALL=1
        shift
        ;;
    --help|-h)
        usage
        exit 0
        ;;
    --*)
        die "unknown option: $1 (see --help)"
        ;;
    *)
        die "unknown argument: $1 (positional arguments are not supported; see --help)"
        ;;
    esac
done

ACTION_COUNT=$((CONFIG + CLEAN + INSTALL + UNINSTALL))
if [ "$ACTION_COUNT" -gt 1 ]; then
    die "--config, --clean, --install, and --uninstall cannot be combined"
fi

if [ -z "$TOOLCHAIN_ARG" ]; then
    TOOLCHAIN_ARG=auto
fi

case "$UNAME_S" in
Linux) OS_LABEL=linux ;;
Darwin) OS_LABEL=macos ;;
*) OS_LABEL=$UNAME_S ;;
esac
if [ "$OS_LABEL" = linux ] && [ "$(uname -o 2>/dev/null || true)" = Android ]; then
    OS_LABEL=android
fi

MACHINE=$(uname -m 2>/dev/null || echo unknown)
case "$MACHINE" in
x86_64|amd64) CPU=x64 ;;
i386|i486|i586|i686) CPU=x86 ;;
aarch64|arm64) CPU=arm64 ;;
*) CPU=$MACHINE ;;
esac

if [ -z "$TARGET_ARG" ]; then
    case "$OS_LABEL" in
    macos)
        TARGET_ARG=macos-arm64
        ;;
    linux)
        case "$CPU" in
        x64) TARGET_ARG=linux-x86_64 ;;
        x86) TARGET_ARG=linux-i686 ;;
        arm64) TARGET_ARG=linux-arm64 ;;
        *) die "cannot detect a target for Linux CPU: $CPU (use --target=NAME)" ;;
        esac
        ;;
    android)
        case "$CPU" in
        arm64) TARGET_ARG=android-arm64 ;;
        *) die "cannot detect a target for Android CPU: $CPU (use --target=NAME)" ;;
        esac
        ;;
    *)
        die "cannot detect a target for OS: $UNAME_S (use --target=NAME)"
        ;;
    esac
fi

case "$TARGET_ARG" in
win64|win32|winarm64|linux-x86_64|linux-i686|linux-arm64|macos-arm64|ios-arm64|android-arm64) ;;
*)
    die "unknown target: $TARGET_ARG (use win64, win32, winarm64, linux-x86_64, linux-i686, linux-arm64, macos-arm64, ios-arm64, or android-arm64)"
    ;;
esac

case "$TOOLCHAIN_ARG" in
auto|msvc|llvm|mingw|gnu|cc) ;;
*)
    die "unknown toolchain: $TOOLCHAIN_ARG (use auto, msvc, llvm, mingw, gnu, or cc)"
    ;;
esac

validate_explicit_toolchain() {
    if [ "$TOOLCHAIN_ARG" = "auto" ]; then
        return 0
    fi
    case "$TARGET_ARG:$TOOLCHAIN_ARG" in
    winarm64:msvc|win64:msvc|win32:msvc)
        die "the msvc toolchain is available only in build.bat on Windows"
        ;;
    winarm64:*)
        die "winarm64 supports the msvc toolchain only; use build.bat on Windows"
        ;;
    win64:llvm|win32:llvm|win64:mingw|win32:mingw|linux-x86_64:gnu|linux-i686:gnu|linux-x86_64:cc|linux-i686:cc|linux-arm64:cc|macos-arm64:cc|ios-arm64:cc|android-arm64:cc)
        ;;
    *)
        die "toolchain $TOOLCHAIN_ARG is not supported for target $TARGET_ARG"
        ;;
    esac
}
validate_explicit_toolchain

OBJ_NAMES="crc inflate deflate tables"
case "$TARGET_ARG" in
linux-x86_64)
    OUT=build/linux-x86_64
    SRC_DIR=src/x86_64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.so
    ;;
linux-i686)
    OUT=build/linux-i686
    SRC_DIR=src/i686
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.so
    ;;
linux-arm64)
    OUT=build/linux-arm64
    SRC_DIR=src/arm64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.so
    ;;
macos-arm64)
    OUT=build/macos-arm64
    SRC_DIR=src/arm64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.dylib
    ;;
ios-arm64)
    OUT=build/ios-arm64
    SRC_DIR=src/arm64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.dylib
    ;;
android-arm64)
    OUT=build/android-arm64
    SRC_DIR=src/arm64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.so
    ;;
win64)
    OUT=build/win64
    SRC_DIR=src/win64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.dll
    ;;
win32)
    OUT=build/win32
    SRC_DIR=src/win32
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.dll
    ;;
winarm64)
    OUT=build/winarm64
    SRC_DIR=src/winarm64
    LIB_OUT=libasmgz.a
    SHLIB_OUT=libasmgz.dll
    ;;
esac

OUT_PREFIX="$OUT/"

case "$TARGET_ARG" in
win64|win32|winarm64)
    if [ "$INSTALL" -eq 1 ] || [ "$UNINSTALL" -eq 1 ]; then
        die "--install and --uninstall are supported only for POSIX targets"
    fi
    ;;
esac

PREFIX=${PREFIX:-/usr/local}
DESTDIR=${DESTDIR:-}
INSTALL_INCLUDE_DIR="${DESTDIR}${PREFIX%/}/include"
INSTALL_LIB_DIR="${DESTDIR}${PREFIX%/}/lib"

remove_installed() {
    if [ -e "$1" ] || [ -L "$1" ]; then
        rm -f "$1"
        echo "removed $1"
    fi
}

if [ "$UNINSTALL" -eq 1 ]; then
    remove_installed "$INSTALL_INCLUDE_DIR/asmgz.h"
    remove_installed "$INSTALL_LIB_DIR/$LIB_OUT"
    remove_installed "$INSTALL_LIB_DIR/$SHLIB_OUT"
    exit 0
fi

install_outputs() {
    [ -f "$OUT_PREFIX$LIB_OUT" ] || die "missing $OUT_PREFIX$LIB_OUT"
    [ -f "$OUT_PREFIX$SHLIB_OUT" ] || die "missing $OUT_PREFIX$SHLIB_OUT"
    mkdir -p "$INSTALL_INCLUDE_DIR" "$INSTALL_LIB_DIR"
    cp src/asmgz.h "$INSTALL_INCLUDE_DIR/asmgz.h"
    chmod 644 "$INSTALL_INCLUDE_DIR/asmgz.h"
    echo "installed $INSTALL_INCLUDE_DIR/asmgz.h"
    cp "$OUT_PREFIX$LIB_OUT" "$INSTALL_LIB_DIR/$LIB_OUT"
    chmod 644 "$INSTALL_LIB_DIR/$LIB_OUT"
    echo "installed $INSTALL_LIB_DIR/$LIB_OUT"
    cp "$OUT_PREFIX$SHLIB_OUT" "$INSTALL_LIB_DIR/$SHLIB_OUT"
    chmod 755 "$INSTALL_LIB_DIR/$SHLIB_OUT"
    echo "installed $INSTALL_LIB_DIR/$SHLIB_OUT"
}

OBJECTS=
for name in $OBJ_NAMES; do
    OBJECTS="$OBJECTS $OUT_PREFIX$name.o"
done
OBJECTS=${OBJECTS# }

clean_outputs() {
    case "$TARGET_ARG" in
    win64|win32|winarm64)
        for name in $OBJ_NAMES; do
            rm -f "$OUT_PREFIX$name.o" "$OUT_PREFIX$name.obj"
        done
        rm -f "$OUT_PREFIX$LIB_OUT" "$OUT_PREFIX$SHLIB_OUT" \
            "${OUT_PREFIX}libasmgz.dll.a" "${OUT_PREFIX}libasmgz.dll.exp"
        ;;
    linux-x86_64)
        for name in $OBJ_NAMES; do
            rm -f "$OUT_PREFIX$name.o" "$name.o"
        done
        rm -f "$OUT_PREFIX$LIB_OUT" "$OUT_PREFIX$SHLIB_OUT" \
            "$LIB_OUT" "$SHLIB_OUT"
        ;;
    *)
        for name in $OBJ_NAMES; do
            rm -f "$OUT_PREFIX$name.o"
        done
        rm -f "$OUT_PREFIX$LIB_OUT" "$OUT_PREFIX$SHLIB_OUT"
        ;;
    esac
}

if [ "$CLEAN" -eq 1 ]; then
    clean_outputs
    exit 0
fi

MISSING_TOOL=
CC_PATH=
AS_PATH=
ASM_PATH=
AR_PATH=
LD_PATH=
CC_KIND=
TOOLCHAIN_RESOLVED=

setup_gnu() {
    CC_PATH=
    ASM_PATH=
    AS_PATH=$(command -v "${AS:-as}" 2>/dev/null) || {
        MISSING_TOOL=${AS:-as}
        return 1
    }
    AR_PATH=$(command -v "${AR:-ar}" 2>/dev/null) || {
        MISSING_TOOL=${AR:-ar}
        return 1
    }
    LD_PATH=$(command -v "${LD:-ld}" 2>/dev/null) || {
        MISSING_TOOL=${LD:-ld}
        return 1
    }
    TOOLCHAIN_RESOLVED=gnu
}

setup_cc() {
    AS_PATH=
    ASM_PATH=
    CC_PATH=$(command -v "${CC:-cc}" 2>/dev/null) || {
        MISSING_TOOL=${CC:-cc}
        return 1
    }
    AR_PATH=$(command -v "${AR:-ar}" 2>/dev/null) || {
        MISSING_TOOL=${AR:-ar}
        return 1
    }
    LD_PATH=
    TOOLCHAIN_RESOLVED=cc
}

setup_llvm() {
    AS_PATH=
    ASM_PATH=
    CC_PATH=
    AR_PATH=
    LD_PATH=
    if [ -n "${CC:-}" ]; then
        CC_PATH=$(command -v "$CC" 2>/dev/null) || {
            MISSING_TOOL=$CC
            return 1
        }
    elif CC_PATH=$(command -v clang 2>/dev/null); then
        :
    elif CC_PATH=$(command -v clang-cl 2>/dev/null); then
        :
    else
        MISSING_TOOL=clang
        return 1
    fi
    if [ -n "${LD:-}" ]; then
        LD_PATH=$(command -v "$LD" 2>/dev/null) || {
            MISSING_TOOL=$LD
            return 1
        }
    else
        LD_PATH=$(command -v lld-link 2>/dev/null) || {
            MISSING_TOOL=lld-link
            return 1
        }
    fi
    if [ -n "${AR:-}" ]; then
        AR_PATH=$(command -v "$AR" 2>/dev/null) || {
            MISSING_TOOL=$AR
            return 1
        }
    elif AR_PATH=$(command -v llvm-ar 2>/dev/null); then
        :
    elif AR_PATH=$(command -v ar 2>/dev/null); then
        :
    else
        MISSING_TOOL=llvm-ar
        return 1
    fi
    case "${CC_PATH##*/}" in
    *clang-cl*) CC_KIND=clangcl ;;
    *clang*) CC_KIND=clang ;;
    *)
        MISSING_TOOL="$CC_PATH (not a clang compiler)"
        return 1
        ;;
    esac
    TOOLCHAIN_RESOLVED=llvm
}

setup_mingw() {
    AS_PATH=
    ASM_PATH=
    CC_PATH=
    AR_PATH=
    LD_PATH=
    if [ "$TARGET_ARG" = "win64" ]; then
        MINGW_PREFIX=x86_64-w64-mingw32
        MINGW_ARCH=x86_64
    else
        MINGW_PREFIX=i686-w64-mingw32
        MINGW_ARCH=i686
    fi
    if [ -n "${CC:-}" ]; then
        CC_PATH=$(command -v "$CC" 2>/dev/null) || {
            MISSING_TOOL=$CC
            return 1
        }
    elif CC_PATH=$(command -v "${MINGW_PREFIX}-gcc" 2>/dev/null); then
        :
    elif CC_PATH=$(command -v gcc 2>/dev/null); then
        :
    else
        MISSING_TOOL="${MINGW_PREFIX}-gcc"
        return 1
    fi
    GCC_MACHINE=$("$CC_PATH" -dumpmachine 2>/dev/null || true)
    case "$GCC_MACHINE" in
    *mingw*) ;;
    *)
        MISSING_TOOL="$CC_PATH (not a MinGW compiler: ${GCC_MACHINE:-unknown})"
        return 1
        ;;
    esac
    case "$GCC_MACHINE" in
    *"$MINGW_ARCH"*) ;;
    *)
        MISSING_TOOL="$CC_PATH (wrong target architecture: $GCC_MACHINE)"
        return 1
        ;;
    esac
    if [ -n "${AR:-}" ]; then
        AR_PATH=$(command -v "$AR" 2>/dev/null) || {
            MISSING_TOOL=$AR
            return 1
        }
    elif AR_PATH=$(command -v "${MINGW_PREFIX}-ar" 2>/dev/null); then
        :
    elif AR_PATH=$(command -v ar 2>/dev/null); then
        :
    else
        MISSING_TOOL="${MINGW_PREFIX}-ar"
        return 1
    fi
    LD_PATH=$CC_PATH
    TOOLCHAIN_RESOLVED=mingw
}

if [ "$TOOLCHAIN_ARG" = "auto" ]; then
    case "$TARGET_ARG" in
    winarm64)
        die "winarm64 supports the msvc toolchain only; use build.bat on Windows"
        ;;
    win64|win32)
        if setup_llvm; then
            :
        elif setup_mingw; then
            :
        else
            die "no supported toolchain found for $TARGET_ARG (missing: $MISSING_TOOL; use --toolchain=NAME)"
        fi
        ;;
    linux-x86_64|linux-i686)
        if setup_gnu; then
            :
        elif setup_cc; then
            :
        else
            die "no supported toolchain found for $TARGET_ARG (missing: $MISSING_TOOL; use --toolchain=NAME)"
        fi
        ;;
    linux-arm64|macos-arm64|ios-arm64|android-arm64)
        if setup_cc; then
            :
        else
            die "no supported toolchain found for $TARGET_ARG (missing: $MISSING_TOOL; use --toolchain=NAME)"
        fi
        ;;
    esac
else
    case "$TARGET_ARG:$TOOLCHAIN_ARG" in
    win64:llvm|win32:llvm)
        setup_llvm || die "required tools for llvm were not found (missing: $MISSING_TOOL)"
        ;;
    win64:mingw|win32:mingw)
        setup_mingw || die "required tools for mingw were not found (missing: $MISSING_TOOL)"
        ;;
    linux-x86_64:gnu|linux-i686:gnu)
        setup_gnu || die "required tools for gnu were not found (missing: $MISSING_TOOL)"
        ;;
    linux-x86_64:cc|linux-i686:cc|linux-arm64:cc|macos-arm64:cc|ios-arm64:cc|android-arm64:cc)
        setup_cc || die "required tools for cc were not found (missing: $MISSING_TOOL)"
        ;;
    esac
fi

case "$TARGET_ARG" in
win64|win32|winarm64)
    OUTPUTS="crc.o inflate.o deflate.o tables.o libasmgz.a libasmgz.dll libasmgz.dll.a"
    ;;
*)
    OUTPUTS="crc.o inflate.o deflate.o tables.o $LIB_OUT $SHLIB_OUT"
    ;;
esac

config_info() {
    echo "OS: $OS_LABEL"
    echo "CPU: $CPU"
    echo "Target: $TARGET_ARG"
    echo "Toolchain: $TOOLCHAIN_RESOLVED"
    case "$TOOLCHAIN_RESOLVED" in
    gnu)
        echo "Compiler: (not used)"
        echo "Assembler: $AS_PATH"
        echo "Archiver: $AR_PATH"
        echo "Linker: $LD_PATH"
        ;;
    cc)
        echo "Compiler: $CC_PATH"
        echo "Assembler: (via compiler)"
        echo "Archiver: $AR_PATH"
        echo "Linker: (via compiler)"
        ;;
    llvm)
        echo "Compiler: $CC_PATH"
        echo "Assembler: (via compiler)"
        echo "Archiver: $AR_PATH"
        echo "Linker: $LD_PATH"
        ;;
    mingw)
        echo "Compiler: $CC_PATH"
        echo "Assembler: (via compiler)"
        echo "Archiver: $AR_PATH"
        echo "Linker: (via compiler)"
        ;;
    esac
    echo "Output dir: $OUT"
    echo "Outputs: $OUTPUTS"
    if [ "$FALLBACK" -eq 1 ]; then
        echo "Fallback: yes"
    else
        echo "Fallback: no"
    fi
}

if [ "$CONFIG" -eq 1 ]; then
    config_info
    exit 0
fi

CF=${CFLAGS:-}
LF=${LDFLAGS:-}

build_gnu() {
    case "$TARGET_ARG" in
    linux-x86_64) default_asflags="--64 --noexecstack" ;;
    linux-i686) default_asflags="--32 --noexecstack" ;;
    esac
    AF=${ASFLAGS:-$default_asflags}
    FB_FLAG=
    if [ "$FALLBACK" -eq 1 ]; then
        FB_FLAG="--defsym ASMGZ_FORCE_CRC_TABLE=1"
    fi
    mkdir -p "$OUT"
    for name in $OBJ_NAMES; do
        "$AS_PATH" $AF $FB_FLAG -o "$OUT_PREFIX$name.o" "$SRC_DIR/$name.s"
    done
    rm -f "$OUT_PREFIX$LIB_OUT" "$OUT_PREFIX$SHLIB_OUT"
    "$AR_PATH" rcs "$OUT_PREFIX$LIB_OUT" $OBJECTS
    if [ "$TARGET_ARG" = "linux-i686" ]; then
        "$LD_PATH" -m elf_i386 $LF -shared -o "$OUT_PREFIX$SHLIB_OUT" $OBJECTS
    else
        "$LD_PATH" $LF -shared -o "$OUT_PREFIX$SHLIB_OUT" $OBJECTS
    fi
}

build_cc() {
    TARGET_FLAGS=
    default_asflags=
    FB_FLAG=
    case "$TARGET_ARG" in
    linux-arm64)
        default_asflags="-x assembler-with-cpp"
        if [ -n "${LINUX_ARM64_TRIPLE:-}" ]; then
            TARGET_FLAGS="-target $LINUX_ARM64_TRIPLE"
        fi
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-DASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    macos-arm64)
        default_asflags="-x assembler-with-cpp"
        MACOS_TRIPLE=${MACOS_TRIPLE:-arm64-apple-macos11}
        TARGET_FLAGS="-target $MACOS_TRIPLE"
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-DASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    ios-arm64)
        default_asflags="-x assembler-with-cpp"
        IOS_TRIPLE=${IOS_TRIPLE:-arm64-apple-ios11}
        if [ -n "${IOS_SDK:-}" ]; then
            IOS_SDK_PATH=$IOS_SDK
        else
            IOS_SDK_PATH=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || true)
        fi
        [ -n "$IOS_SDK_PATH" ] || die "iOS SDK not found (install Xcode, or set IOS_SDK to the SDK path)"
        TARGET_FLAGS="-target $IOS_TRIPLE -isysroot $IOS_SDK_PATH"
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-DASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    android-arm64)
        default_asflags="-x assembler-with-cpp"
        if [ -n "${ANDROID_TRIPLE:-}" ]; then
            TARGET_FLAGS="-target $ANDROID_TRIPLE"
        fi
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-DASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    linux-i686)
        TARGET_FLAGS="-m32"
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-Wa,--defsym,ASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    *)
        if [ "$FALLBACK" -eq 1 ]; then
            FB_FLAG="-Wa,--defsym,ASMGZ_FORCE_CRC_TABLE=1"
        fi
        ;;
    esac
    AF=${ASFLAGS:-$default_asflags}
    mkdir -p "$OUT"
    for name in $OBJ_NAMES; do
        "$CC_PATH" $CF $AF $TARGET_FLAGS $FB_FLAG -c "$SRC_DIR/$name.s" -o "$OUT_PREFIX$name.o"
    done
    rm -f "$OUT_PREFIX$LIB_OUT" "$OUT_PREFIX$SHLIB_OUT"
    "$AR_PATH" rcs "$OUT_PREFIX$LIB_OUT" $OBJECTS
    if [ "$TARGET_ARG" = "macos-arm64" ] || [ "$TARGET_ARG" = "ios-arm64" ]; then
        "$CC_PATH" $CF $TARGET_FLAGS -dynamiclib -nostdlib -lSystem \
            -Wl,-install_name,@rpath/libasmgz.dylib $LF -o "$OUT_PREFIX$SHLIB_OUT" $OBJECTS
    else
        "$CC_PATH" $CF $TARGET_FLAGS -shared -nostdlib $LF -o "$OUT_PREFIX$SHLIB_OUT" $OBJECTS
    fi
}

build_llvm_posix() {
    if [ "$TARGET_ARG" = "win64" ]; then
        TRIPLE=x86_64-w64-windows-gnu
        MACHINE_NAME=x64
        SAFESEH=
    else
        TRIPLE=i686-w64-windows-gnu
        MACHINE_NAME=x86
        SAFESEH=/safeseh:no
    fi
    AF=${ASFLAGS:-}
    mkdir -p "$OUT"
    if [ "$CC_KIND" = "clangcl" ]; then
        CL_FB_FLAG=
        if [ "$FALLBACK" -eq 1 ]; then
            CL_FB_FLAG="/clang:-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
        fi
        for name in $OBJ_NAMES; do
            "$CC_PATH" /nologo /c /Fo"$OUT_PREFIX$name.o" /clang:--target=$TRIPLE \
                $CL_FB_FLAG $CF $AF "$SRC_DIR/$name.s"
        done
    else
        LLVM_FB_FLAG=
        if [ "$FALLBACK" -eq 1 ]; then
            LLVM_FB_FLAG="-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
        fi
        for name in $OBJ_NAMES; do
            "$CC_PATH" --target="$TRIPLE" $CF $AF $LLVM_FB_FLAG \
                -c "$SRC_DIR/$name.s" -o "$OUT_PREFIX$name.o"
        done
    fi
    rm -f "${OUT_PREFIX}libasmgz.a" "${OUT_PREFIX}libasmgz.dll" "${OUT_PREFIX}libasmgz.dll.a"
    "$AR_PATH" rcs "${OUT_PREFIX}libasmgz.a" $OBJECTS
    "$LD_PATH" /nologo /dll /noentry /nodefaultlib /machine:$MACHINE_NAME \
        $SAFESEH $LF /out:"${OUT_PREFIX}libasmgz.dll" \
        /implib:"${OUT_PREFIX}libasmgz.dll.a" /def:src/asmgz.def $OBJECTS
}

build_mingw_posix() {
    AF=${ASFLAGS:-}
    MINGW_FB_FLAG=
    if [ "$FALLBACK" -eq 1 ]; then
        MINGW_FB_FLAG="-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
    fi
    mkdir -p "$OUT"
    for name in $OBJ_NAMES; do
        "$CC_PATH" -c $CF $AF $MINGW_FB_FLAG \
            "$SRC_DIR/$name.s" -o "$OUT_PREFIX$name.o"
    done
    rm -f "${OUT_PREFIX}libasmgz.a" "${OUT_PREFIX}libasmgz.dll" "${OUT_PREFIX}libasmgz.dll.a"
    "$AR_PATH" rcs "${OUT_PREFIX}libasmgz.a" $OBJECTS
    "$CC_PATH" -shared -nostdlib -nodefaultlibs $LF \
        -o "${OUT_PREFIX}libasmgz.dll" $OBJECTS src/asmgz.def \
        "-Wl,--out-implib,${OUT_PREFIX}libasmgz.dll.a" -Wl,-e,0
}

case "$TOOLCHAIN_RESOLVED" in
gnu) build_gnu ;;
cc) build_cc ;;
llvm) build_llvm_posix ;;
mingw) build_mingw_posix ;;
esac

echo "built $OUT_PREFIX$LIB_OUT"
if [ "$TARGET_ARG" = "macos-arm64" ]; then
    echo "built $OUT_PREFIX$SHLIB_OUT"
elif [ "${TARGET_ARG#win}" != "$TARGET_ARG" ]; then
    echo "built ${OUT_PREFIX}libasmgz.dll"
    echo "built ${OUT_PREFIX}libasmgz.dll.a"
else
    echo "built $OUT_PREFIX$SHLIB_OUT"
fi

if [ "$INSTALL" -eq 1 ]; then
    install_outputs
fi
