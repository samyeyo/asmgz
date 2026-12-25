; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        .686
        .XMM
        .model flat
        OPTION CASEMAP:NONE

        EXTERN _asmgz_cl_order:BYTE
        EXTERN _asmgz_cpu_pclmul:PROC
        EXTERN _asmgz_crc_byte:PROC
        EXTERN _asmgz_crc_pclmul:PROC
        EXTERN _asmgz_crc_raw:PROC
        EXTERN _asmgz_adler32_update:PROC
        EXTERN _asmgz_dist_base:BYTE
        EXTERN _asmgz_dist_ebits:BYTE
        EXTERN _asmgz_len_base:BYTE
        EXTERN _asmgz_len_ebits:BYTE
        EXTERN _asmgz_rev4:BYTE

LOAD_ADDR MACRO dst, src
        mov dst, offset src
ENDM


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
I_INLEFT EQU 84
I_OUTPTR EQU 88
I_OUTLEFT EQU 92
I_LIT_COUNT EQU 96
I_DIST_COUNT EQU 128
I_LIT_SYM EQU 160
I_DIST_SYM EQU 736
I_LENS EQU 800
I_LIT_TAB EQU 1120
I_DIST_TAB EQU 3168
I_CL_TAB EQU 5216
I_FORMAT EQU 7264
I_WINDOW EQU 7268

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
_asmgz_bits_need:
    push ebx
    push esi
    mov edx, dword ptr [esp + 12]
    mov ebx, dword ptr [esp + 16]
L_bn_loop:
    mov ecx, dword ptr [edx + I_BITCNT]
    cmp ecx, ebx
    jae L_bn_ok
    cmp dword ptr [edx + I_INLEFT], 0
    je L_bn_need
    mov esi, dword ptr [edx + I_INPTR]
    movzx eax, byte ptr [esi]
    inc esi
    mov dword ptr [edx + I_INPTR], esi
    dec dword ptr [edx + I_INLEFT]
    shl eax, cl
    or dword ptr [edx + I_BITBUF], eax
    add ecx, 8
    mov dword ptr [edx + I_BITCNT], ecx
    jmp L_bn_loop
L_bn_ok:
    xor eax, eax
    jmp L_bn_out
L_bn_need:
    mov eax, 1
L_bn_out:
    pop esi
    pop ebx
    ret

; -----| read n bits from the decode bit buffer
_asmgz_bits_get:
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    mov eax, dword ptr [esp + 16]
    push eax
    push esi
    call _asmgz_bits_need
    add esp, 8
    test eax, eax
    jnz L_bg_need
    mov ecx, dword ptr [esp + 16]
    mov eax, dword ptr [esi + I_BITBUF]
    mov edx, eax
    mov edi, 1
    shl edi, cl
    dec edi
    and eax, edi
    shr edx, cl
    mov dword ptr [esi + I_BITBUF], edx
    sub dword ptr [esi + I_BITCNT], ecx
    jmp L_bg_out
L_bg_need:
    mov eax, -1
L_bg_out:
    pop edi
    pop esi
    ret

; -----| build a canonical Huffman tree
_asmgz_huff_build:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 40
    mov ebx, dword ptr [esp + 60]
    mov esi, dword ptr [esp + 64]
    mov ebp, dword ptr [esp + 68]
    mov eax, dword ptr [esp + 72]
    mov dword ptr [esp + 32], eax
    mov edi, ebx
    xor eax, eax
    mov ecx, 8
    rep stosd
    xor edi, edi
L_hb_count:
    cmp edi, dword ptr [esp + 32]
    jae L_hb_count_done
    movzx eax, byte ptr [ebp + edi]
    cmp eax, 15
    ja L_hb_bad
    test eax, eax
    jz L_hb_count_next
    inc word ptr [ebx + eax*2]
L_hb_count_next:
    inc edi
    jmp L_hb_count
L_hb_count_done:
    mov word ptr [esp], 0
    mov ecx, 1
L_hb_off:
    cmp ecx, 16
    jae L_hb_off_done
    movzx eax, word ptr [esp + ecx*2 - 2]
    movzx edx, word ptr [ebx + ecx*2 - 2]
    add eax, edx
    mov word ptr [esp + ecx*2], ax
    inc ecx
    jmp L_hb_off
L_hb_off_done:
    xor edi, edi
L_hb_fill:
    cmp edi, dword ptr [esp + 32]
    jae L_hb_fill_done
    movzx eax, byte ptr [ebp + edi]
    test eax, eax
    jz L_hb_fill_next
    movzx ecx, word ptr [esp + eax*2]
    mov word ptr [esi + ecx*2], di
    inc ecx
    mov word ptr [esp + eax*2], cx
L_hb_fill_next:
    inc edi
    jmp L_hb_fill
L_hb_fill_done:
    mov eax, 1
    mov ecx, 1
L_hb_kraft:
    movzx edx, word ptr [ebx + ecx*2]
    shl eax, 1
    sub eax, edx
    js L_hb_bad
    inc ecx
    cmp ecx, 16
    jb L_hb_kraft
    jmp L_hb_done
L_hb_bad:
    mov eax, -1
L_hb_done:
    add esp, 40
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; -----| check whether an incomplete Huffman tree is valid
_asmgz_tree_incomplete_ok:
    push esi
    mov edx, dword ptr [esp + 8]
    xor esi, esi
    mov ecx, 2
L_tio_scan:
    or si, word ptr [edx + ecx*2]
    inc ecx
    cmp ecx, 16
    jb L_tio_scan
    test esi, esi
    jnz L_tio_bad
    movzx eax, word ptr [edx + 2]
    cmp eax, 1
    je L_tio_ok
    cmp dword ptr [esp + 12], 0
    jz L_tio_bad
    test eax, eax
    jnz L_tio_bad
L_tio_ok:
    mov eax, 1
    jmp L_tio_out
L_tio_bad:
    xor eax, eax
L_tio_out:
    pop esi
    ret
; -----| decode a long Huffman code bit by bit
_asmgz_huff_slow:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 32
    mov ebp, dword ptr [esp + 52]
    mov esi, dword ptr [esp + 56]
    mov edi, dword ptr [esp + 60]
    mov eax, dword ptr [ebp + I_BITBUF]
    mov dword ptr [esp], eax
    mov eax, dword ptr [ebp + I_BITCNT]
    mov dword ptr [esp + 4], eax
    mov dword ptr [esp + 8], 0
    mov dword ptr [esp + 12], 0
    mov dword ptr [esp + 16], 0
    mov dword ptr [esp + 20], 1
L_hd_loop:
    cmp dword ptr [esp + 4], 0
    je L_hd_need
    mov eax, dword ptr [esp]
    mov ebx, eax
    and ebx, 1
    shr eax, 1
    mov dword ptr [esp], eax
    dec dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    shl edx, 1
    or edx, ebx
    mov dword ptr [esp + 8], edx
    mov ecx, dword ptr [esp + 20]
    movzx eax, word ptr [esi + ecx*2]
    mov dword ptr [esp + 24], eax
    mov ebx, edx
    sub ebx, eax
    cmp ebx, dword ptr [esp + 12]
    jl L_hd_found
    mov edx, dword ptr [esp + 16]
    add edx, eax
    mov dword ptr [esp + 16], edx
    mov edx, dword ptr [esp + 12]
    add edx, eax
    shl edx, 1
    mov dword ptr [esp + 12], edx
    inc dword ptr [esp + 20]
    cmp dword ptr [esp + 20], 15
    jle L_hd_loop
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITCNT], eax
    mov eax, -2
    jmp L_hd_out
L_hd_need:
    mov eax, -1
    jmp L_hd_out
L_hd_found:
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITCNT], eax
    mov edx, dword ptr [esp + 8]
    sub edx, dword ptr [esp + 12]
    add edx, dword ptr [esp + 16]
    movzx eax, word ptr [edi + edx*2]
L_hd_out:
    add esp, 32
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; -----| decode one Huffman symbol
_asmgz_huff_lookup:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 8
    mov ebp, dword ptr [esp + 28]
    mov ebx, dword ptr [esp + 32]
    mov edi, dword ptr [esp + 36]
    mov esi, dword ptr [esp + 40]
    mov eax, dword ptr [ebp + I_BITCNT]
    mov dword ptr [esp], eax
    mov eax, dword ptr [ebp + I_BITBUF]
    mov dword ptr [esp + 4], eax
L_hl_fill:
    mov eax, dword ptr [esp]
    cmp eax, 15
    jae L_hl_ready
    cmp dword ptr [ebp + I_INLEFT], 0
    je L_hl_tail
    mov edx, dword ptr [ebp + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebp + I_INPTR], edx
    dec dword ptr [ebp + I_INLEFT]
    mov ecx, dword ptr [esp]
    shl eax, cl
    or dword ptr [esp + 4], eax
    add dword ptr [esp], 8
    jmp L_hl_fill
L_hl_tail:
    cmp dword ptr [esp], 10
    jb L_hl_slow
L_hl_ready:
    mov eax, dword ptr [esp + 4]
    mov edx, eax
    and edx, 1023
    movzx edx, word ptr [esi + edx*2]
    test edx, edx
    jz L_hl_slow
    mov ecx, edx
    shr ecx, 9
    and edx, 511
    shr eax, cl
    mov dword ptr [esp + 4], eax
    mov eax, dword ptr [esp]
    sub eax, ecx
    mov dword ptr [esp], eax
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITCNT], eax
    mov eax, edx
    jmp L_hl_out
L_hl_slow:
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITCNT], eax
    push edi
    push ebx
    push ebp
    call _asmgz_huff_slow
    add esp, 12
    jmp L_hl_out
L_hl_out:
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; -----| copy bytes from the history ring buffer
_asmgz_ring_read:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 8
    mov ebp, dword ptr [esp + 28]
    mov ebx, dword ptr [esp + 32]
    mov edx, dword ptr [esp + 36]
    mov eax, dword ptr [esp + 40]
    mov dword ptr [esp + 4], eax
L_rr_loop:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz L_rr_done
    mov eax, 32768
    sub eax, edx
    cmp ecx, eax
    cmovb eax, ecx
    mov dword ptr [esp], eax
    mov esi, ebx
    add esi, edx
    mov edi, ebp
    mov ecx, eax
    rep movsb
    mov ebp, edi
    mov eax, dword ptr [esp]
    sub dword ptr [esp + 4], eax
    add edx, eax
    and edx, 32767
    jmp L_rr_loop
L_rr_done:
    mov eax, edx
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; -----| copy bytes into the history ring buffer
_asmgz_ring_write:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 8
    mov ebp, dword ptr [esp + 28]
    mov edx, dword ptr [esp + 32]
    mov ebx, dword ptr [esp + 36]
    mov eax, dword ptr [esp + 40]
    mov dword ptr [esp + 4], eax
L_rw_loop:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz L_rw_done
    mov eax, 32768
    sub eax, edx
    cmp ecx, eax
    cmovb eax, ecx
    mov dword ptr [esp], eax
    mov edi, ebp
    add edi, edx
    mov esi, ebx
    mov ecx, eax
    rep movsb
    mov ebx, esi
    mov eax, dword ptr [esp]
    sub dword ptr [esp + 4], eax
    add edx, eax
    and edx, 32767
    jmp L_rw_loop
L_rw_done:
    mov eax, edx
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

; -----| build an 8-bit Huffman lookup table
_asmgz_tab_build:
    push ebx
    push esi
    push edi
    push ebp
    sub esp, 40
    mov eax, dword ptr [esp + 60]
    mov dword ptr [esp + 0], eax
    mov eax, dword ptr [esp + 64]
    mov dword ptr [esp + 4], eax
    mov eax, dword ptr [esp + 68]
    mov dword ptr [esp + 8], eax
    LOAD_ADDR eax, _asmgz_rev4
    mov dword ptr [esp + 12], eax
    mov dword ptr [esp + 16], 0
    mov dword ptr [esp + 20], 0
    mov dword ptr [esp + 24], 1
    mov edi, dword ptr [esp + 0]
    xor eax, eax
    mov ecx, 512
    rep stosd
L_tb_len:
    mov ecx, dword ptr [esp + 24]
    mov edx, dword ptr [esp + 4]
    movzx eax, word ptr [edx + ecx*2 - 2]
    add dword ptr [esp + 16], eax
    shl dword ptr [esp + 16], 1
    movzx eax, word ptr [edx + ecx*2]
    mov dword ptr [esp + 28], eax
    test eax, eax
    jz L_tb_next_len
    mov dword ptr [esp + 32], 0
L_tb_sym:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae L_tb_next_len
    mov ecx, dword ptr [esp + 20]
    mov edx, dword ptr [esp + 8]
    movzx ebx, word ptr [edx + ecx*2]
    mov eax, dword ptr [esp + 24]
    mov ecx, eax
    shl ecx, 9
    or ebx, ecx
    mov eax, dword ptr [esp + 16]
    add eax, dword ptr [esp + 32]
    mov edx, eax
    shr edx, 8
    mov esi, edx
    and esi, 1
    shr edx, 1
    shl esi, 1
    or edx, esi
    mov esi, eax
    and esi, 0Fh
    shr eax, 4
    and eax, 0Fh
    mov ecx, dword ptr [esp + 12]
    movzx eax, byte ptr [ecx + eax]
    movzx esi, byte ptr [ecx + esi]
    shl esi, 4
    or eax, esi
    shl eax, 2
    or eax, edx
    mov ecx, 10
    sub ecx, dword ptr [esp + 24]
    shr eax, cl
    mov edx, 1
    mov ecx, dword ptr [esp + 24]
    shl edx, cl
L_tb_fill:
    cmp eax, 1024
    jae L_tb_next_sym
    mov ecx, dword ptr [esp + 0]
    mov word ptr [ecx + eax*2], bx
    add eax, edx
    jmp L_tb_fill
L_tb_next_sym:
    inc dword ptr [esp + 32]
    inc dword ptr [esp + 20]
    jmp L_tb_sym
L_tb_next_len:
    inc dword ptr [esp + 24]
    cmp dword ptr [esp + 24], 10
    jbe L_tb_len
    add esp, 40
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
; -----| build the fixed literal and length table
_asmgz_fixed_lit_build:
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    lea edi, [esi + I_LIT_COUNT]
    xor eax, eax
    mov ecx, 8
    rep stosd
    mov word ptr [esi + I_LIT_COUNT + 14], 24
    mov word ptr [esi + I_LIT_COUNT + 16], 152
    mov word ptr [esi + I_LIT_COUNT + 18], 112
    lea edx, [esi + I_LIT_SYM]
    xor ecx, ecx
L_fl_a:
    mov eax, ecx
    add eax, 256
    mov word ptr [edx + ecx*2], ax
    inc ecx
    cmp ecx, 24
    jb L_fl_a
    xor ecx, ecx
L_fl_b:
    mov word ptr [edx + ecx*2 + 48], cx
    inc ecx
    cmp ecx, 144
    jb L_fl_b
    xor ecx, ecx
L_fl_c:
    mov eax, ecx
    add eax, 280
    mov word ptr [edx + ecx*2 + 336], ax
    inc ecx
    cmp ecx, 8
    jb L_fl_c
    xor ecx, ecx
L_fl_d:
    mov eax, ecx
    add eax, 144
    mov word ptr [edx + ecx*2 + 352], ax
    inc ecx
    cmp ecx, 112
    jb L_fl_d
    pop edi
    pop esi
    ret

; -----| build the fixed distance table
_asmgz_fixed_dist_build:
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    lea edi, [esi + I_DIST_COUNT]
    xor eax, eax
    mov ecx, 8
    rep stosd
    mov word ptr [esi + I_DIST_COUNT + 10], 32
    lea edx, [esi + I_DIST_SYM]
    xor ecx, ecx
L_fd_loop:
    mov word ptr [edx + ecx*2], cx
    inc ecx
    cmp ecx, 32
    jb L_fd_loop
    pop edi
    pop esi
    ret

PUBLIC _asmgz_inflate_init
; -----| initialise a decompressor state
_asmgz_inflate_init:
    push 0
    push dword ptr [esp + 8]
    call _asmgz_inflate_init_format
    add esp, 8
    ret

PUBLIC _asmgz_inflate_init_format
; -----| initialise a decompressor state with a format
_asmgz_inflate_init_format:
    mov eax, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    test eax, eax
    jz L_iif_arg
    cmp edx, 2
    ja L_iif_arg
    push edx
    push eax
    call L_inf_reset_impl
    pop eax
    pop edx
    mov dword ptr [eax + I_FORMAT], edx
    xor eax, eax
    ret
L_iif_arg:
    mov eax, -1
    ret
PUBLIC _asmgz_inflate_reset
; -----| reset a decompressor state
_asmgz_inflate_reset:
L_inf_reset_impl:
    push edi
    mov edx, dword ptr [esp + 8]
    test edx, edx
    jz L_ir_arg
    mov dword ptr [edx + I_FORMAT], 0
    lea edi, [edx + I_CRC]
    xor eax, eax
    mov ecx, 24
    rep stosd
    mov dword ptr [edx + I_CRC], -1
    xor eax, eax
    jmp L_ir_out
L_ir_arg:
    mov eax, -1
L_ir_out:
    pop edi
    ret
PUBLIC _asmgz_inflate
; -----| decompress one gzip, zlib, or raw DEFLATE stream
_asmgz_inflate:
    push ebp
    push ebx
    push esi
    push edi
    sub esp, 72
    mov ebx, dword ptr [esp + 92]
    mov eax, dword ptr [esp + 96]
    mov dword ptr [esp + 32], eax
    mov eax, dword ptr [esp + 100]
    mov dword ptr [esp + 36], eax
    mov eax, dword ptr [esp + 104]
    mov dword ptr [esp + 40], eax
    mov eax, dword ptr [esp + 108]
    mov dword ptr [esp + 44], eax
    test ebx, ebx
    jz L_inf_err_arg
    mov eax, dword ptr [esp + 32]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_INPTR], eax
    mov eax, dword ptr [esp + 36]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_INLEFT], eax
    mov eax, dword ptr [esp + 40]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_OUTPTR], eax
    mov eax, dword ptr [esp + 44]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_OUTLEFT], eax
    mov eax, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 28], eax
L_inf_dispatch:
    mov eax, dword ptr [ebx + I_PHASE]
    cmp eax, PH_ERROR
    ja L_inf_err_state
    LOAD_ADDR edx, _asmgz_inflate_jt
    mov eax, dword ptr [edx + eax*4]
    add eax, edx
    jmp eax
L_phi_id1:
    mov eax, dword ptr [ebx + I_FORMAT]
    cmp eax, FMT_ZLIB
    je L_phi_zstart
    cmp eax, FMT_RAW
    je L_phi_raw_start
    mov dword ptr [ebx + I_CRC], -1
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 1fh
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_ID2
L_phi_id2:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 8bh
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_CM
L_phi_cm:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 8
    jne L_inf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_FLG
L_phi_flg:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 64], eax
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov ecx, dword ptr [esp + 64]
    test ecx, 0E0h
    jnz L_inf_err_header
    mov dword ptr [ebx + I_FLAGS], ecx
    mov dword ptr [ebx + I_HDR_LEFT], 6
    mov dword ptr [ebx + I_PHASE], PH_SKIP
L_phi_skip:
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
L_skip_loop:
    test ecx, ecx
    jz L_skip_done
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_skip_need
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    dec ecx
    mov dword ptr [ebx + I_HDR_LEFT], ecx
    mov dword ptr [esp + 64], eax
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
    jmp L_skip_loop
L_skip_need:
    mov dword ptr [ebx + I_HDR_LEFT], ecx
    jmp L_inf_need_in
L_skip_done:
    test dword ptr [ebx + I_FLAGS], 04h
    jz L_skip_no_fextra
    mov dword ptr [ebx + I_HDR_LEFT], 2
    mov dword ptr [ebx + I_PHASE], PH_FEXTRA
    jmp L_phi_fextra
L_skip_no_fextra:
    test dword ptr [ebx + I_FLAGS], 08h
    jnz L_phi_fname
    test dword ptr [ebx + I_FLAGS], 10h
    jnz L_phi_comment
    test dword ptr [ebx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_fextra:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 64], eax
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    cmp dword ptr [ebx + I_HDR_LEFT], 2
    jne L_fe_hi
    mov eax, dword ptr [esp + 64]
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_HDR_LEFT], 1
    jmp L_phi_fextra
L_fe_hi:
    mov eax, dword ptr [esp + 64]
    shl eax, 8
    or eax, dword ptr [ebx + I_AUX]
    mov dword ptr [ebx + I_HDR_LEFT], eax
    and dword ptr [ebx + I_FLAGS], 0FFFFFFFBh
    mov dword ptr [ebx + I_PHASE], PH_SKIP
    jmp L_phi_skip
L_phi_fname:
    mov dword ptr [ebx + I_PHASE], PH_FNAME
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 64], eax
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [esp + 64]
    test al, al
    jnz L_phi_fname
    test dword ptr [ebx + I_FLAGS], 10h
    jnz L_phi_comment
    test dword ptr [ebx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_comment:
    mov dword ptr [ebx + I_PHASE], PH_COMMENT
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 64], eax
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [esp + 64]
    test al, al
    jnz L_phi_comment
    test dword ptr [ebx + I_FLAGS], 02h
    jnz L_phi_fhcrc_lo
    jmp L_header_done
L_phi_fhcrc_lo:
    mov dword ptr [ebx + I_PHASE], PH_FHCRC_LO
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_PHASE], PH_FHCRC_HI
L_phi_fhcrc_hi:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    shl eax, 8
    or eax, dword ptr [ebx + I_AUX]
    mov ecx, dword ptr [ebx + I_CRC]
    not ecx
    and ecx, 0ffffh
    cmp eax, ecx
    jne L_inf_err_header
    jmp L_header_done
L_phi_raw_start:
    jmp L_inf_begin
L_phi_zstart:
    mov dword ptr [ebx + I_HDR_LEFT], 2
    mov dword ptr [ebx + I_PHASE], PH_ZHEADER
L_phi_zheader:
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    dec dword ptr [ebx + I_HDR_LEFT]
    jnz L_zh_first
    mov ecx, dword ptr [ebx + I_AUX]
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
    mov dword ptr [ebx + I_CRC], 1
    jmp L_inf_begin
L_zh_first:
    mov dword ptr [ebx + I_AUX], eax
    jmp L_phi_zheader
L_inf_begin:
    xor eax, eax
    mov dword ptr [ebx + I_TOTAL_OUT], eax
    mov dword ptr [ebx + I_WPOS], eax
    mov dword ptr [ebx + I_BITBUF], eax
    mov dword ptr [ebx + I_BITCNT], eax
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_header_done:
    call _asmgz_cpu_pclmul
    shl eax, 8
    or dword ptr [ebx + I_FLAGS], eax
    mov dword ptr [ebx + I_CRC], -1
    jmp L_inf_begin
L_phi_block:
    push 3
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov ecx, eax
    and ecx, 1
    mov dword ptr [ebx + I_BFINAL], ecx
    shr eax, 1
    cmp eax, 0
    je L_phi_st_align
    cmp eax, 1
    je L_phi_fixed_build
    cmp eax, 2
    je L_phi_dyn_hlit
    jmp L_inf_err_format
L_phi_st_align:
    mov ecx, dword ptr [ebx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [ebx + I_BITBUF]
    shr eax, cl
    mov dword ptr [ebx + I_BITBUF], eax
    sub dword ptr [ebx + I_BITCNT], ecx
    mov dword ptr [ebx + I_PHASE], PH_ST_LEN
L_phi_st_len:
    push 16
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov dword ptr [ebx + I_PHASE], PH_ST_NLEN
L_phi_st_nlen:
    push 16
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [ebx + I_MATCH_LEN]
    mov edx, ecx
    not edx
    and edx, 0ffffh
    cmp eax, edx
    jne L_inf_err_format
    mov dword ptr [ebx + I_MATCH_LEN], ecx
    mov dword ptr [ebx + I_PHASE], PH_ST_COPY
L_phi_st_copy:
L_st_copy_loop:
    cmp dword ptr [ebx + I_MATCH_LEN], 0
    jz L_st_copy_done
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je L_inf_need_out
    cmp dword ptr [ebx + I_INLEFT], 0
    je L_inf_need_in
    mov eax, dword ptr [ebx + I_MATCH_LEN]
    mov edx, dword ptr [ebx + I_INLEFT]
    cmp edx, eax
    cmovb eax, edx
    mov edx, dword ptr [ebx + I_OUTLEFT]
    cmp edx, eax
    cmovb eax, edx
    mov dword ptr [esp + 48], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne L_st_crc_skip
    mov edx, eax
    mov esi, dword ptr [ebx + I_INPTR]
    mov eax, dword ptr [ebx + I_CRC]
    test dword ptr [ebx + I_FLAGS], 100h
    jz L_st_crc_tab
    push edx
    push esi
    push eax
    call _asmgz_crc_pclmul
    add esp, 12
    jmp L_st_crc_done
L_st_crc_tab:
    push edx
    push esi
    push eax
    call _asmgz_crc_raw
    add esp, 12
L_st_crc_done:
    mov dword ptr [ebx + I_CRC], eax
L_st_crc_skip:
    mov esi, dword ptr [ebx + I_INPTR]
    mov dword ptr [esp + 52], esi
    mov edi, dword ptr [ebx + I_OUTPTR]
    mov ecx, dword ptr [esp + 48]
    rep movsb
    mov eax, dword ptr [esp + 48]
    add dword ptr [ebx + I_INPTR], eax
    sub dword ptr [ebx + I_INLEFT], eax
    add dword ptr [ebx + I_OUTPTR], eax
    sub dword ptr [ebx + I_OUTLEFT], eax
    mov ecx, dword ptr [esp + 48]
    mov esi, dword ptr [esp + 52]
    mov ebp, dword ptr [ebx + I_WPOS]
L_st_win_loop:
    test ecx, ecx
    jz L_st_win_done
    mov eax, 32768
    sub eax, ebp
    cmp ecx, eax
    cmovb eax, ecx
    mov dword ptr [esp + 56], ecx
    mov edx, eax
    mov ecx, eax
    lea edi, [ebx + ebp + I_WINDOW]
    rep movsb
    mov ecx, dword ptr [esp + 56]
    sub ecx, edx
    add ebp, edx
    and ebp, 32767
    jmp L_st_win_loop
L_st_win_done:
    mov dword ptr [ebx + I_WPOS], ebp
    mov eax, dword ptr [esp + 48]
    add dword ptr [ebx + I_TOTAL_OUT], eax
    sub dword ptr [ebx + I_MATCH_LEN], eax
    mov edx, dword ptr [ebx + I_WINDOW_FILLED]
    add edx, eax
    cmp edx, 32768
    jbe L_st_fill_ok
    mov edx, 32768
L_st_fill_ok:
    mov dword ptr [ebx + I_WINDOW_FILLED], edx
    jmp L_st_copy_loop
L_st_copy_done:
    cmp dword ptr [ebx + I_BFINAL], 0
    jne L_phi_tr_align
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_phi_fixed_build:
    push ebx
    call _asmgz_fixed_lit_build
    add esp, 4
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    lea eax, [ebx + I_LIT_TAB]
    push eax
    call _asmgz_tab_build
    add esp, 12
    push ebx
    call _asmgz_fixed_dist_build
    add esp, 4
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_DIST_TAB]
    push eax
    call _asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_dyn_hlit:
    mov dword ptr [ebx + I_PHASE], PH_DYN_HLIT
    push 5
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    add eax, 257
    cmp eax, 286
    ja L_inf_err_format
    mov dword ptr [ebx + I_DYN_HLIT], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_HDIST
L_phi_dyn_hdist:
    push 5
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    inc eax
    mov dword ptr [ebx + I_DYN_HDIST], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_HCLEN
L_phi_dyn_hclen:
    push 4
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    add eax, 4
    mov dword ptr [ebx + I_DYN_HCLEN], eax
    lea edi, [ebx + I_LENS]
    xor eax, eax
    mov ecx, 19
    rep stosb
    mov dword ptr [ebx + I_AUX], 0
    mov dword ptr [ebx + I_PHASE], PH_DYN_CLEN
L_phi_dyn_clen:
    mov ecx, dword ptr [ebx + I_AUX]
    cmp ecx, dword ptr [ebx + I_DYN_HCLEN]
    jae L_dyn_clen_done
    push 3
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [ebx + I_AUX]
    LOAD_ADDR edx, _asmgz_cl_order
    movzx edx, byte ptr [edx + ecx]
    mov byte ptr [ebx + edx + I_LENS], al
    inc ecx
    mov dword ptr [ebx + I_AUX], ecx
    jmp L_phi_dyn_clen
L_dyn_clen_done:
    push 19
    lea eax, [ebx + I_LENS]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call _asmgz_huff_build
    add esp, 16
    test eax, eax
    jnz L_inf_err_format
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_CL_TAB]
    push eax
    call _asmgz_tab_build
    add esp, 12
    mov eax, dword ptr [ebx + I_DYN_HLIT]
    add eax, dword ptr [ebx + I_DYN_HDIST]
    mov dword ptr [ebx + I_LENS_TOTAL], eax
    mov dword ptr [ebx + I_LENS_POS], 0
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS
L_phi_dyn_lens:
    mov eax, dword ptr [ebx + I_LENS_POS]
    cmp eax, dword ptr [ebx + I_LENS_TOTAL]
    jae L_phi_dyn_build_lit
    lea eax, [ebx + I_CL_TAB]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    push ebx
    call _asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 15
    jbe L_dyn_len_literal
    cmp eax, 18
    ja L_inf_err_format
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS_REP
    jmp L_inf_dispatch
L_dyn_len_literal:
    mov ecx, dword ptr [ebx + I_LENS_POS]
    mov byte ptr [ebx + ecx + I_LENS], al
    inc ecx
    mov dword ptr [ebx + I_LENS_POS], ecx
    jmp L_phi_dyn_lens
L_phi_dyn_lens_rep:
    mov eax, dword ptr [ebx + I_CUR_SYM]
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
    push ecx
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [ebx + I_CUR_SYM]
    cmp ecx, 16
    je L_rep_16_count
    cmp ecx, 17
    je L_rep_17_count
    add eax, 11
    xor edx, edx
    jmp L_rep_have
L_rep_16_count:
    add eax, 3
    mov edx, dword ptr [ebx + I_LENS_POS]
    test edx, edx
    jz L_inf_err_format
    dec edx
    movzx edx, byte ptr [ebx + edx + I_LENS]
    jmp L_rep_have
L_rep_17_count:
    add eax, 3
    xor edx, edx
L_rep_have:
    mov ecx, dword ptr [ebx + I_LENS_POS]
    mov esi, ecx
    add esi, eax
    cmp esi, dword ptr [ebx + I_LENS_TOTAL]
    ja L_inf_err_format
    mov edi, ecx
    add edi, ebx
    add edi, I_LENS
    mov ecx, eax
    mov al, dl
    rep stosb
    mov dword ptr [ebx + I_LENS_POS], esi
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS
    jmp L_inf_dispatch
L_phi_dyn_build_lit:
    mov eax, dword ptr [ebx + I_DYN_HLIT]
    push eax
    lea eax, [ebx + I_LENS]
    push eax
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    call _asmgz_huff_build
    add esp, 16
    test eax, eax
    js L_inf_err_format
    jz L_lit_tree_ok
    push 0
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    call _asmgz_tree_incomplete_ok
    add esp, 8
    test eax, eax
    jz L_inf_err_format
L_lit_tree_ok:
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    lea eax, [ebx + I_LIT_TAB]
    push eax
    call _asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DYN_BUILD_DIST
L_phi_dyn_build_dist:
    lea eax, [ebx + I_LENS]
    add eax, dword ptr [ebx + I_DYN_HLIT]
    push dword ptr [ebx + I_DYN_HDIST]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call _asmgz_huff_build
    add esp, 16
    test eax, eax
    js L_inf_err_format
    jz L_dist_build_ok
    push 1
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call _asmgz_tree_incomplete_ok
    add esp, 8
    test eax, eax
    jz L_inf_err_format
L_dist_build_ok:
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_DIST_TAB]
    push eax
    call _asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_decode_sym:
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
L_decode_loop:
    mov eax, dword ptr [ebx + I_BITBUF]
    mov ecx, dword ptr [ebx + I_BITCNT]
    mov dword ptr [esp + 48], ecx
    mov esi, dword ptr [ebx + I_INPTR]
    mov ecx, dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 52], ecx
    mov edi, dword ptr [ebx + I_OUTPTR]
    mov ecx, dword ptr [ebx + I_OUTLEFT]
    mov dword ptr [esp + 56], ecx
    mov ecx, dword ptr [ebx + I_WPOS]
    mov dword ptr [esp + 64], ecx
    mov ecx, dword ptr [ebx + I_WINDOW_FILLED]
    mov dword ptr [esp + 68], ecx
    mov dword ptr [esp + 60], edi
L_fast_loop:
    cmp dword ptr [esp + 48], 15
    jae L_fast_have
    cmp dword ptr [esp + 52], 2
    jb L_fast_fill
    movzx edx, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 52], 2
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 16
    jmp L_fast_have
L_fast_fill:
    cmp dword ptr [esp + 52], 0
    jne L_fast_fill_have
    cmp dword ptr [ebx + I_FORMAT], FMT_RAW
    je L_fast_slow
    jmp L_fast_need_in
L_fast_fill_have:
    movzx edx, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 52]
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 8
    cmp dword ptr [esp + 48], 15
    jb L_fast_fill
L_fast_have:
    mov edx, eax
    and edx, 1023
    movzx edx, word ptr [ebx + edx*2 + I_LIT_TAB]
    test edx, edx
    jz L_fast_slow
    mov ecx, edx
    and ecx, 511
    mov ebp, ecx
    shr edx, 9
    mov ecx, edx
    shr eax, cl
    sub dword ptr [esp + 48], edx
    mov ecx, ebp
    cmp ecx, 256
    jae L_fast_match
    cmp dword ptr [esp + 56], 0
    je L_fast_need_out
    mov byte ptr [edi], cl
    inc edi
    dec dword ptr [esp + 56]
    jmp L_fast_loop
L_fast_match:
    cmp ecx, 285
    ja L_fast_sym_slow
    cmp ecx, 256
    je L_fast_sym_slow
    mov dword ptr [esp + 4], ecx
    sub ecx, 257
    LOAD_ADDR edx, _asmgz_len_base
    movzx edx, word ptr [edx + ecx*2]
    LOAD_ADDR ebp, _asmgz_len_ebits
    movzx ebp, byte ptr [ebp + ecx]
    mov dword ptr [esp + 0], edx
    test ebp, ebp
    jz L_m_len_no_extra
L_m_len_refill:
    cmp dword ptr [esp + 48], ebp
    jae L_m_len_refilled
    cmp dword ptr [esp + 52], 2
    jb L_m_len_rbyte
    movzx edx, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 52], 2
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 16
    jmp L_m_len_refill
L_m_len_rbyte:
    cmp dword ptr [esp + 52], 0
    je L_m_fb_len_extra
    movzx edx, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 52]
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 8
    jmp L_m_len_refill
L_m_len_refilled:
    mov edx, 1
    mov ecx, ebp
    shl edx, cl
    dec edx
    and edx, eax
    shr eax, cl
    sub dword ptr [esp + 48], ebp
    add edx, dword ptr [esp + 0]
    jmp L_m_len_have
L_m_len_no_extra:
    mov edx, dword ptr [esp + 0]
L_m_len_have:
    mov dword ptr [esp + 8], edx
L_m_dist_refill:
    cmp dword ptr [esp + 48], 15
    jae L_m_dist_ready
    cmp dword ptr [esp + 52], 2
    jb L_m_dist_rbyte
    movzx edx, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 52], 2
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 16
    jmp L_m_dist_refill
L_m_dist_rbyte:
    cmp dword ptr [esp + 52], 0
    je L_m_fb_dist_sym
    movzx edx, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 52]
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 8
    jmp L_m_dist_refill
L_m_dist_ready:
    mov edx, eax
    and edx, 1023
    movzx edx, word ptr [ebx + edx*2 + I_DIST_TAB]
    test edx, edx
    jz L_m_fb_dist_sym
    mov ecx, edx
    and ecx, 511
    shr edx, 9
    mov ebp, ecx
    mov ecx, edx
    shr eax, cl
    sub dword ptr [esp + 48], edx
    cmp ebp, 29
    ja L_m_err_format
    mov dword ptr [esp + 12], ebp
    LOAD_ADDR edx, _asmgz_dist_base
    movzx edx, word ptr [edx + ebp*2]
    LOAD_ADDR ecx, _asmgz_dist_ebits
    movzx ecx, byte ptr [ecx + ebp]
    mov dword ptr [esp + 0], edx
    mov ebp, ecx
    test ebp, ebp
    jz L_m_dist_no_extra
L_m_dextra_refill:
    cmp dword ptr [esp + 48], ebp
    jae L_m_dextra_ready
    cmp dword ptr [esp + 52], 2
    jb L_m_dextra_rbyte
    movzx edx, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 52], 2
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 16
    jmp L_m_dextra_refill
L_m_dextra_rbyte:
    cmp dword ptr [esp + 52], 0
    je L_m_fb_dist_extra
    movzx edx, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 52]
    mov ecx, dword ptr [esp + 48]
    shl edx, cl
    or eax, edx
    add dword ptr [esp + 48], 8
    jmp L_m_dextra_refill
L_m_dextra_ready:
    mov edx, 1
    mov ecx, ebp
    shl edx, cl
    dec edx
    and edx, eax
    shr eax, cl
    sub dword ptr [esp + 48], ebp
    add edx, dword ptr [esp + 0]
    jmp L_m_dist_have
L_m_dist_no_extra:
    mov edx, dword ptr [esp + 0]
L_m_dist_have:
    mov dword ptr [esp + 16], edx
    test edx, edx
    jz L_m_err_format
    cmp edx, 32768
    ja L_m_err_format
    mov ecx, edi
    sub ecx, dword ptr [esp + 60]
    add ecx, dword ptr [esp + 68]
    cmp edx, ecx
    ja L_m_err_format
    mov ecx, dword ptr [esp + 8]
    cmp ecx, dword ptr [esp + 56]
    ja L_m_fb_copy_match
    mov ecx, edi
    sub ecx, dword ptr [esp + 60]
    mov edx, dword ptr [esp + 16]
    cmp edx, ecx
    jbe L_m_copy_output
    sub edx, ecx
    mov ecx, dword ptr [esp + 64]
    sub ecx, edx
    and ecx, 32767
    mov dword ptr [esp + 20], ecx
    mov ecx, dword ptr [esp + 8]
    cmp edx, ecx
    cmova edx, ecx
    mov dword ptr [esp + 24], edx
    mov ecx, dword ptr [esp + 8]
    sub ecx, edx
    mov dword ptr [esp + 0], ecx
L_m_wloop:
    cmp dword ptr [esp + 24], 0
    je L_m_wdone
    mov edx, dword ptr [esp + 20]
    movzx ecx, byte ptr [ebx + edx + I_WINDOW]
    mov byte ptr [edi], cl
    inc edi
    inc edx
    and edx, 32767
    mov dword ptr [esp + 20], edx
    dec dword ptr [esp + 24]
    jmp L_m_wloop
L_m_wdone:
    mov edx, dword ptr [esp + 0]
    test edx, edx
    jz L_m_match_done
    mov ecx, dword ptr [esp + 16]
    mov ebp, edi
    sub ebp, ecx
    mov ecx, ebp
    jmp L_m_copy_start
L_m_copy_output:
    mov edx, dword ptr [esp + 8]
    mov ecx, dword ptr [esp + 16]
    mov ebp, edi
    sub ebp, ecx
    mov ecx, ebp
L_m_copy_start:
    mov ebp, edx
    cmp dword ptr [esp + 16], 8
    jb L_m_cp_small_dist
    cmp ebp, 8
    jb L_m_cp_tail_fast
L_m_cp_qword:
    mov edx, dword ptr [ecx]
    mov dword ptr [edi], edx
    mov edx, dword ptr [ecx + 4]
    mov dword ptr [edi + 4], edx
    add ecx, 8
    add edi, 8
    sub ebp, 8
    cmp ebp, 8
    jae L_m_cp_qword
L_m_cp_tail_fast:
    test ebp, ebp
    jz L_m_match_done
    cmp ebp, 4
    jb L_m_cp_f2
    mov edx, dword ptr [ecx]
    mov dword ptr [edi], edx
    add ecx, 4
    add edi, 4
    sub ebp, 4
L_m_cp_f2:
    test ebp, ebp
    jz L_m_match_done
    cmp ebp, 2
    jb L_m_cp_f1
    mov dx, word ptr [ecx]
    mov word ptr [edi], dx
    add ecx, 2
    add edi, 2
    sub ebp, 2
L_m_cp_f1:
    test ebp, ebp
    jz L_m_match_done
    mov dl, byte ptr [ecx]
    mov byte ptr [edi], dl
    inc edi
    jmp L_m_match_done
L_m_cp_small_dist:
    cmp dword ptr [esp + 16], 4
    jb L_m_cp_byte
    cmp ebp, 4
    jb L_m_cp_byte
L_m_cp_dword:
    mov edx, dword ptr [ecx]
    mov dword ptr [edi], edx
    add ecx, 4
    add edi, 4
    sub ebp, 4
    cmp ebp, 4
    jae L_m_cp_dword
L_m_cp_byte:
    test ebp, ebp
    jz L_m_match_done
L_m_cp_byte_loop:
    mov dl, byte ptr [ecx]
    mov byte ptr [edi], dl
    inc ecx
    inc edi
    dec ebp
    jnz L_m_cp_byte_loop
L_m_match_done:
    mov ecx, dword ptr [esp + 8]
    sub dword ptr [esp + 56], ecx
    jmp L_fast_loop
L_m_fb_len_extra:
    mov ecx, dword ptr [esp + 4]
    mov dword ptr [ebx + I_CUR_SYM], ecx
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    call L_fast_sync
    jmp L_inf_dispatch
L_m_fb_dist_sym:
    mov ecx, dword ptr [esp + 8]
    mov dword ptr [ebx + I_MATCH_LEN], ecx
    mov dword ptr [ebx + I_PHASE], PH_DIST_SYM
    call L_fast_sync
    jmp L_inf_dispatch
L_m_fb_dist_extra:
    mov ecx, dword ptr [esp + 8]
    mov dword ptr [ebx + I_MATCH_LEN], ecx
    mov ecx, dword ptr [esp + 12]
    mov dword ptr [ebx + I_CUR_SYM], ecx
    mov dword ptr [ebx + I_PHASE], PH_DIST_EXTRA
    call L_fast_sync
    jmp L_inf_dispatch
L_m_fb_copy_match:
    mov ecx, dword ptr [esp + 8]
    mov dword ptr [ebx + I_MATCH_LEN], ecx
    mov ecx, dword ptr [esp + 16]
    mov dword ptr [ebx + I_MATCH_DIST], ecx
    mov dword ptr [ebx + I_PHASE], PH_COPY_MATCH
    call L_fast_sync
    jmp L_inf_dispatch
L_m_err_format:
    call L_fast_sync
    jmp L_inf_err_format
L_fast_sym_slow:
    mov dword ptr [ebx + I_CUR_SYM], ecx
    call L_fast_sync
    mov eax, dword ptr [ebx + I_CUR_SYM]
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_nonlit
L_fast_sync:
    mov dword ptr [ebx + I_BITBUF], eax
    mov eax, dword ptr [esp + 52]
    mov dword ptr [ebx + I_BITCNT], eax
    mov dword ptr [ebx + I_INPTR], esi
    mov eax, dword ptr [esp + 56]
    mov dword ptr [ebx + I_INLEFT], eax
    mov dword ptr [ebx + I_OUTPTR], edi
    mov eax, dword ptr [esp + 60]
    mov dword ptr [ebx + I_OUTLEFT], eax
    mov eax, edi
    sub eax, dword ptr [esp + 64]
    mov dword ptr [esp + 28], eax
    mov ecx, dword ptr [ebx + I_TOTAL_OUT]
    add ecx, eax
    mov dword ptr [ebx + I_TOTAL_OUT], ecx
    test eax, eax
    jz L_fs_win_done
    cmp eax, 32768
    jb L_fs_win_partial
    mov esi, edi
    sub esi, 32768
    lea edi, [ebx + I_WINDOW]
    mov ecx, 32768
    rep movsb
    mov dword ptr [esp + 68], 0
    mov dword ptr [esp + 72], 32768
    jmp L_fs_win_done
L_fs_win_partial:
    mov esi, dword ptr [esp + 64]
    mov ebp, dword ptr [esp + 68]
    mov edx, eax
L_fs_win_loop:
    test edx, edx
    jz L_fs_win_partial_done
    mov eax, 32768
    sub eax, ebp
    cmp edx, eax
    cmovb eax, edx
    lea edi, [ebx + ebp + I_WINDOW]
    mov ecx, eax
    rep movsb
    sub edx, eax
    add ebp, eax
    and ebp, 32767
    jmp L_fs_win_loop
L_fs_win_partial_done:
    mov dword ptr [esp + 68], ebp
    mov eax, dword ptr [esp + 72]
    add eax, dword ptr [esp + 28]
    cmp eax, 32768
    jbe L_fs_fill_ok
    mov eax, 32768
L_fs_fill_ok:
    mov dword ptr [esp + 72], eax
L_fs_win_done:
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne L_fs_crc_done
    mov edx, dword ptr [esp + 28]
    test edx, edx
    jz L_fs_crc_done
    mov esi, dword ptr [esp + 64]
    push edx
    push esi
    push dword ptr [ebx + I_CRC]
    test dword ptr [ebx + I_FLAGS], 100h
    jz L_fs_crc_tab
    call _asmgz_crc_pclmul
    jmp L_fs_crc_store
L_fs_crc_tab:
    call _asmgz_crc_raw
L_fs_crc_store:
    add esp, 12
    mov dword ptr [ebx + I_CRC], eax
L_fs_crc_done:
    mov eax, dword ptr [esp + 68]
    mov dword ptr [ebx + I_WPOS], eax
    mov eax, dword ptr [esp + 72]
    mov dword ptr [ebx + I_WINDOW_FILLED], eax
    ret
L_fast_need_in:
    call L_fast_sync
    jmp L_inf_need_in
L_fast_need_out:
    mov dword ptr [ebx + I_CUR_SYM], ecx
    call L_fast_sync
    mov dword ptr [ebx + I_PHASE], PH_EMIT_LIT
    jmp L_inf_need_out
L_fast_slow:
    call L_fast_sync
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
L_decode_slow_entry:
    lea eax, [ebx + I_LIT_TAB]
    push eax
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    push ebx
    call _asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 256
    jae L_decode_nonlit
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je L_decode_lit_full
    jmp L_literal_ready
L_decode_lit_full:
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_EMIT_LIT
    jmp L_inf_need_out
L_decode_nonlit:
    mov dword ptr [ebx + I_CUR_SYM], eax
    cmp eax, 256
    je L_phi_block_end
    cmp eax, 285
    ja L_inf_err_format
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    jmp L_inf_dispatch
L_phi_emit_lit:
    mov eax, dword ptr [ebx + I_CUR_SYM]
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je L_inf_need_out
    jmp L_literal_ready
L_literal_ready:
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    mov dword ptr [esp + 48], eax
    mov edx, dword ptr [ebx + I_OUTPTR]
    mov ecx, dword ptr [esp + 48]
    mov byte ptr [edx], cl
    inc edx
    mov dword ptr [ebx + I_OUTPTR], edx
    dec dword ptr [ebx + I_OUTLEFT]
    mov edx, dword ptr [ebx + I_WPOS]
    mov byte ptr [ebx + edx + I_WINDOW], cl
    inc edx
    and edx, 32767
    mov dword ptr [ebx + I_WPOS], edx
    inc dword ptr [ebx + I_TOTAL_OUT]
    mov edx, dword ptr [ebx + I_WINDOW_FILLED]
    cmp edx, 32768
    adc edx, 0
    mov dword ptr [ebx + I_WINDOW_FILLED], edx
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne L_lit_crc_skip
    mov eax, dword ptr [ebx + I_CRC]
    mov edx, dword ptr [esp + 48]
    push edx
    push eax
    call _asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
L_lit_crc_skip:
    jmp L_decode_loop
L_phi_len_extra:
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    mov eax, dword ptr [ebx + I_CUR_SYM]
    sub eax, 257
    LOAD_ADDR edx, _asmgz_len_base
    movzx edx, word ptr [edx + eax*2]
    LOAD_ADDR esi, _asmgz_len_ebits
    movzx ecx, byte ptr [esi + eax]
    mov dword ptr [ebx + I_AUX], edx
    test ecx, ecx
    jz L_len_no_extra
    push ecx
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    add eax, dword ptr [ebx + I_AUX]
    jmp L_len_have
L_len_no_extra:
    mov eax, dword ptr [ebx + I_AUX]
L_len_have:
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_SYM
L_phi_dist_sym:
    lea eax, [ebx + I_DIST_TAB]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    push ebx
    call _asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je L_inf_need_in
    test eax, eax
    js L_inf_err_format
    cmp eax, 29
    ja L_inf_err_format
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_EXTRA
L_phi_dist_extra:
    mov eax, dword ptr [ebx + I_CUR_SYM]
    LOAD_ADDR edx, _asmgz_dist_base
    movzx edx, word ptr [edx + eax*2]
    LOAD_ADDR esi, _asmgz_dist_ebits
    movzx ecx, byte ptr [esi + eax]
    mov dword ptr [ebx + I_AUX], edx
    test ecx, ecx
    jz L_dist_no_extra
    push ecx
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    add eax, dword ptr [ebx + I_AUX]
    jmp L_dist_have
L_dist_no_extra:
    mov eax, dword ptr [ebx + I_AUX]
L_dist_have:
    test eax, eax
    jz L_inf_err_format
    cmp eax, 32768
    ja L_inf_err_format
    cmp eax, dword ptr [ebx + I_WINDOW_FILLED]
    ja L_inf_err_format
    mov dword ptr [ebx + I_MATCH_DIST], eax
    mov dword ptr [ebx + I_PHASE], PH_COPY_MATCH
L_phi_copy_match:
L_copy_chunk:
    mov eax, dword ptr [ebx + I_MATCH_LEN]
    test eax, eax
    jz L_copy_done
    mov edx, dword ptr [ebx + I_OUTLEFT]
    test edx, edx
    jz L_inf_need_out
    cmp edx, eax
    cmovb eax, edx
    mov dword ptr [esp + 48], eax
    mov edx, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 52], edx
    mov edx, dword ptr [ebx + I_MATCH_DIST]
    mov dword ptr [esp + 56], edx
    mov eax, edx
    cmp eax, dword ptr [esp + 48]
    cmova eax, dword ptr [esp + 48]
    mov dword ptr [esp + 60], eax
    mov eax, dword ptr [ebx + I_WPOS]
    sub eax, edx
    and eax, 32767
    mov ecx, dword ptr [esp + 60]
    mov edx, dword ptr [esp + 52]
    push ecx
    push eax
    lea eax, [ebx + I_WINDOW]
    push eax
    push edx
    call _asmgz_ring_read
    add esp, 16
    mov esi, dword ptr [esp + 52]
    mov edi, dword ptr [esp + 60]
    mov ecx, dword ptr [esp + 48]
    sub ecx, edi
    test ecx, ecx
    jz L_copy_win
    cmp edi, 8
    jb L_copy_double
    mov esi, dword ptr [esp + 52]
    mov edi, esi
    add edi, dword ptr [esp + 60]
L_copy_qword8:
    cmp ecx, 8
    jb L_copy_tail
    mov eax, dword ptr [esi]
    mov edx, dword ptr [esi + 4]
    mov dword ptr [edi], eax
    mov dword ptr [edi + 4], edx
    add esi, 8
    add edi, 8
    sub ecx, 8
    jmp L_copy_qword8
L_copy_tail:
    test ecx, ecx
    jz L_copy_win
L_copy_tail_byte:
    mov al, byte ptr [esi]
    mov byte ptr [edi], al
    inc esi
    inc edi
    dec ecx
    jnz L_copy_tail_byte
    jmp L_copy_win
L_copy_double:
    test ecx, ecx
    jz L_copy_win
    mov eax, dword ptr [esp + 60]
    cmp eax, ecx
    cmova eax, ecx
    mov esi, dword ptr [esp + 52]
    mov edi, esi
    add edi, dword ptr [esp + 60]
    mov dword ptr [esp + 64], ecx
    mov dword ptr [esp + 68], eax
    mov ecx, eax
    rep movsb
    mov eax, dword ptr [esp + 68]
    add dword ptr [esp + 60], eax
    mov ecx, dword ptr [esp + 64]
    sub ecx, eax
    jmp L_copy_double
L_copy_win:
    mov eax, dword ptr [esp + 48]
    mov ecx, dword ptr [esp + 52]
    mov edx, dword ptr [ebx + I_WPOS]
    push eax
    push ecx
    push edx
    lea eax, [ebx + I_WINDOW]
    push eax
    call _asmgz_ring_write
    add esp, 16
    mov dword ptr [ebx + I_WPOS], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne L_copy_crc_skip
    mov edx, dword ptr [esp + 48]
    mov esi, dword ptr [esp + 52]
    mov eax, dword ptr [ebx + I_CRC]
    test dword ptr [ebx + I_FLAGS], 100h
    jz L_copy_crc_tab
    push edx
    push esi
    push eax
    call _asmgz_crc_pclmul
    add esp, 12
    jmp L_copy_crc_done
L_copy_crc_tab:
    push edx
    push esi
    push eax
    call _asmgz_crc_raw
    add esp, 12
L_copy_crc_done:
    mov dword ptr [ebx + I_CRC], eax
L_copy_crc_skip:
    mov eax, dword ptr [esp + 48]
    add dword ptr [ebx + I_OUTPTR], eax
    sub dword ptr [ebx + I_OUTLEFT], eax
    sub dword ptr [ebx + I_MATCH_LEN], eax
    add dword ptr [ebx + I_TOTAL_OUT], eax
    mov edx, dword ptr [ebx + I_WINDOW_FILLED]
    add edx, eax
    cmp edx, 32768
    jbe L_copy_fill_ok
    mov edx, 32768
L_copy_fill_ok:
    mov dword ptr [ebx + I_WINDOW_FILLED], edx
    jmp L_copy_chunk
L_copy_done:
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp L_decode_loop
L_phi_block_end:
    cmp dword ptr [ebx + I_BFINAL], 0
    jne L_phi_tr_align
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp L_inf_dispatch
L_phi_tr_align:
    mov ecx, dword ptr [ebx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [ebx + I_BITBUF]
    shr eax, cl
    mov dword ptr [ebx + I_BITBUF], eax
    sub dword ptr [ebx + I_BITCNT], ecx
    cmp dword ptr [ebx + I_FORMAT], FMT_RAW
    jne L_tr_not_raw
    mov ecx, dword ptr [ebx + I_BITCNT]
    shr ecx, 3
    jz L_tr_rewind_done
    mov eax, dword ptr [esp + 100]
    mov eax, dword ptr [eax]
    mov edx, dword ptr [ebx + I_INLEFT]
    sub eax, edx
    cmp ecx, eax
    cmovb eax, ecx
    test eax, eax
    jz L_tr_rewind_done
    sub dword ptr [ebx + I_INPTR], eax
    add dword ptr [ebx + I_INLEFT], eax
L_tr_rewind_done:
    xor eax, eax
    mov dword ptr [ebx + I_BITBUF], eax
    mov dword ptr [ebx + I_BITCNT], eax
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_tr_not_raw:
    mov dword ptr [ebx + I_HDR_LEFT], 0
    mov dword ptr [ebx + I_PHASE], PH_TR_TRAILER
L_phi_tr_trailer:
    push 16
    push ebx
    call _asmgz_bits_get
    add esp, 8
    test eax, eax
    js L_inf_need_in
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
    cmp dword ptr [ebx + I_FORMAT], FMT_ZLIB
    je L_tr_zlib
    cmp ecx, 0
    je L_tr_gzip_w0
    cmp ecx, 1
    je L_tr_gzip_w1
    cmp ecx, 2
    je L_tr_gzip_w2
    shl eax, 16
    or eax, dword ptr [ebx + I_AUX]
    mov ecx, dword ptr [ebx + I_CRC]
    not ecx
    cmp ecx, dword ptr [ebx + I_AUX2]
    jne L_inf_err_crc
    cmp eax, dword ptr [ebx + I_TOTAL_OUT]
    jne L_inf_err_isize
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_tr_gzip_w0:
    mov dword ptr [ebx + I_AUX], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_gzip_w1:
    shl eax, 16
    or eax, dword ptr [ebx + I_AUX]
    mov dword ptr [ebx + I_AUX2], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_gzip_w2:
    mov dword ptr [ebx + I_AUX], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_zlib:
    test ecx, ecx
    jnz L_tr_zlib_w1
    xchg al, ah
    shl eax, 16
    mov dword ptr [ebx + I_AUX2], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp L_phi_tr_trailer
L_tr_zlib_w1:
    xchg al, ah
    or eax, dword ptr [ebx + I_AUX2]
    mov dword ptr [ebx + I_AUX], eax
    call L_inf_adler_sync
    mov eax, dword ptr [ebx + I_AUX]
    cmp eax, dword ptr [ebx + I_CRC]
    jne L_inf_err_crc
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp L_inf_ret_done
L_phi_done:
    jmp L_inf_ret_done
L_phi_error:
    mov eax, dword ptr [ebx + I_AUX]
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
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_PHASE], PH_ERROR
    jmp L_inf_ret
L_inf_ret_done:
    mov eax, 1
L_inf_ret:
    mov dword ptr [esp + 24], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_ZLIB
    jne L_ret_chk_done
    call L_inf_adler_sync
L_ret_chk_done:
    mov eax, dword ptr [esp + 24]
    mov ecx, dword ptr [esp + 32]
    mov edx, dword ptr [ebx + I_INPTR]
    mov dword ptr [ecx], edx
    mov ecx, dword ptr [esp + 36]
    mov edx, dword ptr [ebx + I_INLEFT]
    mov dword ptr [ecx], edx
    mov ecx, dword ptr [esp + 40]
    mov edx, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [ecx], edx
    mov ecx, dword ptr [esp + 44]
    mov edx, dword ptr [ebx + I_OUTLEFT]
    mov dword ptr [ecx], edx
    jmp L_inf_out_sync
L_inf_out_sync:
    add esp, 72
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret

; -----| update zlib Adler-32 for bytes produced since the saved start
; Called only from _asmgz_inflate with ebx = state; saved start is caller [esp+28].
L_inf_adler_sync:
    mov esi, dword ptr [esp + 32]
    mov edx, dword ptr [ebx + I_OUTPTR]
    sub edx, esi
    jz L_ias_done
    push edx
    push esi
    push dword ptr [ebx + I_CRC]
    call _asmgz_adler32_update
    add esp, 12
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 32], eax
L_ias_done:
    ret

; -----| inflate phase jump table
_asmgz_inflate_jt:
    dd L_phi_id1 - _asmgz_inflate_jt
    dd L_phi_id2 - _asmgz_inflate_jt
    dd L_phi_cm - _asmgz_inflate_jt
    dd L_phi_flg - _asmgz_inflate_jt
    dd L_phi_skip - _asmgz_inflate_jt
    dd L_phi_fname - _asmgz_inflate_jt
    dd L_phi_comment - _asmgz_inflate_jt
    dd L_phi_fhcrc_lo - _asmgz_inflate_jt
    dd L_phi_fhcrc_hi - _asmgz_inflate_jt
    dd L_phi_block - _asmgz_inflate_jt
    dd L_phi_st_align - _asmgz_inflate_jt
    dd L_phi_st_len - _asmgz_inflate_jt
    dd L_phi_st_nlen - _asmgz_inflate_jt
    dd L_phi_st_copy - _asmgz_inflate_jt
    dd L_phi_fixed_build - _asmgz_inflate_jt
    dd L_phi_dyn_hlit - _asmgz_inflate_jt
    dd L_phi_dyn_hdist - _asmgz_inflate_jt
    dd L_phi_dyn_hclen - _asmgz_inflate_jt
    dd L_phi_dyn_clen - _asmgz_inflate_jt
    dd L_phi_dyn_lens - _asmgz_inflate_jt
    dd L_phi_dyn_lens_rep - _asmgz_inflate_jt
    dd L_phi_dyn_build_lit - _asmgz_inflate_jt
    dd L_phi_dyn_build_dist - _asmgz_inflate_jt
    dd L_phi_decode_sym - _asmgz_inflate_jt
    dd L_phi_emit_lit - _asmgz_inflate_jt
    dd L_phi_len_extra - _asmgz_inflate_jt
    dd L_phi_dist_sym - _asmgz_inflate_jt
    dd L_phi_dist_extra - _asmgz_inflate_jt
    dd L_phi_copy_match - _asmgz_inflate_jt
    dd L_phi_block_end - _asmgz_inflate_jt
    dd L_phi_tr_align - _asmgz_inflate_jt
    dd L_phi_tr_trailer - _asmgz_inflate_jt
    dd L_phi_zheader - _asmgz_inflate_jt
    dd L_phi_done - _asmgz_inflate_jt
    dd L_phi_fextra - _asmgz_inflate_jt
    dd L_phi_error - _asmgz_inflate_jt


        END
