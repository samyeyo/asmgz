/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#ifndef _WIN32
#define _GNU_SOURCE
#include <dlfcn.h>
#else
#include <windows.h>
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "asmgz.h"

/* -----| check the public state ABI */
#if defined(__i386__) || defined(_M_IX86)
#if defined(_WIN32)
_Static_assert(sizeof(asmgz_deflate_state) == 207224, "deflate state ABI");
#else
_Static_assert(sizeof(asmgz_deflate_state) == 207224, "deflate state ABI");
#endif
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_count) == 73816, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_count) == 74388, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_count) == 74448, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_lens) == 74486, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_lens) == 74772, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_lens) == 74802, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_codes) == 74822, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_codes) == 75394, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_codes) == 75454, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle) == 75492, "dynamic RLE ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle_len) == 76124, "dynamic RLE ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hlit) == 76128, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hdist) == 76132, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hclen) == 76136, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_idx) == 76140, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle_pos) == 76144, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_tokens) == 76148, "dynamic token ABI");
_Static_assert(offsetof(asmgz_deflate_state, format) == 207220, "deflate format ABI");
_Static_assert(sizeof(asmgz_inflate_state) == 35428, "inflate state ABI");
_Static_assert(offsetof(asmgz_inflate_state, format) == 35424, "inflate format ABI");
_Static_assert(offsetof(asmgz_deflate_state, match_dist) == 40, "deflate match ABI");
_Static_assert(offsetof(asmgz_deflate_state, crc_opt) == 44, "deflate CRC option ABI");
_Static_assert(offsetof(asmgz_deflate_state, level) == 60, "deflate level ABI");
_Static_assert(offsetof(asmgz_deflate_state, obits) == 64, "deflate bit writer ABI");
_Static_assert(offsetof(asmgz_deflate_state, window) == 88, "deflate window ABI");
_Static_assert(offsetof(asmgz_deflate_state, head) == 65624, "deflate hash ABI");
_Static_assert(offsetof(asmgz_inflate_state, window_filled) == 32808, "inflate history ABI");
_Static_assert(offsetof(asmgz_inflate_state, in_ptr) == 32848, "inflate input ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_count) == 32864, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_sym) == 32928, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, dist_sym) == 33504, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, lens) == 33568, "inflate length ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_tab) == 33888, "inflate table ABI");
_Static_assert(offsetof(asmgz_inflate_state, dist_tab) == 34400, "inflate table ABI");
_Static_assert(offsetof(asmgz_inflate_state, cl_tab) == 34912, "inflate table ABI");
#else
_Static_assert(sizeof(asmgz_deflate_state) == 207240, "deflate state ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_count) == 73832, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_count) == 74404, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_count) == 74464, "dynamic count ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_lens) == 74502, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_lens) == 74788, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_lens) == 74818, "dynamic lens ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_lit_codes) == 74838, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_dist_codes) == 75410, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_cl_codes) == 75470, "dynamic code ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle) == 75508, "dynamic RLE ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle_len) == 76140, "dynamic RLE ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hlit) == 76144, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hdist) == 76148, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_hclen) == 76152, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_idx) == 76156, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_rle_pos) == 76160, "dynamic header ABI");
_Static_assert(offsetof(asmgz_deflate_state, dyn_tokens) == 76164, "dynamic token ABI");
_Static_assert(offsetof(asmgz_deflate_state, format) == 207236, "deflate format ABI");
_Static_assert(sizeof(asmgz_inflate_state) == 35448, "inflate state ABI");
_Static_assert(offsetof(asmgz_inflate_state, format) == 35440, "inflate format ABI");
_Static_assert(offsetof(asmgz_deflate_state, match_dist) == 40, "deflate match ABI");
_Static_assert(offsetof(asmgz_deflate_state, crc_opt) == 44, "deflate CRC option ABI");
_Static_assert(offsetof(asmgz_deflate_state, level) == 60, "deflate level ABI");
_Static_assert(offsetof(asmgz_deflate_state, obits) == 64, "deflate bit writer ABI");
_Static_assert(offsetof(asmgz_deflate_state, window) == 104, "deflate window ABI");
_Static_assert(offsetof(asmgz_deflate_state, head) == 65640, "deflate hash ABI");
_Static_assert(offsetof(asmgz_inflate_state, window_filled) == 32808, "inflate history ABI");
_Static_assert(offsetof(asmgz_inflate_state, in_ptr) == 32848, "inflate input ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_count) == 32880, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_sym) == 32944, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, dist_sym) == 33520, "inflate tree ABI");
_Static_assert(offsetof(asmgz_inflate_state, lens) == 33584, "inflate length ABI");
_Static_assert(offsetof(asmgz_inflate_state, lit_tab) == 33904, "inflate table ABI");
_Static_assert(offsetof(asmgz_inflate_state, dist_tab) == 34416, "inflate table ABI");
_Static_assert(offsetof(asmgz_inflate_state, cl_tab) == 34928, "inflate table ABI");
#endif

/* -----| minimal zlib ABI */
typedef unsigned char Bytef;
typedef unsigned int uInt;
typedef unsigned long uLong;
typedef struct z_stream_s {
    const Bytef *next_in;
    uInt avail_in;
    uLong total_in;
    Bytef *next_out;
    uInt avail_out;
    uLong total_out;
    const char *msg;
    void *state;
    void *zalloc;
    void *zfree;
    void *opaque;
    int data_type;
    uLong adler;
    uLong reserved;
} z_stream;

/* -----| zlib function pointers */
static void *zlib_handle;
static const char *(*zlibVersion_fn)(void);
static int (*z_deflateInit2_)(z_stream *, int, int, int, int, int, const char *, int);
static int (*z_deflate)(z_stream *, int);
static int (*z_deflateEnd)(z_stream *);
static int (*z_inflateInit2_)(z_stream *, int, const char *, int);
static int (*z_inflate)(z_stream *, int);
static int (*z_inflateEnd)(z_stream *);
static uLong (*z_crc32)(uLong, const Bytef *, uInt);

/* -----| load zlib with dlopen */
static void load_zlib(void)
{
#ifdef _WIN32
    {
        static const char *const names[] = { "zlib1.dll", "libz.dll", "zlib.dll", "libz-1.dll", NULL };
        int i;
        for (i = 0; names[i]; i++) {
            zlib_handle = (void *)LoadLibraryA(names[i]);
            if (zlib_handle) break;
        }
        if (!zlib_handle) {
            fprintf(stderr, "cannot load zlib1.dll: error %lu\n", (unsigned long)GetLastError());
            exit(2);
        }
    }
#else
#ifdef __ANDROID__
    zlib_handle = dlopen("libz.so", RTLD_NOW);
    if (!zlib_handle) {
        fprintf(stderr, "cannot load libz.so: %s\n", dlerror());
        exit(2);
    }
#elif defined(__APPLE__)
    zlib_handle = dlopen("libz.1.dylib", RTLD_NOW);
    if (!zlib_handle) {
        fprintf(stderr, "cannot load libz.1.dylib: %s\n", dlerror());
        exit(2);
    }
#else
    zlib_handle = dlopen("libz.so.1", RTLD_NOW);
    if (!zlib_handle) {
        fprintf(stderr, "cannot load libz.so.1: %s\n", dlerror());
        exit(2);
    }
#endif
#endif
#ifdef _WIN32
#define LOAD(var, sym) do { *(void **)(&var) = (void *)GetProcAddress((HMODULE)zlib_handle, sym); \
    if (!var) { fprintf(stderr, "missing zlib symbol %s\n", sym); exit(2); } } while (0)
#else
#define LOAD(var, sym) do { *(void **)(&var) = dlsym(zlib_handle, sym); \
    if (!var) { fprintf(stderr, "missing zlib symbol %s\n", sym); exit(2); } } while (0)
#endif
    LOAD(zlibVersion_fn, "zlibVersion");
    LOAD(z_deflateInit2_, "deflateInit2_");
    LOAD(z_deflate, "deflate");
    LOAD(z_deflateEnd, "deflateEnd");
    LOAD(z_inflateInit2_, "inflateInit2_");
    LOAD(z_inflate, "inflate");
    LOAD(z_inflateEnd, "inflateEnd");
    LOAD(z_crc32, "crc32");
#undef LOAD
}

/* -----| test counters, check macro, and random state */
static int failures;
static int checks;
#define CHECK(cond, ...) do { checks++; if (!(cond)) { failures++; \
    fprintf(stderr, "FAIL %s:%d: ", __FILE__, __LINE__); fprintf(stderr, __VA_ARGS__); \
    fprintf(stderr, "\n"); } } while (0)

static uint32_t rng_state = 0x12345678u;
/* -----| return the next pseudo-random 32-bit value */
static uint32_t rng32(void)
{
    uint32_t x = rng_state;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    return rng_state = x;
}

/* -----| compress input with zlib gzip */
static size_t zlib_gzip(const uint8_t *in, size_t n, int level, int strategy,
                        uint8_t *out, size_t cap)
{
    z_stream zs;
    memset(&zs, 0, sizeof zs);
    int r = z_deflateInit2_(&zs, level, 8, 31, 8, strategy, zlibVersion_fn(), (int)sizeof zs);
    if (r != 0) return 0;
    zs.next_in = in;
    zs.avail_in = (uInt)n;
    zs.next_out = out;
    zs.avail_out = (uInt)cap;
    r = z_deflate(&zs, 4 );
    size_t used = (size_t)zs.total_out;
    z_deflateEnd(&zs);
    if (r != 1 ) return 0;
    return used;
}

/* -----| zlib window bits for each framing format */
static int format_window_bits(int format)
{
    return format == ASMGZ_FORMAT_GZIP ? 31 :
           format == ASMGZ_FORMAT_ZLIB ? 15 : -15;
}

/* -----| compress input with zlib in a selected format */
static size_t zlib_format_compress(const uint8_t *in, size_t n, int level,
                                   int strategy, int format, uint8_t *out,
                                   size_t cap)
{
    z_stream zs;
    memset(&zs, 0, sizeof zs);
    int r = z_deflateInit2_(&zs, level, 8, format_window_bits(format), 8,
                            strategy, zlibVersion_fn(), (int)sizeof zs);
    if (r != 0) return 0;
    zs.next_in = in;
    zs.avail_in = (uInt)n;
    zs.next_out = out;
    zs.avail_out = (uInt)cap;
    r = z_deflate(&zs, 4);
    size_t used = (size_t)zs.total_out;
    z_deflateEnd(&zs);
    return r == 1 ? used : 0;
}

/* -----| decompress a selected format with zlib */
static int zlib_format_decompress(const uint8_t *in, size_t n, int format,
                                  uint8_t *out, size_t cap,
                                  size_t *used_in, size_t *used_out)
{
    z_stream zs;
    memset(&zs, 0, sizeof zs);
    int r = z_inflateInit2_(&zs, format_window_bits(format), zlibVersion_fn(),
                            (int)sizeof zs);
    if (r != 0) return -999;
    zs.next_in = in;
    zs.avail_in = (uInt)n;
    zs.next_out = out;
    zs.avail_out = (uInt)cap;
    r = z_inflate(&zs, 4);
    if (used_in) *used_in = (size_t)zs.total_in;
    if (used_out) *used_out = (size_t)zs.total_out;
    z_inflateEnd(&zs);
    return r;
}

/* -----| decompress gzip input with zlib */
static int zlib_gunzip(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                       size_t *used_in, size_t *used_out)
{
    z_stream zs;
    memset(&zs, 0, sizeof zs);
    int r = z_inflateInit2_(&zs, 31, zlibVersion_fn(), (int)sizeof zs);
    if (r != 0) return -999;
    zs.next_in = in;
    zs.avail_in = (uInt)n;
    zs.next_out = out;
    zs.avail_out = (uInt)cap;
    r = z_inflate(&zs, 4 );
    if (used_in) *used_in = (size_t)zs.total_in;
    if (used_out) *used_out = (size_t)zs.total_out;
    z_inflateEnd(&zs);
    return r;
}

/* -----| compress input with asmgz in chunks and a selected format */
static int our_deflate_format(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                              size_t *outlen, size_t in_chunk, size_t out_chunk,
                              int reset_reuse, int level, int format)
{
    static asmgz_deflate_state st;
    if (!reset_reuse) CHECK(asmgz_deflate_init_format(&st, level, format) == ASMGZ_OK, "deflate_init_format");
    else CHECK(asmgz_deflate_reset(&st) == ASMGZ_OK, "deflate_reset");
    size_t pos = 0, produced = 0;
    int status = 0;
    for (unsigned guard = 0; guard < 5000000; guard++) {
        size_t take = n - pos;
        if (take > in_chunk) take = in_chunk;
        const uint8_t *pin = in + pos;
        size_t ain = take;
        uint8_t *pout = out + produced;
        size_t aout = out_chunk;
        if (aout > cap - produced) aout = cap - produced;
        size_t aout_req = aout;
        int flush = (pos + take == n) ? ASMGZ_FINISH : ASMGZ_NO_FLUSH;
        status = asmgz_deflate(&st, &pin, &ain, &pout, &aout, flush);
        size_t consumed = take - ain;
        pos += consumed;
        produced += aout_req - aout;
        if (status < 0) break;
        if (status == ASMGZ_DONE) break;
        if (status == ASMGZ_NEED_INPUT && consumed == 0 && take > 0) break;
    }
    *outlen = produced;
    return status;
}

/* -----| compress input with asmgz in gzip format */
static int our_deflate(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                       size_t *outlen, size_t in_chunk, size_t out_chunk, int reset_reuse)
{
    return our_deflate_format(in, n, out, cap, outlen, in_chunk, out_chunk,
                              reset_reuse, ASMGZ_LEVEL_DEFAULT, ASMGZ_FORMAT_GZIP);
}

struct inflate_result {
    int status;
    size_t used_in;
    size_t produced;
};

/* -----| decompress input with asmgz in chunks and a selected format */
static struct inflate_result our_inflate_format(const uint8_t *in, size_t n, uint8_t *out,
                                                 size_t cap, size_t in_chunk, size_t out_chunk,
                                                 int reset_reuse, int format)
{
    static asmgz_inflate_state st;
    if (!reset_reuse) CHECK(asmgz_inflate_init_format(&st, format) == ASMGZ_OK, "inflate_init_format");
    else CHECK(asmgz_inflate_reset(&st) == ASMGZ_OK, "inflate_reset");
    size_t pos = 0, produced = 0;
    int status = 0;
    for (unsigned guard = 0; guard < 5000000; guard++) {
        size_t take = n - pos;
        if (take > in_chunk) take = in_chunk;
        const uint8_t *pin = in + pos;
        size_t ain = take;
        uint8_t *pout = out + produced;
        size_t aout = out_chunk;
        if (aout > cap - produced) aout = cap - produced;
        size_t aout_req = aout;
        status = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
        size_t consumed = take - ain;
        pos += consumed;
        produced += aout_req - aout;
        if (status <= 0) break;
        if (status == ASMGZ_DONE) break;
        if (status == ASMGZ_NEED_INPUT && pos == n && take == 0) break;
    }
    struct inflate_result r = { status, pos, produced };
    return r;
}

/* -----| decompress gzip input with asmgz in chunks */
static struct inflate_result our_inflate(const uint8_t *in, size_t n, uint8_t *out,
                                          size_t cap, size_t in_chunk, size_t out_chunk,
                                          int reset_reuse)
{
    return our_inflate_format(in, n, out, cap, in_chunk, out_chunk, reset_reuse,
                              ASMGZ_FORMAT_GZIP);
}

/* -----| build a gzip member around raw deflate data */
static size_t make_gzip_custom(const uint8_t *payload, size_t plen, const uint8_t *data,
                               size_t dlen, uint8_t flags, int bad_fhcrc,
                               uint8_t *out, size_t cap)
{
    (void)cap;
    size_t p = 0;
    out[p++] = 0x1f; out[p++] = 0x8b; out[p++] = 8; out[p++] = flags;
    out[p++] = 0; out[p++] = 0; out[p++] = 0; out[p++] = 0;
    out[p++] = 0; out[p++] = 3;
    if (flags & 0x04) {
        const uint8_t extra[] = { 'B', 'C', 2, 0, 0x99, 0x88 };
        out[p++] = 6; out[p++] = 0;
        memcpy(out + p, extra, 6); p += 6;
    }
    if (flags & 0x08) { const char *name = "http.txt"; while (*name) out[p++] = (uint8_t)*name++; out[p++] = 0; }
    if (flags & 0x10) { const char *cmt = "asmgz test"; while (*cmt) out[p++] = (uint8_t)*cmt++; out[p++] = 0; }
    if (flags & 0x02) {
        uint32_t hc = (uint32_t)z_crc32(0, out, (uInt)p) & 0xffff;
        if (bad_fhcrc) hc ^= 0x1234;
        out[p++] = (uint8_t)hc; out[p++] = (uint8_t)(hc >> 8);
    }
    memcpy(out + p, payload, plen); p += plen;
    uint32_t crc = (uint32_t)z_crc32(0, data, (uInt)dlen);
    out[p++] = (uint8_t)crc; out[p++] = (uint8_t)(crc >> 8);
    out[p++] = (uint8_t)(crc >> 16); out[p++] = (uint8_t)(crc >> 24);
    out[p++] = (uint8_t)dlen; out[p++] = (uint8_t)(dlen >> 8);
    out[p++] = (uint8_t)(dlen >> 16); out[p++] = (uint8_t)(dlen >> 24);
    return p;
}

/* -----| compress input to raw deflate with zlib */
static size_t zlib_raw_deflate(const uint8_t *in, size_t n, uint8_t *out, size_t cap)
{
    z_stream zs;
    memset(&zs, 0, sizeof zs);
    int r = z_deflateInit2_(&zs, 6, 8, -15, 8, 0, zlibVersion_fn(), (int)sizeof zs);
    if (r != 0) return 0;
    zs.next_in = in; zs.avail_in = (uInt)n;
    zs.next_out = out; zs.avail_out = (uInt)cap;
    r = z_deflate(&zs, 4);
    size_t used = (size_t)zs.total_out;
    z_deflateEnd(&zs);
    return r == 1 ? used : 0;
}

static int db_a[4], db_len;
/* -----| generate a de Bruijn sequence */
static void db_gen(uint8_t *out, int k, int n, int t, int p)
{
    if (t > n) {
        if (n % p == 0)
            for (int j = 1; j <= p; j++) out[db_len++] = (uint8_t)db_a[j];
    } else {
        db_a[t] = db_a[t - p];
        db_gen(out, k, n, t + 1, p);
        for (int j = db_a[t - p] + 1; j < k; j++) {
            db_a[t] = j;
            db_gen(out, k, n, t + 1, t);
        }
    }
}

/* -----| fill test input with a selected pattern */
static void fill_pattern(uint8_t *p, size_t n, int mode)
{
    if (mode == 0) {
        for (size_t i = 0; i < n; i++) p[i] = (uint8_t)rng32();
    } else if (mode == 1) {
        const char *s = "The quick brown fox jumps over the lazy dog. ";
        size_t sl = strlen(s);
        for (size_t i = 0; i < n; i++) p[i] = (uint8_t)s[i % sl];
    } else if (mode == 2) {
        for (size_t i = 0; i < n; i++) p[i] = (uint8_t)(i & 255);
    } else if (mode == 3) {
        for (size_t i = 0; i < n; i++) {
            unsigned r = rng32();
            p[i] = (r % 23 == 0) ? (uint8_t)rng32() : (uint8_t)('a' + (i % 5));
        }
    } else if (mode == 4) {
        for (size_t i = 0; i < n; i++) p[i] = (uint8_t)((i % 97) < 50 ? 'A' + (i % 13) : rng32());
    } else {
        static const uint8_t *db;
        static uint8_t seq[8000];
        if (!db) {
            db_len = 0;
            db_gen(seq, 20, 3, 1, 1);
            db = seq;
        }
        for (size_t i = 0; i < n && i < 8000; i++) p[i] = db[i];
    }
}

/* -----| check round-trip encoding and decoding */
static void test_roundtrip_data(const char *name, const uint8_t *data, size_t n,
                                size_t big_cap, uint8_t *gz, uint8_t *dec)
{
    size_t gzlen = 0, used_in = 0, used_out = 0;
    int st;

    for (size_t ci = 0; ci < 3; ci++) {
        size_t in_chunk = ci == 0 ? 1 : (ci == 1 ? 7 : 4096);
        size_t out_chunk = ci == 0 ? 1 : (ci == 1 ? 3 : 4096);
        st = our_deflate(data, n, gz, big_cap, &gzlen, in_chunk, out_chunk, 0);
        CHECK(st == ASMGZ_DONE, "%s our_deflate chunks %zu/%zu status %d", name, in_chunk, out_chunk, st);
        CHECK(gzlen >= 18 && gz[0] == 0x1f && gz[1] == 0x8b && gz[2] == 8, "%s gzip framing", name);
        int zr = zlib_gunzip(gz, gzlen, dec, n + 16, &used_in, &used_out);
        CHECK(zr == 1, "%s zlib failed to inflate our output (%d)", name, zr);
        CHECK(used_out == n && memcmp(dec, data, n) == 0, "%s zlib roundtrip data", name);
        CHECK(used_in == gzlen, "%s zlib consumed %zu of %zu", name, used_in, gzlen);
        struct inflate_result ir = our_inflate(gz, gzlen, dec, n + 16,
                                               ci == 0 ? 1 : 5, ci == 0 ? 1 : 11, 0);
        CHECK(ir.status == ASMGZ_DONE, "%s our_inflate own stream status %d", name, ir.status);
        CHECK(ir.produced == n && memcmp(dec, data, n) == 0, "%s our roundtrip data", name);
        CHECK(ir.used_in == gzlen, "%s our inflate consumed %zu of %zu", name, ir.used_in, gzlen);
    }

    size_t gzlen2 = 0;
    st = our_deflate(data, n, dec == gz ? gz : gz + big_cap, big_cap, &gzlen2, 3, 5, 1);
    CHECK(st == ASMGZ_DONE, "%s deflate_reset reuse status %d", name, st);

    int levels[] = { 0, 1, 6, 9, 6, 6 };
    int strategies[] = { 0, 0, 0, 4 , 2 , 3  };
    for (int i = 0; i < 6; i++) {
        size_t zlen = zlib_gzip(data, n, levels[i], strategies[i], gz, big_cap);
        CHECK(zlen > 18, "%s zlib compress failed level %d", name, levels[i]);
        struct inflate_result ir = our_inflate(gz, zlen, dec, n + 16, 1, 1, 0);
        CHECK(ir.status == ASMGZ_DONE, "%s inflate zlib L%d status %d", name, levels[i], ir.status);
        CHECK(ir.produced == n && memcmp(dec, data, n) == 0, "%s inflate zlib L%d data", name, levels[i]);
        CHECK(ir.used_in == zlen, "%s inflate zlib L%d used_in %zu/%zu", name, levels[i], ir.used_in, zlen);

        size_t zlen2 = zlib_gzip(data, n, 6, 0, gz + big_cap, big_cap);
        struct inflate_result ir2 = our_inflate(gz + big_cap, zlen2, dec, n + 16, 13, 17, 1);
        CHECK(ir2.status == ASMGZ_DONE && ir2.produced == n && memcmp(dec, data, n) == 0,
              "%s inflate_reset reuse", name);
    }
    (void)used_in;
}

/* -----| check gzip headers and error handling */
static void test_headers_and_errors(const uint8_t *data, size_t n,
                                    uint8_t *payload, size_t payload_cap,
                                    uint8_t *gz, size_t gz_cap, uint8_t *dec)
{
    size_t plen = zlib_raw_deflate(data, n, payload, payload_cap);
    CHECK(plen > 0, "raw deflate fixture");
    size_t glen;
    struct inflate_result r;

    uint8_t flag_sets[] = { 0x00, 0x01 , 0x04 , 0x08 , 0x10 ,
                            0x18 , 0x02 , 0x06 ,
                            0x0c , 0x14 , 0x0a , 0x1a , 0x1e };
    for (size_t i = 0; i < sizeof flag_sets; i++) {
        glen = make_gzip_custom(payload, plen, data, n, flag_sets[i], 0, gz, gz_cap);
        r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
        CHECK(r.status == ASMGZ_DONE && r.produced == n && memcmp(dec, data, n) == 0,
              "header flags 0x%02x accepted (status %d)", flag_sets[i], r.status);
        int zr = zlib_gunzip(gz, glen, dec, n + 16, NULL, NULL);
        CHECK(zr == 1, "zlib accepts header flags 0x%02x", flag_sets[i]);
    }

    glen = make_gzip_custom(payload, plen, data, n, 0x02, 1, gz, gz_cap);
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "bad FHCRC -> header error, got %d", r.status);

    glen = make_gzip_custom(payload, plen, data, n, 0x04, 0, gz, gz_cap);
    for (size_t cut = 10; cut < 18; cut++) {
        r = our_inflate(gz, cut, dec, n + 16, 1, 1, 0);
        CHECK(r.status == ASMGZ_NEED_INPUT, "FEXTRA truncated at %zu -> NEED_INPUT, got %d",
              cut, r.status);
    }
    glen = make_gzip_custom(payload, plen, data, n, 0x06, 1, gz, gz_cap);
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "bad FHCRC with FEXTRA -> header error, got %d", r.status);

    glen = make_gzip_custom(payload, plen, data, n, 0x20, 0, gz, gz_cap);
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "reserved flag -> header error, got %d", r.status);

    glen = zlib_gzip(data, n, 6, 0, gz, gz_cap);
    gz[0] ^= 1;
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "bad ID1 -> header error, got %d", r.status);
    gz[0] ^= 1; gz[1] ^= 1;
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "bad ID2 -> header error, got %d", r.status);
    gz[1] ^= 1; gz[2] = 7;
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_HEADER, "bad CM -> header error, got %d", r.status);
    gz[2] = 8;

    gz[glen - 8] ^= 0x55;
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_CRC, "CRC mismatch -> CRC error, got %d", r.status);
    CHECK(zlib_gunzip(gz, glen, dec, n + 16, NULL, NULL) < 0, "zlib rejects CRC mismatch");
    gz[glen - 8] ^= 0x55;

    gz[glen - 4] ^= 1;
    r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_ISIZE, "ISIZE mismatch -> ISIZE error, got %d", r.status);
    gz[glen - 4] ^= 1;

    {
        uint8_t save = gz[12];
        gz[12] ^= 0xff;
        r = our_inflate(gz, glen, dec, n + 16, 1, 1, 0);
        CHECK(r.status < 0, "corrupt payload -> negative error, got %d", r.status);
        gz[12] = save;
    }

    for (size_t cut = 0; cut < glen; cut++) {
        r = our_inflate(gz, cut, dec, n + 16, 1, 1, 0);
        CHECK(r.status == ASMGZ_NEED_INPUT, "truncated at %zu/%zu -> NEED_INPUT, got %d",
              cut, glen, r.status);
    }

    {
        asmgz_inflate_state st;
        CHECK(asmgz_inflate_init(&st) == ASMGZ_OK, "init zero-out");
        const uint8_t *pin = gz; size_t ain = glen;
        uint8_t dummy[1]; uint8_t *pout = dummy; size_t aout = 0;
        int status = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
        CHECK(status == ASMGZ_NEED_OUTPUT && aout == 0 && (size_t)(pin - gz) <= glen,
              "zero output -> NEED_OUTPUT with no output written, got %d", status);

        uint8_t *po = dec; size_t ao = n + 16;
        status = asmgz_inflate(&st, &pin, &ain, &po, &ao);
        CHECK(status == ASMGZ_DONE && (size_t)(po - dec) == n && memcmp(dec, data, n) == 0,
              "recover after zero output, status %d", status);
    }

    {
        size_t badlen = zlib_gzip(data, n, 6, 0, gz, gz_cap);
        gz[badlen - 8] ^= 0x55;
        asmgz_inflate_state st;
        CHECK(asmgz_inflate_init(&st) == ASMGZ_OK, "sticky init");
        const uint8_t *pin = gz; size_t ain = badlen;
        uint8_t *po = dec; size_t ao = n + 16;
        int s1 = asmgz_inflate(&st, &pin, &ain, &po, &ao);
        CHECK(s1 == ASMGZ_ERR_CRC, "sticky: first call CRC error, got %d", s1);
        uint8_t extra[8] = { 0 };
        pin = extra; ain = sizeof extra; po = dec; ao = n + 16;
        int s2 = asmgz_inflate(&st, &pin, &ain, &po, &ao);
        CHECK(s2 == ASMGZ_ERR_CRC && ain == sizeof extra,
              "sticky: second call keeps CRC error, got %d, left %zu", s2, ain);
        gz[badlen - 8] ^= 0x55;
        CHECK(asmgz_inflate_reset(&st) == ASMGZ_OK, "sticky reset");
        pin = gz; ain = badlen; po = dec; ao = n + 16;
        CHECK(asmgz_inflate(&st, &pin, &ain, &po, &ao) == ASMGZ_DONE, "sticky: recovers after reset");
        pin = extra; ain = sizeof extra; po = dec; ao = n + 16;
        CHECK(asmgz_inflate(&st, &pin, &ain, &po, &ao) == ASMGZ_DONE && ain == sizeof extra,
              "sticky: DONE stays DONE");
    }

    {
        size_t g1 = zlib_gzip(data, n, 6, 0, gz, gz_cap);
        size_t g2 = zlib_gzip(data, n, 9, 0, gz + g1, gz_cap - g1);
        r = our_inflate(gz, g1 + g2, dec, n + 16, 3, 7, 0);
        CHECK(r.status == ASMGZ_DONE && r.used_in == g1 && r.produced == n,
              "concatenated: first member only (%d, %zu/%zu, %zu)", r.status, r.used_in, g1, r.produced);
    }
}

/* -----| check literal-only dynamic blocks */
static void test_dynamic_literal_only(void)
{
    static const uint8_t gz[] = {
        0x1f,0x8b,0x08,0x00,0x00,0x00,0x00,0x00,0x00,0x03,
        0x05,0xc0,0x01,0x05,0x00,0x00,0x00,0x00,0xa0,0x6d,0xfd,0x3f,0x15,0x01,
        0x8b,0x9e,0xd9,0xd3,0x01,0x00,0x00,0x00
    };
    uint8_t dec[8];
    struct inflate_result r = our_inflate(gz, sizeof gz, dec, sizeof dec, 1, 1, 0);
    CHECK(r.status == ASMGZ_DONE && r.produced == 1 && dec[0] == 'A' && r.used_in == sizeof gz,
          "dynamic literal-only / empty distance tree (status %d, produced %zu)", r.status, r.produced);
    CHECK(zlib_gunzip(gz, sizeof gz, dec, sizeof dec, NULL, NULL) == 1, "zlib accepts empty distance tree fixture");
    uint8_t bad[sizeof gz];
    memcpy(bad, gz, sizeof gz);
    bad[11] |= 0x1e;
    r = our_inflate(bad, sizeof bad, dec, sizeof dec, 1, 1, 0);
    CHECK(r.status == ASMGZ_ERR_FORMAT, "reserved HLIT=30 rejected, got %d", r.status);

    static const uint8_t wide_cl[] = {
        0x1f,0x8b,0x08,0x00,0x00,0x00,0x00,0x00,0x00,0x03,0x05,0xe0,
        0x0b,0xa4,0x6d,0xdb,0xb6,0x6d,0xdb,0x02,0x00,0x00,0x00,0x00,
        0x00,0x00,0x00,0x08,0xfe,0xff,0xff,0xff,0xff,0xff,0xff,0xff,
        0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,
        0xff,0xff,0xff,0xff,0xff,0xff,0xff,0x7f,0x02,0x01,0x8b,0x9e,
        0xd9,0xd3,0x01,0x00,0x00,0x00
    };
    r = our_inflate(wide_cl, sizeof wide_cl, dec, sizeof dec, 1, 1, 0);
    CHECK(r.status == ASMGZ_DONE && r.produced == 1 && dec[0] == 'A' && r.used_in == sizeof wide_cl,
          "dynamic wide code-length tree / repeat 16 (status %d, produced %zu)", r.status, r.produced);
    CHECK(zlib_gunzip(wide_cl, sizeof wide_cl, dec, sizeof dec, NULL, NULL) == 1,
          "zlib accepts wide code-length tree fixture");

    static const uint8_t single_lit[] = {
        0x1f,0x8b,0x08,0x00,0x00,0x00,0x00,0x00,0x00,0x03,0x05,0xc0,
        0x01,0x04,0x00,0x00,0x00,0x00,0x10,0x00,0x00,0x00,0x00,0x00,
        0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
        0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
        0x00,0x00,0x80,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
    };
    r = our_inflate(single_lit, sizeof single_lit, dec, sizeof dec, 1, 1, 0);
    CHECK(r.status == ASMGZ_DONE && r.produced == 0 && r.used_in == sizeof single_lit,
          "dynamic single-code length-1 literal tree (status %d, produced %zu)", r.status, r.produced);
    CHECK(zlib_gunzip(single_lit, sizeof single_lit, dec, sizeof dec, NULL, NULL) == 1,
          "zlib accepts single-code literal tree fixture");
}

/* -----| check dynamic encoder output and chunking */
static void test_dynamic_encoder(uint8_t *data, size_t maxn,
                                 uint8_t *gz, size_t gzcap,
                                 uint8_t *dec, size_t deccap)
{
    struct { const char *name; size_t n; int mode; int want_dynamic; } sets[] = {
        { "repeat-text-100k", 100000, 1, 1 },
        { "cyclic-5k", 5000, 2, 1 },
        { "mixed-40k", 40000, 3, 1 },
        { "semi-50k", 50000, 4, 1 },
        { "literal-only-8k", 8000, 5, 1 },
        { "random-70k", 70000, 0, 0 },
        { "short-29", 29, 1, 0 },
    };
    for (size_t si = 0; si < sizeof sets / sizeof sets[0]; si++) {
        size_t n = sets[si].n;
        if (n > maxn) continue;
        fill_pattern(data, n, sets[si].mode);
        for (int ci = 0; ci < 3; ci++) {
            size_t ich = ci == 0 ? 1 : (ci == 1 ? 7 : 4096);
            size_t och = ci == 0 ? 1 : (ci == 1 ? 3 : 4096);
            size_t glen = 0;
            int st = our_deflate(data, n, gz, gzcap, &glen, ich, och, 0);
            CHECK(st == ASMGZ_DONE, "dynamic %s chunks %zu/%zu status %d",
                  sets[si].name, ich, och, st);
            int zr = zlib_gunzip(gz, glen, dec, deccap, NULL, NULL);
            CHECK(zr == 1, "zlib rejects dynamic %s chunks %zu/%zu (%d)",
                  sets[si].name, ich, och, zr);
            CHECK(memcmp(dec, data, n) == 0, "zlib dynamic %s data mismatch", sets[si].name);
            struct inflate_result ir = our_inflate(gz, glen, dec, deccap, 1, 1, 0);
            CHECK(ir.status == ASMGZ_DONE && ir.produced == n && ir.used_in == glen &&
                  memcmp(dec, data, n) == 0,
                  "our inflate rejects dynamic %s chunks %zu/%zu (status %d)",
                  sets[si].name, ich, och, ir.status);
            if (ci == 2) {
                unsigned bt = (gz[10] >> 1) & 3u;
                if (sets[si].want_dynamic) {
                    CHECK(bt == 2, "dynamic %s first block type %u (want 2)",
                          sets[si].name, bt);
                } else {
                    CHECK(bt != 2, "small/incompressible %s should not use dynamic (type %u)",
                          sets[si].name, bt);
                }
                printf("  dynamic %-16s n=%-6zu -> %zu bytes, block type %u ok\n",
                       sets[si].name, n, glen, bt);
            }
        }
    }
}

/* -----| check rejection of a match before output */
static void test_invalid_distance_before_output(void)
{
    static const uint8_t gz[] = {
        0x1f,0x8b,0x08,0x00,0,0,0,0,0,0x03,
        0x03,0x02,0x00,
        0,0,0,0, 3,0,0,0
    };
    static asmgz_inflate_state st;
    uint8_t out[8];
    for (int dirty = 0; dirty < 2; dirty++) {
        if (dirty) memset(&st, 0xa5, sizeof st);
        CHECK(asmgz_inflate_reset(&st) == ASMGZ_OK, "invalid-distance reset");
        const uint8_t *pin = gz; size_t ain = sizeof gz;
        uint8_t *pout = out; size_t aout = sizeof out;
        int status = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
        CHECK(status == ASMGZ_ERR_FORMAT,
              "distance before output%s -> FORMAT, got %d", dirty ? " after dirty reset" : "", status);
        CHECK(pout == out, "invalid distance writes no output");
    }
}

/* -----| check maximum distance and mixed block types */
static void test_max_distance_and_stored_then_fixed(void)
{
    enum { N = 32768, EXTRA = 258, TOTAL = N + EXTRA };
    static asmgz_inflate_state st;
    static uint8_t data[TOTAL], gz[10 + 5 + N + 32 + 8], dec[TOTAL + 16];
    fill_pattern(data, N, 0);
    memcpy(data + N, data, EXTRA);

    static const uint8_t hdr[10] = { 0x1f,0x8b,8,0,0,0,0,0,0,3 };
    memcpy(gz, hdr, 10);
    size_t byte_pos = 10;

    gz[byte_pos++] = 0x00;
    gz[byte_pos++] = 0x00; gz[byte_pos++] = 0x80;
    gz[byte_pos++] = 0xff; gz[byte_pos++] = 0x7f;
    memcpy(gz + byte_pos, data, N);
    byte_pos += N;

    size_t bitpos = byte_pos * 8;
    memset(gz + byte_pos, 0, 32);
#define PUT_LSB(v, n) do { unsigned _v = (unsigned)(v); int _n = (n); \
        for (int _i = 0; _i < _n; _i++) { \
            if ((_v >> _i) & 1u) gz[bitpos >> 3] |= (uint8_t)(1u << (bitpos & 7)); \
            bitpos++; } } while (0)
#define PUT_CODE(c, n) do { unsigned _c = (unsigned)(c); int _n = (n); \
        for (int _i = _n - 1; _i >= 0; _i--) PUT_LSB((_c >> _i) & 1u, 1); } while (0)
    PUT_LSB(1, 1);
    PUT_LSB(1, 2);
    PUT_CODE(0xc0 + 5, 8);
    PUT_CODE(29, 5);
    PUT_LSB(8191, 13);
    PUT_CODE(0, 7);
    bitpos = (bitpos + 7) & ~(size_t)7;
    byte_pos = bitpos >> 3;
#undef PUT_LSB
#undef PUT_CODE

    uint32_t crc = (uint32_t)z_crc32(0, data, TOTAL);
    gz[byte_pos++] = (uint8_t)crc; gz[byte_pos++] = (uint8_t)(crc >> 8);
    gz[byte_pos++] = (uint8_t)(crc >> 16); gz[byte_pos++] = (uint8_t)(crc >> 24);
    uint32_t len = TOTAL;
    gz[byte_pos++] = (uint8_t)len; gz[byte_pos++] = (uint8_t)(len >> 8);
    gz[byte_pos++] = (uint8_t)(len >> 16); gz[byte_pos++] = (uint8_t)(len >> 24);
    size_t gzlen = byte_pos;

    CHECK(asmgz_inflate_init(&st) == ASMGZ_OK, "max-distance init");
    const uint8_t *pin = gz; size_t ain = gzlen;
    uint8_t *pout = dec; size_t aout = sizeof dec;
    int status = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(status == ASMGZ_DONE, "max distance 32768 / stored then fixed status %d", status);
    CHECK((size_t)(pout - dec) == TOTAL && memcmp(dec, data, TOTAL) == 0,
          "max distance 32768 output data (%zu bytes)", (size_t)(pout - dec));
    CHECK(pin == gz + gzlen, "max distance fixture fully consumed");
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1,
          "zlib accepts max-distance fixture");
}

/* -----| check finish modes and state reset */
static void test_finish_modes(void)
{
    static asmgz_deflate_state ds;
    static asmgz_inflate_state is;
    static uint8_t data[40000], gz[100000], dec[40032];
    const size_t n = sizeof data, cap = sizeof gz;
    fill_pattern(data, n, 3);

    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "finish A init");
    const uint8_t *pin = data; size_t ain = n;
    uint8_t *pout = gz; size_t aout = cap;
    int st = asmgz_deflate(&ds, &pin, &ain, &pout, &aout, ASMGZ_FINISH);
    size_t glen = cap - aout;
    CHECK(st == ASMGZ_DONE && ain == 0, "single-call FINISH with %zu input bytes (status %d, left %zu)", n, st, ain);
    CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, data, n) == 0,
          "single-call FINISH validates with zlib");

    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "finish B init");
    pin = data; ain = n; pout = gz; aout = cap;
    st = asmgz_deflate(&ds, &pin, &ain, &pout, &aout, ASMGZ_NO_FLUSH);
    CHECK(st == ASMGZ_NEED_INPUT && ain == 0, "NO_FLUSH consumed all input and buffered (status %d, left %zu)", st, ain);
    size_t zero = 0;
    for (unsigned guard = 0; guard < 1000 && st != ASMGZ_DONE; guard++) {
        pin = data + n;
        st = asmgz_deflate(&ds, &pin, &zero, &pout, &aout, ASMGZ_FINISH);
        CHECK(st >= 0, "late FINISH error %d", st);
    }
    glen = cap - aout;
    CHECK(st == ASMGZ_DONE, "late FINISH reaches DONE");
    CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, data, n) == 0,
          "late FINISH validates with zlib");

    memset(&ds, 0xa5, sizeof ds);
    CHECK(asmgz_deflate_reset(&ds) == ASMGZ_OK, "dirty deflate reset");
    pin = data; ain = n; pout = gz; aout = cap;
    st = asmgz_deflate(&ds, &pin, &ain, &pout, &aout, ASMGZ_FINISH);
    glen = cap - aout;
    CHECK(st == ASMGZ_DONE, "compress after dirty reset");
    memset(&is, 0x5a, sizeof is);
    CHECK(asmgz_inflate_reset(&is) == ASMGZ_OK, "dirty inflate reset");
    const uint8_t *gin = gz; size_t gleft = glen;
    uint8_t *dout = dec; size_t dleft = sizeof dec;
    st = asmgz_inflate(&is, &gin, &gleft, &dout, &dleft);
    CHECK(st == ASMGZ_DONE && (size_t)(dout - dec) == n && memcmp(dec, data, n) == 0,
          "inflate after dirty reset (status %d)", st);
}

/* -----| deflate a full buffer and return status */
static int deflate_full(asmgz_deflate_state *st, const uint8_t *in, size_t n,
                        uint8_t *out, size_t cap, size_t *outlen)
{
    const uint8_t *pin = in;
    size_t ain = n;
    uint8_t *pout = out;
    size_t aout = cap;
    int status = asmgz_deflate(st, &pin, &ain, &pout, &aout, ASMGZ_FINISH);
    *outlen = cap - aout;
    return status == ASMGZ_DONE && ain == 0 ? status : -99;
}

/* -----| check compression levels 1 to 9 */
static void test_compression_levels(void)
{
    enum { N = 24000, CAP = 40000 };
    static uint8_t data[N], gz[CAP], gz_default[CAP], dec[N + 16];
    static asmgz_deflate_state ds;
    size_t sizes[10] = { 0 }, deflen = 0;
    int st;
    fill_pattern(data, N, 1);

    CHECK(asmgz_deflate_init_level(NULL, ASMGZ_LEVEL_DEFAULT) == ASMGZ_ERR_ARG, "init_level NULL");
    CHECK(asmgz_deflate_init_level(&ds, 0) == ASMGZ_ERR_ARG, "init_level 0 rejected");
    CHECK(asmgz_deflate_init_level(&ds, 10) == ASMGZ_ERR_ARG, "init_level 10 rejected");
    memset(&ds, 0xa5, sizeof ds);
    CHECK(asmgz_deflate_init_level(&ds, 3) == ASMGZ_OK && ds.level == 3,
          "init_level resets dirty state and keeps level 3");

    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK && ds.level == ASMGZ_LEVEL_DEFAULT,
          "default init selects level %u", (unsigned)ds.level);
    st = deflate_full(&ds, data, N, gz_default, CAP, &deflen);
    CHECK(st == ASMGZ_DONE && deflen > 18, "default level deflate status %d len %zu", st, deflen);

    for (int lvl = ASMGZ_LEVEL_MIN; lvl <= ASMGZ_LEVEL_MAX; lvl++) {
        CHECK(asmgz_deflate_init_level(&ds, lvl) == ASMGZ_OK && ds.level == (uint32_t)lvl,
              "init_level %d state level %u", lvl, (unsigned)ds.level);
        st = deflate_full(&ds, data, N, gz, CAP, &sizes[lvl]);
        CHECK(st == ASMGZ_DONE, "level %d deflate status %d", lvl, st);
        CHECK(zlib_gunzip(gz, sizes[lvl], dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, data, N) == 0,
              "level %d zlib roundtrip (%zu bytes)", lvl, sizes[lvl]);
        struct inflate_result ir = our_inflate(gz, sizes[lvl], dec, sizeof dec, 1, 1, 0);
        CHECK(ir.status == ASMGZ_DONE && ir.produced == N && ir.used_in == sizes[lvl] &&
              memcmp(dec, data, N) == 0, "level %d our inflate status %d", lvl, ir.status);
    }
    CHECK(sizes[9] == deflen && memcmp(gz, gz_default, deflen) == 0,
          "level 9 output matches default (%zu vs %zu bytes)", sizes[9], deflen);
    CHECK(sizes[1] > sizes[9], "level 1 output larger than level 9 (%zu vs %zu bytes)",
          sizes[1], sizes[9]);
    CHECK(asmgz_deflate_reset(&ds) == ASMGZ_OK && ds.level == ASMGZ_LEVEL_DEFAULT,
          "deflate_reset restores default level");
    printf("  compression levels 1..9 sizes:");
    for (int lvl = 1; lvl <= 9; lvl++) printf(" L%d=%zu", lvl, sizes[lvl]);
    printf("\n");
}

/* -----| compare CRC-32 with zlib across chunk sizes */
static void test_crc32(const uint8_t *data, size_t n)
{
    uint32_t c = 0, z = 0;
    for (size_t pos = 0; pos < n; ) {
        size_t take = (pos % 17) + 1;
        if (take > n - pos) take = n - pos;
        c = asmgz_crc32_update(c, data + pos, take);
        z = (uint32_t)z_crc32(z, data + pos, (uInt)take);
        pos += take;
        CHECK(c == z, "crc32 chunk at %zu: %08x vs %08x", pos, c, z);
    }
    CHECK(asmgz_crc32_update(0, (const uint8_t *)"123456789", 9) == 0xcbf43926u, "crc32 check value");
    CHECK(asmgz_crc32_update(0xdeadbeefu, data, 0) == 0xdeadbeefu, "crc32 empty keeps crc");

    static const size_t lens[] = {
        63, 64, 65, 79, 80, 81, 95, 96, 97, 127, 128, 129,
        255, 256, 257, 1000, 4096
    };
    for (size_t off = 0; off < 16; off++) {
        for (size_t i = 0; i < sizeof lens / sizeof lens[0]; i++) {
            size_t len = lens[i];
            uint32_t seed = 0x12345678u + (uint32_t)off;
            uint32_t a = asmgz_crc32_update(seed, data + off + 16, len);
            uint32_t b = (uint32_t)z_crc32(seed, data + off + 16, (uInt)len);
            CHECK(a == b, "crc32 len %zu off %zu: %08x vs %08x", len, off, a, b);
        }
    }

    static const size_t chunks[] = { 50, 14, 100, 1, 200, 1000 };
    uint32_t ic = 0, iz = 0;
    size_t pos = 0;
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        ic = asmgz_crc32_update(ic, data + pos, chunks[i]);
        iz = (uint32_t)z_crc32(iz, data + pos, (uInt)chunks[i]);
        CHECK(ic == iz, "crc32 threshold chunks at %zu: %08x vs %08x", pos, ic, iz);
        pos += chunks[i];
    }

    static const size_t cached_sizes[] = { 64, 256, 4096 };
    for (size_t i = 0; i < sizeof cached_sizes / sizeof cached_sizes[0]; i++) {
        size_t len = cached_sizes[i];
        for (int rep = 0; rep < 4; rep++) {
            uint32_t seed = 0x12345678u + (uint32_t)rep * 0x01010101u;
            uint32_t a = asmgz_crc32_update(seed, data + 64, len);
            uint32_t b = (uint32_t)z_crc32(seed, data + 64, (uInt)len);
            CHECK(a == b, "crc32 cached size %zu rep %d: %08x vs %08x",
                  len, rep, a, b);
        }
    }
}

/* -----| check API edge cases and dirty state */
static void test_api_misc(const uint8_t *data, size_t n)
{
    CHECK(asmgz_deflate_init(NULL) == ASMGZ_ERR_ARG, "deflate_init NULL");
    CHECK(asmgz_deflate_reset(NULL) == ASMGZ_ERR_ARG, "deflate_reset NULL");
    CHECK(asmgz_inflate_init(NULL) == ASMGZ_ERR_ARG, "inflate_init NULL");
    CHECK(asmgz_inflate_reset(NULL) == ASMGZ_ERR_ARG, "inflate_reset NULL");
    asmgz_deflate_state ds;
    asmgz_inflate_state is;
    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "deflate_init");
    CHECK(asmgz_inflate_init(&is) == ASMGZ_OK, "inflate_init");
    uint8_t out[64];
    const uint8_t *pin = data; size_t ain = n;
    uint8_t *pout = out; size_t aout = sizeof out;
    int st = asmgz_deflate(&ds, &pin, &ain, &pout, &aout, 99);
    CHECK(st == ASMGZ_ERR_STATE, "bad flush value -> ERR_STATE, got %d", st);

    memset(&ds, 0xa5, sizeof ds);
    memset(&is, 0x5a, sizeof is);
    CHECK(asmgz_deflate_reset(&ds) == ASMGZ_OK, "deflate_reset dirty");
    CHECK(asmgz_inflate_reset(&is) == ASMGZ_OK, "inflate_reset dirty");

    static uint8_t zdata[512], zgz[1024], zdec[512];
    memcpy(zdata, data, sizeof zdata);
    memset(&ds, 0, sizeof ds);
    pin = zdata; ain = sizeof zdata; pout = zgz; aout = sizeof zgz;
    st = asmgz_deflate(&ds, &pin, &ain, &pout, &aout, ASMGZ_FINISH);
    size_t zglen = sizeof zgz - aout;
    CHECK(st == ASMGZ_DONE, "zero-init deflate status %d", st);
    CHECK(zlib_gunzip(zgz, zglen, zdec, sizeof zdec, NULL, NULL) == 1 && memcmp(zdec, zdata, sizeof zdata) == 0,
          "zero-init deflate validates with zlib (CRC seed)");
    memset(&is, 0, sizeof is);
    const uint8_t *zpin = zgz; size_t zain = zglen;
    uint8_t *zpout = zdec; size_t zaout = sizeof zdec;
    st = asmgz_inflate(&is, &zpin, &zain, &zpout, &zaout);
    CHECK(st == ASMGZ_DONE && (size_t)(zpout - zdec) == sizeof zdata && memcmp(zdec, zdata, sizeof zdata) == 0,
          "zero-init inflate status %d", st);
    CHECK(ds.level == ASMGZ_LEVEL_DEFAULT, "zero-init deflate selects default level");

    uint8_t fh[sizeof zgz + 8];
    memcpy(fh, zgz, zglen);
    fh[3] = 0x02;
    uint32_t hc = (uint32_t)z_crc32(0, fh, 10) & 0xffffu;
    fh[10] = (uint8_t)hc;
    fh[11] = (uint8_t)(hc >> 8);
    memcpy(fh + 12, zgz + 10, zglen - 10);
    memset(&is, 0, sizeof is);
    const uint8_t *fpin = fh; size_t fain = zglen + 2;
    uint8_t *fpout = zdec; size_t faout = sizeof zdec;
    st = asmgz_inflate(&is, &fpin, &fain, &fpout, &faout);
    CHECK(st == ASMGZ_DONE && (size_t)(fpout - zdec) == sizeof zdata && memcmp(zdec, zdata, sizeof zdata) == 0,
          "zero-init inflate FHCRC header status %d", st);
}

/* -----| check the maximum packed token cache */
static void test_dynamic_literal_cache_bound(void)
{
    enum { K = 41, N = 65535 };
    static uint8_t data[K * K * K], gz[N * 2 + 256], dec[N + 16];
    db_len = 0;
    db_gen(data, K, 3, 1, 1);
    CHECK(db_len == K * K * K, "literal-boundary setup length %d", db_len);
    size_t glen = 0;
    int st = our_deflate(data, N, gz, sizeof gz, &glen, 4096, 4096, 0);
    CHECK(st == ASMGZ_DONE, "literal-boundary deflate status %d", st);
    CHECK(((gz[10] >> 1) & 3u) == 2u,
          "literal-boundary block type %u (want 2)", (gz[10] >> 1) & 3u);
    int zr = zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL);
    CHECK(zr == 1 && memcmp(dec, data, N) == 0,
          "zlib accepts literal-boundary output (%d, %zu bytes)", zr, glen);
    struct inflate_result r = our_inflate(gz, glen, dec, sizeof dec, 7, 3, 0);
    CHECK(r.status == ASMGZ_DONE && r.produced == N && memcmp(dec, data, N) == 0,
          "our inflate accepts literal-boundary output (status %d)", r.status);
    printf("  literal-cache-bound %d -> %zu bytes ok\n", N, glen);
}

/* -----| check the 32 KiB match distance limit */
static void test_deflate_distance_limit(void)
{
    enum { GAP = 33000, TAIL = 200, N = GAP + TAIL };
    static uint8_t data[N], gz[N * 2 + 256], dec[N + 16];
    memset(data, 'A', sizeof data);
    data[0] = 'X'; data[1] = 'Y'; data[2] = 'Z';
    memcpy(data + GAP, data, TAIL);
    size_t glen = 0;
    int st = our_deflate(data, N, gz, sizeof gz, &glen, 4096, 4096, 0);
    CHECK(st == ASMGZ_DONE, "distance-limit deflate status %d", st);
    int zr = zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL);
    CHECK(zr == 1 && memcmp(dec, data, N) == 0,
          "zlib accepts distance-limit output (%d, %zu bytes)", zr, glen);
    struct inflate_result r = our_inflate(gz, glen, dec, sizeof dec, 7, 3, 0);
    CHECK(r.status == ASMGZ_DONE && r.produced == N && memcmp(dec, data, N) == 0,
          "our inflate accepts distance-limit output (status %d)", r.status);
}

/* -----| check stored and dynamic block order */
static void test_mixed_block_transitions(void)
{
    enum { N = 131070 };
    static uint8_t data[N], gz[N + N / 2 + 256], dec[N + 16];
    for (int mode = 0; mode < 2; mode++) {
        for (size_t i = 0; i < N; i++) {
            unsigned r = rng32();
            if (mode == 0) data[i] = (i < 65535) ? (uint8_t)'A' : (uint8_t)r;
            else           data[i] = (i < 65535) ? (uint8_t)r : (uint8_t)'A';
        }
        size_t glen = 0;
        int st = our_deflate(data, N, gz, sizeof gz, &glen, 4096, 4096, 0);
        CHECK(st == ASMGZ_DONE, "mixed-block deflate mode %d status %d", mode, st);
        unsigned got = (gz[10] >> 1) & 3u;
        if (mode == 0) {
            CHECK(got == 2u, "mixed-block mode 0 first block type %u (want dynamic)", got);
        } else {
            CHECK(got == 0u, "mixed-block mode 1 first block type %u (want stored)", got);
        }
        CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1,
              "zlib accepts mixed-block mode %d", mode);
        struct inflate_result r = our_inflate(gz, glen, dec, sizeof dec, 1, 1, 0);
        CHECK(r.status == ASMGZ_DONE, "mixed-block inflate mode %d status %d", mode, r.status);
        CHECK(r.used_in == glen && r.produced == N && memcmp(dec, data, N) == 0,
              "mixed-block inflate mode %d data (used %zu/%zu, out %zu)", mode,
              r.used_in, glen, r.produced);
        printf("  mixed-block mode %d (first type %u) %d -> %zu bytes ok\n",
               mode, got, N, glen);
    }
}

/* -----| hash one 4-byte window with the deflate hash */
static unsigned hash4_at(const uint8_t *p)
{
    uint32_t v;
    memcpy(&v, p, sizeof v);
    return (v * 0x85ebca6bu) >> 20;
}

/* -----| check interior match hashing and block-end matches */
static void test_match_hash_interior(void)
{
    enum { N = 330, K = 40, S = 300, L = 30, EN = 128, FN = 65535 };
    static uint8_t data[FN], gz[FN * 2 + 256], dec[FN + 16];
    static asmgz_deflate_state ds;
    size_t glen = 0;
    int st;
    uint32_t rng = 0x12345678u;

    for (size_t i = 0; i < S; i++) {
        rng ^= rng << 13;
        rng ^= rng >> 17;
        rng ^= rng << 5;
        data[i] = (uint8_t)rng;
    }
    memcpy(data + S, data + K, L);
    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "match-hash init");
    st = deflate_full(&ds, data, N, gz, sizeof gz, &glen);
    CHECK(st == ASMGZ_DONE, "match-hash deflate status %d", st);
    CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 &&
          memcmp(dec, data, N) == 0, "match-hash zlib roundtrip");
    struct inflate_result ir = our_inflate(gz, glen, dec, sizeof dec, 7, 3, 0);
    CHECK(ir.status == ASMGZ_DONE && ir.produced == N &&
          memcmp(dec, data, N) == 0, "match-hash our inflate status %d", ir.status);
    int checked = 0;
    for (size_t p = S + 1; p < S + L && p + 4 <= N; p++) {
        unsigned h = hash4_at(data + p);
        CHECK(ds.head[h] == (uint16_t)p, "interior hash p=%zu head=%u",
              p, (unsigned)ds.head[h]);
        checked++;
    }
    CHECK(checked == 26, "interior positions checked %d", checked);

    for (int len = 3; len <= 5; len++) {
        rng = 0x9e3779b9u + (uint32_t)len;
        for (int i = 0; i < EN; i++) {
            rng ^= rng << 13;
            rng ^= rng >> 17;
            rng ^= rng << 5;
            data[i] = (uint8_t)rng;
        }
        memcpy(data + EN - len, data + 20, (size_t)len);
        CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "block-end init len %d", len);
        st = deflate_full(&ds, data, EN, gz, sizeof gz, &glen);
        CHECK(st == ASMGZ_DONE, "block-end len %d deflate status %d", len, st);
        CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 &&
              memcmp(dec, data, EN) == 0, "block-end len %d zlib roundtrip", len);
        ir = our_inflate(gz, glen, dec, sizeof dec, 7, 3, 0);
        CHECK(ir.status == ASMGZ_DONE && ir.produced == EN &&
              memcmp(dec, data, EN) == 0, "block-end len %d our inflate status %d",
              len, ir.status);
    }

    for (int len = 32; len <= 33; len++) {
        enum { LS = 280, LK = 40 };
        size_t ln = (size_t)LS + (size_t)len;
        rng = 0x6a09e667u + (uint32_t)len;
        for (int i = 0; i < LS; i++) {
            rng ^= rng << 13;
            rng ^= rng >> 17;
            rng ^= rng << 5;
            data[i] = (uint8_t)rng;
        }
        memcpy(data + LS, data + LK, (size_t)len);
        CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "short-limit init len %d", len);
        st = deflate_full(&ds, data, ln, gz, sizeof gz, &glen);
        CHECK(st == ASMGZ_DONE, "short-limit len %d deflate status %d", len, st);
        CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 &&
              memcmp(dec, data, ln) == 0, "short-limit len %d zlib roundtrip", len);
        for (size_t p = LS + 1; p < ln && p + 4 <= ln; p++) {
            unsigned h = hash4_at(data + p);
            int stored = ds.head[h] == (uint16_t)p;
            CHECK(stored == (len <= 32), "short-limit len %d p=%zu stored=%d",
                  len, p, stored);
        }
    }

    uint8_t pat[64];
    rng = 0x243f6a88u;
    for (int i = 0; i < 64; i++) {
        rng ^= rng << 13;
        rng ^= rng >> 17;
        rng ^= rng << 5;
        pat[i] = (uint8_t)rng;
    }
    for (int i = 0; i < FN; i++) data[i] = pat[i & 63];
    memcpy(data + FN - 5, data + 17, 5);
    CHECK(asmgz_deflate_init(&ds) == ASMGZ_OK, "full-block init");
    st = deflate_full(&ds, data, FN, gz, sizeof gz, &glen);
    CHECK(st == ASMGZ_DONE, "full-block deflate status %d", st);
    CHECK(zlib_gunzip(gz, glen, dec, sizeof dec, NULL, NULL) == 1 &&
          memcmp(dec, data, FN) == 0, "full-block zlib roundtrip");
    ir = our_inflate(gz, glen, dec, sizeof dec, 4096, 4096, 0);
    CHECK(ir.status == ASMGZ_DONE && ir.produced == FN &&
          memcmp(dec, data, FN) == 0, "full-block our inflate status %d", ir.status);
    printf("  match-hash 26 interior positions, block-end 3..5, full 65535 block ok\n");
}

#include "test_formats.inc"

/* -----| run the differential test suite */
int main(void)
{
    load_zlib();
    printf("asmgz differential tests against zlib %s\n", zlibVersion_fn());

    const size_t MAXN = 100000;
    uint8_t *data = malloc(MAXN + 64);
    uint8_t *dec = malloc(MAXN + 256);
    size_t big_cap = MAXN * 2 + 4096;
    uint8_t *gz = malloc(big_cap * 2 + 64);
    uint8_t *payload = malloc(MAXN * 2 + 64);
    if (!data || !dec || !gz || !payload) return 2;

    struct { const char *name; size_t n; int mode; } sets[] = {
        { "empty", 0, 0 },
        { "one-byte", 1, 0 },
        { "short-text", 29, 1 },
        { "zeros-1", 1, 2 },
        { "zeros-1000", 1000, 2 },
        { "repeat-a-100k", 100000, 1 },
        { "cyclic-5k", 5000, 2 },
        { "random-1k", 1024, 0 },
        { "random-40k", 40000, 0 },
        { "random-70k", 70000, 0 },
        { "mixed-40k", 40000, 3 },
        { "semi-50k", 50000, 4 },
        { "boundary-32768", 32768, 3 },
        { "boundary-32769", 32769, 3 },
        { "boundary-65535", 65535, 3 },
        { "boundary-65536", 65536, 3 },
    };
    for (size_t i = 0; i < sizeof sets / sizeof sets[0]; i++) {
        fill_pattern(data, sets[i].n, sets[i].mode);
        test_roundtrip_data(sets[i].name, data, sets[i].n, big_cap, gz, dec);
        printf("  %-16s n=%-6zu ok\n", sets[i].name, sets[i].n);
    }

    size_t hn = 5000;
    fill_pattern(data, hn, 1);
    test_headers_and_errors(data, hn, payload, MAXN * 2, gz, big_cap, dec);

    test_dynamic_literal_only();

    fill_pattern(data, 5000, 0);
    test_crc32(data, 5000);
    test_api_misc(data, hn);

    test_compression_levels();
    fill_pattern(data, 5000, 3);
    test_formats(data, 5000, gz, big_cap, dec, payload);
    test_finish_modes();
    test_max_distance_and_stored_then_fixed();
    test_invalid_distance_before_output();
    test_deflate_distance_limit();
    test_mixed_block_transitions();
    test_dynamic_encoder(data, MAXN, gz, big_cap, dec, MAXN + 256);
    test_dynamic_literal_cache_bound();
    test_match_hash_interior();

    fill_pattern(data, 70000, 0);
    {
        size_t rlen = 0;
        int rst = our_deflate(data, 70000, gz, big_cap, &rlen, 4096, 4096, 0);
        size_t blocks = (70000 + 65534) / 65535;
        size_t bound = 70000 + 10 + 8 + blocks * 5;
        CHECK(rst == ASMGZ_DONE, "incompressible deflate status %d", rst);
        CHECK(rlen <= bound, "incompressible expansion %zu > bound %zu", rlen, bound);
        CHECK((gz[10] & 0x06) == 0, "incompressible first block is stored (byte 0x%02x)", gz[10]);
        printf("random incompressible 70000 -> %zu bytes (bound %zu)\n", rlen, bound);
    }

    fill_pattern(data, 100000, 1);
    size_t glen = 0;
    int st = our_deflate(data, 100000, gz, big_cap, &glen, 4096, 4096, 0);
    CHECK(st == ASMGZ_DONE, "size test deflate");
    CHECK(glen < 2000, "repeated text compressed to %zu bytes", glen);
    printf("repeated text 100000 -> %zu bytes\n", glen);

    printf("%d checks, %d failures\n", checks, failures);
    free(payload); free(gz); free(dec); free(data);
#ifdef _WIN32
    FreeLibrary((HMODULE)zlib_handle);
#else
    dlclose(zlib_handle);
#endif
    return failures ? 1 : 0;
}
