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
<img src="https://img.shields.io/badge/x86--64-0071C5?style=flat&logo=intel&logoColor=white" alt="x86-64">
<img src="https://img.shields.io/badge/x86--32-0071C5?style=flat&logo=intel&logoColor=white" alt="x86 32-bit">
<img src="https://img.shields.io/badge/ARM64-0091BD?style=flat&logo=arm&logoColor=white" alt="ARM64">
</p>
<p align="center">
<img src="https://img.shields.io/badge/license-MIT-4CAF50?style=flat&logo=opensourceinitiative&logoColor=white" alt="License: MIT">
<a href="https://ko-fi.com/samirtine"><img src="https://img.shields.io/badge/Ko--fi-Support%20me-FF5E5B?style=flat&logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

</div>

A small compression library written in assembly. It packs and unpacks files in the common gzip, zlib, and raw formats on x86-64, x86 32-bit, and ARM64 computers, including Linux, macOS, iOS, Android, and Windows.

## Features

- Written fully in assembly, with no C layer, no C library calls, and no memory allocation at run time.
- Reads and writes data one byte at a time, so it can work on streams of any size.
- Reads and writes all standard compressed block types, with compression levels 1 to 9.
- Supports gzip (default), zlib, and raw formats.
- Compresses fast and makes files almost as small as zlib. Unpacks data at about the same speed as zlib and miniz.
- Small code size: about 16 KB, depending on the platform.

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

Outputs:

All targets write objects and libraries to `build/<target>/`, including the static and shared libraries (`libasmgz.a` and `.so`/`.dylib`/`.dll`, or `libasmgz.lib`, `libasmgz.dll`, and `libasmgz.dll.lib` for MSVC).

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
cc -Os -flto -fno-asynchronous-unwind-tables -fno-unwind-tables \
   -Wl,-dead_strip,-x -Isrc examples/compress.c \
   build/linux-x86_64/libasmgz.a -o compress
cc -Os -flto -fno-asynchronous-unwind-tables -fno-unwind-tables \
   -Wl,-dead_strip,-x -Isrc examples/decompress.c \
   build/linux-x86_64/libasmgz.a -o decompress
./compress README.md
./decompress README.md.gz README.out
```

These size flags strip local symbols and unused code. On Linux, use `-Wl,--gc-sections -s` instead of `-Wl,-dead_strip,-x`:

```sh
cc -Os -flto -ffunction-sections -fdata-sections \
   -Wl,--gc-sections -s -Isrc examples/compress.c \
   build/linux-x86_64/libasmgz.a -o compress
```

On Windows with MSVC, from a developer prompt for your target:

```bat
build.bat --target=win64 --toolchain=msvc
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\compress.c build\win64\libasmgz.lib /Fe:compress.exe /link /LTCG /OPT:REF /OPT:ICF
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\decompress.c build\win64\libasmgz.lib /Fe:decompress.exe /link /LTCG /OPT:REF /OPT:ICF
compress.exe README.md
decompress.exe README.md.gz README.out
```

Use `--target=win32` or `--target=winarm64`, and the matching `build\` folder, for the other Windows targets.

These MSVC flags keep the examples small. Built this way on Windows x64, `compress.exe` is 18,944 bytes and `decompress.exe` is 19,968 bytes, for a total of 38,912 bytes.

## Benchmarks

Benchmark results measured on Intel Core Ultra 5 125U (Windows x64, native `win64` build) with gzip framing included. The binary size column is measured on Windows x64 with MSVC. Values are compressed size / encode time / decode time; lower times are better.

| Library | Compress + decompress binary size | readme64k | repeat1M | mixed1M | random1M |
|:---:|:---:|:---:|:---:|:---:|:---:|
| asmgz | 38,912 B | 4,339 B / 0.19 ms / 0.06 ms | 3,149 B / 0.73 ms / 0.17 ms | 529,698 B / 7.45 ms / 1.41 ms | 1,048,759 B / 13.40 ms / 0.09 ms |
| zlib 1.3.1 | 118,272 B | 4,301 B / 0.34 ms / 0.05 ms | 3,130 B / 2.97 ms / 0.36 ms | 529,619 B / 11.24 ms / 1.45 ms | 1,048,914 B / 20.25 ms / 0.19 ms |
| zlib-ng 2.3.3 | 550,400 B | 4,490 B / 0.21 ms / 0.03 ms | 6,186 B / 0.32 ms / 0.07 ms | 531,217 B / 9.65 ms / 1.34 ms | 1,048,919 B / 22.08 ms / 0.07 ms |
| miniz 3.0.2 | 37,888 B | 4,310 B / 0.24 ms / 0.06 ms | 3,129 B / 1.43 ms / 0.49 ms | 528,782 B / 11.39 ms / 1.63 ms | 1,048,764 B / 24.42 ms / 0.32 ms |

The binary size column is the total size of the compress and decompress example programs built with the smallest flags above on Windows x64 with MSVC. For miniz, the examples add a small gzip header and trailer wrapper because its API supports only zlib and raw DEFLATE.

`asmgz` encodes faster than zlib and miniz on all four workloads, and its output is within 1% of their size. It decodes faster than zlib and miniz on all four workloads, and comes close to zlib-ng on mixed1M, random1M, and readme64k. `zlib-ng` is faster overall, but its executables are bigger and its compressed files are larger. See [doc/documentation.md](doc/documentation.md#speed-notes) for CRC-32 results and benchmark commands.

## Documentation

- [doc/tutorial.md](doc/tutorial.md): getting started guide with C examples.
- [doc/documentation.md](doc/documentation.md): API reference, build and link details, format limits, design notes, footprints, and test results.

## License

MIT [LICENSE](LICENSE)
Copyright (c) 2027 Tine Samir
