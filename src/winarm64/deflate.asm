; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT asmgz_cl_order
        IMPORT asmgz_cpu_pclmul
        IMPORT asmgz_crc_pclmul
        IMPORT asmgz_crc_raw
        IMPORT asmgz_gzip_header
        IMPORT asmgz_level_maxlen
        IMPORT asmgz_adler32_update
        IMPORT asmgz_zlib_header

        AREA |.text|, CODE, READONLY, ALIGN=2

D_PHASE EQU 0
D_FINISHING EQU 4
D_OCNT EQU 8
D_CRC EQU 12
D_TOTAL_IN EQU 16
D_BUF_LEN EQU 20
D_POS EQU 24
D_BLOCK_FINAL EQU 28
D_HDR_IDX EQU 32
D_HIST_LEN EQU 32
D_TR_IDX EQU 36
D_MATCH_DIST EQU 40
D_CRC_OPT EQU 44
D_AUX EQU 48
D_AUX2 EQU 52
D_AUX3 EQU 56
D_LEVEL EQU 60
D_OBITS EQU 64
D_INPTR EQU 72
D_INLEFT EQU 80
D_OUTPTR EQU 88
D_OUTLEFT EQU 96
D_WINDOW EQU 104
D_HEAD EQU 65640
D_HEAD_COUNT EQU 4096
D_DYN_LIT_COUNT EQU 73832
D_DYN_DIST_COUNT EQU 74404
D_DYN_CL_COUNT EQU 74464
D_DYN_LIT_LENS EQU 74502
D_DYN_DIST_LENS EQU 74788
D_DYN_CL_LENS EQU 74818
D_DYN_LIT_CODES EQU 74838
D_DYN_DIST_CODES EQU 75410
D_DYN_CL_CODES EQU 75470
D_DYN_RLE EQU 75508
D_DYN_RLE_LEN EQU 76140
D_DYN_HLIT EQU 76144
D_DYN_HDIST EQU 76148
D_DYN_HCLEN EQU 76152
D_DYN_IDX EQU 76156
D_DYN_RLE_POS EQU 76160
D_DYN_TOKENS EQU 76164
D_FORMAT EQU 207236
; The token cache holds 131072 bytes. Tokens use the first 98304 bytes and the
; last 32768 bytes hold a 16384-entry hash-chain ring for the recent 16 KiB of
; window history. One full segment adds at most 65534 token bytes.
DEFLATE_CHAIN_SIZE EQU 16384
DEFLATE_CHAIN_MASK EQU 16383
DEFLATE_CHAIN_BASE EQU 98304
DEFLATE_TOKEN_FLUSH EQU 32770
; Search at most 16 chain entries. A first-byte mismatch on the first
; candidate limits the chain to 4 candidates in total. The search stops when
; the best match reaches the maximum match length for the position.
DEFLATE_MAX_CHAIN EQU 16
DEFLATE_CHAIN_GATE EQU 4
D_DYN_CHAIN EQU D_DYN_TOKENS + DEFLATE_CHAIN_BASE
FMT_GZIP EQU 0
FMT_ZLIB EQU 1
FMT_RAW EQU 2
DF_HEAD EQU 0
DF_FILL EQU 1
DF_BLOCK EQU 2
DF_ST_HDR EQU 3
DF_ST_COPY EQU 4
DF_PAD EQU 5
DF_TRAILER EQU 6
DF_NEXT EQU 7
DF_DONE EQU 8
DF_DYN_HDR EQU 9
DF_DYN_CL EQU 10
DF_DYN_RLE EQU 11
DF_DYN_TOK EQU 12
DF_DYN_EOB EQU 13

        ALIGN 4
; -----| flush full bytes from the bit buffer
asmgz_def_flush
        EXPORT asmgz_def_flush
        ldr x8, [x0, #D_OUTPTR]
        ldr x9, [x0, #D_OUTLEFT]
        ldr x10, [x0, #D_OBITS]
        ldr w11, [x0, #D_OCNT]
Ldf_flush_loop
        cmp w11, #8
        blo Ldf_flush_done
        cbz x9, Ldf_flush_done
        strb w10, [x8], #1
        sub x9, x9, #1
        lsr x10, x10, #8
        sub w11, w11, #8
        b Ldf_flush_loop
Ldf_flush_done
        str x8, [x0, #D_OUTPTR]
        str x9, [x0, #D_OUTLEFT]
        str x10, [x0, #D_OBITS]
        str w11, [x0, #D_OCNT]
        ret

        ALIGN 4
; -----| append bits to the output bit buffer
asmgz_def_put
        EXPORT asmgz_def_put
        ldr w3, [x0, #D_OCNT]
        lsl x1, x1, x3
        ldr x4, [x0, #D_OBITS]
        orr x4, x4, x1
        str x4, [x0, #D_OBITS]
        add w3, w3, w2
        str w3, [x0, #D_OCNT]
        ret

        ALIGN 4
; -----| map match length to symbol and extra bits
asmgz_len_code
        EXPORT asmgz_len_code
        cmp w0, #10
        bhi Llc_notshort
        add w0, w0, #254
        mov w1, #0
        mov w2, #0
        ret
Llc_notshort
        cmp w0, #258
        bne Llc_mid
        mov w0, #285
        mov w1, #0
        mov w2, #0
        ret
Llc_mid
        sub w0, w0, #11
        add w3, w0, #8
        clz w4, w3
        mov w5, #31
        sub w2, w5, w4
        sub w2, w2, #2
        mov w6, #4
        lsl w6, w6, w2
        sub w6, w6, #8
        sub w0, w0, w6
        mov w7, w0
        lsr w0, w0, w2
        lsl w3, w2, #2
        add w3, w3, #261
        add w3, w3, w0
        mov w0, w3
        mov w4, #1
        lsl w4, w4, w2
        sub w4, w4, #1
        and w1, w7, w4
        ret

        ALIGN 4
; -----| map match distance to symbol and extra bits
asmgz_dist_code
        EXPORT asmgz_dist_code
        cmp w0, #4
        bhi Ldc_gt4
        sub w0, w0, #1
        mov w1, #0
        mov w2, #0
        ret
Ldc_gt4
        mov w7, w0
        sub w0, w0, #1
        clz w3, w0
        mov w4, #31
        sub w2, w4, w3
        sub w2, w2, #1
        mov w5, #2
        lsl w5, w5, w2
        add w5, w5, #1
        sub w0, w7, w5
        mov w6, w0
        lsr w0, w0, w2
        lsl w3, w2, #1
        add w3, w3, #2
        add w3, w3, w0
        mov w0, w3
        mov w4, #1
        lsl w4, w4, w2
        sub w4, w4, #1
        and w1, w6, w4
        ret

        ALIGN 4
; -----| estimate the bit cost of a stored block
asmgz_dyn_stored_cost
        EXPORT asmgz_dyn_stored_cost
        ldr w1, [x0, #D_OCNT]
        add w1, w1, #3
        neg w1, w1
        and w1, w1, #7
        ldr w2, [x0, #D_POS]
        lsl w2, w2, #3
        add w0, w2, w1
        add w0, w0, #35
        ret

        ALIGN 4
; -----| build length-limited Huffman code lengths
asmgz_dyn_make_lens
        EXPORT asmgz_dyn_make_lens
        mov x16, sp
        sub x16, x16, #1, lsl #12
        sub x16, x16, #48
        and x16, x16, #-4096
        mov x17, sp
        and x17, x17, #-4096
Ldml_probe
        sub x17, x17, #1, lsl #12
        ldr xzr, [x17]
        cmp x17, x16
        bhi Ldml_probe
        sub sp, sp, #1, lsl #12
        sub sp, sp, #48
        stp x19, x20, [sp, #0]
        stp x21, x22, [sp, #16]
        stp x23, x24, [sp, #32]
        stp x25, x26, [sp, #48]
        stp x27, x28, [sp, #64]
        stp x29, x30, [sp, #80]
        add x29, sp, #80
        mov x19, x0
        mov w21, w1
        mov w22, w2
        mov x20, x3
        ADD_OFF x25, sp, 96
        ADD_OFF x26, sp, 2384
        ADD_OFF x27, sp, 3528
        ADD_OFF x28, sp, 4100
        mov x0, x20
        mov w1, w21
Ldml_zero
        cbz w1, Ldml_zero_done
        strb wzr, [x0], #1
        sub w1, w1, #1
        b Ldml_zero
Ldml_zero_done
        mov w23, #0
        mov w24, #0
Ldml_init
        cmp w24, w21
        bhs Ldml_init_done
        ldrh w4, [x19, x24, lsl #1]
        cbz w4, Ldml_init_zero
        str w4, [x25, x24, lsl #2]
        add x5, x26, x24, lsl #1
        movz w6, #0xffff
        strh w6, [x5]
        strh w24, [x27, x23, lsl #1]
        add w23, w23, #1
        b Ldml_init_next
Ldml_init_zero
        str wzr, [x25, x24, lsl #2]
        add x5, x26, x24, lsl #1
        mov w6, #0xfffe
        strh w6, [x5]
Ldml_init_next
        add w24, w24, #1
        b Ldml_init
Ldml_init_done
        cbz w23, Ldml_ret_zero
        cmp w23, #1
        beq Ldml_single
        mov w24, #0
Ldml_sort_outer
        cmp w24, w23
        bhs Ldml_tree_start
        ldrh w5, [x27, x24, lsl #1]
        ldrh w6, [x19, x5, lsl #1]
        mov w7, w24
Ldml_sort_inner
        cbz w7, Ldml_sort_place
        add x8, x27, x7, lsl #1
        sub x8, x8, #2
        ldrh w8, [x8]
        ldrh w9, [x19, x8, lsl #1]
        cmp w9, w6
        bls Ldml_sort_place
        strh w8, [x27, x7, lsl #1]
        sub w7, w7, #1
        b Ldml_sort_inner
Ldml_sort_place
        strh w5, [x27, x7, lsl #1]
        add w24, w24, #1
        b Ldml_sort_outer
Ldml_tree_start
        mov w8, #0
        mov w9, w21
        mov w10, w21
        mov w11, w23
        sub w11, w11, #1
Ldml_merge
        cbz w11, Ldml_tree_done
        mov w12, #-1
        cmp w8, w23
        bhs Ldml_p1_intchk
        ldrh w4, [x27, x8, lsl #1]
        ldrh w12, [x19, x4, lsl #1]
Ldml_p1_intchk
        mov w13, #-1
        cmp w9, w10
        bhs Ldml_p1_choose
        ldr w13, [x25, x9, lsl #2]
Ldml_p1_choose
        cmp w12, w13
        bhi Ldml_p1_take_int
        mov w5, w4
        mov w6, w12
        add w8, w8, #1
        b Ldml_p1_done
Ldml_p1_take_int
        mov w5, w9
        mov w6, w13
        add w9, w9, #1
Ldml_p1_done
        mov w12, #-1
        cmp w8, w23
        bhs Ldml_p2_intchk
        ldrh w4, [x27, x8, lsl #1]
        ldrh w12, [x19, x4, lsl #1]
Ldml_p2_intchk
        mov w13, #-1
        cmp w9, w10
        bhs Ldml_p2_choose
        ldr w13, [x25, x9, lsl #2]
Ldml_p2_choose
        cmp w12, w13
        bhi Ldml_p2_take_int
        mov w7, w4
        mov w13, w12
        add w8, w8, #1
        b Ldml_p2_done
Ldml_p2_take_int
        mov w7, w9
        add w9, w9, #1
Ldml_p2_done
        add w4, w6, w13
        str w4, [x25, x10, lsl #2]
        add x14, x26, x10, lsl #1
        movz w15, #0xffff
        strh w15, [x14]
        strh w10, [x26, x5, lsl #1]
        strh w10, [x26, x7, lsl #1]
        add w10, w10, #1
        sub w11, w11, #1
        b Ldml_merge
Ldml_tree_done
        mov w4, #0
Ldml_zero_dep
        strh wzr, [x28, x4, lsl #1]
        add w4, w4, #1
        cmp w4, #16
        blo Ldml_zero_dep
        mov w24, #0
Ldml_depth_loop
        cmp w24, w21
        bhs Ldml_depth_done
        ldrh w4, [x26, x24, lsl #1]
        mov w5, #0xfffe
        cmp w4, w5
        beq Ldml_depth_next
        mov w5, #0
        mov w6, w24
Ldml_parent
        ldrh w7, [x26, x6, lsl #1]
        movz w8, #0xffff
        cmp w7, w8
        beq Ldml_depth_got
        add w5, w5, #1
        mov w6, w7
        b Ldml_parent
Ldml_depth_got
        cmp w5, w22
        bls Ldml_no_clamp
        mov w5, w22
Ldml_no_clamp
        ldrh w6, [x28, x5, lsl #1]
        add w6, w6, #1
        strh w6, [x28, x5, lsl #1]
Ldml_depth_next
        add w24, w24, #1
        b Ldml_depth_loop
Ldml_depth_done
        mov w8, #1
        lsl w8, w8, w22
        mov w9, #0
        mov w10, #1
Ldml_kraft
        cmp w10, w22
        bhi Ldml_kraft_done
        ldrh w4, [x28, x10, lsl #1]
        sub w5, w22, w10
        lsl w4, w4, w5
        add w9, w9, w4
        add w10, w10, #1
        b Ldml_kraft
Ldml_kraft_done
        sub w9, w9, w8
        cmp w9, #0
        ble Ldml_assign_start
Ldml_fix
        mov w5, w22
        sub w5, w5, #1
Ldml_find_bits
        cmp w5, #1
        blt Ldml_bad
        add x6, x28, x5, lsl #1
        ldrh w7, [x6]
        cbnz w7, Ldml_found_bits
        sub w5, w5, #1
        b Ldml_find_bits
Ldml_found_bits
        sub w7, w7, #1
        strh w7, [x6]
        add x8, x28, x5, lsl #1
        ldrh w7, [x8, #2]
        add w7, w7, #2
        strh w7, [x8, #2]
        add x10, x28, x22, lsl #1
        ldrh w7, [x10]
        sub w7, w7, #1
        strh w7, [x10]
        sub w9, w9, #1
        cmp w9, #0
        bgt Ldml_fix
Ldml_assign_start
        mov w24, #0
        mov w5, w22
Ldml_assign_bits
        cbz w5, Ldml_assign_done
        ldrh w6, [x28, x5, lsl #1]
        cbz w6, Ldml_next_bits
Ldml_assign_one
        ldrh w4, [x27, x24, lsl #1]
        add x7, x20, x4
        strb w5, [x7]
        add w24, w24, #1
        sub w6, w6, #1
        cbnz w6, Ldml_assign_one
Ldml_next_bits
        sub w5, w5, #1
        b Ldml_assign_bits
Ldml_assign_done
        mov w0, w23
        b Ldml_ret
Ldml_single
        ldrh w4, [x27]
        add x4, x20, x4
        mov w5, #1
        strb w5, [x4]
        mov w0, #1
        b Ldml_ret
Ldml_ret_zero
        mov w0, #0
        b Ldml_ret
Ldml_bad
        mov w0, #-1
Ldml_ret
        ldp x29, x30, [sp, #80]
        ldp x27, x28, [sp, #64]
        ldp x25, x26, [sp, #48]
        ldp x23, x24, [sp, #32]
        ldp x21, x22, [sp, #16]
        ldp x19, x20, [sp, #0]
        add sp, sp, #48
        add sp, sp, #1, lsl #12
        ret
Lend_dyn_make_lens

        ALIGN 4
; -----| build canonical Huffman codes
asmgz_dyn_build_codes
        EXPORT asmgz_dyn_build_codes
        sub sp, sp, #112
        stp x19, x20, [sp, #64]
        stp x21, x22, [sp, #80]
        stp x29, x30, [sp, #96]
        add x29, sp, #96
        mov x19, x0
        mov x20, x1
        mov w21, w2
        mov x22, sp
        stp xzr, xzr, [x22, #0]
        stp xzr, xzr, [x22, #16]
        stp xzr, xzr, [x22, #32]
        stp xzr, xzr, [x22, #48]
        mov w3, #0
Ldbc_count
        cmp w3, w21
        bhs Ldbc_count_done
        ldrb w4, [x19, x3]
        cbz w4, Ldbc_count_next
        ldrh w5, [x22, x4, lsl #1]
        add w5, w5, #1
        strh w5, [x22, x4, lsl #1]
Ldbc_count_next
        add w3, w3, #1
        b Ldbc_count
Ldbc_count_done
        mov w4, #0
        mov w5, #1
        add x6, x22, #32
Ldbc_next
        cmp w5, #15
        bhi Ldbc_next_done
        sub w7, w5, #1
        ldrh w7, [x22, x7, lsl #1]
        add w4, w4, w7
        lsl w4, w4, #1
        strh w4, [x6, x5, lsl #1]
        add w5, w5, #1
        b Ldbc_next
Ldbc_next_done
        mov w3, #0
Ldbc_sym
        cmp w3, w21
        bhs Ldbc_done
        ldrb w4, [x19, x3]
        cbz w4, Ldbc_sym_next
        ldrh w5, [x6, x4, lsl #1]
        add w7, w5, #1
        strh w7, [x6, x4, lsl #1]
        rbit w8, w5
        lsr w8, w8, #16
        mov w10, #16
        sub w10, w10, w4
        lsr w8, w8, w10
        strh w8, [x20, x3, lsl #1]
Ldbc_sym_next
        add w3, w3, #1
        b Ldbc_sym
Ldbc_done
        ldp x29, x30, [sp, #96]
        ldp x21, x22, [sp, #80]
        ldp x19, x20, [sp, #64]
        add sp, sp, #112
        ret
Lend_dyn_build_codes

        ALIGN 4
; -----| clear per-block token state and symbol counts
asmgz_dyn_clear_block
        EXPORT asmgz_dyn_clear_block
        str wzr, [x0, #D_POS]
        str wzr, [x0, #D_AUX]
        str wzr, [x0, #D_AUX3]
        str wzr, [x0, #D_BLOCK_FINAL]
        ADD_OFF x1, x0, D_DYN_LIT_COUNT
        mov w2, #335
Lcb_zero
        strh wzr, [x1], #2
        sub w2, w2, #1
        cbnz w2, Lcb_zero
        ret

        ALIGN 4
; -----| keep the last 32 KiB of window history and fix hash positions
asmgz_dyn_shift
        EXPORT asmgz_dyn_shift
        ldr w1, [x0, #D_BUF_LEN]
        movz w3, #0x8000
        cmp w1, w3
        bls Lsh_keep
        sub w2, w1, w3
        ADD_OFF x3, x0, D_WINDOW
        add x4, x3, x2
        mov x5, x3
        mov w6, #4096
Lsh_copy
        ldr x7, [x4], #8
        str x7, [x5], #8
        subs w6, w6, #1
        bne Lsh_copy
        ADD_OFF x4, x0, D_HEAD
        mov w5, #0
        mov w8, #4096
Lsh_loop
        ldrh w6, [x4, x5, lsl #1]
        movz w7, #0xffff
        cmp w6, w7
        beq Lsh_next
        cmp w6, w2
        blo Lsh_drop
        sub w6, w6, w2
        strh w6, [x4, x5, lsl #1]
        b Lsh_next
Lsh_drop
        strh w7, [x4, x5, lsl #1]
Lsh_next
        add w5, w5, #1
        cmp w5, w8
        blo Lsh_loop
        movz w1, #0x8000
Lsh_keep
        str w1, [x0, #D_HIST_LEN]
        str w1, [x0, #D_BUF_LEN]
        ret

        ALIGN 4
; -----| tokenize one segment or finish the accumulated block
asmgz_dyn_prepare
        EXPORT asmgz_dyn_prepare
        sub sp, sp, #96
        stp x19, x20, [sp, #0]
        stp x21, x22, [sp, #16]
        stp x23, x24, [sp, #32]
        stp x25, x26, [sp, #48]
        stp x27, x28, [sp, #64]
        stp x29, x30, [sp, #80]
        add x29, sp, #80
        mov x19, x0
    cbnz w1, Ldp_finish_entry
    ldr w0, [x19, #D_LEVEL]
    sub w0, w0, #1
    cmp w0, #8
    bls Ldp_level_max
    mov w0, #8
Ldp_level_max
    LOAD_ADDR x1, asmgz_level_maxlen
    ldrh w20, [x1, x0, lsl #1]
    ldr w21, [x19, #D_AUX3]
    ldr w22, [x19, #D_HIST_LEN]
    ldr w24, [x19, #D_MATCH_DIST]
    ldr w23, [x19, #D_BUF_LEN]
    ; x30 is saved at [sp, #80] by the prologue. Use it as the chain base and
    ; reload it after the helper calls below.
    ADD_OFF x30, x19, D_DYN_CHAIN
    ; Clear the hash head table and rebuild it, plus the chain ring, from the
    ; 32 KiB history. The window shift does not need to adjust these again.
    ADD_OFF x10, x19, D_HEAD
    movz w0, #0xffff
    mov w1, #4096
Ldp_clear_head
    strh w0, [x10], #2
    subs w1, w1, #1
    bne Ldp_clear_head
    cbz w22, Ldp_rebuild_done
    ADD_OFF x5, x19, D_WINDOW
    ADD_OFF x10, x19, D_HEAD
    movz w14, #0xca6b
    movk w14, #0x85eb, lsl #16
    mov w9, #0
Ldp_rebuild_loop
    ldr w0, [x5, x9]
    mul w0, w0, w14
    lsr w0, w0, #20
    ldrh w1, [x10, x0, lsl #1]
    strh w9, [x10, x0, lsl #1]
    and w2, w9, #0x3fff
    strh w1, [x30, x2, lsl #1]
    add w9, w9, #1
    cmp w9, w22
    blo Ldp_rebuild_loop
Ldp_rebuild_done
    cmp w23, #3
    blo Ldp_tail_start
    sub w23, w23, #2
Ldp_count_loop
    cmp w22, w23
    bhs Ldp_count_tail
    ; Hash the current 4 bytes and insert the current position.
    ADD_OFF x5, x19, D_WINDOW
    add x6, x5, x22
    ldr w0, [x6]
    movz w14, #0xca6b
    movk w14, #0x85eb, lsl #16
    mul w0, w0, w14
    lsr w0, w0, #20
    ADD_OFF x10, x19, D_HEAD
    ldrh w25, [x10, x0, lsl #1]
    strh w22, [x10, x0, lsl #1]
    and w1, w22, #0x3fff
    strh w25, [x30, x1, lsl #1]
    ; Longest match that fits in this segment and the level limit.
    sub w28, w23, w22
    add w28, w28, #2
    cmp w28, #258
    bls Ldp_max_ok
    mov w28, #258
Ldp_max_ok
    cmp w28, w20
    csel w28, w20, w28, hi
    ; A repeated last distance is checked directly.
    cbz w24, Ldp_chain_start
    cmp w22, w24
    blo Ldp_chain_start
    sub w0, w22, w24
    add x7, x5, x0
    ldr w1, [x7]
    ldr w2, [x6]
    cmp w1, w2
    bne Ldp_chain_start
    mov w25, w0
    mov w27, #2
    mov w26, #0
    mov w9, #0
Ldp_rep_cmp
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_rep_diff
    add w9, w9, #8
    cmp w9, w28
    bhs Ldp_rep_cmp_done
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_rep_diff
    add w9, w9, #8
    cmp w9, w28
    blo Ldp_rep_cmp
    b Ldp_rep_cmp_done
Ldp_rep_diff
    rbit x8, x8
    clz x8, x8
    lsr w8, w8, #3
    add w9, w9, w8
Ldp_rep_cmp_done
    cmp w9, w28
    bls Ldp_rep_len_ok
    mov w9, w28
Ldp_rep_len_ok
    mov w27, w9
    mov w26, w24
    b Ldp_after_match_found
Ldp_chain_start
    mov w27, #2
    mov w26, #0
    mov w11, #DEFLATE_MAX_CHAIN
Ldp_chain_loop
    movz w0, #0xffff
    cmp w25, w0
    beq Ldp_chain_done
    cbz w11, Ldp_chain_done
    subs w0, w22, w25
    bls Ldp_chain_done
    cmp w0, #8, lsl #12
    bhi Ldp_chain_done
    add x7, x5, x25
    ldrb w1, [x7]
    ldrb w2, [x6]
    cmp w1, w2
    beq Ldp_chain_cmp
    mov w1, #DEFLATE_MAX_CHAIN
    cmp w11, w1
    bne Ldp_chain_next
    mov w11, #DEFLATE_CHAIN_GATE
    b Ldp_chain_next
Ldp_chain_cmp
    mov w9, #0
Ldp_cmp8
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_diff
    add w9, w9, #8
    cmp w9, w28
    bhs Ldp_cmp_done
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_diff
    add w9, w9, #8
    cmp w9, w28
    blo Ldp_cmp8
    b Ldp_cmp_done
Ldp_diff
    rbit x8, x8
    clz x8, x8
    lsr w8, w8, #3
    add w9, w9, w8
Ldp_cmp_done
    cmp w9, w28
    bls Ldp_len_ok
    mov w9, w28
Ldp_len_ok
    cmp w9, w27
    bls Ldp_chain_next
    mov w27, w9
    sub w26, w22, w25
    cmp w9, w28
    bhs Ldp_chain_done
Ldp_chain_next
    sub w11, w11, #1
    sub w0, w22, w25
    cmp w0, #4, lsl #12
    bhs Ldp_chain_done
    mov w12, w25
    and w13, w25, #0x3fff
    ldrh w25, [x30, x13, lsl #1]
    cmp w25, w12
    bhs Ldp_chain_done
    b Ldp_chain_loop
Ldp_chain_done
    cbz w26, Ldp_count_lit
Ldp_after_match_found
    ; Lazy check at the next position when the match can still grow.
    cmp w27, w28
    bhs Ldp_emit_match
    add w0, w22, #1
    cmp w0, w23
    bhs Ldp_emit_match
    mov w17, w27
    mov w15, w26
    sub w28, w23, w22
    add w28, w28, #1
    cmp w28, #258
    bls Ldp_lazy_max_ok
    mov w28, #258
Ldp_lazy_max_ok
    cmp w28, w20
    csel w28, w20, w28, hi
    ADD_OFF x5, x19, D_WINDOW
    add x6, x5, x22
    add x6, x6, #1
    ldr w0, [x6]
    movz w14, #0xca6b
    movk w14, #0x85eb, lsl #16
    mul w0, w0, w14
    lsr w0, w0, #20
    ADD_OFF x10, x19, D_HEAD
    ldrh w25, [x10, x0, lsl #1]
    mov w27, w17
    mov w26, #0
    mov w11, #DEFLATE_MAX_CHAIN
Ldp_lazy_loop
    movz w0, #0xffff
    cmp w25, w0
    beq Ldp_lazy_done
    cbz w11, Ldp_lazy_done
    add w0, w22, #1
    subs w0, w0, w25
    bls Ldp_lazy_done
    cmp w0, #8, lsl #12
    bhi Ldp_lazy_done
    add x7, x5, x25
    ldrb w1, [x7]
    ldrb w2, [x6]
    cmp w1, w2
    beq Ldp_lazy_cmp
    mov w1, #DEFLATE_MAX_CHAIN
    cmp w11, w1
    bne Ldp_lazy_next
    mov w11, #DEFLATE_CHAIN_GATE
    b Ldp_lazy_next
Ldp_lazy_cmp
    mov w9, #0
Ldp_lazy_cmp8
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_lazy_diff
    add w9, w9, #8
    cmp w9, w28
    bhs Ldp_lazy_cmp_done
    ldr x8, [x7, x9]
    ldr x10, [x6, x9]
    eor x8, x8, x10
    cbnz x8, Ldp_lazy_diff
    add w9, w9, #8
    cmp w9, w28
    blo Ldp_lazy_cmp8
    b Ldp_lazy_cmp_done
Ldp_lazy_diff
    rbit x8, x8
    clz x8, x8
    lsr w8, w8, #3
    add w9, w9, w8
Ldp_lazy_cmp_done
    cmp w9, w28
    bls Ldp_lazy_len_ok
    mov w9, w28
Ldp_lazy_len_ok
    cmp w9, w27
    bls Ldp_lazy_next
    mov w27, w9
    add w0, w22, #1
    sub w26, w0, w25
    cmp w9, w28
    bhs Ldp_lazy_done
Ldp_lazy_next
    sub w11, w11, #1
    add w0, w22, #1
    sub w0, w0, w25
    cmp w0, #4, lsl #12
    bhs Ldp_lazy_done
    mov w12, w25
    and w13, w25, #0x3fff
    ldrh w25, [x30, x13, lsl #1]
    cmp w25, w12
    bhs Ldp_lazy_done
    b Ldp_lazy_loop
Ldp_lazy_done
    cmp w27, w17
    bhi Ldp_count_lit
    mov w27, w17
    mov w26, w15
Ldp_emit_match
    mov w24, w26
    mov w8, #1
    str w8, [x19, #D_AUX]
    ADD_OFF x6, x19, D_DYN_TOKENS
    add x6, x6, x21
    mov w7, #0x8000
    orr w7, w7, w27
    strh w7, [x6]
    strh w26, [x6, #2]
    add w21, w21, #4
    ; Insert interior match positions for short matches only.
    cmp w27, #32
    bhi Ldp_ins_done
    add w0, w22, #1
    add w1, w22, w27
    ldr w2, [x19, #D_BUF_LEN]
    sub w2, w2, #3
    cmp w1, w2
    csel w1, w2, w1, hi
    ADD_OFF x5, x19, D_WINDOW
    ADD_OFF x10, x19, D_HEAD
    movz w4, #0xca6b
    movk w4, #0x85eb, lsl #16
    cmp w0, w1
    bhs Ldp_ins_done
Ldp_emit_hash_loop
    ldr w3, [x5, x0]
    mul w3, w3, w4
    lsr w3, w3, #20
    ldrh w6, [x10, x3, lsl #1]
    strh w0, [x10, x3, lsl #1]
    and w7, w0, #0x3fff
    strh w6, [x30, x7, lsl #1]
    add w0, w0, #1
    cmp w0, w1
    blo Ldp_emit_hash_loop
Ldp_ins_done
    add w22, w22, w27
    mov w0, w27
    bl asmgz_len_code
    ADD_OFF x5, x19, D_DYN_LIT_COUNT
    ldrh w6, [x5, x0, lsl #1]
    add w6, w6, #1
    strh w6, [x5, x0, lsl #1]
    mov w0, w26
    bl asmgz_dist_code
    ADD_OFF x5, x19, D_DYN_DIST_COUNT
    ldrh w6, [x5, x0, lsl #1]
    add w6, w6, #1
    strh w6, [x5, x0, lsl #1]
    ; x30 is saved at [sp, #80] by the prologue. Use it as the chain base and
    ; reload it after the helper calls below.
    ; Reload the chain base after the helper calls clobbered x30.
    ADD_OFF x30, x19, D_DYN_CHAIN
    b Ldp_count_loop
Ldp_count_lit
    ADD_OFF x5, x19, D_WINDOW
    ldrb w0, [x5, x22]
    ADD_OFF x5, x19, D_DYN_LIT_COUNT
    ldrh w6, [x5, x0, lsl #1]
    add w6, w6, #1
    strh w6, [x5, x0, lsl #1]
    ADD_OFF x5, x19, D_DYN_TOKENS
    add x5, x5, x21
    strh w0, [x5]
    add w21, w21, #2
    add w22, w22, #1
    b Ldp_count_loop
Ldp_count_tail
    add w23, w23, #2
Ldp_tail_start
    cmp w22, w23
    bhs Ldp_count_done
Ldp_tail_lit
    ADD_OFF x5, x19, D_WINDOW
    ldrb w0, [x5, x22]
    ADD_OFF x5, x19, D_DYN_LIT_COUNT
    ldrh w6, [x5, x0, lsl #1]
    add w6, w6, #1
    strh w6, [x5, x0, lsl #1]
    ADD_OFF x5, x19, D_DYN_TOKENS
    add x5, x5, x21
    strh w0, [x5]
    add w21, w21, #2
    add w22, w22, #1
    cmp w22, w23
    blo Ldp_tail_lit
Ldp_count_done
    str w21, [x19, #D_AUX3]
    str w24, [x19, #D_MATCH_DIST]
    b Ldp_ret
Ldp_finish_entry
        ADD_OFF x5, x19, D_DYN_LIT_COUNT
        ldrh w6, [x5, #512]
        add w6, w6, #1
        strh w6, [x5, #512]
        ADD_OFF x0, x19, D_DYN_LIT_COUNT
        mov w1, #286
        mov w2, #15
        ADD_OFF x3, x19, D_DYN_LIT_LENS
        bl asmgz_dyn_make_lens
        cmp w0, #2
        blt Ldp_fallback
        ADD_OFF x0, x19, D_DYN_DIST_COUNT
        mov w1, #30
        mov w2, #15
        ADD_OFF x3, x19, D_DYN_DIST_LENS
        bl asmgz_dyn_make_lens
        cmp w0, #0
        blt Ldp_fallback
        ADD_OFF x0, x19, D_DYN_LIT_LENS
        ADD_OFF x1, x19, D_DYN_LIT_CODES
        mov w2, #286
        bl asmgz_dyn_build_codes
        ADD_OFF x0, x19, D_DYN_DIST_LENS
        ADD_OFF x1, x19, D_DYN_DIST_CODES
        mov w2, #30
        bl asmgz_dyn_build_codes
        mov w4, #285
Ldp_hlit_loop
        cmp w4, #257
        blo Ldp_hlit_min
        ADD_OFF x5, x19, D_DYN_LIT_LENS
        ldrb w6, [x5, x4]
        cbnz w6, Ldp_hlit_found
        sub w4, w4, #1
        b Ldp_hlit_loop
Ldp_hlit_min
        mov w4, #256
Ldp_hlit_found
        add w4, w4, #1
        STR32 w4, x19, D_DYN_HLIT
        mov w4, #29
Ldp_hdist_loop
        cmp w4, #0
        blt Ldp_hdist_min
        ADD_OFF x5, x19, D_DYN_DIST_LENS
        ldrb w6, [x5, x4]
        cbnz w6, Ldp_hdist_found
        sub w4, w4, #1
        b Ldp_hdist_loop
Ldp_hdist_min
        mov w4, #0
Ldp_hdist_found
        add w4, w4, #1
        STR32 w4, x19, D_DYN_HDIST

        LDR32 w25, x19, D_DYN_HLIT
        LDR32 w26, x19, D_DYN_HDIST
        add w26, w25, w26
        mov w27, #0
        mov w28, #0
Ldp_rle_outer
        cmp w27, w26
        bhs Ldp_rle_done
        cmp w27, w25
        bhs Ldp_rle_getd1
        ADD_OFF x5, x19, D_DYN_LIT_LENS
        ldrb w23, [x5, x27]
        b Ldp_rle_got1
Ldp_rle_getd1
        sub w0, w27, w25
        ADD_OFF x5, x19, D_DYN_DIST_LENS
        ldrb w23, [x5, x0]
Ldp_rle_got1
        mov w24, #1
        add w27, w27, #1
Ldp_rle_count
        cmp w27, w26
        bhs Ldp_rle_count_done
        cmp w27, w25
        bhs Ldp_rle_getd2
        ADD_OFF x5, x19, D_DYN_LIT_LENS
        ldrb w22, [x5, x27]
        b Ldp_rle_got2
Ldp_rle_getd2
        sub w0, w27, w25
        ADD_OFF x5, x19, D_DYN_DIST_LENS
        ldrb w22, [x5, x0]
Ldp_rle_got2
        cmp w22, w23
        bne Ldp_rle_count_done
        add w24, w24, #1
        add w27, w27, #1
        b Ldp_rle_count
Ldp_rle_count_done
        ADD_OFF x6, x19, D_DYN_RLE
        cbnz w23, Ldp_rle_nonzero
Ldp_rle_z18_loop
        cmp w24, #11
        blo Ldp_rle_z17_loop
        mov w0, w24
        cmp w0, #138
        bls Lnum883
        mov w0, #138
Lnum883
        sub w1, w0, #11
        lsl w1, w1, #8
        mov w2, #18
        orr w1, w1, w2
        strh w1, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, w0
        b Ldp_rle_z18_loop
Ldp_rle_z17_loop
        cmp w24, #3
        blo Ldp_rle_zlit_loop
        mov w0, w24
        cmp w0, #10
        bls Lnum899
        mov w0, #10
Lnum899
        sub w1, w0, #3
        lsl w1, w1, #8
        mov w2, #17
        orr w1, w1, w2
        strh w1, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, w0
        b Ldp_rle_z17_loop
Ldp_rle_zlit_loop
        cbz w24, Ldp_rle_outer
        strh wzr, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, #1
        b Ldp_rle_zlit_loop
Ldp_rle_nonzero
        strh w23, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, #1
Ldp_rle_n16_loop
        cmp w24, #3
        blo Ldp_rle_nlit_loop
        mov w0, w24
        cmp w0, #6
        bls Lnum925
        mov w0, #6
Lnum925
        sub w1, w0, #3
        lsl w1, w1, #8
        orr w1, w1, #16
        strh w1, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, w0
        b Ldp_rle_n16_loop
Ldp_rle_nlit_loop
        cbz w24, Ldp_rle_outer
        strh w23, [x6, x28, lsl #1]
        add w28, w28, #1
        sub w24, w24, #1
        b Ldp_rle_nlit_loop
Ldp_rle_done
        STR32 w28, x19, D_DYN_RLE_LEN
        ADD_OFF x5, x19, D_DYN_CL_COUNT
        mov w0, #19
        mov w1, #0
Ldp_zero_cl
        strh wzr, [x5, x1, lsl #1]
        add w1, w1, #1
        cmp w1, w0
        blo Ldp_zero_cl
        mov w4, #0
Ldp_cl_count_loop
        cmp w4, w28
        bhs Ldp_cl_count_done
        ADD_OFF x5, x19, D_DYN_RLE
        ldrh w0, [x5, x4, lsl #1]
        and w0, w0, #255
        ADD_OFF x5, x19, D_DYN_CL_COUNT
        ldrh w1, [x5, x0, lsl #1]
        add w1, w1, #1
        strh w1, [x5, x0, lsl #1]
        add w4, w4, #1
        b Ldp_cl_count_loop
Ldp_cl_count_done
        ADD_OFF x0, x19, D_DYN_CL_COUNT
        mov w1, #19
        mov w2, #7
        ADD_OFF x3, x19, D_DYN_CL_LENS
        bl asmgz_dyn_make_lens
        cmp w0, #2
        blt Ldp_fallback
        ADD_OFF x0, x19, D_DYN_CL_LENS
        ADD_OFF x1, x19, D_DYN_CL_CODES
        mov w2, #19
        bl asmgz_dyn_build_codes
        LOAD_ADDR x5, asmgz_cl_order
        mov w4, #18
Ldp_hclen_loop
        cmp w4, #3
        bls Ldp_hclen_min
        ldrb w0, [x5, x4]
        ADD_OFF x6, x19, D_DYN_CL_LENS
        ldrb w1, [x6, x0]
        cbnz w1, Ldp_hclen_found
        sub w4, w4, #1
        b Ldp_hclen_loop
Ldp_hclen_min
        mov w4, #3
Ldp_hclen_found
        add w4, w4, #1
        STR32 w4, x19, D_DYN_HCLEN
        mov w22, #0
        mov w4, #0
Ldp_wlit
        cmp w4, #286
        bhs Ldp_wlit_done
        ADD_OFF x5, x19, D_DYN_LIT_COUNT
        ldrh w0, [x5, x4, lsl #1]
        cbz w0, Ldp_wlit_next
        ADD_OFF x6, x19, D_DYN_LIT_LENS
        ldrb w1, [x6, x4]
        mul w0, w0, w1
        add w22, w22, w0
Ldp_wlit_next
        add w4, w4, #1
        b Ldp_wlit
Ldp_wlit_done
        mov w4, #0
Ldp_wdist
        cmp w4, #30
        bhs Ldp_wdist_done
        ADD_OFF x5, x19, D_DYN_DIST_COUNT
        ldrh w0, [x5, x4, lsl #1]
        cbz w0, Ldp_wdist_next
        ADD_OFF x6, x19, D_DYN_DIST_LENS
        ldrb w1, [x6, x4]
        mul w0, w0, w1
        add w22, w22, w0
Ldp_wdist_next
        add w4, w4, #1
        b Ldp_wdist
Ldp_wdist_done
        LDR32 w0, x19, D_DYN_HCLEN
        add w22, w22, w0, lsl #1
        add w22, w22, w0
        add w22, w22, #17
        mov w4, #0
Ldp_wrle
        cmp w4, w28
        bhs Ldp_wrle_done
        ADD_OFF x5, x19, D_DYN_RLE
        ldrh w0, [x5, x4, lsl #1]
        and w1, w0, #255
        ADD_OFF x5, x19, D_DYN_CL_LENS
        ldrb w2, [x5, x1]
        add w22, w22, w2
        cmp w1, #16
        beq Ldp_wrle16
        cmp w1, #17
        beq Ldp_wrle17
        cmp w1, #18
        beq Ldp_wrle18
        b Ldp_wrle_next
Ldp_wrle16
        add w22, w22, #2
        b Ldp_wrle_next
Ldp_wrle17
        add w22, w22, #3
        b Ldp_wrle_next
Ldp_wrle18
        add w22, w22, #7
Ldp_wrle_next
        add w4, w4, #1
        b Ldp_wrle
Ldp_wrle_done
        mov x0, x19
        bl asmgz_dyn_stored_cost
        ; Matched stored blocks copy raw bytes from the 32 KiB window.
        ldr w1, [x19, #D_POS]
        cmp w1, #8, lsl #12
        bls Ldp_cost_check
        movz w2, #0xffff
        cmp w1, w2
        bhi Ldp_sel_dyn
        ldr w1, [x19, #D_AUX]
        cbnz w1, Ldp_sel_dyn
Ldp_cost_check
        cmp w0, w22
        bhs Ldp_sel_dyn
        mov w0, #1
        b Ldp_ret
Ldp_sel_dyn
        mov w0, #2
        b Ldp_ret
Ldp_fallback
        ; Stored fallback can only copy from the window when the block fits.
        ldr w1, [x19, #D_POS]
        cmp w1, #8, lsl #12
        bls Ldp_fb_stored
        movz w2, #0xffff
        cmp w1, w2
        bhi Ldp_fb_bad
        ldr w1, [x19, #D_AUX]
        cbz w1, Ldp_fb_stored
Ldp_fb_bad
        mov w0, #-1
        b Ldp_ret
Ldp_fb_stored
        mov w0, #1
Ldp_ret
        ldp x29, x30, [sp, #80]
        ldp x27, x28, [sp, #64]
        ldp x25, x26, [sp, #48]
        ldp x23, x24, [sp, #32]
        ldp x21, x22, [sp, #16]
        ldp x19, x20, [sp, #0]
        add sp, sp, #96
        ret
Lend_dyn_prepare

        ALIGN 4
; -----| initialise compressor state with the default level
asmgz_deflate_init
        EXPORT asmgz_deflate_init
        mov w1, #9
        mov w2, #0
        b asmgz_deflate_init_format

        ALIGN 4
; -----| initialise compressor state with a level and format
asmgz_deflate_init_format
        EXPORT asmgz_deflate_init_format
        stp x29, x30, [sp, #-32]!
        mov x29, sp
        stp x19, x20, [sp, #16]
        cbz x0, Ldif_arg
        cmp w1, #1
        blo Ldif_arg
        cmp w1, #9
        bhi Ldif_arg
        cmp w2, #2
        bhi Ldif_arg
        mov x19, x0
        mov w20, w1
        orr w20, w20, w2, lsl #16
        bl asmgz_deflate_reset
        and w1, w20, #0xff
        lsr w2, w20, #16
        str w1, [x19, #D_LEVEL]
        STR32 w2, x19, D_FORMAT
        mov w0, #0
        b Ldif_out
Ldif_arg
        mov w0, #-1
Ldif_out
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lend_deflate_init_format

        ALIGN 4
; -----| initialise compressor state with a level
asmgz_deflate_init_level
        EXPORT asmgz_deflate_init_level
        mov w2, #0
        b asmgz_deflate_init_format

        ALIGN 4
; -----| reset compressor state to the default level
asmgz_deflate_reset
        EXPORT asmgz_deflate_reset
        stp x29, x30, [sp, #-32]!
        mov x29, sp
        str x19, [sp, #16]
        cbz x0, Ldr_arg
        mov x19, x0
        stp xzr, xzr, [x19, #0]
        stp xzr, xzr, [x19, #16]
        stp xzr, xzr, [x19, #32]
        stp xzr, xzr, [x19, #48]
        stp xzr, xzr, [x19, #64]
        stp xzr, xzr, [x19, #80]
        str xzr, [x19, #96]
        STR32 wzr, x19, D_FORMAT
        mov w0, #-1
        str w0, [x19, #D_CRC]
        bl asmgz_cpu_pclmul
        str w0, [x19, #D_CRC_OPT]
        mov w0, #9
        str w0, [x19, #D_LEVEL]
        mov w0, #0
        b Ldr_out
Ldr_arg
        mov w0, #-1
Ldr_out
        ldr x19, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lend_deflate_reset

        ALIGN 4
; -----| compress input to a gzip, zlib, or raw DEFLATE stream
asmgz_deflate
        EXPORT asmgz_deflate
        stp x29, x30, [sp, #-144]!
        mov x29, sp
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        stp x27, x28, [sp, #80]
        str x1, [sp, #96]
        str x2, [sp, #104]
        str x3, [sp, #112]
        str x4, [sp, #120]
        mov x19, x0
        mov w20, w5
        cbz x19, Ldef_err_arg
        ldr x5, [x1]
        str x5, [x19, #D_INPTR]
        ldr x5, [x2]
        str x5, [x19, #D_INLEFT]
        ldr x5, [x3]
        str x5, [x19, #D_OUTPTR]
        ldr x5, [x4]
        str x5, [x19, #D_OUTLEFT]
        cbz w20, Ldef_dispatch
        cmp w20, #1
        bne Ldef_err_state
        mov w5, #1
        str w5, [x19, #D_FINISHING]
Ldef_dispatch
        ldr w0, [x19, #D_PHASE]
        cmp w0, #DF_DYN_EOB
        bhi Ldef_err_state
        LOAD_ADDR x1, asmgz_deflate_jt
        ldrsw x2, [x1, x0, lsl #2]
        add x1, x1, x2
        br x1
Ldf_head
        LDR32 w0, x19, D_FORMAT
        cmp w0, #FMT_RAW
        beq Ldf_head_raw
        cmp w0, #FMT_ZLIB
        beq Ldf_head_zlib
        ldr w0, [x19, #D_HDR_IDX]
        cbnz w0, Ldf_head_flush
        ldr w0, [x19, #D_CRC]
        cmp w0, #-1
        beq Ldf_head_flush
        mov w0, #-1
        str w0, [x19, #D_CRC]
        mov w0, #9
        str w0, [x19, #D_LEVEL]
        bl asmgz_cpu_pclmul
        str w0, [x19, #D_CRC_OPT]
        b Ldf_head_flush
Ldf_head_zlib
        mov w0, #1
        str w0, [x19, #D_CRC]
Ldf_head_flush
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        ldr w0, [x19, #D_HDR_IDX]
        LDR32 w3, x19, D_FORMAT
        cmp w3, #FMT_ZLIB
        beq Ldf_head_zsel
        cmp w0, #10
        bhs Ldf_head_done
        LOAD_ADDR x1, asmgz_gzip_header
        b Ldf_head_emit
Ldf_head_zsel
        cmp w0, #2
        bhs Ldf_head_done
        LOAD_ADDR x1, asmgz_zlib_header
Ldf_head_emit
        ldrb w1, [x1, x0]
        mov w2, #8
        mov x0, x19
        bl asmgz_def_put
        ldr w0, [x19, #D_HDR_IDX]
        add w0, w0, #1
        str w0, [x19, #D_HDR_IDX]
        b Ldf_head_flush
Ldf_head_raw
        b Ldf_head_done
Ldf_head_done
        str wzr, [x19, #D_HIST_LEN]
        str wzr, [x19, #D_MATCH_DIST]
        ADD_OFF x0, x19, D_HEAD
        movz w2, #0xffff
        mov w1, #4096
Ldf_head_zero
        strh w2, [x0], #2
        sub w1, w1, #1
        cbnz w1, Ldf_head_zero
        mov x0, x19
        bl asmgz_dyn_clear_block
        mov w0, #DF_FILL
        str w0, [x19, #D_PHASE]
Ldf_fill
Ldf_fill_loop
        ldr w4, [x19, #D_BUF_LEN]
        ldr w6, [x19, #D_HIST_LEN]
        movz w7, #0x7fff
        add w6, w6, w7
        cmp w4, w6
        bhs Ldf_fill_ready
        ldr x5, [x19, #D_INLEFT]
        cbz x5, Ldf_fill_ready
        sub w6, w6, w4
        cmp x5, x6
        csel x6, x5, x6, lo
        mov x25, x6
        ldr x26, [x19, #D_INPTR]
        ADD_OFF x7, x19, D_WINDOW
        add x7, x7, x4
        mov x8, x26
        mov x9, x25
Ldf_fill_copy8
        cmp x9, #8
        blo Ldf_fill_bytes
        ldr x10, [x8], #8
        str x10, [x7], #8
        sub x9, x9, #8
        b Ldf_fill_copy8
Ldf_fill_bytes
        cbz x9, Ldf_fill_copied
Ldf_fill_byte
        ldrb w10, [x8], #1
        strb w10, [x7], #1
        subs x9, x9, #1
        bne Ldf_fill_byte
Ldf_fill_copied
        ldr x8, [x19, #D_INPTR]
        add x8, x8, x25
        str x8, [x19, #D_INPTR]
        ldr x8, [x19, #D_INLEFT]
        sub x8, x8, x25
        str x8, [x19, #D_INLEFT]
        ldr w4, [x19, #D_BUF_LEN]
        add w4, w4, w25
        str w4, [x19, #D_BUF_LEN]
        ldr w4, [x19, #D_TOTAL_IN]
        add w4, w4, w25
        str w4, [x19, #D_TOTAL_IN]
        ldr w0, [x19, #D_CRC]
        mov x1, x26
        mov x2, x25
        LDR32 w3, x19, D_FORMAT
        cmp w3, #FMT_RAW
        beq Ldf_fill_crc_done
        cmp w3, #FMT_ZLIB
        beq Ldf_fill_adler
        ldr w3, [x19, #D_CRC_OPT]
        cbz w3, Ldf_fill_crc_tab
        bl asmgz_crc_pclmul
        b Ldf_fill_crc_done
Ldf_fill_crc_tab
        bl asmgz_crc_raw
        b Ldf_fill_crc_done
Ldf_fill_adler
        bl asmgz_adler32_update
Ldf_fill_crc_done
        str w0, [x19, #D_CRC]
        b Ldf_fill_loop
Ldf_fill_ready
        ldr w0, [x19, #D_BUF_LEN]
        ldr w1, [x19, #D_HIST_LEN]
        sub w0, w0, w1
        cbz w0, Ldf_no_segment
        movz w2, #0x7fff
        cmp w0, w2
        beq Ldf_do_segment
        ldr w2, [x19, #D_FINISHING]
        cbz w2, Ldef_need_in
        b Ldf_do_segment
Ldf_no_segment
        ldr w0, [x19, #D_FINISHING]
        cbz w0, Ldef_need_in
        mov w25, #1
        b Ldf_set_final
Ldf_do_segment
        ldr w1, [x19, #D_POS]
        add w1, w1, w0
        str w1, [x19, #D_POS]
        mov x0, x19
        mov w1, #0
        bl asmgz_dyn_prepare
        mov x0, x19
        bl asmgz_dyn_shift
        ldr w0, [x19, #D_FINISHING]
        cbz w0, Ldf_check_cap
        ldr x0, [x19, #D_INLEFT]
        cbnz x0, Ldf_check_cap
        mov w25, #1
        b Ldf_set_final
Ldf_check_cap
        ldr w0, [x19, #D_AUX3]
        MOV64 x1, DEFLATE_TOKEN_FLUSH
        cmp w0, w1
        bls Ldf_fill
        mov w25, #0
Ldf_set_final
        str w25, [x19, #D_BLOCK_FINAL]
        mov w0, #DF_BLOCK
        str w0, [x19, #D_PHASE]
Ldf_block
        mov x0, x19
        mov w1, #1
        bl asmgz_dyn_prepare
        cmp w0, #2
        beq Ldf_choose_dynamic
        cmp w0, #1
        bne Ldef_err_state
Ldf_choose_stored
        ldr w0, [x19, #D_POS]
        str w0, [x19, #D_AUX2]
        str wzr, [x19, #D_POS]
        mov w0, #DF_ST_HDR
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_choose_dynamic
        mov w0, #DF_DYN_HDR
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_st_hdr
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        ldr w4, [x19, #D_OCNT]
        add w4, w4, #3
        neg w4, w4
        and w4, w4, #7
        add w2, w4, #3
        ldr w0, [x19, #D_AUX2]
        uxth w1, w0
        mvn w3, w1
        and w3, w3, #0xffff
        lsl w3, w3, #16
        orr w1, w1, w3
        lsl x1, x1, x2
        ldr w3, [x19, #D_BLOCK_FINAL]
        orr x1, x1, x3
        add w2, w2, #32
        mov x0, x19
        bl asmgz_def_put
        mov w0, #DF_ST_COPY
        str w0, [x19, #D_PHASE]
Ldf_st_copy
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cbnz w0, Ldef_need_out
Ldf_st_copy_loop
        ldr w4, [x19, #D_AUX2]
        ldr w5, [x19, #D_POS]
        sub w4, w4, w5
        cbz w4, Ldf_st_copy_done
        ldr x6, [x19, #D_OUTLEFT]
        cbz x6, Ldef_need_out
        mov w7, w4
        cmp x6, x7
        csel x7, x6, x7, lo
        ldr x9, [x19, #D_OUTPTR]
        ldr w10, [x19, #D_AUX]
        cbnz w10, Ldf_st_copy_window
        ADD_OFF x8, x19, D_DYN_TOKENS
        add x8, x8, x5, lsl #1
        mov x10, x8
        mov x11, x9
        mov x12, x7
Ldf_st_copy_lit
        ldrb w13, [x10]
        strb w13, [x11], #1
        add x10, x10, #2
        subs x12, x12, #1
        bne Ldf_st_copy_lit
        b Ldf_st_copy_advance
Ldf_st_copy_window
        ldr w10, [x19, #D_HIST_LEN]
        ldr w11, [x19, #D_AUX2]
        sub w10, w10, w11
        add w10, w10, w5
        ADD_OFF x8, x19, D_WINDOW
        add x8, x8, x10
        mov x10, x8
        mov x11, x9
        mov x12, x7
Ldf_st_copy8
        cmp x12, #8
        blo Ldf_st_copy_bytes
        ldr x13, [x10], #8
        str x13, [x11], #8
        sub x12, x12, #8
        b Ldf_st_copy8
Ldf_st_copy_bytes
        cbz x12, Ldf_st_copy_advance
Ldf_st_copy_byte
        ldrb w13, [x10], #1
        strb w13, [x11], #1
        subs x12, x12, #1
        bne Ldf_st_copy_byte
Ldf_st_copy_advance
        add x9, x9, x7
        str x9, [x19, #D_OUTPTR]
        ldr x6, [x19, #D_OUTLEFT]
        sub x6, x6, x7
        str x6, [x19, #D_OUTLEFT]
        ldr w5, [x19, #D_POS]
        add w5, w5, w7
        str w5, [x19, #D_POS]
        b Ldf_st_copy_loop
Ldf_st_copy_done
        ldr w4, [x19, #D_BLOCK_FINAL]
        cbnz w4, Ldf_st_final
        mov w0, #DF_NEXT
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_st_final
        mov w0, #DF_PAD
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_dyn_hdr
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        ldr w1, [x19, #D_BLOCK_FINAL]
        orr w1, w1, #4
        mov w2, #3
        mov x0, x19
        bl asmgz_def_put
        LDR32 w1, x19, D_DYN_HLIT
        sub w1, w1, #257
        mov w2, #5
        mov x0, x19
        bl asmgz_def_put
        LDR32 w1, x19, D_DYN_HDIST
        sub w1, w1, #1
        mov w2, #5
        mov x0, x19
        bl asmgz_def_put
        LDR32 w1, x19, D_DYN_HCLEN
        sub w1, w1, #4
        mov w2, #4
        mov x0, x19
        bl asmgz_def_put
        STR32 wzr, x19, D_DYN_IDX
        mov w0, #DF_DYN_CL
        str w0, [x19, #D_PHASE]
Ldf_dyn_cl
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        LDR32 w4, x19, D_DYN_IDX
        LDR32 w5, x19, D_DYN_HCLEN
        cmp w4, w5
        bhs Ldf_dyn_cl_done
        LOAD_ADDR x6, asmgz_cl_order
        ldrb w6, [x6, x4]
        ADD_OFF x7, x19, D_DYN_CL_LENS
        ldrb w1, [x7, x6]
        mov w2, #3
        mov x0, x19
        bl asmgz_def_put
        LDR32 w4, x19, D_DYN_IDX
        add w4, w4, #1
        STR32 w4, x19, D_DYN_IDX
        b Ldf_dyn_cl
Ldf_dyn_cl_done
        STR32 wzr, x19, D_DYN_RLE_POS
        mov w0, #DF_DYN_RLE
        str w0, [x19, #D_PHASE]
Ldf_dyn_rle
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        LDR32 w4, x19, D_DYN_RLE_POS
        LDR32 w5, x19, D_DYN_RLE_LEN
        cmp w4, w5
        bhs Ldf_dyn_rle_done
        ADD_OFF x6, x19, D_DYN_RLE
        ldrh w7, [x6, x4, lsl #1]
        lsr w8, w7, #8
        str w8, [x19, #D_AUX]
        and w9, w7, #0xff
        str w9, [x19, #D_AUX2]
        ADD_OFF x6, x19, D_DYN_CL_LENS
        ldrb w2, [x6, x9]
        cbz w2, Ldef_err_state
        ADD_OFF x6, x19, D_DYN_CL_CODES
        ldrh w1, [x6, x9, lsl #1]
        mov x0, x19
        bl asmgz_def_put
        LDR32 w9, x19, D_AUX2
        mov w2, #0
        cmp w9, #16
        beq Ldf_dyn_rle16
        cmp w9, #17
        beq Ldf_dyn_rle17
        cmp w9, #18
        beq Ldf_dyn_rle18
        b Ldf_dyn_rle_advance
Ldf_dyn_rle16
        mov w2, #2
        b Ldf_dyn_rle_bits
Ldf_dyn_rle17
        mov w2, #3
        b Ldf_dyn_rle_bits
Ldf_dyn_rle18
        mov w2, #7
Ldf_dyn_rle_bits
        ldr w1, [x19, #D_AUX]
        mov x0, x19
        bl asmgz_def_put
Ldf_dyn_rle_advance
        LDR32 w4, x19, D_DYN_RLE_POS
        add w4, w4, #1
        STR32 w4, x19, D_DYN_RLE_POS
        b Ldf_dyn_rle
Ldf_dyn_rle_done
        str wzr, [x19, #D_POS]
        mov w0, #DF_DYN_TOK
        str w0, [x19, #D_PHASE]
Ldf_dyn_tok
        ldr x21, [x19, #D_OUTPTR]
        ldr x22, [x19, #D_OUTLEFT]
        ldr x23, [x19, #D_OBITS]
        ldr w24, [x19, #D_OCNT]
        ldr w25, [x19, #D_POS]
Ldf_tok_loop
        cmp w24, #8
        blo Ldf_tok_room
        cbz x22, Ldf_tok_outfull
Ldf_tok_flush
        strb w23, [x21], #1
        sub x22, x22, #1
        lsr x23, x23, #8
        sub w24, w24, #8
        cmp w24, #8
        blo Ldf_tok_room
        cbnz x22, Ldf_tok_flush
Ldf_tok_outfull
        str x21, [x19, #D_OUTPTR]
        str x22, [x19, #D_OUTLEFT]
        str x23, [x19, #D_OBITS]
        str w24, [x19, #D_OCNT]
        str w25, [x19, #D_POS]
        b Ldef_need_out
Ldf_tok_room
        ldr w4, [x19, #D_AUX3]
        cmp w25, w4
        bhs Ldf_tok_done
        ADD_OFF x6, x19, D_DYN_TOKENS
        add x6, x6, x25
        ldrh w26, [x6]
        ldrh w27, [x6, #2]
        add w25, w25, #2
        tst w26, #0x8000
        beq Ldf_dyn_lit
        and w26, w26, #0x7fff
        add w25, w25, #2
        b Ldf_dyn_match
Ldf_dyn_lit
        ADD_OFF x6, x19, D_DYN_LIT_LENS
        ldrb w2, [x6, x26]
        cbz w2, Ldf_tok_bad
        ADD_OFF x6, x19, D_DYN_LIT_CODES
        ldrh w1, [x6, x26, lsl #1]
        lsl x1, x1, x24
        orr x23, x23, x1
        add w24, w24, w2
        b Ldf_tok_loop
Ldf_dyn_match
        str w27, [x19, #D_MATCH_DIST]
        mov w0, w26
        bl asmgz_len_code
        mov w26, w0
        mov w27, w1
        mov w28, w2
        ADD_OFF x6, x19, D_DYN_LIT_LENS
        ldrb w2, [x6, x26]
        cbz w2, Ldf_tok_bad
        ADD_OFF x6, x19, D_DYN_LIT_CODES
        ldrh w1, [x6, x26, lsl #1]
        lsl x1, x1, x24
        orr x23, x23, x1
        add w24, w24, w2
        cbz w28, Ldf_dyn_no_lenextra
        lsl x1, x27, x24
        orr x23, x23, x1
        add w24, w24, w28
Ldf_dyn_no_lenextra
        ldr w0, [x19, #D_MATCH_DIST]
        bl asmgz_dist_code
        mov w26, w0
        mov w27, w1
        mov w28, w2
        ADD_OFF x6, x19, D_DYN_DIST_LENS
        ldrb w2, [x6, x26]
        cbz w2, Ldf_tok_bad
        ADD_OFF x6, x19, D_DYN_DIST_CODES
        ldrh w1, [x6, x26, lsl #1]
        lsl x1, x1, x24
        orr x23, x23, x1
        add w24, w24, w2
        cbz w28, Ldf_tok_loop
        lsl x1, x27, x24
        orr x23, x23, x1
        add w24, w24, w28
        b Ldf_tok_loop
Ldf_tok_bad
        str x21, [x19, #D_OUTPTR]
        str x22, [x19, #D_OUTLEFT]
        str x23, [x19, #D_OBITS]
        str w24, [x19, #D_OCNT]
        str w25, [x19, #D_POS]
        b Ldef_err_state
Ldf_tok_done
        str x21, [x19, #D_OUTPTR]
        str x22, [x19, #D_OUTLEFT]
        str x23, [x19, #D_OBITS]
        str w24, [x19, #D_OCNT]
        str w25, [x19, #D_POS]
        b Ldf_dyn_eob
Ldf_dyn_eob
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        ADD_OFF x6, x19, D_DYN_LIT_LENS
        ldrb w2, [x6, #256]
        cbz w2, Ldef_err_state
        ADD_OFF x6, x19, D_DYN_LIT_CODES
        ldrh w1, [x6, #512]
        mov x0, x19
        bl asmgz_def_put
        ldr w4, [x19, #D_BLOCK_FINAL]
        cbnz w4, Ldf_dyn_final
        mov w0, #DF_NEXT
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_dyn_final
        mov w0, #DF_PAD
        str w0, [x19, #D_PHASE]
Ldf_pad
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        ldr w4, [x19, #D_OCNT]
        neg w4, w4
        and w4, w4, #7
        ldr w5, [x19, #D_OCNT]
        add w5, w5, w4
        str w5, [x19, #D_OCNT]
        mov w0, #DF_TRAILER
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_next
        mov x0, x19
        bl asmgz_dyn_clear_block
        mov w0, #DF_FILL
        str w0, [x19, #D_PHASE]
        b Ldef_dispatch
Ldf_trailer
Ldf_trailer_loop
        mov x0, x19
        bl asmgz_def_flush
        ldr w0, [x19, #D_OCNT]
        cmp w0, #8
        bhs Ldef_need_out
        LDR32 w7, x19, D_FORMAT
        cmp w7, #FMT_RAW
        beq Ldf_trailer_done
        ldr w4, [x19, #D_TR_IDX]
        cmp w7, #FMT_ZLIB
        beq Ldf_ztrailer
        cmp w4, #8
        bhs Ldf_trailer_done
        mov w5, w4
        cmp w5, #4
        bhs Ldf_tr_isize
        ldr w6, [x19, #D_CRC]
        mvn w6, w6
        b Ldf_tr_shift
Ldf_ztrailer
        cmp w4, #4
        bhs Ldf_trailer_done
        mov w5, #3
        sub w5, w5, w4
        ldr w6, [x19, #D_CRC]
        b Ldf_tr_shift
Ldf_tr_isize
        ldr w6, [x19, #D_TOTAL_IN]
        sub w5, w5, #4
Ldf_tr_shift
        lsl w5, w5, #3
        lsr w6, w6, w5
        uxtb w1, w6
        mov w2, #8
        mov x0, x19
        bl asmgz_def_put
        ldr w4, [x19, #D_TR_IDX]
        add w4, w4, #1
        str w4, [x19, #D_TR_IDX]
        b Ldf_trailer_loop
Ldf_trailer_done
        mov w0, #DF_DONE
        str w0, [x19, #D_PHASE]
        b Ldef_ret_done
Ldf_done
        b Ldef_ret_done
Ldef_need_in
        mov w0, #2
        b Ldef_ret
Ldef_need_out
        mov w0, #3
        b Ldef_ret
Ldef_err_arg
        mov w0, #-1
        b Ldef_out_sync
Ldef_err_state
        mov w0, #-7
        b Ldef_ret
Ldef_ret_done
        mov w0, #1
Ldef_ret
        ldr x1, [sp, #96]
        ldr x2, [x19, #D_INPTR]
        str x2, [x1]
        ldr x1, [sp, #104]
        ldr x2, [x19, #D_INLEFT]
        str x2, [x1]
        ldr x1, [sp, #112]
        ldr x2, [x19, #D_OUTPTR]
        str x2, [x1]
        ldr x1, [sp, #120]
        ldr x2, [x19, #D_OUTLEFT]
        str x2, [x1]
Ldef_out_sync
        ldp x27, x28, [sp, #80]
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #144
        ret
Lend_deflate

        ALIGN 4
; -----| deflate phase jump table
asmgz_deflate_jt
        DCD Ldf_head - asmgz_deflate_jt
        DCD Ldf_fill - asmgz_deflate_jt
        DCD Ldf_block - asmgz_deflate_jt
        DCD Ldf_st_hdr - asmgz_deflate_jt
        DCD Ldf_st_copy - asmgz_deflate_jt
        DCD Ldf_pad - asmgz_deflate_jt
        DCD Ldf_trailer - asmgz_deflate_jt
        DCD Ldf_next - asmgz_deflate_jt
        DCD Ldf_done - asmgz_deflate_jt
        DCD Ldf_dyn_hdr - asmgz_deflate_jt
        DCD Ldf_dyn_cl - asmgz_deflate_jt
        DCD Ldf_dyn_rle - asmgz_deflate_jt
        DCD Ldf_dyn_tok - asmgz_deflate_jt
        DCD Ldf_dyn_eob - asmgz_deflate_jt

        AREA |.pdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
        DCD asmgz_dyn_make_lens
        RELOC 2
        DCD Lxdata_asmgz_dyn_make_lens
        RELOC 2
        DCD asmgz_dyn_build_codes
        RELOC 2
        DCD Lxdata_asmgz_dyn_build_codes
        RELOC 2
        DCD asmgz_dyn_prepare
        RELOC 2
        DCD Lxdata_asmgz_dyn_prepare
        RELOC 2
        DCD asmgz_deflate_init_format
        RELOC 2
        DCD Lxdata_asmgz_deflate_init_format
        RELOC 2
        DCD asmgz_deflate_reset
        RELOC 2
        DCD Lxdata_asmgz_deflate_reset
        RELOC 2
        DCD asmgz_deflate
        RELOC 2
        DCD Lxdata_asmgz_deflate
        RELOC 2

        AREA |.xdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
Lxdata_asmgz_dyn_make_lens
        DCD (((Lend_dyn_make_lens - asmgz_dyn_make_lens) >> 2) + (1 << 21) + (28 << 22) + (11 << 27))
        DCD 0xCA4A0AE2
        DCD 0xC986C908
        DCD 0xC882C804
        DCD 0xC103C000
        DCD 0xE3E3E300
        DCD 0xE3E3E3E3
        DCD 0xE4E3E3E3
        DCD 0xC908CA4A
        DCD 0xC804C986
        DCD 0xC000C882
        DCD 0xE400C103

Lxdata_asmgz_dyn_build_codes
        DCD (((Lend_dyn_build_codes - asmgz_dyn_build_codes) >> 2) + (1 << 21) + (9 << 22) + (4 << 27))
        DCD 0xC84C0CE2
        DCD 0x0708C88A
        DCD 0x8AC84CE4
        DCD 0xE40708C8

Lxdata_asmgz_dyn_prepare
        DCD (((Lend_dyn_prepare - asmgz_dyn_prepare) >> 2) + (1 << 21) + (15 << 22) + (7 << 27))
        DCD 0xCA4A0AE2
        DCD 0xC986C908
        DCD 0xC882C804
        DCD 0x4AE40600
        DCD 0x86C908CA
        DCD 0x82C804C9
        DCD 0xE40600C8

Lxdata_asmgz_deflate_init_format
        DCD (((Lend_deflate_init_format - asmgz_deflate_init_format) >> 2) + (1 << 21) + (5 << 22) + (3 << 27))
        DCD 0x83E102C8
        DCD 0x8302C8E4
        DCD 0xE3E3E3E4

Lxdata_asmgz_deflate_reset
        DCD (((Lend_deflate_reset - asmgz_deflate_reset) >> 2) + (1 << 21) + (5 << 22) + (3 << 27))
        DCD 0x83E102D0
        DCD 0x8302D0E4
        DCD 0xE3E3E3E4

Lxdata_asmgz_deflate
        DCD (((Lend_deflate - asmgz_deflate) >> 2) + (1 << 21) + (13 << 22) + (7 << 27))
        DCD 0x88C90ACA
        DCD 0x84C806C9
        DCD 0x91E102C8
        DCD 0xC90ACAE4
        DCD 0xC806C988
        DCD 0x9102C884
        DCD 0xE3E3E3E4

        END
