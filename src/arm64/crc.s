# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

#ifndef ASMGZ_FORCE_CRC_TABLE
.arch armv8-a+crypto
#endif

#if !defined(__APPLE__) && !defined(ASMGZ_FORCE_CRC_TABLE)
CONST_SECTION

.p2align 1
.globl SYM(asmgz_auxv_path)
HIDDEN(asmgz_auxv_path)
TYPE_OBJ(asmgz_auxv_path)
SYM(asmgz_auxv_path):
    .asciz "/proc/self/auxv"
SIZE_OBJ(asmgz_auxv_path)

# -----| cached PMULL detection: 0 = unknown, 1 = busy, 2 = no, 3 = yes
.bss
.p2align 2
.Lcpu_cache:
    .zero 4
#endif

TEXT_SECTION

.p2align 2
.globl SYM(asmgz_crc_raw)
HIDDEN(asmgz_crc_raw)
TYPE_FUNC(asmgz_crc_raw)
# -----| compute raw CRC-32 with the byte table
SYM(asmgz_crc_raw):
    LOAD_ADDR x9, asmgz_crc_tab
    cbz x2, .Lcrc_done
.Lcrc_1:
    ldrb w10, [x1], #1
    eor w10, w10, w0
    and w10, w10, #0xff
    lsr w0, w0, #8
    ldr w11, [x9, x10, lsl #2]
    eor w0, w0, w11
    subs x2, x2, #1
    b.ne .Lcrc_1
.Lcrc_done:
    ret
SIZE_FUNC(asmgz_crc_raw)

.p2align 2
.globl SYM(asmgz_adler32_update)
HIDDEN(asmgz_adler32_update)
TYPE_FUNC(asmgz_adler32_update)
# -----| update packed Adler-32 (s2 << 16 | s1) over x1[0..x2)
# Uses 5552-byte blocks so the accumulators stay below 2^32.
SYM(asmgz_adler32_update):
    uxth w3, w0
    lsr w4, w0, #16
    mov x5, x2
    cbz x5, .Lad_done
.Lad_block:
    mov x6, x5
    mov w7, #5552
    cmp x6, x7
    b.ls .Lad_n_ok
    mov w6, #5552
.Lad_n_ok:
    sub x5, x5, x6
.Lad_byte:
    ldrb w7, [x1], #1
    add w3, w3, w7
    add w4, w4, w3
    subs x6, x6, #1
    b.ne .Lad_byte
    mov w8, #65521
    mov w9, w3
    udiv w10, w9, w8
    msub w9, w10, w8, w9
    mov w3, w9
    mov w9, w4
    udiv w10, w9, w8
    msub w9, w10, w8, w9
    mov w4, w9
    cbnz x5, .Lad_block
.Lad_done:
    lsl w4, w4, #16
    orr w0, w3, w4
    ret
SIZE_FUNC(asmgz_adler32_update)

.p2align 2
.globl SYM(asmgz_cpu_pclmul)
HIDDEN(asmgz_cpu_pclmul)
TYPE_FUNC(asmgz_cpu_pclmul)
# -----| report whether the ARMv8 PMULL CRC path is available
SYM(asmgz_cpu_pclmul):
#ifdef ASMGZ_FORCE_CRC_TABLE
    mov w0, #0
    ret
#elif defined(__APPLE__)
    mov w0, #1
    ret
#else
    LOAD_ADDR x9, .Lcpu_cache
.Lcpu_retry:
    ldar w0, [x9]
    cmp w0, #1
    b.eq .Lcpu_wait
    cbnz w0, .Lcpu_cached
    ldaxr w1, [x9]
    cbnz w1, .Lcpu_retry
    mov w2, #1
    stlxr w3, w2, [x9]
    cbnz w3, .Lcpu_retry
    sub sp, sp, #272
    LOAD_ADDR x1, asmgz_auxv_path
    mov x0, #-100
    mov x2, #0
    mov x3, #0
    mov x8, #56
    svc #0
    cmp x0, #0
    b.lt .Lcpu_no
    str x0, [sp, #256]
.Lcpu_read:
    ldr x0, [sp, #256]
    mov x1, sp
    mov x2, #16
    mov x8, #63
    svc #0
    cmp x0, #16
    b.ne .Lcpu_close_no
    ldr x1, [sp]
    ldr x2, [sp, #8]
    cbz x1, .Lcpu_close_no
    cmp x1, #16
    b.ne .Lcpu_read
    lsr w3, w2, #4
    ldr x0, [sp, #256]
    mov x8, #57
    svc #0
    and w0, w3, #1
    add sp, sp, #272
    b .Lcpu_store
.Lcpu_close_no:
    ldr x0, [sp, #256]
    mov x8, #57
    svc #0
.Lcpu_no:
    mov w0, #0
    add sp, sp, #272
.Lcpu_store:
    add w0, w0, #2
    LOAD_ADDR x9, .Lcpu_cache
    stlr w0, [x9]
.Lcpu_cached:
    sub w0, w0, #2
    ret
.Lcpu_wait:
    yield
    b .Lcpu_retry
#endif
SIZE_FUNC(asmgz_cpu_pclmul)

.p2align 2
.globl SYM(asmgz_crc_pclmul)
HIDDEN(asmgz_crc_pclmul)
TYPE_FUNC(asmgz_crc_pclmul)
#ifdef ASMGZ_FORCE_CRC_TABLE
# -----| route the CRC entry to the byte table
SYM(asmgz_crc_pclmul):
    b SYM(asmgz_crc_raw)
#else
# -----| compute raw CRC-32 with ARMv8 PMULL folding
SYM(asmgz_crc_pclmul):
    cmp x2, #64
    b.lo SYM(asmgz_crc_raw)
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
    b.lo .Lpm_fold4
    ldr q5, [x9]
.Lpm_loop64:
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
    b.hs .Lpm_loop64
.Lpm_fold4:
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
    cbz x2, .Lpm_reduce
.Lpm_loop16:
    pmull v6.1q, v1.1d, v5.1d
    pmull2 v7.1q, v1.2d, v5.2d
    eor v1.16b, v6.16b, v7.16b
    ldr q6, [x1]
    eor v1.16b, v1.16b, v6.16b
    add x1, x1, #16
    sub x2, x2, #16
    cbnz x2, .Lpm_loop16
.Lpm_reduce:
    movi v0.2d, #0
    ext v6.16b, v5.16b, v5.16b, #8
    pmull v6.1q, v6.1d, v1.1d
    ext v1.16b, v1.16b, v0.16b, #8
    eor v1.16b, v1.16b, v6.16b
    ext v2.16b, v1.16b, v0.16b, #4
    ldr q3, [x9, #48]
    ldr q4, [x9, #32]
    and v1.16b, v1.16b, v3.16b
    pmull v1.1q, v1.1d, v4.1d
    eor v1.16b, v1.16b, v2.16b
    mov v2.16b, v1.16b
    ldr q4, [x9, #64]
    and v1.16b, v1.16b, v3.16b
    ext v6.16b, v4.16b, v4.16b, #8
    pmull v1.1q, v1.1d, v6.1d
    and v1.16b, v1.16b, v3.16b
    pmull v1.1q, v1.1d, v4.1d
    eor v1.16b, v1.16b, v2.16b
    umov w0, v1.s[1]
    cbz x3, .Lpm_done
    LOAD_ADDR x9, asmgz_crc_tab
.Lpm_tail:
    ldrb w10, [x1], #1
    eor w10, w10, w0
    and w10, w10, #0xff
    lsr w0, w0, #8
    ldr w11, [x9, x10, lsl #2]
    eor w0, w0, w11
    subs x3, x3, #1
    b.ne .Lpm_tail
.Lpm_done:
    ret
#endif
SIZE_FUNC(asmgz_crc_pclmul)

.p2align 2
.globl SYM(asmgz_crc_byte)
HIDDEN(asmgz_crc_byte)
TYPE_FUNC(asmgz_crc_byte)
# -----| update raw CRC-32 with one byte
SYM(asmgz_crc_byte):
    LOAD_ADDR x9, asmgz_crc_tab
    eor w10, w0, w1
    and w10, w10, #0xff
    lsr w0, w0, #8
    ldr w11, [x9, x10, lsl #2]
    eor w0, w0, w11
    ret
SIZE_FUNC(asmgz_crc_byte)

.p2align 2
.globl SYM(asmgz_crc32_update)
TYPE_FUNC(asmgz_crc32_update)
# -----| update the public incremental CRC-32
SYM(asmgz_crc32_update):
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp x1, x2, [sp, #32]
    mvn w0, w0
    mov w19, w0
    cmp x2, #64
    b.lo .Lcu_tab
    bl SYM(asmgz_cpu_pclmul)
    cbz w0, .Lcu_tab
    mov w0, w19
    ldp x1, x2, [sp, #32]
    bl SYM(asmgz_crc_pclmul)
    b .Lcu_done
.Lcu_tab:
    mov w0, w19
    ldp x1, x2, [sp, #32]
    bl SYM(asmgz_crc_raw)
.Lcu_done:
    mvn w0, w0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
SIZE_FUNC(asmgz_crc32_update)

GNU_STACK_NOTE
