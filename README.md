<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="doc/asmgz-dark.jpeg">
  <source media="(prefers-color-scheme: light)" srcset="doc/asmgz-light.jpeg">
  <img alt="asmgz logo" src="doc/asmgz-light.jpeg" width="300">
</picture>

Tiny pure-assembly compression library
<p align="center">
<img src="https://img.shields.io/badge/Linux-FCC624?style=flat&logo=linux&logoColor=black" alt="Linux">
<img src="https://img.shields.io/badge/macOS-3A3A3C?style=flat&logo=apple&logoColor=white" alt="macOS">
<img src="https://img.shields.io/badge/iOS-AF52DE?style=flat&logo=apple&logoColor=white" alt="iOS">
<img src="https://img.shields.io/badge/Android-3DDC84?style=flat&logo=android&logoColor=white" alt="Android">
<img src="https://img.shields.io/badge/Windows-0078D6?style=flat&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTAgMy41IDEwLjUgMnY5LjVIMHpNMTIgMS44IDI0IDB2MTEuNUgxMnpNMCAxM2gxMC41djkuNUwwIDIxek0xMiAxM2gxMnYxMS41TDEyIDIyLjd6Ii8%2BPC9zdmc%2B&logoColor=white" alt="Windows">
</p>
<p align="center">
<img src="https://img.shields.io/badge/x86--64-0071C5?style=flat&logo=intel&logoColor=white" alt="x86-64">
<img src="https://img.shields.io/badge/x86--32-0071C5?style=flat&logo=intel&logoColor=white" alt="x86 32-bit">
<img src="https://img.shields.io/badge/ARM64-0091BD?style=flat&logo=arm&logoColor=white" alt="ARM64">
</p>
<p align="center">
<img src="https://img.shields.io/badge/license-MIT-4CAF50?style=flat&logo=opensourceinitiative&logoColor=white" alt="License: MIT">
<a href="https://ko-fi.com/samirtine"><img src="https://img.shields.io/badge/Ko--fi-Support%20me-FF5E5B?style=flat&logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

</div>

A small, pure-assembly compression library.
Asmgz implements DEFLATE (RFC 1951) with gzip (RFC 1952), zlib (RFC 1950), and raw DEFLATE framing in hand-written
assembly for x86-64, i686, ARM64, and Windows.

## Features

- No C wrapper, libc calls, heap allocation, or mutable global state. Targets that detect CRC support at run time keep one 4-byte cached CRC feature flag in `.bss`.
- Caller-owned compressor and decompressor state. The library is thread-safe
  when each stream uses its own state. Concurrent first calls use an atomic
  claim so the CRC feature check runs once.
- Streaming API with 1-byte input and output support.
- Stored, fixed-Huffman, and dynamic-Huffman blocks; levels 1 to 9.
- gzip, zlib, and raw DEFLATE framing. gzip remains the default; select a
  format with `asmgz_deflate_init_format` or `asmgz_inflate_init_format`.
- gzip CRC-32 and ISIZE verification; zlib header validation and Adler-32
  verification; raw DEFLATE has no header, trailer, or checksum. zlib `FDICT`
  streams are rejected with `ASMGZ_ERR_UNSUPPORTED`.
- gzip headers with `FTEXT`, `FEXTRA`, `FNAME`, `FCOMMENT`, and `FHCRC`.
- Fast CRC-32 with PCLMULQDQ or ARMv8 PMULL, plus a byte-table fallback.
- Shared per-target Adler-32 helper for zlib deflate and inflate.
- Fast compression and decompression compared with zlib and miniz.
- Size-first code: around 16 KB (depending on the platform).

Only the first stream is decoded; trailing bytes are left unconsumed for all three formats.

## Targets

| Target | Platform | Toolchain | Build script |
|---|---|---|---|
| `linux-x86_64` | Linux x86-64 | GNU `as`, `ar`, `ld` | `build.sh` |
| `linux-i686` | Linux x86 32-bit | GNU `as --32`, `ld -m elf_i386` | `build.sh` |
| `linux-arm64` | Linux ARM64 | `cc -x assembler-with-cpp` | `build.sh` |
| `macos-arm64` | macOS ARM64 | `clang -x assembler-with-cpp` | `build.sh` |
| `ios-arm64` | iOS ARM64 | Xcode `clang` with the iPhoneOS SDK | `build.sh` |
| `android-arm64` | Android ARM64 | `cc -x assembler-with-cpp` (Termux or NDK) | `build.sh` |
| `win64` | Windows x64 | LLVM, MinGW-w64 GCC, or MSVC | `build.bat` |
| `win32` | Windows x86 | LLVM, MinGW-w64 GCC, or MSVC | `build.bat` |
| `winarm64` | Windows ARM64 | MSVC ARM64 only  | `build.bat` |

## Build

Both scripts detect the host target and a tool set from `PATH`. Run one
command with no options for a host build:

```sh
./build.sh
```

```bat
build.bat
```

Pass options to select a target or tool set:

```sh
./build.sh --target=linux-x86_64
./build.sh --target=linux-i686
./build.sh --target=linux-arm64
./build.sh --target=macos-arm64
./build.sh --target=ios-arm64
./build.sh --target=android-arm64
```

```bat
build.bat --target=win64
build.bat --target=win32
build.bat --target=winarm64
build.bat --target=win64 --toolchain=msvc
```

Both scripts accept the same options: `--target`, `--toolchain`, `--fallback`,
`--config`, `--clean`, and `--help`. Run `--config` to print the detected OS,
CPU, target, tool set, tools, and outputs. On Windows, `msvc`
works for all three Windows targets: `ml64.exe` on `win64`, `ml.exe` on
`win32`, and `armasm64.exe` on `winarm64`.

Use `--fallback` to build the byte-table-only CRC version:
`./build.sh --fallback` or `build.bat --fallback`. Environment variables
`CC`, `AS`, `AR`, `LD`, `ASFLAGS`, `CFLAGS`, `LDFLAGS`, `TARGET`, and
`TOOLCHAIN` override detected tools where used, or add flags. For `ios-arm64`,
`IOS_TRIPLE` overrides the default `arm64-apple-ios11` target, and `IOS_SDK`
sets the SDK path when `xcrun` cannot find the iPhoneOS SDK.

Outputs:

All targets write objects and libraries to `build/<target>/`, including
`libasmgz.a` and the shared library or DLL.

## Quick start

Include `src/asmgz.h` and pass `-Isrc` to your compiler. The state structures
are large; make them `static` or allocate them on the heap.

```c
#include "asmgz.h"

static asmgz_deflate_state ds;

int compress(const uint8_t *in, size_t in_len,
             uint8_t *out, size_t *out_len)
{
    const uint8_t *next_in = in;
    uint8_t *next_out = out;
    size_t avail_in = in_len;
    size_t avail_out = *out_len;
    int r = asmgz_deflate_init(&ds);
    if (r != ASMGZ_OK)
        return r;
    do {
        r = asmgz_deflate(&ds, &next_in, &avail_in,
                          &next_out, &avail_out, ASMGZ_FINISH);
    } while (r == ASMGZ_NEED_OUTPUT);
    if (r == ASMGZ_DONE)
        *out_len = (size_t)(next_out - out);
    return r;
}
```

Decompression uses `asmgz_inflate_init`, `asmgz_inflate`, and
`asmgz_inflate_state` in the same way. Pass `ASMGZ_FINISH` to the compressor
on the last input and call again until it returns `ASMGZ_DONE`.

The API has ten functions:

```c
#define ASMGZ_FORMAT_GZIP 0
#define ASMGZ_FORMAT_ZLIB 1
#define ASMGZ_FORMAT_RAW  2

int asmgz_deflate_init(asmgz_deflate_state *s);
int asmgz_deflate_reset(asmgz_deflate_state *s);
int asmgz_deflate_init_level(asmgz_deflate_state *s, int level);
int asmgz_deflate_init_format(asmgz_deflate_state *s, int level, int format);
int asmgz_deflate(asmgz_deflate_state *s,
                  const uint8_t **next_in, size_t *avail_in,
                  uint8_t **next_out, size_t *avail_out, int flush);
int asmgz_inflate_init(asmgz_inflate_state *s);
int asmgz_inflate_reset(asmgz_inflate_state *s);
int asmgz_inflate_init_format(asmgz_inflate_state *s, int format);
int asmgz_inflate(asmgz_inflate_state *s,
                  const uint8_t **next_in, size_t *avail_in,
                  uint8_t **next_out, size_t *avail_out);
uint32_t asmgz_crc32_update(uint32_t crc, const uint8_t *data, size_t len);
```

Existing init and reset functions keep gzip as the default format. A reset
returns the state to gzip format and level 9. The format must match at inflate
time; there is no format auto-detection.

To use zlib or raw DEFLATE framing, select the format at init time:

```c
/* zlib framing: 0x78 0x01 header, big-endian Adler-32 trailer */
asmgz_deflate_init_format(&ds, 9, ASMGZ_FORMAT_ZLIB);
asmgz_inflate_init_format(&is, ASMGZ_FORMAT_ZLIB);

/* raw DEFLATE: no header, no trailer, no checksum */
asmgz_deflate_init_format(&ds, 9, ASMGZ_FORMAT_RAW);
asmgz_inflate_init_format(&is, ASMGZ_FORMAT_RAW);
```

In zlib format, a bad header returns `ASMGZ_ERR_HEADER`, `FDICT` returns
`ASMGZ_ERR_UNSUPPORTED`, and an Adler-32 mismatch returns `ASMGZ_ERR_CRC`.
Raw DEFLATE writes and reads only the DEFLATE blocks, including the zero-bit
padding after the final block.

## Examples

`examples/` has two complete file-to-file programs:

```sh
cc -Os -Isrc examples/compress.c build/linux-x86_64/libasmgz.a -o compress
cc -Os -Isrc examples/decompress.c build/linux-x86_64/libasmgz.a -o decompress
./compress README.md
./decompress README.md.gz README.out
```

On Windows with MSVC, from a developer prompt for your target:

```bat
build.bat --target=win64 --toolchain=msvc
cl /nologo /O2 /Isrc examples\compress.c build\win64\libasmgz.a /Fe:compress.exe
cl /nologo /O2 /Isrc examples\decompress.c build\win64\libasmgz.a /Fe:decompress.exe
compress.exe README.md
decompress.exe README.md.gz README.out
```

Use `--target=win32` or `--target=winarm64`, and the matching `build\` folder,
for the other Windows targets.

## Benchmarks

Synthetic results measured on macOS ARM64 (Apple Silicon, native `macos-arm64` build) with gzip framing included. Values are compressed size / encode time / decode time; lower times are better.

| Library | readme64k | repeat1M | mixed1M | random1M |
|:---:|:---:|:---:|:---:|:---:|
| asmgz | 4,164 B / 0.10 ms / 0.06 ms | 3,149 B / 0.75 ms / 0.15 ms | 529,698 B / 7.52 ms / 1.83 ms | 1,048,759 B / 12.14 ms / 0.13 ms |
| zlib 1.3.1 | 4,145 B / 0.15 ms / 0.03 ms | 3,130 B / 1.54 ms / 0.24 ms | 529,619 B / 8.74 ms / 1.59 ms | 1,048,914 B / 16.97 ms / 0.06 ms |
| miniz 3.0.2 | 4,155 B / 0.16 ms / 0.04 ms | 3,129 B / 1.52 ms / 0.55 ms | 528,782 B / 10.85 ms / 1.76 ms | 1,048,764 B / 24.00 ms / 0.37 ms |

`asmgz` encodes faster than both libraries on all four workloads. Its decoder is faster on repetitive data, close on mixed data, and slower than zlib on random and small text. Compressed sizes are within 1% of the other libraries. See [doc/documentation.md](doc/documentation.md#speed-notes) for CRC-32 results and benchmark commands.

## Documentation

- [doc/tutorial.md](doc/tutorial.md): getting started guide with C examples.
- [doc/documentation.md](doc/documentation.md): API reference, build and link
  details, format limits, design notes, footprints, and test results.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2027 Tine Samir.
