# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

#define I_CRC 0
#define I_TOTAL_OUT 4
#define I_PHASE 8
#define I_BITBUF 12
#define I_BITCNT 16
#define I_FLAGS 20
#define I_BFINAL 24
#define I_HDR_LEFT 28
#define I_AUX 32
#define I_AUX2 36
#define I_WINDOW_FILLED 40
#define I_WPOS 44
#define I_MATCH_LEN 48
#define I_MATCH_DIST 52
#define I_LENS_TOTAL 56
#define I_DYN_HLIT 60
#define I_DYN_HDIST 64
#define I_DYN_HCLEN 68
#define I_CUR_SYM 72
#define I_LENS_POS 76
#define I_INPTR 80
#define I_INLEFT 88
#define I_OUTPTR 96
#define I_OUTLEFT 104
#define I_LIT_COUNT 112
#define I_DIST_COUNT 144
#define I_LIT_SYM 176
#define I_DIST_SYM 752
#define I_LENS 816
#define I_LIT_TAB 1136
#define I_DIST_TAB 3184
#define I_CL_TAB 5232
#define I_FORMAT 7280
#define I_WINDOW 7284
#define FMT_GZIP 0
#define FMT_ZLIB 1
#define FMT_RAW 2

#define PH_ID1 0
#define PH_ID2 1
#define PH_CM 2
#define PH_FLG 3
#define PH_SKIP 4
#define PH_FNAME 5
#define PH_COMMENT 6
#define PH_FHCRC_LO 7
#define PH_FHCRC_HI 8
#define PH_BLOCK 9
#define PH_ST_ALIGN 10
#define PH_ST_LEN 11
#define PH_ST_NLEN 12
#define PH_ST_COPY 13
#define PH_FIXED_BUILD 14
#define PH_DYN_HLIT 15
#define PH_DYN_HDIST 16
#define PH_DYN_HCLEN 17
#define PH_DYN_CLEN 18
#define PH_DYN_LENS 19
#define PH_DYN_LENS_REP 20
#define PH_DYN_BUILD_LIT 21
#define PH_DYN_BUILD_DIST 22
#define PH_DECODE_SYM 23
#define PH_EMIT_LIT 24
#define PH_LEN_EXTRA 25
#define PH_DIST_SYM 26
#define PH_DIST_EXTRA 27
#define PH_COPY_MATCH 28
#define PH_BLOCK_END 29
#define PH_TR_ALIGN 30
#define PH_TR_TRAILER 31
#define PH_ZHEADER 32
#define PH_DONE 33
#define PH_FEXTRA 34
#define PH_ERROR 35

TEXT_SECTION

.p2align 2
.globl SYM(asmgz_bits_need)
HIDDEN(asmgz_bits_need)
TYPE_FUNC(asmgz_bits_need)
# -----| ensure the decode bit buffer has n bits
SYM(asmgz_bits_need):
    mov x8, x0
    mov w9, w1
.Lbn_loop:
    LDR32 w10, x8, I_BITCNT
    cmp w10, w9
    b.hs .Lbn_ok
    LDR64 x11, x8, I_INLEFT
    cbz x11, .Lbn_need
    LDR64 x12, x8, I_INPTR
    ldrb w13, [x12], #1
    STR64 x12, x8, I_INPTR
    sub x11, x11, #1
    STR64 x11, x8, I_INLEFT
    lsl w13, w13, w10
    LDR32 w14, x8, I_BITBUF
    orr w14, w14, w13
    STR32 w14, x8, I_BITBUF
    add w10, w10, #8
    STR32 w10, x8, I_BITCNT
    b .Lbn_loop
.Lbn_ok:
    mov w0, #0
    ret
.Lbn_need:
    mov w0, #1
    ret
SIZE_FUNC(asmgz_bits_need)

.p2align 2
.globl SYM(asmgz_bits_get)
HIDDEN(asmgz_bits_get)
TYPE_FUNC(asmgz_bits_get)
# -----| read n bits from the decode bit buffer
SYM(asmgz_bits_get):
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
    bl SYM(asmgz_bits_need)
    cbnz w0, .Lbg_need
    LDR32 w2, x19, I_BITBUF
    mov w3, #1
    lsl w3, w3, w20
    sub w3, w3, #1
    and w4, w2, w3
    lsr w2, w2, w20
    STR32 w2, x19, I_BITBUF
    LDR32 w5, x19, I_BITCNT
    sub w5, w5, w20
    STR32 w5, x19, I_BITCNT
    mov w0, w4
    b .Lbg_out
.Lbg_need:
    mov w0, #-1
.Lbg_out:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
SIZE_FUNC(asmgz_bits_get)

.p2align 2
.globl SYM(asmgz_huff_build)
HIDDEN(asmgz_huff_build)
TYPE_FUNC(asmgz_huff_build)
# -----| build a canonical Huffman tree
SYM(asmgz_huff_build):
    sub sp, sp, #96
    stp x19, x20, [sp, #32]
    stp x21, x22, [sp, #48]
    stp x23, x24, [sp, #64]
    stp x29, x30, [sp, #80]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x23, sp
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    mov w24, #0
.Lhb_count:
    cmp w24, w22
    b.hs .Lhb_count_done
    ldrb w4, [x21, x24]
    cmp w4, #15
    b.hi .Lhb_bad
    cbz w4, .Lhb_count_next
    add x5, x19, x4, lsl #1
    ldrh w6, [x5]
    add w6, w6, #1
    strh w6, [x5]
.Lhb_count_next:
    add w24, w24, #1
    b .Lhb_count
.Lhb_count_done:
    strh wzr, [x23]
    mov w4, #0
    mov w24, #1
.Lhb_off:
    cmp w24, #16
    b.hs .Lhb_off_done
    add x5, x19, x24, lsl #1
    sub x5, x5, #2
    ldrh w6, [x5]
    add w4, w4, w6
    strh w4, [x23, x24, lsl #1]
    add w24, w24, #1
    b .Lhb_off
.Lhb_off_done:
    mov w24, #0
.Lhb_fill:
    cmp w24, w22
    b.hs .Lhb_fill_done
    ldrb w4, [x21, x24]
    cbz w4, .Lhb_fill_next
    ldrh w6, [x23, x4, lsl #1]
    add x7, x20, x6, lsl #1
    strh w24, [x7]
    add w6, w6, #1
    strh w6, [x23, x4, lsl #1]
.Lhb_fill_next:
    add w24, w24, #1
    b .Lhb_fill
.Lhb_fill_done:
    mov w4, #1
    mov w24, #1
.Lhb_kraft:
    ldrh w5, [x19, x24, lsl #1]
    lsl w4, w4, #1
    sub w4, w4, w5
    tbnz w4, #31, .Lhb_bad
    add w24, w24, #1
    cmp w24, #16
    b.lo .Lhb_kraft
    mov w0, #0
    b .Lhb_done
.Lhb_bad:
    mov w0, #-1
.Lhb_done:
    ldp x29, x30, [sp, #80]
    ldp x23, x24, [sp, #64]
    ldp x21, x22, [sp, #48]
    ldp x19, x20, [sp, #32]
    add sp, sp, #96
    ret
SIZE_FUNC(asmgz_huff_build)

.p2align 2
.globl SYM(asmgz_tree_incomplete_ok)
HIDDEN(asmgz_tree_incomplete_ok)
TYPE_FUNC(asmgz_tree_incomplete_ok)
# -----| check whether an incomplete Huffman tree is valid
SYM(asmgz_tree_incomplete_ok):
    mov w3, #2
    mov w4, #0
.Ltio_scan:
    ldrh w5, [x0, x3, lsl #1]
    orr w4, w4, w5
    add w3, w3, #1
    cmp w3, #16
    b.lo .Ltio_scan
    cbnz w4, .Ltio_bad
    ldrh w5, [x0, #2]
    cmp w5, #1
    b.eq .Ltio_ok
    cbz w1, .Ltio_bad
    cbnz w5, .Ltio_bad
.Ltio_ok:
    mov w0, #1
    ret
.Ltio_bad:
    mov w0, #0
    ret
SIZE_FUNC(asmgz_tree_incomplete_ok)

.p2align 2
.globl SYM(asmgz_huff_slow)
HIDDEN(asmgz_huff_slow)
TYPE_FUNC(asmgz_huff_slow)
# -----| decode a long Huffman code bit by bit
SYM(asmgz_huff_slow):
    LDR32 w8, x0, I_BITBUF
    LDR32 w9, x0, I_BITCNT
    mov w10, #0
    mov w11, #0
    mov w12, #0
    mov w13, #1
.Lhd_loop:
    cbz w9, .Lhd_need
    and w14, w8, #1
    lsr w8, w8, #1
    sub w9, w9, #1
    lsl w10, w10, #1
    orr w10, w10, w14
    ldrh w14, [x1, x13, lsl #1]
    sub w15, w10, w14
    cmp w15, w11
    b.lt .Lhd_found
    add w12, w12, w14
    add w11, w11, w14
    lsl w11, w11, #1
    add w13, w13, #1
    cmp w13, #15
    b.le .Lhd_loop
    STR32 w8, x0, I_BITBUF
    STR32 w9, x0, I_BITCNT
    mov w0, #-2
    ret
.Lhd_need:
    mov w0, #-1
    ret
.Lhd_found:
    STR32 w8, x0, I_BITBUF
    STR32 w9, x0, I_BITCNT
    sub w10, w10, w11
    add w12, w12, w10
    ldrh w0, [x2, x12, lsl #1]
    ret
SIZE_FUNC(asmgz_huff_slow)

.p2align 2
.globl SYM(asmgz_inflate_init_format)
TYPE_FUNC(asmgz_inflate_init_format)
# -----| initialise a decompressor state with a format
SYM(asmgz_inflate_init_format):
    cbz x0, .Liif_arg
    cmp w1, #2
    b.hi .Liif_arg
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
    bl SYM(asmgz_inflate_reset)
    STR32 w20, x19, I_FORMAT
    mov w0, #0
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.Liif_arg:
    mov w0, #-1
    ret
SIZE_FUNC(asmgz_inflate_init_format)

.p2align 2
.globl SYM(asmgz_huff_lookup)
HIDDEN(asmgz_huff_lookup)
TYPE_FUNC(asmgz_huff_lookup)
# -----| decode one Huffman symbol
SYM(asmgz_huff_lookup):
    sub sp, sp, #64
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x29, x30, [sp, #48]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    LDR32 w8, x19, I_BITCNT
    LDR32 w9, x19, I_BITBUF
.Lhl_fill:
    cmp w8, #15
    b.hs .Lhl_ready
    LDR64 x10, x19, I_INLEFT
    cbz x10, .Lhl_tail
    LDR64 x11, x19, I_INPTR
    ldrb w12, [x11], #1
    STR64 x11, x19, I_INPTR
    sub x10, x10, #1
    STR64 x10, x19, I_INLEFT
    lsl w12, w12, w8
    orr w9, w9, w12
    add w8, w8, #8
    b .Lhl_fill
.Lhl_tail:
    cmp w8, #10
    b.lo .Lhl_slow
.Lhl_ready:
    and w10, w9, #1023
    ldrh w11, [x22, x10, lsl #1]
    cbz w11, .Lhl_slow
    lsr w12, w11, #9
    and w11, w11, #511
    lsr w9, w9, w12
    sub w8, w8, w12
    STR32 w9, x19, I_BITBUF
    STR32 w8, x19, I_BITCNT
    mov w0, w11
    b .Lhl_out
.Lhl_slow:
    STR32 w9, x19, I_BITBUF
    STR32 w8, x19, I_BITCNT
    mov x0, x19
    mov x1, x20
    mov x2, x21
    ldp x29, x30, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    add sp, sp, #64
    b SYM(asmgz_huff_slow)
.Lhl_out:
    ldp x29, x30, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    add sp, sp, #64
    ret
SIZE_FUNC(asmgz_huff_lookup)

.p2align 2
.globl SYM(asmgz_ring_read)
HIDDEN(asmgz_ring_read)
TYPE_FUNC(asmgz_ring_read)
# -----| copy bytes from the history ring buffer
SYM(asmgz_ring_read):
    mov x4, x0
    mov x5, x1
    mov w6, w2
    mov x7, x3
.Lrr_loop:
    cbz x7, .Lrr_done
    mov w8, #32768
    sub w8, w8, w6
    cmp x7, x8
    csel x9, x7, x8, lo
    add x10, x5, x6
    mov x11, x10
    mov x12, x9
.Lrr_qword:
    cmp x12, #8
    b.lo .Lrr_bytes
    ldr x13, [x11], #8
    str x13, [x4], #8
    sub x12, x12, #8
    b .Lrr_qword
.Lrr_bytes:
    cbz x12, .Lrr_next
.Lrr_byte:
    ldrb w13, [x11], #1
    strb w13, [x4], #1
    subs x12, x12, #1
    b.ne .Lrr_byte
.Lrr_next:
    sub x7, x7, x9
    add w6, w6, w9
    and w6, w6, #32767
    cbnz x7, .Lrr_loop
.Lrr_done:
    mov w0, w6
    ret
SIZE_FUNC(asmgz_ring_read)

.p2align 2
.globl SYM(asmgz_ring_write)
HIDDEN(asmgz_ring_write)
TYPE_FUNC(asmgz_ring_write)
# -----| copy bytes into the history ring buffer
SYM(asmgz_ring_write):
    mov x4, x0
    mov w5, w1
    mov x6, x2
    mov x7, x3
.Lrw_loop:
    cbz x7, .Lrw_done
    mov w8, #32768
    sub w8, w8, w5
    cmp x7, x8
    csel x9, x7, x8, lo
    add x10, x4, x5
    mov x11, x6
    mov x12, x9
.Lrw_qword:
    cmp x12, #8
    b.lo .Lrw_bytes
    ldr x13, [x11], #8
    str x13, [x10], #8
    sub x12, x12, #8
    b .Lrw_qword
.Lrw_bytes:
    cbz x12, .Lrw_next
.Lrw_byte:
    ldrb w13, [x11], #1
    strb w13, [x10], #1
    subs x12, x12, #1
    b.ne .Lrw_byte
.Lrw_next:
    add x6, x6, x9
    sub x7, x7, x9
    add w5, w5, w9
    and w5, w5, #32767
    cbnz x7, .Lrw_loop
.Lrw_done:
    mov w0, w5
    ret
SIZE_FUNC(asmgz_ring_write)

.p2align 2
.globl SYM(asmgz_tab_build)
HIDDEN(asmgz_tab_build)
TYPE_FUNC(asmgz_tab_build)
# -----| build an 8-bit Huffman lookup table
SYM(asmgz_tab_build):
    sub sp, sp, #96
    stp x19, x20, [sp, #0]
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x26, [sp, #48]
    stp x27, x28, [sp, #64]
    stp x29, x30, [sp, #80]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    add x9, x19, #2048
    mov x10, x19
.Ltb_zero:
    stp xzr, xzr, [x10, #0]
    stp xzr, xzr, [x10, #16]
    add x10, x10, #32
    cmp x10, x9
    b.lo .Ltb_zero
    mov w23, #0
    mov w24, #0
    mov w25, #1
.Ltb_len:
    cmp w25, #10
    b.hi .Ltb_done
    sub w8, w25, #1
    ldrh w8, [x20, x8, lsl #1]
    add w23, w23, w8
    lsl w23, w23, #1
    ldrh w27, [x20, x25, lsl #1]
    cbz w27, .Ltb_next_len
    mov w26, #0
.Ltb_sym:
    cmp w26, w27
    b.hs .Ltb_next_len
    ldrh w28, [x21, x24, lsl #1]
    lsl w8, w25, #9
    orr w28, w28, w8
    add w8, w23, w26
    and w8, w8, #1023
    rbit w8, w8
    mov w9, #32
    sub w9, w9, w25
    lsr w8, w8, w9
    mov w9, #1
    lsl w9, w9, w25
.Ltb_fill:
    cmp w8, #1024
    b.hs .Ltb_next_sym
    strh w28, [x19, x8, lsl #1]
    add w8, w8, w9
    b .Ltb_fill
.Ltb_next_sym:
    add w26, w26, #1
    add w24, w24, #1
    b .Ltb_sym
.Ltb_next_len:
    add w25, w25, #1
    b .Ltb_len
.Ltb_done:
    ldp x29, x30, [sp, #80]
    ldp x27, x28, [sp, #64]
    ldp x25, x26, [sp, #48]
    ldp x23, x24, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp, #0]
    add sp, sp, #96
    ret
SIZE_FUNC(asmgz_tab_build)

.p2align 2
.globl SYM(asmgz_fixed_lit_build)
HIDDEN(asmgz_fixed_lit_build)
TYPE_FUNC(asmgz_fixed_lit_build)
# -----| build the fixed literal and length table
SYM(asmgz_fixed_lit_build):
    ADD_OFF x4, x0, I_LIT_COUNT
    ADD_OFF x6, x0, I_LIT_SYM
    stp xzr, xzr, [x4]
    stp xzr, xzr, [x4, #16]
    mov w7, #24
    strh w7, [x4, #14]
    mov w7, #152
    strh w7, [x4, #16]
    mov w7, #112
    strh w7, [x4, #18]
    mov w7, #0
.Lfl_a:
    add w8, w7, #256
    strh w8, [x6, x7, lsl #1]
    add w7, w7, #1
    cmp w7, #24
    b.lo .Lfl_a
    mov w7, #24
    mov w8, #0
.Lfl_b:
    strh w8, [x6, x7, lsl #1]
    add w7, w7, #1
    add w8, w8, #1
    cmp w7, #168
    b.lo .Lfl_b
    mov w7, #168
    mov w8, #280
.Lfl_c:
    strh w8, [x6, x7, lsl #1]
    add w7, w7, #1
    add w8, w8, #1
    cmp w7, #176
    b.lo .Lfl_c
    mov w7, #176
    mov w8, #144
.Lfl_d:
    strh w8, [x6, x7, lsl #1]
    add w7, w7, #1
    add w8, w8, #1
    cmp w7, #288
    b.lo .Lfl_d
    ret
SIZE_FUNC(asmgz_fixed_lit_build)

.p2align 2
.globl SYM(asmgz_fixed_dist_build)
HIDDEN(asmgz_fixed_dist_build)
TYPE_FUNC(asmgz_fixed_dist_build)
# -----| build the fixed distance table
SYM(asmgz_fixed_dist_build):
    ADD_OFF x4, x0, I_DIST_COUNT
    ADD_OFF x6, x0, I_DIST_SYM
    stp xzr, xzr, [x4]
    stp xzr, xzr, [x4, #16]
    mov w7, #32
    strh w7, [x4, #10]
    mov w7, #0
.Lfd_loop:
    strh w7, [x6, x7, lsl #1]
    add w7, w7, #1
    cmp w7, #32
    b.lo .Lfd_loop
    ret
SIZE_FUNC(asmgz_fixed_dist_build)

.p2align 2
.globl SYM(asmgz_inflate_init)
TYPE_FUNC(asmgz_inflate_init)
# -----| initialise a decompressor state
SYM(asmgz_inflate_init):
    mov w1, #0
    b SYM(asmgz_inflate_init_format)
SIZE_FUNC(asmgz_inflate_init)

.p2align 2
.globl SYM(asmgz_inflate_reset)
TYPE_FUNC(asmgz_inflate_reset)
# -----| reset a decompressor state
SYM(asmgz_inflate_reset):
    cbz x0, .Lir_arg
    mov x1, x0
    mov x2, x1
    add x2, x2, #112
.Lir_zero:
    stp xzr, xzr, [x1], #16
    cmp x1, x2
    b.lo .Lir_zero
    mov w3, #-1
    STR32 w3, x0, I_CRC
    STR32 wzr, x0, I_FORMAT
    mov w0, #0
    ret
.Lir_arg:
    mov w0, #-1
    ret
SIZE_FUNC(asmgz_inflate_reset)

.p2align 2
.globl SYM(asmgz_inflate)
TYPE_FUNC(asmgz_inflate)
# -----| decompress one gzip, zlib, or raw DEFLATE stream
SYM(asmgz_inflate):
    stp x29, x30, [sp, #-176]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    str x1, [sp, #128]
    str x2, [sp, #136]
    str x3, [sp, #144]
    str x4, [sp, #152]
    mov x19, x0
    cbz x19, .Linf_err_arg
    ldr x5, [x1]
    STR64 x5, x19, I_INPTR
    ldr x5, [x2]
    STR64 x5, x19, I_INLEFT
    ldr x5, [x3]
    STR64 x5, x19, I_OUTPTR
    ldr x5, [x4]
    STR64 x5, x19, I_OUTLEFT
    LDR64 x5, x19, I_OUTPTR
    str x5, [sp, #160]
    LOAD_ADDR x20, asmgz_crc_tab
.Linf_dispatch:
    LDR32 w0, x19, I_PHASE
    cmp w0, #PH_ERROR
    b.hi .Linf_err_state
    LOAD_ADDR x1, asmgz_inflate_jt
    ldrsw x2, [x1, x0, lsl #2]
    add x1, x1, x2
    br x1
.Lphi_id1:
    LDR32 w0, x19, I_FORMAT
    cmp w0, #FMT_ZLIB
    b.eq .Lphi_zstart
    cmp w0, #FMT_RAW
    b.eq .Lphi_raw_start
    mov w0, #-1
    STR32 w0, x19, I_CRC
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    cmp w0, #0x1f
    b.ne .Linf_err_header
    mov w1, w0
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    mov w1, #PH_ID2
    STR32 w1, x19, I_PHASE
.Lphi_id2:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    cmp w0, #0x8b
    b.ne .Linf_err_header
    mov w1, w0
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    mov w1, #PH_CM
    STR32 w1, x19, I_PHASE
.Lphi_cm:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    cmp w0, #8
    b.ne .Linf_err_header
    mov w1, w0
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    mov w1, #PH_FLG
    STR32 w1, x19, I_PHASE
.Lphi_flg:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w25, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    mov w1, w25
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    tst w25, #0xE0
    b.ne .Linf_err_header
    STR32 w25, x19, I_FLAGS
    mov w1, #6
    STR32 w1, x19, I_HDR_LEFT
    mov w1, #PH_SKIP
    STR32 w1, x19, I_PHASE
.Lphi_skip:
    LDR32 w25, x19, I_HDR_LEFT
.Lskip_loop:
    cbz w25, .Lskip_done
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Lskip_need
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    sub w25, w25, #1
    STR32 w25, x19, I_HDR_LEFT
    mov w1, w0
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    b .Lskip_loop
.Lskip_need:
    STR32 w25, x19, I_HDR_LEFT
    b .Linf_need_in
.Lskip_done:
    LDR32 w1, x19, I_FLAGS
    tst w1, #0x04
    b.eq .Lskip_no_fextra
    mov w0, #2
    STR32 w0, x19, I_HDR_LEFT
    mov w0, #PH_FEXTRA
    STR32 w0, x19, I_PHASE
    b .Lphi_fextra
.Lskip_no_fextra:
    tst w1, #0x08
    b.ne .Lphi_fname
    tst w1, #0x10
    b.ne .Lphi_comment
    tst w1, #0x02
    b.ne .Lphi_fhcrc_lo
    b .Lheader_done
.Lphi_fextra:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w25, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    mov w1, w25
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    LDR32 w2, x19, I_HDR_LEFT
    cmp w2, #2
    b.ne .Lfe_hi
    STR32 w25, x19, I_AUX
    mov w0, #1
    STR32 w0, x19, I_HDR_LEFT
    b .Lphi_fextra
.Lfe_hi:
    lsl w1, w25, #8
    LDR32 w0, x19, I_AUX
    orr w1, w1, w0
    STR32 w1, x19, I_HDR_LEFT
    LDR32 w1, x19, I_FLAGS
    bic w1, w1, #0x04
    STR32 w1, x19, I_FLAGS
    mov w0, #PH_SKIP
    STR32 w0, x19, I_PHASE
    b .Lphi_skip
.Lphi_fname:
    mov w1, #PH_FNAME
    STR32 w1, x19, I_PHASE
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w25, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    mov w1, w25
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    cbnz w25, .Lphi_fname
    LDR32 w1, x19, I_FLAGS
    tst w1, #0x10
    b.ne .Lphi_comment
    tst w1, #0x02
    b.ne .Lphi_fhcrc_lo
    b .Lheader_done
.Lphi_comment:
    mov w1, #PH_COMMENT
    STR32 w1, x19, I_PHASE
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w25, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    mov w1, w25
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_crc_byte)
    STR32 w0, x19, I_CRC
    cbnz w25, .Lphi_comment
    LDR32 w1, x19, I_FLAGS
    tst w1, #0x02
    b.ne .Lphi_fhcrc_lo
    b .Lheader_done
.Lphi_fhcrc_lo:
    mov w1, #PH_FHCRC_LO
    STR32 w1, x19, I_PHASE
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    STR32 w0, x19, I_AUX
    mov w1, #PH_FHCRC_HI
    STR32 w1, x19, I_PHASE
.Lphi_fhcrc_hi:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    lsl w0, w0, #8
    LDR32 w1, x19, I_AUX
    orr w0, w0, w1
    LDR32 w1, x19, I_CRC
    mvn w1, w1
    and w1, w1, #0xffff
    cmp w0, w1
    b.ne .Linf_err_header
    b .Lheader_done
.Lphi_raw_start:
    b .Linf_begin
.Lphi_zstart:
    mov w0, #2
    STR32 w0, x19, I_HDR_LEFT
    mov w0, #PH_ZHEADER
    STR32 w0, x19, I_PHASE
.Lphi_zheader:
    LDR64 x1, x19, I_INLEFT
    cbz x1, .Linf_need_in
    LDR64 x2, x19, I_INPTR
    ldrb w0, [x2], #1
    STR64 x2, x19, I_INPTR
    sub x1, x1, #1
    STR64 x1, x19, I_INLEFT
    LDR32 w2, x19, I_HDR_LEFT
    sub w2, w2, #1
    STR32 w2, x19, I_HDR_LEFT
    cbz w2, .Lzh_second
    STR32 w0, x19, I_AUX
    b .Lphi_zheader
.Lzh_second:
    LDR32 w1, x19, I_AUX
    and w2, w1, #0x0f
    cmp w2, #8
    b.ne .Linf_err_header
    cmp w1, #0x78
    b.hi .Linf_err_header
    tst w0, #0x20
    b.ne .Linf_err_unsupported
    lsl w2, w1, #8
    orr w2, w2, w0
    mov w3, #31
    udiv w4, w2, w3
    msub w2, w4, w3, w2
    cbnz w2, .Linf_err_header
    mov w0, #1
    STR32 w0, x19, I_CRC
    b .Linf_begin
.Linf_begin:
    STR32 wzr, x19, I_TOTAL_OUT
    STR32 wzr, x19, I_WPOS
    STR32 wzr, x19, I_BITBUF
    STR32 wzr, x19, I_BITCNT
    mov w0, #PH_BLOCK
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch
.Lheader_done:
    bl SYM(asmgz_cpu_pclmul)
    lsl w0, w0, #8
    LDR32 w1, x19, I_FLAGS
    orr w1, w1, w0
    STR32 w1, x19, I_FLAGS
    mov w0, #-1
    STR32 w0, x19, I_CRC
    b .Linf_begin
.Lphi_block:
    mov x0, x19
    mov w1, #3
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    and w1, w0, #1
    STR32 w1, x19, I_BFINAL
    lsr w0, w0, #1
    cbz w0, .Lphi_st_align
    cmp w0, #1
    b.eq .Lphi_fixed_build
    cmp w0, #2
    b.eq .Lphi_dyn_hlit
    b .Linf_err_format
.Lphi_st_align:
    LDR32 w1, x19, I_BITCNT
    and w1, w1, #7
    LDR32 w0, x19, I_BITBUF
    lsr w0, w0, w1
    STR32 w0, x19, I_BITBUF
    LDR32 w2, x19, I_BITCNT
    sub w2, w2, w1
    STR32 w2, x19, I_BITCNT
    mov w0, #PH_ST_LEN
    STR32 w0, x19, I_PHASE
.Lphi_st_len:
    mov x0, x19
    mov w1, #16
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    STR32 w0, x19, I_MATCH_LEN
    mov w1, #PH_ST_NLEN
    STR32 w1, x19, I_PHASE
.Lphi_st_nlen:
    mov x0, x19
    mov w1, #16
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w1, x19, I_MATCH_LEN
    mvn w2, w1
    and w2, w2, #0xffff
    cmp w0, w2
    b.ne .Linf_err_format
    mov w0, #PH_ST_COPY
    STR32 w0, x19, I_PHASE
.Lphi_st_copy:
.Lst_copy_loop:
    LDR32 w0, x19, I_MATCH_LEN
    cbz w0, .Lst_copy_done
    LDR64 x1, x19, I_OUTLEFT
    cbz x1, .Linf_need_out
    LDR64 x2, x19, I_INLEFT
    cbz x2, .Linf_need_in
    LDR32 w25, x19, I_MATCH_LEN
    LDR64 x26, x19, I_INLEFT
    cmp x26, x25
    csel x25, x26, x25, lo
    LDR64 x27, x19, I_OUTLEFT
    cmp x27, x25
    csel x25, x27, x25, lo
    str x25, [sp, #96]
    LDR32 w3, x19, I_FORMAT
    cbnz w3, .Lst_crc_skip
    LDR64 x1, x19, I_INPTR
    mov x2, x25
    LDR32 w0, x19, I_CRC
    LDR32 w3, x19, I_FLAGS
    tst w3, #0x100
    b.ne 1f
    bl SYM(asmgz_crc_raw)
    b 2f
1:
    bl SYM(asmgz_crc_pclmul)
2:
    STR32 w0, x19, I_CRC
.Lst_crc_skip:
    LDR64 x1, x19, I_INPTR
    LDR64 x2, x19, I_OUTPTR
    mov x5, x1
    mov x6, x2
    mov x7, x25
.Lst_copy8:
    cmp x7, #8
    b.lo .Lst_copy_bytes
    ldr x8, [x5], #8
    str x8, [x6], #8
    sub x7, x7, #8
    b .Lst_copy8
.Lst_copy_bytes:
    cbz x7, .Lst_copy_done_mem
.Lst_copy_byte:
    ldrb w8, [x5], #1
    strb w8, [x6], #1
    subs x7, x7, #1
    b.ne .Lst_copy_byte
.Lst_copy_done_mem:
    LDR64 x5, x19, I_INPTR
    add x8, x5, x25
    STR64 x8, x19, I_INPTR
    LDR64 x8, x19, I_INLEFT
    sub x8, x8, x25
    STR64 x8, x19, I_INLEFT
    LDR64 x8, x19, I_OUTPTR
    add x8, x8, x25
    STR64 x8, x19, I_OUTPTR
    LDR64 x8, x19, I_OUTLEFT
    sub x8, x8, x25
    STR64 x8, x19, I_OUTLEFT
    ADD_OFF x12, x19, I_WINDOW
    LDR32 w6, x19, I_WPOS
    mov x4, x25
.Lst_win_loop:
    mov w8, #32768
    sub w8, w8, w6
    cmp x4, x8
    csel x9, x4, x8, lo
    add x10, x12, x6
    mov x11, x5
    mov x13, x9
.Lst_win8:
    cmp x13, #8
    b.lo .Lst_win_bytes
    ldr x14, [x11], #8
    str x14, [x10], #8
    sub x13, x13, #8
    b .Lst_win8
.Lst_win_bytes:
    cbz x13, .Lst_win_next
.Lst_win_byte:
    ldrb w14, [x11], #1
    strb w14, [x10], #1
    subs x13, x13, #1
    b.ne .Lst_win_byte
.Lst_win_next:
    add x5, x5, x9
    sub x4, x4, x9
    add w6, w6, w9
    and w6, w6, #32767
    cbnz x4, .Lst_win_loop
    STR32 w6, x19, I_WPOS
    ldr x4, [sp, #96]
    LDR32 w0, x19, I_TOTAL_OUT
    add w0, w0, w4
    STR32 w0, x19, I_TOTAL_OUT
    LDR32 w0, x19, I_MATCH_LEN
    sub w0, w0, w4
    STR32 w0, x19, I_MATCH_LEN
    LDR32 w0, x19, I_WINDOW_FILLED
    add w0, w0, w4
    cmp w0, #32768
    b.ls 3f
    mov w0, #32768
3:
    STR32 w0, x19, I_WINDOW_FILLED
    b .Lst_copy_loop
.Lst_copy_done:
    LDR32 w0, x19, I_BFINAL
    cbnz w0, .Lphi_tr_align
    mov w0, #PH_BLOCK
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch

.Lphi_fixed_build:
    mov x0, x19
    bl SYM(asmgz_fixed_lit_build)
    ADD_OFF x0, x19, I_LIT_TAB
    ADD_OFF x1, x19, I_LIT_COUNT
    ADD_OFF x2, x19, I_LIT_SYM
    bl SYM(asmgz_tab_build)
    mov x0, x19
    bl SYM(asmgz_fixed_dist_build)
    ADD_OFF x0, x19, I_DIST_TAB
    ADD_OFF x1, x19, I_DIST_COUNT
    ADD_OFF x2, x19, I_DIST_SYM
    bl SYM(asmgz_tab_build)
    mov w0, #PH_DECODE_SYM
    STR32 w0, x19, I_PHASE
    b .Ldecode_loop
.Lphi_dyn_hlit:
    mov w1, #PH_DYN_HLIT
    STR32 w1, x19, I_PHASE
    mov x0, x19
    mov w1, #5
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    add w0, w0, #257
    cmp w0, #286
    b.hi .Linf_err_format
    STR32 w0, x19, I_DYN_HLIT
    mov w1, #PH_DYN_HDIST
    STR32 w1, x19, I_PHASE
.Lphi_dyn_hdist:
    mov x0, x19
    mov w1, #5
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    add w0, w0, #1
    STR32 w0, x19, I_DYN_HDIST
    mov w1, #PH_DYN_HCLEN
    STR32 w1, x19, I_PHASE
.Lphi_dyn_hclen:
    mov x0, x19
    mov w1, #4
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    add w0, w0, #4
    STR32 w0, x19, I_DYN_HCLEN
    ADD_OFF x1, x19, I_LENS
    mov w2, #19
.Ldyn_clr:
    strb wzr, [x1], #1
    subs w2, w2, #1
    b.ne .Ldyn_clr
    STR32 wzr, x19, I_AUX
    mov w0, #PH_DYN_CLEN
    STR32 w0, x19, I_PHASE
.Lphi_dyn_clen:
    LDR32 w25, x19, I_AUX
    LDR32 w26, x19, I_DYN_HCLEN
    cmp w25, w26
    b.hs .Ldyn_clen_done
    mov x0, x19
    mov w1, #3
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w25, x19, I_AUX
    LOAD_ADDR x2, asmgz_cl_order
    ldrb w2, [x2, x25]
    ADD_OFF x3, x19, I_LENS
    strb w0, [x3, x2]
    add w25, w25, #1
    STR32 w25, x19, I_AUX
    b .Lphi_dyn_clen
.Ldyn_clen_done:
    ADD_OFF x0, x19, I_DIST_COUNT
    ADD_OFF x1, x19, I_DIST_SYM
    ADD_OFF x2, x19, I_LENS
    mov w3, #19
    bl SYM(asmgz_huff_build)
    cbnz w0, .Linf_err_format
    ADD_OFF x0, x19, I_CL_TAB
    ADD_OFF x1, x19, I_DIST_COUNT
    ADD_OFF x2, x19, I_DIST_SYM
    bl SYM(asmgz_tab_build)
    LDR32 w0, x19, I_DYN_HLIT
    LDR32 w1, x19, I_DYN_HDIST
    add w0, w0, w1
    STR32 w0, x19, I_LENS_TOTAL
    STR32 wzr, x19, I_LENS_POS
    mov w0, #PH_DYN_LENS
    STR32 w0, x19, I_PHASE
.Lphi_dyn_lens:
    LDR32 w0, x19, I_LENS_POS
    LDR32 w1, x19, I_LENS_TOTAL
    cmp w0, w1
    b.hs .Lphi_dyn_build_lit
    mov x0, x19
    ADD_OFF x1, x19, I_DIST_COUNT
    ADD_OFF x2, x19, I_DIST_SYM
    ADD_OFF x3, x19, I_CL_TAB
    bl SYM(asmgz_huff_lookup)
    cmp w0, #-1
    b.eq .Linf_need_in
    cmp w0, #0
    b.lt .Linf_err_format
    cmp w0, #15
    b.ls .Ldyn_len_literal
    cmp w0, #18
    b.hi .Linf_err_format
    STR32 w0, x19, I_CUR_SYM
    mov w0, #PH_DYN_LENS_REP
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch
.Ldyn_len_literal:
    LDR32 w1, x19, I_LENS_POS
    ADD_OFF x2, x19, I_LENS
    strb w0, [x2, x1]
    add w1, w1, #1
    STR32 w1, x19, I_LENS_POS
    b .Lphi_dyn_lens
.Lphi_dyn_lens_rep:
    LDR32 w25, x19, I_CUR_SYM
    mov w1, #3
    cmp w25, #16
    b.eq .Lrep_16
    cmp w25, #17
    b.eq .Lrep_read
    mov w1, #7
    b .Lrep_read
.Lrep_16:
    mov w1, #2
.Lrep_read:
    mov x0, x19
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w25, x19, I_CUR_SYM
    cmp w25, #16
    b.eq .Lrep_16_count
    cmp w25, #17
    b.eq .Lrep_17_count
    add w0, w0, #11
    mov w2, #0
    b .Lrep_have
.Lrep_16_count:
    add w0, w0, #3
    LDR32 w1, x19, I_LENS_POS
    cbz w1, .Linf_err_format
    sub w1, w1, #1
    ADD_OFF x2, x19, I_LENS
    ldrb w2, [x2, x1]
    b .Lrep_have
.Lrep_17_count:
    add w0, w0, #3
    mov w2, #0
.Lrep_have:
    LDR32 w3, x19, I_LENS_POS
    add w4, w3, w0
    LDR32 w5, x19, I_LENS_TOTAL
    cmp w4, w5
    b.hi .Linf_err_format
    ADD_OFF x6, x19, I_LENS
    add x6, x6, x3
    mov w7, w0
.Lrep_fill:
    cbz w7, .Lrep_done
    strb w2, [x6], #1
    sub w7, w7, #1
    b .Lrep_fill
.Lrep_done:
    STR32 w4, x19, I_LENS_POS
    mov w0, #PH_DYN_LENS
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch
.Lphi_dyn_build_lit:
    ADD_OFF x0, x19, I_LIT_COUNT
    ADD_OFF x1, x19, I_LIT_SYM
    ADD_OFF x2, x19, I_LENS
    LDR32 w3, x19, I_DYN_HLIT
    bl SYM(asmgz_huff_build)
    cmp w0, #0
    b.lt .Linf_err_format
    cbz w0, .Llit_tree_ok
    ADD_OFF x0, x19, I_LIT_COUNT
    mov w1, #0
    bl SYM(asmgz_tree_incomplete_ok)
    cbz w0, .Linf_err_format
.Llit_tree_ok:
    ADD_OFF x0, x19, I_LIT_TAB
    ADD_OFF x1, x19, I_LIT_COUNT
    ADD_OFF x2, x19, I_LIT_SYM
    bl SYM(asmgz_tab_build)
    mov w0, #PH_DYN_BUILD_DIST
    STR32 w0, x19, I_PHASE
.Lphi_dyn_build_dist:
    ADD_OFF x0, x19, I_DIST_COUNT
    ADD_OFF x1, x19, I_DIST_SYM
    ADD_OFF x2, x19, I_LENS
    LDR32 w4, x19, I_DYN_HLIT
    add x2, x2, x4
    LDR32 w3, x19, I_DYN_HDIST
    bl SYM(asmgz_huff_build)
    cmp w0, #0
    b.lt .Linf_err_format
    cbz w0, .Ldist_build_ok
    ADD_OFF x0, x19, I_DIST_COUNT
    mov w1, #1
    bl SYM(asmgz_tree_incomplete_ok)
    cbz w0, .Linf_err_format
.Ldist_build_ok:
    ADD_OFF x0, x19, I_DIST_TAB
    ADD_OFF x1, x19, I_DIST_COUNT
    ADD_OFF x2, x19, I_DIST_SYM
    bl SYM(asmgz_tab_build)
    mov w0, #PH_DECODE_SYM
    STR32 w0, x19, I_PHASE
    b .Ldecode_loop
.Lphi_decode_sym:
    mov w0, #PH_DECODE_SYM
    STR32 w0, x19, I_PHASE
.Ldecode_loop:
    LDR32 w25, x19, I_BITBUF
    LDR32 w26, x19, I_BITCNT
    LDR64 x21, x19, I_INPTR
    LDR64 x22, x19, I_INLEFT
    LDR64 x23, x19, I_OUTPTR
    LDR64 x24, x19, I_OUTLEFT
    LDR32 w27, x19, I_WPOS
    LDR32 w28, x19, I_WINDOW_FILLED
    LDR32 w8, x19, I_TOTAL_OUT
    ADD_OFF x15, x19, I_LIT_TAB
    ADD_OFF x17, x19, I_DIST_TAB
    ADD_OFF x14, x19, I_WINDOW
    mov x13, x23
.Lfast_loop:
    cmp w26, #15
    b.hs .Lfast_have
    cmp x22, #2
    b.lo .Lfast_fill
    ldrh w10, [x21]
    add x21, x21, #2
    sub x22, x22, #2
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #16
    b .Lfast_have
.Lfast_fill:
    cbnz x22, .Lfast_fill_have
    LDR32 w10, x19, I_FORMAT
    cmp w10, #FMT_RAW
    b.eq .Lfast_slow
    b .Lfast_need_in
.Lfast_fill_have:
    ldrb w10, [x21], #1
    sub x22, x22, #1
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #8
    cmp w26, #15
    b.lo .Lfast_fill
.Lfast_have:
    and w10, w25, #1023
    ldrh w11, [x15, x10, lsl #1]
    cbz w11, .Lfast_slow
    mov w10, w11
    and w10, w10, #511
    lsr w11, w11, #9
    lsr w25, w25, w11
    sub w26, w26, w11
    cmp w10, #256
    b.hs .Lfast_match
    cbz x24, .Lfast_need_out
    strb w10, [x23], #1
    sub x24, x24, #1
    add w8, w8, #1
    b .Lfast_loop
.Lfast_match:
    cmp w10, #285
    b.hi .Lfast_sym_slow
    cmp w10, #256
    b.eq .Lfast_sym_slow
    str w10, [sp, #100]
    sub w9, w10, #257
    LOAD_ADDR x11, asmgz_len_base
    ldrh w12, [x11, x9, lsl #1]
    LOAD_ADDR x11, asmgz_len_ebits
    ldrb w11, [x11, x9]
    mov w9, w12
    cbz w11, .Lfm_len_no_extra
    mov w12, w11
.Lfm_len_refill:
    cmp w26, w12
    b.hs .Lfm_len_refilled
    cmp x22, #2
    b.lo .Lfm_len_rbyte
    ldrh w10, [x21]
    add x21, x21, #2
    sub x22, x22, #2
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #16
    b .Lfm_len_refill
.Lfm_len_rbyte:
    cbz x22, .Lfm_fb_len_extra
    ldrb w10, [x21], #1
    sub x22, x22, #1
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #8
    b .Lfm_len_refill
.Lfm_len_refilled:
    mov w10, #1
    lsl w10, w10, w12
    sub w10, w10, #1
    and w10, w10, w25
    lsr w25, w25, w12
    sub w26, w26, w12
    add w10, w10, w9
    b .Lfm_len_have
.Lfm_len_no_extra:
    mov w10, w9
.Lfm_len_have:
    str w10, [sp, #96]
    mov w12, #15
.Lfm_dist_refill:
    cmp w26, w12
    b.hs .Lfm_dist_ready
    cmp x22, #2
    b.lo .Lfm_dist_rbyte
    ldrh w10, [x21]
    add x21, x21, #2
    sub x22, x22, #2
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #16
    b .Lfm_dist_refill
.Lfm_dist_rbyte:
    cbz x22, .Lfm_fb_dist_sym
    ldrb w10, [x21], #1
    sub x22, x22, #1
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #8
    b .Lfm_dist_refill
.Lfm_dist_ready:
    and w10, w25, #1023
    ldrh w11, [x17, x10, lsl #1]
    cbz w11, .Lfm_fb_dist_sym
    mov w10, w11
    and w10, w10, #511
    lsr w11, w11, #9
    lsr w25, w25, w11
    sub w26, w26, w11
    cmp w10, #29
    b.hi .Lfm_err_format
    str w10, [sp, #104]
    LOAD_ADDR x11, asmgz_dist_base
    ldrh w12, [x11, x10, lsl #1]
    LOAD_ADDR x11, asmgz_dist_ebits
    ldrb w11, [x11, x10]
    mov w9, w12
    cbz w11, .Lfm_dist_no_extra
    mov w12, w11
.Lfm_dextra_refill:
    cmp w26, w12
    b.hs .Lfm_dextra_refilled
    cmp x22, #2
    b.lo .Lfm_dextra_rbyte
    ldrh w10, [x21]
    add x21, x21, #2
    sub x22, x22, #2
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #16
    b .Lfm_dextra_refill
.Lfm_dextra_rbyte:
    cbz x22, .Lfm_fb_dist_extra
    ldrb w10, [x21], #1
    sub x22, x22, #1
    lsl w10, w10, w26
    orr w25, w25, w10
    add w26, w26, #8
    b .Lfm_dextra_refill
.Lfm_dextra_refilled:
    mov w10, #1
    lsl w10, w10, w12
    sub w10, w10, #1
    and w10, w10, w25
    lsr w25, w25, w12
    sub w26, w26, w12
    add w10, w10, w9
    b .Lfm_dist_have
.Lfm_dist_no_extra:
    mov w10, w9
.Lfm_dist_have:
    cbz w10, .Lfm_err_format
    cmp w10, #32768
    b.hi .Lfm_err_format
    sub x9, x23, x13
    mov w11, w28
    add x11, x9, x11
    mov w12, w10
    cmp x12, x11
    b.hi .Lfm_err_format
    str w10, [sp, #108]
    ldr w11, [sp, #96]
    cmp x11, x24
    b.hi .Lfm_fb_copy_match
    sub x9, x23, x13
    ldr w10, [sp, #108]
    cmp x10, x9
    b.ls .Lfm_copy_output
    sub x11, x10, x9
    mov w12, w27
    sub w12, w12, w11
    and w12, w12, #32767
    str w12, [sp, #116]
    ldr w12, [sp, #96]
    cmp x11, x12
    csel x11, x11, x12, lo
    str w11, [sp, #112]
    ldr w12, [sp, #96]
    sub w12, w12, w11
    str w12, [sp, #120]
.Lfm_wloop:
    ldr w11, [sp, #112]
    cbz w11, .Lfm_wdone
    ldr w12, [sp, #116]
    ldrb w10, [x14, x12]
    strb w10, [x23], #1
    add w12, w12, #1
    and w12, w12, #32767
    str w12, [sp, #116]
    sub w11, w11, #1
    str w11, [sp, #112]
    b .Lfm_wloop
.Lfm_wdone:
    ldr w12, [sp, #120]
    cbz w12, .Lfm_match_done
    ldr w10, [sp, #108]
    sub x16, x23, x10
    b .Lfm_copy_start
.Lfm_copy_output:
    ldr w12, [sp, #96]
    ldr w10, [sp, #108]
    sub x16, x23, x10
.Lfm_copy_start:
    ldr w10, [sp, #108]
    cmp w10, #8
    b.lo .Lfm_cp_small_dist
    cmp x12, #8
    b.lo .Lfm_cp_tail_fast
.Lfm_cp_qword:
    ldr x9, [x16]
    str x9, [x23]
    add x16, x16, #8
    add x23, x23, #8
    sub x12, x12, #8
    cmp x12, #8
    b.hs .Lfm_cp_qword
.Lfm_cp_tail_fast:
    cbz x12, .Lfm_match_done
    cmp x12, #4
    b.lo .Lfm_cp_f2
    ldr w11, [x16]
    str w11, [x23]
    add x16, x16, #4
    add x23, x23, #4
    sub x12, x12, #4
.Lfm_cp_f2:
    cbz x12, .Lfm_match_done
    cmp x12, #2
    b.lo .Lfm_cp_f1
    ldrh w11, [x16]
    strh w11, [x23]
    add x16, x16, #2
    add x23, x23, #2
    sub x12, x12, #2
.Lfm_cp_f1:
    cbz x12, .Lfm_match_done
    ldrb w11, [x16]
    strb w11, [x23], #1
    b .Lfm_match_done
.Lfm_cp_small_dist:
    cmp w10, #4
    b.lo .Lfm_cp_byte
    cmp x12, #4
    b.lo .Lfm_cp_byte
.Lfm_cp_dword:
    ldr w11, [x16]
    str w11, [x23]
    add x16, x16, #4
    add x23, x23, #4
    sub x12, x12, #4
    cmp x12, #4
    b.hs .Lfm_cp_dword
.Lfm_cp_byte:
    cbz x12, .Lfm_match_done
.Lfm_cp_byte_loop:
    ldrb w11, [x16], #1
    strb w11, [x23], #1
    subs x12, x12, #1
    b.ne .Lfm_cp_byte_loop
.Lfm_match_done:
    ldr w9, [sp, #96]
    sub x24, x24, x9
    add w8, w8, w9
    b .Lfast_loop
.Lfm_fb_len_extra:
    ldr w10, [sp, #100]
    STR32 w10, x19, I_CUR_SYM
    mov w10, #PH_LEN_EXTRA
    STR32 w10, x19, I_PHASE
    bl .Lfast_sync
    b .Linf_dispatch
.Lfm_fb_dist_sym:
    ldr w10, [sp, #96]
    STR32 w10, x19, I_MATCH_LEN
    mov w10, #PH_DIST_SYM
    STR32 w10, x19, I_PHASE
    bl .Lfast_sync
    b .Linf_dispatch
.Lfm_fb_dist_extra:
    ldr w10, [sp, #96]
    STR32 w10, x19, I_MATCH_LEN
    ldr w10, [sp, #104]
    STR32 w10, x19, I_CUR_SYM
    mov w10, #PH_DIST_EXTRA
    STR32 w10, x19, I_PHASE
    bl .Lfast_sync
    b .Linf_dispatch
.Lfm_fb_copy_match:
    ldr w10, [sp, #96]
    STR32 w10, x19, I_MATCH_LEN
    ldr w10, [sp, #108]
    STR32 w10, x19, I_MATCH_DIST
    mov w10, #PH_COPY_MATCH
    STR32 w10, x19, I_PHASE
    bl .Lfast_sync
    b .Linf_dispatch
.Lfm_err_format:
    bl .Lfast_sync
    b .Linf_err_format
.Lfast_sym_slow:
    STR32 w10, x19, I_CUR_SYM
    bl .Lfast_sync
    LDR32 w0, x19, I_CUR_SYM
    mov w10, #PH_DECODE_SYM
    STR32 w10, x19, I_PHASE
    b .Ldecode_nonlit
.Lfast_sync:
    str x30, [sp, #168]
    STR32 w25, x19, I_BITBUF
    STR32 w26, x19, I_BITCNT
    STR64 x21, x19, I_INPTR
    STR64 x22, x19, I_INLEFT
    STR64 x23, x19, I_OUTPTR
    STR64 x24, x19, I_OUTLEFT
    STR32 w8, x19, I_TOTAL_OUT
    sub x9, x23, x13
    cbz x9, .Lfsync_win_done
    cmp x9, #32768
    b.lo .Lfsync_win_partial
    sub x10, x23, #32768
    mov x16, x14
    mov w17, #4096
.Lfsync_full_loop:
    ldr x12, [x10], #8
    str x12, [x16], #8
    subs w17, w17, #1
    b.ne .Lfsync_full_loop
    mov w27, #0
    mov w28, #32768
    b .Lfsync_win_done
.Lfsync_win_partial:
    mov x10, x13
    mov w11, w27
    mov x16, x9
.Lfsync_win_loop:
    cbz x16, .Lfsync_win_partial_done
    mov w12, #32768
    sub w12, w12, w11
    cmp x16, x12
    csel x12, x16, x12, lo
    add x17, x14, x11
    mov x0, x12
.Lfsync_copy_q:
    cmp x0, #8
    b.lo .Lfsync_copy_tail
    ldr x1, [x10]
    str x1, [x17]
    add x10, x10, #8
    add x17, x17, #8
    sub x0, x0, #8
    b .Lfsync_copy_q
.Lfsync_copy_tail:
    cbz x0, .Lfsync_copy_done
.Lfsync_copy_tail_loop:
    ldrb w1, [x10], #1
    strb w1, [x17], #1
    subs x0, x0, #1
    b.ne .Lfsync_copy_tail_loop
.Lfsync_copy_done:
    sub x16, x16, x12
    add w11, w11, w12
    and w11, w11, #32767
    b .Lfsync_win_loop
.Lfsync_win_partial_done:
    mov w27, w11
    LDR64 x9, x19, I_OUTPTR
    sub x9, x9, x13
    mov w12, w28
    add x9, x9, x12
    mov w12, #32768
    cmp x9, x12
    csel x9, x9, x12, lo
    mov w28, w9
.Lfsync_win_done:
    LDR32 w9, x19, I_FORMAT
    cbnz w9, .Lfsync_crc_done
    LDR64 x2, x19, I_OUTPTR
    sub x2, x2, x13
    cbz x2, .Lfsync_crc_done
    mov x1, x13
    LDR32 w0, x19, I_CRC
    LDR32 w9, x19, I_FLAGS
    tst w9, #0x100
    b.ne .Lfsync_crc_pclmul
    bl SYM(asmgz_crc_raw)
    b .Lfsync_crc_store
.Lfsync_crc_pclmul:
    bl SYM(asmgz_crc_pclmul)
.Lfsync_crc_store:
    STR32 w0, x19, I_CRC
.Lfsync_crc_done:
    STR32 w27, x19, I_WPOS
    STR32 w28, x19, I_WINDOW_FILLED
    ldr x30, [sp, #168]
    ret
.Lfast_need_in:
    bl .Lfast_sync
    b .Linf_need_in
.Lfast_need_out:
    STR32 w10, x19, I_CUR_SYM
    bl .Lfast_sync
    mov w0, #PH_EMIT_LIT
    STR32 w0, x19, I_PHASE
    b .Linf_need_out
.Lfast_slow:
    bl .Lfast_sync
    mov w0, #PH_DECODE_SYM
    STR32 w0, x19, I_PHASE
.Ldecode_slow_entry:
    mov x0, x19
    ADD_OFF x1, x19, I_LIT_COUNT
    ADD_OFF x2, x19, I_LIT_SYM
    ADD_OFF x3, x19, I_LIT_TAB
    bl SYM(asmgz_huff_lookup)
    cmp w0, #-1
    b.eq .Linf_need_in
    cmp w0, #0
    b.lt .Linf_err_format
    cmp w0, #256
    b.hs .Ldecode_nonlit
    LDR64 x1, x19, I_OUTLEFT
    cbz x1, .Ldecode_lit_full
    b .Lliteral_ready
.Ldecode_lit_full:
    STR32 w0, x19, I_CUR_SYM
    mov w0, #PH_EMIT_LIT
    STR32 w0, x19, I_PHASE
    b .Linf_need_out
.Ldecode_nonlit:
    STR32 w0, x19, I_CUR_SYM
    cmp w0, #256
    b.eq .Lphi_block_end
    cmp w0, #285
    b.hi .Linf_err_format
    mov w0, #PH_LEN_EXTRA
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch
.Lphi_emit_lit:
    LDR32 w0, x19, I_CUR_SYM
    LDR64 x1, x19, I_OUTLEFT
    cbz x1, .Linf_need_out
.Lliteral_ready:
    mov w1, #PH_DECODE_SYM
    STR32 w1, x19, I_PHASE
    LDR64 x1, x19, I_OUTPTR
    strb w0, [x1], #1
    STR64 x1, x19, I_OUTPTR
    LDR64 x1, x19, I_OUTLEFT
    sub x1, x1, #1
    STR64 x1, x19, I_OUTLEFT
    LDR32 w2, x19, I_WPOS
    ADD_OFF x3, x19, I_WINDOW
    strb w0, [x3, x2]
    add w2, w2, #1
    and w2, w2, #32767
    STR32 w2, x19, I_WPOS
    LDR32 w2, x19, I_TOTAL_OUT
    add w2, w2, #1
    STR32 w2, x19, I_TOTAL_OUT
    LDR32 w2, x19, I_WINDOW_FILLED
    cmp w2, #32768
    b.hs 1f
    add w2, w2, #1
1:
    STR32 w2, x19, I_WINDOW_FILLED
    LDR32 w2, x19, I_FORMAT
    cbnz w2, .Llit_crc_skip
    and w2, w0, #255
    LDR32 w3, x19, I_CRC
    eor w2, w2, w3
    and w2, w2, #255
    lsr w3, w3, #8
    ldr w4, [x20, x2, lsl #2]
    eor w3, w3, w4
    STR32 w3, x19, I_CRC
.Llit_crc_skip:
    b .Ldecode_loop
.Lphi_len_extra:
    mov w0, #PH_LEN_EXTRA
    STR32 w0, x19, I_PHASE
    LDR32 w25, x19, I_CUR_SYM
    sub w25, w25, #257
    LOAD_ADDR x1, asmgz_len_base
    ldrh w2, [x1, x25, lsl #1]
    LOAD_ADDR x1, asmgz_len_ebits
    ldrb w3, [x1, x25]
    STR32 w2, x19, I_AUX
    cbz w3, .Llen_no_extra
    mov x0, x19
    mov w1, w3
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w1, x19, I_AUX
    add w0, w0, w1
    b .Llen_have
.Llen_no_extra:
    LDR32 w0, x19, I_AUX
.Llen_have:
    STR32 w0, x19, I_MATCH_LEN
    mov w0, #PH_DIST_SYM
    STR32 w0, x19, I_PHASE
.Lphi_dist_sym:
    mov x0, x19
    ADD_OFF x1, x19, I_DIST_COUNT
    ADD_OFF x2, x19, I_DIST_SYM
    ADD_OFF x3, x19, I_DIST_TAB
    bl SYM(asmgz_huff_lookup)
    cmp w0, #-1
    b.eq .Linf_need_in
    cmp w0, #0
    b.lt .Linf_err_format
    cmp w0, #29
    b.hi .Linf_err_format
    STR32 w0, x19, I_CUR_SYM
    mov w0, #PH_DIST_EXTRA
    STR32 w0, x19, I_PHASE
.Lphi_dist_extra:
    LDR32 w25, x19, I_CUR_SYM
    LOAD_ADDR x1, asmgz_dist_base
    ldrh w2, [x1, x25, lsl #1]
    LOAD_ADDR x1, asmgz_dist_ebits
    ldrb w3, [x1, x25]
    STR32 w2, x19, I_AUX
    cbz w3, .Ldist_no_extra
    mov x0, x19
    mov w1, w3
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w1, x19, I_AUX
    add w0, w0, w1
    b .Ldist_have
.Ldist_no_extra:
    LDR32 w0, x19, I_AUX
.Ldist_have:
    cbz w0, .Linf_err_format
    cmp w0, #32768
    b.hi .Linf_err_format
    LDR32 w1, x19, I_WINDOW_FILLED
    cmp w0, w1
    b.hi .Linf_err_format
    STR32 w0, x19, I_MATCH_DIST
    mov w0, #PH_COPY_MATCH
    STR32 w0, x19, I_PHASE
.Lphi_copy_match:
.Lcopy_chunk:
    LDR32 w4, x19, I_MATCH_LEN
    cbz w4, .Lcopy_done
    LDR64 x5, x19, I_OUTLEFT
    cbz x5, .Linf_need_out
    cmp x5, x4
    csel x4, x5, x4, lo
    str x4, [sp, #96]
    LDR64 x6, x19, I_OUTPTR
    str x6, [sp, #104]
    LDR32 w7, x19, I_MATCH_DIST
    str x7, [sp, #112]
    cmp x7, x4
    csel x8, x7, x4, lo
    str x8, [sp, #120]
    LDR32 w9, x19, I_WPOS
    sub w9, w9, w7
    and w9, w9, #32767
    ldr x0, [sp, #104]
    ADD_OFF x1, x19, I_WINDOW
    mov w2, w9
    ldr x3, [sp, #120]
    bl SYM(asmgz_ring_read)
    ldr x9, [sp, #104]
    ldr x10, [sp, #120]
    ldr x11, [sp, #96]
    sub x11, x11, x10
    cbz x11, .Lcopy_win
    cmp x10, #8
    b.lo .Lcopy_double
    add x12, x9, x10
    mov x13, x9
.Lcopy_qword:
    cmp x11, #8
    b.lo .Lcopy_tail
    ldr x14, [x13]
    str x14, [x12]
    add x13, x13, #8
    add x12, x12, #8
    sub x11, x11, #8
    b .Lcopy_qword
.Lcopy_tail:
    cbz x11, .Lcopy_win
.Lcopy_tail_byte:
    ldrb w14, [x13], #1
    strb w14, [x12], #1
    subs x11, x11, #1
    b.ne .Lcopy_tail_byte
    b .Lcopy_win
.Lcopy_double:
    cbz x11, .Lcopy_win
.Lcopy_double_loop:
    cmp x10, x11
    csel x12, x10, x11, lo
    add x13, x9, x10
    mov x0, x9
    mov x1, x13
    mov x2, x12
.Lcopy_dbl_byte:
    cbz x2, .Lcopy_dbl_next
    ldrb w3, [x0], #1
    strb w3, [x1], #1
    sub x2, x2, #1
    b .Lcopy_dbl_byte
.Lcopy_dbl_next:
    add x10, x10, x12
    sub x11, x11, x12
    b .Lcopy_double
.Lcopy_win:
    ADD_OFF x0, x19, I_WINDOW
    LDR32 w1, x19, I_WPOS
    ldr x2, [sp, #104]
    ldr x3, [sp, #96]
    bl SYM(asmgz_ring_write)
    STR32 w0, x19, I_WPOS
    LDR32 w3, x19, I_FORMAT
    cbnz w3, .Lcopy_crc_skip
    ldr x1, [sp, #104]
    ldr x2, [sp, #96]
    LDR32 w0, x19, I_CRC
    LDR32 w3, x19, I_FLAGS
    tst w3, #0x100
    b.ne 2f
    bl SYM(asmgz_crc_raw)
    b 3f
2:
    bl SYM(asmgz_crc_pclmul)
3:
    STR32 w0, x19, I_CRC
.Lcopy_crc_skip:
    ldr x4, [sp, #96]
    LDR64 x5, x19, I_OUTPTR
    add x5, x5, x4
    STR64 x5, x19, I_OUTPTR
    LDR64 x5, x19, I_OUTLEFT
    sub x5, x5, x4
    STR64 x5, x19, I_OUTLEFT
    LDR32 w5, x19, I_MATCH_LEN
    sub w5, w5, w4
    STR32 w5, x19, I_MATCH_LEN
    LDR32 w5, x19, I_TOTAL_OUT
    add w5, w5, w4
    STR32 w5, x19, I_TOTAL_OUT
    LDR32 w5, x19, I_WINDOW_FILLED
    add w5, w5, w4
    cmp w5, #32768
    b.ls 4f
    mov w5, #32768
4:
    STR32 w5, x19, I_WINDOW_FILLED
    b .Lcopy_chunk
.Lcopy_done:
    mov w0, #PH_DECODE_SYM
    STR32 w0, x19, I_PHASE
    b .Ldecode_loop

.Lphi_block_end:
    LDR32 w0, x19, I_BFINAL
    cbnz w0, .Lphi_tr_align
    mov w0, #PH_BLOCK
    STR32 w0, x19, I_PHASE
    b .Linf_dispatch
.Lphi_tr_align:
    LDR32 w1, x19, I_BITCNT
    and w1, w1, #7
    LDR32 w0, x19, I_BITBUF
    lsr w0, w0, w1
    STR32 w0, x19, I_BITBUF
    LDR32 w2, x19, I_BITCNT
    sub w2, w2, w1
    STR32 w2, x19, I_BITCNT
    LDR32 w0, x19, I_FORMAT
    cmp w0, #FMT_RAW
    b.ne .Ltr_not_raw
    lsr w3, w2, #3
    cbz w3, .Ltr_rewind_done
    ldr x6, [sp, #136]
    ldr x6, [x6]
    LDR64 x5, x19, I_INLEFT
    sub x6, x6, x5
    cmp x3, x6
    csel x3, x3, x6, lo
    cbz x3, .Ltr_rewind_done
    LDR64 x4, x19, I_INPTR
    sub x4, x4, x3
    STR64 x4, x19, I_INPTR
    add x5, x5, x3
    STR64 x5, x19, I_INLEFT
.Ltr_rewind_done:
    STR32 wzr, x19, I_BITBUF
    STR32 wzr, x19, I_BITCNT
    mov w0, #PH_DONE
    STR32 w0, x19, I_PHASE
    b .Linf_ret_done
.Ltr_not_raw:
    STR32 wzr, x19, I_HDR_LEFT
    mov w0, #PH_TR_TRAILER
    STR32 w0, x19, I_PHASE
.Lphi_tr_trailer:
    mov x0, x19
    mov w1, #16
    bl SYM(asmgz_bits_get)
    cmp w0, #0
    b.lt .Linf_need_in
    LDR32 w1, x19, I_HDR_LEFT
    LDR32 w2, x19, I_FORMAT
    cmp w2, #FMT_ZLIB
    b.eq .Ltr_zlib
    cmp w1, #0
    b.eq .Ltr_gzip_w0
    cmp w1, #1
    b.eq .Ltr_gzip_w1
    cmp w1, #2
    b.eq .Ltr_gzip_w2
    lsl w0, w0, #16
    LDR32 w1, x19, I_AUX
    orr w0, w0, w1
    LDR32 w1, x19, I_CRC
    mvn w1, w1
    LDR32 w2, x19, I_AUX2
    cmp w1, w2
    b.ne .Linf_err_crc
    LDR32 w1, x19, I_TOTAL_OUT
    cmp w0, w1
    b.ne .Linf_err_isize
    mov w0, #PH_DONE
    STR32 w0, x19, I_PHASE
    b .Linf_ret_done
.Ltr_gzip_w0:
    STR32 w0, x19, I_AUX
    add w1, w1, #1
    STR32 w1, x19, I_HDR_LEFT
    b .Lphi_tr_trailer
.Ltr_gzip_w1:
    lsl w0, w0, #16
    LDR32 w2, x19, I_AUX
    orr w0, w0, w2
    STR32 w0, x19, I_AUX2
    add w1, w1, #1
    STR32 w1, x19, I_HDR_LEFT
    b .Lphi_tr_trailer
.Ltr_gzip_w2:
    STR32 w0, x19, I_AUX
    add w1, w1, #1
    STR32 w1, x19, I_HDR_LEFT
    b .Lphi_tr_trailer
.Ltr_zlib:
    cbnz w1, .Ltr_zlib_w1
    rev16 w0, w0
    lsl w0, w0, #16
    STR32 w0, x19, I_AUX2
    mov w0, #1
    STR32 w0, x19, I_HDR_LEFT
    b .Lphi_tr_trailer
.Ltr_zlib_w1:
    rev16 w0, w0
    LDR32 w1, x19, I_AUX2
    orr w0, w0, w1
    STR32 w0, x19, I_AUX
    bl .Ladler_sync
    LDR32 w0, x19, I_AUX
    LDR32 w1, x19, I_CRC
    cmp w0, w1
    b.ne .Linf_err_crc
    mov w0, #PH_DONE
    STR32 w0, x19, I_PHASE
    b .Linf_ret_done
.Lphi_done:
    b .Linf_ret_done
.Lphi_error:
    LDR32 w0, x19, I_AUX
    b .Linf_ret
.Linf_need_in:
    mov w0, #2
    b .Linf_ret
.Linf_need_out:
    mov w0, #3
    b .Linf_ret
.Linf_err_arg:
    mov w0, #-1
    b .Linf_out_sync
.Linf_err_state:
    mov w0, #-7
    b .Linf_err_set
.Linf_err_format:
    mov w0, #-2
    b .Linf_err_set
.Linf_err_header:
    mov w0, #-3
    b .Linf_err_set
.Linf_err_crc:
    mov w0, #-4
    b .Linf_err_set
.Linf_err_isize:
    mov w0, #-5
    b .Linf_err_set
.Linf_err_unsupported:
    mov w0, #-6
.Linf_err_set:
    STR32 w0, x19, I_AUX
    mov w1, #PH_ERROR
    STR32 w1, x19, I_PHASE
    b .Linf_ret
.Linf_ret_done:
    mov w0, #1
.Linf_ret:
    str w0, [sp, #168]
    LDR32 w3, x19, I_FORMAT
    cmp w3, #FMT_ZLIB
    b.ne .Lret_chk_done
    bl .Ladler_sync
.Lret_chk_done:
    ldr w0, [sp, #168]
    ldr x1, [sp, #128]
    LDR64 x2, x19, I_INPTR
    str x2, [x1]
    ldr x1, [sp, #136]
    LDR64 x2, x19, I_INLEFT
    str x2, [x1]
    ldr x1, [sp, #144]
    LDR64 x2, x19, I_OUTPTR
    str x2, [x1]
    ldr x1, [sp, #152]
    LDR64 x2, x19, I_OUTLEFT
    str x2, [x1]
.Linf_out_sync:
    ldp x27, x28, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #176
    ret
SIZE_FUNC(asmgz_inflate)
# -----| update zlib Adler-32 for bytes produced since the saved start
# Called only from asmgz_inflate with x19 = state and saved start at [sp, #160].
.Ladler_sync:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x1, [sp, #176]
    LDR64 x2, x19, I_OUTPTR
    sub x2, x2, x1
    cbz x2, .Ladler_sync_done
    LDR32 w0, x19, I_CRC
    bl SYM(asmgz_adler32_update)
    STR32 w0, x19, I_CRC
    LDR64 x2, x19, I_OUTPTR
    str x2, [sp, #176]
.Ladler_sync_done:
    ldp x29, x30, [sp], #16
    ret

.p2align 2
TYPE_OBJ(asmgz_inflate_jt)
# -----| inflate phase jump table
SYM(asmgz_inflate_jt):
    .long .Lphi_id1 - SYM(asmgz_inflate_jt)
    .long .Lphi_id2 - SYM(asmgz_inflate_jt)
    .long .Lphi_cm - SYM(asmgz_inflate_jt)
    .long .Lphi_flg - SYM(asmgz_inflate_jt)
    .long .Lphi_skip - SYM(asmgz_inflate_jt)
    .long .Lphi_fname - SYM(asmgz_inflate_jt)
    .long .Lphi_comment - SYM(asmgz_inflate_jt)
    .long .Lphi_fhcrc_lo - SYM(asmgz_inflate_jt)
    .long .Lphi_fhcrc_hi - SYM(asmgz_inflate_jt)
    .long .Lphi_block - SYM(asmgz_inflate_jt)
    .long .Lphi_st_align - SYM(asmgz_inflate_jt)
    .long .Lphi_st_len - SYM(asmgz_inflate_jt)
    .long .Lphi_st_nlen - SYM(asmgz_inflate_jt)
    .long .Lphi_st_copy - SYM(asmgz_inflate_jt)
    .long .Lphi_fixed_build - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_hlit - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_hdist - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_hclen - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_clen - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_lens - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_lens_rep - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_build_lit - SYM(asmgz_inflate_jt)
    .long .Lphi_dyn_build_dist - SYM(asmgz_inflate_jt)
    .long .Lphi_decode_sym - SYM(asmgz_inflate_jt)
    .long .Lphi_emit_lit - SYM(asmgz_inflate_jt)
    .long .Lphi_len_extra - SYM(asmgz_inflate_jt)
    .long .Lphi_dist_sym - SYM(asmgz_inflate_jt)
    .long .Lphi_dist_extra - SYM(asmgz_inflate_jt)
    .long .Lphi_copy_match - SYM(asmgz_inflate_jt)
    .long .Lphi_block_end - SYM(asmgz_inflate_jt)
    .long .Lphi_tr_align - SYM(asmgz_inflate_jt)
    .long .Lphi_tr_trailer - SYM(asmgz_inflate_jt)
    .long .Lphi_zheader - SYM(asmgz_inflate_jt)
    .long .Lphi_done - SYM(asmgz_inflate_jt)
    .long .Lphi_fextra - SYM(asmgz_inflate_jt)
    .long .Lphi_error - SYM(asmgz_inflate_jt)
SIZE_OBJ(asmgz_inflate_jt)

GNU_STACK_NOTE
