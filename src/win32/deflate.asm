; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        .686
        .XMM
        .model flat
        OPTION CASEMAP:NONE

        EXTERN _asmgz_cl_order:BYTE
        EXTERN _asmgz_cpu_pclmul:PROC
        EXTERN _asmgz_crc_pclmul:PROC
        EXTERN _asmgz_crc_raw:PROC
        EXTERN _asmgz_adler32_update:PROC
        EXTERN _asmgz_gzip_header:BYTE
        EXTERN _asmgz_zlib_header:BYTE
        EXTERN _asmgz_level_maxlen:BYTE
        EXTERN _asmgz_rev4:BYTE

LOAD_ADDR MACRO dst, src
        mov dst, offset src
ENDM


; -----| deflate state offsets
D_PHASE EQU 0
D_FINISHING EQU 4
D_OCNT EQU 8
D_CRC EQU 12
D_TOTAL_IN EQU 16
D_BUF_LEN EQU 20
D_POS EQU 24
D_BLOCK_FINAL EQU 28
D_HDR_IDX EQU 32
D_HIST_LEN EQU D_HDR_IDX
D_TR_IDX EQU 36
D_MATCH_DIST EQU 40
D_CRC_OPT EQU 44
D_AUX EQU 48
D_AUX2 EQU 52
D_AUX3 EQU 56
D_LEVEL EQU 60
D_OBITS EQU 64
D_INPTR EQU 72
D_INLEFT EQU 76
D_OUTPTR EQU 80
D_OUTLEFT EQU 84
D_WINDOW EQU 88
D_HEAD EQU 65624
D_HEAD_COUNT EQU 4096

; -----| dynamic-Huffman state offsets
D_DYN_LIT_COUNT EQU 73816
D_DYN_DIST_COUNT EQU 74388
D_DYN_CL_COUNT EQU 74448
D_DYN_LIT_LENS EQU 74486
D_DYN_DIST_LENS EQU 74772
D_DYN_CL_LENS EQU 74802
D_DYN_LIT_CODES EQU 74822
D_DYN_DIST_CODES EQU 75394
D_DYN_CL_CODES EQU 75454
D_DYN_RLE EQU 75492
D_DYN_RLE_LEN EQU 76124
D_DYN_HLIT EQU 76128
D_DYN_HDIST EQU 76132
D_DYN_HCLEN EQU 76136
D_DYN_IDX EQU 76140
D_DYN_RLE_POS EQU 76144
D_DYN_TOKENS EQU 76148
D_FORMAT EQU 207220

; -----| stream formats
FMT_GZIP EQU 0
FMT_ZLIB EQU 1
FMT_RAW EQU 2

; -----| deflate phases
DF_HEAD EQU 0
DF_FILL EQU 1
DF_BLOCK EQU 2
DF_ST_HDR EQU 3
DF_ST_COPY EQU 4
DF_PAD EQU 5
DF_TRAILER EQU 6
DF_NEXT EQU 7
DF_DONE EQU 8
DF_DYN_HDR EQU 9
DF_DYN_CL EQU 10
DF_DYN_RLE EQU 11
DF_DYN_TOK EQU 12
DF_DYN_EOB EQU 13

; -----| sliding-history limits
DEFLATE_HISTORY EQU 32768
DEFLATE_SEGMENT EQU 32767
; The token cache holds 131072 bytes. Tokens use the first 98304 bytes and the
; last 32768 bytes hold a 16384-entry hash-chain ring for the recent 16 KiB of
; window history. One full segment adds at most 65534 token bytes.
DEFLATE_CHAIN_SIZE EQU 16384
DEFLATE_CHAIN_MASK EQU 16383
DEFLATE_CHAIN_BASE EQU 98304
DEFLATE_TOKEN_FLUSH EQU 32770
; Search at most 16 chain entries. A first-byte mismatch on the first
; candidate limits the chain to 4 candidates in total. The search stops when
; the best match reaches the maximum match length for the position.
DEFLATE_MAX_CHAIN EQU 16
DEFLATE_CHAIN_GATE EQU 4
DEFLATE_STORED_MAX EQU 65535
D_DYN_CHAIN EQU D_DYN_TOKENS + DEFLATE_CHAIN_BASE

.code
; -----| flush full bytes from the bit buffer
_asmgz_def_flush:
    push ebx
    push esi
    mov esi, dword ptr [edi + D_OUTPTR]
    mov ebx, dword ptr [edi + D_OUTLEFT]
    mov eax, dword ptr [edi + D_OBITS]
    mov edx, dword ptr [edi + D_OBITS + 4]
    mov ecx, dword ptr [edi + D_OCNT]
L_df_flush_loop:
    cmp ecx, 8
    jb L_df_flush_done
    test ebx, ebx
    jz L_df_flush_done
    mov byte ptr [esi], al
    inc esi
    dec ebx
    shrd eax, edx, 8
    shr edx, 8
    sub ecx, 8
    jmp L_df_flush_loop
L_df_flush_done:
    mov dword ptr [edi + D_OUTPTR], esi
    mov dword ptr [edi + D_OUTLEFT], ebx
    mov dword ptr [edi + D_OBITS], eax
    mov dword ptr [edi + D_OBITS + 4], edx
    mov dword ptr [edi + D_OCNT], ecx
    pop esi
    pop ebx
    ret
; -----| append bits to the output bit buffer
_asmgz_def_put:
    push ebx
    mov ebx, ecx
    mov ecx, dword ptr [edi + D_OCNT]
    cmp ecx, 32
    jae L_df_put_ge32
    test ecx, ecx
    jz L_df_put_or
    shld edx, eax, cl
    shl eax, cl
    jmp L_df_put_or
L_df_put_ge32:
    sub ecx, 32
    shl eax, cl
    mov edx, eax
    xor eax, eax
L_df_put_or:
    or dword ptr [edi + D_OBITS], eax
    or dword ptr [edi + D_OBITS + 4], edx
    add dword ptr [edi + D_OCNT], ebx
    pop ebx
    ret
; -----| map match length to symbol and extra bits
_asmgz_len_code:
    cmp eax, 10
    ja L_lc_notshort
    add eax, 254
    xor edx, edx
    xor ecx, ecx
    ret
L_lc_notshort:
    cmp eax, 258
    jne L_lc_mid
    mov eax, 285
    xor edx, edx
    xor ecx, ecx
    ret
L_lc_mid:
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
; -----| map match distance to symbol and extra bits
_asmgz_dist_code:
    cmp eax, 4
    ja L_dc_gt4
    dec eax
    xor edx, edx
    xor ecx, ecx
    ret
L_dc_gt4:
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
; -----| estimate the bit cost of a stored block
_asmgz_dyn_stored_cost:
    mov ecx, dword ptr [edi + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    mov edx, dword ptr [edi + D_POS]
    shl edx, 3
    lea edx, [edx + ecx + 35]
    ret
; -----| build length-limited Huffman code lengths
_asmgz_dyn_make_lens:
    push ebx
    push ebp
    push esi
    push edi
    mov ebx, esp
    sub ebx, 4080
    and ebx, -4096
    mov ebp, esp
    and ebp, -4096
L_dml_probe:
    cmp ebx, ebp
    jae L_dml_probe_done
    sub ebp, 4096
    cmp byte ptr [ebp], 0
    jmp L_dml_probe
L_dml_probe_done:
    sub esp, 4080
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
L_dml_init:
    cmp ebx, dword ptr [esp + 4040]
    jae L_dml_init_done
    movzx eax, word ptr [ebp + ebx*2]
    test eax, eax
    jz L_dml_init_zero
    mov dword ptr [esp + ebx*4], eax
    mov word ptr [esp + ebx*2 + 2288], 0ffffh
    mov ecx, dword ptr [esp + 4052]
    mov word ptr [esp + ecx*2 + 3432], bx
    inc dword ptr [esp + 4052]
    jmp L_dml_init_next
L_dml_init_zero:
    mov dword ptr [esp + ebx*4], 0
    mov word ptr [esp + ebx*2 + 2288], 0fffeh
L_dml_init_next:
    inc ebx
    jmp L_dml_init
L_dml_init_done:
    cmp dword ptr [esp + 4052], 0
    je L_dml_ret_zero
    cmp dword ptr [esp + 4052], 1
    je L_dml_single
    xor ebx, ebx
L_dml_sort_outer:
    cmp ebx, dword ptr [esp + 4052]
    jae L_dml_tree_start
    movzx eax, word ptr [esp + ebx*2 + 3432]
    movzx edx, word ptr [ebp + eax*2]
    mov ecx, ebx
L_dml_sort_inner:
    test ecx, ecx
    jz L_dml_sort_place
    movzx esi, word ptr [esp + ecx*2 + 3430]
    movzx edi, word ptr [ebp + esi*2]
    cmp edi, edx
    jbe L_dml_sort_place
    mov word ptr [esp + ecx*2 + 3432], si
    dec ecx
    jmp L_dml_sort_inner
L_dml_sort_place:
    mov word ptr [esp + ecx*2 + 3432], ax
    inc ebx
    jmp L_dml_sort_outer
L_dml_tree_start:
    mov dword ptr [esp + 4056], 0
    mov eax, dword ptr [esp + 4040]
    mov dword ptr [esp + 4060], eax
    mov dword ptr [esp + 4064], eax
    mov eax, dword ptr [esp + 4052]
    dec eax
    mov dword ptr [esp + 4068], eax
L_dml_merge:
    cmp dword ptr [esp + 4068], 0
    je L_dml_tree_done
    mov ecx, -1
    mov eax, dword ptr [esp + 4056]
    cmp eax, dword ptr [esp + 4052]
    jae L_dml_p1_intchk
    movzx eax, word ptr [esp + eax*2 + 3432]
    movzx ecx, word ptr [ebp + eax*2]
L_dml_p1_intchk:
    mov edx, -1
    mov esi, dword ptr [esp + 4060]
    cmp esi, dword ptr [esp + 4064]
    jae L_dml_p1_choose
    mov edx, dword ptr [esp + esi*4]
L_dml_p1_choose:
    cmp ecx, edx
    ja L_dml_p1_take_int
    mov ebx, eax
    mov edi, ecx
    inc dword ptr [esp + 4056]
    jmp L_dml_p1_done
L_dml_p1_take_int:
    mov ebx, esi
    mov edi, edx
    inc dword ptr [esp + 4060]
L_dml_p1_done:
    mov ecx, -1
    mov eax, dword ptr [esp + 4056]
    cmp eax, dword ptr [esp + 4052]
    jae L_dml_p2_intchk
    movzx eax, word ptr [esp + eax*2 + 3432]
    movzx ecx, word ptr [ebp + eax*2]
L_dml_p2_intchk:
    mov edx, -1
    mov esi, dword ptr [esp + 4060]
    cmp esi, dword ptr [esp + 4064]
    jae L_dml_p2_choose
    mov edx, dword ptr [esp + esi*4]
L_dml_p2_choose:
    cmp ecx, edx
    ja L_dml_p2_take_int
    mov esi, eax
    mov edx, ecx
    inc dword ptr [esp + 4056]
    jmp L_dml_p2_done
L_dml_p2_take_int:
    mov esi, dword ptr [esp + 4060]
    inc dword ptr [esp + 4060]
L_dml_p2_done:
    mov eax, edi
    add eax, edx
    mov ecx, dword ptr [esp + 4064]
    mov dword ptr [esp + ecx*4], eax
    mov word ptr [esp + ecx*2 + 2288], 0ffffh
    mov edx, ecx
    mov word ptr [esp + ebx*2 + 2288], dx
    mov word ptr [esp + esi*2 + 2288], dx
    inc dword ptr [esp + 4064]
    dec dword ptr [esp + 4068]
    jmp L_dml_merge
L_dml_tree_done:
    lea edi, [esp + 4004]
    xor eax, eax
    mov ecx, 8
    rep stosd
    xor ebx, ebx
L_dml_depth_loop:
    cmp ebx, dword ptr [esp + 4040]
    jae L_dml_depth_done
    cmp word ptr [esp + ebx*2 + 2288], 0fffeh
    je L_dml_depth_next
    xor edx, edx
    mov eax, ebx
L_dml_parent:
    movzx ecx, word ptr [esp + eax*2 + 2288]
    cmp ecx, 0ffffh
    je L_dml_depth_got
    inc edx
    mov eax, ecx
    jmp L_dml_parent
L_dml_depth_got:
    cmp edx, dword ptr [esp + 4044]
    jbe L_dml_no_clamp
    mov edx, dword ptr [esp + 4044]
L_dml_no_clamp:
    inc word ptr [esp + edx*2 + 4004]
L_dml_depth_next:
    inc ebx
    jmp L_dml_depth_loop
L_dml_depth_done:
    mov ecx, dword ptr [esp + 4044]
    mov ebx, 1
    shl ebx, cl
    xor esi, esi
    mov edi, 1
L_dml_kraft:
    cmp edi, dword ptr [esp + 4044]
    ja L_dml_kraft_done
    movzx eax, word ptr [esp + edi*2 + 4004]
    mov ecx, dword ptr [esp + 4044]
    sub ecx, edi
    shl eax, cl
    add esi, eax
    inc edi
    jmp L_dml_kraft
L_dml_kraft_done:
    sub esi, ebx
    jle L_dml_assign_start
L_dml_fix:
    mov ecx, dword ptr [esp + 4044]
    dec ecx
L_dml_find_bits:
    cmp ecx, 1
    jl L_dml_bad
    cmp word ptr [esp + ecx*2 + 4004], 0
    jne L_dml_found_bits
    dec ecx
    jmp L_dml_find_bits
L_dml_found_bits:
    dec word ptr [esp + ecx*2 + 4004]
    add word ptr [esp + ecx*2 + 4006], 2
    mov edi, dword ptr [esp + 4044]
    dec word ptr [esp + edi*2 + 4004]
    dec esi
    jg L_dml_fix
L_dml_assign_start:
    xor ebx, ebx
    mov ecx, dword ptr [esp + 4044]
L_dml_assign_bits:
    test ecx, ecx
    jz L_dml_assign_done
    movzx edx, word ptr [esp + ecx*2 + 4004]
    test edx, edx
    jz L_dml_next_bits
L_dml_assign_one:
    movzx eax, word ptr [esp + ebx*2 + 3432]
    mov esi, dword ptr [esp + 4048]
    mov byte ptr [esi + eax], cl
    inc ebx
    dec edx
    jnz L_dml_assign_one
L_dml_next_bits:
    dec ecx
    jmp L_dml_assign_bits
L_dml_assign_done:
    mov eax, dword ptr [esp + 4052]
    jmp L_dml_ret
L_dml_single:
    movzx eax, word ptr [esp + 3432]
    mov esi, dword ptr [esp + 4048]
    mov byte ptr [esi + eax], 1
    mov eax, 1
    jmp L_dml_ret
L_dml_ret_zero:
    xor eax, eax
    jmp L_dml_ret
L_dml_bad:
    mov eax, -1
L_dml_ret:
    add esp, 4080
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
; -----| build canonical Huffman codes
_asmgz_dyn_build_codes:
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
L_dbc_count:
    cmp ebx, dword ptr [esp + 72]
    jae L_dbc_count_done
    movzx eax, byte ptr [ebp + ebx]
    test eax, eax
    jz L_dbc_count_next
    inc word ptr [esp + eax*2]
L_dbc_count_next:
    inc ebx
    jmp L_dbc_count
L_dbc_count_done:
    xor eax, eax
    mov ecx, 1
L_dbc_next:
    cmp ecx, 15
    ja L_dbc_next_done
    movzx edx, word ptr [esp + ecx*2 - 2]
    add eax, edx
    shl eax, 1
    mov word ptr [esp + 32 + ecx*2], ax
    inc ecx
    jmp L_dbc_next
L_dbc_next_done:
    xor ebx, ebx
    LOAD_ADDR ebp, _asmgz_rev4
L_dbc_sym:
    cmp ebx, dword ptr [esp + 72]
    jae L_dbc_done
    mov esi, dword ptr [esp + 64]
    movzx ecx, byte ptr [esi + ebx]
    test ecx, ecx
    jz L_dbc_sym_next
    movzx eax, word ptr [esp + 32 + ecx*2]
    lea edx, [eax + 1]
    mov word ptr [esp + 32 + ecx*2], dx
    mov esi, eax
    and esi, 0FFh
    mov edx, esi
    and edx, 0Fh
    shr esi, 4
    movzx esi, byte ptr [ebp + esi]
    movzx edx, byte ptr [ebp + edx]
    shl edx, 4
    or edx, esi
    shr eax, 8
    mov esi, eax
    and esi, 0Fh
    shr eax, 4
    movzx eax, byte ptr [ebp + eax]
    movzx esi, byte ptr [ebp + esi]
    shl esi, 4
    or eax, esi
    shl edx, 8
    or edx, eax
    neg ecx
    add ecx, 16
    shr edx, cl
    mov esi, dword ptr [esp + 68]
    mov word ptr [esi + ebx*2], dx
L_dbc_sym_next:
    inc ebx
    jmp L_dbc_sym
L_dbc_done:
    add esp, 80
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
; -----| clear per-block token state and symbol counts
_asmgz_dyn_clear_block:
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
; -----| keep the last 32 KiB of window history and fix hash positions
_asmgz_dyn_shift:
    push ebx
    push esi
    push edi
    mov ebx, edi
    mov eax, dword ptr [ebx + D_BUF_LEN]
    cmp eax, DEFLATE_HISTORY
    jbe L_sh_keep
    mov edx, eax
    sub edx, DEFLATE_HISTORY
    lea esi, [ebx + edx + D_WINDOW]
    lea edi, [ebx + D_WINDOW]
    mov ecx, DEFLATE_HISTORY
    rep movsb
    lea edi, [ebx + D_HEAD]
    xor ecx, ecx
L_sh_loop:
    movzx eax, word ptr [edi + ecx*2]
    cmp eax, 0ffffh
    je L_sh_next
    cmp eax, edx
    jb L_sh_drop
    sub eax, edx
    mov word ptr [edi + ecx*2], ax
    jmp L_sh_next
L_sh_drop:
    mov word ptr [edi + ecx*2], 0ffffh
L_sh_next:
    inc ecx
    cmp ecx, D_HEAD_COUNT
    jb L_sh_loop
    mov eax, DEFLATE_HISTORY
L_sh_keep:
    mov dword ptr [ebx + D_HIST_LEN], eax
    mov dword ptr [ebx + D_BUF_LEN], eax
    pop edi
    pop esi
    pop ebx
    ret
; -----| tokenize one input segment into packed tokens
_asmgz_dyn_tokenize:
    push ebx
    push ebp
    push esi
    push edi
    sub esp, 128
    mov ebx, edi
    mov eax, dword ptr [ebx + D_LEVEL]
    dec eax
    cmp eax, 8
    jbe L_dp_tk_level_ok
    mov eax, 8
L_dp_tk_level_ok:
    LOAD_ADDR edx, _asmgz_level_maxlen
    movzx ebp, word ptr [edx + eax*2]
    mov eax, dword ptr [ebx + D_AUX3]
    mov dword ptr [esp + 8], eax
    mov eax, dword ptr [ebx + D_HIST_LEN]
    mov dword ptr [esp + 4], eax
    mov eax, dword ptr [ebx + D_MATCH_DIST]
    mov dword ptr [esp + 16], eax
    mov eax, dword ptr [ebx + D_BUF_LEN]
    mov dword ptr [esp + 20], eax
    mov dword ptr [esp + 12], eax
    ; Clear the hash head table and rebuild it, plus the chain ring, from the
    ; 32 KiB history. The window shift does not need to adjust these again.
    lea edi, [ebx + D_HEAD]
    mov eax, 0ffffh
    mov ecx, D_HEAD_COUNT
L_dp_tk_clear_head:
    mov word ptr [edi], ax
    add edi, 2
    dec ecx
    jnz L_dp_tk_clear_head
    mov eax, dword ptr [esp + 4]
    test eax, eax
    jz L_dp_tk_rebuild_done
    lea esi, [ebx + D_WINDOW]
    xor edi, edi
L_dp_tk_rebuild_loop:
    mov eax, dword ptr [esi + edi]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx ecx, word ptr [ebx + eax*2 + D_HEAD]
    mov word ptr [ebx + eax*2 + D_HEAD], di
    mov edx, edi
    and edx, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + edx*2 + D_DYN_CHAIN], cx
    inc edi
    cmp edi, dword ptr [esp + 4]
    jb L_dp_tk_rebuild_loop
L_dp_tk_rebuild_done:
    cmp dword ptr [esp + 12], 3
    jb L_dp_tk_tail_start
    sub dword ptr [esp + 12], 2
L_dp_tk_count_loop:
    mov eax, dword ptr [esp + 4]
    cmp eax, dword ptr [esp + 12]
    jae L_dp_tk_count_tail
    ; Hash the current 4 bytes and insert the current position.
    lea edi, [ebx + eax + D_WINDOW]
    mov edx, dword ptr [edi]
    imul edx, edx, -7A143595h
    shr edx, 20
    movzx ecx, word ptr [ebx + edx*2 + D_HEAD]
    mov word ptr [ebx + edx*2 + D_HEAD], ax
    mov dword ptr [esp + 40], ecx
    mov esi, eax
    and esi, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + esi*2 + D_DYN_CHAIN], cx
    ; Longest match that fits in this segment and the level limit.
    mov eax, dword ptr [esp + 12]
    sub eax, dword ptr [esp + 4]
    add eax, 2
    cmp eax, 258
    jbe L_dp_tk_max_ok
    mov eax, 258
L_dp_tk_max_ok:
    cmp eax, ebp
    cmova eax, ebp
    mov dword ptr [esp + 24], eax
    ; A repeated last distance is checked directly.
    mov ecx, dword ptr [esp + 16]
    test ecx, ecx
    jz L_dp_tk_chain_start
    mov eax, dword ptr [esp + 4]
    cmp eax, ecx
    jb L_dp_tk_chain_start
    mov esi, eax
    sub esi, ecx
    mov edx, dword ptr [ebx + esi + D_WINDOW]
    cmp edx, dword ptr [edi]
    jne L_dp_tk_chain_start
    mov dword ptr [esp + 40], esi
    mov dword ptr [esp + 28], 2
    mov dword ptr [esp + 32], 0
    lea esi, [ebx + esi + D_WINDOW]
    xor edx, edx
    mov ecx, dword ptr [esp + 24]
L_dp_tk_rep_cmp4:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_rep_diff
    add edx, 4
    cmp edx, ecx
    jae L_dp_tk_rep_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_rep_diff
    add edx, 4
    cmp edx, ecx
    jb L_dp_tk_rep_cmp4
    jmp L_dp_tk_rep_cmp_done
L_dp_tk_rep_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
L_dp_tk_rep_cmp_done:
    mov eax, edx
    cmp eax, ecx
    jbe L_dp_tk_rep_len_ok
    mov eax, ecx
L_dp_tk_rep_len_ok:
    mov dword ptr [esp + 28], eax
    mov eax, dword ptr [esp + 16]
    mov dword ptr [esp + 32], eax
    jmp L_dp_tk_after_match_found
L_dp_tk_chain_start:
    mov dword ptr [esp + 28], 2
    mov dword ptr [esp + 32], 0
    mov dword ptr [esp + 36], DEFLATE_MAX_CHAIN
L_dp_tk_chain_loop:
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 0ffffh
    je L_dp_tk_chain_done
    mov eax, dword ptr [esp + 36]
    test eax, eax
    jz L_dp_tk_chain_done
    mov eax, dword ptr [esp + 4]
    sub eax, ecx
    jbe L_dp_tk_chain_done
    cmp eax, 32768
    ja L_dp_tk_chain_done
    lea esi, [ebx + ecx + D_WINDOW]
    mov al, byte ptr [esi]
    cmp al, byte ptr [edi]
    je L_dp_tk_chain_cmp
    mov eax, dword ptr [esp + 36]
    cmp eax, DEFLATE_MAX_CHAIN
    jne L_dp_tk_chain_next
    mov dword ptr [esp + 36], DEFLATE_CHAIN_GATE
    jmp L_dp_tk_chain_next
L_dp_tk_chain_cmp:
    xor edx, edx
    mov ecx, dword ptr [esp + 24]
L_dp_tk_cmp4:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_diff
    add edx, 4
    cmp edx, ecx
    jae L_dp_tk_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_diff
    add edx, 4
    cmp edx, ecx
    jb L_dp_tk_cmp4
    jmp L_dp_tk_cmp_done
L_dp_tk_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
L_dp_tk_cmp_done:
    mov eax, edx
    cmp eax, ecx
    jbe L_dp_tk_len_ok
    mov eax, ecx
L_dp_tk_len_ok:
    cmp eax, dword ptr [esp + 28]
    jbe L_dp_tk_chain_next
    mov dword ptr [esp + 28], eax
    mov edx, dword ptr [esp + 4]
    sub edx, dword ptr [esp + 40]
    mov dword ptr [esp + 32], edx
    cmp eax, dword ptr [esp + 24]
    jae L_dp_tk_chain_done
L_dp_tk_chain_next:
    dec dword ptr [esp + 36]
    mov eax, dword ptr [esp + 4]
    sub eax, dword ptr [esp + 40]
    cmp eax, DEFLATE_CHAIN_SIZE
    jae L_dp_tk_chain_done
    mov ecx, dword ptr [esp + 40]
    mov edx, ecx
    and ecx, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [ebx + ecx*2 + D_DYN_CHAIN]
    cmp ecx, edx
    jae L_dp_tk_chain_done
    mov dword ptr [esp + 40], ecx
    jmp L_dp_tk_chain_loop
L_dp_tk_chain_done:
    cmp dword ptr [esp + 32], 0
    je L_dp_tk_count_lit
L_dp_tk_after_match_found:
    ; Lazy check at the next position when the match can still grow.
    mov eax, dword ptr [esp + 28]
    cmp eax, dword ptr [esp + 24]
    jae L_dp_tk_emit_match
    mov edx, dword ptr [esp + 4]
    inc edx
    cmp edx, dword ptr [esp + 12]
    jae L_dp_tk_emit_match
    mov dword ptr [esp + 44], eax
    mov eax, dword ptr [esp + 32]
    mov dword ptr [esp + 48], eax
    mov eax, dword ptr [esp + 12]
    sub eax, dword ptr [esp + 4]
    add eax, 1
    cmp eax, 258
    jbe L_dp_tk_lazy_max_ok
    mov eax, 258
L_dp_tk_lazy_max_ok:
    cmp eax, ebp
    cmova eax, ebp
    mov dword ptr [esp + 52], eax
    mov edx, dword ptr [esp + 4]
    inc edx
    lea edi, [ebx + edx + D_WINDOW]
    mov eax, dword ptr [edi]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx eax, word ptr [ebx + eax*2 + D_HEAD]
    mov dword ptr [esp + 60], eax
    mov eax, dword ptr [esp + 44]
    mov dword ptr [esp + 64], eax
    mov dword ptr [esp + 68], 0
    mov dword ptr [esp + 36], DEFLATE_MAX_CHAIN
L_dp_tk_lazy_loop:
    mov ecx, dword ptr [esp + 60]
    cmp ecx, 0ffffh
    je L_dp_tk_lazy_done
    mov eax, dword ptr [esp + 36]
    test eax, eax
    jz L_dp_tk_lazy_done
    mov eax, dword ptr [esp + 4]
    inc eax
    sub eax, ecx
    jbe L_dp_tk_lazy_done
    cmp eax, 32768
    ja L_dp_tk_lazy_done
    lea esi, [ebx + ecx + D_WINDOW]
    mov al, byte ptr [esi]
    cmp al, byte ptr [edi]
    je L_dp_tk_lazy_cmp
    mov eax, dword ptr [esp + 36]
    cmp eax, DEFLATE_MAX_CHAIN
    jne L_dp_tk_lazy_next
    mov dword ptr [esp + 36], DEFLATE_CHAIN_GATE
    jmp L_dp_tk_lazy_next
L_dp_tk_lazy_cmp:
    xor edx, edx
    mov ecx, dword ptr [esp + 52]
L_dp_tk_lazy_cmp4:
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_lazy_diff
    add edx, 4
    cmp edx, ecx
    jae L_dp_tk_lazy_cmp_done
    mov eax, dword ptr [esi + edx]
    xor eax, dword ptr [edi + edx]
    jnz L_dp_tk_lazy_diff
    add edx, 4
    cmp edx, ecx
    jb L_dp_tk_lazy_cmp4
    jmp L_dp_tk_lazy_cmp_done
L_dp_tk_lazy_diff:
    bsf eax, eax
    shr eax, 3
    add edx, eax
L_dp_tk_lazy_cmp_done:
    mov eax, edx
    cmp eax, ecx
    jbe L_dp_tk_lazy_len_ok
    mov eax, ecx
L_dp_tk_lazy_len_ok:
    cmp eax, dword ptr [esp + 64]
    jbe L_dp_tk_lazy_next
    mov dword ptr [esp + 64], eax
    mov edx, dword ptr [esp + 4]
    inc edx
    sub edx, dword ptr [esp + 60]
    mov dword ptr [esp + 68], edx
    cmp eax, dword ptr [esp + 24]
    jae L_dp_tk_lazy_done
L_dp_tk_lazy_next:
    dec dword ptr [esp + 36]
    mov eax, dword ptr [esp + 4]
    inc eax
    sub eax, dword ptr [esp + 60]
    cmp eax, DEFLATE_CHAIN_SIZE
    jae L_dp_tk_lazy_done
    mov ecx, dword ptr [esp + 60]
    mov edx, ecx
    and ecx, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [ebx + ecx*2 + D_DYN_CHAIN]
    cmp ecx, edx
    jae L_dp_tk_lazy_done
    mov dword ptr [esp + 60], ecx
    jmp L_dp_tk_lazy_loop
L_dp_tk_lazy_done:
    mov eax, dword ptr [esp + 64]
    cmp eax, dword ptr [esp + 44]
    ja L_dp_tk_count_lit
    mov eax, dword ptr [esp + 48]
    mov dword ptr [esp + 32], eax
L_dp_tk_emit_match:
    mov eax, dword ptr [esp + 32]
    mov dword ptr [esp + 16], eax
    mov dword ptr [ebx + D_AUX], 1
    mov edx, dword ptr [esp + 28]
    mov ecx, edx
    or ecx, 8000h
    mov edi, dword ptr [esp + 8]
    mov word ptr [ebx + edi + D_DYN_TOKENS], cx
    mov word ptr [ebx + edi + D_DYN_TOKENS + 2], ax
    add dword ptr [esp + 8], 4
    ; Insert interior positions for short matches only.
    cmp edx, 32
    ja L_dp_tk_ins_done
    mov ecx, dword ptr [esp + 4]
    inc ecx
    mov esi, dword ptr [esp + 4]
    add esi, edx
    mov eax, dword ptr [ebx + D_BUF_LEN]
    sub eax, 3
    cmp esi, eax
    cmova esi, eax
    cmp ecx, esi
    jae L_dp_tk_ins_done
L_dp_tk_emit_hash_loop:
    mov eax, dword ptr [ebx + ecx + D_WINDOW]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx edx, word ptr [ebx + eax*2 + D_HEAD]
    mov word ptr [ebx + eax*2 + D_HEAD], cx
    mov edi, ecx
    and edi, DEFLATE_CHAIN_MASK
    mov word ptr [ebx + edi*2 + D_DYN_CHAIN], dx
    inc ecx
    cmp ecx, esi
    jb L_dp_tk_emit_hash_loop
L_dp_tk_ins_done:
    mov eax, dword ptr [esp + 28]
    add dword ptr [esp + 4], eax
    call _asmgz_len_code
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov eax, dword ptr [esp + 32]
    call _asmgz_dist_code
    inc word ptr [ebx + eax*2 + D_DYN_DIST_COUNT]
    jmp L_dp_tk_count_loop
L_dp_tk_count_lit:
    mov eax, dword ptr [esp + 4]
    movzx eax, byte ptr [ebx + eax + D_WINDOW]
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov edx, dword ptr [esp + 8]
    mov word ptr [ebx + edx + D_DYN_TOKENS], ax
    add dword ptr [esp + 8], 2
    inc dword ptr [esp + 4]
    jmp L_dp_tk_count_loop
L_dp_tk_count_tail:
    add dword ptr [esp + 12], 2
L_dp_tk_tail_start:
    mov eax, dword ptr [esp + 4]
    cmp eax, dword ptr [esp + 12]
    jae L_dp_tk_count_done
L_dp_tk_tail_lit:
    mov edx, dword ptr [esp + 4]
    movzx eax, byte ptr [ebx + edx + D_WINDOW]
    inc word ptr [ebx + eax*2 + D_DYN_LIT_COUNT]
    mov ecx, dword ptr [esp + 8]
    mov word ptr [ebx + ecx + D_DYN_TOKENS], ax
    add dword ptr [esp + 8], 2
    inc dword ptr [esp + 4]
    mov eax, dword ptr [esp + 4]
    cmp eax, dword ptr [esp + 12]
    jb L_dp_tk_tail_lit
L_dp_tk_count_done:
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

; -----| build trees for the accumulated tokens and choose coding
_asmgz_dyn_finish:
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
    call _asmgz_dyn_make_lens
    cmp eax, 2
    jl L_dp_fallback
    lea edi, [ebx + D_DYN_DIST_COUNT]
    mov esi, 30
    mov edx, 15
    lea ecx, [ebx + D_DYN_DIST_LENS]
    call _asmgz_dyn_make_lens
    test eax, eax
    js L_dp_fallback
    lea edi, [ebx + D_DYN_LIT_LENS]
    lea esi, [ebx + D_DYN_LIT_CODES]
    mov edx, 286
    call _asmgz_dyn_build_codes
    lea edi, [ebx + D_DYN_DIST_LENS]
    lea esi, [ebx + D_DYN_DIST_CODES]
    mov edx, 30
    call _asmgz_dyn_build_codes
    mov ecx, 285
L_dp_hlit_loop:
    cmp ecx, 257
    jb L_dp_hlit_min
    cmp byte ptr [ebx + ecx + D_DYN_LIT_LENS], 0
    jne L_dp_hlit_found
    dec ecx
    jmp L_dp_hlit_loop
L_dp_hlit_min:
    mov ecx, 256
L_dp_hlit_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HLIT], ecx
    mov ecx, 29
L_dp_hdist_loop:
    cmp ecx, 0
    jl L_dp_hdist_min
    cmp byte ptr [ebx + ecx + D_DYN_DIST_LENS], 0
    jne L_dp_hdist_found
    dec ecx
    jmp L_dp_hdist_loop
L_dp_hdist_min:
    mov ecx, 0
L_dp_hdist_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HDIST], ecx
    mov ecx, dword ptr [ebx + D_DYN_HLIT]
    mov dword ptr [esp + 24], ecx
    add ecx, dword ptr [ebx + D_DYN_HDIST]
    mov dword ptr [esp + 28], ecx
    mov dword ptr [esp + 32], 0
    mov dword ptr [esp + 36], 0
L_dp_rle_outer:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae L_dp_rle_done
    cmp eax, dword ptr [esp + 24]
    jae L_dp_rle_getd1
    movzx eax, byte ptr [ebx + eax + D_DYN_LIT_LENS]
    jmp L_dp_rle_got1
L_dp_rle_getd1:
    sub eax, dword ptr [esp + 24]
    movzx eax, byte ptr [ebx + eax + D_DYN_DIST_LENS]
L_dp_rle_got1:
    mov dword ptr [esp + 44], eax
    mov dword ptr [esp + 40], 1
    inc dword ptr [esp + 32]
L_dp_rle_count:
    mov eax, dword ptr [esp + 32]
    cmp eax, dword ptr [esp + 28]
    jae L_dp_rle_count_done
    cmp eax, dword ptr [esp + 24]
    jae L_dp_rle_getd2
    movzx eax, byte ptr [ebx + eax + D_DYN_LIT_LENS]
    jmp L_dp_rle_got2
L_dp_rle_getd2:
    sub eax, dword ptr [esp + 24]
    movzx eax, byte ptr [ebx + eax + D_DYN_DIST_LENS]
L_dp_rle_got2:
    cmp eax, dword ptr [esp + 44]
    jne L_dp_rle_count_done
    inc dword ptr [esp + 40]
    inc dword ptr [esp + 32]
    jmp L_dp_rle_count
L_dp_rle_count_done:
    cmp dword ptr [esp + 44], 0
    jne L_dp_rle_nonzero
L_dp_rle_z18_loop:
    cmp dword ptr [esp + 40], 11
    jb L_dp_rle_z17_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 138
    jbe L_dp_rle_z18_n
    mov ecx, 138
L_dp_rle_z18_n:
    mov edx, ecx
    sub edx, 11
    shl edx, 8
    or edx, 18
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp L_dp_rle_z18_loop
L_dp_rle_z17_loop:
    cmp dword ptr [esp + 40], 3
    jb L_dp_rle_zlit_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 10
    jbe L_dp_rle_z17_n
    mov ecx, 10
L_dp_rle_z17_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 17
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp L_dp_rle_z17_loop
L_dp_rle_zlit_loop:
    cmp dword ptr [esp + 40], 0
    jz L_dp_rle_outer
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], 0
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
    jmp L_dp_rle_zlit_loop
L_dp_rle_nonzero:
    mov eax, dword ptr [esp + 36]
    mov edx, dword ptr [esp + 44]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
L_dp_rle_n16_loop:
    cmp dword ptr [esp + 40], 3
    jb L_dp_rle_nlit_loop
    mov ecx, dword ptr [esp + 40]
    cmp ecx, 6
    jbe L_dp_rle_n16_n
    mov ecx, 6
L_dp_rle_n16_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 16
    mov eax, dword ptr [esp + 36]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    sub dword ptr [esp + 40], ecx
    jmp L_dp_rle_n16_loop
L_dp_rle_nlit_loop:
    cmp dword ptr [esp + 40], 0
    jz L_dp_rle_outer
    mov eax, dword ptr [esp + 36]
    mov edx, dword ptr [esp + 44]
    mov word ptr [ebx + eax*2 + D_DYN_RLE], dx
    inc dword ptr [esp + 36]
    dec dword ptr [esp + 40]
    jmp L_dp_rle_nlit_loop
L_dp_rle_done:
    mov eax, dword ptr [esp + 36]
    mov dword ptr [ebx + D_DYN_RLE_LEN], eax
    lea edi, [ebx + D_DYN_CL_COUNT]
    xor eax, eax
    mov ecx, 19
    rep stosw
    xor ecx, ecx
L_dp_cl_count_loop:
    cmp ecx, dword ptr [ebx + D_DYN_RLE_LEN]
    jae L_dp_cl_count_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_RLE]
    and eax, 0ffh
    inc word ptr [ebx + eax*2 + D_DYN_CL_COUNT]
    inc ecx
    jmp L_dp_cl_count_loop
L_dp_cl_count_done:
    lea edi, [ebx + D_DYN_CL_COUNT]
    mov esi, 19
    mov edx, 7
    lea ecx, [ebx + D_DYN_CL_LENS]
    call _asmgz_dyn_make_lens
    cmp eax, 2
    jl L_dp_fallback
    lea edi, [ebx + D_DYN_CL_LENS]
    lea esi, [ebx + D_DYN_CL_CODES]
    mov edx, 19
    call _asmgz_dyn_build_codes
    LOAD_ADDR esi, _asmgz_cl_order
    mov ecx, 18
L_dp_hclen_loop:
    cmp ecx, 3
    jbe L_dp_hclen_min
    movzx eax, byte ptr [esi + ecx]
    cmp byte ptr [ebx + eax + D_DYN_CL_LENS], 0
    jne L_dp_hclen_found
    dec ecx
    jmp L_dp_hclen_loop
L_dp_hclen_min:
    mov ecx, 3
L_dp_hclen_found:
    inc ecx
    mov dword ptr [ebx + D_DYN_HCLEN], ecx
    xor esi, esi
    xor ecx, ecx
L_dp_wlit:
    cmp ecx, 286
    jae L_dp_wlit_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_LIT_COUNT]
    test eax, eax
    jz L_dp_wlit_next
    movzx edx, byte ptr [ebx + ecx + D_DYN_LIT_LENS]
    imul eax, edx
    add esi, eax
L_dp_wlit_next:
    inc ecx
    jmp L_dp_wlit
L_dp_wlit_done:
    xor ecx, ecx
L_dp_wdist:
    cmp ecx, 30
    jae L_dp_wdist_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_DIST_COUNT]
    test eax, eax
    jz L_dp_wdist_next
    movzx edx, byte ptr [ebx + ecx + D_DYN_DIST_LENS]
    imul eax, edx
    add esi, eax
L_dp_wdist_next:
    inc ecx
    jmp L_dp_wdist
L_dp_wdist_done:
    mov eax, dword ptr [ebx + D_DYN_HCLEN]
    lea esi, [esi + eax*2]
    add esi, eax
    add esi, 17
    xor ecx, ecx
L_dp_wrle:
    cmp ecx, dword ptr [ebx + D_DYN_RLE_LEN]
    jae L_dp_wrle_done
    movzx eax, word ptr [ebx + ecx*2 + D_DYN_RLE]
    mov edx, eax
    and edx, 0ffh
    movzx eax, byte ptr [ebx + edx + D_DYN_CL_LENS]
    add esi, eax
    cmp edx, 16
    je L_dp_wrle16
    cmp edx, 17
    je L_dp_wrle17
    cmp edx, 18
    je L_dp_wrle18
    jmp L_dp_wrle_next
L_dp_wrle16:
    add esi, 2
    jmp L_dp_wrle_next
L_dp_wrle17:
    add esi, 3
    jmp L_dp_wrle_next
L_dp_wrle18:
    add esi, 7
L_dp_wrle_next:
    inc ecx
    jmp L_dp_wrle
L_dp_wrle_done:
    mov edi, ebx
    call _asmgz_dyn_stored_cost
    ; Matched stored blocks copy raw bytes from the 32 KiB window.
    cmp dword ptr [ebx + D_POS], DEFLATE_HISTORY
    jbe L_dp_cost_check
    cmp dword ptr [ebx + D_POS], DEFLATE_STORED_MAX
    ja L_dp_sel_dyn
    cmp dword ptr [ebx + D_AUX], 0
    jne L_dp_sel_dyn
L_dp_cost_check:
    cmp edx, esi
    jae L_dp_sel_dyn
    mov eax, 1
    jmp L_dp_ret
L_dp_sel_dyn:
    mov eax, 2
    jmp L_dp_ret
L_dp_fallback:
    ; Stored fallback can only copy from the window when the block fits.
    cmp dword ptr [ebx + D_POS], DEFLATE_HISTORY
    jbe L_dp_fb_stored
    cmp dword ptr [ebx + D_POS], DEFLATE_STORED_MAX
    ja L_dp_fb_bad
    cmp dword ptr [ebx + D_AUX], 0
    je L_dp_fb_stored
L_dp_fb_bad:
    mov eax, -1
    jmp L_dp_ret
L_dp_fb_stored:
    mov eax, 1
L_dp_ret:
    add esp, 128
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
PUBLIC _asmgz_deflate_init
; -----| initialise compressor state with the default level
_asmgz_deflate_init:
    push 0
    push 9
    push dword ptr [esp + 12]
    call _asmgz_deflate_init_format
    add esp, 12
    ret
PUBLIC _asmgz_deflate_init_level
; -----| initialise compressor state with a level
_asmgz_deflate_init_level:
    push 0
    push dword ptr [esp + 12]
    push dword ptr [esp + 12]
    call _asmgz_deflate_init_format
    add esp, 12
    ret
PUBLIC _asmgz_deflate_init_format
; -----| initialise compressor state with a level and format
_asmgz_deflate_init_format:
    mov eax, dword ptr [esp + 4]
    mov edx, dword ptr [esp + 8]
    mov ecx, dword ptr [esp + 12]
    test eax, eax
    jz L_dif_arg
    cmp edx, 1
    jb L_dif_arg
    cmp edx, 9
    ja L_dif_arg
    cmp ecx, 2
    ja L_dif_arg
    push ecx
    push edx
    push eax
    push eax
    call L_def_reset_entry
    add esp, 4
    pop eax
    pop edx
    pop ecx
    mov dword ptr [eax + D_LEVEL], edx
    mov dword ptr [eax + D_FORMAT], ecx
    xor eax, eax
    ret
L_dif_arg:
    mov eax, -1
    ret
PUBLIC _asmgz_deflate_reset
; -----| reset compressor state to the default level
_asmgz_deflate_reset:
L_def_reset_entry:
    push ebx
    push edi
    mov ebx, dword ptr [esp + 12]
    test ebx, ebx
    jz L_dr_arg
    mov edi, ebx
    xor eax, eax
    mov dword ptr [ebx + D_FORMAT], eax
    mov ecx, 22
    rep stosd
    mov dword ptr [ebx + D_CRC], -1
    call _asmgz_cpu_pclmul
    mov dword ptr [ebx + D_CRC_OPT], eax
    mov dword ptr [ebx + D_LEVEL], 9
    xor eax, eax
    pop edi
    pop ebx
    ret
L_dr_arg:
    mov eax, -1
    pop edi
    pop ebx
    ret
PUBLIC _asmgz_deflate
; -----| compress input to a gzip, zlib, or raw DEFLATE stream
_asmgz_deflate:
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
    jz L_def_err_arg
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
    jz L_def_dispatch
    cmp ebp, 1
    jne L_def_err_state
    mov dword ptr [ebx + D_FINISHING], 1
L_def_dispatch:
    mov eax, dword ptr [ebx + D_PHASE]
    cmp eax, DF_DYN_EOB
    ja L_def_err_state
    LOAD_ADDR edx, _asmgz_deflate_jt
    mov eax, dword ptr [edx + eax*4]
    add eax, edx
    jmp eax
L_df_head:
    mov eax, dword ptr [ebx + D_FORMAT]
    cmp eax, FMT_RAW
    je L_df_head_raw
    cmp eax, FMT_ZLIB
    je L_df_head_zlib
    cmp dword ptr [ebx + D_HDR_IDX], 0
    jne L_df_head_flush
    cmp dword ptr [ebx + D_CRC], -1
    je L_df_head_flush
    mov dword ptr [ebx + D_CRC], -1
    mov dword ptr [ebx + D_LEVEL], 9
    call _asmgz_cpu_pclmul
    mov dword ptr [ebx + D_CRC_OPT], eax
    jmp L_df_head_flush
L_df_head_zlib:
    mov dword ptr [ebx + D_CRC], 1
L_df_head_flush:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [ebx + D_HDR_IDX]
    cmp dword ptr [ebx + D_FORMAT], FMT_ZLIB
    je L_df_head_zsel
    cmp eax, 10
    jae L_df_head_done
    LOAD_ADDR edx, _asmgz_gzip_header
    jmp L_df_head_emit
L_df_head_zsel:
    cmp eax, 2
    jae L_df_head_done
    LOAD_ADDR edx, _asmgz_zlib_header
L_df_head_emit:
    movzx eax, byte ptr [edx + eax]
    mov edi, ebx
    mov ecx, 8
    xor edx, edx
    call _asmgz_def_put
    inc dword ptr [ebx + D_HDR_IDX]
    jmp L_df_head_flush
L_df_head_raw:
    jmp L_df_head_done
L_df_head_done:
    mov dword ptr [ebx + D_HIST_LEN], 0
    mov dword ptr [ebx + D_MATCH_DIST], 0
    lea edi, [ebx + D_HEAD]
    mov eax, 0ffffh
    mov ecx, D_HEAD_COUNT
    rep stosw
    mov edi, ebx
    call _asmgz_dyn_clear_block
    mov dword ptr [ebx + D_PHASE], DF_FILL
L_df_fill:
L_df_fill_loop:
    mov ecx, dword ptr [ebx + D_BUF_LEN]
    mov eax, dword ptr [ebx + D_HIST_LEN]
    add eax, DEFLATE_SEGMENT
    cmp ecx, eax
    jae L_df_fill_ready
    mov edx, dword ptr [ebx + D_INLEFT]
    test edx, edx
    jz L_df_fill_ready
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
    je L_df_fill_loop
    cmp ecx, FMT_ZLIB
    je L_df_fill_adler
    push edx
    push esi
    push dword ptr [ebx + D_CRC]
    cmp dword ptr [ebx + D_CRC_OPT], 0
    je L_df_fill_crc_tab
    call _asmgz_crc_pclmul
    jmp L_df_crc_done
L_df_fill_crc_tab:
    call _asmgz_crc_raw
L_df_crc_done:
    add esp, 12
    mov dword ptr [ebx + D_CRC], eax
    jmp L_df_fill_loop
L_df_fill_adler:
    push edx
    push esi
    push dword ptr [ebx + D_CRC]
    call _asmgz_adler32_update
    add esp, 12
    mov dword ptr [ebx + D_CRC], eax
    jmp L_df_fill_loop
L_df_fill_ready:
    mov eax, dword ptr [ebx + D_BUF_LEN]
    mov ecx, dword ptr [ebx + D_HIST_LEN]
    mov edx, eax
    sub edx, ecx
    test edx, edx
    jz L_df_no_segment
    cmp edx, DEFLATE_SEGMENT
    je L_df_do_segment
    cmp dword ptr [ebx + D_FINISHING], 0
    je L_def_need_in
    jmp L_df_do_segment
L_df_no_segment:
    cmp dword ptr [ebx + D_FINISHING], 0
    je L_def_need_in
    mov ecx, 1
    jmp L_df_set_final
L_df_do_segment:
    add dword ptr [ebx + D_POS], edx
    mov edi, ebx
    call _asmgz_dyn_tokenize
    mov edi, ebx
    call _asmgz_dyn_shift
    cmp dword ptr [ebx + D_FINISHING], 0
    je L_df_check_cap
    cmp dword ptr [ebx + D_INLEFT], 0
    jne L_df_check_cap
    mov ecx, 1
    jmp L_df_set_final
L_df_check_cap:
    cmp dword ptr [ebx + D_AUX3], DEFLATE_TOKEN_FLUSH
    jbe L_df_fill
    xor ecx, ecx
L_df_set_final:
    mov dword ptr [ebx + D_BLOCK_FINAL], ecx
    mov dword ptr [ebx + D_PHASE], DF_BLOCK
L_df_block:
    mov edi, ebx
    call _asmgz_dyn_finish
    cmp eax, 2
    je L_df_choose_dynamic
    cmp eax, 1
    jne L_def_err_state
L_df_choose_stored:
    mov eax, dword ptr [ebx + D_POS]
    mov dword ptr [ebx + D_AUX2], eax
    mov dword ptr [ebx + D_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_ST_HDR
    jmp L_def_dispatch
L_df_choose_dynamic:
    mov dword ptr [ebx + D_PHASE], DF_DYN_HDR
    jmp L_def_dispatch
L_df_st_hdr:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov ecx, dword ptr [ebx + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    lea esi, [ecx + 3]
    mov eax, dword ptr [ebx + D_AUX2]
    movzx eax, ax
    mov edx, eax
    not edx
    and edx, 0ffffh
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
    call _asmgz_def_put
    mov dword ptr [ebx + D_PHASE], DF_ST_COPY
L_df_st_copy:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 0
    jne L_def_need_out
L_df_st_copy_loop:
    mov edx, dword ptr [ebx + D_AUX2]
    sub edx, dword ptr [ebx + D_POS]
    jz L_df_st_copy_done
    mov eax, dword ptr [ebx + D_OUTLEFT]
    test eax, eax
    jz L_def_need_out
    cmp eax, edx
    cmovb edx, eax
    mov dword ptr [esp + 16], edx
    mov edi, dword ptr [ebx + D_OUTPTR]
    cmp dword ptr [ebx + D_AUX], 0
    jne L_df_st_copy_window
    mov esi, dword ptr [ebx + D_POS]
    lea esi, [ebx + esi*2 + D_DYN_TOKENS]
    mov ecx, edx
L_df_st_copy_lit:
    mov al, byte ptr [esi]
    mov byte ptr [edi], al
    add esi, 2
    inc edi
    dec ecx
    jnz L_df_st_copy_lit
    jmp L_df_st_copy_done_bytes
L_df_st_copy_window:
    mov esi, dword ptr [ebx + D_HIST_LEN]
    sub esi, dword ptr [ebx + D_AUX2]
    add esi, dword ptr [ebx + D_POS]
    lea esi, [ebx + esi + D_WINDOW]
    mov ecx, edx
    rep movsb
L_df_st_copy_done_bytes:
    mov eax, dword ptr [esp + 16]
    add dword ptr [ebx + D_OUTPTR], eax
    sub dword ptr [ebx + D_OUTLEFT], eax
    add dword ptr [ebx + D_POS], eax
    jmp L_df_st_copy_loop
L_df_st_copy_done:
    cmp dword ptr [ebx + D_BLOCK_FINAL], 0
    jne L_df_st_final
    mov dword ptr [ebx + D_PHASE], DF_NEXT
    jmp L_def_dispatch
L_df_st_final:
    mov dword ptr [ebx + D_PHASE], DF_PAD
    jmp L_def_dispatch
L_df_dyn_hdr:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [ebx + D_BLOCK_FINAL]
    or eax, 4
    mov ecx, 3
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HLIT]
    sub eax, 257
    mov ecx, 5
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HDIST]
    dec eax
    mov ecx, 5
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov eax, dword ptr [ebx + D_DYN_HCLEN]
    sub eax, 4
    mov ecx, 4
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov dword ptr [ebx + D_DYN_IDX], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_CL
L_df_dyn_cl:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [ebx + D_DYN_IDX]
    cmp eax, dword ptr [ebx + D_DYN_HCLEN]
    jae L_df_dyn_cl_done
    LOAD_ADDR edx, _asmgz_cl_order
    movzx edx, byte ptr [edx + eax]
    movzx eax, byte ptr [ebx + edx + D_DYN_CL_LENS]
    mov ecx, 3
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    inc dword ptr [ebx + D_DYN_IDX]
    jmp L_df_dyn_cl
L_df_dyn_cl_done:
    mov dword ptr [ebx + D_DYN_RLE_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_RLE
L_df_dyn_rle:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [ebx + D_DYN_RLE_POS]
    cmp eax, dword ptr [ebx + D_DYN_RLE_LEN]
    jae L_df_dyn_rle_done
    movzx edx, word ptr [ebx + eax*2 + D_DYN_RLE]
    mov ecx, edx
    shr ecx, 8
    mov dword ptr [ebx + D_AUX], ecx
    and edx, 0ffh
    mov dword ptr [ebx + D_AUX2], edx
    movzx ecx, byte ptr [ebx + edx + D_DYN_CL_LENS]
    test ecx, ecx
    jz L_def_err_state
    movzx eax, word ptr [ebx + edx*2 + D_DYN_CL_CODES]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov edx, dword ptr [ebx + D_AUX2]
    xor ecx, ecx
    cmp edx, 16
    je L_df_dyn_rle16
    cmp edx, 17
    je L_df_dyn_rle17
    cmp edx, 18
    je L_df_dyn_rle18
    jmp L_df_dyn_rle_done_bits
L_df_dyn_rle16:
    mov ecx, 2
    jmp L_df_dyn_rle_done_bits
L_df_dyn_rle17:
    mov ecx, 3
    jmp L_df_dyn_rle_done_bits
L_df_dyn_rle18:
    mov ecx, 7
L_df_dyn_rle_done_bits:
    test ecx, ecx
    jz L_df_dyn_rle_advance
    mov eax, dword ptr [ebx + D_AUX]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
L_df_dyn_rle_advance:
    inc dword ptr [ebx + D_DYN_RLE_POS]
    jmp L_df_dyn_rle
L_df_dyn_rle_done:
    mov dword ptr [ebx + D_POS], 0
    mov dword ptr [ebx + D_PHASE], DF_DYN_TOK
L_df_dyn_tok:
L_df_tok_loop:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [ebx + D_POS]
    cmp eax, dword ptr [ebx + D_AUX3]
    jae L_df_dyn_eob
    movzx edx, word ptr [ebx + eax + D_DYN_TOKENS]
    add eax, 2
    test edx, 8000h
    jz L_df_dyn_lit
    movzx ecx, word ptr [ebx + eax + D_DYN_TOKENS]
    add eax, 2
    and edx, 7fffh
    mov dword ptr [ebx + D_POS], eax
    mov dword ptr [ebx + D_MATCH_DIST], ecx
    mov eax, edx
    call _asmgz_len_code
    mov dword ptr [esp + 20], edx
    mov dword ptr [esp + 24], ecx
    mov edx, eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov ecx, dword ptr [esp + 24]
    test ecx, ecx
    jz L_df_dyn_no_lenextra
    mov eax, dword ptr [esp + 20]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
L_df_dyn_no_lenextra:
    mov eax, dword ptr [ebx + D_MATCH_DIST]
    call _asmgz_dist_code
    mov dword ptr [esp + 20], edx
    mov dword ptr [esp + 24], ecx
    mov edx, eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_DIST_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_DIST_CODES]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    mov ecx, dword ptr [esp + 24]
    test ecx, ecx
    jz L_df_tok_loop
    mov eax, dword ptr [esp + 20]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    jmp L_df_tok_loop
L_df_dyn_lit:
    mov dword ptr [ebx + D_POS], eax
    movzx ecx, byte ptr [ebx + edx + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [ebx + edx*2 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    jmp L_df_tok_loop
L_df_tok_bad:
    jmp L_def_err_state
L_df_dyn_eob:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    movzx ecx, byte ptr [ebx + 256 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_def_err_state
    movzx eax, word ptr [ebx + 512 + D_DYN_LIT_CODES]
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    cmp dword ptr [ebx + D_BLOCK_FINAL], 0
    jne L_df_dyn_final
    mov dword ptr [ebx + D_PHASE], DF_NEXT
    jmp L_def_dispatch
L_df_dyn_final:
    mov dword ptr [ebx + D_PHASE], DF_PAD
L_df_pad:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    mov ecx, dword ptr [ebx + D_OCNT]
    neg ecx
    and ecx, 7
    add dword ptr [ebx + D_OCNT], ecx
    mov dword ptr [ebx + D_PHASE], DF_TRAILER
    jmp L_def_dispatch
L_df_next:
    mov edi, ebx
    call _asmgz_dyn_clear_block
    mov dword ptr [ebx + D_PHASE], DF_FILL
    jmp L_def_dispatch
L_df_trailer:
L_df_trailer_loop:
    mov edi, ebx
    call _asmgz_def_flush
    cmp dword ptr [ebx + D_OCNT], 8
    jae L_def_need_out
    cmp dword ptr [ebx + D_FORMAT], FMT_RAW
    je L_df_trailer_done
    mov eax, dword ptr [ebx + D_TR_IDX]
    cmp dword ptr [ebx + D_FORMAT], FMT_ZLIB
    je L_df_ztrailer
    cmp eax, 8
    jae L_df_trailer_done
    mov ecx, eax
    cmp ecx, 4
    jae L_df_tr_isize
    mov edx, dword ptr [ebx + D_CRC]
    not edx
    jmp L_df_tr_shift
L_df_tr_isize:
    mov edx, dword ptr [ebx + D_TOTAL_IN]
    sub ecx, 4
    jmp L_df_tr_shift
L_df_ztrailer:
    cmp eax, 4
    jae L_df_trailer_done
    mov ecx, 3
    sub ecx, eax
    mov edx, dword ptr [ebx + D_CRC]
L_df_tr_shift:
    shl ecx, 3
    shr edx, cl
    movzx eax, dl
    mov ecx, 8
    xor edx, edx
    mov edi, ebx
    call _asmgz_def_put
    inc dword ptr [ebx + D_TR_IDX]
    jmp L_df_trailer_loop
L_df_trailer_done:
    mov dword ptr [ebx + D_PHASE], DF_DONE
    jmp L_def_ret_done
L_df_done:
    jmp L_def_ret_done
L_def_need_in:
    mov eax, 2
    jmp L_def_ret
L_def_need_out:
    mov eax, 3
    jmp L_def_ret
L_def_err_arg:
    mov eax, -1
    jmp L_def_out_sync
L_def_err_state:
    mov eax, -7
    jmp L_def_ret
L_def_ret_done:
    mov eax, 1
L_def_ret:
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
L_def_out_sync:
    add esp, 128
    pop edi
    pop esi
    pop ebp
    pop ebx
    ret
; -----| deflate phase jump table
_asmgz_deflate_jt:
    dd L_df_head - _asmgz_deflate_jt
    dd L_df_fill - _asmgz_deflate_jt
    dd L_df_block - _asmgz_deflate_jt
    dd L_df_st_hdr - _asmgz_deflate_jt
    dd L_df_st_copy - _asmgz_deflate_jt
    dd L_df_pad - _asmgz_deflate_jt
    dd L_df_trailer - _asmgz_deflate_jt
    dd L_df_next - _asmgz_deflate_jt
    dd L_df_done - _asmgz_deflate_jt
    dd L_df_dyn_hdr - _asmgz_deflate_jt
    dd L_df_dyn_cl - _asmgz_deflate_jt
    dd L_df_dyn_rle - _asmgz_deflate_jt
    dd L_df_dyn_tok - _asmgz_deflate_jt
    dd L_df_dyn_eob - _asmgz_deflate_jt

        END
