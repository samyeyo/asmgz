; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT asmgz_crc_tab
        IMPORT asmgz_pmull_k

        AREA |.text|, CODE, READONLY, ALIGN=2

        ALIGN 4
; -----| compute raw CRC-32 with the byte table
asmgz_crc_raw
        EXPORT asmgz_crc_raw
        LOAD_ADDR x9, asmgz_crc_tab
        cbz x2, Lcrc_done
Lcrc_1
        ldrb w10, [x1], #1
        eor w10, w10, w0
        and w10, w10, #0xff
        lsr w0, w0, #8
        ldr w11, [x9, x10, lsl #2]
        eor w0, w0, w11
        subs x2, x2, #1
        bne Lcrc_1
Lcrc_done
        ret

        ALIGN 4
; -----| update packed Adler-32 (s2 << 16 | s1) over x1[0..x2)
; Uses 5552-byte blocks so the accumulators stay below 2^32.
asmgz_adler32_update
        EXPORT asmgz_adler32_update
        and w3, w0, #0xffff
        lsr w4, w0, #16
        mov x5, x2
        cbz x5, Lad_done
        movz w10, #5552
Lad_block
        mov x6, x5
        cmp x6, x10
        bls Lad_n_ok
        mov x6, x10
Lad_n_ok
        sub x5, x5, x6
Lad_byte
        ldrb w7, [x1], #1
        add w3, w3, w7
        add w4, w4, w3
        subs x6, x6, #1
        bne Lad_byte
        mov w8, #65521
        udiv w9, w3, w8
        msub w3, w9, w8, w3
        udiv w9, w4, w8
        msub w4, w9, w8, w4
        cbnz x5, Lad_block
Lad_done
        lsl w4, w4, #16
        orr w0, w3, w4
        ret

        ALIGN 4
; -----| report whether the ARMv8 PMULL CRC path is available
asmgz_cpu_pclmul
        EXPORT asmgz_cpu_pclmul
        IF :DEF:ASMGZ_FORCE_CRC_TABLE
        mov w0, #0
        ELSE
        LOAD_ADDR x9, asmgz_cpu_cache
Lcpu_retry
        ldar w0, [x9]
        cmp w0, #1
        beq Lcpu_wait
        cbnz w0, Lcpu_cached
        ldaxr w1, [x9]
        cbnz w1, Lcpu_retry
        mov w2, #1
        stlxr w3, w2, [x9]
        cbnz w3, Lcpu_retry
        MOV64 x9, 0x7FFE0000
        ldrb w0, [x9, #0x292]
        cmp w0, #0
        cset w0, ne
        add w0, w0, #2
        LOAD_ADDR x9, asmgz_cpu_cache
        stlr w0, [x9]
Lcpu_cached
        sub w0, w0, #2
        ret
Lcpu_wait
        yield
        b Lcpu_retry
        ENDIF
        ret

        ALIGN 4
        IF :DEF:ASMGZ_FORCE_CRC_TABLE
; -----| route the CRC entry to the byte table
asmgz_crc_pclmul
        EXPORT asmgz_crc_pclmul
        b asmgz_crc_raw
        ELSE
; -----| compute raw CRC-32 with ARMv8 PMULL folding
asmgz_crc_pclmul
        EXPORT asmgz_crc_pclmul
        cmp x2, #64
        blo asmgz_crc_raw
        LOAD_ADDR x9, asmgz_pmull_k
        mov x3, x2
        and x2, x2, #0xfffffffffffffff0
        sub x3, x3, x2
        ldr q1, [x1]
        ldr q2, [x1, #16]
        ldr q3, [x1, #32]
        ldr q4, [x1, #48]
        movi v0.2d, #0
        fmov s0, w0
        eor v1.16b, v1.16b, v0.16b
        add x1, x1, #64
        sub x2, x2, #64
        cmp x2, #64
        blo Lpm_fold4
        ldr q5, [x9]
Lpm_loop64
        pmull v6.1q, v1.1d, v5.1d
        pmull2 v7.1q, v1.2d, v5.2d
        eor v1.16b, v6.16b, v7.16b
        ldr q6, [x1]
        eor v1.16b, v1.16b, v6.16b
        pmull v6.1q, v2.1d, v5.1d
        pmull2 v7.1q, v2.2d, v5.2d
        eor v2.16b, v6.16b, v7.16b
        ldr q6, [x1, #16]
        eor v2.16b, v2.16b, v6.16b
        pmull v6.1q, v3.1d, v5.1d
        pmull2 v7.1q, v3.2d, v5.2d
        eor v3.16b, v6.16b, v7.16b
        ldr q6, [x1, #32]
        eor v3.16b, v3.16b, v6.16b
        pmull v6.1q, v4.1d, v5.1d
        pmull2 v7.1q, v4.2d, v5.2d
        eor v4.16b, v6.16b, v7.16b
        ldr q6, [x1, #48]
        eor v4.16b, v4.16b, v6.16b
        add x1, x1, #64
        sub x2, x2, #64
        cmp x2, #64
        bhs Lpm_loop64
Lpm_fold4
        ldr q5, [x9, #16]
        pmull v6.1q, v1.1d, v5.1d
        pmull2 v7.1q, v1.2d, v5.2d
        eor v1.16b, v6.16b, v7.16b
        eor v1.16b, v1.16b, v2.16b
        pmull v6.1q, v1.1d, v5.1d
        pmull2 v7.1q, v1.2d, v5.2d
        eor v1.16b, v6.16b, v7.16b
        eor v1.16b, v1.16b, v3.16b
        pmull v6.1q, v1.1d, v5.1d
        pmull2 v7.1q, v1.2d, v5.2d
        eor v1.16b, v6.16b, v7.16b
        eor v1.16b, v1.16b, v4.16b
        cbz x2, Lpm_reduce
Lpm_loop16
        pmull v6.1q, v1.1d, v5.1d
        pmull2 v7.1q, v1.2d, v5.2d
        eor v1.16b, v6.16b, v7.16b
        ldr q6, [x1]
        eor v1.16b, v1.16b, v6.16b
        add x1, x1, #16
        sub x2, x2, #16
        cbnz x2, Lpm_loop16
Lpm_reduce
        movi v0.2d, #0
        mov v6.d[0], v5.d[1]
        mov v6.d[1], v5.d[0]
        pmull v6.1q, v6.1d, v1.1d
        movi v2.2d, #0
        mov v2.d[0], v1.d[1]
        eor v1.16b, v2.16b, v6.16b
        ushr v2.2d, v1.2d, #32
        movi v7.2d, #0
        mov v7.d[0], v1.d[1]
        shl v7.2d, v7.2d, #32
        orr v2.16b, v2.16b, v7.16b
        ldr q3, [x9, #48]
        ldr q4, [x9, #32]
        and v1.16b, v1.16b, v3.16b
        pmull v1.1q, v1.1d, v4.1d
        eor v1.16b, v1.16b, v2.16b
        mov v2.16b, v1.16b
        ldr q4, [x9, #64]
        and v1.16b, v1.16b, v3.16b
        mov v6.d[0], v4.d[1]
        mov v6.d[1], v4.d[0]
        pmull v1.1q, v1.1d, v6.1d
        and v1.16b, v1.16b, v3.16b
        pmull v1.1q, v1.1d, v4.1d
        eor v1.16b, v1.16b, v2.16b
        umov w0, v1.s[1]
        cbz x3, Lpm_done
        LOAD_ADDR x9, asmgz_crc_tab
Lpm_tail
        ldrb w10, [x1], #1
        eor w10, w10, w0
        and w10, w10, #0xff
        lsr w0, w0, #8
        ldr w11, [x9, x10, lsl #2]
        eor w0, w0, w11
        subs x3, x3, #1
        bne Lpm_tail
Lpm_done
        ret
        ENDIF
        ALIGN 4
; -----| update raw CRC-32 with one byte
asmgz_crc_byte
        EXPORT asmgz_crc_byte
        LOAD_ADDR x9, asmgz_crc_tab
        eor w10, w0, w1
        and w10, w10, #0xff
        lsr w0, w0, #8
        ldr w11, [x9, x10, lsl #2]
        eor w0, w0, w11
        ret

        ALIGN 4
; -----| update the public incremental CRC-32
asmgz_crc32_update
        EXPORT asmgz_crc32_update
        stp x29, x30, [sp, #-48]!
        mov x29, sp
        str x19, [sp, #16]
        stp x1, x2, [sp, #32]
        mvn w0, w0
        mov w19, w0
        cmp x2, #64
        blo Lcu_tab
        bl asmgz_cpu_pclmul
        cbz w0, Lcu_tab
        mov w0, w19
        ldp x1, x2, [sp, #32]
        bl asmgz_crc_pclmul
        b Lcu_done
Lcu_tab
        mov w0, w19
        ldp x1, x2, [sp, #32]
        bl asmgz_crc_raw
Lcu_done
        mvn w0, w0
        ldr x19, [sp, #16]
        ldp x29, x30, [sp], #48
        ret
Lend_crc32_update

        AREA |.pdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
        DCD asmgz_crc32_update
        RELOC 2
        DCD Lxdata_asmgz_crc32_update
        RELOC 2

        AREA |.xdata|, DATA, READONLY, ALIGN=2
        ALIGN 4
Lxdata_asmgz_crc32_update
        DCD (((Lend_crc32_update - asmgz_crc32_update) >> 2) + (1 << 21) + (5 << 22) + (3 << 27))
        DCD 0x85E102D0
        DCD 0x8502D0E4
        DCD 0xE3E3E3E4

; -----| cached PMULL detection: 0 = unknown, 1 = busy, 2 = no, 3 = yes
        IF :DEF:ASMGZ_FORCE_CRC_TABLE
        ; fallback build has no detection cache
        ELSE
        AREA |.bss|, DATA, READWRITE, NOINIT, ALIGN=2
asmgz_cpu_cache
        SPACE 4
        ENDIF

        END
