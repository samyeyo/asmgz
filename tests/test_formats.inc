/* -----| check raw DEFLATE, zlib, and gzip framing */
static void test_formats(const uint8_t *data, size_t n, uint8_t *gz, size_t cap,
                         uint8_t *dec, uint8_t *tmp)
{
    static asmgz_deflate_state ds;
    static asmgz_inflate_state is;
    static const int formats[] = { ASMGZ_FORMAT_GZIP, ASMGZ_FORMAT_ZLIB, ASMGZ_FORMAT_RAW };
    static const char *const names[] = { "gzip", "zlib", "raw" };
    size_t size9[3] = { 0, 0, 0 };

    CHECK(asmgz_deflate_init_format(NULL, 9, ASMGZ_FORMAT_GZIP) == ASMGZ_ERR_ARG,
          "deflate_init_format NULL");
    CHECK(asmgz_deflate_init_format(&ds, 0, ASMGZ_FORMAT_GZIP) == ASMGZ_ERR_ARG,
          "deflate_init_format level 0 rejected");
    CHECK(asmgz_deflate_init_format(&ds, 10, ASMGZ_FORMAT_GZIP) == ASMGZ_ERR_ARG,
          "deflate_init_format level 10 rejected");
    CHECK(asmgz_deflate_init_format(&ds, 9, 3) == ASMGZ_ERR_ARG,
          "deflate_init_format bad format rejected");
    CHECK(asmgz_deflate_init_format(&ds, 9, -1) == ASMGZ_ERR_ARG,
          "deflate_init_format negative format rejected");
    CHECK(asmgz_inflate_init_format(NULL, ASMGZ_FORMAT_GZIP) == ASMGZ_ERR_ARG,
          "inflate_init_format NULL");
    CHECK(asmgz_inflate_init_format(&is, 3) == ASMGZ_ERR_ARG,
          "inflate_init_format bad format rejected");
    CHECK(asmgz_inflate_init_format(&is, -1) == ASMGZ_ERR_ARG,
          "inflate_init_format negative format rejected");
    memset(&ds, 0xa5, sizeof ds);
    CHECK(asmgz_deflate_init_format(&ds, 7, ASMGZ_FORMAT_ZLIB) == ASMGZ_OK &&
          ds.level == 7 && ds.format == ASMGZ_FORMAT_ZLIB,
          "deflate_init_format keeps level and format");
    CHECK(asmgz_deflate_reset(&ds) == ASMGZ_OK && ds.level == ASMGZ_LEVEL_DEFAULT &&
          ds.format == ASMGZ_FORMAT_GZIP, "deflate_reset restores gzip default");
    memset(&is, 0xa5, sizeof is);
    CHECK(asmgz_inflate_init_format(&is, ASMGZ_FORMAT_ZLIB) == ASMGZ_OK &&
          is.format == ASMGZ_FORMAT_ZLIB, "inflate_init_format keeps format");
    CHECK(asmgz_inflate_reset(&is) == ASMGZ_OK && is.format == ASMGZ_FORMAT_GZIP,
          "inflate_reset restores gzip default");

    for (int fi = 0; fi < 3; fi++) {
        int fmt = formats[fi];
        for (int lvl = 1; lvl <= 9; lvl++) {
            size_t clen = 0, used_in = 0, used_out = 0;
            int st = our_deflate_format(data, n, gz, cap, &clen, 4096, 64, 0, lvl, fmt);
            CHECK(st == ASMGZ_DONE, "%s level %d deflate status %d", names[fi], lvl, st);
            if (fmt == ASMGZ_FORMAT_GZIP) {
                CHECK(clen >= 18 && gz[0] == 0x1f && gz[1] == 0x8b && gz[2] == 8,
                      "gzip level %d framing", lvl);
            } else if (fmt == ASMGZ_FORMAT_ZLIB) {
                CHECK(clen >= 6 && gz[0] == 0x78 && (gz[0] & 0x0f) == 8 &&
                      ((gz[0] << 8) | gz[1]) % 31 == 0 && !(gz[1] & 0x20),
                      "zlib level %d header", lvl);
            } else {
                CHECK(clen > 0, "raw level %d nonempty", lvl);
            }
            if (lvl == 9) size9[fi] = clen;
            int zr = zlib_format_decompress(gz, clen, fmt, dec, cap, &used_in, &used_out);
            CHECK(zr == 1 && used_in == clen && used_out == n && memcmp(dec, data, n) == 0,
                  "%s level %d zlib decode (%d, %zu/%zu)", names[fi], lvl, zr, used_in, used_out);
            struct inflate_result ir = our_inflate_format(gz, clen, dec, cap, 64, 17, 0, fmt);
            CHECK(ir.status == ASMGZ_DONE && ir.used_in == clen && ir.produced == n &&
                  memcmp(dec, data, n) == 0, "%s level %d our decode status %d",
                  names[fi], lvl, ir.status);
        }

        size_t sn = n > 200 ? 200 : n;
        size_t clen = 0;
        int st = our_deflate_format(data, sn, gz, cap, &clen, 1, 1, 0, 6, fmt);
        CHECK(st == ASMGZ_DONE, "%s byte chunks deflate status %d", names[fi], st);
        struct inflate_result ir = our_inflate_format(gz, clen, dec, cap, 1, 1, 0, fmt);
        CHECK(ir.status == ASMGZ_DONE && ir.used_in == clen && ir.produced == sn &&
              memcmp(dec, data, sn) == 0, "%s byte chunks our decode status %d",
              names[fi], ir.status);
    }
    CHECK(size9[0] - size9[1] == 12 && size9[1] - size9[2] == 6,
          "framing sizes gzip=%zu zlib=%zu raw=%zu", size9[0], size9[1], size9[2]);

    static const int zlevels[] = { 1, 6, 9, 6, 6, 6 };
    static const int zstrategies[] = { 0, 0, 0, 4, 2, 3 };
    for (int fi = 0; fi < 3; fi++) {
        int fmt = formats[fi];
        for (size_t zi = 0; zi < sizeof zlevels / sizeof zlevels[0]; zi++) {
            size_t zlen = zlib_format_compress(data, n, zlevels[zi], zstrategies[zi],
                                               fmt, gz, cap);
            CHECK(zlen > 0, "%s zlib compress L%d S%d", names[fi], zlevels[zi],
                  zstrategies[zi]);
            size_t ic = (zi & 1) ? 1 : 13;
            size_t oc = (zi & 1) ? 1 : 17;
            struct inflate_result ir = our_inflate_format(gz, zlen, dec, cap, ic, oc, 0, fmt);
            CHECK(ir.status == ASMGZ_DONE && ir.used_in == zlen && ir.produced == n &&
                  memcmp(dec, data, n) == 0, "%s zlib stream L%d S%d status %d",
                  names[fi], zlevels[zi], zstrategies[zi], ir.status);
        }
    }

    for (int fi = 0; fi < 3; fi++) {
        int fmt = formats[fi];
        size_t clen = 0;
        CHECK(our_deflate_format(data, 0, gz, cap, &clen, 1, 1, 0, 9, fmt) == ASMGZ_DONE,
              "%s empty deflate", names[fi]);
        size_t used_in = 0, used_out = 999;
        int zr = zlib_format_decompress(gz, clen, fmt, dec, cap, &used_in, &used_out);
        CHECK(zr == 1 && used_in == clen && used_out == 0,
              "%s empty zlib decode (%d, %zu/%zu)", names[fi], zr, used_in, used_out);
        struct inflate_result ir = our_inflate_format(gz, clen, dec, cap, 1, 1, 0, fmt);
        CHECK(ir.status == ASMGZ_DONE && ir.used_in == clen && ir.produced == 0,
              "%s empty our decode status %d", names[fi], ir.status);
    }

    for (int fi = 0; fi < 3; fi++) {
        int fmt = formats[fi];
        size_t clen = 0;
        CHECK(our_deflate_format(data, n, gz, cap, &clen, 4096, 64, 0, 9, fmt) == ASMGZ_DONE,
              "%s trailing deflate", names[fi]);
        memcpy(tmp, gz, clen);
        tmp[clen] = 0xde; tmp[clen + 1] = 0xad; tmp[clen + 2] = 0xbe; tmp[clen + 3] = 0xef;
        CHECK(asmgz_inflate_init_format(&is, fmt) == ASMGZ_OK, "%s trailing init", names[fi]);
        const uint8_t *pin = tmp;
        size_t ain = clen + 4;
        uint8_t *pout = dec;
        size_t aout = cap;
        int st = asmgz_inflate(&is, &pin, &ain, &pout, &aout);
        CHECK(st == ASMGZ_DONE && (size_t)(pin - tmp) == clen && ain == 4 &&
              (size_t)(pout - dec) == n && memcmp(dec, data, n) == 0,
              "%s trailing input untouched (status %d, pin %zu/%zu, ain %zu)",
              names[fi], st, (size_t)(pin - tmp), clen, ain);

        size_t zlen = zlib_format_compress(data, n, 6, 0, fmt, gz, cap);
        CHECK(zlen > 0, "%s zlib trailing compress", names[fi]);
        memcpy(tmp, gz, zlen);
        tmp[zlen] = 0x11; tmp[zlen + 1] = 0x22; tmp[zlen + 2] = 0x33; tmp[zlen + 3] = 0x44;
        CHECK(asmgz_inflate_init_format(&is, fmt) == ASMGZ_OK, "%s zlib trailing init", names[fi]);
        pin = tmp; ain = zlen + 4; pout = dec; aout = cap;
        st = asmgz_inflate(&is, &pin, &ain, &pout, &aout);
        CHECK(st == ASMGZ_DONE && (size_t)(pin - tmp) == zlen && ain == 4 &&
              (size_t)(pout - dec) == n && memcmp(dec, data, n) == 0,
              "%s zlib trailing input untouched (status %d, pin %zu/%zu, ain %zu)",
              names[fi], st, (size_t)(pin - tmp), zlen, ain);
    }

    {
        uint8_t bad[8];
        struct inflate_result ir;
        bad[0] = 0x79; bad[1] = 0x01;
        ir = our_inflate_format(bad, 2, dec, cap, 1, 1, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_ERR_HEADER, "zlib bad CM status %d", ir.status);
        bad[0] = 0x88; bad[1] = 0x1c;
        ir = our_inflate_format(bad, 2, dec, cap, 1, 1, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_ERR_HEADER, "zlib bad CINFO status %d", ir.status);
        bad[0] = 0x78; bad[1] = 0x00;
        ir = our_inflate_format(bad, 2, dec, cap, 1, 1, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_ERR_HEADER, "zlib bad FCHECK status %d", ir.status);
        bad[0] = 0x78; bad[1] = 0x20;
        ir = our_inflate_format(bad, 2, dec, cap, 1, 1, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_ERR_UNSUPPORTED, "zlib FDICT rejected status %d", ir.status);
        ir = our_inflate_format(bad, 1, dec, cap, 1, 1, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_NEED_INPUT, "zlib truncated header status %d", ir.status);

        size_t zlen = 0;
        CHECK(our_deflate_format(data, n, gz, cap, &zlen, 4096, 64, 0, 6,
                                 ASMGZ_FORMAT_ZLIB) == ASMGZ_DONE, "zlib error fixture");
        gz[zlen - 1] ^= 1;
        ir = our_inflate_format(gz, zlen, dec, cap, 64, 64, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_ERR_CRC, "zlib bad Adler status %d", ir.status);
        gz[zlen - 1] ^= 1;
        ir = our_inflate_format(gz, zlen - 1, dec, cap, 64, 64, 0, ASMGZ_FORMAT_ZLIB);
        CHECK(ir.status == ASMGZ_NEED_INPUT, "zlib truncated trailer status %d", ir.status);

        size_t rlen = 0;
        CHECK(our_deflate_format(data, n, gz, cap, &rlen, 4096, 64, 0, 6,
                                 ASMGZ_FORMAT_RAW) == ASMGZ_DONE, "raw error fixture");
        ir = our_inflate_format(gz, rlen - 1, dec, cap, 64, 64, 0, ASMGZ_FORMAT_RAW);
        CHECK(ir.status == ASMGZ_NEED_INPUT, "raw truncated stream status %d", ir.status);
    }
    printf("  formats gzip/zlib/raw: levels 1..9, chunk sizes, trailing input, errors ok\n");
}
