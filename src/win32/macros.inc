# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

# -----| load the address of a global symbol
.macro LOAD_ADDR reg, symbol
    mov \reg, offset \symbol
.endm
