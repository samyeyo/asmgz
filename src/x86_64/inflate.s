# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

# -----| inflate state offsets
.equ I_CRC,          0
.equ I_TOTAL_OUT,    4
.equ I_PHASE,        8
.equ I_BITBUF,       12
.equ I_BITCNT,       16
.equ I_FLAGS,        20
.equ I_BFINAL,       24
.equ I_HDR_LEFT,     28
.equ I_AUX,          32
.equ I_AUX2,         36
.equ I_WINDOW_FILLED, 40
.equ I_WPOS,         44
.equ I_MATCH_LEN,    48
.equ I_MATCH_DIST,   52
.equ I_LENS_TOTAL,   56
.equ I_DYN_HLIT,     60
.equ I_DYN_HDIST,    64
.equ I_DYN_HCLEN,    68
.equ I_CUR_SYM,      72
.equ I_LENS_POS,     76
.equ I_INPTR,        80
.equ I_INLEFT,       88
.equ I_OUTPTR,       96
.equ I_OUTLEFT,      104
.equ I_LIT_COUNT,    112
.equ I_DIST_COUNT,   144
.equ I_LIT_SYM,      176
.equ I_DIST_SYM,     752
.equ I_LENS,         816
.equ I_LIT_TAB,      1136
.equ I_DIST_TAB,     3184
.equ I_CL_TAB,       5232
.equ I_FORMAT,       7280
.equ I_WINDOW,       7284

# -----| stream formats
.equ FMT_GZIP,       0
.equ FMT_ZLIB,       1
.equ FMT_RAW,        2

# -----| inflate phases
.equ PH_ID1,          0
.equ PH_ID2,          1
.equ PH_CM,           2
.equ PH_FLG,          3
.equ PH_SKIP,         4
.equ PH_FNAME,        5
.equ PH_COMMENT,      6
.equ PH_FHCRC_LO,     7
.equ PH_FHCRC_HI,     8
.equ PH_BLOCK,        9
.equ PH_ST_ALIGN,     10
.equ PH_ST_LEN,       11
.equ PH_ST_NLEN,      12
.equ PH_ST_COPY,      13
.equ PH_FIXED_BUILD,  14
.equ PH_DYN_HLIT,     15
.equ PH_DYN_HDIST,    16
.equ PH_DYN_HCLEN,    17
.equ PH_DYN_CLEN,     18
.equ PH_DYN_LENS,     19
.equ PH_DYN_LENS_REP, 20
.equ PH_DYN_BUILD_LIT,21
.equ PH_DYN_BUILD_DIST,22
.equ PH_DECODE_SYM,   23
.equ PH_EMIT_LIT,     24
.equ PH_LEN_EXTRA,    25
.equ PH_DIST_SYM,     26
.equ PH_DIST_EXTRA,   27
.equ PH_COPY_MATCH,   28
.equ PH_BLOCK_END,    29
.equ PH_TR_ALIGN,     30
.equ PH_TR_TRAILER,  31
.equ PH_ZHEADER,     32
.equ PH_DONE,        33
.equ PH_FEXTRA,      34
.equ PH_ERROR,       35

.text
# -----| ensure the decode bit buffer has n bits
.section .text.asmgz_bits_need,"ax",@progbits
.type asmgz_bits_need, @function
asmgz_bits_need:
    mov r8, rdi
    mov r9d, ecx
.Lbn_loop:
    mov ecx, dword ptr [r8 + I_BITCNT]
    cmp ecx, r9d
    jae .Lbn_ok
    cmp qword ptr [r8 + I_INLEFT], 0
    je .Lbn_need
    mov rdx, qword ptr [r8 + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [r8 + I_INPTR], rdx
    dec qword ptr [r8 + I_INLEFT]
    shl eax, cl
    or dword ptr [r8 + I_BITBUF], eax
    add ecx, 8
    mov dword ptr [r8 + I_BITCNT], ecx
    jmp .Lbn_loop
.Lbn_ok:
    xor eax, eax
    ret
.Lbn_need:
    mov eax, 1
    ret
.size asmgz_bits_need, .-asmgz_bits_need
# -----| read n bits from the decode bit buffer
.section .text.asmgz_bits_get,"ax",@progbits
.type asmgz_bits_get, @function
asmgz_bits_get:
    push rdi
    push rcx
    call asmgz_bits_need
    pop rcx
    pop rdi
    test eax, eax
    jnz .Lbg_need
    mov eax, dword ptr [rdi + I_BITBUF]
    mov edx, eax
    mov r8d, 1
    shl r8d, cl
    dec r8d
    and eax, r8d
    shr edx, cl
    mov dword ptr [rdi + I_BITBUF], edx
    sub dword ptr [rdi + I_BITCNT], ecx
    ret
.Lbg_need:
    mov eax, -1
    ret
.size asmgz_bits_get, .-asmgz_bits_get
# -----| build a canonical Huffman tree
.section .text.asmgz_huff_build,"ax",@progbits
.type asmgz_huff_build, @function
asmgz_huff_build:
    push rbx
    sub rsp, 32
    mov r8, rdi
    mov r9, rsi
    mov r10, rdx
    mov r11d, ecx
    xor eax, eax
    mov ecx, 4
    mov rdi, r8
    rep stosq
    xor ebx, ebx
.Lhb_count:
    cmp ebx, r11d
    jae .Lhb_count_done
    movzx eax, byte ptr [r10 + rbx]
    cmp eax, 15
    ja .Lhb_bad
    test eax, eax
    jz .Lhb_count_next
    inc word ptr [r8 + rax*2]
.Lhb_count_next:
    inc ebx
    jmp .Lhb_count
.Lhb_count_done:
    xor eax, eax
    mov word ptr [rsp], ax
    mov ebx, 1
.Lhb_off:
    cmp ebx, 16
    jae .Lhb_off_done
    movzx ecx, word ptr [rsp + rbx*2 - 2]
    movzx eax, word ptr [r8 + rbx*2 - 2]
    add eax, ecx
    mov word ptr [rsp + rbx*2], ax
    inc ebx
    jmp .Lhb_off
.Lhb_off_done:
    xor ebx, ebx
.Lhb_fill:
    cmp ebx, r11d
    jae .Lhb_fill_done
    movzx eax, byte ptr [r10 + rbx]
    test eax, eax
    jz .Lhb_fill_next
    movzx ecx, word ptr [rsp + rax*2]
    mov word ptr [r9 + rcx*2], bx
    inc ecx
    mov word ptr [rsp + rax*2], cx
.Lhb_fill_next:
    inc ebx
    jmp .Lhb_fill
.Lhb_fill_done:
    mov eax, 1
    mov ebx, 1
.Lhb_kraft:
    movzx ecx, word ptr [r8 + rbx*2]
    shl eax, 1
    sub eax, ecx
    js .Lhb_bad
    inc ebx
    cmp ebx, 16
    jb .Lhb_kraft
    jmp .Lhb_done
.Lhb_bad:
    mov eax, -1
.Lhb_done:
    add rsp, 32
    pop rbx
    ret
.size asmgz_huff_build, .-asmgz_huff_build
# -----| check whether an incomplete Huffman tree is valid
.section .text.asmgz_tree_incomplete_ok,"ax",@progbits
.type asmgz_tree_incomplete_ok, @function
asmgz_tree_incomplete_ok:
    mov ecx, 2
    xor edx, edx
.Ltio_scan:
    or dx, word ptr [rdi + rcx*2]
    inc ecx
    cmp ecx, 16
    jb .Ltio_scan
    test edx, edx
    jnz .Ltio_bad
    movzx eax, word ptr [rdi + 2]
    cmp eax, 1
    je .Ltio_ok
    test esi, esi
    jz .Ltio_bad
    test eax, eax
    jnz .Ltio_bad
.Ltio_ok:
    mov eax, 1
    ret
.Ltio_bad:
    xor eax, eax
    ret
.size asmgz_tree_incomplete_ok, .-asmgz_tree_incomplete_ok
# -----| decode a long Huffman code bit by bit
.section .text.asmgz_huff_slow,"ax",@progbits
.type asmgz_huff_slow, @function
asmgz_huff_slow:
    push rbx
    push r12
    mov eax, dword ptr [rdi + I_BITBUF]
    mov ecx, dword ptr [rdi + I_BITCNT]
    xor r8d, r8d
    xor r9d, r9d
    xor r10d, r10d
    mov r11d, 1
.Lhd_loop:
    test ecx, ecx
    jz .Lhd_need
    mov ebx, eax
    and ebx, 1
    shr eax, 1
    dec ecx
    shl r8d, 1
    or r8d, ebx
    movzx ebx, word ptr [rsi + r11*2]
    mov r12d, r8d
    sub r12d, ebx
    cmp r12d, r9d
    jl .Lhd_found
    add r10d, ebx
    add r9d, ebx
    shl r9d, 1
    inc r11d
    cmp r11d, 15
    jle .Lhd_loop
    mov dword ptr [rdi + I_BITBUF], eax
    mov dword ptr [rdi + I_BITCNT], ecx
    mov eax, -2
    jmp .Lhd_out
.Lhd_need:
    mov eax, -1
    jmp .Lhd_out
.Lhd_found:
    mov dword ptr [rdi + I_BITBUF], eax
    mov dword ptr [rdi + I_BITCNT], ecx
    sub r8d, r9d
    add r10d, r8d
    movzx eax, word ptr [rdx + r10*2]
    jmp .Lhd_out
.Lhd_out:
    pop r12
    pop rbx
    ret
.size asmgz_huff_slow, .-asmgz_huff_slow
# -----| decode one Huffman symbol
.section .text.asmgz_huff_lookup,"ax",@progbits
.type asmgz_huff_lookup, @function
asmgz_huff_lookup:
    mov r11, rcx
    mov r8d, dword ptr [rdi + I_BITCNT]
    mov r9d, dword ptr [rdi + I_BITBUF]
.Lhl_fill:
    cmp r8d, 15
    jae .Lhl_ready
    cmp qword ptr [rdi + I_INLEFT], 0
    je .Lhl_tail
    mov r10, qword ptr [rdi + I_INPTR]
    movzx eax, byte ptr [r10]
    inc r10
    mov qword ptr [rdi + I_INPTR], r10
    dec qword ptr [rdi + I_INLEFT]
    mov ecx, r8d
    shl eax, cl
    or r9d, eax
    add r8d, 8
    jmp .Lhl_fill
.Lhl_tail:
    cmp r8d, 10
    jb .Lhl_slow
.Lhl_ready:
    mov eax, r9d
    and eax, 1023
    movzx r10d, word ptr [r11 + rax*2]
    test r10d, r10d
    jz .Lhl_slow
    mov eax, r10d
    shr eax, 9
    and r10d, 511
    mov ecx, eax
    shr r9d, cl
    sub r8d, eax
    mov dword ptr [rdi + I_BITBUF], r9d
    mov dword ptr [rdi + I_BITCNT], r8d
    mov eax, r10d
    ret
.Lhl_slow:
    mov dword ptr [rdi + I_BITBUF], r9d
    mov dword ptr [rdi + I_BITCNT], r8d
    jmp asmgz_huff_slow
.size asmgz_huff_lookup, .-asmgz_huff_lookup
# -----| copy bytes from the history ring buffer
.section .text.asmgz_ring_read,"ax",@progbits
.type asmgz_ring_read, @function
asmgz_ring_read:
    mov r11, rsi
    mov r8, rcx
.Lrr_loop:
    test r8, r8
    jz .Lrr_done
    mov eax, 32768
    sub eax, edx
    cmp r8, rax
    cmovb rax, r8
    mov r9, rax
    lea rsi, [r11 + rdx]
    mov rcx, rax
    rep movsb
    sub r8, r9
    add edx, r9d
    and edx, 32767
    jmp .Lrr_loop
.Lrr_done:
    mov eax, edx
    ret
.size asmgz_ring_read, .-asmgz_ring_read
# -----| copy bytes into the history ring buffer
.section .text.asmgz_ring_write,"ax",@progbits
.type asmgz_ring_write, @function
asmgz_ring_write:
    mov r8, rdi
    mov r9d, esi
    mov r10, rdx
    mov r11, rcx
.Lrw_loop:
    test r11, r11
    jz .Lrw_done
    mov eax, 32768
    sub eax, r9d
    cmp r11, rax
    cmovb rax, r11
    mov rdx, rax
    lea rdi, [r8 + r9]
    mov rsi, r10
    mov rcx, rax
    rep movsb
    add r10, rdx
    sub r11, rdx
    add r9d, edx
    and r9d, 32767
    jmp .Lrw_loop
.Lrw_done:
    mov eax, r9d
    ret
.size asmgz_ring_write, .-asmgz_ring_write
# -----| build an 8-bit Huffman lookup table
.section .text.asmgz_tab_build,"ax",@progbits
.type asmgz_tab_build, @function
asmgz_tab_build:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor eax, eax
    mov ecx, 256
    rep stosq
    lea r15, [rip + asmgz_rev4]
    xor ebp, ebp
    xor r8d, r8d
    mov r9d, 1
.Ltb_len:
    movzx eax, word ptr [r13 + r9*2 - 2]
    add ebp, eax
    shl ebp, 1
    movzx ebx, word ptr [r13 + r9*2]
    test ebx, ebx
    jz .Ltb_next_len
    xor r10d, r10d
.Ltb_sym:
    cmp r10d, ebx
    jae .Ltb_next_len
    movzx r11d, word ptr [r14 + r8*2]
    mov eax, r9d
    shl eax, 9
    or r11d, eax
    lea eax, [rbp + r10]
    mov edx, eax
    shr edx, 8
    mov ecx, edx
    and ecx, 1
    shr edx, 1
    shl ecx, 1
    or edx, ecx
    mov ecx, eax
    and ecx, 0x0f
    shr eax, 4
    and eax, 0x0f
    movzx ecx, byte ptr [r15 + rcx]
    movzx eax, byte ptr [r15 + rax]
    shl ecx, 4
    or eax, ecx
    shl eax, 2
    or eax, edx
    mov ecx, 10
    sub ecx, r9d
    shr eax, cl
    mov edx, 1
    mov ecx, r9d
    shl edx, cl
.Ltb_fill:
    cmp eax, 1024
    jae .Ltb_next_sym
    mov word ptr [r12 + rax*2], r11w
    add eax, edx
    jmp .Ltb_fill
.Ltb_next_sym:
    inc r10d
    inc r8d
    jmp .Ltb_sym
.Ltb_next_len:
    inc r9d
    cmp r9d, 10
    jbe .Ltb_len
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size asmgz_tab_build, .-asmgz_tab_build
# -----| build the fixed literal and length table
.section .text.asmgz_fixed_lit_build,"ax",@progbits
.type asmgz_fixed_lit_build, @function
asmgz_fixed_lit_build:
    lea rsi, [rdi + I_LIT_COUNT]
    lea rdx, [rdi + I_LIT_SYM]
    xor eax, eax
    mov ecx, 4
    mov r8, rsi
    mov rdi, rsi
    rep stosq
    mov word ptr [r8 + 14], 24
    mov word ptr [r8 + 16], 152
    mov word ptr [r8 + 18], 112
    xor ecx, ecx
.Lfl_a:
    mov eax, ecx
    add eax, 256
    mov word ptr [rdx + rcx*2], ax
    inc ecx
    cmp ecx, 24
    jb .Lfl_a
    xor ecx, ecx
.Lfl_b:
    mov word ptr [rdx + rcx*2 + 48], cx
    inc ecx
    cmp ecx, 144
    jb .Lfl_b
    xor ecx, ecx
.Lfl_c:
    mov eax, ecx
    add eax, 280
    mov word ptr [rdx + rcx*2 + 336], ax
    inc ecx
    cmp ecx, 8
    jb .Lfl_c
    xor ecx, ecx
.Lfl_d:
    mov eax, ecx
    add eax, 144
    mov word ptr [rdx + rcx*2 + 352], ax
    inc ecx
    cmp ecx, 112
    jb .Lfl_d
    ret
.size asmgz_fixed_lit_build, .-asmgz_fixed_lit_build
# -----| build the fixed distance table
.section .text.asmgz_fixed_dist_build,"ax",@progbits
.type asmgz_fixed_dist_build, @function
asmgz_fixed_dist_build:
    lea rsi, [rdi + I_DIST_COUNT]
    lea rdx, [rdi + I_DIST_SYM]
    mov r8, rsi
    xor eax, eax
    mov ecx, 4
    mov rdi, rsi
    rep stosq
    mov word ptr [r8 + 10], 32
    xor ecx, ecx
.Lfd_loop:
    mov word ptr [rdx + rcx*2], cx
    inc ecx
    cmp ecx, 32
    jb .Lfd_loop
    ret
.size asmgz_fixed_dist_build, .-asmgz_fixed_dist_build
.globl asmgz_inflate_init
# -----| initialise a decompressor state
.section .text.asmgz_inflate_init,"ax",@progbits
.type asmgz_inflate_init, @function
asmgz_inflate_init:
    xor esi, esi
    jmp asmgz_inflate_init_format
.size asmgz_inflate_init, .-asmgz_inflate_init
.globl asmgz_inflate_init_format
# -----| initialise a decompressor state with a format
.section .text.asmgz_inflate_init_format,"ax",@progbits
.type asmgz_inflate_init_format, @function
asmgz_inflate_init_format:
    test rdi, rdi
    jz .Liif_arg
    cmp esi, 2
    ja .Liif_arg
    push rdi
    push rsi
    push rax
    call asmgz_inflate_reset
    pop rax
    pop rsi
    pop rdi
    mov dword ptr [rdi + I_FORMAT], esi
    xor eax, eax
    ret
.Liif_arg:
    mov eax, -1
    ret
.size asmgz_inflate_init_format, .-asmgz_inflate_init_format
.globl asmgz_inflate_reset
# -----| reset a decompressor state
.section .text.asmgz_inflate_reset,"ax",@progbits
.type asmgz_inflate_reset, @function
asmgz_inflate_reset:
    test rdi, rdi
    jz .Lir_arg
    xor eax, eax
    mov dword ptr [rdi + I_FORMAT], eax
    mov ecx, 14
    lea rdi, [rdi + I_CRC]
    rep stosq
    mov dword ptr [rdi - 112], -1
    xor eax, eax
    ret
.Lir_arg:
    mov eax, -1
    ret
.size asmgz_inflate_reset, .-asmgz_inflate_reset
.globl asmgz_inflate
# -----| decompress one gzip, zlib, or raw DEFLATE stream
.section .text.asmgz_inflate,"ax",@progbits
.type asmgz_inflate, @function
asmgz_inflate:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov rbx, rdi
    mov qword ptr [rsp + 32], rsi
    mov qword ptr [rsp + 40], rdx
    mov qword ptr [rsp + 48], rcx
    mov qword ptr [rsp + 56], r8
    test rbx, rbx
    jz .Linf_err_arg
    mov rax, qword ptr [rsi]
    mov qword ptr [rbx + I_INPTR], rax
    mov rax, qword ptr [rdx]
    mov qword ptr [rbx + I_INLEFT], rax
    mov rax, qword ptr [rcx]
    mov qword ptr [rbx + I_OUTPTR], rax
    mov rax, qword ptr [r8]
    mov qword ptr [rbx + I_OUTLEFT], rax
    mov rax, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rsp + 64], rax
    lea rbp, [rip + asmgz_crc_tab]
.Linf_dispatch:
    mov eax, dword ptr [rbx + I_PHASE]
    cmp eax, PH_ERROR
    ja .Linf_err_state
    lea rdx, [rip + asmgz_inflate_jt]
    movsxd rax, dword ptr [rdx + rax*4]
    add rax, rdx
    jmp rax
.Lphi_id1:
    mov eax, dword ptr [rbx + I_FORMAT]
    cmp eax, FMT_ZLIB
    je .Lphi_zstart
    cmp eax, FMT_RAW
    je .Lphi_raw_start
    mov dword ptr [rbx + I_CRC], -1
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 0x1f
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_ID2
.Lphi_id2:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 0x8b
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_CM
.Lphi_cm:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 8
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_FLG
.Lphi_flg:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    movzx ecx, dl
    test ecx, 0xE0
    jnz .Linf_err_header
    mov dword ptr [rbx + I_FLAGS], ecx
    mov dword ptr [rbx + I_HDR_LEFT], 6
    mov dword ptr [rbx + I_PHASE], PH_SKIP
.Lphi_skip:
    mov ecx, dword ptr [rbx + I_HDR_LEFT]
.Lskip_loop:
    test ecx, ecx
    jz .Lskip_done
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Lskip_need
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    dec ecx
    mov dword ptr [rbx + I_HDR_LEFT], ecx
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    jmp .Lskip_loop
.Lskip_need:
    mov dword ptr [rbx + I_HDR_LEFT], ecx
    jmp .Linf_need_in
.Lskip_done:
    test dword ptr [rbx + I_FLAGS], 0x04
    jz .Lskip_no_fextra
    mov dword ptr [rbx + I_HDR_LEFT], 2
    mov dword ptr [rbx + I_PHASE], PH_FEXTRA
    jmp .Lphi_fextra
.Lskip_no_fextra:
    test dword ptr [rbx + I_FLAGS], 0x08
    jnz .Lphi_fname
    test dword ptr [rbx + I_FLAGS], 0x10
    jnz .Lphi_comment
    test dword ptr [rbx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_fextra:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    cmp dword ptr [rbx + I_HDR_LEFT], 2
    jne .Lfe_hi
    movzx eax, dl
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_HDR_LEFT], 1
    jmp .Lphi_fextra
.Lfe_hi:
    movzx eax, dl
    shl eax, 8
    or eax, dword ptr [rbx + I_AUX]
    mov dword ptr [rbx + I_HDR_LEFT], eax
    and dword ptr [rbx + I_FLAGS], 0xfffffffb
    mov dword ptr [rbx + I_PHASE], PH_SKIP
    jmp .Lphi_skip
.Lphi_fname:
    mov dword ptr [rbx + I_PHASE], PH_FNAME
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    test dl, dl
    jnz .Lphi_fname
    test dword ptr [rbx + I_FLAGS], 0x10
    jnz .Lphi_comment
    test dword ptr [rbx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_comment:
    mov dword ptr [rbx + I_PHASE], PH_COMMENT
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    call asmgz_crc_byte
    mov dword ptr [rbx + I_CRC], eax
    test dl, dl
    jnz .Lphi_comment
    test dword ptr [rbx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_fhcrc_lo:
    mov dword ptr [rbx + I_PHASE], PH_FHCRC_LO
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_PHASE], PH_FHCRC_HI
.Lphi_fhcrc_hi:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    shl eax, 8
    or eax, dword ptr [rbx + I_AUX]
    mov ecx, dword ptr [rbx + I_CRC]
    not ecx
    and ecx, 0xffff
    cmp eax, ecx
    jne .Linf_err_header
    jmp .Lheader_done
.Lphi_raw_start:
    jmp .Linf_begin
.Lphi_zstart:
    mov dword ptr [rbx + I_HDR_LEFT], 2
    mov dword ptr [rbx + I_PHASE], PH_ZHEADER
.Lphi_zheader:
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    dec dword ptr [rbx + I_HDR_LEFT]
    jnz .Lzh_first
    mov ecx, dword ptr [rbx + I_AUX]
    mov edx, ecx
    and edx, 0x0f
    cmp edx, 8
    jne .Linf_err_header
    cmp ecx, 0x78
    ja .Linf_err_header
    test eax, 0x20
    jnz .Linf_err_unsupported
    shl ecx, 8
    or ecx, eax
    mov eax, ecx
    xor edx, edx
    mov ecx, 31
    div ecx
    test edx, edx
    jnz .Linf_err_header
    mov dword ptr [rbx + I_CRC], 1
    jmp .Linf_begin
.Lzh_first:
    mov dword ptr [rbx + I_AUX], eax
    jmp .Lphi_zheader
.Linf_begin:
    xor eax, eax
    mov dword ptr [rbx + I_TOTAL_OUT], eax
    mov dword ptr [rbx + I_WPOS], eax
    mov dword ptr [rbx + I_BITBUF], eax
    mov dword ptr [rbx + I_BITCNT], eax
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lheader_done:
    call asmgz_cpu_pclmul
    shl eax, 8
    or dword ptr [rbx + I_FLAGS], eax
    mov dword ptr [rbx + I_CRC], -1
    jmp .Linf_begin
.Lphi_block:
    mov rdi, rbx
    mov ecx, 3
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov ecx, eax
    and ecx, 1
    mov dword ptr [rbx + I_BFINAL], ecx
    shr eax, 1
    cmp eax, 0
    je .Lphi_st_align
    cmp eax, 1
    je .Lphi_fixed_build
    cmp eax, 2
    je .Lphi_dyn_hlit
    jmp .Linf_err_format
.Lphi_st_align:
    mov ecx, dword ptr [rbx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [rbx + I_BITBUF]
    shr eax, cl
    mov dword ptr [rbx + I_BITBUF], eax
    sub dword ptr [rbx + I_BITCNT], ecx
    mov dword ptr [rbx + I_PHASE], PH_ST_LEN
.Lphi_st_len:
    mov rdi, rbx
    mov ecx, 16
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_ST_NLEN
.Lphi_st_nlen:
    mov rdi, rbx
    mov ecx, 16
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [rbx + I_MATCH_LEN]
    mov edx, ecx
    not edx
    and edx, 0xffff
    cmp eax, edx
    jne .Linf_err_format
    mov dword ptr [rbx + I_MATCH_LEN], ecx
    mov dword ptr [rbx + I_PHASE], PH_ST_COPY
.Lphi_st_copy:
.Lst_copy_loop:
    cmp dword ptr [rbx + I_MATCH_LEN], 0
    jz .Lst_copy_done
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je .Linf_need_out
    cmp qword ptr [rbx + I_INLEFT], 0
    je .Linf_need_in
    mov r8d, dword ptr [rbx + I_MATCH_LEN]
    mov r9, qword ptr [rbx + I_INLEFT]
    cmp r9, r8
    cmovb r8, r9
    mov r9, qword ptr [rbx + I_OUTLEFT]
    cmp r9, r8
    cmovb r8, r9
    mov qword ptr [rsp], r8
    mov rsi, qword ptr [rbx + I_INPTR]
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne .Lst_crc_skip
    mov rdx, r8
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 0x100
    jz .Lst_crc_tab
    call asmgz_crc_pclmul
    jmp .Lst_crc_done
.Lst_crc_tab:
    call asmgz_crc_raw
.Lst_crc_done:
    mov dword ptr [rbx + I_CRC], eax
.Lst_crc_skip:
    mov r8, qword ptr [rsp]
    mov rsi, qword ptr [rbx + I_INPTR]
    mov rdi, qword ptr [rbx + I_OUTPTR]
    mov rcx, r8
    rep movsb
    mov r10, qword ptr [rbx + I_INPTR]
    add qword ptr [rbx + I_INPTR], r8
    sub qword ptr [rbx + I_INLEFT], r8
    add qword ptr [rbx + I_OUTPTR], r8
    sub qword ptr [rbx + I_OUTLEFT], r8
    mov rsi, r10
    mov r9, r8
    mov r11d, dword ptr [rbx + I_WPOS]
.Lst_win_loop:
    mov eax, 32768
    sub eax, r11d
    cmp r9, rax
    cmovb rax, r9
    lea rdi, [rbx + r11 + I_WINDOW]
    mov rcx, rax
    mov rdx, rax
    rep movsb
    sub r9, rdx
    add r11d, edx
    and r11d, 32767
    test r9, r9
    jnz .Lst_win_loop
    mov dword ptr [rbx + I_WPOS], r11d
    mov r8, qword ptr [rsp]
    add dword ptr [rbx + I_TOTAL_OUT], r8d
    sub dword ptr [rbx + I_MATCH_LEN], r8d
    mov eax, dword ptr [rbx + I_WINDOW_FILLED]
    add rax, r8
    cmp rax, 32768
    jbe .Lst_fill_ok
    mov eax, 32768
.Lst_fill_ok:
    mov dword ptr [rbx + I_WINDOW_FILLED], eax
    jmp .Lst_copy_loop
.Lst_copy_done:
    cmp dword ptr [rbx + I_BFINAL], 0
    jne .Lphi_tr_align
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lphi_fixed_build:
    mov rdi, rbx
    call asmgz_fixed_lit_build
    lea rdi, [rbx + I_LIT_TAB]
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    call asmgz_tab_build
    mov rdi, rbx
    call asmgz_fixed_dist_build
    lea rdi, [rbx + I_DIST_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    call asmgz_tab_build
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_dyn_hlit:
    mov dword ptr [rbx + I_PHASE], PH_DYN_HLIT
    mov rdi, rbx
    mov ecx, 5
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    add eax, 257
    cmp eax, 286
    ja .Linf_err_format
    mov dword ptr [rbx + I_DYN_HLIT], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_HDIST
.Lphi_dyn_hdist:
    mov rdi, rbx
    mov ecx, 5
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    inc eax
    mov dword ptr [rbx + I_DYN_HDIST], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_HCLEN
.Lphi_dyn_hclen:
    mov rdi, rbx
    mov ecx, 4
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    add eax, 4
    mov dword ptr [rbx + I_DYN_HCLEN], eax
    xor eax, eax
    mov rdi, rbx
    add rdi, I_LENS
    mov ecx, 19
    rep stosb
    mov dword ptr [rbx + I_AUX], 0
    mov dword ptr [rbx + I_PHASE], PH_DYN_CLEN
.Lphi_dyn_clen:
    mov ecx, dword ptr [rbx + I_AUX]
    cmp ecx, dword ptr [rbx + I_DYN_HCLEN]
    jae .Ldyn_clen_done
    mov rdi, rbx
    mov ecx, 3
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [rbx + I_AUX]
    lea rdx, [rip + asmgz_cl_order]
    movzx edx, byte ptr [rdx + rcx]
    mov byte ptr [rbx + rdx + I_LENS], al
    inc ecx
    mov dword ptr [rbx + I_AUX], ecx
    jmp .Lphi_dyn_clen
.Ldyn_clen_done:
    lea rdi, [rbx + I_DIST_COUNT]
    lea rsi, [rbx + I_DIST_SYM]
    lea rdx, [rbx + I_LENS]
    mov ecx, 19
    call asmgz_huff_build
    test eax, eax
    jnz .Linf_err_format
    lea rdi, [rbx + I_CL_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    call asmgz_tab_build
    mov eax, dword ptr [rbx + I_DYN_HLIT]
    add eax, dword ptr [rbx + I_DYN_HDIST]
    mov dword ptr [rbx + I_LENS_TOTAL], eax
    mov dword ptr [rbx + I_LENS_POS], 0
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS
.Lphi_dyn_lens:
    mov eax, dword ptr [rbx + I_LENS_POS]
    cmp eax, dword ptr [rbx + I_LENS_TOTAL]
    jae .Lphi_dyn_build_lit
    mov rdi, rbx
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    lea rcx, [rbx + I_CL_TAB]
    call asmgz_huff_lookup
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 15
    jbe .Ldyn_len_literal
    cmp eax, 18
    ja .Linf_err_format
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS_REP
    jmp .Linf_dispatch
.Ldyn_len_literal:
    mov ecx, dword ptr [rbx + I_LENS_POS]
    mov byte ptr [rbx + rcx + I_LENS], al
    inc ecx
    mov dword ptr [rbx + I_LENS_POS], ecx
    jmp .Lphi_dyn_lens
.Lphi_dyn_lens_rep:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    mov ecx, 3
    cmp eax, 16
    je .Lrep_16
    mov ecx, 3
    cmp eax, 17
    je .Lrep_read
    mov ecx, 7
    jmp .Lrep_read
.Lrep_16:
    mov ecx, 2
.Lrep_read:
    mov rdi, rbx
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [rbx + I_CUR_SYM]
    cmp ecx, 16
    je .Lrep_16_count
    cmp ecx, 17
    je .Lrep_17_count
    add eax, 11
    xor edx, edx
    jmp .Lrep_have
.Lrep_16_count:
    add eax, 3
    mov edx, dword ptr [rbx + I_LENS_POS]
    test edx, edx
    jz .Linf_err_format
    dec edx
    movzx edx, byte ptr [rbx + rdx + I_LENS]
    jmp .Lrep_have
.Lrep_17_count:
    add eax, 3
    xor edx, edx
.Lrep_have:
    mov ecx, dword ptr [rbx + I_LENS_POS]
    mov r8d, ecx
    add r8d, eax
    cmp r8d, dword ptr [rbx + I_LENS_TOTAL]
    ja .Linf_err_format
    lea rdi, [rbx + rcx + I_LENS]
    mov ecx, eax
    mov al, dl
    rep stosb
    mov dword ptr [rbx + I_LENS_POS], r8d
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS
    jmp .Linf_dispatch
.Lphi_dyn_build_lit:
    lea rdi, [rbx + I_LIT_COUNT]
    lea rsi, [rbx + I_LIT_SYM]
    lea rdx, [rbx + I_LENS]
    mov ecx, dword ptr [rbx + I_DYN_HLIT]
    call asmgz_huff_build
    test eax, eax
    js .Linf_err_format
    jz .Llit_tree_ok
    lea rdi, [rbx + I_LIT_COUNT]
    xor esi, esi
    call asmgz_tree_incomplete_ok
    test eax, eax
    jz .Linf_err_format
.Llit_tree_ok:
    lea rdi, [rbx + I_LIT_TAB]
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    call asmgz_tab_build
    mov dword ptr [rbx + I_PHASE], PH_DYN_BUILD_DIST
.Lphi_dyn_build_dist:
    lea rdi, [rbx + I_DIST_COUNT]
    lea rsi, [rbx + I_DIST_SYM]
    lea rdx, [rbx + I_LENS]
    mov eax, dword ptr [rbx + I_DYN_HLIT]
    add rdx, rax
    mov ecx, dword ptr [rbx + I_DYN_HDIST]
    call asmgz_huff_build
    test eax, eax
    js .Linf_err_format
    jz .Ldist_build_ok
    lea rdi, [rbx + I_DIST_COUNT]
    mov esi, 1
    call asmgz_tree_incomplete_ok
    test eax, eax
    jz .Linf_err_format
.Ldist_build_ok:
    lea rdi, [rbx + I_DIST_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    call asmgz_tab_build
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_decode_sym:
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
.Ldecode_loop:
    mov r10d, dword ptr [rbx + I_BITBUF]
    mov r11d, dword ptr [rbx + I_BITCNT]
    mov r8, qword ptr [rbx + I_INPTR]
    mov r9, qword ptr [rbx + I_INLEFT]
    mov rsi, qword ptr [rbx + I_OUTPTR]
    mov rdi, qword ptr [rbx + I_OUTLEFT]
    mov r12d, dword ptr [rbx + I_WPOS]
    mov r13d, dword ptr [rbx + I_WINDOW_FILLED]
    mov r14d, dword ptr [rbx + I_TOTAL_OUT]
    mov r15, rsi
.Lfast_loop:
    cmp r11d, 15
    jae .Lfast_have
    cmp r9, 2
    jb .Lfast_fill
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp .Lfast_have
.Lfast_fill:
    test r9, r9
    jnz .Lfast_fill_have
    cmp dword ptr [rbx + I_FORMAT], FMT_RAW
    je .Lfast_slow
    jmp .Lfast_need_in
.Lfast_fill_have:
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    cmp r11d, 15
    jb .Lfast_fill
.Lfast_have:
    mov eax, r10d
    and eax, 1023
    movzx ecx, word ptr [rbx + rax*2 + I_LIT_TAB]
    test ecx, ecx
    jz .Lfast_slow
    mov eax, ecx
    and eax, 511
    shr ecx, 9
    shr r10d, cl
    sub r11d, ecx
    cmp eax, 256
    jae .Lfast_match
    test rdi, rdi
    jz .Lfast_need_out
    mov byte ptr [rsi], al
    inc rsi
    dec rdi
    inc r14d
    jmp .Lfast_loop
.Lfast_match:
    cmp eax, 285
    ja .Lfast_sym_slow
    cmp eax, 256
    je .Lfast_sym_slow
    mov dword ptr [rsp + 4], eax
    sub eax, 257
    lea rcx, [rip + asmgz_len_base]
    movzx edx, word ptr [rcx + rax*2]
    lea rcx, [rip + asmgz_len_ebits]
    movzx ecx, byte ptr [rcx + rax]
    mov dword ptr [rsp + 0], edx
    test ecx, ecx
    jz .Lm_len_no_extra
    mov edx, ecx
.Lm_len_refill:
    cmp r11d, edx
    jae .Lm_len_refilled
    cmp r9, 2
    jb .Lm_len_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp .Lm_len_refill
.Lm_len_rbyte:
    test r9, r9
    jz .Lm_fb_len_extra
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp .Lm_len_refill
.Lm_len_refilled:
    mov eax, 1
    mov ecx, edx
    shl eax, cl
    dec eax
    and eax, r10d
    shr r10d, cl
    sub r11d, edx
    add eax, dword ptr [rsp + 0]
    jmp .Lm_len_have
.Lm_len_no_extra:
    mov eax, dword ptr [rsp + 0]
.Lm_len_have:
    mov dword ptr [rsp + 8], eax
    mov edx, 15
.Lm_dist_refill:
    cmp r11d, edx
    jae .Lm_dist_ready
    cmp r9, 2
    jb .Lm_dist_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp .Lm_dist_refill
.Lm_dist_rbyte:
    test r9, r9
    jz .Lm_fb_dist_sym
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp .Lm_dist_refill
.Lm_dist_ready:
    mov eax, r10d
    and eax, 1023
    movzx ecx, word ptr [rbx + rax*2 + I_DIST_TAB]
    test ecx, ecx
    jz .Lm_fb_dist_sym
    mov eax, ecx
    and eax, 511
    shr ecx, 9
    shr r10d, cl
    sub r11d, ecx
    cmp eax, 29
    ja .Lm_err_format
    mov dword ptr [rsp + 12], eax
    lea rcx, [rip + asmgz_dist_base]
    movzx edx, word ptr [rcx + rax*2]
    lea rcx, [rip + asmgz_dist_ebits]
    movzx ecx, byte ptr [rcx + rax]
    mov dword ptr [rsp + 0], edx
    test ecx, ecx
    jz .Lm_dist_no_extra
    mov edx, ecx
.Lm_dextra_refill:
    cmp r11d, edx
    jae .Lm_dextra_ready
    cmp r9, 2
    jb .Lm_dextra_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp .Lm_dextra_refill
.Lm_dextra_rbyte:
    test r9, r9
    jz .Lm_fb_dist_extra
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp .Lm_dextra_refill
.Lm_dextra_ready:
    mov eax, 1
    mov ecx, edx
    shl eax, cl
    dec eax
    and eax, r10d
    shr r10d, cl
    sub r11d, edx
    add eax, dword ptr [rsp + 0]
    jmp .Lm_dist_have
.Lm_dist_no_extra:
    mov eax, dword ptr [rsp + 0]
.Lm_dist_have:
    mov edx, eax
    test edx, edx
    jz .Lm_err_format
    cmp edx, 32768
    ja .Lm_err_format
    mov rax, rsi
    sub rax, r15
    mov ecx, r13d
    add rax, rcx
    cmp rdx, rax
    ja .Lm_err_format
    mov dword ptr [rsp + 16], edx
    mov ecx, dword ptr [rsp + 8]
    cmp rcx, rdi
    ja .Lm_fb_copy_match
    mov rdx, rsi
    sub rdx, r15
    mov eax, dword ptr [rsp + 16]
    cmp rax, rdx
    jbe .Lm_copy_output
    sub rax, rdx
    mov edx, r12d
    sub edx, eax
    and edx, 32767
    mov dword ptr [rsp + 20], edx
    mov ecx, dword ptr [rsp + 8]
    cmp rax, rcx
    cmova rax, rcx
    mov dword ptr [rsp + 24], eax
    mov edx, dword ptr [rsp + 8]
    sub edx, eax
    mov dword ptr [rsp + 0], edx
.Lm_wloop:
    mov ecx, dword ptr [rsp + 24]
    test ecx, ecx
    jz .Lm_wdone
    mov eax, dword ptr [rsp + 20]
    movzx edx, byte ptr [rbx + rax + I_WINDOW]
    mov byte ptr [rsi], dl
    inc rsi
    inc eax
    and eax, 32767
    mov dword ptr [rsp + 20], eax
    dec ecx
    mov dword ptr [rsp + 24], ecx
    jmp .Lm_wloop
.Lm_wdone:
    mov edx, dword ptr [rsp + 0]
    test edx, edx
    jz .Lm_match_done
    mov eax, dword ptr [rsp + 16]
    mov rcx, rsi
    sub rcx, rax
    jmp .Lm_copy_start
.Lm_copy_output:
    mov edx, dword ptr [rsp + 8]
    mov eax, dword ptr [rsp + 16]
    mov rcx, rsi
    sub rcx, rax
.Lm_copy_start:
    mov eax, dword ptr [rsp + 16]
    cmp eax, 8
    jb .Lm_cp_small_dist
    cmp edx, 8
    jb .Lm_cp_tail_fast
.Lm_cp_qword:
    mov rax, qword ptr [rcx]
    mov qword ptr [rsi], rax
    add rcx, 8
    add rsi, 8
    sub edx, 8
    cmp edx, 8
    jae .Lm_cp_qword
.Lm_cp_tail_fast:
    test edx, edx
    jz .Lm_match_done
    cmp edx, 4
    jb .Lm_cp_f2
    mov eax, dword ptr [rcx]
    mov dword ptr [rsi], eax
    add rcx, 4
    add rsi, 4
    sub edx, 4
.Lm_cp_f2:
    test edx, edx
    jz .Lm_match_done
    cmp edx, 2
    jb .Lm_cp_f1
    mov ax, word ptr [rcx]
    mov word ptr [rsi], ax
    add rcx, 2
    add rsi, 2
    sub edx, 2
.Lm_cp_f1:
    test edx, edx
    jz .Lm_match_done
    mov al, byte ptr [rcx]
    mov byte ptr [rsi], al
    inc rsi
    jmp .Lm_match_done
.Lm_cp_small_dist:
    cmp eax, 4
    jb .Lm_cp_byte
    cmp edx, 4
    jb .Lm_cp_byte
.Lm_cp_dword:
    mov eax, dword ptr [rcx]
    mov dword ptr [rsi], eax
    add rcx, 4
    add rsi, 4
    sub edx, 4
    cmp edx, 4
    jae .Lm_cp_dword
.Lm_cp_byte:
    test edx, edx
    jz .Lm_match_done
.Lm_cp_byte_loop:
    mov al, byte ptr [rcx]
    mov byte ptr [rsi], al
    inc rcx
    inc rsi
    dec edx
    jnz .Lm_cp_byte_loop
.Lm_match_done:
    mov eax, dword ptr [rsp + 8]
    sub rdi, rax
    add r14d, eax
    jmp .Lfast_loop
.Lm_fb_len_extra:
    mov eax, dword ptr [rsp + 4]
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_dist_sym:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_SYM
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_dist_extra:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov eax, dword ptr [rsp + 12]
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_EXTRA
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_copy_match:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov eax, dword ptr [rsp + 16]
    mov dword ptr [rbx + I_MATCH_DIST], eax
    mov dword ptr [rbx + I_PHASE], PH_COPY_MATCH
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_err_format:
    call .Lfast_sync
    jmp .Linf_err_format
.Lfast_sym_slow:
    mov dword ptr [rbx + I_CUR_SYM], eax
    call .Lfast_sync
    mov eax, dword ptr [rbx + I_CUR_SYM]
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_nonlit
.Lfast_sync:
    mov dword ptr [rbx + I_BITBUF], r10d
    mov dword ptr [rbx + I_BITCNT], r11d
    mov qword ptr [rbx + I_INPTR], r8
    mov qword ptr [rbx + I_INLEFT], r9
    mov qword ptr [rbx + I_OUTPTR], rsi
    mov qword ptr [rbx + I_OUTLEFT], rdi
    mov dword ptr [rbx + I_TOTAL_OUT], r14d
    mov rax, rsi
    sub rax, r15
    jz .Lfs_win_done
    cmp rax, 32768
    jb .Lfs_win_partial
    lea r10, [rsi - 32768]
    lea rdi, [rbx + I_WINDOW]
    mov rsi, r10
    mov ecx, 4096
    rep movsq
    xor r12d, r12d
    mov r13d, 32768
    jmp .Lfs_win_done
.Lfs_win_partial:
    mov r10, r15
    mov r9d, r12d
    lea r8, [rbx + I_WINDOW]
    mov rdx, rax
.Lfs_win_loop:
    test rdx, rdx
    jz .Lfs_win_partial_done
    mov eax, 32768
    sub eax, r9d
    cmp rdx, rax
    cmovb rax, rdx
    lea rdi, [r8 + r9]
    mov rsi, r10
    mov rcx, rax
    rep movsb
    mov r10, rsi
    sub rdx, rax
    add r9d, eax
    and r9d, 32767
    jmp .Lfs_win_loop
.Lfs_win_partial_done:
    mov r12d, r9d
    mov rax, qword ptr [rbx + I_OUTPTR]
    sub rax, r15
    mov ecx, r13d
    add rax, rcx
    cmp rax, 32768
    jbe .Lfs_fill_ok
    mov eax, 32768
.Lfs_fill_ok:
    mov r13d, eax
.Lfs_win_done:
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne .Lfs_crc_done
    mov rdx, qword ptr [rbx + I_OUTPTR]
    sub rdx, r15
    jz .Lfs_crc_done
    mov rsi, r15
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 0x100
    jz .Lfs_crc_tab
    sub rsp, 8
    call asmgz_crc_pclmul
    add rsp, 8
    jmp .Lfs_crc_store
.Lfs_crc_tab:
    sub rsp, 8
    call asmgz_crc_raw
    add rsp, 8
.Lfs_crc_store:
    mov dword ptr [rbx + I_CRC], eax
.Lfs_crc_done:
    mov dword ptr [rbx + I_WPOS], r12d
    mov dword ptr [rbx + I_WINDOW_FILLED], r13d
    ret
.Lfast_need_in:
    call .Lfast_sync
    jmp .Linf_need_in
.Lfast_need_out:
    mov dword ptr [rbx + I_CUR_SYM], eax
    call .Lfast_sync
    mov dword ptr [rbx + I_PHASE], PH_EMIT_LIT
    jmp .Linf_need_out
.Lfast_slow:
    call .Lfast_sync
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
.Ldecode_slow_entry:
    mov rdi, rbx
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    lea rcx, [rbx + I_LIT_TAB]
    call asmgz_huff_lookup
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 256
    jae .Ldecode_nonlit
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je .Ldecode_lit_full
    jmp .Lliteral_ready
.Ldecode_lit_full:
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_EMIT_LIT
    jmp .Linf_need_out
.Ldecode_nonlit:
    mov dword ptr [rbx + I_CUR_SYM], eax
    cmp eax, 256
    je .Lphi_block_end
    cmp eax, 285
    ja .Linf_err_format
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    jmp .Linf_dispatch
.Lphi_emit_lit:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je .Linf_need_out
.Lliteral_ready:
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    mov rdx, qword ptr [rbx + I_OUTPTR]
    mov byte ptr [rdx], al
    inc rdx
    mov qword ptr [rbx + I_OUTPTR], rdx
    dec qword ptr [rbx + I_OUTLEFT]
    mov edx, dword ptr [rbx + I_WPOS]
    mov byte ptr [rbx + rdx + I_WINDOW], al
    inc edx
    and edx, 32767
    mov dword ptr [rbx + I_WPOS], edx
    inc dword ptr [rbx + I_TOTAL_OUT]
    mov edx, dword ptr [rbx + I_WINDOW_FILLED]
    cmp edx, 32768
    adc edx, 0
    mov dword ptr [rbx + I_WINDOW_FILLED], edx
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne .Llit_crc_skip
    movzx edx, al
    mov ecx, dword ptr [rbx + I_CRC]
    xor dl, cl
    shr ecx, 8
    xor ecx, dword ptr [rbp + rdx*4]
    mov dword ptr [rbx + I_CRC], ecx
.Llit_crc_skip:
    jmp .Ldecode_loop
.Lphi_len_extra:
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    mov eax, dword ptr [rbx + I_CUR_SYM]
    sub eax, 257
    lea rsi, [rip + asmgz_len_base]
    movzx edx, word ptr [rsi + rax*2]
    lea rsi, [rip + asmgz_len_ebits]
    movzx ecx, byte ptr [rsi + rax]
    mov dword ptr [rbx + I_AUX], edx
    test ecx, ecx
    jz .Llen_no_extra
    mov rdi, rbx
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    add eax, dword ptr [rbx + I_AUX]
    jmp .Llen_have
.Llen_no_extra:
    mov eax, dword ptr [rbx + I_AUX]
.Llen_have:
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_SYM
.Lphi_dist_sym:
    mov rdi, rbx
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    lea rcx, [rbx + I_DIST_TAB]
    call asmgz_huff_lookup
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 29
    ja .Linf_err_format
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_EXTRA
.Lphi_dist_extra:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    lea rsi, [rip + asmgz_dist_base]
    movzx edx, word ptr [rsi + rax*2]
    lea rsi, [rip + asmgz_dist_ebits]
    movzx ecx, byte ptr [rsi + rax]
    mov dword ptr [rbx + I_AUX], edx
    test ecx, ecx
    jz .Ldist_no_extra
    mov rdi, rbx
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    add eax, dword ptr [rbx + I_AUX]
    jmp .Ldist_have
.Ldist_no_extra:
    mov eax, dword ptr [rbx + I_AUX]
.Ldist_have:
    test eax, eax
    jz .Linf_err_format
    cmp eax, 32768
    ja .Linf_err_format
    cmp eax, dword ptr [rbx + I_WINDOW_FILLED]
    ja .Linf_err_format
    mov dword ptr [rbx + I_MATCH_DIST], eax
    mov dword ptr [rbx + I_PHASE], PH_COPY_MATCH
.Lphi_copy_match:
.Lcopy_chunk:
    mov r8d, dword ptr [rbx + I_MATCH_LEN]
    test r8d, r8d
    jz .Lcopy_done
    mov r9, qword ptr [rbx + I_OUTLEFT]
    test r9, r9
    jz .Linf_need_out
    cmp r9, r8
    cmovb r8, r9
    mov qword ptr [rsp], r8
    mov rax, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rsp + 8], rax
    mov edx, dword ptr [rbx + I_MATCH_DIST]
    mov qword ptr [rsp + 16], rdx
    mov rax, rdx
    cmp rax, r8
    cmova rax, r8
    mov qword ptr [rsp + 24], rax
    mov ecx, dword ptr [rbx + I_WPOS]
    sub ecx, edx
    and ecx, 32767
    mov edx, ecx
    mov rdi, qword ptr [rsp + 8]
    lea rsi, [rbx + I_WINDOW]
    mov rcx, qword ptr [rsp + 24]
    call asmgz_ring_read
    mov r9, qword ptr [rsp + 8]
    mov r10, qword ptr [rsp + 24]
    mov r11, qword ptr [rsp]
    sub r11, r10
    test r11, r11
    jz .Lcopy_win
    cmp r10, 8
    jb .Lcopy_double
    lea rsi, [r9]
    lea rdi, [r9 + r10]
.Lcopy_qword:
    cmp r11, 8
    jb .Lcopy_tail
    mov rax, qword ptr [rsi]
    mov qword ptr [rdi], rax
    add rsi, 8
    add rdi, 8
    sub r11, 8
    jmp .Lcopy_qword
.Lcopy_tail:
    test r11, r11
    jz .Lcopy_win
.Lcopy_tail_byte:
    mov al, byte ptr [rsi]
    mov byte ptr [rdi], al
    inc rsi
    inc rdi
    dec r11
    jnz .Lcopy_tail_byte
    jmp .Lcopy_win
.Lcopy_double:
    test r11, r11
    jz .Lcopy_win
    mov rax, r10
    cmp rax, r11
    cmova rax, r11
    lea rsi, [r9]
    lea rdi, [r9 + r10]
    mov rcx, rax
    add r10, rax
    sub r11, rax
    rep movsb
    jmp .Lcopy_double
.Lcopy_win:
    lea rdi, [rbx + I_WINDOW]
    mov esi, dword ptr [rbx + I_WPOS]
    mov rdx, qword ptr [rsp + 8]
    mov rcx, qword ptr [rsp]
    call asmgz_ring_write
    mov dword ptr [rbx + I_WPOS], eax
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne .Lcopy_crc_skip
    mov rsi, qword ptr [rsp + 8]
    mov rdx, qword ptr [rsp]
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 0x100
    jz .Lcopy_crc_tab
    call asmgz_crc_pclmul
    jmp .Lcopy_crc_done
.Lcopy_crc_tab:
    call asmgz_crc_raw
.Lcopy_crc_done:
    mov dword ptr [rbx + I_CRC], eax
.Lcopy_crc_skip:
    mov r8, qword ptr [rsp]
    add qword ptr [rbx + I_OUTPTR], r8
    sub qword ptr [rbx + I_OUTLEFT], r8
    sub dword ptr [rbx + I_MATCH_LEN], r8d
    add dword ptr [rbx + I_TOTAL_OUT], r8d
    mov eax, dword ptr [rbx + I_WINDOW_FILLED]
    add rax, r8
    cmp rax, 32768
    jbe .Lcopy_fill_ok
    mov eax, 32768
.Lcopy_fill_ok:
    mov dword ptr [rbx + I_WINDOW_FILLED], eax
    jmp .Lcopy_chunk
.Lcopy_done:
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_block_end:
    cmp dword ptr [rbx + I_BFINAL], 0
    jne .Lphi_tr_align
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lphi_tr_align:
    mov ecx, dword ptr [rbx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [rbx + I_BITBUF]
    shr eax, cl
    mov dword ptr [rbx + I_BITBUF], eax
    sub dword ptr [rbx + I_BITCNT], ecx
    cmp dword ptr [rbx + I_FORMAT], FMT_RAW
    jne .Ltr_not_raw
    mov ecx, dword ptr [rbx + I_BITCNT]
    shr ecx, 3
    jz .Ltr_rewind_done
    mov rax, qword ptr [rsp + 40]
    mov rax, qword ptr [rax]
    mov rdx, qword ptr [rbx + I_INLEFT]
    sub rax, rdx
    cmp rcx, rax
    cmovb rax, rcx
    test rax, rax
    jz .Ltr_rewind_done
    mov rdx, qword ptr [rbx + I_INPTR]
    sub rdx, rax
    mov qword ptr [rbx + I_INPTR], rdx
    add qword ptr [rbx + I_INLEFT], rax
.Ltr_rewind_done:
    xor eax, eax
    mov dword ptr [rbx + I_BITBUF], eax
    mov dword ptr [rbx + I_BITCNT], eax
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Ltr_not_raw:
    mov dword ptr [rbx + I_HDR_LEFT], 0
    mov dword ptr [rbx + I_PHASE], PH_TR_TRAILER
.Lphi_tr_trailer:
    mov rdi, rbx
    mov ecx, 16
    call asmgz_bits_get
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [rbx + I_HDR_LEFT]
    cmp dword ptr [rbx + I_FORMAT], FMT_ZLIB
    je .Ltr_zlib
    cmp ecx, 0
    je .Ltr_gzip_w0
    cmp ecx, 1
    je .Ltr_gzip_w1
    cmp ecx, 2
    je .Ltr_gzip_w2
    shl eax, 16
    or eax, dword ptr [rbx + I_AUX]
    mov ecx, dword ptr [rbx + I_CRC]
    not ecx
    cmp ecx, dword ptr [rbx + I_AUX2]
    jne .Linf_err_crc
    cmp eax, dword ptr [rbx + I_TOTAL_OUT]
    jne .Linf_err_isize
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Ltr_gzip_w0:
    mov dword ptr [rbx + I_AUX], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_gzip_w1:
    shl eax, 16
    or eax, dword ptr [rbx + I_AUX]
    mov dword ptr [rbx + I_AUX2], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_gzip_w2:
    mov dword ptr [rbx + I_AUX], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_zlib:
    test ecx, ecx
    jnz .Ltr_zlib_w1
    rol ax, 8
    shl eax, 16
    mov dword ptr [rbx + I_AUX2], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_zlib_w1:
    rol ax, 8
    or eax, dword ptr [rbx + I_AUX2]
    mov dword ptr [rbx + I_AUX], eax
    call .Ladler_sync
    mov eax, dword ptr [rbx + I_AUX]
    cmp eax, dword ptr [rbx + I_CRC]
    jne .Linf_err_crc
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Lphi_done:
    jmp .Linf_ret_done
.Lphi_error:
    mov eax, dword ptr [rbx + I_AUX]
    jmp .Linf_ret
.Linf_need_in:
    mov eax, 2
    jmp .Linf_ret
.Linf_need_out:
    mov eax, 3
    jmp .Linf_ret
.Linf_err_arg:
    mov eax, -1
    jmp .Linf_out_sync
.Linf_err_state:
    mov eax, -7
    jmp .Linf_err_set
.Linf_err_format:
    mov eax, -2
    jmp .Linf_err_set
.Linf_err_header:
    mov eax, -3
    jmp .Linf_err_set
.Linf_err_crc:
    mov eax, -4
    jmp .Linf_err_set
.Linf_err_isize:
    mov eax, -5
    jmp .Linf_err_set
.Linf_err_unsupported:
    mov eax, -6
.Linf_err_set:
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_PHASE], PH_ERROR
    jmp .Linf_ret
.Linf_ret_done:
    mov eax, 1
.Linf_ret:
    mov dword ptr [rsp + 24], eax
    cmp dword ptr [rbx + I_FORMAT], FMT_ZLIB
    jne .Lret_chk_done
    call .Ladler_sync
.Lret_chk_done:
    mov eax, dword ptr [rsp + 24]
    mov rcx, qword ptr [rsp + 32]
    mov rdx, qword ptr [rbx + I_INPTR]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 40]
    mov rdx, qword ptr [rbx + I_INLEFT]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 48]
    mov rdx, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 56]
    mov rdx, qword ptr [rbx + I_OUTLEFT]
    mov qword ptr [rcx], rdx
    jmp .Linf_out_sync
.Linf_out_sync:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size asmgz_inflate, .-asmgz_inflate
# -----| update zlib Adler-32 for bytes produced since the saved start
# Called only from asmgz_inflate with rbx = state and the saved start at [rsp + 64].
.Ladler_sync:
    mov rsi, qword ptr [rsp + 72]
    mov rdx, qword ptr [rbx + I_OUTPTR]
    sub rdx, rsi
    jz .Ladler_sync_done
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 8
    call asmgz_adler32_update
    add rsp, 8
    mov dword ptr [rbx + I_CRC], eax
    mov rax, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rsp + 72], rax
.Ladler_sync_done:
    ret
.section .text.asmgz_inflate,"ax",@progbits
.type asmgz_inflate_jt, @object
# -----| inflate phase jump table
asmgz_inflate_jt:
    .long .Lphi_id1 - asmgz_inflate_jt
    .long .Lphi_id2 - asmgz_inflate_jt
    .long .Lphi_cm - asmgz_inflate_jt
    .long .Lphi_flg - asmgz_inflate_jt
    .long .Lphi_skip - asmgz_inflate_jt
    .long .Lphi_fname - asmgz_inflate_jt
    .long .Lphi_comment - asmgz_inflate_jt
    .long .Lphi_fhcrc_lo - asmgz_inflate_jt
    .long .Lphi_fhcrc_hi - asmgz_inflate_jt
    .long .Lphi_block - asmgz_inflate_jt
    .long .Lphi_st_align - asmgz_inflate_jt
    .long .Lphi_st_len - asmgz_inflate_jt
    .long .Lphi_st_nlen - asmgz_inflate_jt
    .long .Lphi_st_copy - asmgz_inflate_jt
    .long .Lphi_fixed_build - asmgz_inflate_jt
    .long .Lphi_dyn_hlit - asmgz_inflate_jt
    .long .Lphi_dyn_hdist - asmgz_inflate_jt
    .long .Lphi_dyn_hclen - asmgz_inflate_jt
    .long .Lphi_dyn_clen - asmgz_inflate_jt
    .long .Lphi_dyn_lens - asmgz_inflate_jt
    .long .Lphi_dyn_lens_rep - asmgz_inflate_jt
    .long .Lphi_dyn_build_lit - asmgz_inflate_jt
    .long .Lphi_dyn_build_dist - asmgz_inflate_jt
    .long .Lphi_decode_sym - asmgz_inflate_jt
    .long .Lphi_emit_lit - asmgz_inflate_jt
    .long .Lphi_len_extra - asmgz_inflate_jt
    .long .Lphi_dist_sym - asmgz_inflate_jt
    .long .Lphi_dist_extra - asmgz_inflate_jt
    .long .Lphi_copy_match - asmgz_inflate_jt
    .long .Lphi_block_end - asmgz_inflate_jt
    .long .Lphi_tr_align - asmgz_inflate_jt
    .long .Lphi_tr_trailer - asmgz_inflate_jt
    .long .Lphi_zheader - asmgz_inflate_jt
    .long .Lphi_done - asmgz_inflate_jt
    .long .Lphi_fextra - asmgz_inflate_jt
    .long .Lphi_error - asmgz_inflate_jt
.size asmgz_inflate_jt, .-asmgz_inflate_jt
.local asmgz_inflate_jt

.section .note.GNU-stack,"",@progbits
