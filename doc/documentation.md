# asmgz documentation

`asmgz` is a small compression library written in assembly. It implements RFC 1951 DEFLATE with RFC 1952 gzip, RFC 1950 zlib, and raw DEFLATE framing. It has no C wrapper, no libc calls, no heap allocation, and no mutable global state. Targets with CPU CRC instructions use a fast path and fall back to a byte table.

For a first example, see [tutorial.md](tutorial.md).

## Repository layout

| Path | Contents |
|---|---|
| `src/x86_64/` | Linux x86-64 assembly sources |
| `src/i686/` | Linux i686 assembly sources and `macros.inc` |
| `src/arm64/` | Linux ARM64, macOS ARM64, iOS ARM64, and Android ARM64 assembly sources and `macros.inc` |
| `src/win64/` | Windows x64 GNU-syntax `.s` and MASM `.asm` sources |
| `src/win32/` | Windows x86 GNU-syntax `.s` and MASM `.asm` sources, plus `macros.inc` |
| `src/winarm64/` | Windows ARM64 ARMASM sources and `macros.inc` |
| `src/asmgz.h` | Public C header |
| `src/asmgz.def` | DLL export list for Windows targets |
| `examples/` | File-to-file compressor and decompressor examples |
| `doc/` | Tutorial and this reference |
| `build.sh`, `build.bat` | Auto-detecting build scripts for POSIX and Windows targets |

## Targets

| Target | Toolchain |
|---|---|
| `linux-x86_64` | GNU `as`, `ar`, `ld` |
| `linux-i686` | GNU `as --32` |
| `linux-arm64` | `cc -x assembler-with-cpp` |
| `macos-arm64` | `clang -x assembler-with-cpp` |
| `ios-arm64` | Xcode `clang -x assembler-with-cpp` with the iPhoneOS SDK |
| `android-arm64` | `cc -x assembler-with-cpp` (Termux or NDK) |
| `win64` | LLVM, MinGW-w64 GCC, or MSVC (`ml64.exe`, `lib.exe`, `link.exe`) |
| `win32` | LLVM, MinGW-w64 GCC, or MSVC (`ml.exe`, `lib.exe`, `link.exe`) |
| `winarm64` | MSVC only: `armasm64.exe`, `lib.exe`, `link.exe` |

All targets expose the same ten public functions and the same struct layout per data model.

## Build

Both scripts detect the host target and a tool set from `PATH`. With no options, run one command for a host build:

```sh
./build.sh
```

```bat
build.bat
```

The scripts accept the same options:

| Option | Meaning |
|---|---|
| `--target NAME` | Select `win64`, `win32`, `winarm64`, `linux-x86_64`, `linux-i686`, `linux-arm64`, `macos-arm64`, `ios-arm64`, or `android-arm64`. Default is the host target. |
| `--toolchain NAME` | Select `auto`, `msvc`, `llvm`, `mingw`, `gnu`, or `cc`. Default is `auto`. |
| `--fallback` | Build the CRC byte-table-only version. |
| `--config` | Print the detected OS, CPU, target, tool set, tools, and outputs. Do not build. |
| `--clean` | Remove output files for the selected target. |
| `--install` | `build.sh` only, POSIX targets. Build the target, then copy `src/asmgz.h` to `$PREFIX/include` and the static and shared libraries to `$PREFIX/lib`. Default `PREFIX` is `/usr/local`. |
| `--uninstall` | `build.sh` only, POSIX targets. Remove the installed header and both libraries. |
| `--help` | Print usage. |

Use `--target NAME` or `--target=NAME`. Use the same forms for `--toolchain`. Positional arguments are not supported. Do not combine `--config`, `--clean`, `--install`, and `--uninstall`.

`--install` and `--uninstall` work for all non-Windows targets in `build.sh`, including `ios-arm64` and `android-arm64`. Set `PREFIX` to change the install prefix, and set `DESTDIR` to add a staging root before `PREFIX`. On iOS and Android, set `PREFIX` to the app, SDK, or Termux path; `/usr/local` is usually not a suitable default there. `build.bat` and Windows targets do not support these options.

Auto detection on Windows selects `winarm64` on ARM64, `win64` on other 64-bit systems, and `win32` on 32-bit systems. The x64 and x86 tool order is `msvc`, then `llvm`, then `mingw`. Windows ARM64 uses `msvc` only. `build.sh` detects MSYS, Git Bash, and Cygwin and runs `build.bat` with the same arguments.

On POSIX, auto detection selects `gnu` then `cc` for `linux-x86_64` and `linux-i686`, and `cc` for `linux-arm64`, `macos-arm64`, `ios-arm64`, and `android-arm64`.

On Android, auto detection selects `android-arm64`. Set `ANDROID_TRIPLE` (for example `aarch64-linux-android21`) to pass `-target` when you use raw NDK `clang`.

For `ios-arm64`, the default target is `arm64-apple-ios11`; set `IOS_TRIPLE` to change it. The script finds the iPhoneOS SDK with `xcrun`, or uses `IOS_SDK` as the SDK path. For a simulator build, set `IOS_TRIPLE` to an `-simulator` triple and `IOS_SDK` to the simulator SDK path.

`build.bat` does not build POSIX targets. `build.sh` can cross-build `win64` and `win32` with `llvm` or `mingw` when those tools are in `PATH`.

Environment variables `CC`, `AS`, `AR`, and `LD` override detected tools where the selected tool set uses them: `gnu` uses `AS`, `AR`, and `LD`; `cc` and `mingw` use `CC` and `AR`; `llvm` uses `CC`, `AR`, and `LD`; `msvc` uses `AS`, `AR`, and `LD`. `ASFLAGS`, `CFLAGS`, and `LDFLAGS` add assemble/compile or link flags. `TARGET` and `TOOLCHAIN` set defaults for `--target` and `--toolchain`.

The `msvc` toolchain uses `ml64.exe` on `win64`, `ml.exe` on `win32`, and `armasm64.exe` on `winarm64`, plus `lib.exe` and `link.exe`.

Outputs:

- `linux-x86_64`: `crc.o`, `inflate.o`, `deflate.o`, `tables.o`, `libasmgz.a`, and `libasmgz.so` in `build/linux-x86_64/`.
- `linux-i686`, `linux-arm64`, `macos-arm64`, `ios-arm64`, `android-arm64`: objects and libraries in `build/<target>/`.
- `win64`, `win32`: `{crc,inflate,deflate,tables}.o` for LLVM and MinGW, or `.obj` files for MSVC, plus `libasmgz.a`, `libasmgz.dll`, and `libasmgz.dll.a` in `build/<target>/` for LLVM and MinGW, or `libasmgz.lib`, `libasmgz.dll`, and `libasmgz.dll.lib` for MSVC.
- `winarm64`: `.obj` files, `libasmgz.lib`, `libasmgz.dll`, and `libasmgz.dll.lib` in `build/winarm64/`.

The byte-table-only CRC build:

- Use `--fallback` with either script: `./build.sh --fallback` or `build.bat --fallback`. This works for every tool set.

## Link

Compile with `-Isrc` and link the static archive or the shared library for the target:

```sh
cc -Os -Isrc app.c build/linux-x86_64/libasmgz.a -o app    # linux-x86_64
cc -Os -Isrc app.c build/linux-i686/libasmgz.a -o app     # with 32-bit link
cc -Os -Isrc app.c build/linux-arm64/libasmgz.a -o app
cc -Os -Isrc app.c build/macos-arm64/libasmgz.a -o app
xcrun --sdk iphoneos clang -Os -Isrc -target arm64-apple-ios11 app.c build/ios-arm64/libasmgz.a -o app
cc -Os -Isrc app.c build/android-arm64/libasmgz.a -o app
clang -O2 -Isrc app.c build/win64/libasmgz.a -o app.exe
```

On Windows with MSVC, link `build/<target>/libasmgz.lib` or `build/<target>/libasmgz.dll.lib` for `win64`, `win32`, or `winarm64`:

```bat
cl /nologo /O2 /Isrc app.c build\win64\libasmgz.lib /Fe:app.exe
cl /nologo /O2 /Isrc app.c build\win32\libasmgz.lib /Fe:app.exe
cl /nologo /O2 /Isrc app.c build\winarm64\libasmgz.lib /Fe:app.exe
```

When you use an import library, put `libasmgz.dll` next to the program.

The shared libraries export only the ten public API functions.

## API reference

### Status codes

| Name | Value | Meaning |
|---|---:|---|
| `ASMGZ_OK` | 0 | Success for init and reset |
| `ASMGZ_DONE` | 1 | Stream is complete |
| `ASMGZ_NEED_INPUT` | 2 | Call again with more input |
| `ASMGZ_NEED_OUTPUT` | 3 | Call again with more output space |
| `ASMGZ_ERR_ARG` | -1 | Null state, level outside 1..9, or format outside 0..2 |
| `ASMGZ_ERR_FORMAT` | -2 | Invalid DEFLATE data |
| `ASMGZ_ERR_HEADER` | -3 | Invalid gzip or zlib header |
| `ASMGZ_ERR_CRC` | -4 | Trailer CRC-32 or Adler-32 mismatch |
| `ASMGZ_ERR_ISIZE` | -5 | Trailer ISIZE mismatch |
| `ASMGZ_ERR_UNSUPPORTED` | -6 | Unsupported feature, such as zlib `FDICT` |
| `ASMGZ_ERR_STATE` | -7 | Invalid state or call order |

### Flush values

| Name | Meaning |
|---|---|
| `ASMGZ_NO_FLUSH` | Buffer input and produce output when a block is ready |
| `ASMGZ_FINISH` | Input is complete; emit the final block and trailer |

### Framing formats

| Name | Value | Meaning |
|---|---:|---|
| `ASMGZ_FORMAT_GZIP` | 0 | RFC 1952 gzip framing with CRC-32 and ISIZE (default) |
| `ASMGZ_FORMAT_ZLIB` | 1 | RFC 1950 zlib framing with Adler-32 |
| `ASMGZ_FORMAT_RAW` | 2 | Raw RFC 1951 DEFLATE without a header, trailer, or checksum |

The existing init and reset functions select gzip. Use `asmgz_deflate_init_format` or `asmgz_inflate_init_format` to select another format. Reset returns a state to gzip format and level 9. Inflate does not auto-detect the format; the caller must select the format that matches the stream. Trailing bytes after the end of the stream are left unconsumed in all three formats.

### Limits

- `ASMGZ_WINDOW_SIZE`: 32768 bytes (inflate history window).
- `ASMGZ_DEFLATE_WINDOW_SIZE`: 65536 bytes (deflate window buffer: 32 KiB history plus a 32,767-byte  segment).
- `ASMGZ_LEVEL_MIN`: 1, `ASMGZ_LEVEL_MAX`: 9, `ASMGZ_LEVEL_DEFAULT`: 9.
- DEFLATE match distance is capped at 32768 bytes.
- Maximum stored block length is 65535 bytes.

### Functions

```c
#define ASMGZ_FORMAT_GZIP 0
#define ASMGZ_FORMAT_ZLIB 1
#define ASMGZ_FORMAT_RAW  2

int asmgz_deflate_init(asmgz_deflate_state *s);
int asmgz_deflate_reset(asmgz_deflate_state *s);
int asmgz_deflate_init_level(asmgz_deflate_state *s, int level);
int asmgz_deflate_init_format(asmgz_deflate_state *s, int level, int format);
int asmgz_deflate(asmgz_deflate_state *s, const uint8_t **next_in, size_t *avail_in, uint8_t **next_out, size_t *avail_out, int flush);
int asmgz_inflate_init(asmgz_inflate_state *s);
int asmgz_inflate_reset(asmgz_inflate_state *s);
int asmgz_inflate_init_format(asmgz_inflate_state *s, int format);
int asmgz_inflate(asmgz_inflate_state *s, const uint8_t **next_in, size_t *avail_in, uint8_t **next_out, size_t *avail_out);

uint32_t asmgz_crc32_update(uint32_t crc, const uint8_t *data, size_t len);
```

- `asmgz_deflate_init`, `asmgz_deflate_reset`, `asmgz_inflate_init`, and `asmgz_inflate_reset` clear the control fields of the state, select level 9, and select gzip format. They return `ASMGZ_ERR_ARG` for a null state.
- `asmgz_deflate_init_level` accepts levels 1 to 9. Levels 1 to 5 cap the match length at 16, 24, 32, 48 and 64 bytes and produce larger output. Levels 6 to 9 use the full 258-byte match limit and give the same output. Level 9 matches the default encoder.
- `asmgz_deflate_init_format(s, level, format)` accepts levels 1 to 9 and formats 0 to 2. `asmgz_inflate_init_format(s, format)` accepts formats 0 to 2. Both return `ASMGZ_ERR_ARG` for a null state or an invalid argument.
- In zlib format, deflate writes the two-byte header `0x78 0x01` and a four-byte big-endian Adler-32 trailer. Inflate validates `CM=8`, `CINFO<=7`, and `FCHECK`, rejects `FDICT` with `ASMGZ_ERR_UNSUPPORTED`, and reports an Adler-32 mismatch with `ASMGZ_ERR_CRC`.
- In raw format, deflate writes only DEFLATE blocks, including the zero-bit padding to a byte boundary after the final block. Inflate reads only the DEFLATE blocks and does not check a checksum.
- For all formats, inflate returns the input pointer at the end of the stream; prefetched bytes that belong to trailing input are returned to the caller.
- `asmgz_deflate` and `asmgz_inflate` advance `next_in`, `avail_in`, `next_out`, and `avail_out` by the exact bytes used. They support 1-byte input and output chunks. Call again with the same state to continue.
- For the compressor, pass `ASMGZ_FINISH` when the last input byte is available, then keep calling until `ASMGZ_DONE`.
- For the decompressor, errors and `ASMGZ_DONE` are sticky. Later calls return the same value until `asmgz_inflate_reset`, `asmgz_inflate_init`, or `asmgz_inflate_init_format`.
- `asmgz_crc32_update` is zlib-compatible. Start with `crc = 0` and continue with the previous result. Empty input returns the input CRC unchanged.
- Only the first stream is decoded. Trailing bytes are left unconsumed for gzip, zlib, and raw streams. To decode concatenated streams, reset the state and continue in a new stream.

### Caller-owned state

Stream state is caller-owned. There is no heap allocation. Targets that detect CRC support at run time keep one 4-byte cached CRC feature flag in `.bss`. macOS and iOS ARM64 always use PMULL, and fallback builds have no detection code, so they have no flag.

- `asmgz_deflate_state`: 207,240 bytes on 64-bit targets, 207,224 bytes on `linux-i686` and `win32`.
- `asmgz_inflate_state`: 40,056 bytes on 64-bit targets, 40,036 bytes on `linux-i686` and `win32`.

Use `sizeof` in your program and recompile after an update.

### Format support

- gzip, zlib, and raw DEFLATE framing. gzip is the default format.
- Stored, fixed-Huffman, and dynamic-Huffman DEFLATE blocks.
- gzip header fields: `FTEXT`, `FEXTRA`, `FNAME`, `FCOMMENT`, and `FHCRC`. `FEXTRA` length and data bytes are skipped and included in the `FHCRC` CRC.
- Reserved gzip flag bits are rejected with `ASMGZ_ERR_HEADER`.
- gzip trailer CRC-32 and ISIZE are verified.
- zlib header `CM=8`, `CINFO<=7`, and `FCHECK` are validated. `FDICT` is rejected with `ASMGZ_ERR_UNSUPPORTED`. The Adler-32 trailer is verified and a mismatch returns `ASMGZ_ERR_CRC`.
- Raw DEFLATE has no header, trailer, or checksum.
- Incomplete canonical trees allowed by RFC 1951 and zlib are accepted for literal/length and distance trees: a single length-1 code, or an all-zero distance tree. Other incomplete trees are rejected.
- Distance codes 30 and 31 are rejected if used. Reserved `HLIT=30/31` is rejected.

## Tests and benchmark

`tests/test_asmgz.c` compares every stream path against zlib at run time. It loads `libz.so.1` on Linux, `libz.1.dylib` on macOS and iOS, and `zlib1.dll` (or `libz.dll`, `zlib.dll`, `libz-1.dll`) on Windows.

Run `./tests/bench.sh` on Linux x86-64, Linux i686, Linux ARM64, macOS ARM64, or Android ARM64 to download and build zlib 1.3.1, zlib-ng 2.3.3, and miniz 3.0.2, then print an encode and decode comparison table and a CRC-32 table. On Windows, run `tests\bench.bat` from an MSVC developer prompt. It accepts `--target=win64`, `--target=win32`, or `--target=winarm64` and defaults to the host target.

## Speed notes

Run `./tests/bench.sh` on Linux x86-64, Linux i686, Linux ARM64, macOS ARM64, or Android ARM64, or run `tests\bench.bat` on Windows, to download zlib 1.3.1, zlib-ng 2.3.3, and miniz 3.0.2 into a temporary build directory, compile all three, and print an encode/decode table for `asmgz`, zlib, zlib-ng, and miniz, plus a CRC-32 table for 64 B, 256 B, and 4 KB buffers. `bench.sh` needs `cc`, `make`, `ar`, `tar`, `unzip`, and `curl` or `wget`. `bench.bat` needs an MSVC developer prompt for the selected target plus `cmake`, `curl`, and `tar`.

The results below were measured on Intel Core Ultra 5 125U (Windows x64, native `win64` build) with `tests\bench.bat --target=win64` and zlib 1.3.1 / zlib-ng 2.3.3 / miniz 3.0.2 (1 MB buffers except the 64 KB text row, gzip framing included; `asmgz_deflate_init` / `asmgz_inflate_init` included). These numbers are from one machine. Results can differ on other systems.

### Encoding and decoding speed 
Sizes are bytes; times are encode/decode in ms.

| Workload | asmgz | zlib 1.3.1 | zlib-ng 2.3.3 | miniz 3.0.2 |
|---|---:|---:|---:|---:|
| readme64k | 4,339 / 0.19 / 0.06 | 4,301 / 0.34 / 0.05 | 4,490 / 0.21 / 0.03 | 4,310 / 0.24 / 0.06 |
| repeat1M | 3,149 / 0.73 / 0.17 | 3,130 / 2.97 / 0.36 | 6,186 / 0.32 / 0.07 | 3,129 / 1.43 / 0.49 |
| mixed1M | 529,698 / 7.45 / 1.41 | 529,619 / 11.24 / 1.45 | 531,217 / 9.65 / 1.34 | 528,782 / 11.39 / 1.63 |
| random1M | 1,048,759 / 13.40 / 0.09 | 1,048,914 / 20.25 / 0.19 | 1,048,919 / 22.08 / 0.07 | 1,048,764 / 24.42 / 0.32 |

The comparison uses zlib 1.3.1 level 6, zlib-ng 2.3.3 level 6, and miniz 3.0.2 raw DEFLATE. 
`asmgz` encodes faster than zlib and miniz on all four tested workloads, with output within 1% of their size. Decode speed varies by workload.
Compared with zlib-ng level 6, asmgz produced output that was no larger on all four workloads, and much smaller on repetitive data. zlib-ng encoded faster on three of them.

### CRC-32 speed

CRC-32 throughput on a hot buffer (MB/s, higher is faster):

| Library | 64 B | 256 B | 4,096 B |
|---|---:|---:|---:|
| asmgz | 5,886.6 | 16,357.8 | 32,067.1 |
| zlib 1.3.1 | 1,449.6 | 2,887.6 | 5,578.5 |
| zlib-ng 2.3.3 | 5,197.1 | 15,143.3 | 30,063.1 |
| miniz 3.0.2 | 568.3 | 552.9 | 542.5 |

`asmgz` time per call (ns/call, lower is faster):

| Size | ns/call |
|---:|---:|
| 64 B | 10.37 |
| 256 B | 14.92 |
| 4,096 B | 121.81 |

`asmgz` CRC-32 is faster than zlib, zlib-ng, and miniz at all three sizes, and the gap grows with buffer size. It is much faster than miniz at all sizes.

## License

MIT. See `LICENSE`. Copyright (c) 2027 Tine Samir.
