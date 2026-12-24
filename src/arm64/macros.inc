# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

#ifndef ASMGZ_ARM64_MACROS_INC
#define ASMGZ_ARM64_MACROS_INC

#ifdef __APPLE__
#define SYM(name) _##name
#define TEXT_SECTION .section __TEXT,__text,regular,pure_instructions
#define CONST_SECTION .section __TEXT,__const
#define HIDDEN(name) .private_extern SYM(name)
#define TYPE_FUNC(name)
#define SIZE_FUNC(name)
#define TYPE_OBJ(name)
#define SIZE_OBJ(name)
#define GNU_STACK_NOTE
#else
#define SYM(name) name
#define TEXT_SECTION .text
#define CONST_SECTION .section .rodata
#define HIDDEN(name) .hidden SYM(name)
#define TYPE_FUNC(name) .type SYM(name), @function
#define SIZE_FUNC(name) .size SYM(name), .-SYM(name)
#define TYPE_OBJ(name) .type SYM(name), @object
#define SIZE_OBJ(name) .size SYM(name), .-SYM(name)
#define GNU_STACK_NOTE .section .note.GNU-stack,"",@progbits
#endif

#ifdef __APPLE__
.macro LOAD_ADDR reg, name
    adrp \reg, _\name@PAGE
    add \reg, \reg, _\name@PAGEOFF
.endm
#else
.macro LOAD_ADDR reg, name
    adrp \reg, \name
    add \reg, \reg, :lo12:\name
.endm
#endif

.macro MOV64 reg, val
    movz \reg, #((\val) & 0xffff)
.if (((\val) >> 16) & 0xffff) != 0
    movk \reg, #(((\val) >> 16) & 0xffff), lsl #16
.endif
.endm

.macro LDR32 reg, base, off
.if \off > 16380
    MOV64 x16, \off
    ldr \reg, [\base, x16]
.else
    ldr \reg, [\base, #\off]
.endif
.endm

.macro STR32 reg, base, off
.if \off > 16380
    MOV64 x16, \off
    str \reg, [\base, x16]
.else
    str \reg, [\base, #\off]
.endif
.endm

.macro LDR64 reg, base, off
.if \off > 32760
    MOV64 x16, \off
    ldr \reg, [\base, x16]
.else
    ldr \reg, [\base, #\off]
.endif
.endm

.macro STR64 reg, base, off
.if \off > 32760
    MOV64 x16, \off
    str \reg, [\base, x16]
.else
    str \reg, [\base, #\off]
.endif
.endm

.macro LDR16 reg, base, off
.if \off > 8190
    MOV64 x16, \off
    ldrh \reg, [\base, x16]
.else
    ldrh \reg, [\base, #\off]
.endif
.endm

.macro STR16 reg, base, off
.if \off > 8190
    MOV64 x16, \off
    strh \reg, [\base, x16]
.else
    strh \reg, [\base, #\off]
.endif
.endm

.macro LDR8 reg, base, off
.if \off > 4095
    MOV64 x16, \off
    ldrb \reg, [\base, x16]
.else
    ldrb \reg, [\base, #\off]
.endif
.endm

.macro STR8 reg, base, off
.if \off > 4095
    MOV64 x16, \off
    strb \reg, [\base, x16]
.else
    strb \reg, [\base, #\off]
.endif
.endm

.macro ADD_OFF dst, base, off
.if \off > 4095
    MOV64 x16, \off
    add \dst, \base, x16
.else
    add \dst, \base, #\off
.endif
.endm

#endif
