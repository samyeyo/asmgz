# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/i686/macros.inc"

# -----| deflate state offsets
.equ D_PHASE,        0
.equ D_FINISHING,    4
.equ D_OCNT,         8
.equ D_CRC,          12
.equ D_TOTAL_IN,     16
.equ D_BUF_LEN,      20
.equ D_POS,          24
.equ D_BLOCK_FINAL,  28
.equ D_HDR_IDX,      32
.equ D_HIST_LEN,     D_HDR_IDX
.equ D_TR_IDX,       36
.equ D_MATCH_DIST,   40
.equ D_CRC_OPT,      44
.equ D_AUX,          48
.equ D_AUX2,         52
.equ D_AUX3,         56
.equ D_LEVEL,        60
.equ D_OBITS,        64
.equ D_INPTR,        72
.equ D_INLEFT,       76
.equ D_OUTPTR,       80
.equ D_OUTLEFT,      84
.equ D_WINDOW,       88
.equ D_HEAD,         65624
.equ D_HEAD_COUNT,   4096

# -----| dynamic-Huffman state offsets
.equ D_DYN_LIT_COUNT,        73816
.equ D_DYN_DIST_COUNT,        74388
.equ D_DYN_CL_COUNT,          74448
.equ D_DYN_LIT_LENS,          74486
.equ D_DYN_DIST_LENS,          74772
.equ D_DYN_CL_LENS,            74802
.equ D_DYN_LIT_CODES,          74822
.equ D_DYN_DIST_CODES,         75394
.equ D_DYN_CL_CODES,           75454
.equ D_DYN_RLE,        75492
.equ D_DYN_RLE_LEN,    76124
.equ D_DYN_HLIT,       76128
.equ D_DYN_HDIST,      76132
.equ D_DYN_HCLEN,      76136
.equ D_DYN_IDX,        76140
.equ D_DYN_RLE_POS,    76144
.equ D_DYN_TOKENS,     76148
.equ D_FORMAT,        207220

# -----| stream formats
.equ FMT_GZIP,        0
.equ FMT_ZLIB,        1
.equ FMT_RAW,         2

# -----| deflate phases
.equ DF_HEAD,         0
.equ DF_FILL,         1
.equ DF_BLOCK,        2
.equ DF_ST_HDR,       3
.equ DF_ST_COPY,      4
.equ DF_PAD,          5
.equ DF_TRAILER,      6
.equ DF_NEXT,         7
.equ DF_DONE,         8
.equ DF_DYN_HDR,      9
.equ DF_DYN_CL,       10
.equ DF_DYN_RLE,      11
.equ DF_DYN_TOK,      12
.equ DF_DYN_EOB,      13

# -----| sliding-history limits
.equ DEFLATE_HISTORY,     32768
.equ DEFLATE_SEGMENT,     32767
# The token cache holds 131072 bytes. Tokens use the first 98304 bytes and the
# last 32768 bytes hold a 16384-entry hash-chain ring for the recent 16 KiB of
# window history. One full segment adds at most 65534 token bytes.
.equ DEFLATE_CHAIN_SIZE,  16384
.equ DEFLATE_CHAIN_MASK,  16383
.equ DEFLATE_CHAIN_BASE,  98304
.equ DEFLATE_TOKEN_FLUSH, 32770
# Search at most 16 chain entries. A first-byte mismatch on the first
# candidate limits the chain to 4 candidates in total. The search stops when
# the best match reaches the maximum match length for the position.
.equ DEFLATE_MAX_CHAIN,   16
.equ DEFLATE_CHAIN_GATE,  4
.equ DEFLATE_STORED_MAX,  65535
.equ D_DYN_CHAIN,         D_DYN_TOKENS + DEFLATE_CHAIN_BASE

.text
# -----| flush full bytes from the bit buffer
.type asmgz_def_flush, @function
asmgz_def_flush:
    push ebx
    push esi
    mov esi, dword ptr [edi + D_OUTPTR]
    mov ebx, dword ptr [edi + D_OUTLEFT]
    mov eax, dword ptr [edi + D_OBITS]
    mov edx, dword ptr [edi + D_OBITS + 4]
    mov ecx, dword ptr [edi + D_OCNT]
.Ldf_flush_loop:
    cmp ecx, 8
    jb .Ldf_flush_done
    test ebx, ebx
    jz .Ldf_flush_done
    mov byte ptr [esi], al
    inc esi
    dec ebx
    shrd eax, edx, 8
    shr edx, 8
    sub ecx, 8
    jmp .Ldf_flush_loop
.Ldf_flush_done:
    mov dword ptr [edi + D_OUTPTR], esi
    mov dword ptr [edi + D_OUTLEFT], ebx
    mov dword ptr [edi + D_OBITS], eax
    mov dword ptr [edi + D_OBITS + 4], edx
    mov dword ptr [edi + D_OCNT], ecx
    pop esi
    pop ebx
    ret
.size asmgz_def_flush, .-asmgz_def_flush
# -----| append bits to the output bit buffer
.type asmgz_def_put, @function
asmgz_def_put:
    push ebx
    mov ebx, ecx
    mov ecx, dword ptr [edi + D_OCNT]
    cmp ecx, 32
    jae .Ldf_put_ge32
    test ecx, ecx
    jz .Ldf_put_or
    shld edx, eax, cl
    shl eax, cl
    jmp .Ldf_put_or
.Ldf_put_ge32:
    sub ecx, 32
    shl eax, cl
    mov edx, eax
    xor eax, eax
.Ldf_put_or:
    or dword ptr [edi + D_OBITS], eax
    or dword ptr [edi + D_OBITS + 4], edx
    add dword ptr [edi + D_OCNT], ebx
    pop ebx
    ret
.size asmgz_def_put, .-asmgz_def_put
# -----| map match length to symbol and extra bits
.type asmgz_len_code, @function
asmgz_len_code:
    cmp eax, 10
    ja .Llc_notshort
    add eax, 254
    xor edx, edx
    xor ecx, ecx
    ret
.Llc_notshort:
    cmp eax, 258
    jne .Llc_mid
    mov eax, 285
    xor edx, edx
    xor ecx, ecx
    ret
.Llc_mid:
    push esi
    sub eax, 11
    lea esi, [eax + 8]
    bsr ecx, esi
    sub ecx, 2
    mov esi, 4
    shl esi, cl
    sub esi, 8
    sub eax, esi
    mov esi, eax
    shr eax, cl
    mov edx, ecx
    shl edx, 2
    add edx, 261
    add edx, eax
    mov eax, edx
    mov edx, 1
    shl edx, cl
    dec edx
    and edx, esi
    pop esi
    ret
.size asmgz_len_code, .-asmgz_len_code
# -----| map match distance to symbol and extra bits
.type asmgz_dist_code, @function
asmgz_dist_code:
    cmp eax, 4
    ja .Ldc_gt4
    dec eax
    xor edx, edx
    xor ecx, ecx
    ret
.Ldc_gt4:
    push esi
    mov esi, eax
    dec eax
    bsr ecx, eax
    dec ecx
    mov edx, 2
    shl edx, cl
    inc edx
    mov eax, esi
    sub eax, edx
    mov esi, eax
    shr eax, cl
    mov edx, ecx
    shl edx, 1
    add edx, 2
    add edx, eax
    mov eax, edx
    mov edx, 1
    shl edx, cl
    dec edx
    and edx, esi
    pop esi
    ret
.size asmgz_dist_code, .-asmgz_dist_code
# -----| estimate the bit cost of a stored block
.type asmgz_dyn_stored_cost, @function
asmgz_dyn_stored_cost:
    mov ecx, dword ptr [edi + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    mov edx, dword ptr [edi + D_POS]
    shl edx, 3
    lea edx, [edx + ecx + 35]
    ret
.size asmgz_dyn_stored_cost, .-asmgz_dyn_stored_cost
# -----| build length-limited Huffman code lengths
.type asmgz_dyn_make_lens, @function
asmgz_dyn_make_lens:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 4160
    mov ebp, edi
    mov dword ptr [esp + 4040], esi
    mov dword ptr [esp + 4044], edx
    mov dword ptr [esp + 4048], ecx
    mov edi, ecx
    mov ecx, esi
    xor eax, eax
    rep stosb
    mov dword ptr [esp + 4052], 0
    xor ebx, ebx
.Ldml_init:
    cmp ebx, dword ptr [esp + 4040]
    jae .Ldml_init_done
    movzx eax, word ptr [ebp + ebx*2]
    test eax, eax
    jz .Ldml_init_zero
    mov dword ptr [esp + ebx*4], eax
    mov word ptr [esp + ebx*2 + 2288], 0xffff
    mov ecx, dword ptr [esp + 4052]
    mov word ptr [esp + ecx*2 + 3432], bx
    inc dword ptr [esp + 4052]
    jmp .Ldml_init_next
.Ldml_init_zero:
    mov dword ptr [esp + ebx*4], 0
    mov word ptr [esp + ebx*2 + 2288], 0xfffe
.Ldml_init_next:
    inc ebx
    jmp .Ldml_init
.Ldml_init_done:
    cmp dword ptr [esp + 4052], 0
    je .Ldml_ret_zero
    cmp dword ptr [esp + 4052], 1
    je .Ldml_single
    xor ebx, ebx
.Ldml_sort_outer:
    cmp ebx, dword ptr [esp + 4052]
    jae .Ldml_tree_start
    movzx eax, word ptr [esp + ebx*2 + 3432]
    movzx edx, word ptr [ebp + eax*2]
    mov ecx, ebx
.Ldml_sort_inner:
    test ecx, ecx
    jz .Ldml_sort_place
    movzx esi, word ptr [esp + ecx*2 + 3430]
    movzx edi, word ptr [ebp + esi*2]
    cmp edi, edx
    jbe .Ldml_sort_place
    mov word ptr [esp + ecx*2 + 3432], si
    dec ecx
    jmp .Ldml_sort_inner
.Ldml_sort_place:
    mov word ptr [esp + ecx*2 + 3432], ax
    inc ebx
    jmp .Ldml_sort_outer
.Ldml_tree_start:
    mov dword ptr [esp + 4056], 0
    mov eax, dword ptr [esp + 4040]
    mov dword ptr [esp + 4060], eax
    mov dword ptr [esp + 4064], eax
    mov eax, dword ptr [esp + 4052]
    dec eax
    mov dword ptr [esp + 4068], eax
.Ldml_merge:
    cmp dword ptr [esp + 4068], 0
    je .Ldml_tree_done
    mov ecx, -1
    mov eax, dword ptr [esp + 4056]
    cmp eax, dword ptr [esp + 4052]
    jae .Ldml_p1_intchk
    movzx eax, word ptr [esp + eax*2 + 3432]
    movzx ecx, word ptr [ebp + eax*2]
.Ldml_p1_intchk:
    mov edx, -1
    mov esi, dword ptr [esp + 4060]
    cmp esi, dword ptr [esp + 4064]
    jae .Ldml_p1_choose
    mov edx, dword ptr [esp + esi*4]
.Ldml_p1_choose:
    cmp ecx, edx
    ja .Ldml_p1_take_int
    mov ebx, eax
    mov edi, ecx
    inc dword ptr [esp + 4056]
    jmp .Ldml_p1_done
.Ldml_p1_take_int:
    mov ebx, esi
    mov edi, edx
    inc dword ptr [esp + 4060]
.Ldml_p1_done:
    mov ecx, -1
    mov eax, dword ptr [esp + 4056]
    cmp eax, dword ptr [esp + 4052]
    jae .Ldml_p2_intchk
    movzx eax, word ptr [esp + eax*2 + 3432]
    movzx ecx, word ptr [ebp + eax*2]
.Ldml_p2_intchk:
    mov edx, -1
    mov esi, dword ptr [esp + 4060]
    cmp esi, dword ptr [esp + 4064]
    jae .Ldml_p2_choose
    mov edx, dword ptr [esp + esi*4]
.Ldml_p2_choose:
    cmp ecx, edx
    ja .Ldml_p2_take_int
    mov esi, eax
    mov edx, ecx
    inc dword ptr [esp + 4056]
    jmp .Ldml_p2_done
.Ldml_p2_take_int:
    mov esi, dword ptr [esp + 4060]
    inc dword ptr [esp + 4060]
.Ldml_p2_done:
    mov eax, edi
    add eax, edx
    mov ecx, dword ptr [esp + 4064]
    mov dword ptr [esp + ecx*4], eax
    mov word ptr [esp + ecx*2 + 2288], 0xffff
    mov edx, ecx
    mov word ptr [esp + ebx*2 + 2288], dx
    mov word ptr [esp + esi*2 + 2288], dx
    inc dword ptr [esp + 4064]
    dec dword ptr [esp + 4068]
    jmp .Ldml_merge
.Ldml_tree_done:
    lea edi, [esp + 4004]
    xor eax, eax
    mov ecx, 8
    rep stosd
    xor ebx, ebx
.Ldml_depth_loop:
    cmp ebx, dword ptr [esp + 4040]
    jae .Ldml_depth_done
    cmp word ptr [esp + ebx*2 + 2288], 0xfffe
    je .Ldml_depth_next
    xor edx, edx
    mov eax, ebx
.Ldml_parent:
    movzx ecx, word ptr [esp + eax*2 + 2288]
    cmp ecx, 0xffff
    je .Ldml_depth_got
    inc edx
    mov eax, ecx
    jmp .Ldml_parent
.Ldml_depth_got:
    cmp edx, dword ptr [esp + 4044]
    jbe .Ldml_no_clamp
    mov edx, dword ptr [esp + 4044]
.Ldml_no_clamp:
    inc word ptr [esp + edx*2 + 4004]
.Ldml_depth_next:
    inc ebx
    jmp .Ldml_depth_loop
.Ldml_depth_done:
    mov ecx, dword ptr [esp + 4044]
    mov ebx, 1
    shl ebx, cl
    xor esi, esi
    mov edi, 1
.Ldml_kraft:
    cmp edi, dword ptr [esp + 4044]
    ja .Ldml_kraft_done
    movzx eax, word ptr [esp + edi*2 + 4004]
    mov ecx, dword ptr [esp + 4044]
    sub ecx, edi
    shl eax, cl
    add esi, eax
    inc edi
    jmp .Ldml_kraft
.Ldml_kraft_done:
    sub esi, ebx
    jle .Ldml_assign_start
.Ldml_fix:
    mov ecx, dword ptr [esp + 4044]
    dec ecx
.Ldml_find_bits:
    cmp ecx, 1
    jl .Ldml_bad
    cmp word ptr [esp + ecx*2 + 4004], 0
    jne .Ldml_found_bits
    dec ecx
    jmp .Ldml_find_bits
.Ldml_found_bits:
    dec word ptr [esp + ecx*2 + 4004]
    add word ptr [esp + ecx*2 + 4006], 2
    mov edi, dword ptr [esp + 4044]
    dec word ptr [esp + edi*2 + 4004]
    dec esi
    jg .Ldml_fix
.Ldml_assign_start:
    xor ebx, ebx
    mov ecx, dword ptr [esp + 4044]
.Ldml_assign_bits:
    test ecx, ecx
    jz .Ldml_assign_done
    movzx edx, word ptr [esp + ecx*2 + 4004]
    test edx, edx
    jz .Ldml_next_bits
.Ldml_assign_one:
    movzx eax, word ptr [esp + ebx*2 + 3432]
    mov esi, dword ptr [esp + 4048]
    mov byte ptr [esi + eax], cl
    inc ebx
    dec edx
    jnz .Ldml_assign_one
.Ldml_next_bits:
    dec ecx
    jmp .Ldml_assign_bits
.Ldml_assign_done:
    mov eax, dword ptr [esp + 4052]
    jmp .Ldml_ret
.Ldml_single:
    movzx eax, word ptr [esp + 3432]
    mov esi, dword ptr [esp + 4048]
    mov byte ptr [esi + eax], 1
    mov eax, 1
    jmp .Ldml_ret
.Ldml_ret_zero:
    xor eax, eax
    jmp .Ldml_ret
.Ldml_bad:
    mov eax, -1
.Ldml_ret:
    add esp, 4160
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_dyn_make_lens, .-asmgz_dyn_make_lens
# -----| build canonical Huffman codes
.type asmgz_dyn_build_codes, @function
asmgz_dyn_build_codes:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 80
    mov dword ptr [esp + 64], edi
    mov dword ptr [esp + 68], esi
    mov dword ptr [esp + 72], edx
    xor eax, eax
    mov ecx, 16
    lea edi, [esp]
    rep stosd
    mov ebp, dword ptr [esp + 64]
    xor ebx, ebx
.Ldbc_count:
    cmp ebx, dword ptr [esp + 72]
    jae .Ldbc_count_done
    movzx eax, byte ptr [ebp + ebx]
    test eax, eax
    jz .Ldbc_count_next
    inc word ptr [esp + eax*2]
.Ldbc_count_next:
    inc ebx
    jmp .Ldbc_count
.Ldbc_count_done:
    xor eax, eax
    mov ecx, 1
.Ldbc_next:
    cmp ecx, 15
    ja .Ldbc_next_done
    movzx edx, word ptr [esp + ecx*2 - 2]
    add eax, edx
    shl eax, 1
    mov word ptr [esp + 32 + ecx*2], ax
    inc ecx
    jmp .Ldbc_next
.Ldbc_next_done:
    xor ebx, ebx
    LOAD_ADDR ebp, asmgz_rev4
.Ldbc_sym:
    cmp ebx, dword ptr [esp + 72]
    jae .Ldbc_done
    mov esi, dword ptr [esp + 64]
    movzx ecx, byte ptr [esi + ebx]
    test ecx, ecx
    jz .Ldbc_sym_next
    movzx eax, word ptr [esp + 32 + ecx*2]
    lea edx, [eax + 1]
    mov word ptr [esp + 32 + ecx*2], dx
    movzx esi, al
    mov edi, esi
    and edi, 0x0f
    shr esi, 4
    movzx esi, byte ptr [ebp + esi]
    movzx edi, byte ptr [ebp + edi]
    shl edi, 4
    or edi, esi
    shr eax, 8
    mov esi, eax
    and esi, 0x0f
    shr eax, 4
    movzx eax, byte ptr [ebp + eax]
    movzx esi, byte ptr [ebp + esi]
    shl esi, 4
    or eax, esi
    shl edi, 8
    or edi, eax
    neg ecx
    add ecx, 16
    mov edx, edi
    shr edx, cl
    mov esi, dword ptr [esp + 68]
    mov word ptr [esi + ebx*2], dx
.Ldbc_sym_next:
    inc ebx
    jmp .Ldbc_sym
.Ldbc_done:
    add esp, 80
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_dyn_build_codes, .-asmgz_dyn_build_codes
# -----| clear per-block token state and symbol counts
.type asmgz_dyn_clear_block, @function
asmgz_dyn_clear_block:
    push edi
    mov dword ptr [edi + D_POS], 0
    mov dword ptr [edi + D_AUX], 0
    mov dword ptr [edi + D_AUX3], 0
    mov dword ptr [edi + D_BLOCK_FINAL], 0
    lea edi, [edi + D_DYN_LIT_COUNT]
    xor eax, eax
    mov ecx, 335
    rep stosw
    pop edi
    ret
.size asmgz_dyn_clear_block, .-asmgz_dyn_clear_block
# -----| keep the last 32 KiB of window history and fix hash positions
.type asmgz_dyn_shift, @function
asmgz_dyn_shift:
    push ebx
    push ebp
    push esi
    push edi
    mov ebx, edi
    mov eax, dword ptr [ebx + D_BUF_LEN]
    cmp eax, DEFLATE_HISTORY
    jbe .Lsh_keep
    lea ebp, [eax - DEFLATE_HISTORY]
    lea esi, [ebx + ebp + D_WINDOW]
    lea edi, [ebx + D_WINDOW]
    mov ecx, DEFLATE_HISTORY
    rep movsb
    lea edi, [ebx + D_HEAD]
    xor ecx, ecx
.Lsh_loop:
    movzx eax, word ptr [edi + ecx*2]
    cmp eax, 0xffff
    je .Lsh_next
    cmp eax, ebp
    jb .Lsh_drop
    sub eax, ebp
    mov word ptr [edi + ecx*2], ax
    jmp .Lsh_next
.Lsh_drop:
    mov word ptr [edi + ecx*2], 0xffff
.Lsh_next:
    inc ecx
    cmp ecx, D_HEAD_COUNT
    jb .Lsh_loop
    mov eax, DEFLATE_HISTORY
.Lsh_keep:
    mov dword ptr [ebx + D_HIST_LEN], eax
    mov dword ptr [ebx + D_BUF_LEN], eax
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_dyn_shift, .-asmgz_dyn_shift
# -----| tokenize one input segment into packed tokens
.type asmgz_dyn_tokenize, @function
asmgz_dyn_tokenize:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 128
    mov ebx, edi
    mov eax, dword ptr [ebx + D_LEVEL]
    dec eax
    cmp eax, 8
    jbe .Ldp_level_ok
    mov eax, 8
.Ldp_level_ok:
    LOAD_ADDR edx, asmgz_level_maxlen
    movzx ebp, word ptr [edx + eax*2]
    mov eax, dword ptr [ebx + D_AUX3]
    mov dword ptr [esp + 8], eax
    mov eax, dword ptr [ebx + D_HIST_LEN]
    mov dword ptr [esp + 4], eax
    mov eax, dword ptr [ebx + D_MATCH_DIST]
    mov dword ptr [esp + 16], eax
    mov eax, dword ptr [ebx + D_BUF_LEN]
    mov dword ptr [esp + 12], eax
    # Clear the hash head table and rebuild it, plus the chain ring, from the
    # 32 KiB history. The window shift does not need to adjust these again.
    lea edi, [ebx + D_HEAD]
    mov eax, 0xffff
    mov ecx, D_HEAD_COUNT
.Ldp_clear_head:
    mov word ptr [edi], ax
    add edi, 2
    dec ecx
    jnz .Ldp_clear_head
    cmp dword ptr [esp + 4], 0
    je .Ldp_rebuild_done
    xor ecx, ecx
.Ldp_rebuild_loop:
    mov edx, dword ptr [ebx + ecx + D_WINDOW]
    imul edx, edx, 0x85ebca6b
    shr edx, 20
    movzx eax, word ptr [ebx + edx*2 + D_HEAD]
    mov word ptr [ebx + edx*2 + D_HEAD], cx
    mov esi, ecx
    and esi, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + esi*2 + D_DYN_CHAIN], ax
    inc ecx
    cmp ecx, dword ptr [esp + 4]
    jb .Ldp_rebuild_loop
.Ldp_rebuild_done:
    cmp dword ptr [esp + 12], 3
    jb .Ldp_tail_start
    sub dword ptr [esp + 12], 2
.Ldp_count_loop:
    mov eax, dword ptr [esp + 4]
    cmp eax, dword ptr [esp + 12]
    jae .Ldp_count_tail
    # Hash the current 4 bytes and insert the current position.
    lea edi, [ebx + eax + D_WINDOW]
    mov edx, dword ptr [edi]
    imul edx, edx, 0x85ebca6b
    shr edx, 20
    movzx ecx, word ptr [ebx + edx*2 + D_HEAD]
    mov esi, dword ptr [esp + 4]
    mov word ptr [ebx + edx*2 + D_HEAD], si
    mov eax, esi
    and eax, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + eax*2 + D_DYN_CHAIN], cx
    # Longest match that fits in this segment and the level limit.
    mov eax, dword ptr [esp + 12]
    sub eax, dword ptr [esp + 4]
    add eax, 2
    cmp eax, 258
    jbe .Ldp_max_ok
    mov eax, 258
.Ldp_max_ok:
    cmp eax, ebp
    cmova eax, ebp
    mov dword ptr [esp + 20], eax
    # A repeated last distance is checked directly.
    mov edx, dword ptr [esp + 16]
    test edx, edx
    jz .Ldp_chain_start
    mov eax, dword ptr [esp + 4]
    cmp eax, edx
    jb .Ldp_chain_start
    mov esi, eax
    sub esi, edx
    mov eax, dword ptr [ebx + esi + D_WINDOW]
    cmp eax, dword ptr [edi]
    jne .Ldp_chain_start
    mov ecx, esi
    mov dword ptr [esp + 24], 2
    mov dword ptr [esp + 28], 0
    lea esi, [ebx + ecx + D_WINDOW]
    xor edx, edx
.Ldp_rep_cmp:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_rep_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jae .Ldp_rep_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_rep_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jb .Ldp_rep_cmp
    jmp .Ldp_rep_cmp_done
.Ldp_rep_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
.Ldp_rep_cmp_done:
    mov eax, edx
    cmp eax, dword ptr [esp + 20]
    jbe .Ldp_rep_len_ok
    mov eax, dword ptr [esp + 20]
.Ldp_rep_len_ok:
    mov dword ptr [esp + 24], eax
    mov eax, dword ptr [esp + 16]
    mov dword ptr [esp + 28], eax
    jmp .Ldp_after_match_found
.Ldp_chain_start:
    mov dword ptr [esp + 24], 2
    mov dword ptr [esp + 28], 0
    mov dword ptr [esp + 36], DEFLATE_MAX_CHAIN
.Ldp_chain_loop:
    cmp ecx, 0xffff
    je .Ldp_chain_done
    cmp dword ptr [esp + 36], 0
    je .Ldp_chain_done
    mov eax, dword ptr [esp + 4]
    sub eax, ecx
    jbe .Ldp_chain_done
    cmp eax, 32768
    ja .Ldp_chain_done
    lea esi, [ebx + ecx + D_WINDOW]
    mov al, byte ptr [esi]
    cmp al, byte ptr [edi]
    je .Ldp_chain_cmp
    cmp dword ptr [esp + 36], DEFLATE_MAX_CHAIN
    jne .Ldp_chain_next
    mov dword ptr [esp + 36], DEFLATE_CHAIN_GATE
    jmp .Ldp_chain_next
.Ldp_chain_cmp:
    xor edx, edx
.Ldp_cmp4:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jae .Ldp_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jb .Ldp_cmp4
    jmp .Ldp_cmp_done
.Ldp_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
.Ldp_cmp_done:
    mov eax, edx
    cmp eax, dword ptr [esp + 20]
    jbe .Ldp_len_ok
    mov eax, dword ptr [esp + 20]
.Ldp_len_ok:
    cmp eax, dword ptr [esp + 24]
    jbe .Ldp_chain_next
    mov dword ptr [esp + 24], eax
    mov edx, dword ptr [esp + 4]
    sub edx, ecx
    mov dword ptr [esp + 28], edx
    cmp eax, dword ptr [esp + 20]
    jae .Ldp_chain_done
.Ldp_chain_next:
    dec dword ptr [esp + 36]
    mov eax, dword ptr [esp + 4]
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae .Ldp_chain_done
    mov edx, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [ebx + eax*2 + D_DYN_CHAIN]
    cmp ecx, edx
    jae .Ldp_chain_done
    jmp .Ldp_chain_loop
.Ldp_chain_done:
    cmp dword ptr [esp + 28], 0
    je .Ldp_count_lit
.Ldp_after_match_found:
    # Lazy check at the next position when the match can still grow.
    mov eax, dword ptr [esp + 24]
    cmp eax, dword ptr [esp + 20]
    jae .Ldp_emit_match
    mov edx, dword ptr [esp + 4]
    inc edx
    cmp edx, dword ptr [esp + 12]
    jae .Ldp_emit_match
    mov eax, dword ptr [esp + 24]
    mov dword ptr [esp + 40], eax
    mov eax, dword ptr [esp + 28]
    mov dword ptr [esp + 44], eax
    mov eax, dword ptr [esp + 12]
    sub eax, dword ptr [esp + 4]
    add eax, 1
    cmp eax, 258
    jbe .Ldp_lazy_max_ok
    mov eax, 258
.Ldp_lazy_max_ok:
    cmp eax, ebp
    cmova eax, ebp
    mov dword ptr [esp + 20], eax
    lea edi, [ebx + edx + D_WINDOW]
    mov eax, dword ptr [edi]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx ecx, word ptr [ebx + eax*2 + D_HEAD]
    mov eax, dword ptr [esp + 40]
    mov dword ptr [esp + 24], eax
    mov dword ptr [esp + 28], 0
    mov dword ptr [esp + 36], DEFLATE_MAX_CHAIN
.Ldp_lazy_loop:
    cmp ecx, 0xffff
    je .Ldp_lazy_done
    cmp dword ptr [esp + 36], 0
    je .Ldp_lazy_done
    mov edx, dword ptr [esp + 4]
    inc edx
    mov eax, edx
    sub eax, ecx
    jbe .Ldp_lazy_done
    cmp eax, 32768
    ja .Ldp_lazy_done
    lea esi, [ebx + ecx + D_WINDOW]
    mov al, byte ptr [esi]
    cmp al, byte ptr [edi]
    je .Ldp_lazy_cmp
    cmp dword ptr [esp + 36], DEFLATE_MAX_CHAIN
    jne .Ldp_lazy_next
    mov dword ptr [esp + 36], DEFLATE_CHAIN_GATE
    jmp .Ldp_lazy_next
.Ldp_lazy_cmp:
    xor edx, edx
.Ldp_lazy_cmp4:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_lazy_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jae .Ldp_lazy_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz .Ldp_lazy_diff
    add edx, 4
    cmp edx, dword ptr [esp + 20]
    jb .Ldp_lazy_cmp4
    jmp .Ldp_lazy_cmp_done
.Ldp_lazy_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
.Ldp_lazy_cmp_done:
    mov eax, edx
    cmp eax, dword ptr [esp + 20]
    jbe .Ldp_lazy_len_ok
    mov eax, dword ptr [esp + 20]
.Ldp_lazy_len_ok:
    cmp eax, dword ptr [esp + 24]
    jbe .Ldp_lazy_next
    mov dword ptr [esp + 24], eax
    mov edx, dword ptr [esp + 4]
    inc edx
    sub edx, ecx
    mov dword ptr [esp + 28], edx
    cmp eax, dword ptr [esp + 20]
    jae .Ldp_lazy_done
.Ldp_lazy_next:
    dec dword ptr [esp + 36]
    mov edx, dword ptr [esp + 4]
    inc edx
    mov eax, edx
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae .Ldp_lazy_done
    mov esi, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [ebx + eax*2 + D_DYN_CHAIN]
    cmp ecx, esi
    jae .Ldp_lazy_done
    jmp .Ldp_lazy_loop
.Ldp_lazy_done:
    mov eax, dword ptr [esp + 24]
    cmp eax, dword ptr [esp + 40]
    ja .Ldp_count_lit
    mov eax, dword ptr [esp + 40]
    mov dword ptr [esp + 24], eax
    mov eax, dword ptr [esp + 44]
    mov dword ptr [esp + 28], eax
.Ldp_emit_match:
    mov eax, dword ptr [esp + 28]
    mov dword ptr [esp + 16], eax
    mov dword ptr [ebx + D_AUX], 1
    mov edx, dword ptr [esp + 24]
    mov eax, edx
    or eax, 0x8000
    mov edi, dword ptr [esp + 8]
    mov word ptr [ebx + edi + D_DYN_TOKENS], ax
    mov eax, dword ptr [esp + 28]
    mov word ptr [ebx + edi + D_DYN_TOKENS + 2], ax
    add dword ptr [esp + 8], 4
    # Insert interior positions for short matches only.
    mov eax, dword ptr [esp + 24]
    cmp eax, 32
    ja .Ldp_ins_done
    mov ecx, dword ptr [esp + 4]
    inc ecx
    mov edx, dword ptr [esp + 24]
    add edx, dword ptr [esp + 4]
    mov esi, dword ptr [ebx + D_BUF_LEN]
    sub esi, 3
    cmp edx, esi
    cmova edx, esi
    lea esi, [ebx + D_WINDOW]
    cmp ecx, edx
    jae .Ldp_ins_done
.Ldp_emit_hash_loop:
    mov eax, dword ptr [esi + ecx]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx edi, word ptr [ebx + eax*2 + D_HEAD]
    mov word ptr [ebx + eax*2 + D_HEAD], cx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + eax*2 + D_DYN_CHAIN], di
    inc ecx
    cmp ecx, edx
    jb .Ldp_emit_hash_loop
.Ldp_ins_done:
    mov eax, dword ptr [esp + 24]
    add dword ptr [esp + 4], eax
    call asmgz_len_code
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov eax, dword ptr [esp + 28]
    call asmgz_dist_code
    inc word ptr [ebx + eax*2 + D_DYN_DIST_COUNT]
    jmp .Ldp_count_loop
.Ldp_count_lit:
    mov eax, dword ptr [esp + 4]
    movzx eax, byte ptr [ebx + eax + D_WINDOW]
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov edi, dword ptr [esp + 8]
    mov word ptr [ebx + edi + D_DYN_TOKENS], ax
    add dword ptr [esp + 8], 2
    inc dword ptr [esp + 4]
    jmp .Ldp_count_loop
.Ldp_count_tail:
    mov eax, dword ptr [ebx + D_BUF_LEN]
    mov dword ptr [esp + 12], eax
.Ldp_tail_start:
    mov edx, dword ptr [esp + 4]
    cmp edx, dword ptr [esp + 12]
    jae .Ldp_count_done
.Ldp_tail_lit:
    movzx eax, byte ptr [ebx + edx + D_WINDOW]
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov esi, dword ptr [esp + 8]
    mov word ptr [ebx + esi + D_DYN_TOKENS], ax
    add dword ptr [esp + 8], 2
    inc edx
    cmp edx, dword ptr [esp + 12]
    jb .Ldp_tail_lit
    mov dword ptr [esp + 4], edx
.Ldp_count_done:
    mov eax, dword ptr [esp + 8]
    mov dword ptr [ebx + D_AUX3], eax
    mov eax, dword ptr [esp + 16]
    mov dword ptr [ebx + D_MATCH_DIST], eax
    add esp, 128
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_dyn_tokenize, .-asmgz_dyn_tokenize
# -----| build trees for the accumulated tokens and choose coding
.type asmgz_dyn_finish, @function
asmgz_dyn_finish:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 128
    mov ebx, edi
    inc word ptr [ebx + D_DYN_LIT_COUNT + 512]
    lea edi, [ebx + D_DYN_LIT_COUNT]
    mov esi, 286
    mov edx, 15
    lea ecx, [ebx + D_DYN_LIT_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl .Ldp_fallback
    lea edi, [ebx + D_DYN_DIST_COUNT]
    mov esi, 30
    mov edx, 15
    lea ecx, [ebx + D_DYN_DIST_LENS]
    call asmgz_dyn_make_lens
    test eax, eax
    js .Ldp_fallback
    lea edi, [ebx + D_DYN_LIT_LENS]
    lea esi, [ebx + D_DYN_LIT_CODES]
    mov edx, 286
    call asmgz_dyn_build_codes
    lea edi, [ebx + D_DYN_DIST_LENS]
    lea esi, [ebx + D_DYN_DIST_CODES]
    mov edx, 30
    call asmgz_dyn_build_codes
    mov ecx, 285
.Ldp_hlit_loop:
    cmp ecx, 257
    jb .Ldp_hlit_min
    cmp byte ptr [ebx + ecx + D_DYN_LIT_LENS], 0
    jne .Ldp_hlit_found
    dec ecx
    jmp .Ldp_hlit_loop
.Ldp_hlit_min:
    mov ecx, 256
.Ldp_hlit_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HLIT], ecx
    mov ecx, 29
.Ldp_hdist_loop:
    cmp ecx, 0
    jl .Ldp_hdist_min
    cmp byte ptr [ebx + ecx + D_DYN_DIST_LENS], 0
    jne .Ldp_hdist_found
    dec ecx
    jmp .Ldp_hdist_loop
.Ldp_hdist_min:
    mov ecx, 0
.Ldp_hdist_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HDIST], ecx
    mov ecx, dword ptr [ebx + D_DYN_HLIT]
    mov dword ptr [esp + 24], ecx
    add ecx, dword ptr [ebx + D_DYN_HDIST]
    mov dword ptr [esp + 28], ecx
    mov dword ptr [esp + 32], 0
    mov dword ptr [esp + 36], 0
.Ldp_rle_outer:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae .Ldp_rle_done
    cmp eax, dword ptr [esp + 24]
    jae .Ldp_rle_getd1
    movzx eax, byte ptr [ebx + eax + D_DYN_LIT_LENS]
    jmp .Ldp_rle_got1
.Ldp_rle_getd1:
    sub eax, dword ptr [esp + 24]
    movzx eax, byte ptr [ebx + eax + D_DYN_DIST_LENS]
.Ldp_rle_got1:
    mov dword ptr [esp + 44], eax
    mov dword ptr [esp + 40], 1
    inc dword ptr [esp + 32]
.Ldp_rle_count:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae .Ldp_rle_count_done
    cmp eax, dword ptr [esp + 24]
    jae .Ldp_rle_getd2
    movzx eax, byte ptr [ebx + eax + D_DYN_LIT_LENS]
    jmp .Ldp_rle_got2
.Ldp_rle_getd2:
    sub eax, dword ptr [esp + 24]
    movzx eax, byte ptr [ebx + eax + D_DYN_DIST_LENS]
.Ldp_rle_got2:
    cmp eax, dword ptr [esp + 44]
    jne .Ldp_rle_count_done
    inc dword ptr [esp + 40]
    inc dword ptr [esp + 32]
    jmp .Ldp_rle_count
.Ldp_rle_count_done:
    cmp dword ptr [esp + 44], 0
    jne .Ldp_rle_nonzero
.Ldp_rle_z18_loop:
    cmp dword ptr [esp + 40], 11
    jb .Ldp_rle_z17_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 138
    jbe .Ldp_rle_z18_n
    mov ecx, 138
.Ldp_rle_z18_n:
    mov edx, ecx
    sub edx, 11
    shl edx, 8
    or edx, 18
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp .Ldp_rle_z18_loop
.Ldp_rle_z17_loop:
    cmp dword ptr [esp + 40], 3
    jb .Ldp_rle_zlit_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 10
    jbe .Ldp_rle_z17_n
    mov ecx, 10
.Ldp_rle_z17_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 17
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp .Ldp_rle_z17_loop
.Ldp_rle_zlit_loop:
    cmp dword ptr [esp + 40], 0
    jz .Ldp_rle_outer
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], 0
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
    jmp .Ldp_rle_zlit_loop
.Ldp_rle_nonzero:
    mov eax, dword ptr [esp + 36]
    mov edx, dword ptr [esp + 44]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
.Ldp_rle_n16_loop:
    cmp dword ptr [esp + 40], 3
    jb .Ldp_rle_nlit_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 6
    jbe .Ldp_rle_n16_n
    mov ecx, 6
.Ldp_rle_n16_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 16
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp .Ldp_rle_n16_loop
.Ldp_rle_nlit_loop:
    cmp dword ptr [esp + 40], 0
    jz .Ldp_rle_outer
    mov eax, dword ptr [esp + 36]
    mov edx, dword ptr [esp + 44]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
    jmp .Ldp_rle_nlit_loop
.Ldp_rle_done:
    mov eax, dword ptr [esp + 36]
    mov dword ptr [ebx + D_DYN_RLE_LEN], eax
    lea edi, [ebx + D_DYN_CL_COUNT]
    xor eax, eax
    mov ecx, 19
    rep stosw
    xor ecx, ecx
.Ldp_cl_count_loop:
    cmp ecx, dword ptr [ebx + D_DYN_RLE_LEN]
    jae .Ldp_cl_count_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_RLE]
    and eax, 0xff
    inc word ptr [ebx + eax*2 + D_DYN_CL_COUNT]
    inc ecx
    jmp .Ldp_cl_count_loop
.Ldp_cl_count_done:
    lea edi, [ebx + D_DYN_CL_COUNT]
    mov esi, 19
    mov edx, 7
    lea ecx, [ebx + D_DYN_CL_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl .Ldp_fallback
    lea edi, [ebx + D_DYN_CL_LENS]
    lea esi, [ebx + D_DYN_CL_CODES]
    mov edx, 19
    call asmgz_dyn_build_codes
    LOAD_ADDR esi, asmgz_cl_order
    mov ecx, 18
.Ldp_hclen_loop:
    cmp ecx, 3
    jbe .Ldp_hclen_min
    movzx eax, byte ptr [esi + ecx]
    cmp byte ptr [ebx + eax + D_DYN_CL_LENS], 0
    jne .Ldp_hclen_found
    dec ecx
    jmp .Ldp_hclen_loop
.Ldp_hclen_min:
    mov ecx, 3
.Ldp_hclen_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HCLEN], ecx
    xor esi, esi
    xor ecx, ecx
.Ldp_wlit:
    cmp ecx, 286
    jae .Ldp_wlit_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_LIT_COUNT]
    test eax, eax
    jz .Ldp_wlit_next
    movzx edx, byte ptr [ebx + ecx + D_DYN_LIT_LENS]
    imul eax, edx
    add esi, eax
.Ldp_wlit_next:
    inc ecx
    jmp .Ldp_wlit
.Ldp_wlit_done:
    xor ecx, ecx
.Ldp_wdist:
    cmp ecx, 30
    jae .Ldp_wdist_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_DIST_COUNT]
    test eax, eax
    jz .Ldp_wdist_next
    movzx edx, byte ptr [ebx + ecx + D_DYN_DIST_LENS]
    imul eax, edx
    add esi, eax
.Ldp_wdist_next:
    inc ecx
    jmp .Ldp_wdist
.Ldp_wdist_done:
    mov eax, dword ptr [ebx + D_DYN_HCLEN]
    lea esi, [esi + eax*2]
    add esi, eax
    add esi, 17
    xor ecx, ecx
.Ldp_wrle:
    cmp ecx, dword ptr [ebx + D_DYN_RLE_LEN]
    jae .Ldp_wrle_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_RLE]
    mov edx, eax
    and edx, 0xff
    movzx eax, byte ptr [ebx + edx + D_DYN_CL_LENS]
    add esi, eax
    cmp edx, 16
    je .Ldp_wrle16
    cmp edx, 17
    je .Ldp_wrle17
    cmp edx, 18
    je .Ldp_wrle18
    jmp .Ldp_wrle_next
.Ldp_wrle16:
    add esi, 2
    jmp .Ldp_wrle_next
.Ldp_wrle17:
    add esi, 3
    jmp .Ldp_wrle_next
.Ldp_wrle18:
    add esi, 7
.Ldp_wrle_next:
    inc ecx
    jmp .Ldp_wrle
.Ldp_wrle_done:
    mov edi, ebx
    call asmgz_dyn_stored_cost
    # Matched stored blocks copy raw bytes from the 32 KiB window.
    cmp dword ptr [ebx + D_POS], DEFLATE_HISTORY
    jbe .Ldp_cost_check
    cmp dword ptr [ebx + D_POS], DEFLATE_STORED_MAX
    ja .Ldp_sel_dyn
    cmp dword ptr [ebx + D_AUX], 0
    jne .Ldp_sel_dyn
.Ldp_cost_check:
    cmp edx, esi
    jae .Ldp_sel_dyn
    mov eax, 1
    jmp .Ldp_ret
.Ldp_sel_dyn:
    mov eax, 2
    jmp .Ldp_ret
.Ldp_fallback:
    # Stored fallback can only copy from the window when the block fits.
    cmp dword ptr [ebx + D_POS], DEFLATE_HISTORY
    jbe .Ldp_fb_stored
    cmp dword ptr [ebx + D_POS], DEFLATE_STORED_MAX
    ja .Ldp_fb_bad
    cmp dword ptr [ebx + D_AUX], 0
    je .Ldp_fb_stored
.Ldp_fb_bad:
    mov eax, -1
    jmp .Ldp_ret
.Ldp_fb_stored:
    mov eax, 1
.Ldp_ret:
    add esp, 128
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_dyn_finish, .-asmgz_dyn_finish
.globl asmgz_deflate_init
# -----| initialise compressor state with the default level
.type asmgz_deflate_init, @function
asmgz_deflate_init:
    mov eax, dword ptr [esp + 4]
    push 0
    push 9
    push eax
    call .Ldeflate_init_format_local
    add esp, 12
    ret
.size asmgz_deflate_init, .-asmgz_deflate_init
.globl asmgz_deflate_init_level
# -----| initialise compressor state with a level
.type asmgz_deflate_init_level, @function
asmgz_deflate_init_level:
    mov eax, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    push 0
    push edx
    push eax
    call .Ldeflate_init_format_local
    add esp, 12
    ret
.size asmgz_deflate_init_level, .-asmgz_deflate_init_level
.globl asmgz_deflate_init_format
# -----| initialise compressor state with a level and format
.type asmgz_deflate_init_format, @function
asmgz_deflate_init_format:
.Ldeflate_init_format_local:
    mov eax, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    mov ecx, dword ptr [esp + 12]
    test eax, eax
    jz .Ldif_arg
    cmp edx, 1
    jb .Ldif_arg
    cmp edx, 9
    ja .Ldif_arg
    cmp ecx, 2
    ja .Ldif_arg
    push ecx
    push edx
    push eax
    push eax
    call .Ldef_reset_entry
    add esp, 4
    pop eax
    pop edx
    pop ecx
    mov dword ptr [eax + D_LEVEL], edx
    mov dword ptr [eax + D_FORMAT], ecx
    xor eax, eax
    ret
.Ldif_arg:
    mov eax, -1
    ret
.size asmgz_deflate_init_format, .-asmgz_deflate_init_format
.globl asmgz_deflate_reset
# -----| reset compressor state to the default level
.type asmgz_deflate_reset, @function
asmgz_deflate_reset:
.Ldef_reset_entry:
    push ebx
    push edi
    mov ebx, dword ptr [esp + 12]
    test ebx, ebx
    jz .Ldr_arg
    mov edi, ebx
    xor eax, eax
    mov dword ptr [ebx + D_FORMAT], eax
    mov ecx, 22
    rep stosd
    mov dword ptr [ebx + D_CRC], -1
    call asmgz_cpu_pclmul
    mov dword ptr [ebx + D_CRC_OPT], eax
    mov dword ptr [ebx + D_LEVEL], 9
    xor eax, eax
    pop edi
    pop ebx
    ret
.Ldr_arg:
    mov eax, -1
    pop edi
    pop ebx
    ret
.size asmgz_deflate_reset, .-asmgz_deflate_reset
.globl asmgz_deflate
# -----| compress input to a gzip, zlib, or raw DEFLATE stream
.type asmgz_deflate, @function
asmgz_deflate:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 128
    mov ebx, dword ptr [esp + 148]
    mov eax, dword ptr [esp + 152]
    mov dword ptr [esp], eax
    mov eax, dword ptr [esp + 156]
    mov dword ptr [esp + 4], eax
    mov eax, dword ptr [esp + 160]
    mov dword ptr [esp + 8], eax
    mov eax, dword ptr [esp + 164]
    mov dword ptr [esp + 12], eax
    mov ebp, dword ptr [esp + 168]
    test ebx, ebx
    jz .Ldef_err_arg
    mov eax, dword ptr [esp]
    mov ecx, dword ptr [eax]
    mov dword ptr [ebx + D_INPTR], ecx
    mov eax, dword ptr [esp + 4]
    mov ecx, dword ptr [eax]
    mov dword ptr [ebx + D_INLEFT], ecx
    mov eax, dword ptr [esp + 8]
    mov ecx, dword ptr [eax]
    mov dword ptr [ebx + D_OUTPTR], ecx
    mov eax, dword ptr [esp + 12]
    mov ecx, dword ptr [eax]
    mov dword ptr [ebx + D_OUTLEFT], ecx
    test ebp, ebp
    jz .Ldef_dispatch
    cmp ebp, 1
    jne .Ldef_err_state
    mov dword ptr [ebx + D_FINISHING], 1
.Ldef_dispatch:
    mov eax, dword ptr [ebx + D_PHASE]
    cmp eax, DF_DYN_EOB
    ja .Ldef_err_state
    LOAD_ADDR edx, asmgz_deflate_jt
    mov eax, dword ptr [edx + eax*4]
    add eax, edx
    jmp eax
.Ldf_head:
    mov eax, dword ptr [ebx + D_FORMAT]
    cmp eax, FMT_RAW
    je .Ldf_head_raw
    cmp eax, FMT_ZLIB
    je .Ldf_head_zlib
    cmp dword ptr [ebx + D_HDR_IDX], 0
    jne .Ldf_head_flush
    cmp dword ptr [ebx + D_CRC], -1
    je .Ldf_head_flush
    mov dword ptr [ebx + D_CRC], -1
    mov dword ptr [ebx + D_LEVEL], 9
    call asmgz_cpu_pclmul
    mov dword ptr [ebx + D_CRC_OPT], eax
    jmp .Ldf_head_flush
.Ldf_head_zlib:
    mov dword ptr [ebx + D_CRC], 1
.Ldf_head_flush:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [ebx + D_HDR_IDX]
    cmp dword ptr [ebx + D_FORMAT], FMT_ZLIB
    je .Ldf_head_zsel
    cmp eax, 10
    jae .Ldf_head_done
    LOAD_ADDR edx, asmgz_gzip_header
    jmp .Ldf_head_emit
.Ldf_head_zsel:
    cmp eax, 2
    jae .Ldf_head_done
    LOAD_ADDR edx, asmgz_zlib_header
.Ldf_head_emit:
    movzx eax, byte ptr [edx + eax]
    mov edi, ebx
    mov ecx, 8
    xor edx, edx
    call asmgz_def_put
    inc dword ptr [ebx + D_HDR_IDX]
    jmp .Ldf_head_flush
.Ldf_head_raw:
    jmp .Ldf_head_done
.Ldf_head_done:
    mov dword ptr [ebx + D_HIST_LEN], 0
    mov dword ptr [ebx + D_MATCH_DIST], 0
    lea edi, [ebx + D_HEAD]
    mov eax, 0xffff
    mov ecx, D_HEAD_COUNT
    rep stosw
    mov edi, ebx
    call asmgz_dyn_clear_block
    mov dword ptr [ebx + D_PHASE], DF_FILL
.Ldf_fill:
.Ldf_fill_loop:
    mov ecx, dword ptr [ebx + D_BUF_LEN]
    mov eax, dword ptr [ebx + D_HIST_LEN]
    add eax, DEFLATE_SEGMENT
    cmp ecx, eax
    jae .Ldf_fill_ready
    mov edx, dword ptr [ebx + D_INLEFT]
    test edx, edx
    jz .Ldf_fill_ready
    sub eax, ecx
    cmp edx, eax
    cmovb eax, edx
    mov dword ptr [esp + 16], eax
    mov esi, dword ptr [ebx + D_INPTR]
    mov dword ptr [esp + 20], esi
    lea edi, [ebx + ecx + D_WINDOW]
    mov ecx, eax
    rep movsb
    mov eax, dword ptr [esp + 16]
    add dword ptr [ebx + D_INPTR], eax
    sub dword ptr [ebx + D_INLEFT], eax
    add dword ptr [ebx + D_BUF_LEN], eax
    add dword ptr [ebx + D_TOTAL_IN], eax
    mov edx, eax
    mov esi, dword ptr [esp + 20]
    mov ecx, dword ptr [ebx + D_FORMAT]
    cmp ecx, FMT_RAW
    je .Ldf_fill_loop
    cmp ecx, FMT_ZLIB
    je .Ldf_fill_adler
    push edx
    push esi
    push dword ptr [ebx + D_CRC]
    cmp dword ptr [ebx + D_CRC_OPT], 0
    je .Ldf_fill_crc_tab
    call asmgz_crc_pclmul
    jmp .Ldf_crc_done
.Ldf_fill_crc_tab:
    call asmgz_crc_raw
    jmp .Ldf_crc_done
.Ldf_fill_adler:
    push edx
    push esi
    push dword ptr [ebx + D_CRC]
    call asmgz_adler32_update
.Ldf_crc_done:
    add esp, 12
    mov dword ptr [ebx + D_CRC], eax
    jmp .Ldf_fill_loop
.Ldf_fill_ready:
    mov eax, dword ptr [ebx + D_BUF_LEN]
    mov ecx, dword ptr [ebx + D_HIST_LEN]
    mov edx, eax
    sub edx, ecx
    test edx, edx
    jz .Ldf_no_segment
    cmp edx, DEFLATE_SEGMENT
    je .Ldf_do_segment
    cmp dword ptr [ebx + D_FINISHING], 0
    je .Ldef_need_in
    jmp .Ldf_do_segment
.Ldf_no_segment:
    cmp dword ptr [ebx + D_FINISHING], 0
    je .Ldef_need_in
    mov ecx, 1
    jmp .Ldf_set_final
.Ldf_do_segment:
    add dword ptr [ebx + D_POS], edx
    mov edi, ebx
    call asmgz_dyn_tokenize
    mov edi, ebx
    call asmgz_dyn_shift
    cmp dword ptr [ebx + D_FINISHING], 0
    je .Ldf_check_cap
    cmp dword ptr [ebx + D_INLEFT], 0
    jne .Ldf_check_cap
    mov ecx, 1
    jmp .Ldf_set_final
.Ldf_check_cap:
    cmp dword ptr [ebx + D_AUX3], DEFLATE_TOKEN_FLUSH
    jbe .Ldf_fill
    xor ecx, ecx
.Ldf_set_final:
    mov dword ptr [ebx + D_BLOCK_FINAL], ecx
    mov dword ptr [ebx + D_PHASE], DF_BLOCK
.Ldf_block:
    mov edi, ebx
    call asmgz_dyn_finish
    cmp eax, 2
    je .Ldf_choose_dynamic
    cmp eax, 1
    jne .Ldef_err_state
.Ldf_choose_stored:
    mov eax, dword ptr [ebx + D_POS]
    mov dword ptr [ebx + D_AUX2], eax
    mov dword ptr [ebx + D_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_ST_HDR
    jmp .Ldef_dispatch
.Ldf_choose_dynamic:
    mov dword ptr [ebx + D_PHASE], DF_DYN_HDR
    jmp .Ldef_dispatch
.Ldf_st_hdr:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov ecx, dword ptr [ebx + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    lea esi, [ecx + 3]
    mov eax, dword ptr [ebx + D_AUX2]
    movzx eax, ax
    mov edx, eax
    not edx
    and edx, 0xffff
    shl edx, 16
    or eax, edx
    mov ecx, esi
    xor edx, edx
    shld edx, eax, cl
    shl eax, cl
    mov ecx, dword ptr [ebx + D_BLOCK_FINAL]
    or eax, ecx
    lea ecx, [esi + 32]
    mov edi, ebx
    call asmgz_def_put
    mov dword ptr [ebx + D_PHASE], DF_ST_COPY
.Ldf_st_copy:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 0
    jne .Ldef_need_out
.Ldf_st_copy_loop:
    mov edx, dword ptr [ebx + D_AUX2]
    sub edx, dword ptr [ebx + D_POS]
    jz .Ldf_st_copy_done
    mov eax, dword ptr [ebx + D_OUTLEFT]
    test eax, eax
    jz .Ldef_need_out
    cmp eax, edx
    cmovb edx, eax
    mov dword ptr [esp + 16], edx
    mov edi, dword ptr [ebx + D_OUTPTR]
    cmp dword ptr [ebx + D_AUX], 0
    jne .Ldf_st_copy_window
    mov esi, dword ptr [ebx + D_POS]
    lea esi, [ebx + esi*2 + D_DYN_TOKENS]
    mov ecx, edx
.Ldf_st_copy_lit:
    mov al, byte ptr [esi]
    mov byte ptr [edi], al
    add esi, 2
    inc edi
    dec ecx
    jnz .Ldf_st_copy_lit
    jmp .Ldf_st_copy_done_bytes
.Ldf_st_copy_window:
    mov esi, dword ptr [ebx + D_HIST_LEN]
    sub esi, dword ptr [ebx + D_AUX2]
    add esi, dword ptr [ebx + D_POS]
    lea esi, [ebx + esi + D_WINDOW]
    mov ecx, edx
    rep movsb
.Ldf_st_copy_done_bytes:
    mov eax, dword ptr [esp + 16]
    add dword ptr [ebx + D_OUTPTR], eax
    sub dword ptr [ebx + D_OUTLEFT], eax
    add dword ptr [ebx + D_POS], eax
    jmp .Ldf_st_copy_loop
.Ldf_st_copy_done:
    cmp dword ptr [ebx + D_BLOCK_FINAL], 0
    jne .Ldf_st_final
    mov dword ptr [ebx + D_PHASE], DF_NEXT
    jmp .Ldef_dispatch
.Ldf_st_final:
    mov dword ptr [ebx + D_PHASE], DF_PAD
    jmp .Ldef_dispatch
.Ldf_dyn_hdr:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [ebx + D_BLOCK_FINAL]
    or eax, 4
    mov ecx, 3
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HLIT]
    sub eax, 257
    mov ecx, 5
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HDIST]
    dec eax
    mov ecx, 5
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HCLEN]
    sub eax, 4
    mov ecx, 4
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov dword ptr [ebx + D_DYN_IDX], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_CL
.Ldf_dyn_cl:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [ebx + D_DYN_IDX]
    cmp eax, dword ptr [ebx + D_DYN_HCLEN]
    jae .Ldf_dyn_cl_done
    LOAD_ADDR edx, asmgz_cl_order
    movzx edx, byte ptr [edx + eax]
    movzx eax, byte ptr [ebx + edx + D_DYN_CL_LENS]
    mov ecx, 3
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    inc dword ptr [ebx + D_DYN_IDX]
    jmp .Ldf_dyn_cl
.Ldf_dyn_cl_done:
    mov dword ptr [ebx + D_DYN_RLE_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_RLE
.Ldf_dyn_rle:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [ebx + D_DYN_RLE_POS]
    cmp eax, dword ptr [ebx + D_DYN_RLE_LEN]
    jae .Ldf_dyn_rle_done
    movzx edx, word ptr [ebx + eax*2 + D_DYN_RLE]
    mov ecx, edx
    shr ecx, 8
    mov dword ptr [ebx + D_AUX], ecx
    and edx, 0xff
    mov dword ptr [ebx + D_AUX2], edx
    movzx ecx, byte ptr [ebx + edx + D_DYN_CL_LENS]
    test ecx, ecx
    jz .Ldef_err_state
    movzx eax, word ptr [ebx + edx*2 + D_DYN_CL_CODES]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov edx, dword ptr [ebx + D_AUX2]
    xor ecx, ecx
    cmp edx, 16
    je .Ldf_dyn_rle16
    cmp edx, 17
    je .Ldf_dyn_rle17
    cmp edx, 18
    je .Ldf_dyn_rle18
    jmp .Ldf_dyn_rle_done_bits
.Ldf_dyn_rle16:
    mov ecx, 2
    jmp .Ldf_dyn_rle_done_bits
.Ldf_dyn_rle17:
    mov ecx, 3
    jmp .Ldf_dyn_rle_done_bits
.Ldf_dyn_rle18:
    mov ecx, 7
.Ldf_dyn_rle_done_bits:
    test ecx, ecx
    jz .Ldf_dyn_rle_advance
    mov eax, dword ptr [ebx + D_AUX]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
.Ldf_dyn_rle_advance:
    inc dword ptr [ebx + D_DYN_RLE_POS]
    jmp .Ldf_dyn_rle
.Ldf_dyn_rle_done:
    mov dword ptr [ebx + D_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_TOK
.Ldf_dyn_tok:
.Ldf_tok_loop:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [ebx + D_POS]
    cmp eax, dword ptr [ebx + D_AUX3]
    jae .Ldf_dyn_eob
    movzx edx, word ptr [ebx + eax + D_DYN_TOKENS]
    add eax, 2
    test edx, 0x8000
    jz .Ldf_dyn_lit
    movzx ecx, word ptr [ebx + eax + D_DYN_TOKENS]
    add eax, 2
    and edx, 0x7fff
    mov dword ptr [ebx + D_POS], eax
    mov dword ptr [ebx + D_MATCH_DIST], ecx
    mov eax, edx
    call asmgz_len_code
    mov dword ptr [esp + 20], edx
    mov dword ptr [esp + 24], ecx
    mov edx, eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov ecx, dword ptr [esp + 24]
    test ecx, ecx
    jz .Ldf_dyn_no_lenextra
    mov eax, dword ptr [esp + 20]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
.Ldf_dyn_no_lenextra:
    mov eax, dword ptr [ebx + D_MATCH_DIST]
    call asmgz_dist_code
    mov dword ptr [esp + 20], edx
    mov dword ptr [esp + 24], ecx
    mov edx, eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_DIST_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_DIST_CODES]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    mov ecx, dword ptr [esp + 24]
    test ecx, ecx
    jz .Ldf_tok_loop
    mov eax, dword ptr [esp + 20]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    jmp .Ldf_tok_loop
.Ldf_dyn_lit:
    mov dword ptr [ebx + D_POS], eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    jmp .Ldf_tok_loop
.Ldf_tok_bad:
    jmp .Ldef_err_state
.Ldf_dyn_eob:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    movzx ecx, byte ptr [ebx + 256 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldef_err_state
    movzx eax, word ptr [ebx + 512 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    cmp dword ptr [ebx + D_BLOCK_FINAL], 0
    jne .Ldf_dyn_final
    mov dword ptr [ebx + D_PHASE], DF_NEXT
    jmp .Ldef_dispatch
.Ldf_dyn_final:
    mov dword ptr [ebx + D_PHASE], DF_PAD
.Ldf_pad:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    mov ecx, dword ptr [ebx + D_OCNT]
    neg ecx
    and ecx, 7
    add dword ptr [ebx + D_OCNT], ecx
    mov dword ptr [ebx + D_PHASE], DF_TRAILER
    jmp .Ldef_dispatch
.Ldf_next:
    mov edi, ebx
    call asmgz_dyn_clear_block
    mov dword ptr [ebx + D_PHASE], DF_FILL
    jmp .Ldef_dispatch
.Ldf_trailer:
.Ldf_trailer_loop:
    mov edi, ebx
    call asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae .Ldef_need_out
    cmp dword ptr [ebx + D_FORMAT], FMT_RAW
    je .Ldf_trailer_done
    mov eax, dword ptr [ebx + D_TR_IDX]
    cmp dword ptr [ebx + D_FORMAT], FMT_ZLIB
    je .Ldf_ztrailer
    cmp eax, 8
    jae .Ldf_trailer_done
    mov ecx, eax
    cmp ecx, 4
    jae .Ldf_tr_isize
    mov edx, dword ptr [ebx + D_CRC]
    not edx
    jmp .Ldf_tr_shift
.Ldf_tr_isize:
    mov edx, dword ptr [ebx + D_TOTAL_IN]
    sub ecx, 4
    jmp .Ldf_tr_shift
.Ldf_ztrailer:
    cmp eax, 4
    jae .Ldf_trailer_done
    mov ecx, 3
    sub ecx, eax
    mov edx, dword ptr [ebx + D_CRC]
.Ldf_tr_shift:
    shl ecx, 3
    shr edx, cl
    movzx eax, dl
    mov ecx, 8
    xor edx, edx
    mov edi, ebx
    call asmgz_def_put
    inc dword ptr [ebx + D_TR_IDX]
    jmp .Ldf_trailer_loop
.Ldf_trailer_done:
    mov dword ptr [ebx + D_PHASE], DF_DONE
    jmp .Ldef_ret_done
.Ldf_done:
    jmp .Ldef_ret_done
.Ldef_need_in:
    mov eax, 2
    jmp .Ldef_ret
.Ldef_need_out:
    mov eax, 3
    jmp .Ldef_ret
.Ldef_err_arg:
    mov eax, -1
    jmp .Ldef_out_sync
.Ldef_err_state:
    mov eax, -7
    jmp .Ldef_ret
.Ldef_ret_done:
    mov eax, 1
.Ldef_ret:
    mov esi, dword ptr [esp]
    mov edx, dword ptr [ebx + D_INPTR]
    mov dword ptr [esi], edx
    mov esi, dword ptr [esp + 4]
    mov edx, dword ptr [ebx + D_INLEFT]
    mov dword ptr [esi], edx
    mov esi, dword ptr [esp + 8]
    mov edx, dword ptr [ebx + D_OUTPTR]
    mov dword ptr [esi], edx
    mov esi, dword ptr [esp + 12]
    mov edx, dword ptr [ebx + D_OUTLEFT]
    mov dword ptr [esi], edx
.Ldef_out_sync:
    add esp, 128
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
.size asmgz_deflate, .-asmgz_deflate
.type asmgz_deflate_jt, @object
# -----| deflate phase jump table
asmgz_deflate_jt:
    .long .Ldf_head - asmgz_deflate_jt
    .long .Ldf_fill - asmgz_deflate_jt
    .long .Ldf_block - asmgz_deflate_jt
    .long .Ldf_st_hdr - asmgz_deflate_jt
    .long .Ldf_st_copy - asmgz_deflate_jt
    .long .Ldf_pad - asmgz_deflate_jt
    .long .Ldf_trailer - asmgz_deflate_jt
    .long .Ldf_next - asmgz_deflate_jt
    .long .Ldf_done - asmgz_deflate_jt
    .long .Ldf_dyn_hdr - asmgz_deflate_jt
    .long .Ldf_dyn_cl - asmgz_deflate_jt
    .long .Ldf_dyn_rle - asmgz_deflate_jt
    .long .Ldf_dyn_tok - asmgz_deflate_jt
    .long .Ldf_dyn_eob - asmgz_deflate_jt
.size asmgz_deflate_jt, .-asmgz_deflate_jt
.local asmgz_deflate_jt
.section .note.GNU-stack,"",@progbits
