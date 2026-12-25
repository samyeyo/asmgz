/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#define _POSIX_C_SOURCE 200809L
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>

#include "asmgz.h"
#include <zlib.h>
#define MINIZ_NO_ZLIB_COMPATIBLE_NAMES
#define MINIZ_NO_ARCHIVE_APIS
#define MINIZ_NO_STDIO
#include "miniz.h"

/* -----| zlib-ng bridge (separate translation unit) */
size_t bench_zlibng_comp(const uint8_t *in, size_t n, uint8_t *out, size_t cap);
int bench_zlibng_decomp(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                        size_t *got);
uint32_t bench_zlibng_crc32(uint32_t crc, const uint8_t *buf, uint32_t len);
const char *bench_zlibng_version(void);

/* -----| benchmark random state */
static uint32_t rng_state = 12345;

/* -----| return the next pseudo-random 32-bit value */
static uint32_t rng32(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 17;
    rng_state ^= rng_state << 5;
    return rng_state;
}

/* -----| return monotonic time in seconds */
static double now(void)
{
#ifdef _WIN32
    static LARGE_INTEGER freq;
    LARGE_INTEGER count;
    if (freq.QuadPart == 0)
        QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&count);
    return (double)count.QuadPart / (double)freq.QuadPart;
#else
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
#endif
}

/* -----| compress with asmgz and return size */
static size_t asmgz_comp(const uint8_t *in, size_t n, uint8_t *out, size_t cap)
{
    asmgz_deflate_state *s = (asmgz_deflate_state *)malloc(sizeof *s);
    if (!s) {
        fprintf(stderr, "out of memory\n");
        exit(2);
    }
    asmgz_deflate_init(s);
    const uint8_t *pi = in;
    size_t ai = n;
    uint8_t *po = out;
    size_t ao = cap;
    int r = asmgz_deflate(s, &pi, &ai, &po, &ao, ASMGZ_FINISH);
    size_t used = cap - ao;
    free(s);
    return r == ASMGZ_DONE ? used : 0;
}

/* -----| decompress with asmgz */
static int asmgz_decomp(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                        size_t *got)
{
    asmgz_inflate_state *s = (asmgz_inflate_state *)malloc(sizeof *s);
    if (!s) {
        fprintf(stderr, "out of memory\n");
        exit(2);
    }
    asmgz_inflate_init(s);
    const uint8_t *pi = in;
    size_t ai = n;
    uint8_t *po = out;
    size_t ao = cap;
    int r = asmgz_inflate(s, &pi, &ai, &po, &ao);
    *got = cap - ao;
    free(s);
    return r == ASMGZ_DONE ? 0 : -1;
}

/* -----| compress gzip data with zlib */
static size_t zlib_comp(const uint8_t *in, size_t n, uint8_t *out, size_t cap)
{
    z_stream z;
    memset(&z, 0, sizeof z);
    if (deflateInit2(&z, 6, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) != Z_OK)
        return 0;
    z.next_in = (Bytef *)in;
    z.avail_in = (uInt)n;
    z.next_out = (Bytef *)out;
    z.avail_out = (uInt)cap;
    int r = deflate(&z, Z_FINISH);
    size_t used = z.total_out;
    deflateEnd(&z);
    return r == Z_STREAM_END ? used : 0;
}

/* -----| decompress gzip data with zlib */
static int zlib_decomp(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                       size_t *got)
{
    z_stream z;
    memset(&z, 0, sizeof z);
    if (inflateInit2(&z, 15 + 16) != Z_OK)
        return -1;
    z.next_in = (Bytef *)in;
    z.avail_in = (uInt)n;
    z.next_out = (Bytef *)out;
    z.avail_out = (uInt)cap;
    int r = inflate(&z, Z_FINISH);
    *got = z.total_out;
    inflateEnd(&z);
    return r == Z_STREAM_END ? 0 : -1;
}

/* -----| compress raw DEFLATE with miniz */
static size_t miniz_comp(const uint8_t *in, size_t n, uint8_t *out, size_t cap)
{
    mz_stream z;
    memset(&z, 0, sizeof z);
    if (mz_deflateInit2(&z, 6, MZ_DEFLATED, -15, 8, MZ_DEFAULT_STRATEGY) != MZ_OK)
        return 0;
    z.next_in = in;
    z.avail_in = (unsigned)n;
    z.next_out = out;
    z.avail_out = (unsigned)cap;
    int r = mz_deflate(&z, MZ_FINISH);
    size_t used = z.total_out;
    mz_deflateEnd(&z);
    return r == MZ_STREAM_END ? used : 0;
}

/* -----| decompress raw DEFLATE with miniz */
static int miniz_decomp(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                        size_t *got)
{
    mz_stream z;
    memset(&z, 0, sizeof z);
    if (mz_inflateInit2(&z, -15) != MZ_OK)
        return -1;
    z.next_in = in;
    z.avail_in = (unsigned)n;
    z.next_out = out;
    z.avail_out = (unsigned)cap;
    int r = mz_inflate(&z, MZ_FINISH);
    *got = z.total_out;
    mz_inflateEnd(&z);
    return r == MZ_STREAM_END ? 0 : -1;
}

/* -----| benchmark result */
struct result {
    size_t size;
    double encode_ms;
    double decode_ms;
};

/* -----| benchmark and compare one workload */
static void run_workload(const char *name, const uint8_t *data, size_t n,
                         uint8_t *agz, uint8_t *zgz, uint8_t *ngz, uint8_t *mgz,
                         uint8_t *out, size_t cap, int reps)
{
    size_t alen = 0, zlen = 0, nlen = 0, mlen = 0;
    double best_a_enc = 1e9, best_z_enc = 1e9, best_n_enc = 1e9, best_m_enc = 1e9;
    double best_a_dec = 1e9, best_z_dec = 1e9, best_n_dec = 1e9, best_m_dec = 1e9;

    for (int i = 0; i < reps; i++) {
        double t0 = now();
        alen = asmgz_comp(data, n, agz, cap);
        double t = now() - t0;
        if (t < best_a_enc) best_a_enc = t;

        t0 = now();
        zlen = zlib_comp(data, n, zgz, cap);
        t = now() - t0;
        if (t < best_z_enc) best_z_enc = t;

        t0 = now();
        nlen = bench_zlibng_comp(data, n, ngz, cap);
        t = now() - t0;
        if (t < best_n_enc) best_n_enc = t;

        t0 = now();
        mlen = miniz_comp(data, n, mgz, cap);
        t = now() - t0;
        if (t < best_m_enc) best_m_enc = t;
        if (!alen || !zlen || !nlen || !mlen) {
            fprintf(stderr, "%s encode failed\n", name);
            exit(1);
        }
    }

    size_t got = 0;
    for (int i = 0; i < reps; i++) {
        double t0 = now();
        int r1 = asmgz_decomp(agz, alen, out, n + 64, &got);
        double t = now() - t0;
        if (t < best_a_dec) best_a_dec = t;
        if (r1 || got != n || memcmp(out, data, n) != 0) {
            fprintf(stderr, "%s asmgz decode failed\n", name);
            exit(1);
        }

        t0 = now();
        int r2 = zlib_decomp(zgz, zlen, out, n + 64, &got);
        t = now() - t0;
        if (t < best_z_dec) best_z_dec = t;
        if (r2 || got != n || memcmp(out, data, n) != 0) {
            fprintf(stderr, "%s zlib decode failed\n", name);
            exit(1);
        }

        t0 = now();
        int r4 = bench_zlibng_decomp(ngz, nlen, out, n + 64, &got);
        t = now() - t0;
        if (t < best_n_dec) best_n_dec = t;
        if (r4 || got != n || memcmp(out, data, n) != 0) {
            fprintf(stderr, "%s zlib-ng decode failed\n", name);
            exit(1);
        }

        t0 = now();
        int r3 = miniz_decomp(mgz, mlen, out, n + 64, &got);
        t = now() - t0;
        if (t < best_m_dec) best_m_dec = t;
        if (r3 || got != n || memcmp(out, data, n) != 0) {
            fprintf(stderr, "%s miniz decode failed\n", name);
            exit(1);
        }
    }

    size_t zsize = zlen;
    size_t nsize = nlen;
    size_t msize = mlen + 18;
    double mb = (double)n / (1024.0 * 1024.0);

    printf("\n%s (%zu bytes)\n", name, n);
    printf("  %-8s %11s %12s %13s %12s %13s\n",
           "library", "size B", "encode ms", "encode MB/s",
           "decode ms", "decode MB/s");
    printf("  %-8s %11zu %12.2f %13.1f %12.2f %13.1f\n",
           "asmgz", alen, best_a_enc * 1000.0, mb / best_a_enc,
           best_a_dec * 1000.0, mb / best_a_dec);
    printf("  %-8s %11zu %12.2f %13.1f %12.2f %13.1f\n",
           "zlib", zsize, best_z_enc * 1000.0, mb / best_z_enc,
           best_z_dec * 1000.0, mb / best_z_dec);
    printf("  %-8s %11zu %12.2f %13.1f %12.2f %13.1f\n",
           "zlib-ng", nsize, best_n_enc * 1000.0, mb / best_n_enc,
           best_n_dec * 1000.0, mb / best_n_dec);
    printf("  %-8s %11zu %12.2f %13.1f %12.2f %13.1f\n",
           "miniz", msize, best_m_enc * 1000.0, mb / best_m_enc,
           best_m_dec * 1000.0, mb / best_m_dec);
}

/* -----| benchmark CRC-32 on small buffers */
static void run_crc_benchmark(void)
{
    static const size_t sizes[] = { 64, 256, 4096 };
    static const int iters[] = { 200000, 100000, 20000 };
    const int reps = 20;
    uint8_t *buf = (uint8_t *)malloc(4096);
    if (!buf) {
        fprintf(stderr, "out of memory\n");
        exit(2);
    }
    uint32_t s = 0x12345678u;
    for (size_t i = 0; i < 4096; i++) {
        s ^= s << 13;
        s ^= s >> 17;
        s ^= s << 5;
        buf[i] = (uint8_t)s;
    }

    printf("\nCRC-32 (hot buffer, incremental update, best of %d runs)\n", reps);
    printf("  %-8s %14s %14s %14s %14s %14s\n", "size", "asmgz ns/call",
           "asmgz MB/s", "zlib MB/s", "zlib-ng MB/s", "miniz MB/s");
    for (size_t k = 0; k < sizeof sizes / sizeof sizes[0]; k++) {
        size_t n = sizes[k];
        int it = iters[k];
        uint32_t check = asmgz_crc32_update(0, buf, n);
        if (check != (uint32_t)crc32(0, buf, (uInt)n) ||
            check != bench_zlibng_crc32(0, buf, (uint32_t)n) ||
            check != (uint32_t)mz_crc32(MZ_CRC32_INIT, buf, n)) {
            fprintf(stderr, "CRC-32 mismatch at size %zu\n", n);
            exit(1);
        }
        double best_a = 1e9, best_z = 1e9, best_n = 1e9, best_m = 1e9;
        for (int r = 0; r < reps; r++) {
            uint32_t a = 0;
            uLong z = 0;
            uint32_t ng = 0;
            mz_ulong m = 0;
            double t0 = now();
            for (int i = 0; i < it; i++) a = asmgz_crc32_update(a, buf, n);
            double t = now() - t0;
            if (t < best_a) best_a = t;

            t0 = now();
            for (int i = 0; i < it; i++) z = crc32(z, buf, (uInt)n);
            t = now() - t0;
            if (t < best_z) best_z = t;

            t0 = now();
            for (int i = 0; i < it; i++) ng = bench_zlibng_crc32(ng, buf, (uint32_t)n);
            t = now() - t0;
            if (t < best_n) best_n = t;

            t0 = now();
            for (int i = 0; i < it; i++) m = mz_crc32(m, buf, n);
            t = now() - t0;
            if (t < best_m) best_m = t;
            if (a != (uint32_t)z || a != ng || a != (uint32_t)m) {
                fprintf(stderr, "CRC-32 mismatch at size %zu\n", n);
                exit(1);
            }
        }
        double mb = ((double)n * it) / (1024.0 * 1024.0);
        printf("  %-8zu %14.2f %14.1f %14.1f %14.1f %14.1f\n", n,
               best_a * 1e9 / it, mb / best_a, mb / best_z, mb / best_n, mb / best_m);
    }
    free(buf);
}

/* -----| run all benchmark workloads */
int main(int argc, char **argv)
{
    const char *readme_path = argc > 1 ? argv[1] : "README.md";
    const char *miniz_release = argc > 2 ? argv[2] : "";
    const int reps = 20;
    const size_t N = 1u << 20;
    const size_t R = 65536;
    const size_t cap = N * 2 + 4096;

    uint8_t *rep = (uint8_t *)malloc(N);
    uint8_t *rnd = (uint8_t *)malloc(N);
    uint8_t *mix = (uint8_t *)malloc(N);
    uint8_t *txt = (uint8_t *)malloc(R);
    uint8_t *agz = (uint8_t *)malloc(cap);
    uint8_t *zgz = (uint8_t *)malloc(cap);
    uint8_t *ngz = (uint8_t *)malloc(cap);
    uint8_t *mgz = (uint8_t *)malloc(cap);
    uint8_t *out = (uint8_t *)malloc(N + 4096);
    if (!rep || !rnd || !mix || !txt || !agz || !zgz || !ngz || !mgz || !out) {
        fprintf(stderr, "out of memory\n");
        return 2;
    }

    static const char pattern[] =
        "the quick brown fox jumps over the lazy dog. ";
    size_t plen = sizeof pattern - 1;
    for (size_t i = 0; i < N; i++)
        rep[i] = (uint8_t)pattern[i % plen];
    for (size_t i = 0; i < N; i++)
        rnd[i] = (uint8_t)rng32();
    for (size_t b = 0; b < N; b += 32768) {
        for (size_t i = 0; i < 32768; i++)
            mix[b + i] = i < 16384 ? rep[(b + i) % N] : rnd[b + i];
    }

    FILE *f = fopen(readme_path, "rb");
    if (!f) {
        fprintf(stderr, "cannot open %s\n", readme_path);
        return 2;
    }
    size_t rd = fread(txt, 1, R, f);
    fclose(f);
    if (rd == 0) {
        fprintf(stderr, "%s is empty\n", readme_path);
        return 2;
    }
    for (size_t i = rd; i < R; i++)
        txt[i] = txt[i % rd];

    printf("asmgz vs zlib %s vs zlib-ng %s vs miniz %s (MZ_VERSION %s)\n",
           zlibVersion(), bench_zlibng_version(), miniz_release, mz_version());
    printf("levels: asmgz default (9), zlib 6 gzip, zlib-ng 6 gzip, miniz 6 raw DEFLATE\n");
    printf("miniz size includes 18 bytes of gzip framing; decode is each library's own stream\n");
    printf("best of %d runs; times include init/end; timings depend on this machine\n",
           reps);

    run_workload("repeat1M", rep, N, agz, zgz, ngz, mgz, out, cap, reps);
    run_workload("mixed1M", mix, N, agz, zgz, ngz, mgz, out, cap, reps);
    run_workload("random1M", rnd, N, agz, zgz, ngz, mgz, out, cap, reps);
    run_workload("readme64k", txt, R, agz, zgz, ngz, mgz, out, cap, reps);
    run_crc_benchmark();

    free(rep);
    free(rnd);
    free(mix);
    free(txt);
    free(agz);
    free(zgz);
    free(ngz);
    free(mgz);
    free(out);
    return 0;
}
