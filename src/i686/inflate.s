# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/i686/macros.inc"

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
.equ I_INLEFT,       84
.equ I_OUTPTR,       88
.equ I_OUTLEFT,      92
.equ I_LIT_COUNT,    96
.equ I_DIST_COUNT,   128
.equ I_LIT_SYM,      160
.equ I_DIST_SYM,     736
.equ I_LENS,         800
.equ I_LIT_TAB,      1120
.equ I_DIST_TAB,     3168
.equ I_CL_TAB,       5216
.equ I_FORMAT,       7264
.equ I_WINDOW,       7268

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
.type asmgz_bits_need, @function
asmgz_bits_need:
    push ebx
    push esi
    mov edx, dword ptr [esp + 12]
    mov ebx, dword ptr [esp + 16]
.Lbn_loop:
    mov ecx, dword ptr [edx + I_BITCNT]
    cmp ecx, ebx
    jae .Lbn_ok
    cmp dword ptr [edx + I_INLEFT], 0
    je .Lbn_need
    mov esi, dword ptr [edx + I_INPTR]
    movzx eax, byte ptr [esi]
    inc esi
    mov dword ptr [edx + I_INPTR], esi
    dec dword ptr [edx + I_INLEFT]
    shl eax, cl
    or dword ptr [edx + I_BITBUF], eax
    add ecx, 8
    mov dword ptr [edx + I_BITCNT], ecx
    jmp .Lbn_loop
.Lbn_ok:
    xor eax, eax
    jmp .Lbn_out
.Lbn_need:
    mov eax, 1
.Lbn_out:
    pop esi
    pop ebx
    ret
.size asmgz_bits_need, .-asmgz_bits_need

# -----| read n bits from the decode bit buffer
.type asmgz_bits_get, @function
asmgz_bits_get:
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    mov eax, dword ptr [esp + 16]
    push eax
    push esi
    call asmgz_bits_need
    add esp, 8
    test eax, eax
    jnz .Lbg_need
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
    jmp .Lbg_out
.Lbg_need:
    mov eax, -1
.Lbg_out:
    pop edi
    pop esi
    ret
.size asmgz_bits_get, .-asmgz_bits_get

# -----| build a canonical Huffman tree
.type asmgz_huff_build, @function
asmgz_huff_build:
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
.Lhb_count:
    cmp edi, dword ptr [esp + 32]
    jae .Lhb_count_done
    movzx eax, byte ptr [ebp + edi]
    cmp eax, 15
    ja .Lhb_bad
    test eax, eax
    jz .Lhb_count_next
    inc word ptr [ebx + eax*2]
.Lhb_count_next:
    inc edi
    jmp .Lhb_count
.Lhb_count_done:
    mov word ptr [esp], 0
    mov ecx, 1
.Lhb_off:
    cmp ecx, 16
    jae .Lhb_off_done
    movzx eax, word ptr [esp + ecx*2 - 2]
    movzx edx, word ptr [ebx + ecx*2 - 2]
    add eax, edx
    mov word ptr [esp + ecx*2], ax
    inc ecx
    jmp .Lhb_off
.Lhb_off_done:
    xor edi, edi
.Lhb_fill:
    cmp edi, dword ptr [esp + 32]
    jae .Lhb_fill_done
    movzx eax, byte ptr [ebp + edi]
    test eax, eax
    jz .Lhb_fill_next
    movzx ecx, word ptr [esp + eax*2]
    mov word ptr [esi + ecx*2], di
    inc ecx
    mov word ptr [esp + eax*2], cx
.Lhb_fill_next:
    inc edi
    jmp .Lhb_fill
.Lhb_fill_done:
    mov eax, 1
    mov ecx, 1
.Lhb_kraft:
    movzx edx, word ptr [ebx + ecx*2]
    shl eax, 1
    sub eax, edx
    js .Lhb_bad
    inc ecx
    cmp ecx, 16
    jb .Lhb_kraft
    jmp .Lhb_done
.Lhb_bad:
    mov eax, -1
.Lhb_done:
    add esp, 40
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_huff_build, .-asmgz_huff_build

# -----| check whether an incomplete Huffman tree is valid
.type asmgz_tree_incomplete_ok, @function
asmgz_tree_incomplete_ok:
    push esi
    mov edx, dword ptr [esp + 8]
    xor esi, esi
    mov ecx, 2
.Ltio_scan:
    or si, word ptr [edx + ecx*2]
    inc ecx
    cmp ecx, 16
    jb .Ltio_scan
    test esi, esi
    jnz .Ltio_bad
    movzx eax, word ptr [edx + 2]
    cmp eax, 1
    je .Ltio_ok
    cmp dword ptr [esp + 12], 0
    jz .Ltio_bad
    test eax, eax
    jnz .Ltio_bad
.Ltio_ok:
    mov eax, 1
    jmp .Ltio_out
.Ltio_bad:
    xor eax, eax
.Ltio_out:
    pop esi
    ret
.size asmgz_tree_incomplete_ok, .-asmgz_tree_incomplete_ok
# -----| decode a long Huffman code bit by bit
.type asmgz_huff_slow, @function
asmgz_huff_slow:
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
.Lhd_loop:
    cmp dword ptr [esp + 4], 0
    je .Lhd_need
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
    jl .Lhd_found
    mov edx, dword ptr [esp + 16]
    add edx, eax
    mov dword ptr [esp + 16], edx
    mov edx, dword ptr [esp + 12]
    add edx, eax
    shl edx, 1
    mov dword ptr [esp + 12], edx
    inc dword ptr [esp + 20]
    cmp dword ptr [esp + 20], 15
    jle .Lhd_loop
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITCNT], eax
    mov eax, -2
    jmp .Lhd_out
.Lhd_need:
    mov eax, -1
    jmp .Lhd_out
.Lhd_found:
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITCNT], eax
    mov edx, dword ptr [esp + 8]
    sub edx, dword ptr [esp + 12]
    add edx, dword ptr [esp + 16]
    movzx eax, word ptr [edi + edx*2]
.Lhd_out:
    add esp, 32
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_huff_slow, .-asmgz_huff_slow

# -----| decode one Huffman symbol
.type asmgz_huff_lookup, @function
asmgz_huff_lookup:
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
.Lhl_fill:
    mov eax, dword ptr [esp]
    cmp eax, 15
    jae .Lhl_ready
    cmp dword ptr [ebp + I_INLEFT], 0
    je .Lhl_tail
    mov edx, dword ptr [ebp + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebp + I_INPTR], edx
    dec dword ptr [ebp + I_INLEFT]
    mov ecx, dword ptr [esp]
    shl eax, cl
    or dword ptr [esp + 4], eax
    add dword ptr [esp], 8
    jmp .Lhl_fill
.Lhl_tail:
    cmp dword ptr [esp], 10
    jb .Lhl_slow
    jmp .Lhl_ready
.Lhl_ready:
    mov eax, dword ptr [esp + 4]
    mov edx, eax
    and edx, 1023
    movzx edx, word ptr [esi + edx*2]
    test edx, edx
    jz .Lhl_slow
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
    jmp .Lhl_out
.Lhl_slow:
    mov eax, dword ptr [esp + 4]
    mov dword ptr [ebp + I_BITBUF], eax
    mov eax, dword ptr [esp]
    mov dword ptr [ebp + I_BITCNT], eax
    push edi
    push ebx
    push ebp
    call asmgz_huff_slow
    add esp, 12
    jmp .Lhl_out
.Lhl_out:
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_huff_lookup, .-asmgz_huff_lookup

# -----| copy bytes from the history ring buffer
.type asmgz_ring_read, @function
asmgz_ring_read:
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
.Lrr_loop:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz .Lrr_done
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
    jmp .Lrr_loop
.Lrr_done:
    mov eax, edx
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_ring_read, .-asmgz_ring_read

# -----| copy bytes into the history ring buffer
.type asmgz_ring_write, @function
asmgz_ring_write:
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
.Lrw_loop:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz .Lrw_done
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
    jmp .Lrw_loop
.Lrw_done:
    mov eax, edx
    add esp, 8
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_ring_write, .-asmgz_ring_write

# -----| build an 8-bit Huffman lookup table
.type asmgz_tab_build, @function
asmgz_tab_build:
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
    LOAD_ADDR eax, asmgz_rev4
    mov dword ptr [esp + 12], eax
    mov dword ptr [esp + 16], 0
    mov dword ptr [esp + 20], 0
    mov dword ptr [esp + 24], 1
    mov edi, dword ptr [esp + 0]
    xor eax, eax
    mov ecx, 512
    rep stosd
.Ltb_len:
    mov ecx, dword ptr [esp + 24]
    mov edx, dword ptr [esp + 4]
    movzx eax, word ptr [edx + ecx*2 - 2]
    add dword ptr [esp + 16], eax
    shl dword ptr [esp + 16], 1
    movzx eax, word ptr [edx + ecx*2]
    mov dword ptr [esp + 28], eax
    test eax, eax
    jz .Ltb_next_len
    mov dword ptr [esp + 32], 0
.Ltb_sym:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae .Ltb_next_len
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
    and esi, 0x0f
    shr eax, 4
    and eax, 0x0f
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
.Ltb_fill:
    cmp eax, 1024
    jae .Ltb_next_sym
    mov ecx, dword ptr [esp + 0]
    mov word ptr [ecx + eax*2], bx
    add eax, edx
    jmp .Ltb_fill
.Ltb_next_sym:
    inc dword ptr [esp + 32]
    inc dword ptr [esp + 20]
    jmp .Ltb_sym
.Ltb_next_len:
    inc dword ptr [esp + 24]
    cmp dword ptr [esp + 24], 10
    jbe .Ltb_len
    add esp, 40
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_tab_build, .-asmgz_tab_build
# -----| build the fixed literal and length table
.type asmgz_fixed_lit_build, @function
asmgz_fixed_lit_build:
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
.Lfl_a:
    mov eax, ecx
    add eax, 256
    mov word ptr [edx + ecx*2], ax
    inc ecx
    cmp ecx, 24
    jb .Lfl_a
    xor ecx, ecx
.Lfl_b:
    mov word ptr [edx + ecx*2 + 48], cx
    inc ecx
    cmp ecx, 144
    jb .Lfl_b
    xor ecx, ecx
.Lfl_c:
    mov eax, ecx
    add eax, 280
    mov word ptr [edx + ecx*2 + 336], ax
    inc ecx
    cmp ecx, 8
    jb .Lfl_c
    xor ecx, ecx
.Lfl_d:
    mov eax, ecx
    add eax, 144
    mov word ptr [edx + ecx*2 + 352], ax
    inc ecx
    cmp ecx, 112
    jb .Lfl_d
    pop edi
    pop esi
    ret
.size asmgz_fixed_lit_build, .-asmgz_fixed_lit_build

# -----| build the fixed distance table
.type asmgz_fixed_dist_build, @function
asmgz_fixed_dist_build:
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
.Lfd_loop:
    mov word ptr [edx + ecx*2], cx
    inc ecx
    cmp ecx, 32
    jb .Lfd_loop
    pop edi
    pop esi
    ret
.size asmgz_fixed_dist_build, .-asmgz_fixed_dist_build

.globl asmgz_inflate_init
# -----| initialise a decompressor state
.type asmgz_inflate_init, @function
asmgz_inflate_init:
    mov eax, dword ptr [esp + 4]
    push 0
    push eax
    call .Linflate_init_format_local
    add esp, 8
    ret
.size asmgz_inflate_init, .-asmgz_inflate_init

.globl asmgz_inflate_init_format
# -----| initialise a decompressor state with a format
.type asmgz_inflate_init_format, @function
asmgz_inflate_init_format:
.Linflate_init_format_local:
    mov eax, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    test eax, eax
    jz .Liif_arg
    cmp edx, 2
    ja .Liif_arg
    push edx
    push eax
    call .Linf_reset_impl
    pop eax
    pop edx
    mov dword ptr [eax + I_FORMAT], edx
    xor eax, eax
    ret
.Liif_arg:
    mov eax, -1
    ret
.size asmgz_inflate_init_format, .-asmgz_inflate_init_format

.globl asmgz_inflate_reset
# -----| reset a decompressor state
.type asmgz_inflate_reset, @function
asmgz_inflate_reset:
.Linf_reset_impl:
    push edi
    mov edx, dword ptr [esp + 8]
    test edx, edx
    jz .Lir_arg
    lea edi, [edx + I_CRC]
    xor eax, eax
    mov dword ptr [edx + I_FORMAT], eax
    mov ecx, 24
    rep stosd
    mov dword ptr [edx + I_CRC], -1
    xor eax, eax
    jmp .Lir_out
.Lir_arg:
    mov eax, -1
.Lir_out:
    pop edi
    ret
.size asmgz_inflate_reset, .-asmgz_inflate_reset
.globl asmgz_inflate
# -----| decompress one gzip, zlib, or raw DEFLATE stream
.type asmgz_inflate, @function
asmgz_inflate:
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
    jz .Linf_err_arg
    mov eax, dword ptr [esp + 32]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_INPTR], eax
    mov eax, dword ptr [esp + 36]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_INLEFT], eax
    mov eax, dword ptr [esp + 40]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_OUTPTR], eax
    mov dword ptr [esp + 28], eax
    mov eax, dword ptr [esp + 44]
    mov eax, dword ptr [eax]
    mov dword ptr [ebx + I_OUTLEFT], eax
.Linf_dispatch:
    mov eax, dword ptr [ebx + I_PHASE]
    cmp eax, PH_ERROR
    ja .Linf_err_state
    LOAD_ADDR edx, asmgz_inflate_jt
    mov eax, dword ptr [edx + eax*4]
    add eax, edx
    jmp eax
.Lphi_id1:
    mov eax, dword ptr [ebx + I_FORMAT]
    cmp eax, FMT_ZLIB
    je .Lphi_zstart
    cmp eax, FMT_RAW
    je .Lphi_raw_start
    mov dword ptr [ebx + I_CRC], -1
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 0x1f
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_ID2
.Lphi_id2:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 0x8b
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_CM
.Lphi_cm:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    cmp eax, 8
    jne .Linf_err_header
    mov edx, eax
    mov eax, dword ptr [ebx + I_CRC]
    push edx
    push eax
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov dword ptr [ebx + I_PHASE], PH_FLG
.Lphi_flg:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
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
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov ecx, dword ptr [esp + 64]
    test ecx, 0xE0
    jnz .Linf_err_header
    mov dword ptr [ebx + I_FLAGS], ecx
    mov dword ptr [ebx + I_HDR_LEFT], 6
    mov dword ptr [ebx + I_PHASE], PH_SKIP
.Lphi_skip:
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
.Lskip_loop:
    test ecx, ecx
    jz .Lskip_done
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Lskip_need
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
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
    jmp .Lskip_loop
.Lskip_need:
    mov dword ptr [ebx + I_HDR_LEFT], ecx
    jmp .Linf_need_in
.Lskip_done:
    test dword ptr [ebx + I_FLAGS], 0x04
    jz .Lskip_no_fextra
    mov dword ptr [ebx + I_HDR_LEFT], 2
    mov dword ptr [ebx + I_PHASE], PH_FEXTRA
    jmp .Lphi_fextra
.Lskip_no_fextra:
    test dword ptr [ebx + I_FLAGS], 0x08
    jnz .Lphi_fname
    test dword ptr [ebx + I_FLAGS], 0x10
    jnz .Lphi_comment
    test dword ptr [ebx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_fextra:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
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
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    cmp dword ptr [ebx + I_HDR_LEFT], 2
    jne .Lfe_hi
    mov eax, dword ptr [esp + 64]
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_HDR_LEFT], 1
    jmp .Lphi_fextra
.Lfe_hi:
    mov eax, dword ptr [esp + 64]
    shl eax, 8
    or eax, dword ptr [ebx + I_AUX]
    mov dword ptr [ebx + I_HDR_LEFT], eax
    and dword ptr [ebx + I_FLAGS], 0xfffffffb
    mov dword ptr [ebx + I_PHASE], PH_SKIP
    jmp .Lphi_skip
.Lphi_fname:
    mov dword ptr [ebx + I_PHASE], PH_FNAME
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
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
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [esp + 64]
    test al, al
    jnz .Lphi_fname
    test dword ptr [ebx + I_FLAGS], 0x10
    jnz .Lphi_comment
    test dword ptr [ebx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_comment:
    mov dword ptr [ebx + I_PHASE], PH_COMMENT
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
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
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [esp + 64]
    test al, al
    jnz .Lphi_comment
    test dword ptr [ebx + I_FLAGS], 0x02
    jnz .Lphi_fhcrc_lo
    jmp .Lheader_done
.Lphi_fhcrc_lo:
    mov dword ptr [ebx + I_PHASE], PH_FHCRC_LO
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_PHASE], PH_FHCRC_HI
.Lphi_fhcrc_hi:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    shl eax, 8
    or eax, dword ptr [ebx + I_AUX]
    mov ecx, dword ptr [ebx + I_CRC]
    not ecx
    and ecx, 0xffff
    cmp eax, ecx
    jne .Linf_err_header
    jmp .Lheader_done
.Lphi_raw_start:
    jmp .Linf_begin
.Lphi_zstart:
    mov dword ptr [ebx + I_HDR_LEFT], 2
    mov dword ptr [ebx + I_PHASE], PH_ZHEADER
.Lphi_zheader:
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov edx, dword ptr [ebx + I_INPTR]
    movzx eax, byte ptr [edx]
    inc edx
    mov dword ptr [ebx + I_INPTR], edx
    dec dword ptr [ebx + I_INLEFT]
    dec dword ptr [ebx + I_HDR_LEFT]
    jnz .Lzh_first
    mov ecx, dword ptr [ebx + I_AUX]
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
    mov dword ptr [ebx + I_CRC], 1
    jmp .Linf_begin
.Lzh_first:
    mov dword ptr [ebx + I_AUX], eax
    jmp .Lphi_zheader
.Linf_begin:
    xor eax, eax
    mov dword ptr [ebx + I_TOTAL_OUT], eax
    mov dword ptr [ebx + I_WPOS], eax
    mov dword ptr [ebx + I_BITBUF], eax
    mov dword ptr [ebx + I_BITCNT], eax
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lheader_done:
    call asmgz_cpu_pclmul
    shl eax, 8
    or dword ptr [ebx + I_FLAGS], eax
    mov dword ptr [ebx + I_CRC], -1
    jmp .Linf_begin
.Lphi_block:
    push 3
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov ecx, eax
    and ecx, 1
    mov dword ptr [ebx + I_BFINAL], ecx
    shr eax, 1
    cmp eax, 0
    je .Lphi_st_align
    cmp eax, 1
    je .Lphi_fixed_build
    cmp eax, 2
    je .Lphi_dyn_hlit
    jmp .Linf_err_format
.Lphi_st_align:
    mov ecx, dword ptr [ebx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [ebx + I_BITBUF]
    shr eax, cl
    mov dword ptr [ebx + I_BITBUF], eax
    sub dword ptr [ebx + I_BITCNT], ecx
    mov dword ptr [ebx + I_PHASE], PH_ST_LEN
.Lphi_st_len:
    push 16
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov dword ptr [ebx + I_PHASE], PH_ST_NLEN
.Lphi_st_nlen:
    push 16
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [ebx + I_MATCH_LEN]
    mov edx, ecx
    not edx
    and edx, 0xffff
    cmp eax, edx
    jne .Linf_err_format
    mov dword ptr [ebx + I_MATCH_LEN], ecx
    mov dword ptr [ebx + I_PHASE], PH_ST_COPY
.Lphi_st_copy:
.Lst_copy_loop:
    cmp dword ptr [ebx + I_MATCH_LEN], 0
    jz .Lst_copy_done
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je .Linf_need_out
    cmp dword ptr [ebx + I_INLEFT], 0
    je .Linf_need_in
    mov eax, dword ptr [ebx + I_MATCH_LEN]
    mov edx, dword ptr [ebx + I_INLEFT]
    cmp edx, eax
    cmovb eax, edx
    mov edx, dword ptr [ebx + I_OUTLEFT]
    cmp edx, eax
    cmovb eax, edx
    mov dword ptr [esp + 48], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne .Lst_crc_skip
    mov edx, eax
    mov esi, dword ptr [ebx + I_INPTR]
    mov eax, dword ptr [ebx + I_CRC]
    test dword ptr [ebx + I_FLAGS], 0x100
    jz .Lst_crc_tab
    push edx
    push esi
    push eax
    call asmgz_crc_pclmul
    add esp, 12
    jmp .Lst_crc_done
.Lst_crc_tab:
    push edx
    push esi
    push eax
    call asmgz_crc_raw
    add esp, 12
.Lst_crc_done:
    mov dword ptr [ebx + I_CRC], eax
.Lst_crc_skip:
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
.Lst_win_loop:
    test ecx, ecx
    jz .Lst_win_done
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
    jmp .Lst_win_loop
.Lst_win_done:
    mov dword ptr [ebx + I_WPOS], ebp
    mov eax, dword ptr [esp + 48]
    add dword ptr [ebx + I_TOTAL_OUT], eax
    sub dword ptr [ebx + I_MATCH_LEN], eax
    mov edx, dword ptr [ebx + I_WINDOW_FILLED]
    add edx, eax
    cmp edx, 32768
    jbe .Lst_fill_ok
    mov edx, 32768
.Lst_fill_ok:
    mov dword ptr [ebx + I_WINDOW_FILLED], edx
    jmp .Lst_copy_loop
.Lst_copy_done:
    cmp dword ptr [ebx + I_BFINAL], 0
    jne .Lphi_tr_align
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lphi_fixed_build:
    push ebx
    call asmgz_fixed_lit_build
    add esp, 4
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    lea eax, [ebx + I_LIT_TAB]
    push eax
    call asmgz_tab_build
    add esp, 12
    push ebx
    call asmgz_fixed_dist_build
    add esp, 4
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_DIST_TAB]
    push eax
    call asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_dyn_hlit:
    mov dword ptr [ebx + I_PHASE], PH_DYN_HLIT
    push 5
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    add eax, 257
    cmp eax, 286
    ja .Linf_err_format
    mov dword ptr [ebx + I_DYN_HLIT], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_HDIST
.Lphi_dyn_hdist:
    push 5
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    inc eax
    mov dword ptr [ebx + I_DYN_HDIST], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_HCLEN
.Lphi_dyn_hclen:
    push 4
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    add eax, 4
    mov dword ptr [ebx + I_DYN_HCLEN], eax
    lea edi, [ebx + I_LENS]
    xor eax, eax
    mov ecx, 19
    rep stosb
    mov dword ptr [ebx + I_AUX], 0
    mov dword ptr [ebx + I_PHASE], PH_DYN_CLEN
.Lphi_dyn_clen:
    mov ecx, dword ptr [ebx + I_AUX]
    cmp ecx, dword ptr [ebx + I_DYN_HCLEN]
    jae .Ldyn_clen_done
    push 3
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [ebx + I_AUX]
    LOAD_ADDR edx, asmgz_cl_order
    movzx edx, byte ptr [edx + ecx]
    mov byte ptr [ebx + edx + I_LENS], al
    inc ecx
    mov dword ptr [ebx + I_AUX], ecx
    jmp .Lphi_dyn_clen
.Ldyn_clen_done:
    push 19
    lea eax, [ebx + I_LENS]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call asmgz_huff_build
    add esp, 16
    test eax, eax
    jnz .Linf_err_format
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_CL_TAB]
    push eax
    call asmgz_tab_build
    add esp, 12
    mov eax, dword ptr [ebx + I_DYN_HLIT]
    add eax, dword ptr [ebx + I_DYN_HDIST]
    mov dword ptr [ebx + I_LENS_TOTAL], eax
    mov dword ptr [ebx + I_LENS_POS], 0
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS
.Lphi_dyn_lens:
    mov eax, dword ptr [ebx + I_LENS_POS]
    cmp eax, dword ptr [ebx + I_LENS_TOTAL]
    jae .Lphi_dyn_build_lit
    lea eax, [ebx + I_CL_TAB]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    push ebx
    call asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 15
    jbe .Ldyn_len_literal
    cmp eax, 18
    ja .Linf_err_format
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS_REP
    jmp .Linf_dispatch
.Ldyn_len_literal:
    mov ecx, dword ptr [ebx + I_LENS_POS]
    mov byte ptr [ebx + ecx + I_LENS], al
    inc ecx
    mov dword ptr [ebx + I_LENS_POS], ecx
    jmp .Lphi_dyn_lens
.Lphi_dyn_lens_rep:
    mov eax, dword ptr [ebx + I_CUR_SYM]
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
    push ecx
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [ebx + I_CUR_SYM]
    cmp ecx, 16
    je .Lrep_16_count
    cmp ecx, 17
    je .Lrep_17_count
    add eax, 11
    xor edx, edx
    jmp .Lrep_have
.Lrep_16_count:
    add eax, 3
    mov edx, dword ptr [ebx + I_LENS_POS]
    test edx, edx
    jz .Linf_err_format
    dec edx
    movzx edx, byte ptr [ebx + edx + I_LENS]
    jmp .Lrep_have
.Lrep_17_count:
    add eax, 3
    xor edx, edx
.Lrep_have:
    mov ecx, dword ptr [ebx + I_LENS_POS]
    mov esi, ecx
    add esi, eax
    cmp esi, dword ptr [ebx + I_LENS_TOTAL]
    ja .Linf_err_format
    mov edi, ecx
    add edi, ebx
    add edi, I_LENS
    mov ecx, eax
    mov al, dl
    rep stosb
    mov dword ptr [ebx + I_LENS_POS], esi
    mov dword ptr [ebx + I_PHASE], PH_DYN_LENS
    jmp .Linf_dispatch
.Lphi_dyn_build_lit:
    mov eax, dword ptr [ebx + I_DYN_HLIT]
    push eax
    lea eax, [ebx + I_LENS]
    push eax
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    call asmgz_huff_build
    add esp, 16
    test eax, eax
    js .Linf_err_format
    jz .Llit_tree_ok
    push 0
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    call asmgz_tree_incomplete_ok
    add esp, 8
    test eax, eax
    jz .Linf_err_format
.Llit_tree_ok:
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    lea eax, [ebx + I_LIT_TAB]
    push eax
    call asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DYN_BUILD_DIST
.Lphi_dyn_build_dist:
    lea eax, [ebx + I_LENS]
    add eax, dword ptr [ebx + I_DYN_HLIT]
    push dword ptr [ebx + I_DYN_HDIST]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call asmgz_huff_build
    add esp, 16
    test eax, eax
    js .Linf_err_format
    jz .Ldist_build_ok
    push 1
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    call asmgz_tree_incomplete_ok
    add esp, 8
    test eax, eax
    jz .Linf_err_format
.Ldist_build_ok:
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    lea eax, [ebx + I_DIST_TAB]
    push eax
    call asmgz_tab_build
    add esp, 12
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_decode_sym:
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
.Ldecode_loop:
    mov ebp, dword ptr [ebx + I_BITBUF]
    mov ecx, dword ptr [ebx + I_BITCNT]
    mov esi, dword ptr [ebx + I_INPTR]
    mov eax, dword ptr [ebx + I_INLEFT]
    mov dword ptr [esp + 4], eax
    mov edi, dword ptr [ebx + I_OUTPTR]
    mov eax, dword ptr [ebx + I_OUTLEFT]
    mov dword ptr [esp + 8], eax
.Lfast_loop:
    cmp ecx, 15
    jae .Lfast_have
    cmp dword ptr [esp + 4], 2
    jb .Lfast_fill
    movzx eax, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 4], 2
    shl eax, cl
    or ebp, eax
    add ecx, 16
    jmp .Lfast_have
.Lfast_fill:
    cmp dword ptr [esp + 4], 0
    jne .Lfast_fill_have
    cmp dword ptr [ebx + I_FORMAT], FMT_RAW
    je .Lfast_slow
    jmp .Lfast_need_in
.Lfast_fill_have:
    movzx eax, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 4]
    shl eax, cl
    or ebp, eax
    add ecx, 8
    cmp ecx, 15
    jb .Lfast_fill
.Lfast_have:
    mov eax, ebp
    and eax, 1023
    movzx edx, word ptr [ebx + eax*2 + I_LIT_TAB]
    test edx, edx
    jz .Lfast_slow
    mov eax, edx
    and eax, 511
    shr edx, 9
    xchg ecx, edx
    shr ebp, cl
    sub edx, ecx
    mov ecx, edx
    cmp eax, 256
    jae .Lfast_match
    cmp dword ptr [esp + 8], 0
    je .Lfast_need_out
    mov byte ptr [edi], al
    inc edi
    dec dword ptr [esp + 8]
    jmp .Lfast_loop
.Lfast_match:
    cmp eax, 285
    ja .Lfast_sym_slow
    cmp eax, 256
    je .Lfast_sym_slow
    mov dword ptr [esp + 48], eax
    sub eax, 257
    LOAD_ADDR edx, asmgz_len_base
    movzx edx, word ptr [edx + eax*2]
    mov dword ptr [esp + 12], edx
    LOAD_ADDR edx, asmgz_len_ebits
    movzx edx, byte ptr [edx + eax]
    test edx, edx
    jz .Lm_len_no_extra
.Lm_len_refill:
    cmp ecx, edx
    jae .Lm_len_refilled
    cmp dword ptr [esp + 4], 2
    jb .Lm_len_rbyte
    movzx eax, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 4], 2
    shl eax, cl
    or ebp, eax
    add ecx, 16
    jmp .Lm_len_refill
.Lm_len_rbyte:
    cmp dword ptr [esp + 4], 0
    je .Lm_fb_len_extra
    movzx eax, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 4]
    shl eax, cl
    or ebp, eax
    add ecx, 8
    jmp .Lm_len_refill
.Lm_len_refilled:
    mov eax, 1
    xchg ecx, edx
    shl eax, cl
    dec eax
    and eax, ebp
    shr ebp, cl
    sub edx, ecx
    mov ecx, edx
    add eax, dword ptr [esp + 12]
    jmp .Lm_len_have
.Lm_len_no_extra:
    mov eax, dword ptr [esp + 12]
.Lm_len_have:
    mov dword ptr [esp + 52], eax
    mov edx, 15
.Lm_dist_refill:
    cmp ecx, edx
    jae .Lm_dist_ready
    cmp dword ptr [esp + 4], 2
    jb .Lm_dist_rbyte
    movzx eax, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 4], 2
    shl eax, cl
    or ebp, eax
    add ecx, 16
    jmp .Lm_dist_refill
.Lm_dist_rbyte:
    cmp dword ptr [esp + 4], 0
    je .Lm_fb_dist_sym
    movzx eax, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 4]
    shl eax, cl
    or ebp, eax
    add ecx, 8
    jmp .Lm_dist_refill
.Lm_dist_ready:
    mov eax, ebp
    and eax, 1023
    movzx edx, word ptr [ebx + eax*2 + I_DIST_TAB]
    test edx, edx
    jz .Lm_fb_dist_sym
    mov eax, edx
    and eax, 511
    shr edx, 9
    xchg ecx, edx
    shr ebp, cl
    sub edx, ecx
    mov ecx, edx
    cmp eax, 29
    ja .Lm_err_format
    mov dword ptr [esp + 60], eax
    LOAD_ADDR edx, asmgz_dist_base
    movzx edx, word ptr [edx + eax*2]
    mov dword ptr [esp + 12], edx
    LOAD_ADDR edx, asmgz_dist_ebits
    movzx edx, byte ptr [edx + eax]
    test edx, edx
    jz .Lm_dist_no_extra
.Lm_dextra_refill:
    cmp ecx, edx
    jae .Lm_dextra_ready
    cmp dword ptr [esp + 4], 2
    jb .Lm_dextra_rbyte
    movzx eax, word ptr [esi]
    add esi, 2
    sub dword ptr [esp + 4], 2
    shl eax, cl
    or ebp, eax
    add ecx, 16
    jmp .Lm_dextra_refill
.Lm_dextra_rbyte:
    cmp dword ptr [esp + 4], 0
    je .Lm_fb_dist_extra
    movzx eax, byte ptr [esi]
    inc esi
    dec dword ptr [esp + 4]
    shl eax, cl
    or ebp, eax
    add ecx, 8
    jmp .Lm_dextra_refill
.Lm_dextra_ready:
    mov eax, 1
    xchg ecx, edx
    shl eax, cl
    dec eax
    and eax, ebp
    shr ebp, cl
    sub edx, ecx
    mov ecx, edx
    add eax, dword ptr [esp + 12]
    jmp .Lm_dist_have
.Lm_dist_no_extra:
    mov eax, dword ptr [esp + 12]
.Lm_dist_have:
    test eax, eax
    jz .Lm_err_format
    cmp eax, 32768
    ja .Lm_err_format
    mov edx, edi
    sub edx, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 0], edx
    cmp edx, 32768
    jae .Lm_dist_hist_ok
    add edx, dword ptr [ebx + I_WINDOW_FILLED]
    cmp eax, edx
    ja .Lm_err_format
.Lm_dist_hist_ok:
    mov dword ptr [esp + 56], eax
    mov eax, dword ptr [esp + 52]
    cmp eax, dword ptr [esp + 8]
    ja .Lm_fb_copy_match
    mov edx, dword ptr [esp + 0]
    mov eax, dword ptr [esp + 56]
    cmp eax, edx
    jbe .Lm_copy_output
    sub eax, edx
    mov edx, dword ptr [ebx + I_WPOS]
    sub edx, eax
    and edx, 32767
    mov dword ptr [esp + 0], edx
    mov edx, dword ptr [esp + 52]
    cmp eax, edx
    cmova eax, edx
    mov dword ptr [esp + 64], eax
    mov edx, dword ptr [esp + 52]
    sub edx, eax
    mov dword ptr [esp + 68], edx
.Lm_wloop:
    cmp dword ptr [esp + 64], 0
    je .Lm_wdone
    mov eax, dword ptr [esp + 0]
    mov dl, byte ptr [ebx + eax + I_WINDOW]
    mov byte ptr [edi], dl
    inc edi
    inc eax
    and eax, 32767
    mov dword ptr [esp + 0], eax
    dec dword ptr [esp + 64]
    jmp .Lm_wloop
.Lm_wdone:
    cmp dword ptr [esp + 68], 0
    je .Lm_match_done
    mov eax, edi
    sub eax, dword ptr [esp + 56]
    mov dword ptr [esp + 0], eax
    jmp .Lm_copy_start
.Lm_copy_output:
    mov eax, dword ptr [esp + 52]
    mov dword ptr [esp + 68], eax
    mov eax, edi
    sub eax, dword ptr [esp + 56]
    mov dword ptr [esp + 0], eax
.Lm_copy_start:
    mov eax, dword ptr [esp + 56]
    cmp eax, 8
    jb .Lm_cp_small_dist
    cmp dword ptr [esp + 68], 8
    jb .Lm_cp_tail_fast
.Lm_cp_qword:
    mov eax, dword ptr [esp + 0]
    mov edx, dword ptr [eax]
    mov dword ptr [edi], edx
    mov edx, dword ptr [eax + 4]
    mov dword ptr [edi + 4], edx
    add dword ptr [esp + 0], 8
    add edi, 8
    sub dword ptr [esp + 68], 8
    cmp dword ptr [esp + 68], 8
    jae .Lm_cp_qword
.Lm_cp_tail_fast:
    cmp dword ptr [esp + 68], 0
    je .Lm_match_done
    cmp dword ptr [esp + 68], 4
    jb .Lm_cp_f2
    mov eax, dword ptr [esp + 0]
    mov edx, dword ptr [eax]
    mov dword ptr [edi], edx
    add dword ptr [esp + 0], 4
    add edi, 4
    sub dword ptr [esp + 68], 4
.Lm_cp_f2:
    cmp dword ptr [esp + 68], 0
    je .Lm_match_done
    cmp dword ptr [esp + 68], 2
    jb .Lm_cp_f1
    mov eax, dword ptr [esp + 0]
    movzx edx, word ptr [eax]
    mov word ptr [edi], dx
    add dword ptr [esp + 0], 2
    add edi, 2
    sub dword ptr [esp + 68], 2
.Lm_cp_f1:
    cmp dword ptr [esp + 68], 0
    je .Lm_match_done
    mov eax, dword ptr [esp + 0]
    movzx edx, byte ptr [eax]
    mov byte ptr [edi], dl
    inc edi
    jmp .Lm_match_done
.Lm_cp_small_dist:
    cmp eax, 4
    jb .Lm_cp_byte
    cmp dword ptr [esp + 68], 4
    jb .Lm_cp_byte
.Lm_cp_dword:
    mov eax, dword ptr [esp + 0]
    mov edx, dword ptr [eax]
    mov dword ptr [edi], edx
    add dword ptr [esp + 0], 4
    add edi, 4
    sub dword ptr [esp + 68], 4
    cmp dword ptr [esp + 68], 4
    jae .Lm_cp_dword
.Lm_cp_byte:
    cmp dword ptr [esp + 68], 0
    je .Lm_match_done
    mov eax, dword ptr [esp + 0]
    movzx edx, byte ptr [eax]
    mov byte ptr [edi], dl
    inc dword ptr [esp + 0]
    inc edi
    dec dword ptr [esp + 68]
    jmp .Lm_cp_byte
.Lm_match_done:
    mov eax, dword ptr [esp + 52]
    sub dword ptr [esp + 8], eax
    jmp .Lfast_loop
.Lm_fb_len_extra:
    mov eax, dword ptr [esp + 48]
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_dist_sym:
    mov eax, dword ptr [esp + 52]
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_SYM
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_dist_extra:
    mov eax, dword ptr [esp + 52]
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov eax, dword ptr [esp + 60]
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_EXTRA
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_fb_copy_match:
    mov eax, dword ptr [esp + 52]
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov eax, dword ptr [esp + 56]
    mov dword ptr [ebx + I_MATCH_DIST], eax
    mov dword ptr [ebx + I_PHASE], PH_COPY_MATCH
    call .Lfast_sync
    jmp .Linf_dispatch
.Lm_err_format:
    call .Lfast_sync
    jmp .Linf_err_format
.Lfast_sym_slow:
    mov dword ptr [ebx + I_CUR_SYM], eax
    call .Lfast_sync
    mov eax, dword ptr [ebx + I_CUR_SYM]
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_nonlit
.Lfast_sync:
    mov dword ptr [ebx + I_BITBUF], ebp
    mov dword ptr [ebx + I_BITCNT], ecx
    mov dword ptr [ebx + I_INPTR], esi
    mov eax, dword ptr [esp + 8]
    mov dword ptr [ebx + I_INLEFT], eax
    mov eax, dword ptr [esp + 12]
    mov dword ptr [ebx + I_OUTLEFT], eax
    mov eax, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 4], eax
    mov edx, edi
    sub edx, eax
    mov dword ptr [esp + 16], edx
    test edx, edx
    jz .Lfs_store_end
    cmp edx, 32768
    jb .Lfs_win_partial
    mov esi, edi
    sub esi, 32768
    lea edi, [ebx + I_WINDOW]
    mov ecx, 8192
    rep movsd
    mov dword ptr [ebx + I_WPOS], 0
    mov dword ptr [ebx + I_WINDOW_FILLED], 32768
    jmp .Lfs_store_end
.Lfs_win_partial:
    mov esi, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 16]
    mov ebp, dword ptr [ebx + I_WPOS]
.Lfs_win_loop:
    test edx, edx
    jz .Lfs_win_done
    mov ecx, 32768
    sub ecx, ebp
    cmp ecx, edx
    cmova ecx, edx
    mov eax, ecx
    lea edi, [ebx + ebp + I_WINDOW]
    rep movsb
    add ebp, eax
    and ebp, 32767
    sub edx, eax
    jmp .Lfs_win_loop
.Lfs_win_done:
    mov dword ptr [ebx + I_WPOS], ebp
    mov eax, dword ptr [ebx + I_WINDOW_FILLED]
    add eax, dword ptr [esp + 16]
    cmp eax, 32768
    jbe .Lfs_fill_ok
    mov eax, 32768
.Lfs_fill_ok:
    mov dword ptr [ebx + I_WINDOW_FILLED], eax
.Lfs_store_end:
    mov eax, dword ptr [esp + 4]
    add eax, dword ptr [esp + 16]
    mov dword ptr [ebx + I_OUTPTR], eax
    mov eax, dword ptr [esp + 16]
    test eax, eax
    jz .Lfs_crc_done
    add dword ptr [ebx + I_TOTAL_OUT], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne .Lfs_crc_done
    mov eax, dword ptr [ebx + I_CRC]
    mov edx, dword ptr [esp + 4]
    mov ecx, dword ptr [esp + 16]
    push ecx
    push edx
    push eax
    test dword ptr [ebx + I_FLAGS], 0x100
    jz .Lfs_crc_tab
    call asmgz_crc_pclmul
    jmp .Lfs_crc_set
.Lfs_crc_tab:
    call asmgz_crc_raw
.Lfs_crc_set:
    add esp, 12
    mov dword ptr [ebx + I_CRC], eax
.Lfs_crc_done:
    ret
.Lfast_need_in:
    call .Lfast_sync
    jmp .Linf_need_in
.Lfast_need_out:
    mov dword ptr [ebx + I_CUR_SYM], eax
    call .Lfast_sync
    mov dword ptr [ebx + I_PHASE], PH_EMIT_LIT
    jmp .Linf_need_out
.Lfast_slow:
    call .Lfast_sync
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
.Ldecode_slow_entry:
    lea eax, [ebx + I_LIT_TAB]
    push eax
    lea eax, [ebx + I_LIT_SYM]
    push eax
    lea eax, [ebx + I_LIT_COUNT]
    push eax
    push ebx
    call asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 256
    jae .Ldecode_nonlit
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je .Ldecode_lit_full
    jmp .Lliteral_ready
.Ldecode_lit_full:
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_EMIT_LIT
    jmp .Linf_need_out
.Ldecode_nonlit:
    mov dword ptr [ebx + I_CUR_SYM], eax
    cmp eax, 256
    je .Lphi_block_end
    cmp eax, 285
    ja .Linf_err_format
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    jmp .Linf_dispatch
.Lphi_emit_lit:
    mov eax, dword ptr [ebx + I_CUR_SYM]
    cmp dword ptr [ebx + I_OUTLEFT], 0
    je .Linf_need_out
    jmp .Lliteral_ready
.Lliteral_ready:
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
    jne .Llit_crc_skip
    mov eax, dword ptr [ebx + I_CRC]
    mov edx, dword ptr [esp + 48]
    push edx
    push eax
    call asmgz_crc_byte
    add esp, 8
    mov dword ptr [ebx + I_CRC], eax
.Llit_crc_skip:
    jmp .Ldecode_loop
.Lphi_len_extra:
    mov dword ptr [ebx + I_PHASE], PH_LEN_EXTRA
    mov eax, dword ptr [ebx + I_CUR_SYM]
    sub eax, 257
    LOAD_ADDR edx, asmgz_len_base
    movzx edx, word ptr [edx + eax*2]
    LOAD_ADDR esi, asmgz_len_ebits
    movzx ecx, byte ptr [esi + eax]
    mov dword ptr [ebx + I_AUX], edx
    test ecx, ecx
    jz .Llen_no_extra
    push ecx
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    add eax, dword ptr [ebx + I_AUX]
    jmp .Llen_have
.Llen_no_extra:
    mov eax, dword ptr [ebx + I_AUX]
.Llen_have:
    mov dword ptr [ebx + I_MATCH_LEN], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_SYM
.Lphi_dist_sym:
    lea eax, [ebx + I_DIST_TAB]
    push eax
    lea eax, [ebx + I_DIST_SYM]
    push eax
    lea eax, [ebx + I_DIST_COUNT]
    push eax
    push ebx
    call asmgz_huff_lookup
    add esp, 16
    cmp eax, -1
    je .Linf_need_in
    test eax, eax
    js .Linf_err_format
    cmp eax, 29
    ja .Linf_err_format
    mov dword ptr [ebx + I_CUR_SYM], eax
    mov dword ptr [ebx + I_PHASE], PH_DIST_EXTRA
.Lphi_dist_extra:
    mov eax, dword ptr [ebx + I_CUR_SYM]
    LOAD_ADDR edx, asmgz_dist_base
    movzx edx, word ptr [edx + eax*2]
    LOAD_ADDR esi, asmgz_dist_ebits
    movzx ecx, byte ptr [esi + eax]
    mov dword ptr [ebx + I_AUX], edx
    test ecx, ecx
    jz .Ldist_no_extra
    push ecx
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    add eax, dword ptr [ebx + I_AUX]
    jmp .Ldist_have
.Ldist_no_extra:
    mov eax, dword ptr [ebx + I_AUX]
.Ldist_have:
    test eax, eax
    jz .Linf_err_format
    cmp eax, 32768
    ja .Linf_err_format
    cmp eax, dword ptr [ebx + I_WINDOW_FILLED]
    ja .Linf_err_format
    mov dword ptr [ebx + I_MATCH_DIST], eax
    mov dword ptr [ebx + I_PHASE], PH_COPY_MATCH
.Lphi_copy_match:
.Lcopy_chunk:
    mov eax, dword ptr [ebx + I_MATCH_LEN]
    test eax, eax
    jz .Lcopy_done
    mov edx, dword ptr [ebx + I_OUTLEFT]
    test edx, edx
    jz .Linf_need_out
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
    call asmgz_ring_read
    add esp, 16
    mov esi, dword ptr [esp + 52]
    mov edi, dword ptr [esp + 60]
    mov ecx, dword ptr [esp + 48]
    sub ecx, edi
    test ecx, ecx
    jz .Lcopy_win
    cmp edi, 8
    jb .Lcopy_double
    mov esi, dword ptr [esp + 52]
    mov edi, esi
    add edi, dword ptr [esp + 60]
.Lcopy_qword8:
    cmp ecx, 8
    jb .Lcopy_tail
    mov eax, dword ptr [esi]
    mov edx, dword ptr [esi + 4]
    mov dword ptr [edi], eax
    mov dword ptr [edi + 4], edx
    add esi, 8
    add edi, 8
    sub ecx, 8
    jmp .Lcopy_qword8
.Lcopy_tail:
    test ecx, ecx
    jz .Lcopy_win
.Lcopy_tail_byte:
    mov al, byte ptr [esi]
    mov byte ptr [edi], al
    inc esi
    inc edi
    dec ecx
    jnz .Lcopy_tail_byte
    jmp .Lcopy_win
.Lcopy_double:
    test ecx, ecx
    jz .Lcopy_win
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
    jmp .Lcopy_double
.Lcopy_win:
    mov eax, dword ptr [esp + 48]
    mov ecx, dword ptr [esp + 52]
    mov edx, dword ptr [ebx + I_WPOS]
    push eax
    push ecx
    push edx
    lea eax, [ebx + I_WINDOW]
    push eax
    call asmgz_ring_write
    add esp, 16
    mov dword ptr [ebx + I_WPOS], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_GZIP
    jne .Lcopy_crc_skip
    mov edx, dword ptr [esp + 48]
    mov esi, dword ptr [esp + 52]
    mov eax, dword ptr [ebx + I_CRC]
    test dword ptr [ebx + I_FLAGS], 0x100
    jz .Lcopy_crc_tab
    push edx
    push esi
    push eax
    call asmgz_crc_pclmul
    add esp, 12
    jmp .Lcopy_crc_done
.Lcopy_crc_tab:
    push edx
    push esi
    push eax
    call asmgz_crc_raw
    add esp, 12
.Lcopy_crc_done:
    mov dword ptr [ebx + I_CRC], eax
.Lcopy_crc_skip:
    mov eax, dword ptr [esp + 48]
    add dword ptr [ebx + I_OUTPTR], eax
    sub dword ptr [ebx + I_OUTLEFT], eax
    sub dword ptr [ebx + I_MATCH_LEN], eax
    add dword ptr [ebx + I_TOTAL_OUT], eax
    mov edx, dword ptr [ebx + I_WINDOW_FILLED]
    add edx, eax
    cmp edx, 32768
    jbe .Lcopy_fill_ok
    mov edx, 32768
.Lcopy_fill_ok:
    mov dword ptr [ebx + I_WINDOW_FILLED], edx
    jmp .Lcopy_chunk
.Lcopy_done:
    mov dword ptr [ebx + I_PHASE], PH_DECODE_SYM
    jmp .Ldecode_loop
.Lphi_block_end:
    cmp dword ptr [ebx + I_BFINAL], 0
    jne .Lphi_tr_align
    mov dword ptr [ebx + I_PHASE], PH_BLOCK
    jmp .Linf_dispatch
.Lphi_tr_align:
    mov ecx, dword ptr [ebx + I_BITCNT]
    and ecx, 7
    mov eax, dword ptr [ebx + I_BITBUF]
    shr eax, cl
    mov dword ptr [ebx + I_BITBUF], eax
    sub dword ptr [ebx + I_BITCNT], ecx
    cmp dword ptr [ebx + I_FORMAT], FMT_RAW
    jne .Ltr_not_raw
    mov ecx, dword ptr [ebx + I_BITCNT]
    shr ecx, 3
    jz .Ltr_rewind_done
    mov eax, dword ptr [esp + 100]
    mov eax, dword ptr [eax]
    mov edx, dword ptr [ebx + I_INLEFT]
    sub eax, edx
    cmp ecx, eax
    cmovb eax, ecx
    test eax, eax
    jz .Ltr_rewind_done
    sub dword ptr [ebx + I_INPTR], eax
    add dword ptr [ebx + I_INLEFT], eax
.Ltr_rewind_done:
    xor eax, eax
    mov dword ptr [ebx + I_BITBUF], eax
    mov dword ptr [ebx + I_BITCNT], eax
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Ltr_not_raw:
    mov dword ptr [ebx + I_HDR_LEFT], 0
    mov dword ptr [ebx + I_PHASE], PH_TR_TRAILER
.Lphi_tr_trailer:
    push 16
    push ebx
    call asmgz_bits_get
    add esp, 8
    test eax, eax
    js .Linf_need_in
    mov ecx, dword ptr [ebx + I_HDR_LEFT]
    cmp dword ptr [ebx + I_FORMAT], FMT_ZLIB
    je .Ltr_zlib
    cmp ecx, 0
    je .Ltr_gzip_w0
    cmp ecx, 1
    je .Ltr_gzip_w1
    cmp ecx, 2
    je .Ltr_gzip_w2
    shl eax, 16
    or eax, dword ptr [ebx + I_AUX]
    mov ecx, dword ptr [ebx + I_CRC]
    not ecx
    cmp ecx, dword ptr [ebx + I_AUX2]
    jne .Linf_err_crc
    cmp eax, dword ptr [ebx + I_TOTAL_OUT]
    jne .Linf_err_isize
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Ltr_gzip_w0:
    mov dword ptr [ebx + I_AUX], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_gzip_w1:
    shl eax, 16
    or eax, dword ptr [ebx + I_AUX]
    mov dword ptr [ebx + I_AUX2], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_gzip_w2:
    mov dword ptr [ebx + I_AUX], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_zlib:
    test ecx, ecx
    jnz .Ltr_zlib_w1
    rol ax, 8
    shl eax, 16
    mov dword ptr [ebx + I_AUX2], eax
    inc dword ptr [ebx + I_HDR_LEFT]
    jmp .Lphi_tr_trailer
.Ltr_zlib_w1:
    rol ax, 8
    or eax, dword ptr [ebx + I_AUX2]
    mov dword ptr [ebx + I_AUX], eax
    call .Ladler_sync
    mov eax, dword ptr [ebx + I_AUX]
    cmp eax, dword ptr [ebx + I_CRC]
    jne .Linf_err_crc
    mov dword ptr [ebx + I_PHASE], PH_DONE
    jmp .Linf_ret_done
.Lphi_done:
    jmp .Linf_ret_done
.Lphi_error:
    mov eax, dword ptr [ebx + I_AUX]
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
    mov dword ptr [ebx + I_AUX], eax
    mov dword ptr [ebx + I_PHASE], PH_ERROR
    jmp .Linf_ret
.Linf_ret_done:
    mov eax, 1
.Linf_ret:
    mov dword ptr [esp + 24], eax
    cmp dword ptr [ebx + I_FORMAT], FMT_ZLIB
    jne .Lret_chk_done
    call .Ladler_sync
.Lret_chk_done:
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
    jmp .Linf_out_sync
.Linf_out_sync:
    add esp, 72
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret
.size asmgz_inflate, .-asmgz_inflate
# -----| update zlib Adler-32 for bytes produced since the saved start
# Called only from asmgz_inflate with ebx = state and the saved start at [esp + 28].
.Ladler_sync:
    mov edx, dword ptr [ebx + I_OUTPTR]
    sub edx, dword ptr [esp + 32]
    jz .Ladler_sync_done
    mov eax, dword ptr [esp + 32]
    push edx
    push eax
    push dword ptr [ebx + I_CRC]
    call asmgz_adler32_update
    add esp, 12
    mov dword ptr [ebx + I_CRC], eax
    mov eax, dword ptr [ebx + I_OUTPTR]
    mov dword ptr [esp + 32], eax
.Ladler_sync_done:
    ret

.globl asmgz_inflate_jt
.hidden asmgz_inflate_jt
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

.section .note.GNU-stack,"",@progbits
