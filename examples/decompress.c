/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "asmgz.h"

/* -----| streaming buffer size */
#define CHUNK 65536

static asmgz_inflate_state is;
static uint8_t inbuf[CHUNK];
static uint8_t outbuf[CHUNK];

/* -----| print usage */
static void usage(const char *prog) {
    fprintf(stderr, "usage: %s <input.gz> [output]\n", prog);
}

int main(int argc, char **argv) {
    const char *inpath;
    const char *outpath;
    char *auto_name = NULL;
    FILE *fi = NULL;
    FILE *fo = NULL;
    int status = 1;
    int r;

    if (argc < 2 || argc > 3) {
        usage(argv[0]);
        return 1;
    }
    inpath = argv[1];
    if (argc == 3) {
        outpath = argv[2];
    } else {
        size_t n = strlen(inpath);
        if (n > 3 && strcmp(inpath + n - 3, ".gz") == 0) {
            auto_name = (char *)malloc(n - 2);
            if (auto_name == NULL) {
                fprintf(stderr, "decompress: out of memory\n");
                return 1;
            }
            memcpy(auto_name, inpath, n - 3);
            auto_name[n - 3] = '\0';
        } else {
            auto_name = (char *)malloc(n + 5);
            if (auto_name == NULL) {
                fprintf(stderr, "decompress: out of memory\n");
                return 1;
            }
            memcpy(auto_name, inpath, n);
            memcpy(auto_name + n, ".out", 5);
        }
        outpath = auto_name;
    }

    fi = fopen(inpath, "rb");
    if (fi == NULL) {
        fprintf(stderr, "decompress: cannot open %s\n", inpath);
        goto done;
    }
    fo = fopen(outpath, "wb");
    if (fo == NULL) {
        fprintf(stderr, "decompress: cannot create %s\n", outpath);
        goto done;
    }

    r = asmgz_inflate_init(&is);
    if (r != ASMGZ_OK) {
        fprintf(stderr, "decompress: init failed (%d)\n", r);
        goto done;
    }

    {
        const uint8_t *next_in = inbuf;
        size_t avail_in = 0;
        int eof = 0;

        for (;;) {
            if (avail_in == 0 && !eof) {
                avail_in = fread(inbuf, 1, sizeof inbuf, fi);
                next_in = inbuf;
                if (avail_in == 0) {
                    if (ferror(fi)) {
                        fprintf(stderr, "decompress: read error on %s\n", inpath);
                        goto done;
                    }
                    eof = 1;
                }
            }

            {
                uint8_t *next_out = outbuf;
                size_t avail_out = sizeof outbuf;
                size_t produced;

                r = asmgz_inflate(&is, &next_in, &avail_in,
                                  &next_out, &avail_out);
                if (r < 0) {
                    fprintf(stderr, "decompress: inflate failed (%d)\n", r);
                    goto done;
                }
                produced = sizeof outbuf - avail_out;
                if (produced != 0 &&
                    fwrite(outbuf, 1, produced, fo) != produced) {
                    fprintf(stderr, "decompress: write error on %s\n", outpath);
                    goto done;
                }
                if (r == ASMGZ_DONE) {
                    break;
                }
                if (r == ASMGZ_NEED_INPUT && eof) {
                    fprintf(stderr, "decompress: unexpected end of %s\n", inpath);
                    goto done;
                }
            }
        }
    }

    if (fclose(fo) != 0) {
        fo = NULL;
        remove(outpath);
        fprintf(stderr, "decompress: cannot close %s\n", outpath);
        goto done;
    }
    fo = NULL;
    status = 0;

done:
    if (fi != NULL) {
        fclose(fi);
    }
    if (fo != NULL) {
        fclose(fo);
        remove(outpath);
    }
    free(auto_name);
    return status;
}
