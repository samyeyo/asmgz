/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#ifndef _WIN32
#define _GNU_SOURCE
#include <dlfcn.h>
#include <sys/mman.h>
#include <unistd.h>
#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS MAP_ANON
#endif
#else
#include <windows.h>
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "asmgz.h"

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

/* -----| bit writer for crafted DEFLATE fixtures */
struct test_bw {
    uint8_t *buf;
    size_t bitpos;
};

static void test_bw_bits(struct test_bw *w, uint32_t v, int n)
{
    for (int i = 0; i < n; i++) {
        if ((v >> i) & 1u) w->buf[w->bitpos >> 3] |= (uint8_t)(1u << (w->bitpos & 7));
        w->bitpos++;
    }
}

static void test_bw_code(struct test_bw *w, uint32_t v, int n)
{
    for (int i = n - 1; i >= 0; i--) test_bw_bits(w, (v >> i) & 1u, 1);
}

static void test_fixed_symbol(struct test_bw *w, unsigned sym)
{
    if (sym <= 143) test_bw_code(w, 0x30u + sym, 8);
    else if (sym <= 255) test_bw_code(w, 0x190u + sym - 144u, 9);
    else if (sym <= 279) test_bw_code(w, sym - 256u, 7);
    else test_bw_code(w, 0xc0u + sym - 280u, 8);
}

static void test_fixed_header(struct test_bw *w, int final)
{
    test_bw_bits(w, final ? 1u : 0u, 1);
    test_bw_bits(w, 1, 2);
}

static const uint16_t test_len_base[29] = {
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
    35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
};
static const uint8_t test_len_ebits[29] = {
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
    3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
};
static const uint16_t test_dist_base[30] = {
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
    257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193,
    12289, 16385, 24577
};
static const uint8_t test_dist_ebits[30] = {
    0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
    7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
};

static void test_fixed_match(struct test_bw *w, unsigned len, unsigned dist)
{
    int li = -1;
    for (int i = 0; i < 29; i++) {
        unsigned max = test_len_base[i] + (((1u << test_len_ebits[i]) - 1u));
        if (len >= test_len_base[i] && len <= max) { li = i; break; }
    }
    CHECK(li >= 0, "test match length %u", len);
    if (li < 0) return;
    test_fixed_symbol(w, 257u + (unsigned)li);
    if (test_len_ebits[li]) test_bw_bits(w, len - test_len_base[li], test_len_ebits[li]);
    int di = -1;
    for (int i = 0; i < 30; i++) {
        unsigned max = test_dist_base[i] + (((1u << test_dist_ebits[i]) - 1u));
        if (dist >= test_dist_base[i] && dist <= max) { di = i; break; }
    }
    CHECK(di >= 0, "test match distance %u", dist);
    if (di < 0) return;
    test_bw_code(w, (uint32_t)di, 5);
    if (test_dist_ebits[di]) test_bw_bits(w, dist - test_dist_base[di], test_dist_ebits[di]);
}

static void test_bw_stored(struct test_bw *w, int final, const uint8_t *data, size_t len)
{
    test_bw_bits(w, final ? 1u : 0u, 1);
    test_bw_bits(w, 0, 2);
    w->bitpos = (w->bitpos + 7) & ~(size_t)7;
    size_t p = w->bitpos >> 3;
    uint16_t nlen = (uint16_t)~(uint16_t)len;
    w->buf[p++] = (uint8_t)len;
    w->buf[p++] = (uint8_t)(len >> 8);
    w->buf[p++] = (uint8_t)nlen;
    w->buf[p++] = (uint8_t)(nlen >> 8);
    memcpy(w->buf + p, data, len);
    w->bitpos = (p + len) * 8;
}

static void test_emit_match(uint8_t *out, size_t *n, unsigned len, unsigned dist)
{
    for (unsigned i = 0; i < len; i++) {
        out[*n] = out[*n - dist];
        (*n)++;
    }
}

static void test_build_canonical(const uint8_t *lens, int n, uint16_t *codes)
{
    uint16_t count[16] = { 0 }, next[16] = { 0 };
    unsigned code = 0;
    for (int i = 0; i < n; i++) if (lens[i]) count[lens[i]]++;
    for (int bits = 1; bits < 16; bits++) {
        code = (code + count[bits - 1]) << 1;
        next[bits] = (uint16_t)code;
    }
    for (int i = 0; i < n; i++) {
        codes[i] = lens[i] ? next[lens[i]]++ : 0;
    }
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

/* -----| allocate an input chunk directly after a guard page */
struct guarded_chunk {
    uint8_t *base;
    uint8_t *data;
    size_t map_len;
};

static size_t test_page_size(void)
{
#ifdef _WIN32
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    return si.dwPageSize;
#else
    long p = sysconf(_SC_PAGESIZE);
    return p > 0 ? (size_t)p : 4096;
#endif
}

static int guarded_chunk_alloc(struct guarded_chunk *g, size_t cap)
{
    size_t ps = test_page_size();
    if (cap > ps) return 0;
#ifdef _WIN32
    void *base = VirtualAlloc(NULL, ps * 2, MEM_RESERVE, PAGE_NOACCESS);
    if (!base) return 0;
    void *data = VirtualAlloc((uint8_t *)base + ps, ps, MEM_COMMIT, PAGE_READWRITE);
    if (!data) { VirtualFree(base, 0, MEM_RELEASE); return 0; }
    g->base = (uint8_t *)base;
    g->data = (uint8_t *)data;
    g->map_len = ps * 2;
#else
    uint8_t *base = mmap(NULL, ps * 2, PROT_READ | PROT_WRITE,
                         MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (base == MAP_FAILED) return 0;
    if (mprotect(base, ps, PROT_NONE) != 0) { munmap(base, ps * 2); return 0; }
    g->base = base;
    g->data = base + ps;
    g->map_len = ps * 2;
#endif
    return 1;
}

static void guarded_chunk_free(struct guarded_chunk *g)
{
    if (!g->base) return;
#ifdef _WIN32
    VirtualFree(g->base, 0, MEM_RELEASE);
#else
    munmap(g->base, g->map_len);
#endif
    g->base = NULL;
    g->data = NULL;
    g->map_len = 0;
}

static uint32_t test_adler32(const uint8_t *p, size_t n)
{
    uint32_t a = 1, b = 0;
    for (size_t i = 0; i < n; i++) {
        a = (a + p[i]) % 65521u;
        b = (b + a) % 65521u;
    }
    return (b << 16) | a;
}

static uint32_t test_next_rand(uint32_t *s)
{
    uint32_t x = *s;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    return *s = x;
}

/* -----| split input and output at random with guarded input chunks */
static void test_guarded_random_chunks(void)
{
    enum { PAYLOAD_N = 200, OUT_N = PAYLOAD_N + 2, STREAM_CAP = 1024 };
    static uint8_t payload[PAYLOAD_N], expected[OUT_N];
    static uint8_t raw_stream[STREAM_CAP], raw_with_tail[STREAM_CAP];
    static uint8_t gz[STREAM_CAP], zl[STREAM_CAP], dec[OUT_N + 32];
    static const uint8_t dyn_final[] = {
        0x05,0xc0,0x01,0x05,0x00,0x00,0x00,0x00,0xa0,0x6d,0xfd,0x3f,0x15,0x01
    };
    static const int formats[] = { ASMGZ_FORMAT_GZIP, ASMGZ_FORMAT_ZLIB, ASMGZ_FORMAT_RAW };
    static const char *const names[] = { "gzip", "zlib", "raw" };
    static asmgz_inflate_state st;
    const uint8_t *inputs[3];
    size_t input_lens[3];
    uint32_t rnd = 0x8f3a21c7u;

    for (size_t i = 0; i < PAYLOAD_N; i++) payload[i] = (uint8_t)(0x20u + (i % 47u));
    memcpy(expected, payload, PAYLOAD_N);
    expected[PAYLOAD_N] = 'P';
    expected[PAYLOAD_N + 1] = 'A';

    memset(raw_stream, 0, sizeof raw_stream);
    struct test_bw bw = { raw_stream, 0 };
    test_bw_stored(&bw, 0, payload, PAYLOAD_N);
    test_fixed_header(&bw, 0);
    test_fixed_symbol(&bw, 'P');
    test_fixed_symbol(&bw, 256);
    for (size_t bi = 0; bi < 105; bi++)
        test_bw_bits(&bw, (dyn_final[bi >> 3] >> (bi & 7)) & 1u, 1);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    memcpy(raw_with_tail, raw_stream, rawlen);
    static const uint8_t tail[8] = { 0xa5,0x5a,0xde,0xad,0xbe,0xef,0x11,0x22 };
    memcpy(raw_with_tail + rawlen, tail, sizeof tail);

    size_t gzlen = make_gzip_custom(raw_stream, rawlen, expected, OUT_N, 0, 0, gz, sizeof gz);
    CHECK(gzlen > 0, "guarded fixture gzip build");
    zl[0] = 0x78; zl[1] = 0x01;
    memcpy(zl + 2, raw_stream, rawlen);
    uint32_t ad = test_adler32(expected, OUT_N);
    zl[2 + rawlen] = (uint8_t)(ad >> 24);
    zl[3 + rawlen] = (uint8_t)(ad >> 16);
    zl[4 + rawlen] = (uint8_t)(ad >> 8);
    zl[5 + rawlen] = (uint8_t)ad;
    size_t zllen = 6 + rawlen;

    inputs[0] = gz; input_lens[0] = gzlen;
    inputs[1] = zl; input_lens[1] = zllen;
    inputs[2] = raw_with_tail; input_lens[2] = rawlen + sizeof tail;

    for (int fi = 0; fi < 3; fi++) {
        size_t used_in = 0, used_out = 0;
        int zr = zlib_format_decompress(inputs[fi], input_lens[fi], formats[fi],
                                        dec, sizeof dec, &used_in, &used_out);
        CHECK(zr == 1 && used_out == OUT_N && memcmp(dec, expected, OUT_N) == 0,
              "zlib accepts guarded fixture %s (%d, %zu/%zu)", names[fi], zr, used_in, used_out);
    }

    for (int fi = 0; fi < 3; fi++) {
        for (int round = 0; round < 128; round++) {
            CHECK(asmgz_inflate_init_format(&st, formats[fi]) == ASMGZ_OK,
                  "guarded %s init", names[fi]);
            const uint8_t *src = inputs[fi];
            size_t src_len = input_lens[fi];
            struct guarded_chunk chunk = { 0 };
            const uint8_t *pin = NULL;
            size_t ain = 0, ipos = 0, produced = 0;
            int status = 0;
            int ok = 1;
            for (unsigned guard = 0; guard < 100000 && ok; guard++) {
                if (!chunk.data) {
                    if (ipos == src_len) {
                        pin = NULL; ain = 0;
                    } else {
                        size_t rem = src_len - ipos;
                        size_t maxc = rem < 24 ? rem : 24;
                        size_t c = 1 + (test_next_rand(&rnd) % maxc);
                        if (!guarded_chunk_alloc(&chunk, c)) {
                            CHECK(0, "guarded %s alloc", names[fi]);
                            ok = 0;
                            break;
                        }
                        memcpy(chunk.data, src + ipos, c);
                        ipos += c;
                        pin = chunk.data;
                        ain = c;
                    }
                }
                if (produced >= sizeof dec) {
                    CHECK(0, "guarded %s output overflow", names[fi]);
                    ok = 0;
                    break;
                }
                size_t room = sizeof dec - produced;
                size_t omax = room < 24 ? room : 24;
                size_t oc = 1 + (test_next_rand(&rnd) % omax);
                uint8_t *pout = dec + produced;
                size_t aout = oc;
                status = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
                produced = (size_t)(pout - dec);
                if (status == ASMGZ_DONE) break;
                if (status < 0) break;
                if (status != ASMGZ_NEED_INPUT && status != ASMGZ_NEED_OUTPUT) break;
                if (status == ASMGZ_NEED_INPUT) {
                    if (ain != 0) {
                        CHECK(0, "guarded %s NEED_INPUT kept %zu bytes", names[fi], ain);
                        ok = 0;
                        break;
                    }
                    guarded_chunk_free(&chunk);
                    pin = NULL;
                } else if (ain == 0) {
                    guarded_chunk_free(&chunk);
                    pin = NULL;
                }
                if (status == ASMGZ_NEED_INPUT && !chunk.data && ipos == src_len) {
                    status = ASMGZ_NEED_INPUT;
                    break;
                }
            }
            guarded_chunk_free(&chunk);
            CHECK(ok && status == ASMGZ_DONE && produced == OUT_N &&
                  memcmp(dec, expected, OUT_N) == 0,
                  "guarded random chunks %s round %d status %d produced %zu",
                  names[fi], round, status, produced);
            if (!ok || status != ASMGZ_DONE) break;
        }
    }
    printf("  guarded random input/output chunks gzip/zlib/raw ok\n");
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

/* -----| drive the inflate fast loop through fallback exits and window wrap */
static void test_fast_fallback_paths(void)
{
    enum { MATCHES = 126, TOTAL = 3 + 100 + 258 + MATCHES * 258 + 3 };
    static uint8_t raw[4096], gz[4096];
    static uint8_t expected[TOTAL + 16], dec[TOTAL + 32];
    static asmgz_inflate_state st;
    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    size_t elen = 0;
    test_fixed_header(&bw, 1);
    test_fixed_symbol(&bw, 65);
    expected[elen++] = 65;
    test_fixed_symbol(&bw, 200);
    expected[elen++] = 200;
    test_fixed_symbol(&bw, 90);
    expected[elen++] = 90;
    test_fixed_match(&bw, 100, 1);
    test_emit_match(expected, &elen, 100, 1);
    test_fixed_match(&bw, 258, 100);
    test_emit_match(expected, &elen, 258, 100);
    for (int i = 0; i < MATCHES; i++) {
        test_fixed_match(&bw, 258, 1);
        test_emit_match(expected, &elen, 258, 1);
    }
    test_fixed_match(&bw, 3, 32768);
    test_emit_match(expected, &elen, 3, 32768);
    test_fixed_symbol(&bw, 256);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    CHECK(elen == TOTAL, "fallback fixture length %zu", elen);
    size_t gzlen = make_gzip_custom(raw, rawlen, expected, TOTAL, 0, 0, gz, sizeof gz);
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, expected, TOTAL) == 0,
          "zlib accepts fallback fixture");

    static const size_t chunks[][2] = {
        { 1, 1 }, { 1, 7 }, { 2, 5 }, { 3, 3 }, { 4, 1 }, { 7, 3 },
        { 13, 17 }, { sizeof gz, 2 }, { 4096, 4096 }, { sizeof gz, TOTAL + 16 }
    };
    /* Output chunk 2 fills on the slow literal after 'A', so the next fast
       literal exits at .Lfast_need_out; smaller chunks hit .Lm_fb_copy_match. */
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(gz, gzlen, dec, TOTAL + 16,
                                                      chunks[i][0], chunks[i][1], 0, ASMGZ_FORMAT_GZIP);
        CHECK(r.status == ASMGZ_DONE && r.used_in == gzlen && r.produced == TOTAL &&
              memcmp(dec, expected, TOTAL) == 0,
              "fast fallback gzip chunks %zu/%zu status %d produced %zu",
              chunks[i][0], chunks[i][1], r.status, r.produced);
    }
    static const size_t raw_chunks[][2] = {
        { 1, 1 }, { 1, 7 }, { 3, 3 }, { sizeof raw, 2 }, { sizeof raw, TOTAL + 16 }
    };
    for (size_t i = 0; i < sizeof raw_chunks / sizeof raw_chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(raw, rawlen, dec, TOTAL + 16,
                                                      raw_chunks[i][0], raw_chunks[i][1], 0, ASMGZ_FORMAT_RAW);
        CHECK(r.status == ASMGZ_DONE && r.used_in == rawlen && r.produced == TOTAL &&
              memcmp(dec, expected, TOTAL) == 0,
              "fast fallback raw chunks %zu/%zu status %d produced %zu",
              raw_chunks[i][0], raw_chunks[i][1], r.status, r.produced);
    }

    for (size_t cut = 0; cut < gzlen; cut++) {
        CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_GZIP) == ASMGZ_OK, "fallback cut init");
        const uint8_t *pin = gz;
        size_t ain = cut;
        uint8_t *pout = dec;
        size_t aout = sizeof dec;
        int s1 = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
        size_t used1 = (size_t)(pin - gz);
        CHECK(s1 == ASMGZ_NEED_INPUT, "fallback cut %zu first status %d", cut, s1);
        CHECK((size_t)(pout - dec) <= TOTAL, "fallback cut %zu output bounded", cut);
        if (s1 == ASMGZ_NEED_INPUT) {
            const uint8_t *pin2 = gz + used1;
            size_t ain2 = gzlen - used1;
            int s2 = asmgz_inflate(&st, &pin2, &ain2, &pout, &aout);
            CHECK(s2 == ASMGZ_DONE && pin2 == gz + gzlen && (size_t)(pout - dec) == TOTAL &&
                  memcmp(dec, expected, TOTAL) == 0,
                  "fallback cut %zu resume status %d produced %zu", cut, s2, (size_t)(pout - dec));
        }
    }
    printf("  fast-loop fallback exits (need-in/out, slow, match, error) ok\n");
}

/* -----| hit the distance table miss fallback with a dynamic 9-bit code */
static void test_fast_dynamic_dist_fallback(void)
{
    static uint8_t raw[512], gz[1024], expected[32], dec[32];
    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    test_bw_bits(&bw, 1, 1);
    test_bw_bits(&bw, 2, 2);
    test_bw_bits(&bw, 1, 5);
    test_bw_bits(&bw, 9, 5);
    test_bw_bits(&bw, 14, 4);
    static const uint8_t order[19] = {
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
    };
    uint8_t cl_len[19] = { 0 };
    cl_len[18] = 3; cl_len[1] = 3; cl_len[2] = 3; cl_len[3] = 3;
    cl_len[0] = 4; cl_len[4] = 4; cl_len[5] = 4; cl_len[6] = 4;
    cl_len[7] = 4; cl_len[8] = 4; cl_len[9] = 4; cl_len[17] = 4;
    for (int i = 0; i < 18; i++) test_bw_bits(&bw, cl_len[order[i]], 3);
    uint16_t cl_code[19];
    test_build_canonical(cl_len, 19, cl_code);
#define TEST_CL(sym) test_bw_code(&bw, cl_code[sym], cl_len[sym])
    TEST_CL(18); test_bw_bits(&bw, 65 - 11, 7);
    TEST_CL(1);
    TEST_CL(18); test_bw_bits(&bw, 138 - 11, 7);
    TEST_CL(18); test_bw_bits(&bw, 52 - 11, 7);
    TEST_CL(2); TEST_CL(2);
    for (int i = 1; i <= 9; i++) TEST_CL(i);
    TEST_CL(9);
#undef TEST_CL
    uint8_t lit_len[258] = { 0 };
    lit_len[65] = 1; lit_len[256] = 2; lit_len[257] = 2;
    uint8_t dist_len[10] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 9 };
    uint16_t lit_code[258], dist_code[10];
    test_build_canonical(lit_len, 258, lit_code);
    test_build_canonical(dist_len, 10, dist_code);
    for (int i = 0; i < 20; i++) test_bw_code(&bw, lit_code[65], lit_len[65]);
    test_bw_code(&bw, lit_code[257], lit_len[257]);
    test_bw_code(&bw, dist_code[8], dist_len[8]);
    test_bw_bits(&bw, 0, 3);
    test_bw_code(&bw, lit_code[256], lit_len[256]);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    memset(expected, 'A', 23);
    size_t gzlen = make_gzip_custom(raw, rawlen, expected, 23, 0, 0, gz, sizeof gz);
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, expected, 23) == 0,
          "zlib accepts dynamic dist-miss fixture");
    static const size_t chunks[][2] = {
        { 1, 1 }, { 1, 7 }, { 3, 5 }, { sizeof gz, sizeof dec }
    };
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(gz, gzlen, dec, sizeof dec,
                                                      chunks[i][0], chunks[i][1], 0, ASMGZ_FORMAT_GZIP);
        CHECK(r.status == ASMGZ_DONE && r.used_in == gzlen && r.produced == 23 &&
              memcmp(dec, expected, 23) == 0,
              "dynamic dist fallback chunks %zu/%zu status %d",
              chunks[i][0], chunks[i][1], r.status);
    }
}

/* -----| error fallbacks from the fast match validation paths */
static void test_fast_error_fallbacks(void)
{
    static uint8_t raw[64], out[16];
    static asmgz_inflate_state st;

    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    test_fixed_header(&bw, 1);
    test_fixed_symbol(&bw, 65);
    test_fixed_match(&bw, 3, 2);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_RAW) == ASMGZ_OK, "fast error init");
    const uint8_t *pin = raw; size_t ain = rawlen;
    uint8_t *pout = out; size_t aout = sizeof out;
    int s = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s == ASMGZ_ERR_FORMAT, "fast invalid distance status %d", s);
    CHECK((size_t)(pout - out) == 1 && out[0] == 65, "fast invalid distance flushed literal only");

    memset(raw, 0, sizeof raw);
    bw.buf = raw; bw.bitpos = 0;
    test_fixed_header(&bw, 1);
    test_fixed_symbol(&bw, 65);
    test_fixed_symbol(&bw, 257);
    test_bw_code(&bw, 30, 5);
    rawlen = (bw.bitpos + 7) >> 3;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_RAW) == ASMGZ_OK, "fast dist symbol init");
    pin = raw; ain = rawlen; pout = out; aout = sizeof out;
    s = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s == ASMGZ_ERR_FORMAT && (size_t)(pout - out) == 1 && out[0] == 65,
          "fast invalid distance symbol status %d produced %zu", s, (size_t)(pout - out));

    memset(raw, 0, sizeof raw);
    bw.buf = raw; bw.bitpos = 0;
    test_fixed_header(&bw, 1);
    test_fixed_symbol(&bw, 286);
    rawlen = (bw.bitpos + 7) >> 3;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_RAW) == ASMGZ_OK, "fast length symbol init");
    pin = raw; ain = rawlen; pout = out; aout = sizeof out;
    s = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s == ASMGZ_ERR_FORMAT && pout == out,
          "fast invalid length symbol status %d produced %zu", s, (size_t)(pout - out));
}

/* -----| window prefix copy with wrapped history index and output continuation */
static void test_fast_window_prefix_wrap(void)
{
    enum { SEED = 32868, TOTAL = SEED + 100 + 258 + 258 };
    static uint8_t seed[SEED], expected[TOTAL + 16], raw[40000], gz[40000], dec[TOTAL + 32];
    for (size_t i = 0; i < SEED; i++) seed[i] = (uint8_t)(i % 50);
    for (size_t i = 0; i < TOTAL; i++) expected[i] = (uint8_t)(i % 50);
    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    test_bw_stored(&bw, 0, seed, SEED);
    size_t split_payload = bw.bitpos >> 3;
    test_fixed_header(&bw, 1);
    test_fixed_match(&bw, 100, 150);
    test_fixed_match(&bw, 258, 200);
    test_fixed_match(&bw, 258, 200);
    test_fixed_symbol(&bw, 256);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    size_t gzlen = make_gzip_custom(raw, rawlen, expected, TOTAL, 0, 0, gz, sizeof gz);
    size_t split = 10 + split_payload;
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, expected, TOTAL) == 0,
          "zlib accepts window prefix fixture");

    static const size_t chunks[][2] = {
        { 7, 3 }, { 4096, 4096 }, { sizeof gz, TOTAL + 16 }
    };
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(gz, gzlen, dec, TOTAL + 16,
                                                      chunks[i][0], chunks[i][1], 0, ASMGZ_FORMAT_GZIP);
        CHECK(r.status == ASMGZ_DONE && r.used_in == gzlen && r.produced == TOTAL &&
              memcmp(dec, expected, TOTAL) == 0,
              "window prefix chunks %zu/%zu status %d produced %zu",
              chunks[i][0], chunks[i][1], r.status, r.produced);
    }

    static asmgz_inflate_state st;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_GZIP) == ASMGZ_OK, "window prefix init");
    const uint8_t *pin = gz; size_t ain = split;
    uint8_t *pout = dec; size_t aout = sizeof dec;
    int s1 = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s1 == ASMGZ_NEED_INPUT && pin == gz + split && (size_t)(pout - dec) == SEED &&
          memcmp(dec, expected, SEED) == 0,
          "window prefix seed status %d produced %zu", s1, (size_t)(pout - dec));
    CHECK(st.window_filled == 32768 && st.wpos == 100,
          "window prefix seed state filled %u wpos %u", st.window_filled, st.wpos);
    const uint8_t *pin2 = gz + split; size_t ain2 = gzlen - split;
    int s2 = asmgz_inflate(&st, &pin2, &ain2, &pout, &aout);
    CHECK(s2 == ASMGZ_DONE && pin2 == gz + gzlen && (size_t)(pout - dec) == TOTAL &&
          memcmp(dec, expected, TOTAL) == 0,
          "window prefix resume status %d produced %zu", s2, (size_t)(pout - dec));
    CHECK(st.window_filled == 32768 && st.wpos == 716,
          "window prefix final state filled %u wpos %u", st.window_filled, st.wpos);
    printf("  fast window prefix wrap and old-window fallback ok\n");
}

/* -----| partial window sync across the ring boundary, then wrapped history */
static void test_fast_window_partial_wrap(void)
{
    enum { SEED = 32700, LIT = 200, TOTAL = SEED + LIT + 258 + 258 };
    static uint8_t seed[SEED], expected[TOTAL + 16], raw[40000], gz[40000], dec[TOTAL + 32];
    for (size_t i = 0; i < SEED; i++) seed[i] = (uint8_t)((i * 13u + (i >> 5)) & 0xff);
    size_t elen = 0;
    memcpy(expected, seed, SEED); elen = SEED;
    for (int i = 0; i < LIT; i++) {
        uint8_t b = i < 6 ? (uint8_t)(200 + i) : (uint8_t)(0x20 + (i % 64));
        expected[elen++] = b;
    }
    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    test_bw_stored(&bw, 0, seed, SEED);
    size_t split1_payload = bw.bitpos >> 3;
    test_fixed_header(&bw, 0);
    for (int i = 0; i < LIT; i++) {
        unsigned sym = i < 6 ? (unsigned)(200 + i) : (unsigned)(0x20 + (i % 64));
        test_fixed_symbol(&bw, sym);
    }
    test_fixed_symbol(&bw, 256);
    size_t split2_payload = (bw.bitpos + 7) >> 3;
    CHECK((bw.bitpos & 7) == 0, "partial window block 2 byte aligned (bit %zu)", bw.bitpos);
    test_fixed_header(&bw, 1);
    test_fixed_match(&bw, 258, 300);
    test_emit_match(expected, &elen, 258, 300);
    test_fixed_match(&bw, 258, 32768);
    test_emit_match(expected, &elen, 258, 32768);
    test_fixed_symbol(&bw, 256);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    CHECK(elen == TOTAL, "partial window fixture length %zu", elen);
    size_t gzlen = make_gzip_custom(raw, rawlen, expected, TOTAL, 0, 0, gz, sizeof gz);
    size_t split1 = 10 + split1_payload, split2 = 10 + split2_payload;
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, expected, TOTAL) == 0,
          "zlib accepts partial window fixture");

    static const size_t chunks[][2] = {
        { 7, 3 }, { 4096, 4096 }, { sizeof gz, TOTAL + 16 }
    };
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(gz, gzlen, dec, TOTAL + 16,
                                                      chunks[i][0], chunks[i][1], 0, ASMGZ_FORMAT_GZIP);
        CHECK(r.status == ASMGZ_DONE && r.used_in == gzlen && r.produced == TOTAL &&
              memcmp(dec, expected, TOTAL) == 0,
              "window partial chunks %zu/%zu status %d produced %zu",
              chunks[i][0], chunks[i][1], r.status, r.produced);
    }

    static asmgz_inflate_state st;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_GZIP) == ASMGZ_OK, "window partial init");
    const uint8_t *pin = gz; size_t ain = split1;
    uint8_t *pout = dec; size_t aout = sizeof dec;
    int s1 = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s1 == ASMGZ_NEED_INPUT && pin == gz + split1 && (size_t)(pout - dec) == SEED &&
          memcmp(dec, expected, SEED) == 0,
          "window partial seed status %d produced %zu", s1, (size_t)(pout - dec));
    CHECK(st.window_filled == SEED && st.wpos == SEED,
          "window partial seed state filled %u wpos %u", st.window_filled, st.wpos);
    const uint8_t *pin2 = gz + split1; size_t ain2 = split2 - split1;
    int s2 = asmgz_inflate(&st, &pin2, &ain2, &pout, &aout);
    CHECK(s2 == ASMGZ_NEED_INPUT && (size_t)(pout - dec) == SEED + LIT &&
          memcmp(dec, expected, SEED + LIT) == 0,
          "window partial sync status %d produced %zu", s2, (size_t)(pout - dec));
    CHECK(st.window_filled == 32768 && st.wpos == 132,
          "window partial wrap state filled %u wpos %u", st.window_filled, st.wpos);
    size_t used2 = (size_t)(pin2 - gz);
    const uint8_t *pin3 = gz + used2; size_t ain3 = gzlen - used2;
    int s3 = asmgz_inflate(&st, &pin3, &ain3, &pout, &aout);
    CHECK(s3 == ASMGZ_DONE && pin3 == gz + gzlen && (size_t)(pout - dec) == TOTAL &&
          memcmp(dec, expected, TOTAL) == 0,
          "window partial resume status %d produced %zu", s3, (size_t)(pout - dec));
    CHECK(st.window_filled == 32768 && st.wpos == 648,
          "window partial final state filled %u wpos %u", st.window_filled, st.wpos);
    printf("  fast window partial ring wrap and sync ok\n");
}

/* -----| full-window sync after more than 32 KiB in one fast run, then max dist */
static void test_fast_window_full_sync(void)
{
    enum { MATCHES = 129, BLOCK1 = 1 + MATCHES * 258, TOTAL = BLOCK1 + 258 };
    static uint8_t expected[TOTAL + 16], raw[4096], gz[4096], dec[TOTAL + 32];
    memset(expected, 'A', TOTAL);
    memset(raw, 0, sizeof raw);
    struct test_bw bw = { raw, 0 };
    test_fixed_header(&bw, 0);
    test_fixed_symbol(&bw, 65);
    for (int i = 0; i < MATCHES; i++) test_fixed_match(&bw, 258, 1);
    test_fixed_symbol(&bw, 256);
    test_fixed_header(&bw, 1);
    test_fixed_match(&bw, 258, 32768);
    test_fixed_symbol(&bw, 256);
    size_t rawlen = (bw.bitpos + 7) >> 3;
    size_t gzlen = make_gzip_custom(raw, rawlen, expected, TOTAL, 0, 0, gz, sizeof gz);
    CHECK(zlib_gunzip(gz, gzlen, dec, sizeof dec, NULL, NULL) == 1 && memcmp(dec, expected, TOTAL) == 0,
          "zlib accepts full window fixture");

    static asmgz_inflate_state st;
    CHECK(asmgz_inflate_init_format(&st, ASMGZ_FORMAT_GZIP) == ASMGZ_OK, "window full init");
    const uint8_t *pin = gz; size_t ain = gzlen;
    uint8_t *pout = dec; size_t aout = sizeof dec;
    int s = asmgz_inflate(&st, &pin, &ain, &pout, &aout);
    CHECK(s == ASMGZ_DONE && pin == gz + gzlen && (size_t)(pout - dec) == TOTAL &&
          memcmp(dec, expected, TOTAL) == 0,
          "window full single call status %d produced %zu", s, (size_t)(pout - dec));
    CHECK(st.window_filled == 32768 && st.wpos == 258,
          "window full single call state filled %u wpos %u", st.window_filled, st.wpos);

    static const size_t chunks[][2] = {
        { 7, 3 }, { 4096, 4096 }, { 16384, 16384 }, { sizeof gz, TOTAL + 16 }
    };
    for (size_t i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        struct inflate_result r = our_inflate_format(gz, gzlen, dec, TOTAL + 16,
                                                      chunks[i][0], chunks[i][1], 0, ASMGZ_FORMAT_GZIP);
        CHECK(r.status == ASMGZ_DONE && r.used_in == gzlen && r.produced == TOTAL &&
              memcmp(dec, expected, TOTAL) == 0,
              "window full chunks %zu/%zu status %d produced %zu",
              chunks[i][0], chunks[i][1], r.status, r.produced);
    }
    printf("  fast window full 32 KiB sync and max-distance copy ok\n");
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
    test_guarded_random_chunks();

    fill_pattern(data, 5000, 0);
    test_crc32(data, 5000);
    test_api_misc(data, hn);

    test_compression_levels();
    fill_pattern(data, 5000, 3);
    test_formats(data, 5000, gz, big_cap, dec, payload);
    test_finish_modes();
    test_max_distance_and_stored_then_fixed();
    test_invalid_distance_before_output();
    test_fast_fallback_paths();
    test_fast_dynamic_dist_fallback();
    test_fast_error_fallbacks();
    test_fast_window_prefix_wrap();
    test_fast_window_partial_wrap();
    test_fast_window_full_sync();
    test_deflate_distance_limit();
    test_mixed_block_transitions();
    test_dynamic_encoder(data, MAXN, gz, big_cap, dec, MAXN + 256);
    test_dynamic_literal_cache_bound();
    test_match_hash_interior();

    fill_pattern(data, 70000, 0);
    {
        size_t rlen = 0;
        int rst = our_deflate(data, 70000, gz, big_cap, &rlen, 4096, 4096, 0);
        /* Token cache flush allows one 32,767-byte stored block per segment. */
        size_t blocks = (70000 + 32766) / 32767;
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
