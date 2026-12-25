; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT asmgz_cl_order
        IMPORT asmgz_cpu_pclmul
        IMPORT asmgz_crc_byte
        IMPORT asmgz_crc_pclmul
        IMPORT asmgz_crc_raw
        IMPORT asmgz_crc_tab
        IMPORT asmgz_dist_base
        IMPORT asmgz_dist_ebits
        IMPORT asmgz_len_base
        IMPORT asmgz_len_ebits
        IMPORT asmgz_adler32_update

        AREA |.text|, CODE, READONLY, ALIGN=2

I_CRC EQU 0
I_TOTAL_OUT EQU 4
I_PHASE EQU 8
I_BITBUF EQU 12
I_BITCNT EQU 16
I_FLAGS EQU 20
I_BFINAL EQU 24
I_HDR_LEFT EQU 28
I_AUX EQU 32
I_AUX2 EQU 36
I_WINDOW_FILLED EQU 40
I_WPOS EQU 44
I_MATCH_LEN EQU 48
I_MATCH_DIST EQU 52
I_LENS_TOTAL EQU 56
I_DYN_HLIT EQU 60
I_DYN_HDIST EQU 64
I_DYN_HCLEN EQU 68
I_CUR_SYM EQU 72
I_LENS_POS EQU 76
I_INPTR EQU 80
I_INLEFT EQU 88
I_OUTPTR EQU 96
I_OUTLEFT EQU 104
I_LIT_COUNT EQU 112
I_DIST_COUNT EQU 144
I_LIT_SYM EQU 176
I_DIST_SYM EQU 752
I_LENS EQU 816
I_LIT_TAB EQU 1136
I_DIST_TAB EQU 3184
I_CL_TAB EQU 5232
I_FORMAT EQU 7280
I_WINDOW EQU 7284
FMT_GZIP EQU 0
FMT_ZLIB EQU 1
FMT_RAW EQU 2
PH_ID1 EQU 0
PH_ID2 EQU 1
PH_CM EQU 2
PH_FLG EQU 3
PH_SKIP EQU 4
PH_FNAME EQU 5
PH_COMMENT EQU 6
PH_FHCRC_LO EQU 7
PH_FHCRC_HI EQU 8
PH_BLOCK EQU 9
PH_ST_ALIGN EQU 10
PH_ST_LEN EQU 11
PH_ST_NLEN EQU 12
PH_ST_COPY EQU 13
PH_FIXED_BUILD EQU 14
PH_DYN_HLIT EQU 15
PH_DYN_HDIST EQU 16
PH_DYN_HCLEN EQU 17
PH_DYN_CLEN EQU 18
PH_DYN_LENS EQU 19
PH_DYN_LENS_REP EQU 20
PH_DYN_BUILD_LIT EQU 21
PH_DYN_BUILD_DIST EQU 22
PH_DECODE_SYM EQU 23
PH_EMIT_LIT EQU 24
PH_LEN_EXTRA EQU 25
PH_DIST_SYM EQU 26
PH_DIST_EXTRA EQU 27
PH_COPY_MATCH EQU 28
PH_BLOCK_END EQU 29
PH_TR_ALIGN EQU 30
PH_TR_TRAILER EQU 31
PH_ZHEADER EQU 32
PH_DONE EQU 33
PH_FEXTRA EQU 34
PH_ERROR EQU 35

        ALIGN 4
; -----| ensure the decode bit buffer has n bits
asmgz_bits_need
        EXPORT asmgz_bits_need
        mov x8, x0
        mov w9, w1
Lbn_loop
        LDR32 w10, x8, I_BITCNT
        cmp w10, w9
        bhs Lbn_ok
        LDR64 x11, x8, I_INLEFT
        cbz x11, Lbn_need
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
        b Lbn_loop
Lbn_ok
        mov w0, #0
        ret
Lbn_need
        mov w0, #1
        ret

        ALIGN 4
; -----| read n bits from the decode bit buffer
asmgz_bits_get
        EXPORT asmgz_bits_get
        stp x29, x30, [sp, #-32]!
        mov x29, sp
        stp x19, x20, [sp, #16]
        mov x19, x0
        mov w20, w1
        bl asmgz_bits_need
        cbnz w0, Lbg_need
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
        b Lbg_out
Lbg_need
        mov w0, #-1
Lbg_out
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lend_bits_get

        ALIGN 4
; -----| build a canonical Huffman tree
asmgz_huff_build
        EXPORT asmgz_huff_build
        sub sp, sp, #96
        stp x19, x20, [sp, #32]
        stp x21, x22, [sp, #48]
        stp x23, x24, [sp, #64]
        stp x29, x30, [sp, #80]
        add x29, sp, #80
        mov x19, x0
        mov x20, x1
        mov x21, x2
        mov w22, w3
        mov x23, sp
        stp xzr, xzr, [x19]
        stp xzr, xzr, [x19, #16]
        mov w24, #0
Lhb_count
        cmp w24, w22
        bhs Lhb_count_done
        ldrb w4, [x21, x24]
        cmp w4, #15
        bhi Lhb_bad
        cbz w4, Lhb_count_next
        add x5, x19, x4, lsl #1
        ldrh w6, [x5]
        add w6, w6, #1
        strh w6, [x5]
Lhb_count_next
        add w24, w24, #1
        b Lhb_count
Lhb_count_done
        strh wzr, [x23]
        mov w4, #0
        mov w24, #1
Lhb_off
        cmp w24, #16
        bhs Lhb_off_done
        add x5, x19, x24, lsl #1
        sub x5, x5, #2
        ldrh w6, [x5]
        add w4, w4, w6
        strh w4, [x23, x24, lsl #1]
        add w24, w24, #1
        b Lhb_off
Lhb_off_done
        mov w24, #0
Lhb_fill
        cmp w24, w22
        bhs Lhb_fill_done
        ldrb w4, [x21, x24]
        cbz w4, Lhb_fill_next
        ldrh w6, [x23, x4, lsl #1]
        add x7, x20, x6, lsl #1
        strh w24, [x7]
        add w6, w6, #1
        strh w6, [x23, x4, lsl #1]
Lhb_fill_next
        add w24, w24, #1
        b Lhb_fill
Lhb_fill_done
        mov w4, #1
        mov w24, #1
Lhb_kraft
        ldrh w5, [x19, x24, lsl #1]
        lsl w4, w4, #1
        sub w4, w4, w5
        tbnz w4, #31, Lhb_bad
        add w24, w24, #1
        cmp w24, #16
        blo Lhb_kraft
        mov w0, #0
        b Lhb_done
Lhb_bad
        mov w0, #-1
Lhb_done
        ldp x29, x30, [sp, #80]
        ldp x23, x24, [sp, #64]
        ldp x21, x22, [sp, #48]
        ldp x19, x20, [sp, #32]
        add sp, sp, #96
        ret
Lend_huff_build

        ALIGN 4
; -----| check whether an incomplete Huffman tree is valid
asmgz_tree_incomplete_ok
        EXPORT asmgz_tree_incomplete_ok
        mov w3, #2
        mov w4, #0
Ltio_scan
        ldrh w5, [x0, x3, lsl #1]
        orr w4, w4, w5
        add w3, w3, #1
        cmp w3, #16
        blo Ltio_scan
        cbnz w4, Ltio_bad
        ldrh w5, [x0, #2]
        cmp w5, #1
        beq Ltio_ok
        cbz w1, Ltio_bad
        cbnz w5, Ltio_bad
Ltio_ok
        mov w0, #1
        ret
Ltio_bad
        mov w0, #0
        ret

        ALIGN 4
; -----| decode a long Huffman code bit by bit
asmgz_huff_slow
        EXPORT asmgz_huff_slow
        LDR32 w8, x0, I_BITBUF
        LDR32 w9, x0, I_BITCNT
        mov w10, #0
        mov w11, #0
        mov w12, #0
        mov w13, #1
Lhd_loop
        cbz w9, Lhd_need
        and w14, w8, #1
        lsr w8, w8, #1
        sub w9, w9, #1
        lsl w10, w10, #1
        orr w10, w10, w14
        ldrh w14, [x1, x13, lsl #1]
        sub w15, w10, w14
        cmp w15, w11
        blt Lhd_found
        add w12, w12, w14
        add w11, w11, w14
        lsl w11, w11, #1
        add w13, w13, #1
        cmp w13, #15
        ble Lhd_loop
        STR32 w8, x0, I_BITBUF
        STR32 w9, x0, I_BITCNT
        mov w0, #-2
        ret
Lhd_found
        STR32 w8, x0, I_BITBUF
        STR32 w9, x0, I_BITCNT
        sub w10, w10, w11
        add w12, w12, w10
        ldrh w0, [x2, x12, lsl #1]
        ret
Lhd_need
        mov w0, #-1
        ret

        ALIGN 4
; -----| decode one Huffman symbol
asmgz_huff_lookup
        EXPORT asmgz_huff_lookup
        sub sp, sp, #64
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x29, x30, [sp, #48]
        add x29, sp, #48
        mov x19, x0
        mov x20, x1
        mov x21, x2
        mov x22, x3
        LDR32 w8, x19, I_BITCNT
        LDR32 w9, x19, I_BITBUF
Lhl_fill
        cmp w8, #15
        bhs Lhl_ready
        LDR64 x10, x19, I_INLEFT
        cbz x10, Lhl_tail
        LDR64 x11, x19, I_INPTR
        ldrb w12, [x11], #1
        STR64 x11, x19, I_INPTR
        sub x10, x10, #1
        STR64 x10, x19, I_INLEFT
        lsl w12, w12, w8
        orr w9, w9, w12
        add w8, w8, #8
        b Lhl_fill
Lhl_tail
        cmp w8, #10
        blo Lhl_slow
Lhl_ready
        and w10, w9, #1023
        ldrh w11, [x22, x10, lsl #1]
        cbz w11, Lhl_slow
        lsr w12, w11, #9
        and w11, w11, #511
        lsr w9, w9, w12
        sub w8, w8, w12
        STR32 w9, x19, I_BITBUF
        STR32 w8, x19, I_BITCNT
        mov w0, w11
        b Lhl_out
Lhl_slow
        STR32 w9, x19, I_BITBUF
        STR32 w8, x19, I_BITCNT
        mov x0, x19
        mov x1, x20
        mov x2, x21
Lhl_slow_epi
        ldp x29, x30, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        add sp, sp, #64
        b asmgz_huff_slow
Lhl_out
Lhl_out_epi
        ldp x29, x30, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        add sp, sp, #64
        ret
Lend_huff_lookup

        ALIGN 4
; -----| copy bytes from the history ring buffer
asmgz_ring_read
        EXPORT asmgz_ring_read
        mov x4, x0
        mov x5, x1
        mov w6, w2
        mov x7, x3
Lrr_loop
        cbz x7, Lrr_done
        mov w8, #32768
        sub w8, w8, w6
        cmp x7, x8
        csel x9, x7, x8, lo
        add x10, x5, x6
        mov x11, x10
        mov x12, x9
Lrr_qword
        cmp x12, #8
        blo Lrr_bytes
        ldr x13, [x11], #8
        str x13, [x4], #8
        sub x12, x12, #8
        b Lrr_qword
Lrr_bytes
        cbz x12, Lrr_next
Lrr_byte
        ldrb w13, [x11], #1
        strb w13, [x4], #1
        subs x12, x12, #1
        bne Lrr_byte
Lrr_next
        sub x7, x7, x9
        add w6, w6, w9
        and w6, w6, #32767
        cbnz x7, Lrr_loop
Lrr_done
        mov w0, w6
        ret

        ALIGN 4
; -----| copy bytes into the history ring buffer
asmgz_ring_write
        EXPORT asmgz_ring_write
        mov x4, x0
        mov w5, w1
        mov x6, x2
        mov x7, x3
Lrw_loop
        cbz x7, Lrw_done
        mov w8, #32768
        sub w8, w8, w5
        cmp x7, x8
        csel x9, x7, x8, lo
        add x10, x4, x5
        mov x11, x6
        mov x12, x9
Lrw_qword
        cmp x12, #8
        blo Lrw_bytes
        ldr x13, [x11], #8
        str x13, [x10], #8
        sub x12, x12, #8
        b Lrw_qword
Lrw_bytes
        cbz x12, Lrw_next
Lrw_byte
        ldrb w13, [x11], #1
        strb w13, [x10], #1
        subs x12, x12, #1
        bne Lrw_byte
Lrw_next
        add x6, x6, x9
        sub x7, x7, x9
        add w5, w5, w9
        and w5, w5, #32767
        cbnz x7, Lrw_loop
Lrw_done
        mov w0, w5
        ret

        ALIGN 4
; -----| build an 8-bit Huffman lookup table
asmgz_tab_build
        EXPORT asmgz_tab_build
        sub sp, sp, #96
        stp x19, x20, [sp, #0]
        stp x21, x22, [sp, #16]
        stp x23, x24, [sp, #32]
        stp x25, x26, [sp, #48]
        stp x27, x28, [sp, #64]
        stp x29, x30, [sp, #80]
        add x29, sp, #80
        mov x19, x0
        mov x20, x1
        mov x21, x2
        add x9, x19, #2048
        mov x10, x19
Ltb_zero
        stp xzr, xzr, [x10, #0]
        stp xzr, xzr, [x10, #16]
        add x10, x10, #32
        cmp x10, x9
        blo Ltb_zero
        mov w23, #0
        mov w24, #0
        mov w25, #1
Ltb_len
        cmp w25, #10
        bhi Ltb_done
        sub w8, w25, #1
        ldrh w8, [x20, x8, lsl #1]
        add w23, w23, w8
        lsl w23, w23, #1
        ldrh w27, [x20, x25, lsl #1]
        cbz w27, Ltb_next_len
        mov w26, #0
Ltb_sym
        cmp w26, w27
        bhs Ltb_next_len
        ldrh w28, [x21, x24, lsl #1]
        lsl w8, w25, #9
        orr w28, w28, w8
        add w8, w23, w26
        rbit w8, w8
        mov w9, #32
        sub w9, w9, w25
        lsr w8, w8, w9
        mov w9, #1
        lsl w9, w9, w25
Ltb_fill
        cmp w8, #1024
        bhs Ltb_next_sym
        strh w28, [x19, x8, lsl #1]
        add w8, w8, w9
        b Ltb_fill
Ltb_next_sym
        add w26, w26, #1
        add w24, w24, #1
        b Ltb_sym
Ltb_next_len
        add w25, w25, #1
        b Ltb_len
Ltb_done
        ldp x29, x30, [sp, #80]
        ldp x27, x28, [sp, #64]
        ldp x25, x26, [sp, #48]
        ldp x23, x24, [sp, #32]
        ldp x21, x22, [sp, #16]
        ldp x19, x20, [sp, #0]
        add sp, sp, #96
        ret
Lend_tab_build

        ALIGN 4
; -----| build the fixed literal and length table
asmgz_fixed_lit_build
        EXPORT asmgz_fixed_lit_build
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
Lfl_a
        add w8, w7, #256
        strh w8, [x6, x7, lsl #1]
        add w7, w7, #1
        cmp w7, #24
        blo Lfl_a
        mov w7, #24
        mov w8, #0
Lfl_b
        strh w8, [x6, x7, lsl #1]
        add w7, w7, #1
        add w8, w8, #1
        cmp w7, #168
        blo Lfl_b
        mov w7, #168
        mov w8, #280
Lfl_c
        strh w8, [x6, x7, lsl #1]
        add w7, w7, #1
        add w8, w8, #1
        cmp w7, #176
        blo Lfl_c
        mov w7, #176
        mov w8, #144
Lfl_d
        strh w8, [x6, x7, lsl #1]
        add w7, w7, #1
        add w8, w8, #1
        cmp w7, #288
        blo Lfl_d
        ret

        ALIGN 4
; -----| build the fixed distance table
asmgz_fixed_dist_build
        EXPORT asmgz_fixed_dist_build
        ADD_OFF x4, x0, I_DIST_COUNT
        ADD_OFF x6, x0, I_DIST_SYM
        stp xzr, xzr, [x4]
        stp xzr, xzr, [x4, #16]
        mov w7, #32
        strh w7, [x4, #10]
        mov w7, #0
Lfd_loop
        strh w7, [x6, x7, lsl #1]
        add w7, w7, #1
        cmp w7, #32
        blo Lfd_loop
        ret

        ALIGN 4
; -----| initialise a decompressor state with a format
asmgz_inflate_init_format
        EXPORT asmgz_inflate_init_format
        stp x29, x30, [sp, #-32]!
        mov x29, sp
        stp x19, x20, [sp, #16]
        cbz x0, Liif_arg
        cmp w1, #2
        bhi Liif_arg
        mov x19, x0
        mov w20, w1
        bl asmgz_inflate_reset
        STR32 w20, x19, I_FORMAT
        mov w0, #0
        b Liif_out
Liif_arg
        mov w0, #-1
Liif_out
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lend_inflate_init_format

        ALIGN 4
; -----| initialise a decompressor state
asmgz_inflate_init
        EXPORT asmgz_inflate_init
        mov w1, #0
        b asmgz_inflate_init_format

        ALIGN 4
; -----| reset a decompressor state
asmgz_inflate_reset
        EXPORT asmgz_inflate_reset
        cbz x0, Lir_arg
        mov x1, x0
        mov x2, x1
        add x2, x2, #112
Lir_zero
        stp xzr, xzr, [x1], #16
        cmp x1, x2
        blo Lir_zero
        mov w3, #-1
        STR32 w3, x0, I_CRC
        STR32 wzr, x0, I_FORMAT
        mov w0, #0
        ret
Lir_arg
        mov w0, #-1
        ret

        ALIGN 4
; -----| decompress one gzip, zlib, or raw DEFLATE stream
asmgz_inflate
        EXPORT asmgz_inflate
        stp x29, x30, [sp, #-160]!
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
        cbz x19, Linf_err_arg
        ldr x5, [x1]
        STR64 x5, x19, I_INPTR
        ldr x5, [x2]
        STR64 x5, x19, I_INLEFT
        ldr x5, [x3]
        STR64 x5, x19, I_OUTPTR
        ldr x5, [x4]
        STR64 x5, x19, I_OUTLEFT
        LOAD_ADDR x20, asmgz_crc_tab
        LDR32 w0, x19, I_FORMAT
        cmp w0, #FMT_ZLIB
        bne Linf_entry_ready
        LDR64 x20, x19, I_OUTPTR
Linf_entry_ready
Linf_dispatch
        LDR32 w0, x19, I_PHASE
        cmp w0, #PH_ERROR
        bhi Linf_err_state
        LOAD_ADDR x1, asmgz_inflate_jt
        ldrsw x2, [x1, x0, lsl #2]
        add x1, x1, x2
        br x1
Lphi_id1
        LDR32 w0, x19, I_FORMAT
        cmp w0, #FMT_ZLIB
        beq Lphi_zstart
        cmp w0, #FMT_RAW
        beq Lphi_raw_start
        mov w0, #-1
        STR32 w0, x19, I_CRC
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        cmp w0, #0x1f
        bne Linf_err_header
        mov w1, w0
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        mov w1, #PH_ID2
        STR32 w1, x19, I_PHASE
Lphi_id2
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        cmp w0, #0x8b
        bne Linf_err_header
        mov w1, w0
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        mov w1, #PH_CM
        STR32 w1, x19, I_PHASE
Lphi_cm
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        cmp w0, #8
        bne Linf_err_header
        mov w1, w0
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        mov w1, #PH_FLG
        STR32 w1, x19, I_PHASE
Lphi_flg
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w25, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        mov w1, w25
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        tst w25, #0xE0
        bne Linf_err_header
        STR32 w25, x19, I_FLAGS
        mov w1, #6
        STR32 w1, x19, I_HDR_LEFT
        mov w1, #PH_SKIP
        STR32 w1, x19, I_PHASE
Lphi_skip
        LDR32 w25, x19, I_HDR_LEFT
Lskip_loop
        cbz w25, Lskip_done
        LDR64 x1, x19, I_INLEFT
        cbz x1, Lskip_need
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        sub w25, w25, #1
        STR32 w25, x19, I_HDR_LEFT
        mov w1, w0
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        b Lskip_loop
Lskip_need
        STR32 w25, x19, I_HDR_LEFT
        b Linf_need_in
Lskip_done
        LDR32 w1, x19, I_FLAGS
        tst w1, #0x04
        beq Lskip_no_fextra
        mov w0, #2
        STR32 w0, x19, I_HDR_LEFT
        mov w0, #PH_FEXTRA
        STR32 w0, x19, I_PHASE
        b Lphi_fextra
Lskip_no_fextra
        tst w1, #0x08
        bne Lphi_fname
        tst w1, #0x10
        bne Lphi_comment
        tst w1, #0x02
        bne Lphi_fhcrc_lo
        b Lheader_done
Lphi_fextra
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w25, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        mov w1, w25
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        LDR32 w2, x19, I_HDR_LEFT
        cmp w2, #2
        bne Lfe_hi
        STR32 w25, x19, I_AUX
        mov w0, #1
        STR32 w0, x19, I_HDR_LEFT
        b Lphi_fextra
Lfe_hi
        lsl w1, w25, #8
        LDR32 w0, x19, I_AUX
        orr w1, w1, w0
        STR32 w1, x19, I_HDR_LEFT
        LDR32 w1, x19, I_FLAGS
        bic w1, w1, #0x04
        STR32 w1, x19, I_FLAGS
        mov w0, #PH_SKIP
        STR32 w0, x19, I_PHASE
        b Lphi_skip
Lphi_fname
        mov w1, #PH_FNAME
        STR32 w1, x19, I_PHASE
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w25, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        mov w1, w25
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        cbnz w25, Lphi_fname
        LDR32 w1, x19, I_FLAGS
        tst w1, #0x10
        bne Lphi_comment
        tst w1, #0x02
        bne Lphi_fhcrc_lo
        b Lheader_done
Lphi_comment
        mov w1, #PH_COMMENT
        STR32 w1, x19, I_PHASE
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w25, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        mov w1, w25
        LDR32 w0, x19, I_CRC
        bl asmgz_crc_byte
        STR32 w0, x19, I_CRC
        cbnz w25, Lphi_comment
        LDR32 w1, x19, I_FLAGS
        tst w1, #0x02
        bne Lphi_fhcrc_lo
        b Lheader_done
Lphi_fhcrc_lo
        mov w1, #PH_FHCRC_LO
        STR32 w1, x19, I_PHASE
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        STR32 w0, x19, I_AUX
        mov w1, #PH_FHCRC_HI
        STR32 w1, x19, I_PHASE
Lphi_fhcrc_hi
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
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
        bne Linf_err_header
        b Lheader_done
Lphi_zstart
        mov w0, #2
        STR32 w0, x19, I_HDR_LEFT
        mov w0, #PH_ZHEADER
        STR32 w0, x19, I_PHASE
        b Lphi_zheader
Lphi_raw_start
        b Linf_begin
Lphi_zheader
        LDR64 x1, x19, I_INLEFT
        cbz x1, Linf_need_in
        LDR64 x2, x19, I_INPTR
        ldrb w0, [x2], #1
        STR64 x2, x19, I_INPTR
        sub x1, x1, #1
        STR64 x1, x19, I_INLEFT
        LDR32 w1, x19, I_HDR_LEFT
        sub w1, w1, #1
        STR32 w1, x19, I_HDR_LEFT
        cbnz w1, Lzh_first
        LDR32 w2, x19, I_AUX
        and w3, w2, #0x0f
        cmp w3, #8
        bne Linf_err_header
        cmp w2, #0x78
        bhi Linf_err_header
        tst w0, #0x20
        bne Linf_err_unsupported
        lsl w2, w2, #8
        orr w2, w2, w0
        mov w3, #31
        udiv w4, w2, w3
        msub w2, w4, w3, w2
        cbnz w2, Linf_err_header
        mov w0, #1
        STR32 w0, x19, I_CRC
        b Linf_begin
Lzh_first
        STR32 w0, x19, I_AUX
        b Lphi_zheader
Linf_begin
        STR32 wzr, x19, I_TOTAL_OUT
        STR32 wzr, x19, I_WPOS
        STR32 wzr, x19, I_BITBUF
        STR32 wzr, x19, I_BITCNT
        mov w0, #PH_BLOCK
        STR32 w0, x19, I_PHASE
        b Linf_dispatch
Lheader_done
        bl asmgz_cpu_pclmul
        lsl w0, w0, #8
        LDR32 w1, x19, I_FLAGS
        orr w1, w1, w0
        STR32 w1, x19, I_FLAGS
        mov w0, #-1
        STR32 w0, x19, I_CRC
        b Linf_begin
Lphi_block
        mov x0, x19
        mov w1, #3
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        and w1, w0, #1
        STR32 w1, x19, I_BFINAL
        lsr w0, w0, #1
        cbz w0, Lphi_st_align
        cmp w0, #1
        beq Lphi_fixed_build
        cmp w0, #2
        beq Lphi_dyn_hlit
        b Linf_err_format
Lphi_st_align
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
Lphi_st_len
        mov x0, x19
        mov w1, #16
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        STR32 w0, x19, I_MATCH_LEN
        mov w1, #PH_ST_NLEN
        STR32 w1, x19, I_PHASE
Lphi_st_nlen
        mov x0, x19
        mov w1, #16
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w1, x19, I_MATCH_LEN
        mvn w2, w1
        and w2, w2, #0xffff
        cmp w0, w2
        bne Linf_err_format
        mov w0, #PH_ST_COPY
        STR32 w0, x19, I_PHASE
Lphi_st_copy
Lst_copy_loop
        LDR32 w0, x19, I_MATCH_LEN
        cbz w0, Lst_copy_done
        LDR64 x1, x19, I_OUTLEFT
        cbz x1, Linf_need_out
        LDR64 x2, x19, I_INLEFT
        cbz x2, Linf_need_in
        LDR32 w25, x19, I_MATCH_LEN
        LDR64 x26, x19, I_INLEFT
        cmp x26, x25
        csel x25, x26, x25, lo
        LDR64 x27, x19, I_OUTLEFT
        cmp x27, x25
        csel x25, x27, x25, lo
        str x25, [sp, #96]
        LDR32 w3, x19, I_FORMAT
        cbnz w3, Lst_crc_skip
        LDR64 x1, x19, I_INPTR
        mov x2, x25
        LDR32 w0, x19, I_CRC
        LDR32 w3, x19, I_FLAGS
        tst w3, #0x100
        bne Lst_crc_pclmul
        bl asmgz_crc_raw
        b Lst_crc_done
Lst_crc_pclmul
        bl asmgz_crc_pclmul
Lst_crc_done
        STR32 w0, x19, I_CRC
Lst_crc_skip
        LDR64 x1, x19, I_INPTR
        LDR64 x2, x19, I_OUTPTR
        mov x5, x1
        mov x6, x2
        mov x7, x25
Lst_copy8
        cmp x7, #8
        blo Lst_copy_bytes
        ldr x8, [x5], #8
        str x8, [x6], #8
        sub x7, x7, #8
        b Lst_copy8
Lst_copy_bytes
        cbz x7, Lst_copy_done_mem
Lst_copy_byte
        ldrb w8, [x5], #1
        strb w8, [x6], #1
        subs x7, x7, #1
        bne Lst_copy_byte
Lst_copy_done_mem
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
Lst_win_loop
        mov w8, #32768
        sub w8, w8, w6
        cmp x4, x8
        csel x9, x4, x8, lo
        add x10, x12, x6
        mov x11, x5
        mov x13, x9
Lst_win8
        cmp x13, #8
        blo Lst_win_bytes
        ldr x14, [x11], #8
        str x14, [x10], #8
        sub x13, x13, #8
        b Lst_win8
Lst_win_bytes
        cbz x13, Lst_win_next
Lst_win_byte
        ldrb w14, [x11], #1
        strb w14, [x10], #1
        subs x13, x13, #1
        bne Lst_win_byte
Lst_win_next
        add x5, x5, x9
        sub x4, x4, x9
        add w6, w6, w9
        and w6, w6, #32767
        cbnz x4, Lst_win_loop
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
        cmp w0, #8, lsl #12
        bls Lnum1024
        mov w0, #32768
Lnum1024
        STR32 w0, x19, I_WINDOW_FILLED
        b Lst_copy_loop
Lst_copy_done
        LDR32 w0, x19, I_BFINAL
        cbnz w0, Lphi_tr_align
        mov w0, #PH_BLOCK
        STR32 w0, x19, I_PHASE
        b Linf_dispatch

Lphi_fixed_build
        mov x0, x19
        bl asmgz_fixed_lit_build
        ADD_OFF x0, x19, I_LIT_TAB
        ADD_OFF x1, x19, I_LIT_COUNT
        ADD_OFF x2, x19, I_LIT_SYM
        bl asmgz_tab_build
        mov x0, x19
        bl asmgz_fixed_dist_build
        ADD_OFF x0, x19, I_DIST_TAB
        ADD_OFF x1, x19, I_DIST_COUNT
        ADD_OFF x2, x19, I_DIST_SYM
        bl asmgz_tab_build
        mov w0, #PH_DECODE_SYM
        STR32 w0, x19, I_PHASE
        b Ldecode_loop
Lphi_dyn_hlit
        mov w1, #PH_DYN_HLIT
        STR32 w1, x19, I_PHASE
        mov x0, x19
        mov w1, #5
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        add w0, w0, #257
        cmp w0, #286
        bhi Linf_err_format
        STR32 w0, x19, I_DYN_HLIT
        mov w1, #PH_DYN_HDIST
        STR32 w1, x19, I_PHASE
Lphi_dyn_hdist
        mov x0, x19
        mov w1, #5
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        add w0, w0, #1
        STR32 w0, x19, I_DYN_HDIST
        mov w1, #PH_DYN_HCLEN
        STR32 w1, x19, I_PHASE
Lphi_dyn_hclen
        mov x0, x19
        mov w1, #4
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        add w0, w0, #4
        STR32 w0, x19, I_DYN_HCLEN
        ADD_OFF x1, x19, I_LENS
        mov w2, #19
Ldyn_clr
        strb wzr, [x1], #1
        subs w2, w2, #1
        bne Ldyn_clr
        STR32 wzr, x19, I_AUX
        mov w0, #PH_DYN_CLEN
        STR32 w0, x19, I_PHASE
Lphi_dyn_clen
        LDR32 w25, x19, I_AUX
        LDR32 w26, x19, I_DYN_HCLEN
        cmp w25, w26
        bhs Ldyn_clen_done
        mov x0, x19
        mov w1, #3
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w25, x19, I_AUX
        LOAD_ADDR x2, asmgz_cl_order
        ldrb w2, [x2, x25]
        ADD_OFF x3, x19, I_LENS
        strb w0, [x3, x2]
        add w25, w25, #1
        STR32 w25, x19, I_AUX
        b Lphi_dyn_clen
Ldyn_clen_done
        ADD_OFF x0, x19, I_DIST_COUNT
        ADD_OFF x1, x19, I_DIST_SYM
        ADD_OFF x2, x19, I_LENS
        mov w3, #19
        bl asmgz_huff_build
        cbnz w0, Linf_err_format
        ADD_OFF x0, x19, I_CL_TAB
        ADD_OFF x1, x19, I_DIST_COUNT
        ADD_OFF x2, x19, I_DIST_SYM
        bl asmgz_tab_build
        LDR32 w0, x19, I_DYN_HLIT
        LDR32 w1, x19, I_DYN_HDIST
        add w0, w0, w1
        STR32 w0, x19, I_LENS_TOTAL
        STR32 wzr, x19, I_LENS_POS
        mov w0, #PH_DYN_LENS
        STR32 w0, x19, I_PHASE
Lphi_dyn_lens
        LDR32 w0, x19, I_LENS_POS
        LDR32 w1, x19, I_LENS_TOTAL
        cmp w0, w1
        bhs Lphi_dyn_build_lit
        mov x0, x19
        ADD_OFF x1, x19, I_DIST_COUNT
        ADD_OFF x2, x19, I_DIST_SYM
        ADD_OFF x3, x19, I_CL_TAB
        bl asmgz_huff_lookup
        cmp w0, #-1
        beq Linf_need_in
        cmp w0, #0
        blt Linf_err_format
        cmp w0, #15
        bls Ldyn_len_literal
        cmp w0, #18
        bhi Linf_err_format
        STR32 w0, x19, I_CUR_SYM
        mov w0, #PH_DYN_LENS_REP
        STR32 w0, x19, I_PHASE
        b Linf_dispatch
Ldyn_len_literal
        LDR32 w1, x19, I_LENS_POS
        ADD_OFF x2, x19, I_LENS
        strb w0, [x2, x1]
        add w1, w1, #1
        STR32 w1, x19, I_LENS_POS
        b Lphi_dyn_lens
Lphi_dyn_lens_rep
        LDR32 w25, x19, I_CUR_SYM
        mov w1, #3
        cmp w25, #16
        beq Lrep_16
        cmp w25, #17
        beq Lrep_read
        mov w1, #7
        b Lrep_read
Lrep_16
        mov w1, #2
Lrep_read
        mov x0, x19
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w25, x19, I_CUR_SYM
        cmp w25, #16
        beq Lrep_16_count
        cmp w25, #17
        beq Lrep_17_count
        add w0, w0, #11
        mov w2, #0
        b Lrep_have
Lrep_16_count
        add w0, w0, #3
        LDR32 w1, x19, I_LENS_POS
        cbz w1, Linf_err_format
        sub w1, w1, #1
        ADD_OFF x2, x19, I_LENS
        ldrb w2, [x2, x1]
        b Lrep_have
Lrep_17_count
        add w0, w0, #3
        mov w2, #0
Lrep_have
        LDR32 w3, x19, I_LENS_POS
        add w4, w3, w0
        LDR32 w5, x19, I_LENS_TOTAL
        cmp w4, w5
        bhi Linf_err_format
        ADD_OFF x6, x19, I_LENS
        add x6, x6, x3
        mov w7, w0
Lrep_fill
        cbz w7, Lrep_done
        strb w2, [x6], #1
        sub w7, w7, #1
        b Lrep_fill
Lrep_done
        STR32 w4, x19, I_LENS_POS
        mov w0, #PH_DYN_LENS
        STR32 w0, x19, I_PHASE
        b Linf_dispatch
Lphi_dyn_build_lit
        ADD_OFF x0, x19, I_LIT_COUNT
        ADD_OFF x1, x19, I_LIT_SYM
        ADD_OFF x2, x19, I_LENS
        LDR32 w3, x19, I_DYN_HLIT
        bl asmgz_huff_build
        cmp w0, #0
        blt Linf_err_format
        cbz w0, Llit_tree_ok
        ADD_OFF x0, x19, I_LIT_COUNT
        mov w1, #0
        bl asmgz_tree_incomplete_ok
        cbz w0, Linf_err_format
Llit_tree_ok
        ADD_OFF x0, x19, I_LIT_TAB
        ADD_OFF x1, x19, I_LIT_COUNT
        ADD_OFF x2, x19, I_LIT_SYM
        bl asmgz_tab_build
        mov w0, #PH_DYN_BUILD_DIST
        STR32 w0, x19, I_PHASE
Lphi_dyn_build_dist
        ADD_OFF x0, x19, I_DIST_COUNT
        ADD_OFF x1, x19, I_DIST_SYM
        ADD_OFF x2, x19, I_LENS
        LDR32 w4, x19, I_DYN_HLIT
        add x2, x2, x4
        LDR32 w3, x19, I_DYN_HDIST
        bl asmgz_huff_build
        cmp w0, #0
        blt Linf_err_format
        cbz w0, Ldist_build_ok
        ADD_OFF x0, x19, I_DIST_COUNT
        mov w1, #1
        bl asmgz_tree_incomplete_ok
        cbz w0, Linf_err_format
Ldist_build_ok
        ADD_OFF x0, x19, I_DIST_TAB
        ADD_OFF x1, x19, I_DIST_COUNT
        ADD_OFF x2, x19, I_DIST_SYM
        bl asmgz_tab_build
        mov w0, #PH_DECODE_SYM
        STR32 w0, x19, I_PHASE
        b Ldecode_loop
Lphi_decode_sym
        mov w0, #PH_DECODE_SYM
        STR32 w0, x19, I_PHASE
Ldecode_loop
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
        ADD_OFF x14, x19, I_WINDOW
        mov x13, x23
Lfast_loop
        cmp w26, #15
        bhs Lfast_have
        cmp x22, #2
        blo Lfast_fill
        ldrh w10, [x21]
        add x21, x21, #2
        sub x22, x22, #2
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #16
        b Lfast_have
Lfast_fill
        cbnz x22, Lfast_fill_have
        LDR32 w10, x19, I_FORMAT
        cmp w10, #FMT_RAW
        beq Lfast_slow
        b Lfast_need_in
Lfast_fill_have
        ldrb w10, [x21], #1
        sub x22, x22, #1
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #8
        cmp w26, #15
        blo Lfast_fill
Lfast_have
        and w10, w25, #1023
        ldrh w11, [x15, x10, lsl #1]
        cbz w11, Lfast_slow
        mov w10, w11
        and w10, w10, #511
        lsr w11, w11, #9
        lsr w25, w25, w11
        sub w26, w26, w11
        cmp w10, #256
        bhs Lfast_match
        cbz x24, Lfast_need_out
        strb w10, [x23], #1
        sub x24, x24, #1
        add w8, w8, #1
        b Lfast_loop
Lfast_match
        cmp w10, #285
        bhi Lfast_sym_slow
        cmp w10, #256
        beq Lfast_sym_slow
        str w10, [sp, #100]
        sub w11, w10, #257
        LOAD_ADDR x9, asmgz_len_base
        ldrh w10, [x9, x11, lsl #1]
        LOAD_ADDR x12, asmgz_len_ebits
        ldrb w12, [x12, x11]
        str w10, [sp, #96]
        cbz w12, Lfm_len_no_extra
Lfm_len_refill
        cmp w26, w12
        bhs Lfm_len_refilled
        cmp x22, #2
        blo Lfm_len_rbyte
        ldrh w10, [x21]
        add x21, x21, #2
        sub x22, x22, #2
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #16
        b Lfm_len_refill
Lfm_len_rbyte
        cbz x22, Lfm_fb_len_extra
        ldrb w10, [x21], #1
        sub x22, x22, #1
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #8
        b Lfm_len_refill
Lfm_len_refilled
        mov w10, #1
        lsl w10, w10, w12
        sub w10, w10, #1
        and w10, w25, w10
        lsr w25, w25, w12
        sub w26, w26, w12
        ldr w11, [sp, #96]
        add w10, w10, w11
        b Lfm_len_have
Lfm_len_no_extra
        ldr w10, [sp, #96]
Lfm_len_have
        str w10, [sp, #104]
        mov w12, #15
Lfm_dist_refill
        cmp w26, w12
        bhs Lfm_dist_ready
        cmp x22, #2
        blo Lfm_dist_rbyte
        ldrh w10, [x21]
        add x21, x21, #2
        sub x22, x22, #2
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #16
        b Lfm_dist_refill
Lfm_dist_rbyte
        cbz x22, Lfm_fb_dist_sym
        ldrb w10, [x21], #1
        sub x22, x22, #1
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #8
        b Lfm_dist_refill
Lfm_dist_ready
        and w10, w25, #1023
        ADD_OFF x9, x19, I_DIST_TAB
        ldrh w11, [x9, x10, lsl #1]
        cbz w11, Lfm_fb_dist_sym
        mov w10, w11
        and w10, w10, #511
        lsr w11, w11, #9
        lsr w25, w25, w11
        sub w26, w26, w11
        cmp w10, #29
        bhi Lfm_err_format
        str w10, [sp, #108]
        LOAD_ADDR x9, asmgz_dist_base
        ldrh w11, [x9, x10, lsl #1]
        LOAD_ADDR x12, asmgz_dist_ebits
        ldrb w12, [x12, x10]
        str w11, [sp, #96]
        cbz w12, Lfm_dist_no_extra
Lfm_dextra_refill
        cmp w26, w12
        bhs Lfm_dextra_refilled
        cmp x22, #2
        blo Lfm_dextra_rbyte
        ldrh w10, [x21]
        add x21, x21, #2
        sub x22, x22, #2
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #16
        b Lfm_dextra_refill
Lfm_dextra_rbyte
        cbz x22, Lfm_fb_dist_extra
        ldrb w10, [x21], #1
        sub x22, x22, #1
        lsl w10, w10, w26
        orr w25, w25, w10
        add w26, w26, #8
        b Lfm_dextra_refill
Lfm_dextra_refilled
        mov w10, #1
        lsl w10, w10, w12
        sub w10, w10, #1
        and w10, w25, w10
        lsr w25, w25, w12
        sub w26, w26, w12
        ldr w11, [sp, #96]
        add w10, w10, w11
        b Lfm_dist_have
Lfm_dist_no_extra
        ldr w10, [sp, #96]
Lfm_dist_have
        mov w11, w10
        cbz w11, Lfm_err_format
        cmp w11, #8, lsl #12
        bhi Lfm_err_format
        sub x9, x23, x13
        mov w10, w28
        add x9, x9, x10
        mov w10, w11
        cmp x10, x9
        bhi Lfm_err_format
        str w11, [sp, #112]
        ldr w10, [sp, #104]
        mov x12, x10
        cmp x12, x24
        bhi Lfm_fb_copy_match
        sub x9, x23, x13
        ldr w10, [sp, #112]
        cmp x10, x9
        bls Lfm_copy_output
        sub x11, x10, x9
        sub w12, w27, w11
        and w12, w12, #32767
        str w12, [sp, #116]
        ldr w10, [sp, #104]
        mov w12, w11
        cmp w12, w10
        csel w12, w12, w10, lo
        str w12, [sp, #120]
        sub w10, w10, w12
        str w10, [sp, #124]
        ldr w9, [sp, #120]
        ldr w10, [sp, #116]
Lfm_wloop
        cbz w9, Lfm_wdone
        ldrb w11, [x14, x10]
        strb w11, [x23], #1
        add w10, w10, #1
        and w10, w10, #32767
        sub w9, w9, #1
        b Lfm_wloop
Lfm_wdone
        ldr w10, [sp, #124]
        cbz w10, Lfm_match_done
        ldr w11, [sp, #112]
        sub x9, x23, x11
        b Lfm_copy_start
Lfm_copy_output
        ldr w10, [sp, #104]
        ldr w11, [sp, #112]
        sub x9, x23, x11
Lfm_copy_start
        cmp w11, #8
        blo Lfm_cp_small_dist
        cmp w10, #8
        blo Lfm_cp_tail_fast
Lfm_cp_qword
        ldr x12, [x9]
        str x12, [x23]
        add x9, x9, #8
        add x23, x23, #8
        sub w10, w10, #8
        cmp w10, #8
        bhs Lfm_cp_qword
Lfm_cp_tail_fast
        cbz w10, Lfm_match_done
        cmp w10, #4
        blo Lfm_cp_f2
        ldr w12, [x9]
        str w12, [x23]
        add x9, x9, #4
        add x23, x23, #4
        sub w10, w10, #4
Lfm_cp_f2
        cbz w10, Lfm_match_done
        cmp w10, #2
        blo Lfm_cp_f1
        ldrh w12, [x9]
        strh w12, [x23]
        add x9, x9, #2
        add x23, x23, #2
        sub w10, w10, #2
Lfm_cp_f1
        cbz w10, Lfm_match_done
        ldrb w12, [x9]
        strb w12, [x23], #1
        b Lfm_match_done
Lfm_cp_small_dist
        cmp w11, #4
        blo Lfm_cp_byte
        cmp w10, #4
        blo Lfm_cp_byte
Lfm_cp_dword
        ldr w12, [x9]
        str w12, [x23]
        add x9, x9, #4
        add x23, x23, #4
        sub w10, w10, #4
        cmp w10, #4
        bhs Lfm_cp_dword
Lfm_cp_byte
        cbz w10, Lfm_match_done
Lfm_cp_byte_loop
        ldrb w12, [x9], #1
        strb w12, [x23], #1
        subs w10, w10, #1
        bne Lfm_cp_byte_loop
Lfm_match_done
        ldr w10, [sp, #104]
        sub x24, x24, x10
        add w8, w8, w10
        b Lfast_loop
Lfm_fb_len_extra
        ldr w10, [sp, #100]
        STR32 w10, x19, I_CUR_SYM
        mov w10, #PH_LEN_EXTRA
        STR32 w10, x19, I_PHASE
        bl Lfast_sync
        b Linf_dispatch
Lfm_fb_dist_sym
        ldr w10, [sp, #104]
        STR32 w10, x19, I_MATCH_LEN
        mov w10, #PH_DIST_SYM
        STR32 w10, x19, I_PHASE
        bl Lfast_sync
        b Linf_dispatch
Lfm_fb_dist_extra
        ldr w10, [sp, #104]
        STR32 w10, x19, I_MATCH_LEN
        ldr w10, [sp, #108]
        STR32 w10, x19, I_CUR_SYM
        mov w10, #PH_DIST_EXTRA
        STR32 w10, x19, I_PHASE
        bl Lfast_sync
        b Linf_dispatch
Lfm_fb_copy_match
        ldr w10, [sp, #104]
        STR32 w10, x19, I_MATCH_LEN
        ldr w10, [sp, #112]
        STR32 w10, x19, I_MATCH_DIST
        mov w10, #PH_COPY_MATCH
        STR32 w10, x19, I_PHASE
        bl Lfast_sync
        b Linf_dispatch
Lfm_err_format
        bl Lfast_sync
        b Linf_err_format
Lfast_sym_slow
        STR32 w10, x19, I_CUR_SYM
        bl Lfast_sync
        LDR32 w0, x19, I_CUR_SYM
        mov w10, #PH_DECODE_SYM
        STR32 w10, x19, I_PHASE
        b Ldecode_nonlit
Lfast_sync
        str x30, [sp, #120]
        STR32 w25, x19, I_BITBUF
        STR32 w26, x19, I_BITCNT
        STR64 x21, x19, I_INPTR
        STR64 x22, x19, I_INLEFT
        STR64 x23, x19, I_OUTPTR
        STR64 x24, x19, I_OUTLEFT
        STR32 w8, x19, I_TOTAL_OUT
        sub x9, x23, x13
        cbz x9, Lfs_win_done
        mov w10, #32768
        cmp x9, x10
        bhs Lfs_win_full
        mov x11, x9
        mov x10, x13
        mov w12, w27
Lfs_win_loop
        cbz x11, Lfs_win_partial_done
        mov w9, #32768
        sub w9, w9, w12
        cmp x11, x9
        csel x9, x11, x9, lo
        mov x15, x9
        add x17, x14, x12
Lfs_wq
        cmp x9, #8
        blo Lfs_wtail
        ldr x30, [x10]
        str x30, [x17]
        add x10, x10, #8
        add x17, x17, #8
        sub x9, x9, #8
        b Lfs_wq
Lfs_wtail
        cbz x9, Lfs_wseg_done
Lfs_wtail_byte
        ldrb w30, [x10], #1
        strb w30, [x17], #1
        subs x9, x9, #1
        bne Lfs_wtail_byte
Lfs_wseg_done
        sub x11, x11, x15
        sub x9, x17, x14
        and w12, w9, #32767
        b Lfs_win_loop
Lfs_win_partial_done
        mov w27, w12
        sub x9, x23, x13
        mov w10, w28
        add x9, x9, x10
        mov w10, #32768
        cmp x9, x10
        csel x9, x9, x10, lo
        mov w28, w9
        b Lfs_win_done
Lfs_win_full
        mov w9, #32768
        sub x10, x23, x9
        mov x17, x14
        mov w9, #32768
Lfs_wfull_loop
        ldr x15, [x10]
        str x15, [x17]
        add x10, x10, #8
        add x17, x17, #8
        sub x9, x9, #8
        cbnz x9, Lfs_wfull_loop
        mov w27, #0
        mov w28, #32768
Lfs_win_done
        STR32 w27, x19, I_WPOS
        STR32 w28, x19, I_WINDOW_FILLED
        LDR32 w9, x19, I_FORMAT
        cbnz w9, Lfs_crc_done
        mov x2, x23
        sub x2, x2, x13
        cbz x2, Lfs_crc_done
        mov x1, x13
        LDR32 w0, x19, I_CRC
        LDR32 w9, x19, I_FLAGS
        tst w9, #0x100
        bne Lfs_crc_pclmul
        bl asmgz_crc_raw
        b Lfs_crc_store
Lfs_crc_pclmul
        bl asmgz_crc_pclmul
Lfs_crc_store
        STR32 w0, x19, I_CRC
Lfs_crc_done
        ldr x30, [sp, #120]
        ret
Lfast_need_in
        bl Lfast_sync
        b Linf_need_in
Lfast_need_out
        STR32 w10, x19, I_CUR_SYM
        bl Lfast_sync
        mov w0, #PH_EMIT_LIT
        STR32 w0, x19, I_PHASE
        b Linf_need_out
Lfast_slow
        bl Lfast_sync
        mov w0, #PH_DECODE_SYM
        STR32 w0, x19, I_PHASE
        b Ldecode_slow_entry

Ldecode_slow_entry
        mov x0, x19
        ADD_OFF x1, x19, I_LIT_COUNT
        ADD_OFF x2, x19, I_LIT_SYM
        ADD_OFF x3, x19, I_LIT_TAB
        bl asmgz_huff_lookup
        cmp w0, #-1
        beq Linf_need_in
        cmp w0, #0
        blt Linf_err_format
        cmp w0, #256
        bhs Ldecode_nonlit
        LDR64 x1, x19, I_OUTLEFT
        cbz x1, Ldecode_lit_full
        b Lliteral_ready
Ldecode_lit_full
        STR32 w0, x19, I_CUR_SYM
        mov w0, #PH_EMIT_LIT
        STR32 w0, x19, I_PHASE
        b Linf_need_out
Ldecode_nonlit
        STR32 w0, x19, I_CUR_SYM
        cmp w0, #256
        beq Lphi_block_end
        cmp w0, #285
        bhi Linf_err_format
        mov w0, #PH_LEN_EXTRA
        STR32 w0, x19, I_PHASE
        b Linf_dispatch
Lphi_emit_lit
        LDR32 w0, x19, I_CUR_SYM
        LDR64 x1, x19, I_OUTLEFT
        cbz x1, Linf_need_out
Lliteral_ready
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
        cmp w2, #8, lsl #12
        bhs Lnum1414
        add w2, w2, #1
Lnum1414
        STR32 w2, x19, I_WINDOW_FILLED
        LDR32 w2, x19, I_FORMAT
        cbnz w2, Lliteral_crc_skip
        and w2, w0, #255
        LDR32 w3, x19, I_CRC
        eor w2, w2, w3
        and w2, w2, #255
        lsr w3, w3, #8
        ldr w4, [x20, x2, lsl #2]
        eor w3, w3, w4
        STR32 w3, x19, I_CRC
Lliteral_crc_skip
        b Ldecode_loop
Lphi_len_extra
        mov w0, #PH_LEN_EXTRA
        STR32 w0, x19, I_PHASE
        LDR32 w25, x19, I_CUR_SYM
        sub w25, w25, #257
        LOAD_ADDR x1, asmgz_len_base
        ldrh w2, [x1, x25, lsl #1]
        LOAD_ADDR x1, asmgz_len_ebits
        ldrb w3, [x1, x25]
        STR32 w2, x19, I_AUX
        cbz w3, Llen_no_extra
        mov x0, x19
        mov w1, w3
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w1, x19, I_AUX
        add w0, w0, w1
        b Llen_have
Llen_no_extra
        LDR32 w0, x19, I_AUX
Llen_have
        STR32 w0, x19, I_MATCH_LEN
        mov w0, #PH_DIST_SYM
        STR32 w0, x19, I_PHASE
Lphi_dist_sym
        mov x0, x19
        ADD_OFF x1, x19, I_DIST_COUNT
        ADD_OFF x2, x19, I_DIST_SYM
        ADD_OFF x3, x19, I_DIST_TAB
        bl asmgz_huff_lookup
        cmp w0, #-1
        beq Linf_need_in
        cmp w0, #0
        blt Linf_err_format
        cmp w0, #29
        bhi Linf_err_format
        STR32 w0, x19, I_CUR_SYM
        mov w0, #PH_DIST_EXTRA
        STR32 w0, x19, I_PHASE
Lphi_dist_extra
        LDR32 w25, x19, I_CUR_SYM
        LOAD_ADDR x1, asmgz_dist_base
        ldrh w2, [x1, x25, lsl #1]
        LOAD_ADDR x1, asmgz_dist_ebits
        ldrb w3, [x1, x25]
        STR32 w2, x19, I_AUX
        cbz w3, Ldist_no_extra
        mov x0, x19
        mov w1, w3
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w1, x19, I_AUX
        add w0, w0, w1
        b Ldist_have
Ldist_no_extra
        LDR32 w0, x19, I_AUX
Ldist_have
        cbz w0, Linf_err_format
        cmp w0, #8, lsl #12
        bhi Linf_err_format
        LDR32 w1, x19, I_WINDOW_FILLED
        cmp w0, w1
        bhi Linf_err_format
        STR32 w0, x19, I_MATCH_DIST
        mov w0, #PH_COPY_MATCH
        STR32 w0, x19, I_PHASE
Lphi_copy_match
Lcopy_chunk
        LDR32 w4, x19, I_MATCH_LEN
        cbz w4, Lcopy_done
        LDR64 x5, x19, I_OUTLEFT
        cbz x5, Linf_need_out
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
        bl asmgz_ring_read
        ldr x9, [sp, #104]
        ldr x10, [sp, #120]
        ldr x11, [sp, #96]
        sub x11, x11, x10
        cbz x11, Lcopy_win
        cmp x10, #8
        blo Lcopy_double
        add x12, x9, x10
        mov x13, x9
Lcopy_qword
        cmp x11, #8
        blo Lcopy_tail
        ldr x14, [x13]
        str x14, [x12]
        add x13, x13, #8
        add x12, x12, #8
        sub x11, x11, #8
        b Lcopy_qword
Lcopy_tail
        cbz x11, Lcopy_win
Lcopy_tail_byte
        ldrb w14, [x13], #1
        strb w14, [x12], #1
        subs x11, x11, #1
        bne Lcopy_tail_byte
        b Lcopy_win
Lcopy_double
        cbz x11, Lcopy_win
Lcopy_double_loop
        cmp x10, x11
        csel x12, x10, x11, lo
        add x13, x9, x10
        mov x0, x9
        mov x1, x13
        mov x2, x12
Lcopy_dbl_byte
        cbz x2, Lcopy_dbl_next
        ldrb w3, [x0], #1
        strb w3, [x1], #1
        sub x2, x2, #1
        b Lcopy_dbl_byte
Lcopy_dbl_next
        add x10, x10, x12
        sub x11, x11, x12
        b Lcopy_double
Lcopy_win
        ADD_OFF x0, x19, I_WINDOW
        LDR32 w1, x19, I_WPOS
        ldr x2, [sp, #104]
        ldr x3, [sp, #96]
        bl asmgz_ring_write
        STR32 w0, x19, I_WPOS
        LDR32 w3, x19, I_FORMAT
        cbnz w3, Lcopy_crc_skip
        ldr x1, [sp, #104]
        ldr x2, [sp, #96]
        LDR32 w0, x19, I_CRC
        LDR32 w3, x19, I_FLAGS
        tst w3, #0x100
        bne Lcopy_crc_pclmul
        bl asmgz_crc_raw
        b Lcopy_crc_done
Lcopy_crc_pclmul
        bl asmgz_crc_pclmul
Lcopy_crc_done
        STR32 w0, x19, I_CRC
Lcopy_crc_skip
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
        cmp w5, #8, lsl #12
        bls Lnum1608
        mov w5, #32768
Lnum1608
        STR32 w5, x19, I_WINDOW_FILLED
        b Lcopy_chunk
Lcopy_done
        mov w0, #PH_DECODE_SYM
        STR32 w0, x19, I_PHASE
        b Ldecode_loop

Lphi_block_end
        LDR32 w0, x19, I_BFINAL
        cbnz w0, Lphi_tr_align
        mov w0, #PH_BLOCK
        STR32 w0, x19, I_PHASE
        b Linf_dispatch
Lphi_tr_align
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
        bne Ltr_not_raw
        lsr w3, w2, #3
        cbz w3, Ltr_rewind_done
        ldr x6, [sp, #136]
        ldr x6, [x6]
        LDR64 x5, x19, I_INLEFT
        sub x6, x6, x5
        cmp x3, x6
        csel x3, x3, x6, lo
        cbz x3, Ltr_rewind_done
        LDR64 x4, x19, I_INPTR
        sub x4, x4, x3
        STR64 x4, x19, I_INPTR
        add x5, x5, x3
        STR64 x5, x19, I_INLEFT
Ltr_rewind_done
        STR32 wzr, x19, I_BITBUF
        STR32 wzr, x19, I_BITCNT
        mov w0, #PH_DONE
        STR32 w0, x19, I_PHASE
        b Linf_ret_done
Ltr_not_raw
        STR32 wzr, x19, I_HDR_LEFT
        mov w0, #PH_TR_TRAILER
        STR32 w0, x19, I_PHASE
Lphi_tr_trailer
        mov x0, x19
        mov w1, #16
        bl asmgz_bits_get
        cmp w0, #0
        blt Linf_need_in
        LDR32 w1, x19, I_HDR_LEFT
        LDR32 w2, x19, I_FORMAT
        cmp w2, #FMT_ZLIB
        beq Ltr_zlib
        cmp w1, #0
        beq Ltr_gzip_w0
        cmp w1, #1
        beq Ltr_gzip_w1
        cmp w1, #2
        beq Ltr_gzip_w2
        lsl w0, w0, #16
        LDR32 w1, x19, I_AUX
        orr w0, w0, w1
        LDR32 w1, x19, I_CRC
        mvn w1, w1
        LDR32 w2, x19, I_AUX2
        cmp w1, w2
        bne Linf_err_crc
        LDR32 w1, x19, I_TOTAL_OUT
        cmp w0, w1
        bne Linf_err_isize
        mov w0, #PH_DONE
        STR32 w0, x19, I_PHASE
        b Linf_ret_done
Ltr_gzip_w0
        STR32 w0, x19, I_AUX
        add w1, w1, #1
        STR32 w1, x19, I_HDR_LEFT
        b Lphi_tr_trailer
Ltr_gzip_w1
        lsl w0, w0, #16
        LDR32 w2, x19, I_AUX
        orr w0, w0, w2
        STR32 w0, x19, I_AUX2
        add w1, w1, #1
        STR32 w1, x19, I_HDR_LEFT
        b Lphi_tr_trailer
Ltr_gzip_w2
        STR32 w0, x19, I_AUX
        add w1, w1, #1
        STR32 w1, x19, I_HDR_LEFT
        b Lphi_tr_trailer
Ltr_zlib
        cbnz w1, Ltr_zlib_w1
        rev w0, w0
        lsr w0, w0, #16
        lsl w0, w0, #16
        STR32 w0, x19, I_AUX2
        mov w1, #1
        STR32 w1, x19, I_HDR_LEFT
        b Lphi_tr_trailer
Ltr_zlib_w1
        rev w0, w0
        lsr w0, w0, #16
        LDR32 w1, x19, I_AUX2
        orr w0, w0, w1
        STR32 w0, x19, I_AUX
        bl Linf_adler_sync
        LDR32 w0, x19, I_AUX
        LDR32 w1, x19, I_CRC
        cmp w0, w1
        bne Linf_err_crc
        mov w0, #PH_DONE
        STR32 w0, x19, I_PHASE
        b Linf_ret_done
Lphi_done
        b Linf_ret_done
Lphi_error
        LDR32 w0, x19, I_AUX
        b Linf_ret
Linf_need_in
        mov w0, #2
        b Linf_ret
Linf_need_out
        mov w0, #3
        b Linf_ret
Linf_err_arg
        mov w0, #-1
        b Linf_out_sync
Linf_err_state
        mov w0, #-7
        b Linf_err_set
Linf_err_format
        mov w0, #-2
        b Linf_err_set
Linf_err_header
        mov w0, #-3
        b Linf_err_set
Linf_err_crc
        mov w0, #-4
        b Linf_err_set
Linf_err_isize
        mov w0, #-5
        b Linf_err_set
Linf_err_unsupported
        mov w0, #-6
Linf_err_set
        STR32 w0, x19, I_AUX
        mov w1, #PH_ERROR
        STR32 w1, x19, I_PHASE
        b Linf_ret
Linf_ret_done
        mov w0, #1
Linf_ret
        str w0, [sp, #96]
        LDR32 w1, x19, I_FORMAT
        cmp w1, #FMT_ZLIB
        bne Lret_chk_done
        bl Linf_adler_sync
Lret_chk_done
        ldr w0, [sp, #96]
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
Linf_out_sync
        ldp x27, x28, [sp, #80]
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #160
        ret

; -----| update zlib Adler-32 for bytes produced since saved start in x20
; Called only from asmgz_inflate; x19 = state, [sp + #112] saves LR.
Linf_adler_sync
        str x30, [sp, #112]
        LDR64 x1, x19, I_OUTPTR
        sub x2, x1, x20
        cbz x2, Lad_sync_ret
        mov x1, x20
        LDR32 w0, x19, I_CRC
        bl asmgz_adler32_update
        STR32 w0, x19, I_CRC
        LDR64 x20, x19, I_OUTPTR
Lad_sync_ret
        ldr x30, [sp, #112]
        ret
Lend_inflate

        ALIGN 4
; -----| inflate phase jump table
asmgz_inflate_jt
        DCD Lphi_id1 - asmgz_inflate_jt
        DCD Lphi_id2 - asmgz_inflate_jt
        DCD Lphi_cm - asmgz_inflate_jt
        DCD Lphi_flg - asmgz_inflate_jt
        DCD Lphi_skip - asmgz_inflate_jt
        DCD Lphi_fname - asmgz_inflate_jt
        DCD Lphi_comment - asmgz_inflate_jt
        DCD Lphi_fhcrc_lo - asmgz_inflate_jt
        DCD Lphi_fhcrc_hi - asmgz_inflate_jt
        DCD Lphi_block - asmgz_inflate_jt
        DCD Lphi_st_align - asmgz_inflate_jt
        DCD Lphi_st_len - asmgz_inflate_jt
        DCD Lphi_st_nlen - asmgz_inflate_jt
        DCD Lphi_st_copy - asmgz_inflate_jt
        DCD Lphi_fixed_build - asmgz_inflate_jt
        DCD Lphi_dyn_hlit - asmgz_inflate_jt
        DCD Lphi_dyn_hdist - asmgz_inflate_jt
        DCD Lphi_dyn_hclen - asmgz_inflate_jt
        DCD Lphi_dyn_clen - asmgz_inflate_jt
        DCD Lphi_dyn_lens - asmgz_inflate_jt
        DCD Lphi_dyn_lens_rep - asmgz_inflate_jt
        DCD Lphi_dyn_build_lit - asmgz_inflate_jt
        DCD Lphi_dyn_build_dist - asmgz_inflate_jt
        DCD Lphi_decode_sym - asmgz_inflate_jt
        DCD Lphi_emit_lit - asmgz_inflate_jt
        DCD Lphi_len_extra - asmgz_inflate_jt
        DCD Lphi_dist_sym - asmgz_inflate_jt
        DCD Lphi_dist_extra - asmgz_inflate_jt
        DCD Lphi_copy_match - asmgz_inflate_jt
        DCD Lphi_block_end - asmgz_inflate_jt
        DCD Lphi_tr_align - asmgz_inflate_jt
        DCD Lphi_tr_trailer - asmgz_inflate_jt
        DCD Lphi_zheader - asmgz_inflate_jt
        DCD Lphi_done - asmgz_inflate_jt
        DCD Lphi_fextra - asmgz_inflate_jt
        DCD Lphi_error - asmgz_inflate_jt

        AREA |.pdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
        DCD asmgz_bits_get
        RELOC 2
        DCD Lxdata_asmgz_bits_get
        RELOC 2
        DCD asmgz_huff_build
        RELOC 2
        DCD Lxdata_asmgz_huff_build
        RELOC 2
        DCD asmgz_huff_lookup
        RELOC 2
        DCD Lxdata_asmgz_huff_lookup
        RELOC 2
        DCD asmgz_tab_build
        RELOC 2
        DCD Lxdata_asmgz_tab_build
        RELOC 2
        DCD asmgz_inflate_init_format
        RELOC 2
        DCD Lxdata_asmgz_inflate_init_format
        RELOC 2
        DCD asmgz_inflate
        RELOC 2
        DCD Lxdata_asmgz_inflate
        RELOC 2

        AREA |.xdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
Lxdata_asmgz_bits_get
        DCD (((Lend_bits_get - asmgz_bits_get) >> 2) + (1 << 21) + (5 << 22) + (3 << 27))
        DCD 0x83E102C8
        DCD 0x8302C8E4
        DCD 0xE3E3E3E4

Lxdata_asmgz_huff_build
        DCD (((Lend_huff_build - asmgz_huff_build) >> 2) + (1 << 21) + (11 << 22) + (5 << 27))
        DCD 0xC94A0AE2
        DCD 0xC886C808
        DCD 0x4AE40604
        DCD 0x86C808C9
        DCD 0xE40604C8

Lxdata_asmgz_huff_lookup
        DCD ((Lend_huff_lookup - asmgz_huff_lookup) >> 2) + (2 << 22) + (6 << 27)
        DCD (((Lhl_slow_epi - asmgz_huff_lookup) >> 2) + (9 << 22))
        DCD (((Lhl_out_epi - asmgz_huff_lookup) >> 2) + (16 << 22))
        DCD 0xC84606E2
        DCD 0x0402C884
        DCD 0x84C846E4
        DCD 0xE40402C8
        DCD 0xC884C846
        DCD 0xE3E40402

Lxdata_asmgz_tab_build
        DCD (((Lend_tab_build - asmgz_tab_build) >> 2) + (1 << 21) + (15 << 22) + (7 << 27))
        DCD 0xCA4A0AE2
        DCD 0xC986C908
        DCD 0xC882C804
        DCD 0x4AE40600
        DCD 0x86C908CA
        DCD 0x82C804C9
        DCD 0xE40600C8

Lxdata_asmgz_inflate_init_format
        DCD (((Lend_inflate_init_format - asmgz_inflate_init_format) >> 2) + (1 << 21) + (5 << 22) + (3 << 27))
        DCD 0x83E102C8
        DCD 0x8302C8E4
        DCD 0xE3E3E3E4

Lxdata_asmgz_inflate
        DCD (((Lend_inflate - asmgz_inflate) >> 2) + (1 << 21) + (13 << 22) + (7 << 27))
        DCD 0x88C90ACA
        DCD 0x84C806C9
        DCD 0x93E102C8
        DCD 0xC90ACAE4
        DCD 0xC806C988
        DCD 0x9302C884
        DCD 0xE3E3E3E4

        END
