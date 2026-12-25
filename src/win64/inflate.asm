; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_cl_order:BYTE
        EXTERN asmgz_cpu_pclmul:PROC
        EXTERN asmgz_crc_byte:PROC
        EXTERN asmgz_crc_pclmul:PROC
        EXTERN asmgz_crc_raw:PROC
        EXTERN asmgz_crc_tab:BYTE
        EXTERN asmgz_adler32_update:PROC
        EXTERN asmgz_dist_base:BYTE
        EXTERN asmgz_dist_ebits:BYTE
        EXTERN asmgz_len_base:BYTE
        EXTERN asmgz_len_ebits:BYTE
        EXTERN asmgz_rev4:BYTE


; -----| inflate state offsets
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

; -----| stream formats
FMT_GZIP EQU 0
FMT_ZLIB EQU 1
FMT_RAW EQU 2

; -----| inflate phases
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

.code
; -----| ensure the decode bit buffer has n bits
asmgz_bits_need:
    mov r8, rdi
    mov r9d, ecx
L_bn_loop:
    mov ecx, dword ptr [r8 + I_BITCNT]
    cmp ecx, r9d
    jae L_bn_ok
    cmp qword ptr [r8 + I_INLEFT], 0
    je L_bn_need
    mov rdx, qword ptr [r8 + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [r8 + I_INPTR], rdx
    dec qword ptr [r8 + I_INLEFT]
    shl eax, cl
    or dword ptr [r8 + I_BITBUF], eax
    add ecx, 8
    mov dword ptr [r8 + I_BITCNT], ecx
    jmp L_bn_loop
L_bn_ok:
    xor eax, eax
    ret
L_bn_need:
    mov eax, 1
    ret
; -----| read n bits from the decode bit buffer
asmgz_bits_get:
    push rdi
    push rcx
    sub rsp, 40
    call asmgz_bits_need
    add rsp, 40
    pop rcx
    pop rdi
    test eax, eax
    jnz L_bg_need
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
L_bg_need:
    mov eax, -1
    ret
; -----| build a canonical Huffman tree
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
L_hb_count:
    cmp ebx, r11d
    jae L_hb_count_done
    movzx eax, byte ptr [r10 + rbx]
    cmp eax, 15
    ja L_hb_bad
    test eax, eax
    jz L_hb_count_next
    inc word ptr [r8 + rax*2]
L_hb_count_next:
    inc ebx
    jmp L_hb_count
L_hb_count_done:
    xor eax, eax
    mov word ptr [rsp], ax
    mov ebx, 1
L_hb_off:
    cmp ebx, 16
    jae L_hb_off_done
    movzx ecx, word ptr [rsp + rbx*2 - 2]
    movzx eax, word ptr [r8 + rbx*2 - 2]
    add eax, ecx
    mov word ptr [rsp + rbx*2], ax
    inc ebx
    jmp L_hb_off
L_hb_off_done:
    xor ebx, ebx
L_hb_fill:
    cmp ebx, r11d
    jae L_hb_fill_done
    movzx eax, byte ptr [r10 + rbx]
    test eax, eax
    jz L_hb_fill_next
    movzx ecx, word ptr [rsp + rax*2]
    mov word ptr [r9 + rcx*2], bx
    inc ecx
    mov word ptr [rsp + rax*2], cx
L_hb_fill_next:
    inc ebx
    jmp L_hb_fill
L_hb_fill_done:
    mov eax, 1
    mov ebx, 1
L_hb_kraft:
    movzx ecx, word ptr [r8 + rbx*2]
    shl eax, 1
    sub eax, ecx
    js L_hb_bad
    inc ebx
    cmp ebx, 16
    jb L_hb_kraft
    jmp L_hb_done
L_hb_bad:
    mov eax, -1
L_hb_done:
    add rsp, 32
    pop rbx
    ret
; -----| check whether an incomplete Huffman tree is valid
asmgz_tree_incomplete_ok:
    mov ecx, 2
    xor edx, edx
L_tio_scan:
    or dx, word ptr [rdi + rcx*2]
    inc ecx
    cmp ecx, 16
    jb L_tio_scan
    test edx, edx
    jnz L_tio_bad
    movzx eax, word ptr [rdi + 2]
    cmp eax, 1
    je L_tio_ok
    test esi, esi
    jz L_tio_bad
    test eax, eax
    jnz L_tio_bad
L_tio_ok:
    mov eax, 1
    ret
L_tio_bad:
    xor eax, eax
    ret
; -----| decode a long Huffman code bit by bit
asmgz_huff_slow:
    push rbx
    push r12
    mov eax, dword ptr [rdi + I_BITBUF]
    mov ecx, dword ptr [rdi + I_BITCNT]
    xor r8d, r8d
    xor r9d, r9d
    xor r10d, r10d
    mov r11d, 1
L_hd_loop:
    test ecx, ecx
    jz L_hd_need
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
    jl L_hd_found
    add r10d, ebx
    add r9d, ebx
    shl r9d, 1
    inc r11d
    cmp r11d, 15
    jle L_hd_loop
    mov dword ptr [rdi + I_BITBUF], eax
    mov dword ptr [rdi + I_BITCNT], ecx
    mov eax, -2
    jmp L_hd_out
L_hd_need:
    mov eax, -1
    jmp L_hd_out
L_hd_found:
    mov dword ptr [rdi + I_BITBUF], eax
    mov dword ptr [rdi + I_BITCNT], ecx
    sub r8d, r9d
    add r10d, r8d
    movzx eax, word ptr [rdx + r10*2]
    jmp L_hd_out
L_hd_out:
    pop r12
    pop rbx
    ret
; -----| decode one Huffman symbol
asmgz_huff_lookup:
    mov r11, rcx
    mov r8d, dword ptr [rdi + I_BITCNT]
    mov r9d, dword ptr [rdi + I_BITBUF]
L_hl_fill:
    cmp r8d, 15
    jae L_hl_ready
    cmp qword ptr [rdi + I_INLEFT], 0
    je L_hl_tail
    mov r10, qword ptr [rdi + I_INPTR]
    movzx eax, byte ptr [r10]
    inc r10
    mov qword ptr [rdi + I_INPTR], r10
    dec qword ptr [rdi + I_INLEFT]
    mov ecx, r8d
    shl eax, cl
    or r9d, eax
    add r8d, 8
    jmp L_hl_fill
L_hl_tail:
    cmp r8d, 10
    jb L_hl_slow
L_hl_ready:
    mov eax, r9d
    and eax, 1023
    movzx r10d, word ptr [r11 + rax*2]
    test r10d, r10d
    jz L_hl_slow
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
L_hl_slow:
    mov dword ptr [rdi + I_BITBUF], r9d
    mov dword ptr [rdi + I_BITCNT], r8d
    jmp asmgz_huff_slow
; -----| copy bytes from the history ring buffer
asmgz_ring_read:
    mov r11, rsi
    mov r8, rcx
L_rr_loop:
    test r8, r8
    jz L_rr_done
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
    jmp L_rr_loop
L_rr_done:
    mov eax, edx
    ret
; -----| copy bytes into the history ring buffer
asmgz_ring_write:
    mov r8, rdi
    mov r9d, esi
    mov r10, rdx
    mov r11, rcx
L_rw_loop:
    test r11, r11
    jz L_rw_done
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
    jmp L_rw_loop
L_rw_done:
    mov eax, r9d
    ret
; -----| build an 8-bit Huffman lookup table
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
    lea r15, asmgz_rev4
    xor ebp, ebp
    xor r8d, r8d
    mov r9d, 1
L_tb_len:
    movzx eax, word ptr [r13 + r9*2 - 2]
    add ebp, eax
    shl ebp, 1
    movzx ebx, word ptr [r13 + r9*2]
    test ebx, ebx
    jz L_tb_next_len
    xor r10d, r10d
L_tb_sym:
    cmp r10d, ebx
    jae L_tb_next_len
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
    and ecx, 0Fh
    shr eax, 4
    and eax, 0Fh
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
L_tb_fill:
    cmp eax, 1024
    jae L_tb_next_sym
    mov word ptr [r12 + rax*2], r11w
    add eax, edx
    jmp L_tb_fill
L_tb_next_sym:
    inc r10d
    inc r8d
    jmp L_tb_sym
L_tb_next_len:
    inc r9d
    cmp r9d, 10
    jbe L_tb_len
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; -----| build the fixed literal and length table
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
L_fl_a:
    mov eax, ecx
    add eax, 256
    mov word ptr [rdx + rcx*2], ax
    inc ecx
    cmp ecx, 24
    jb L_fl_a
    xor ecx, ecx
L_fl_b:
    mov word ptr [rdx + rcx*2 + 48], cx
    inc ecx
    cmp ecx, 144
    jb L_fl_b
    xor ecx, ecx
L_fl_c:
    mov eax, ecx
    add eax, 280
    mov word ptr [rdx + rcx*2 + 336], ax
    inc ecx
    cmp ecx, 8
    jb L_fl_c
    xor ecx, ecx
L_fl_d:
    mov eax, ecx
    add eax, 144
    mov word ptr [rdx + rcx*2 + 352], ax
    inc ecx
    cmp ecx, 112
    jb L_fl_d
    ret
; -----| build the fixed distance table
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
L_fd_loop:
    mov word ptr [rdx + rcx*2], cx
    inc ecx
    cmp ecx, 32
    jb L_fd_loop
    ret
PUBLIC asmgz_inflate_init
; -----| initialise a decompressor state
asmgz_inflate_init:
    xor edx, edx
    jmp asmgz_inflate_init_format
PUBLIC asmgz_inflate_init_format
; -----| initialise a decompressor state with a format
asmgz_inflate_init_format:
    test rcx, rcx
    jz L_iif_arg
    cmp edx, 2
    ja L_iif_arg
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    mov esi, edx
    call asmgz_inflate_reset
    mov dword ptr [rdi + I_FORMAT], esi
    xor eax, eax
    add rsp, 40
    pop rsi
    pop rdi
    ret
L_iif_arg:
    mov eax, -1
    ret
PUBLIC asmgz_inflate_reset
; -----| reset a decompressor state
asmgz_inflate_reset:
    push rdi
    mov rdi, rcx
    test rdi, rdi
    jz L_ir_arg
    xor eax, eax
    mov dword ptr [rdi + I_FORMAT], eax
    mov ecx, 14
    lea rdi, [rdi + I_CRC]
    rep stosq
    mov dword ptr [rdi - 112], -1
    xor eax, eax
    pop rdi
    ret
L_ir_arg:
    mov eax, -1
    pop rdi
    ret
; -----| inflate phase jump table
asmgz_inflate_jt     dd L_phi_id1 - asmgz_inflate_jt
    dd L_phi_id2 - asmgz_inflate_jt
    dd L_phi_cm - asmgz_inflate_jt
    dd L_phi_flg - asmgz_inflate_jt
    dd L_phi_skip - asmgz_inflate_jt
    dd L_phi_fname - asmgz_inflate_jt
    dd L_phi_comment - asmgz_inflate_jt
    dd L_phi_fhcrc_lo - asmgz_inflate_jt
    dd L_phi_fhcrc_hi - asmgz_inflate_jt
    dd L_phi_block - asmgz_inflate_jt
    dd L_phi_st_align - asmgz_inflate_jt
    dd L_phi_st_len - asmgz_inflate_jt
    dd L_phi_st_nlen - asmgz_inflate_jt
    dd L_phi_st_copy - asmgz_inflate_jt
    dd L_phi_fixed_build - asmgz_inflate_jt
    dd L_phi_dyn_hlit - asmgz_inflate_jt
    dd L_phi_dyn_hdist - asmgz_inflate_jt
    dd L_phi_dyn_hclen - asmgz_inflate_jt
    dd L_phi_dyn_clen - asmgz_inflate_jt
    dd L_phi_dyn_lens - asmgz_inflate_jt
    dd L_phi_dyn_lens_rep - asmgz_inflate_jt
    dd L_phi_dyn_build_lit - asmgz_inflate_jt
    dd L_phi_dyn_build_dist - asmgz_inflate_jt
    dd L_phi_decode_sym - asmgz_inflate_jt
    dd L_phi_emit_lit - asmgz_inflate_jt
    dd L_phi_len_extra - asmgz_inflate_jt
    dd L_phi_dist_sym - asmgz_inflate_jt
    dd L_phi_dist_extra - asmgz_inflate_jt
    dd L_phi_copy_match - asmgz_inflate_jt
    dd L_phi_block_end - asmgz_inflate_jt
    dd L_phi_tr_align - asmgz_inflate_jt
    dd L_phi_tr_trailer - asmgz_inflate_jt
    dd L_phi_zheader - asmgz_inflate_jt
    dd L_phi_done - asmgz_inflate_jt
    dd L_phi_fextra - asmgz_inflate_jt
    dd L_phi_error - asmgz_inflate_jt
PUBLIC asmgz_inflate
; -----| decompress one gzip member
asmgz_inflate:
    mov r10, qword ptr [rsp + 40]
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rdi
    push rsi
    sub rsp, 72
    mov rbx, rcx
    mov qword ptr [rsp + 32], rdx
    mov qword ptr [rsp + 40], r8
    mov qword ptr [rsp + 48], r9
    mov qword ptr [rsp + 56], r10
    test rbx, rbx
    jz L_inf_err_arg
    mov rax, qword ptr [rdx]
    mov qword ptr [rbx + I_INPTR], rax
    mov rax, qword ptr [r8]
    mov qword ptr [rbx + I_INLEFT], rax
    mov rax, qword ptr [r9]
    mov qword ptr [rbx + I_OUTPTR], rax
    mov rax, qword ptr [r10]
    mov qword ptr [rbx + I_OUTLEFT], rax
    mov rax, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rsp + 64], rax
    lea rbp, asmgz_crc_tab
L_inf_dispatch:
    mov eax, dword ptr [rbx + I_PHASE]
    cmp eax, PH_ERROR
    ja L_inf_err_state
    lea rdx, asmgz_inflate_jt
    movsxd rax, dword ptr [rdx + rax*4]
    add rax, rdx
    jmp rax
L_phi_id1:
    mov eax, dword ptr [rbx + I_FORMAT]
    cmp eax, FMT_ZLIB
    je L_phi_zstart
    cmp eax, FMT_RAW
    je L_phi_raw_start
    mov dword ptr [rbx + I_CRC], -1
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 1fh
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_ID2
L_phi_id2:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 8bh
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_CM
L_phi_cm:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    cmp eax, 8
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    mov dword ptr [rbx + I_PHASE], PH_FLG
L_phi_flg:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    movzx ecx, dl
    test ecx, 0E0h
    jnz L_inf_err_header
    mov dword ptr [rbx + I_FLAGS], ecx
    mov dword ptr [rbx + I_HDR_LEFT], 6
    mov dword ptr [rbx + I_PHASE], PH_SKIP
L_phi_skip:
    mov ecx, dword ptr [rbx + I_HDR_LEFT]
L_skip_loop:
    test ecx, ecx
    jz L_skip_done
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_skip_need
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    dec ecx
    mov dword ptr [rbx + I_HDR_LEFT], ecx
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    jmp L_skip_loop
L_skip_need:
    mov dword ptr [rbx + I_HDR_LEFT], ecx
    jmp L_inf_need_in
L_skip_done:
    test dword ptr [rbx + I_FLAGS], 04h
    jz L_skip_no_fextra
    mov dword ptr [rbx + I_HDR_LEFT], 2
    mov dword ptr [rbx + I_PHASE], PH_FEXTRA
    jmp L_phi_fextra
L_skip_no_fextra:
    test dword ptr [rbx + I_FLAGS], 08h
    jnz L_phi_fname
    test dword ptr [rbx + I_FLAGS], 10h
    jnz L_phi_comment
    test dword ptr [rbx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_fextra:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    cmp dword ptr [rbx + I_HDR_LEFT], 2
    jne L_fe_hi
    movzx eax, dl
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_HDR_LEFT], 1
    jmp L_phi_fextra
L_fe_hi:
    movzx eax, dl
    shl eax, 8
    or eax, dword ptr [rbx + I_AUX]
    mov dword ptr [rbx + I_HDR_LEFT], eax
    and dword ptr [rbx + I_FLAGS], 0FFFFFFFBh
    mov dword ptr [rbx + I_PHASE], PH_SKIP
    jmp L_phi_skip
L_phi_fname:
    mov dword ptr [rbx + I_PHASE], PH_FNAME
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    test dl, dl
    jnz L_phi_fname
    test dword ptr [rbx + I_FLAGS], 10h
    jnz L_phi_comment
    test dword ptr [rbx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_comment:
    mov dword ptr [rbx + I_PHASE], PH_COMMENT
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov edx, eax
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 32
    call asmgz_crc_byte
    add rsp, 32
    mov dword ptr [rbx + I_CRC], eax
    test dl, dl
    jnz L_phi_comment
    test dword ptr [rbx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_fhcrc_lo:
    mov dword ptr [rbx + I_PHASE], PH_FHCRC_LO
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_PHASE], PH_FHCRC_HI
L_phi_fhcrc_hi:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    shl eax, 8
    or eax, dword ptr [rbx + I_AUX]
    mov ecx, dword ptr [rbx + I_CRC]
    not ecx
    and ecx, 0ffffh
    cmp eax, ecx
    jne L_inf_err_header
    jmp L_header_done
L_phi_raw_start:
    jmp L_begin
L_phi_zstart:
    mov dword ptr [rbx + I_HDR_LEFT], 2
    mov dword ptr [rbx + I_PHASE], PH_ZHEADER
L_phi_zheader:
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov rdx, qword ptr [rbx + I_INPTR]
    movzx eax, byte ptr [rdx]
    inc rdx
    mov qword ptr [rbx + I_INPTR], rdx
    dec qword ptr [rbx + I_INLEFT]
    dec dword ptr [rbx + I_HDR_LEFT]
    jnz L_zh_first
    mov ecx, dword ptr [rbx + I_AUX]
    mov edx, ecx
    and edx, 0Fh
    cmp edx, 8
    jne L_inf_err_header
    cmp ecx, 78h
    ja L_inf_err_header
    test eax, 20h
    jnz L_inf_err_unsupported
    shl ecx, 8
    or ecx, eax
    mov eax, ecx
    xor edx, edx
    mov ecx, 31
    div ecx
    test edx, edx
    jnz L_inf_err_header
    mov dword ptr [rbx + I_CRC], 1
    jmp L_begin
L_zh_first:
    mov dword ptr [rbx + I_AUX], eax
    jmp L_phi_zheader
L_begin:
    xor eax, eax
    mov dword ptr [rbx + I_TOTAL_OUT], eax
    mov dword ptr [rbx + I_WPOS], eax
    mov dword ptr [rbx + I_BITBUF], eax
    mov dword ptr [rbx + I_BITCNT], eax
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_header_done:
    sub rsp, 32
    call asmgz_cpu_pclmul
    add rsp, 32
    shl eax, 8
    or dword ptr [rbx + I_FLAGS], eax
    mov dword ptr [rbx + I_CRC], -1
    jmp L_begin
L_phi_block:
    mov rdi, rbx
    mov ecx, 3
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov ecx, eax
    and ecx, 1
    mov dword ptr [rbx + I_BFINAL], ecx
    shr eax, 1
    cmp eax, 0
    je L_phi_st_align
    cmp eax, 1
    je L_phi_fixed_build
    cmp eax, 2
    je L_phi_dyn_hlit
    jmp L_inf_err_format
L_phi_st_align:
    mov ecx, dword ptr [rbx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [rbx + I_BITBUF]
    shr eax, cl
    mov dword ptr [rbx + I_BITBUF], eax
    sub dword ptr [rbx + I_BITCNT], ecx
    mov dword ptr [rbx + I_PHASE], PH_ST_LEN
L_phi_st_len:
    mov rdi, rbx
    mov ecx, 16
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_ST_NLEN
L_phi_st_nlen:
    mov rdi, rbx
    mov ecx, 16
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [rbx + I_MATCH_LEN]
    mov edx, ecx
    not edx
    and edx, 0ffffh
    cmp eax, edx
    jne L_inf_err_format
    mov dword ptr [rbx + I_MATCH_LEN], ecx
    mov dword ptr [rbx + I_PHASE], PH_ST_COPY
L_phi_st_copy:
L_st_copy_loop:
    cmp dword ptr [rbx + I_MATCH_LEN], 0
    jz L_st_copy_done
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je L_inf_need_out
    cmp qword ptr [rbx + I_INLEFT], 0
    je L_inf_need_in
    mov r8d, dword ptr [rbx + I_MATCH_LEN]
    mov r9, qword ptr [rbx + I_INLEFT]
    cmp r9, r8
    cmovb r8, r9
    mov r9, qword ptr [rbx + I_OUTLEFT]
    cmp r9, r8
    cmovb r8, r9
    mov qword ptr [rsp], r8
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne L_st_crc_skip
    mov rsi, qword ptr [rbx + I_INPTR]
    mov rdx, r8
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 100h
    jz L_st_crc_tab
    sub rsp, 32
    call asmgz_crc_pclmul
    add rsp, 32
    jmp L_st_crc_done
L_st_crc_tab:
    sub rsp, 32
    call asmgz_crc_raw
    add rsp, 32
L_st_crc_done:
    mov dword ptr [rbx + I_CRC], eax
L_st_crc_skip:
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
L_st_win_loop:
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
    jnz L_st_win_loop
    mov dword ptr [rbx + I_WPOS], r11d
    mov r8, qword ptr [rsp]
    add dword ptr [rbx + I_TOTAL_OUT], r8d
    sub dword ptr [rbx + I_MATCH_LEN], r8d
    mov eax, dword ptr [rbx + I_WINDOW_FILLED]
    add rax, r8
    cmp rax, 32768
    jbe L_st_fill_ok
    mov eax, 32768
L_st_fill_ok:
    mov dword ptr [rbx + I_WINDOW_FILLED], eax
    jmp L_st_copy_loop
L_st_copy_done:
    cmp dword ptr [rbx + I_BFINAL], 0
    jne L_phi_tr_align
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_phi_fixed_build:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_fixed_lit_build
    add rsp, 32
    lea rdi, [rbx + I_LIT_TAB]
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    sub rsp, 32
    call asmgz_tab_build
    add rsp, 32
    mov rdi, rbx
    sub rsp, 32
    call asmgz_fixed_dist_build
    add rsp, 32
    lea rdi, [rbx + I_DIST_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    sub rsp, 32
    call asmgz_tab_build
    add rsp, 32
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_dyn_hlit:
    mov dword ptr [rbx + I_PHASE], PH_DYN_HLIT
    mov rdi, rbx
    mov ecx, 5
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    add eax, 257
    cmp eax, 286
    ja L_inf_err_format
    mov dword ptr [rbx + I_DYN_HLIT], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_HDIST
L_phi_dyn_hdist:
    mov rdi, rbx
    mov ecx, 5
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    inc eax
    mov dword ptr [rbx + I_DYN_HDIST], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_HCLEN
L_phi_dyn_hclen:
    mov rdi, rbx
    mov ecx, 4
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    add eax, 4
    mov dword ptr [rbx + I_DYN_HCLEN], eax
    xor eax, eax
    mov rdi, rbx
    add rdi, I_LENS
    mov ecx, 19
    rep stosb
    mov dword ptr [rbx + I_AUX], 0
    mov dword ptr [rbx + I_PHASE], PH_DYN_CLEN
L_phi_dyn_clen:
    mov ecx, dword ptr [rbx + I_AUX]
    cmp ecx, dword ptr [rbx + I_DYN_HCLEN]
    jae L_dyn_clen_done
    mov rdi, rbx
    mov ecx, 3
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [rbx + I_AUX]
    lea rdx, asmgz_cl_order
    movzx edx, byte ptr [rdx + rcx]
    mov byte ptr [rbx + rdx + I_LENS], al
    inc ecx
    mov dword ptr [rbx + I_AUX], ecx
    jmp L_phi_dyn_clen
L_dyn_clen_done:
    lea rdi, [rbx + I_DIST_COUNT]
    lea rsi, [rbx + I_DIST_SYM]
    lea rdx, [rbx + I_LENS]
    mov ecx, 19
    sub rsp, 32
    call asmgz_huff_build
    add rsp, 32
    test eax, eax
    jnz L_inf_err_format
    lea rdi, [rbx + I_CL_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    sub rsp, 32
    call asmgz_tab_build
    add rsp, 32
    mov eax, dword ptr [rbx + I_DYN_HLIT]
    add eax, dword ptr [rbx + I_DYN_HDIST]
    mov dword ptr [rbx + I_LENS_TOTAL], eax
    mov dword ptr [rbx + I_LENS_POS], 0
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS
L_phi_dyn_lens:
    mov eax, dword ptr [rbx + I_LENS_POS]
    cmp eax, dword ptr [rbx + I_LENS_TOTAL]
    jae L_phi_dyn_build_lit
    mov rdi, rbx
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    lea rcx, [rbx + I_CL_TAB]
    sub rsp, 32
    call asmgz_huff_lookup
    add rsp, 32
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 15
    jbe L_dyn_len_literal
    cmp eax, 18
    ja L_inf_err_format
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS_REP
    jmp L_inf_dispatch
L_dyn_len_literal:
    mov ecx, dword ptr [rbx + I_LENS_POS]
    mov byte ptr [rbx + rcx + I_LENS], al
    inc ecx
    mov dword ptr [rbx + I_LENS_POS], ecx
    jmp L_phi_dyn_lens
L_phi_dyn_lens_rep:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    mov ecx, 3
    cmp eax, 16
    je L_rep_16
    mov ecx, 3
    cmp eax, 17
    je L_rep_read
    mov ecx, 7
    jmp L_rep_read
L_rep_16:
    mov ecx, 2
L_rep_read:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [rbx + I_CUR_SYM]
    cmp ecx, 16
    je L_rep_16_count
    cmp ecx, 17
    je L_rep_17_count
    add eax, 11
    xor edx, edx
    jmp L_rep_have
L_rep_16_count:
    add eax, 3
    mov edx, dword ptr [rbx + I_LENS_POS]
    test edx, edx
    jz L_inf_err_format
    dec edx
    movzx edx, byte ptr [rbx + rdx + I_LENS]
    jmp L_rep_have
L_rep_17_count:
    add eax, 3
    xor edx, edx
L_rep_have:
    mov ecx, dword ptr [rbx + I_LENS_POS]
    mov r8d, ecx
    add r8d, eax
    cmp r8d, dword ptr [rbx + I_LENS_TOTAL]
    ja L_inf_err_format
    lea rdi, [rbx + rcx + I_LENS]
    mov ecx, eax
    mov al, dl
    rep stosb
    mov dword ptr [rbx + I_LENS_POS], r8d
    mov dword ptr [rbx + I_PHASE], PH_DYN_LENS
    jmp L_inf_dispatch
L_phi_dyn_build_lit:
    lea rdi, [rbx + I_LIT_COUNT]
    lea rsi, [rbx + I_LIT_SYM]
    lea rdx, [rbx + I_LENS]
    mov ecx, dword ptr [rbx + I_DYN_HLIT]
    sub rsp, 32
    call asmgz_huff_build
    add rsp, 32
    test eax, eax
    js L_inf_err_format
    jz L_lit_tree_ok
    lea rdi, [rbx + I_LIT_COUNT]
    xor esi, esi
    sub rsp, 32
    call asmgz_tree_incomplete_ok
    add rsp, 32
    test eax, eax
    jz L_inf_err_format
L_lit_tree_ok:
    lea rdi, [rbx + I_LIT_TAB]
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    sub rsp, 32
    call asmgz_tab_build
    add rsp, 32
    mov dword ptr [rbx + I_PHASE], PH_DYN_BUILD_DIST
L_phi_dyn_build_dist:
    lea rdi, [rbx + I_DIST_COUNT]
    lea rsi, [rbx + I_DIST_SYM]
    lea rdx, [rbx + I_LENS]
    mov eax, dword ptr [rbx + I_DYN_HLIT]
    add rdx, rax
    mov ecx, dword ptr [rbx + I_DYN_HDIST]
    sub rsp, 32
    call asmgz_huff_build
    add rsp, 32
    test eax, eax
    js L_inf_err_format
    jz L_dist_build_ok
    lea rdi, [rbx + I_DIST_COUNT]
    mov esi, 1
    sub rsp, 32
    call asmgz_tree_incomplete_ok
    add rsp, 32
    test eax, eax
    jz L_inf_err_format
L_dist_build_ok:
    lea rdi, [rbx + I_DIST_TAB]
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    sub rsp, 32
    call asmgz_tab_build
    add rsp, 32
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_decode_sym:
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
L_decode_loop:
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
L_fast_loop:
    cmp r11d, 15
    jae L_fast_have
    cmp r9, 2
    jb L_fast_fill
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp L_fast_have
L_fast_fill:
    test r9, r9
    jnz L_fast_fill_have
    cmp dword ptr [rbx + I_FORMAT], FMT_RAW
    je L_fast_slow
    jmp L_fast_need_in
L_fast_fill_have:
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    cmp r11d, 15
    jb L_fast_fill
L_fast_have:
    mov eax, r10d
    and eax, 1023
    movzx ecx, word ptr [rbx + rax*2 + I_LIT_TAB]
    test ecx, ecx
    jz L_fast_slow
    mov eax, ecx
    and eax, 511
    shr ecx, 9
    shr r10d, cl
    sub r11d, ecx
    cmp eax, 256
    jae L_fast_match
    test rdi, rdi
    jz L_fast_need_out
    mov byte ptr [rsi], al
    inc rsi
    dec rdi
    inc r14d
    jmp L_fast_loop
L_fast_match:
    cmp eax, 285
    ja L_fast_sym_slow
    cmp eax, 256
    je L_fast_sym_slow
    mov dword ptr [rsp + 4], eax
    sub eax, 257
    lea rcx, asmgz_len_base
    movzx edx, word ptr [rcx + rax*2]
    lea rcx, asmgz_len_ebits
    movzx ecx, byte ptr [rcx + rax]
    mov dword ptr [rsp + 0], edx
    test ecx, ecx
    jz L_m_len_no_extra
    mov edx, ecx
L_m_len_refill:
    cmp r11d, edx
    jae L_m_len_refilled
    cmp r9, 2
    jb L_m_len_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp L_m_len_refill
L_m_len_rbyte:
    test r9, r9
    jz L_m_fb_len_extra
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp L_m_len_refill
L_m_len_refilled:
    mov eax, 1
    mov ecx, edx
    shl eax, cl
    dec eax
    and eax, r10d
    shr r10d, cl
    sub r11d, edx
    add eax, dword ptr [rsp + 0]
    jmp L_m_len_have
L_m_len_no_extra:
    mov eax, dword ptr [rsp + 0]
L_m_len_have:
    mov dword ptr [rsp + 8], eax
    mov edx, 15
L_m_dist_refill:
    cmp r11d, edx
    jae L_m_dist_ready
    cmp r9, 2
    jb L_m_dist_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp L_m_dist_refill
L_m_dist_rbyte:
    test r9, r9
    jz L_m_fb_dist_sym
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp L_m_dist_refill
L_m_dist_ready:
    mov eax, r10d
    and eax, 1023
    movzx ecx, word ptr [rbx + rax*2 + I_DIST_TAB]
    test ecx, ecx
    jz L_m_fb_dist_sym
    mov eax, ecx
    and eax, 511
    shr ecx, 9
    shr r10d, cl
    sub r11d, ecx
    cmp eax, 29
    ja L_m_err_format
    mov dword ptr [rsp + 12], eax
    lea rcx, asmgz_dist_base
    movzx edx, word ptr [rcx + rax*2]
    lea rcx, asmgz_dist_ebits
    movzx ecx, byte ptr [rcx + rax]
    mov dword ptr [rsp + 0], edx
    test ecx, ecx
    jz L_m_dist_no_extra
    mov edx, ecx
L_m_dextra_refill:
    cmp r11d, edx
    jae L_m_dextra_ready
    cmp r9, 2
    jb L_m_dextra_rbyte
    movzx eax, word ptr [r8]
    add r8, 2
    sub r9, 2
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 16
    jmp L_m_dextra_refill
L_m_dextra_rbyte:
    test r9, r9
    jz L_m_fb_dist_extra
    movzx eax, byte ptr [r8]
    inc r8
    dec r9
    mov ecx, r11d
    shl eax, cl
    or r10d, eax
    add r11d, 8
    jmp L_m_dextra_refill
L_m_dextra_ready:
    mov eax, 1
    mov ecx, edx
    shl eax, cl
    dec eax
    and eax, r10d
    shr r10d, cl
    sub r11d, edx
    add eax, dword ptr [rsp + 0]
    jmp L_m_dist_have
L_m_dist_no_extra:
    mov eax, dword ptr [rsp + 0]
L_m_dist_have:
    mov edx, eax
    test edx, edx
    jz L_m_err_format
    cmp edx, 32768
    ja L_m_err_format
    mov rax, rsi
    sub rax, r15
    mov ecx, r13d
    add rax, rcx
    cmp rdx, rax
    ja L_m_err_format
    mov dword ptr [rsp + 16], edx
    mov ecx, dword ptr [rsp + 8]
    cmp rcx, rdi
    ja L_m_fb_copy_match
    mov rdx, rsi
    sub rdx, r15
    mov eax, dword ptr [rsp + 16]
    cmp rax, rdx
    jbe L_m_copy_output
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
L_m_wloop:
    mov ecx, dword ptr [rsp + 24]
    test ecx, ecx
    jz L_m_wdone
    mov eax, dword ptr [rsp + 20]
    movzx edx, byte ptr [rbx + rax + I_WINDOW]
    mov byte ptr [rsi], dl
    inc rsi
    inc eax
    and eax, 32767
    mov dword ptr [rsp + 20], eax
    dec ecx
    mov dword ptr [rsp + 24], ecx
    jmp L_m_wloop
L_m_wdone:
    mov edx, dword ptr [rsp + 0]
    test edx, edx
    jz L_m_match_done
    mov eax, dword ptr [rsp + 16]
    mov rcx, rsi
    sub rcx, rax
    jmp L_m_copy_start
L_m_copy_output:
    mov edx, dword ptr [rsp + 8]
    mov eax, dword ptr [rsp + 16]
    mov rcx, rsi
    sub rcx, rax
L_m_copy_start:
    mov eax, dword ptr [rsp + 16]
    cmp eax, 8
    jb L_m_cp_small_dist
    cmp edx, 8
    jb L_m_cp_tail_fast
L_m_cp_qword:
    mov rax, qword ptr [rcx]
    mov qword ptr [rsi], rax
    add rcx, 8
    add rsi, 8
    sub edx, 8
    cmp edx, 8
    jae L_m_cp_qword
L_m_cp_tail_fast:
    test edx, edx
    jz L_m_match_done
    cmp edx, 4
    jb L_m_cp_f2
    mov eax, dword ptr [rcx]
    mov dword ptr [rsi], eax
    add rcx, 4
    add rsi, 4
    sub edx, 4
L_m_cp_f2:
    test edx, edx
    jz L_m_match_done
    cmp edx, 2
    jb L_m_cp_f1
    mov ax, word ptr [rcx]
    mov word ptr [rsi], ax
    add rcx, 2
    add rsi, 2
    sub edx, 2
L_m_cp_f1:
    test edx, edx
    jz L_m_match_done
    mov al, byte ptr [rcx]
    mov byte ptr [rsi], al
    inc rsi
    jmp L_m_match_done
L_m_cp_small_dist:
    cmp eax, 4
    jb L_m_cp_byte
    cmp edx, 4
    jb L_m_cp_byte
L_m_cp_dword:
    mov eax, dword ptr [rcx]
    mov dword ptr [rsi], eax
    add rcx, 4
    add rsi, 4
    sub edx, 4
    cmp edx, 4
    jae L_m_cp_dword
L_m_cp_byte:
    test edx, edx
    jz L_m_match_done
L_m_cp_byte_loop:
    mov al, byte ptr [rcx]
    mov byte ptr [rsi], al
    inc rcx
    inc rsi
    dec edx
    jnz L_m_cp_byte_loop
L_m_match_done:
    mov eax, dword ptr [rsp + 8]
    sub rdi, rax
    add r14d, eax
    jmp L_fast_loop
L_m_fb_len_extra:
    mov eax, dword ptr [rsp + 4]
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_dispatch
L_m_fb_dist_sym:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_SYM
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_dispatch
L_m_fb_dist_extra:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov eax, dword ptr [rsp + 12]
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_EXTRA
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_dispatch
L_m_fb_copy_match:
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov eax, dword ptr [rsp + 16]
    mov dword ptr [rbx + I_MATCH_DIST], eax
    mov dword ptr [rbx + I_PHASE], PH_COPY_MATCH
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_dispatch
L_m_err_format:
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_err_format
L_fast_sym_slow:
    mov dword ptr [rbx + I_CUR_SYM], eax
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    mov eax, dword ptr [rbx + I_CUR_SYM]
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_nonlit
L_fast_sync:
    mov dword ptr [rbx + I_BITBUF], r10d
    mov dword ptr [rbx + I_BITCNT], r11d
    mov qword ptr [rbx + I_INPTR], r8
    mov qword ptr [rbx + I_INLEFT], r9
    mov qword ptr [rbx + I_OUTPTR], rsi
    mov qword ptr [rbx + I_OUTLEFT], rdi
    mov dword ptr [rbx + I_TOTAL_OUT], r14d
    mov rax, rsi
    sub rax, r15
    jz L_fs_win_done
    cmp rax, 32768
    jb L_fs_win_partial
    lea r10, [rsi - 32768]
    lea rdi, [rbx + I_WINDOW]
    mov rsi, r10
    mov ecx, 4096
    rep movsq
    xor r12d, r12d
    mov r13d, 32768
    jmp L_fs_win_done
L_fs_win_partial:
    mov r10, r15
    mov r9d, r12d
    lea r8, [rbx + I_WINDOW]
    mov rdx, rax
L_fs_win_loop:
    test rdx, rdx
    jz L_fs_win_partial_done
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
    jmp L_fs_win_loop
L_fs_win_partial_done:
    mov r12d, r9d
    mov rax, qword ptr [rbx + I_OUTPTR]
    sub rax, r15
    mov ecx, r13d
    add rax, rcx
    cmp rax, 32768
    jbe L_fs_fill_ok
    mov eax, 32768
L_fs_fill_ok:
    mov r13d, eax
L_fs_win_done:
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne L_fs_crc_done
    mov rdx, qword ptr [rbx + I_OUTPTR]
    sub rdx, r15
    jz L_fs_crc_done
    mov rsi, r15
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 100h
    jz L_fs_crc_tab
    sub rsp, 40
    call asmgz_crc_pclmul
    add rsp, 40
    jmp L_fs_crc_store
L_fs_crc_tab:
    sub rsp, 40
    call asmgz_crc_raw
    add rsp, 40
L_fs_crc_store:
    mov dword ptr [rbx + I_CRC], eax
L_fs_crc_done:
    mov dword ptr [rbx + I_WPOS], r12d
    mov dword ptr [rbx + I_WINDOW_FILLED], r13d
    ret
L_fast_need_in:
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    jmp L_inf_need_in
L_fast_need_out:
    mov dword ptr [rbx + I_CUR_SYM], eax
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    mov dword ptr [rbx + I_PHASE], PH_EMIT_LIT
    jmp L_inf_need_out
L_fast_slow:
    sub rsp, 32
    call L_fast_sync
    add rsp, 32
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
L_decode_slow_entry:
    mov rdi, rbx
    lea rsi, [rbx + I_LIT_COUNT]
    lea rdx, [rbx + I_LIT_SYM]
    lea rcx, [rbx + I_LIT_TAB]
    sub rsp, 32
    call asmgz_huff_lookup
    add rsp, 32
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 256
    jae L_decode_nonlit
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je L_decode_lit_full
    jmp L_literal_ready
L_decode_lit_full:
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_EMIT_LIT
    jmp L_inf_need_out
L_decode_nonlit:
    mov dword ptr [rbx + I_CUR_SYM], eax
    cmp eax, 256
    je L_phi_block_end
    cmp eax, 285
    ja L_inf_err_format
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    jmp L_inf_dispatch
L_phi_emit_lit:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    cmp qword ptr [rbx + I_OUTLEFT], 0
    je L_inf_need_out
L_literal_ready:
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
    jne L_lit_crc_skip
    movzx edx, al
    mov ecx, dword ptr [rbx + I_CRC]
    xor dl, cl
    shr ecx, 8
    xor ecx, dword ptr [rbp + rdx*4]
    mov dword ptr [rbx + I_CRC], ecx
L_lit_crc_skip:
    jmp L_decode_loop
L_phi_len_extra:
    mov dword ptr [rbx + I_PHASE], PH_LEN_EXTRA
    mov eax, dword ptr [rbx + I_CUR_SYM]
    sub eax, 257
    lea rsi, asmgz_len_base
    movzx edx, word ptr [rsi + rax*2]
    lea rsi, asmgz_len_ebits
    movzx ecx, byte ptr [rsi + rax]
    mov dword ptr [rbx + I_AUX], edx
    test ecx, ecx
    jz L_len_no_extra
    mov rdi, rbx
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    add eax, dword ptr [rbx + I_AUX]
    jmp L_len_have
L_len_no_extra:
    mov eax, dword ptr [rbx + I_AUX]
L_len_have:
    mov dword ptr [rbx + I_MATCH_LEN], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_SYM
L_phi_dist_sym:
    mov rdi, rbx
    lea rsi, [rbx + I_DIST_COUNT]
    lea rdx, [rbx + I_DIST_SYM]
    lea rcx, [rbx + I_DIST_TAB]
    sub rsp, 32
    call asmgz_huff_lookup
    add rsp, 32
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 29
    ja L_inf_err_format
    mov dword ptr [rbx + I_CUR_SYM], eax
    mov dword ptr [rbx + I_PHASE], PH_DIST_EXTRA
L_phi_dist_extra:
    mov eax, dword ptr [rbx + I_CUR_SYM]
    lea rsi, asmgz_dist_base
    movzx edx, word ptr [rsi + rax*2]
    lea rsi, asmgz_dist_ebits
    movzx ecx, byte ptr [rsi + rax]
    mov dword ptr [rbx + I_AUX], edx
    test ecx, ecx
    jz L_dist_no_extra
    mov rdi, rbx
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    add eax, dword ptr [rbx + I_AUX]
    jmp L_dist_have
L_dist_no_extra:
    mov eax, dword ptr [rbx + I_AUX]
L_dist_have:
    test eax, eax
    jz L_inf_err_format
    cmp eax, 32768
    ja L_inf_err_format
    cmp eax, dword ptr [rbx + I_WINDOW_FILLED]
    ja L_inf_err_format
    mov dword ptr [rbx + I_MATCH_DIST], eax
    mov dword ptr [rbx + I_PHASE], PH_COPY_MATCH
L_phi_copy_match:
L_copy_chunk:
    mov r8d, dword ptr [rbx + I_MATCH_LEN]
    test r8d, r8d
    jz L_copy_done
    mov r9, qword ptr [rbx + I_OUTLEFT]
    test r9, r9
    jz L_inf_need_out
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
    sub rsp, 32
    call asmgz_ring_read
    add rsp, 32
    mov r9, qword ptr [rsp + 8]
    mov r10, qword ptr [rsp + 24]
    mov r11, qword ptr [rsp]
    sub r11, r10
    test r11, r11
    jz L_copy_win
    cmp r10, 8
    jb L_copy_double
    lea rsi, [r9]
    lea rdi, [r9 + r10]
L_copy_qword:
    cmp r11, 8
    jb L_copy_tail
    mov rax, qword ptr [rsi]
    mov qword ptr [rdi], rax
    add rsi, 8
    add rdi, 8
    sub r11, 8
    jmp L_copy_qword
L_copy_tail:
    test r11, r11
    jz L_copy_win
L_copy_tail_byte:
    mov al, byte ptr [rsi]
    mov byte ptr [rdi], al
    inc rsi
    inc rdi
    dec r11
    jnz L_copy_tail_byte
    jmp L_copy_win
L_copy_double:
    test r11, r11
    jz L_copy_win
    mov rax, r10
    cmp rax, r11
    cmova rax, r11
    lea rsi, [r9]
    lea rdi, [r9 + r10]
    mov rcx, rax
    add r10, rax
    sub r11, rax
    rep movsb
    jmp L_copy_double
L_copy_win:
    lea rdi, [rbx + I_WINDOW]
    mov esi, dword ptr [rbx + I_WPOS]
    mov rdx, qword ptr [rsp + 8]
    mov rcx, qword ptr [rsp]
    sub rsp, 32
    call asmgz_ring_write
    add rsp, 32
    mov dword ptr [rbx + I_WPOS], eax
    cmp dword ptr [rbx + I_FORMAT], FMT_GZIP
    jne L_copy_crc_skip
    mov rsi, qword ptr [rsp + 8]
    mov rdx, qword ptr [rsp]
    mov eax, dword ptr [rbx + I_CRC]
    test dword ptr [rbx + I_FLAGS], 100h
    jz L_copy_crc_tab
    sub rsp, 32
    call asmgz_crc_pclmul
    add rsp, 32
    jmp L_copy_crc_done
L_copy_crc_tab:
    sub rsp, 32
    call asmgz_crc_raw
    add rsp, 32
L_copy_crc_done:
    mov dword ptr [rbx + I_CRC], eax
L_copy_crc_skip:
    mov r8, qword ptr [rsp]
    add qword ptr [rbx + I_OUTPTR], r8
    sub qword ptr [rbx + I_OUTLEFT], r8
    sub dword ptr [rbx + I_MATCH_LEN], r8d
    add dword ptr [rbx + I_TOTAL_OUT], r8d
    mov eax, dword ptr [rbx + I_WINDOW_FILLED]
    add rax, r8
    cmp rax, 32768
    jbe L_copy_fill_ok
    mov eax, 32768
L_copy_fill_ok:
    mov dword ptr [rbx + I_WINDOW_FILLED], eax
    jmp L_copy_chunk
L_copy_done:
    mov dword ptr [rbx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_block_end:
    cmp dword ptr [rbx + I_BFINAL], 0
    jne L_phi_tr_align
    mov dword ptr [rbx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_phi_tr_align:
    mov ecx, dword ptr [rbx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [rbx + I_BITBUF]
    shr eax, cl
    mov dword ptr [rbx + I_BITBUF], eax
    sub dword ptr [rbx + I_BITCNT], ecx
    cmp dword ptr [rbx + I_FORMAT], FMT_RAW
    jne L_tr_not_raw
    mov ecx, dword ptr [rbx + I_BITCNT]
    shr ecx, 3
    jz L_tr_rewind_done
    mov rax, qword ptr [rsp + 40]
    mov rax, qword ptr [rax]
    mov rdx, qword ptr [rbx + I_INLEFT]
    sub rax, rdx
    cmp rcx, rax
    cmovb rax, rcx
    test rax, rax
    jz L_tr_rewind_done
    mov rdx, qword ptr [rbx + I_INPTR]
    sub rdx, rax
    mov qword ptr [rbx + I_INPTR], rdx
    add qword ptr [rbx + I_INLEFT], rax
L_tr_rewind_done:
    xor eax, eax
    mov dword ptr [rbx + I_BITBUF], eax
    mov dword ptr [rbx + I_BITCNT], eax
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_tr_not_raw:
    mov dword ptr [rbx + I_HDR_LEFT], 0
    mov dword ptr [rbx + I_PHASE], PH_TR_TRAILER
L_phi_tr_trailer:
    mov rdi, rbx
    mov ecx, 16
    sub rsp, 32
    call asmgz_bits_get
    add rsp, 32
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [rbx + I_HDR_LEFT]
    cmp dword ptr [rbx + I_FORMAT], FMT_ZLIB
    je L_tr_zlib
    cmp ecx, 0
    je L_tr_gzip_w0
    cmp ecx, 1
    je L_tr_gzip_w1
    cmp ecx, 2
    je L_tr_gzip_w2
    shl eax, 16
    or eax, dword ptr [rbx + I_AUX]
    mov ecx, dword ptr [rbx + I_CRC]
    not ecx
    cmp ecx, dword ptr [rbx + I_AUX2]
    jne L_inf_err_crc
    cmp eax, dword ptr [rbx + I_TOTAL_OUT]
    jne L_inf_err_isize
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_tr_gzip_w0:
    mov dword ptr [rbx + I_AUX], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_gzip_w1:
    shl eax, 16
    or eax, dword ptr [rbx + I_AUX]
    mov dword ptr [rbx + I_AUX2], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_gzip_w2:
    mov dword ptr [rbx + I_AUX], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_zlib:
    test ecx, ecx
    jnz L_tr_zlib_w1
    rol ax, 8
    shl eax, 16
    mov dword ptr [rbx + I_AUX2], eax
    inc dword ptr [rbx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_zlib_w1:
    rol ax, 8
    or eax, dword ptr [rbx + I_AUX2]
    mov dword ptr [rbx + I_AUX], eax
    sub rsp, 32
    call L_inf_adler_sync
    add rsp, 32
    mov eax, dword ptr [rbx + I_AUX]
    cmp eax, dword ptr [rbx + I_CRC]
    jne L_inf_err_crc
    mov dword ptr [rbx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_phi_done:
    jmp L_inf_ret_done
L_phi_error:
    mov eax, dword ptr [rbx + I_AUX]
    jmp L_inf_ret
L_inf_need_in:
    mov eax, 2
    jmp L_inf_ret
L_inf_need_out:
    mov eax, 3
    jmp L_inf_ret
L_inf_err_arg:
    mov eax, -1
    jmp L_inf_out_sync
L_inf_err_state:
    mov eax, -7
    jmp L_inf_err_set
L_inf_err_format:
    mov eax, -2
    jmp L_inf_err_set
L_inf_err_header:
    mov eax, -3
    jmp L_inf_err_set
L_inf_err_crc:
    mov eax, -4
    jmp L_inf_err_set
L_inf_err_isize:
    mov eax, -5
    jmp L_inf_err_set
L_inf_err_unsupported:
    mov eax, -6
L_inf_err_set:
    mov dword ptr [rbx + I_AUX], eax
    mov dword ptr [rbx + I_PHASE], PH_ERROR
    jmp L_inf_ret
L_inf_ret_done:
    mov eax, 1
L_inf_ret:
    mov dword ptr [rsp + 24], eax
    cmp dword ptr [rbx + I_FORMAT], FMT_ZLIB
    jne L_ret_chk_done
    sub rsp, 32
    call L_inf_adler_sync
    add rsp, 32
L_ret_chk_done:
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
    jmp L_inf_out_sync
L_inf_out_sync:
    add rsp, 72
    pop rsi
    pop rdi
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
; -----| update zlib Adler-32 for bytes produced since the saved start
; Called only from asmgz_inflate with rbx = state and the saved start at frame offset 64
; (helper entry [rsp + 104] after callers reserve 32 bytes of shadow space).
L_inf_adler_sync:
    mov rsi, qword ptr [rsp + 104]
    mov rdx, qword ptr [rbx + I_OUTPTR]
    sub rdx, rsi
    jz L_inf_adler_done
    mov eax, dword ptr [rbx + I_CRC]
    sub rsp, 40
    call asmgz_adler32_update
    add rsp, 40
    mov dword ptr [rbx + I_CRC], eax
    mov rax, qword ptr [rbx + I_OUTPTR]
    mov qword ptr [rsp + 104], rax
L_inf_adler_done:
    ret

        END
