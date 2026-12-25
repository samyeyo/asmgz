# asmgz tutorial

This tutorial builds `asmgz`, links it into a C program, and shows how to compress, decompress, and checksum data. For the API reference, design notes, and footprints, see [documentation.md](documentation.md).

## 1. Get the source tree

The project folders are:

- `src/`: assembly sources for each target, plus `asmgz.h` and `asmgz.def`.
- `examples/`: file-to-file compressor and decompressor examples.
- `doc/`: this tutorial and the reference document.
- Root: `build.sh`, `build.bat`, `README.md`, and `LICENSE`.

## 2. Build the library

Run the script for your shell. It autodetects the host target and a C compiler toolset from `PATH`:

```sh
./build.sh
```

```bat
build.bat
```

Pass options to select a target or tool set manually:

```sh
./build.sh --target=linux-x86_64
./build.sh --target=linux-arm64
./build.sh --target=linux-i686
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

Both scripts accept `--target`, `--toolchain`, `--fallback`, `--config`, `--clean`, and `--help`. `build.sh` also accepts `--install` and `--uninstall` for POSIX targets. Run `--config` to print the detected platform, tools, and outputs.

Each target writes its objects and libraries to `build/<target>/`. Every target builds a static library and a shared library or DLL.

Use `--fallback` to force the byte-table CRC path, for example `build.bat --target=winarm64 --fallback` or `./build.sh --fallback`.

On POSIX targets, `./build.sh --install` builds the target, then copies `asmgz.h` to `$PREFIX/include` and the libraries to `$PREFIX/lib`. The default prefix is `/usr/local`. Use `./build.sh --uninstall` to remove them. `PREFIX` changes the install prefix, and `DESTDIR` adds a staging root. These options work for `ios-arm64` and `android-arm64` too; set `PREFIX` to the app, SDK, or Termux path. They do not work for Windows targets.

## 3. Include the header

The public header is `src/asmgz.h`. Pass `-Isrc` when you compile your program, or any current user/system include path:

```c
#include "asmgz.h"
```

The state structures are large. Allocate them as `static` objects or on the heap. Do not put them on a small stack.

- `asmgz_deflate_state` is 207,240 bytes on 64-bit targets.
- `asmgz_inflate_state` is 40,056 bytes on 64-bit targets.

## 4. Compress data

The compressor uses streaming calls. Set `next_in` and `avail_in` to your input, set `next_out` and `avail_out` to your output buffer, and pass `ASMGZ_FINISH` when the input is complete. Call again until the function returns `ASMGZ_DONE`.

```c
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "asmgz.h"

static asmgz_deflate_state ds;
static asmgz_inflate_state is;
static uint8_t in[1024];
static uint8_t packed[2048];
static uint8_t out[1024];

int main(void) {
    const char *text = "hello hello hello hello gzip\n";
    size_t n = strlen(text);
    memcpy(in, text, n);

    if (asmgz_deflate_init(&ds) != ASMGZ_OK) {
        return 1;
    }

    const uint8_t *next_in = in;
    size_t avail_in = n;
    uint8_t *next_out = packed;
    size_t avail_out = sizeof packed;
    int r;

    while ((r = asmgz_deflate(&ds, &next_in, &avail_in,
                              &next_out, &avail_out,
                              ASMGZ_FINISH)) == ASMGZ_NEED_OUTPUT) {
    }
    if (r != ASMGZ_DONE) {
        return 1;
    }
    size_t packed_len = (size_t)(next_out - packed);

    if (asmgz_inflate_init(&is) != ASMGZ_OK) {
        return 1;
    }

    next_in = packed;
    avail_in = packed_len;
    next_out = out;
    avail_out = sizeof out;

    while ((r = asmgz_inflate(&is, &next_in, &avail_in,
                              &next_out, &avail_out)) == ASMGZ_NEED_OUTPUT) {
    }
    if (r != ASMGZ_DONE) {
        return 1;
    }
    size_t out_len = (size_t)(next_out - out);

    if (out_len != n || memcmp(out, text, n) != 0) {
        return 1;
    }

    printf("compressed %zu bytes to %zu bytes\n", n, packed_len);
    return 0;
}
```

Compile and link on Linux x86-64:

```sh
cc -Os -Isrc tutorial.c build/linux-x86_64/libasmgz.a -o tutorial
```

Compile and link on macOS ARM64:

```sh
cc -Os -Isrc tutorial.c build/macos-arm64/libasmgz.a -o tutorial
```

Compile and link for iOS ARM64 and add the static library to your Xcode app target:

```sh
xcrun --sdk iphoneos clang -Os -Isrc -target arm64-apple-ios11 -c tutorial.c -o tutorial.o
```

Compile and link on Android ARM64 with the NDK clang wrapper, or with Termux on the phone:

```sh
CC=$NDK/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android21-clang
AR=$NDK/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-ar
CC=$CC AR=$AR ./build.sh --target=android-arm64
$CC -Os -Isrc tutorial.c build/android-arm64/libasmgz.a -o tutorial
```

The compressor writes a complete gzip stream by default. `packed` holds `packed_len` bytes of that stream. To check it, save those bytes to a file named `file.gz` with `fwrite(packed, 1, packed_len, f)`, then run `gzip -dc file.gz`. The output must match the original text.

## 5. Try the file examples

The `examples/` folder has two full command-line programs:

- `examples/compress.c`: compress a file to gzip and write `<input>.gz`.
- `examples/decompress.c`: decompress a gzip file and write the original name, or `<input>.out` when the name does not end in `.gz`.

Build and run them on Linux x86-64:

```sh
cc -Os -Isrc examples/compress.c build/linux-x86_64/libasmgz.a -o compress
cc -Os -Isrc examples/decompress.c build/linux-x86_64/libasmgz.a -o decompress
./compress README.md README.md.gz
./decompress README.md.gz restored.md
cmp README.md restored.md
```

Both programs read and write files in fixed 64 KiB chunks, so they work on files larger than memory. They print a message and remove the partial output file when a call or a file operation fails.

### Windows example builds

Build the library first. Then run the commands for your target.

Windows ARM64 with the MSVC toolchain (from an ARM64 MSVC developer prompt):

```bat
build.bat --target=winarm64
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\compress.c build\winarm64\libasmgz.lib /Fe:compress.exe /link /LTCG /OPT:REF /OPT:ICF
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\decompress.c build\winarm64\libasmgz.lib /Fe:decompress.exe /link /LTCG /OPT:REF /OPT:ICF
```

Windows x64 with MSVC (from an x64 MSVC developer prompt):

```bat
build.bat --target=win64 --toolchain=msvc
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\compress.c build\win64\libasmgz.lib /Fe:compress.exe /link /LTCG /OPT:REF /OPT:ICF
cl /nologo /O1 /Os /GL /GS- /GR- /Gy /Gw /MD /Isrc examples\decompress.c build\win64\libasmgz.lib /Fe:decompress.exe /link /LTCG /OPT:REF /OPT:ICF
```

For Windows x86 with MSVC, use an x86 developer prompt and `build.bat --target=win32 --toolchain=msvc`.

Windows x64 with Clang:

```sh
clang -O2 -Isrc examples/compress.c build/win64/libasmgz.a -o compress.exe
clang -O2 -Isrc examples/decompress.c build/win64/libasmgz.a -o decompress.exe
```

Windows x64 with MinGW-w64 GCC:

```sh
x86_64-w64-mingw32-gcc -O2 -Isrc examples/compress.c build/win64/libasmgz.a -o compress.exe
x86_64-w64-mingw32-gcc -O2 -Isrc examples/decompress.c build/win64/libasmgz.a -o decompress.exe
```

With MinGW-w64 GCC, add `-static` if the MinGW runtime DLLs are not next to the program.

## 6. Use other compression levels

`asmgz_deflate_init` uses level 9. To select another level, call `asmgz_deflate_init_level` with a value from 1 to 9:

```c
/* level 1 is faster and larger; level 9 is smaller */
if (asmgz_deflate_init_level(&ds, 1) != ASMGZ_OK) {
    return 1;
}
```

After one stream, call `asmgz_deflate_reset(&ds)` or `asmgz_inflate_reset(&is)` before you start a new stream with the same state.

## 7. Compute a CRC-32

`asmgz_crc32_update` uses the same CRC-32 as gzip and zlib. Start with `0`:

```c
uint32_t crc = asmgz_crc32_update(0, in, n);
/* feed more data with crc = asmgz_crc32_update(crc, more, more_len); */
```

The result matches `crc32(0, in, n)` from zlib.

## 8. Run the tests

On Linux x86-64, build the library and run the differential test suite against zlib:

```sh
./build.sh
cc -Os -Isrc -o test_asmgz tests/test_asmgz.c build/linux-x86_64/libasmgz.a -ldl
./test_asmgz
```

To test the byte-table CRC path, repeat the steps after `./build.sh --fallback`. The test program loads `libz.so.1`, `libz.1.dylib` (on macOS and iOS), or `zlib1.dll` at run time. No zlib header is needed.

## 9. Common problems

- Build or link errors about `asmgz.h`: add `-Isrc` to the compiler command.
- A crash or stack overflow in `main`: make the state structures `static` or allocate them with `malloc`.
- `ASMGZ_NEED_OUTPUT` repeats: give the compressor or decompressor a larger output buffer and call again with the same state.
- Inflate returns `ASMGZ_ERR_UNSUPPORTED`: the zlib stream uses `FDICT` (a preset dictionary). Preset dictionaries are not supported. Gzip `FEXTRA` fields are skipped and checked, so BGZF files can be read.
- The Windows DLL cannot be found: put `libasmgz.dll` next to the program, or link the static archive `libasmgz.a` (or `libasmgz.lib` with MSVC) instead.
