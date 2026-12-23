# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.macro LOAD_ADDR reg, symbol
    call 9f
9:  pop \reg
    add \reg, offset _GLOBAL_OFFSET_TABLE_ + 1
    lea \reg, \symbol@GOTOFF[\reg]
.endm
