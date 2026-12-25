/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#include <stdint.h>
#include <string.h>
#include <zlib-ng.h>

size_t bench_zlibng_comp(const uint8_t *in, size_t n, uint8_t *out, size_t cap)
{
    zng_stream z;
    memset(&z, 0, sizeof z);
    if (zng_deflateInit2(&z, 6, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) != Z_OK)
        return 0;
    z.next_in = in;
    z.avail_in = (uint32_t)n;
    z.next_out = out;
    z.avail_out = (uint32_t)cap;
    int r = zng_deflate(&z, Z_FINISH);
    size_t used = z.total_out;
    zng_deflateEnd(&z);
    return r == Z_STREAM_END ? used : 0;
}

int bench_zlibng_decomp(const uint8_t *in, size_t n, uint8_t *out, size_t cap,
                        size_t *got)
{
    zng_stream z;
    memset(&z, 0, sizeof z);
    if (zng_inflateInit2(&z, 15 + 16) != Z_OK)
        return -1;
    z.next_in = in;
    z.avail_in = (uint32_t)n;
    z.next_out = out;
    z.avail_out = (uint32_t)cap;
    int r = zng_inflate(&z, Z_FINISH);
    *got = z.total_out;
    zng_inflateEnd(&z);
    return r == Z_STREAM_END ? 0 : -1;
}

uint32_t bench_zlibng_crc32(uint32_t crc, const uint8_t *buf, uint32_t len)
{
    return zng_crc32(crc, buf, len);
}

const char *bench_zlibng_version(void)
{
    return zlibng_version();
}
