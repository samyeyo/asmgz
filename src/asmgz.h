/*
 * asmgz
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#ifndef ASMGZ_H
#define ASMGZ_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* -----| streaming status codes */
#define ASMGZ_OK              0
#define ASMGZ_DONE            1
#define ASMGZ_NEED_INPUT      2
#define ASMGZ_NEED_OUTPUT     3
#define ASMGZ_ERR_ARG        -1
#define ASMGZ_ERR_FORMAT     -2
#define ASMGZ_ERR_HEADER     -3
#define ASMGZ_ERR_CRC        -4
#define ASMGZ_ERR_ISIZE      -5
#define ASMGZ_ERR_UNSUPPORTED -6
#define ASMGZ_ERR_STATE      -7

/* -----| deflate flush values */
#define ASMGZ_NO_FLUSH        0
#define ASMGZ_FINISH          1

/* -----| stream framing formats */
#define ASMGZ_FORMAT_GZIP     0
#define ASMGZ_FORMAT_ZLIB     1
#define ASMGZ_FORMAT_RAW      2

/* -----| library limits */
#define ASMGZ_WINDOW_SIZE     32768u
#define ASMGZ_DEFLATE_WINDOW_SIZE 65536u
#define ASMGZ_DEFLATE_HASH_BITS 12u
#define ASMGZ_DEFLATE_HASH_SIZE (1u << ASMGZ_DEFLATE_HASH_BITS)
#define ASMGZ_LEVEL_MIN       1
#define ASMGZ_LEVEL_MAX       9
#define ASMGZ_LEVEL_DEFAULT   9

/* -----| caller-owned compressor state */
typedef struct asmgz_deflate_state {
    /* -----| control and CRC fields */
    uint32_t phase;
    uint32_t finishing;
    uint32_t ocnt;
    uint32_t crc;
    uint32_t total_in;
    uint32_t buf_len;
    uint32_t pos;
    uint32_t block_final;
    uint32_t hdr_idx;
    uint32_t tr_idx;
    uint32_t match_dist;
    uint32_t crc_opt;
    uint32_t aux;
    uint32_t aux2;
    uint32_t aux3;
    uint32_t level;
    uint64_t obits;
    /* -----| stream pointers, 64 KiB block buffer, and hash table */
    uint8_t *in_ptr;
    size_t in_left;
    uint8_t *out_ptr;
    size_t out_left;
    uint8_t window[ASMGZ_DEFLATE_WINDOW_SIZE];
    uint16_t head[ASMGZ_DEFLATE_HASH_SIZE];
    /* -----| dynamic-Huffman workspace and packed token cache */
    uint16_t dyn_lit_count[286];
    uint16_t dyn_dist_count[30];
    uint16_t dyn_cl_count[19];
    uint8_t  dyn_lit_lens[286];
    uint8_t  dyn_dist_lens[30];
    uint8_t  dyn_cl_lens[19];
    uint16_t dyn_lit_codes[286];
    uint16_t dyn_dist_codes[30];
    uint16_t dyn_cl_codes[19];
    uint16_t dyn_rle[316];
    uint32_t dyn_rle_len;
    uint32_t dyn_hlit;
    uint32_t dyn_hdist;
    uint32_t dyn_hclen;
    uint32_t dyn_idx;
    uint32_t dyn_rle_pos;
    uint16_t dyn_tokens[65536];
    uint32_t format;
} asmgz_deflate_state;

/* -----| caller-owned decompressor state */
typedef struct asmgz_inflate_state {
    /* -----| stream state and control fields */
    uint32_t crc;
    uint32_t total_out;
    uint32_t phase;
    uint32_t bitbuf;
    uint32_t bitcnt;
    uint32_t flags;
    uint32_t bfinal;
    uint32_t hdr_left;
    uint32_t aux;
    uint32_t aux2;
    uint32_t window_filled;
    uint32_t wpos;
    uint32_t match_len;
    uint32_t match_dist;
    uint32_t lens_total;
    uint32_t dyn_hlit;
    uint32_t dyn_hdist;
    uint32_t dyn_hclen;
    uint32_t cur_sym;
    uint32_t lens_pos;
    uint8_t *in_ptr;
    size_t in_left;
    uint8_t *out_ptr;
    size_t out_left;
    /* -----| Huffman counts, symbols, lengths, and decode tables */
    uint16_t lit_count[16];
    uint16_t dist_count[16];
    uint16_t lit_sym[288];
    uint16_t dist_sym[32];
    uint8_t lens[320];
    uint16_t lit_tab[1024];
    uint16_t dist_tab[1024];
    uint16_t cl_tab[1024];
    uint32_t format;
    /* -----| 32 KiB history window */
    uint8_t window[ASMGZ_WINDOW_SIZE];
} asmgz_inflate_state;

/* -----| initialise compressor state */
int asmgz_deflate_init(asmgz_deflate_state *s);
/* -----| reset compressor state to the default level and gzip format */
int asmgz_deflate_reset(asmgz_deflate_state *s);
/* -----| initialise compressor state with a level */
int asmgz_deflate_init_level(asmgz_deflate_state *s, int level);
/* -----| initialise compressor state with a level and format */
int asmgz_deflate_init_format(asmgz_deflate_state *s, int level, int format);
/* -----| compress input to gzip, zlib, or raw DEFLATE data */
int asmgz_deflate(asmgz_deflate_state *s,
                  const uint8_t **next_in, size_t *avail_in,
                  uint8_t **next_out, size_t *avail_out,
                  int flush);
/* -----| initialise decompressor state */
int asmgz_inflate_init(asmgz_inflate_state *s);
/* -----| reset decompressor state to the gzip format */
int asmgz_inflate_reset(asmgz_inflate_state *s);
/* -----| initialise decompressor state with a format */
int asmgz_inflate_init_format(asmgz_inflate_state *s, int format);
/* -----| decompress one gzip, zlib, or raw DEFLATE stream */
int asmgz_inflate(asmgz_inflate_state *s,
                  const uint8_t **next_in, size_t *avail_in,
                  uint8_t **next_out, size_t *avail_out);
/* -----| update incremental CRC-32 */
uint32_t asmgz_crc32_update(uint32_t crc, const uint8_t *data, size_t len);

#ifdef __cplusplus
}
#endif
#endif
