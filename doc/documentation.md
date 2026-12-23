# asmgz documentation

`asmgz` is a size-first, pure-assembly compression library. It implements RFC 1951 DEFLATE with RFC 1952 gzip, RFC 1950 zlib, and raw DEFLATE framing. It has no C wrapper, no libc calls, no heap allocation, and no mutable global state. Targets that detect CRC support at run time keep one 4-byte cached CRC feature flag in `.bss`.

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

| Target | Toolchain | Notes |
|---|---|---|
| `linux-x86_64` | GNU `as`, `ar`, `ld` | PCLMULQDQ CRC path with byte-table fallback |
| `linux-i686` | GNU `as --32` | PCLMULQDQ and SSE2 CRC path with byte-table fallback |
| `linux-arm64` | `cc -x assembler-with-cpp` | PMULL CRC path with byte-table fallback |
| `macos-arm64` | `clang -x assembler-with-cpp` | PMULL CRC path |
| `ios-arm64` | Xcode `clang -x assembler-with-cpp` with the iPhoneOS SDK | PMULL CRC path |
| `android-arm64` | `cc -x assembler-with-cpp` (Termux or NDK) | PMULL CRC path with byte-table fallback |
| `win64` | LLVM, MinGW-w64 GCC, or MSVC (`ml64.exe`, `lib.exe`, `link.exe`) | PCLMULQDQ CRC path with byte-table fallback |
| `win32` | LLVM, MinGW-w64 GCC, or MSVC (`ml.exe`, `lib.exe`, `link.exe`) | PCLMULQDQ and SSE2 CRC path with byte-table fallback |
| `winarm64` | MSVC only: `armasm64.exe`, `lib.exe`, `link.exe` | PMULL CRC path with byte-table fallback, unwind data, stack probe |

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
| `--help` | Print usage. |

Use `--target NAME` or `--target=NAME`. Use the same forms for `--toolchain`. Positional arguments are not supported.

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
- `win64`, `win32`: `{crc,inflate,deflate,tables}.o` for LLVM and MinGW, or `.obj` files for MSVC, plus `libasmgz.a`, `libasmgz.dll`, and `libasmgz.dll.a` in `build/<target>/`.
- `winarm64`: `.obj` files, `libasmgz.a`, `libasmgz.dll`, and `libasmgz.dll.a` in `build/winarm64/`.

The byte-table-only CRC build:

- Use `--fallback` with either script: `./build.sh --fallback` or `build.bat --fallback`. This works for every tool set. The MSVC path passes `/DASMGZ_FORCE_CRC_TABLE`, and the Windows ARM64 path passes `-PreDefine "ASMGZ_FORCE_CRC_TABLE SETL {TRUE}"` to `armasm64.exe`.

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

On Windows with MSVC, link `build/<target>/libasmgz.a` or `build/<target>/libasmgz.dll.a` for `win64`, `win32`, or `winarm64`:

```bat
cl /nologo /O2 /Isrc app.c build\win64\libasmgz.a /Fe:app.exe
cl /nologo /O2 /Isrc app.c build\win32\libasmgz.a /Fe:app.exe
cl /nologo /O2 /Isrc app.c build\winarm64\libasmgz.a /Fe:app.exe
```

When you use an import library, put `libasmgz.dll` next to the program.

The shared libraries export only the ten public API functions. Internal symbols are hidden on ELF, use `.private_extern` on Mach-O, and are limited by `src/asmgz.def` on Windows.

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
- `ASMGZ_DEFLATE_WINDOW_SIZE`: 65536 bytes (deflate block buffer).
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
- `asmgz_deflate_init_level` accepts levels 1 to 9. Lower levels cap the match length and produce larger output. Level 9 matches the default encoder.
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
- `asmgz_inflate_state`: 35,448 bytes on 64-bit targets, 35,428 bytes on `linux-i686` and `win32`.

Use `sizeof` in your program and recompile after an update. The compressor has a 64 KiB block buffer, a 4096-entry hash head table, dynamic-Huffman workspace, and a 131,072-byte token cache. The decompressor has a 32 KiB window and three 256-entry decode tables.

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

### Compressor output

One LZ77 pass counts token frequencies and caches packed tokens. The encoder builds length-limited canonical Huffman trees and picks a dynamic or stored block by estimated bit cost. Input is CRC-checked for gzip and Adler-checked for zlib while it is buffered; raw format skips the checksum. After the final block, gzip writes its 8-byte CRC-32/ISIZE trailer and zlib writes its 4-byte big-endian Adler-32 trailer. Raw format writes only the padded DEFLATE data. Incompressible data uses stored blocks.

### CRC-32 paths

CRC-32 uses polynomial `0xEDB88320`. The `CRC32` instruction computes CRC-32C, so it is not used.

| Target | Fast path | Detection |
|---|---|---|
| `linux-x86_64` | PCLMULQDQ | CPUID leaf 1, ECX bit 1 |
| `linux-i686` | PCLMULQDQ + SSE2 | CPUID leaf 1, ECX bit 1 and EDX bit 26 |
| `win64` | PCLMULQDQ | CPUID leaf 1, ECX bit 1 |
| `win32` | PCLMULQDQ + SSE2 | CPUID leaf 1, ECX bit 1 and EDX bit 26 |
| `linux-arm64` | ARMv8 PMULL | PMULL bit in `AT_HWCAP` |
| `macos-arm64` | ARMv8 PMULL | Always enabled |
| `ios-arm64` | ARMv8 PMULL | Always enabled |
| `android-arm64` | ARMv8 PMULL | PMULL bit in `AT_HWCAP` |
| `winarm64` | ARMv8 PMULL | Crypto byte in `KUSER_SHARED_DATA` at `0x7FFE0292` |

Each fast path has a byte-table fallback from a 1 KiB table. The fallback build omits the fast path and the detection code. Every detection path except macOS and iOS ARM64 (which always return 1) caches its result in a 4-byte `.bss` variable, so later calls skip CPUID, `/proc/self/auxv`, or `KUSER_SHARED_DATA` reads. The first caller claims initialization with an atomic compare-and-swap on x86 or a load-exclusive/store-exclusive pair on ARM64; concurrent callers wait for the published result, so detection runs once.

### Shared Adler-32 helper

Each target has one internal `asmgz_adler32_update` helper in its `crc` module. Both zlib deflate and zlib inflate call it. The helper keeps the two 16-bit sums packed as `(s2 << 16) | s1`, accumulates in blocks of 5,552 bytes so the sums stay within 32 bits, and preserves the state input across calls. The helper is not a public export. Inflate updates the checksum over the bytes produced by each call before the trailer check and before every return.

## Platform notes

### Windows ARM64

- MSVC only: `armasm64.exe` assembles ARMASM syntax; `lib.exe` builds the archive; `link.exe` builds the DLL.
- Arguments use the Windows ARM64 ABI (`x0`-`x7`); `x19`-`x29` are preserved.
- Every stack function has `.pdata` and `.xdata` unwind data. All 14 stack functions are covered.
- `asmgz_dyn_make_lens` probes each 4 KiB page below its 4,144-byte frame before it changes `sp`.
- The DLL has no imports and has only `.text`, `.rdata` (with `.xdata`), and `.pdata` sections.

### Windows x64 and x86

- `win64/` uses the Microsoft x64 ABI with 32-byte shadow space.
- `win32/` uses x86 cdecl with leading-underscore symbols and `asmgz.def` for clean export names.
- LLVM and MinGW build the GNU-syntax `.s` sources. MSVC builds the matching MASM `.asm` sources: `ml64.exe` for `win64` and `ml.exe /coff` for `win32`, plus `lib.exe` and `link.exe`.
- The deflate helper frame is below the 4 KiB stack-probe threshold on both targets.

## Tests and benchmark

`tests/test_asmgz.c` compares every stream path against zlib at run time. It loads `libz.so.1` on Linux, `libz.1.dylib` on macOS and iOS, and `zlib1.dll` (or `libz.dll`, `zlib.dll`, `libz-1.dll`) on Windows.

Run `./tests/bench.sh` on Linux x86-64 to download and build zlib 1.3.1 and miniz 3.0.2, then print an encode and decode comparison table.

## Technical notes

### ARM64 implementation notes

The `src/arm64/` sources keep the same public ABI, state sizes, struct offsets, status codes, and streaming behavior as `linux-x86_64`. `src/arm64/macros.inc` selects Mach-O or ELF syntax at preprocessing time: `_` symbol prefix, `__TEXT,__const`, `sym@PAGE`/`@PAGEOFF`, and `.private_extern` on Apple; ELF `.rodata`, `:lo12:`, and `.hidden` otherwise. Internal calls remain hidden so the Mach-O dylib exports only the ten public API functions. Jump tables use 32-bit section-relative entries in `.text` on both targets. `macos-arm64` uses the ARMv8 PMULL CRC-32 path because Apple Silicon always has PMULL. `linux-arm64` and `android-arm64` check the PMULL bit in `AT_HWCAP` and use the byte-table path when the bit is clear or the check fails. `macos-arm64` and `ios-arm64` use the Apple Mach-O syntax in `macros.inc` and the same sources. The `linux-arm64`, `android-arm64`, `macos-arm64`, and `ios-arm64` sources can also be assembled with `-DASMGZ_FORCE_CRC_TABLE=1`, which selects the byte-table path and omits the PMULL code and the `.arch armv8-a+crypto` directive used in `src/arm64/crc.s`.

The `src/winarm64/` sources are a separate ARMASM source set with the same ABI and algorithms for Windows ARM64. They contain no C code and make no libc calls. `src/winarm64/crc.asm` checks the ARMv8 crypto feature byte in user-mode `KUSER_SHARED_DATA` at `0x7FFE0292` instead of reading `/proc/self/auxv`; `asmgz_crc_pclmul` and `asmgz_crc_raw` keep the PMULL and byte-table paths. The reduction steps use lane moves and shifts in place of the `EXT` instruction forms used in `src/arm64/crc.s`. Every stack function sets up an `x29` frame-pointer chain. `asmgz_dyn_make_lens` probes each 4 KiB page below its 4,144-byte frame before it changes `sp`. The `crc.obj`, `deflate.obj`, and `inflate.obj` objects contain `.pdata` and `.xdata` unwind data for all 14 stack functions, and `asmgz_huff_lookup` has two unwind scopes for its normal and tail-call epilogues. `build.bat --target=winarm64 --fallback` assembles with `-PreDefine "ASMGZ_FORCE_CRC_TABLE SETL {TRUE}"` to select the byte-table path.

### Windows implementation notes

The `src/win64/` GNU-syntax `.s` sources (LLVM and MinGW) and MASM `.asm` sources (MSVC `ml64.exe`) use the Microsoft x64 ABI: arguments in `RCX`, `RDX`, `R8`, `R9`, then the stack at `[rsp+40]` and `[rsp+48]`; 32-byte shadow space before calls; and preserved `RBX`, `RBP`, `RDI`, `RSI`, `R12`-`R15`, and `XMM6`-`XMM15`. Public entries save `RDI` and `RSI`; `asmgz_crc_pclmul` saves `XMM6` and `XMM7`, the only XMM registers used outside the volatile set. The deflate helper frame is 4088 bytes, below the 4096-byte Windows stack-probe threshold. The x64 DLL has only `.text` and `.rdata` sections and no base relocations.

The `src/win32/` GNU-syntax `.s` sources (LLVM and MinGW) and MASM `.asm` sources (MSVC `ml.exe /coff`) use x86 cdecl with leading-underscore global symbols (`_asmgz_deflate`, and so on). The public exports use undecorated names from `src/asmgz.def`. `src/win32/macros.inc` loads table addresses with `mov reg, offset symbol`; the x86 DLL therefore has a `.reloc` section and PE base relocations for those addresses. `asmgz_crc_pclmul` saves and restores `XMM6` and `XMM7`, which are nonvolatile in the Windows x86 ABI. The deflate helper frame is 4080 bytes, below the 4096-byte stack-probe threshold.

The `src/winarm64/` sources use MSVC ARMASM syntax with the Windows ARM64 ABI: arguments in `x0`-`x7`, preserved `x19`-`x29`, a 16-byte-aligned stack, and the frame pointer in `x29`. They are assembled only with `armasm64.exe` and linked with `lib.exe` and `link.exe /machine:arm64`. The DLL imports nothing, has `.text`, `.rdata` (which contains the `.xdata` unwind records), and `.pdata` sections, and exports only the ten names from `src/asmgz.def`. Unwind data covers all 14 stack functions, and `asmgz_dyn_make_lens` probes its 4,144-byte frame in 4 KiB steps.

## Speed notes

Run `./tests/bench.sh` to download zlib 1.3.1 and miniz 3.0.2 into a temporary build directory, compile both, and print an encode/decode table for `asmgz`, zlib, and miniz, plus a CRC-32 table for 64 B, 256 B, and 4 KB buffers. The script needs `cc`, `make`, `as`, `tar`, `unzip`, and `curl` or `wget`. The script supports Linux x86-64 (`linux-x86_64`) only; it does not benchmark the ARM64, i686, or Windows targets.

Measured on my development VM (on Windows, using WSL) for `linux-x86_64` (1 MB buffers except the 64 KB text row, gzip framing included; `asmgz_deflate_init` / `asmgz_inflate_init` included). These numbers are from one machine. Treat them as a rough comparison, not a guarantee.

### Encoding and decoding speed 
Sizes are bytes; times are encode/decode in ms.

| Workload | asmgz | zlib 1.3.1 | miniz 3.0.2 |
|---|---:|---:|---:|
| readme64k | 2,887 / 0.05 / 0.03 | 2,826 / 0.22 / 0.03 | 2,826 / 0.18 / 0.04 |
| repeat1M | 4,029 / 0.18 / 0.25 | 3,130 / 3.38 / 0.45 | 3,129 / 1.60 / 0.45 |
| mixed1M | 530,586 / 2.02 / 1.39 | 529,619 / 10.32 / 1.59 | 528,782 / 11.93 / 1.37 |
| random1M | 1,048,679 / 1.90 / 0.11 | 1,048,914 / 17.25 / 0.25 | 1,048,764 / 25.02 / 0.31 |

The comparison uses zlib 1.3.1 level 6 and miniz 3.0.2 raw DEFLATE. The encoder is faster than both on all four workloads. Compressed sizes are larger on repetitive text (4,029 vs 3,129-3,130 bytes) and small text (2,887 vs 2,826 bytes, about 2.2% larger), under 0.4% on mixed data (530,586 vs 528,782-529,619 bytes), and slightly smaller on random data (1,048,679 vs 1,048,764-1,048,914 bytes). Decoder speed is close to zlib and miniz on mixed and stored data; on the 64 KB text, `asmgz` decode time is close to both. The `readme64k` row uses `README.md` as its input, so its size depends on the README file.

## License

MIT. See `LICENSE`. Copyright (c) 2027 Tine Samir.
