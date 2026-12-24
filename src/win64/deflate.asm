; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_cl_order:BYTE
        EXTERN asmgz_cpu_pclmul:PROC
        EXTERN asmgz_crc_pclmul:PROC
        EXTERN asmgz_crc_raw:PROC
        EXTERN asmgz_adler32_update:PROC
        EXTERN asmgz_gzip_header:BYTE
        EXTERN asmgz_zlib_header:BYTE
        EXTERN asmgz_level_maxlen:BYTE
        EXTERN asmgz_rev4:BYTE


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
D_INLEFT EQU 80
D_OUTPTR EQU 88
D_OUTLEFT EQU 96
D_WINDOW EQU 104
D_HEAD EQU 65640
D_HEAD_COUNT EQU 4096

; -----| dynamic-Huffman state offsets
D_DYN_LIT_COUNT EQU 73832
D_DYN_DIST_COUNT EQU 74404
D_DYN_CL_COUNT EQU 74464
D_DYN_LIT_LENS EQU 74502
D_DYN_DIST_LENS EQU 74788
D_DYN_CL_LENS EQU 74818
D_DYN_LIT_CODES EQU 74838
D_DYN_DIST_CODES EQU 75410
D_DYN_CL_CODES EQU 75470
D_DYN_RLE EQU 75508
D_DYN_RLE_LEN EQU 76140
D_DYN_HLIT EQU 76144
D_DYN_HDIST EQU 76148
D_DYN_HCLEN EQU 76152
D_DYN_IDX EQU 76156
D_DYN_RLE_POS EQU 76160
D_DYN_TOKENS EQU 76164
D_FORMAT EQU 207236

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
asmgz_def_flush:
    mov r8, qword ptr [rdi + D_OUTPTR]
    mov r9, qword ptr [rdi + D_OUTLEFT]
    mov rax, qword ptr [rdi + D_OBITS]
    mov ecx, dword ptr [rdi + D_OCNT]
L_df_flush_loop:
    cmp ecx, 8
    jb L_df_flush_done
    test r9, r9
    jz L_df_flush_done
    mov byte ptr [r8], al
    inc r8
    dec r9
    shr rax, 8
    sub ecx, 8
    jmp L_df_flush_loop
L_df_flush_done:
    mov qword ptr [rdi + D_OUTPTR], r8
    mov qword ptr [rdi + D_OUTLEFT], r9
    mov qword ptr [rdi + D_OBITS], rax
    mov dword ptr [rdi + D_OCNT], ecx
    ret
; -----| append bits to the output bit buffer
asmgz_def_put:
    mov r9d, ecx
    mov ecx, dword ptr [rdi + D_OCNT]
    shl rax, cl
    or qword ptr [rdi + D_OBITS], rax
    add dword ptr [rdi + D_OCNT], r9d
    ret
; -----| map match length to symbol and extra bits
asmgz_len_code:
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
    sub eax, 11
    lea r8d, [rax + 8]
    bsr ecx, r8d
    sub ecx, 2
    mov r9d, 4
    shl r9d, cl
    sub r9d, 8
    sub eax, r9d
    mov r10d, eax
    shr eax, cl
    mov edx, ecx
    shl edx, 2
    add edx, 261
    add edx, eax
    mov eax, edx
    mov r8d, 1
    shl r8d, cl
    dec r8d
    mov edx, r10d
    and edx, r8d
    ret
; -----| map match distance to symbol and extra bits
asmgz_dist_code:
    cmp eax, 4
    ja L_dc_gt4
    dec eax
    xor edx, edx
    xor ecx, ecx
    ret
L_dc_gt4:
    mov r8d, eax
    dec eax
    bsr ecx, eax
    dec ecx
    mov r9d, 2
    shl r9d, cl
    inc r9d
    mov eax, r8d
    sub eax, r9d
    mov r10d, eax
    shr eax, cl
    mov edx, ecx
    shl edx, 1
    add edx, 2
    add edx, eax
    mov eax, edx
    mov r8d, 1
    shl r8d, cl
    dec r8d
    mov edx, r10d
    and edx, r8d
    ret
; -----| estimate the bit cost of a stored block
asmgz_dyn_stored_cost:
    mov ecx, dword ptr [rdi + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    mov edx, dword ptr [rdi + D_POS]
    shl edx, 3
    lea edx, [rdx + rcx + 35]
    ret
; -----| build length-limited Huffman code lengths
asmgz_dyn_make_lens:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov r11, rsp
    sub r11, 4088
    and r11, -4096
    mov r10, rsp
    and r10, -4096
L_dml_probe:
    cmp r11, r10
    jae L_dml_probe_done
    sub r10, 4096
    cmp byte ptr [r10], 0
    jmp L_dml_probe
L_dml_probe_done:
    sub rsp, 4088
    mov r15, rdi
    mov r12d, esi
    mov r13d, edx
    mov r14, rcx
    mov rdi, r14
    xor eax, eax
    mov ecx, r12d
    rep stosb
    xor ebp, ebp
    xor ebx, ebx
L_dml_init:
    cmp ebx, r12d
    jae L_dml_init_done
    movzx eax, word ptr [r15 + rbx*2]
    test eax, eax
    jz L_dml_init_zero
    mov dword ptr [rsp + rbx*4], eax
    mov word ptr [rsp + rbx*2 + 2288], 0ffffh
    mov word ptr [rsp + rbp*2 + 3432], bx
    inc ebp
    jmp L_dml_init_next
L_dml_init_zero:
    mov dword ptr [rsp + rbx*4], 0
    mov word ptr [rsp + rbx*2 + 2288], 0fffeh
L_dml_init_next:
    inc ebx
    jmp L_dml_init
L_dml_init_done:
    test ebp, ebp
    jz L_dml_ret_zero
    cmp ebp, 1
    je L_dml_single
    xor ebx, ebx
L_dml_sort_outer:
    cmp ebx, ebp
    jae L_dml_tree_start
    movzx eax, word ptr [rsp + rbx*2 + 3432]
    movzx edx, word ptr [r15 + rax*2]
    mov ecx, ebx
L_dml_sort_inner:
    test ecx, ecx
    jz L_dml_sort_place
    movzx r8d, word ptr [rsp + rcx*2 + 3430]
    movzx r9d, word ptr [r15 + r8*2]
    cmp r9d, edx
    jbe L_dml_sort_place
    mov word ptr [rsp + rcx*2 + 3432], r8w
    dec ecx
    jmp L_dml_sort_inner
L_dml_sort_place:
    mov word ptr [rsp + rcx*2 + 3432], ax
    inc ebx
    jmp L_dml_sort_outer
L_dml_tree_start:
    xor r8d, r8d
    mov r9d, r12d
    mov r10d, r12d
    mov r11d, ebp
    dec r11d
L_dml_merge:
    test r11d, r11d
    jz L_dml_tree_done
    mov ecx, 0ffffffffh
    cmp r8d, ebp
    jae L_dml_p1_intchk
    movzx eax, word ptr [rsp + r8*2 + 3432]
    movzx ecx, word ptr [r15 + rax*2]
L_dml_p1_intchk:
    mov edx, 0ffffffffh
    cmp r9d, r10d
    jae L_dml_p1_choose
    mov edx, dword ptr [rsp + r9*4]
L_dml_p1_choose:
    cmp ecx, edx
    ja L_dml_p1_take_int
    mov ebx, eax
    mov edi, ecx
    inc r8d
    jmp L_dml_p1_done
L_dml_p1_take_int:
    mov ebx, r9d
    mov edi, edx
    inc r9d
L_dml_p1_done:
    mov ecx, 0ffffffffh
    cmp r8d, ebp
    jae L_dml_p2_intchk
    movzx eax, word ptr [rsp + r8*2 + 3432]
    movzx ecx, word ptr [r15 + rax*2]
L_dml_p2_intchk:
    mov edx, 0ffffffffh
    cmp r9d, r10d
    jae L_dml_p2_choose
    mov edx, dword ptr [rsp + r9*4]
L_dml_p2_choose:
    cmp ecx, edx
    ja L_dml_p2_take_int
    mov esi, eax
    mov edx, ecx
    inc r8d
    jmp L_dml_p2_done
L_dml_p2_take_int:
    mov esi, r9d
    inc r9d
L_dml_p2_done:
    mov eax, edi
    add eax, edx
    mov dword ptr [rsp + r10*4], eax
    mov word ptr [rsp + r10*2 + 2288], 0ffffh
    mov word ptr [rsp + rbx*2 + 2288], r10w
    mov word ptr [rsp + rsi*2 + 2288], r10w
    inc r10d
    dec r11d
    jmp L_dml_merge
L_dml_tree_done:
    xor eax, eax
    mov qword ptr [rsp + 4004], rax
    mov qword ptr [rsp + 4012], rax
    mov qword ptr [rsp + 4020], rax
    mov qword ptr [rsp + 4028], rax
    xor ebx, ebx
L_dml_depth_loop:
    cmp ebx, r12d
    jae L_dml_depth_done
    cmp word ptr [rsp + rbx*2 + 2288], 0fffeh
    je L_dml_depth_next
    xor edx, edx
    mov eax, ebx
L_dml_parent:
    movzx ecx, word ptr [rsp + rax*2 + 2288]
    cmp ecx, 0ffffh
    je L_dml_depth_got
    inc edx
    mov eax, ecx
    jmp L_dml_parent
L_dml_depth_got:
    cmp edx, r13d
    jbe L_dml_no_clamp
    mov edx, r13d
L_dml_no_clamp:
    inc word ptr [rsp + rdx*2 + 4004]
L_dml_depth_next:
    inc ebx
    jmp L_dml_depth_loop
L_dml_depth_done:
    mov r8d, 1
    mov ecx, r13d
    shl r8d, cl
    xor r9d, r9d
    mov r10d, 1
L_dml_kraft:
    cmp r10d, r13d
    ja L_dml_kraft_done
    movzx eax, word ptr [rsp + r10*2 + 4004]
    mov ecx, r13d
    sub ecx, r10d
    shl eax, cl
    add r9d, eax
    inc r10d
    jmp L_dml_kraft
L_dml_kraft_done:
    sub r9d, r8d
    jle L_dml_assign_start
L_dml_fix:
    mov ecx, r13d
    dec ecx
L_dml_find_bits:
    cmp ecx, 1
    jl L_dml_bad
    cmp word ptr [rsp + rcx*2 + 4004], 0
    jne L_dml_found_bits
    dec ecx
    jmp L_dml_find_bits
L_dml_found_bits:
    dec word ptr [rsp + rcx*2 + 4004]
    add word ptr [rsp + rcx*2 + 4006], 2
    dec word ptr [rsp + r13*2 + 4004]
    dec r9d
    jg L_dml_fix
L_dml_assign_start:
    xor ebx, ebx
    mov ecx, r13d
L_dml_assign_bits:
    test ecx, ecx
    jz L_dml_assign_done
    movzx edx, word ptr [rsp + rcx*2 + 4004]
    test edx, edx
    jz L_dml_next_bits
L_dml_assign_one:
    movzx eax, word ptr [rsp + rbx*2 + 3432]
    mov byte ptr [r14 + rax], cl
    inc ebx
    dec edx
    jnz L_dml_assign_one
L_dml_next_bits:
    dec ecx
    jmp L_dml_assign_bits
L_dml_assign_done:
    mov eax, ebp
    jmp L_dml_ret
L_dml_single:
    movzx eax, word ptr [rsp + 3432]
    mov byte ptr [r14 + rax], 1
    mov eax, 1
    jmp L_dml_ret
L_dml_ret_zero:
    xor eax, eax
    jmp L_dml_ret
L_dml_bad:
    mov eax, -1
L_dml_ret:
    add rsp, 4088
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; -----| build canonical Huffman codes
asmgz_dyn_build_codes:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 64
    mov r12, rdi
    mov r13, rsi
    mov r14d, edx
    xor eax, eax
    mov qword ptr [rsp], rax
    mov qword ptr [rsp + 8], rax
    mov qword ptr [rsp + 16], rax
    mov qword ptr [rsp + 24], rax
    mov qword ptr [rsp + 32], rax
    mov qword ptr [rsp + 40], rax
    mov qword ptr [rsp + 48], rax
    mov qword ptr [rsp + 56], rax
    xor ebx, ebx
L_dbc_count:
    cmp ebx, r14d
    jae L_dbc_count_done
    movzx eax, byte ptr [r12 + rbx]
    test eax, eax
    jz L_dbc_count_next
    inc word ptr [rsp + rax*2]
L_dbc_count_next:
    inc ebx
    jmp L_dbc_count
L_dbc_count_done:
    xor eax, eax
    mov ecx, 1
L_dbc_next:
    cmp ecx, 15
    ja L_dbc_next_done
    movzx edx, word ptr [rsp + rcx*2 - 2]
    add eax, edx
    shl eax, 1
    mov word ptr [rsp + 32 + rcx*2], ax
    inc ecx
    jmp L_dbc_next
L_dbc_next_done:
    xor ebx, ebx
    lea r11, asmgz_rev4
L_dbc_sym:
    cmp ebx, r14d
    jae L_dbc_done
    movzx ecx, byte ptr [r12 + rbx]
    test ecx, ecx
    jz L_dbc_sym_next
    movzx eax, word ptr [rsp + 32 + rcx*2]
    lea edx, [rax + 1]
    mov word ptr [rsp + 32 + rcx*2], dx
    movzx r8d, al
    mov r9d, eax
    shr r9d, 8
    mov r10d, r8d
    and r10d, 0Fh
    shr r8d, 4
    movzx r8d, byte ptr [r11 + r8]
    movzx r10d, byte ptr [r11 + r10]
    shl r10d, 4
    or r8d, r10d
    mov r10d, r9d
    and r10d, 0Fh
    shr r9d, 4
    movzx r9d, byte ptr [r11 + r9]
    movzx r10d, byte ptr [r11 + r10]
    shl r10d, 4
    or r9d, r10d
    shl r8d, 8
    or r8d, r9d
    neg ecx
    add ecx, 16
    shr r8d, cl
    mov word ptr [r13 + rbx*2], r8w
L_dbc_sym_next:
    inc ebx
    jmp L_dbc_sym
L_dbc_done:
    add rsp, 64
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
; -----| clear per-block token state and symbol counts
asmgz_dyn_clear_block:
    mov dword ptr [rdi + D_POS], 0
    mov dword ptr [rdi + D_AUX], 0
    mov dword ptr [rdi + D_AUX3], 0
    mov dword ptr [rdi + D_BLOCK_FINAL], 0
    lea rdi, [rdi + D_DYN_LIT_COUNT]
    xor eax, eax
    mov ecx, 335
    rep stosw
    ret
; -----| keep the last 32 KiB of window history and fix hash positions
asmgz_dyn_shift:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, dword ptr [rbx + D_BUF_LEN]
    cmp eax, DEFLATE_HISTORY
    jbe L_sh_keep
    lea r12d, [rax - DEFLATE_HISTORY]
    lea rsi, [rbx + r12 + D_WINDOW]
    lea rdi, [rbx + D_WINDOW]
    mov ecx, DEFLATE_HISTORY
    rep movsb
    lea rdi, [rbx + D_HEAD]
    xor ecx, ecx
L_sh_loop:
    movzx eax, word ptr [rdi + rcx*2]
    cmp eax, 0ffffh
    je L_sh_next
    cmp eax, r12d
    jb L_sh_drop
    sub eax, r12d
    mov word ptr [rdi + rcx*2], ax
    jmp L_sh_next
L_sh_drop:
    mov word ptr [rdi + rcx*2], 0ffffh
L_sh_next:
    inc ecx
    cmp ecx, D_HEAD_COUNT
    jb L_sh_loop
    mov eax, DEFLATE_HISTORY
L_sh_keep:
    mov dword ptr [rbx + D_HIST_LEN], eax
    mov dword ptr [rbx + D_BUF_LEN], eax
    pop r12
    pop rbx
    ret
; -----| tokenize one input segment into packed tokens
asmgz_dyn_tokenize:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov rbx, rdi
    mov eax, dword ptr [rbx + D_LEVEL]
    dec eax
    cmp eax, 8
    jbe L_dp_tk_level_ok
    mov eax, 8
L_dp_tk_level_ok:
    lea rdx, asmgz_level_maxlen
    movzx ebp, word ptr [rdx + rax*2]
    mov r12d, dword ptr [rbx + D_AUX3]
    mov r13d, dword ptr [rbx + D_HIST_LEN]
    mov edi, dword ptr [rbx + D_MATCH_DIST]
    mov r14d, dword ptr [rbx + D_BUF_LEN]
    ; Clear the hash head table and rebuild it, plus the chain ring, from the
    ; 32 KiB history. The window shift does not need to adjust these again.
    lea rdx, [rbx + D_HEAD]
    mov eax, 0ffffh
    mov ecx, D_HEAD_COUNT
L_dp_tk_clear_head:
    mov word ptr [rdx], ax
    add rdx, 2
    dec ecx
    jnz L_dp_tk_clear_head
    test r13d, r13d
    jz L_dp_tk_rebuild_done
    lea r8, [rbx + D_WINDOW]
    xor r11d, r11d
L_dp_tk_rebuild_loop:
    mov eax, dword ptr [r8 + r11]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], r11w
    mov edx, r11d
    and edx, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + rdx*2 + D_DYN_CHAIN], cx
    inc r11d
    cmp r11d, r13d
    jb L_dp_tk_rebuild_loop
L_dp_tk_rebuild_done:
    cmp r14d, 3
    jb L_dp_tk_tail_start
    sub r14d, 2
L_dp_tk_count_loop:
    cmp r13d, r14d
    jae L_dp_tk_count_tail
    ; Hash the current 4 bytes and insert the current position.
    lea rdx, [rbx + r13 + D_WINDOW]
    mov eax, dword ptr [rdx]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], r13w
    mov r10d, r13d
    and r10d, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + r10*2 + D_DYN_CHAIN], cx
    ; Longest match that fits in this segment and the level limit.
    mov r10d, r14d
    sub r10d, r13d
    add r10d, 2
    cmp r10d, 258
    jbe L_dp_tk_max_ok
    mov r10d, 258
L_dp_tk_max_ok:
    cmp r10d, ebp
    cmova r10d, ebp
    ; A repeated last distance is checked directly.
    test edi, edi
    jz L_dp_tk_chain_start
    cmp r13d, edi
    jb L_dp_tk_chain_start
    mov r9d, r13d
    sub r9d, edi
    lea rsi, [rbx + r9 + D_WINDOW]
    mov r11d, dword ptr [rsi]
    cmp r11d, dword ptr [rdx]
    jne L_dp_tk_chain_start
    mov ecx, r9d
    mov r9d, 2
    xor r15d, r15d
    xor eax, eax
L_dp_tk_rep_cmp:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_rep_diff
    add eax, 8
    cmp eax, r10d
    jae L_dp_tk_rep_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_rep_diff
    add eax, 8
    cmp eax, r10d
    jb L_dp_tk_rep_cmp
    jmp L_dp_tk_rep_cmp_done
L_dp_tk_rep_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
L_dp_tk_rep_cmp_done:
    cmp eax, r10d
    jbe L_dp_tk_rep_len_ok
    mov eax, r10d
L_dp_tk_rep_len_ok:
    mov r9d, eax
    mov r15d, edi
    jmp L_dp_tk_after_match_found
L_dp_tk_chain_start:
    mov r9d, 2
    xor r15d, r15d
    mov r8d, DEFLATE_MAX_CHAIN
L_dp_tk_chain_loop:
    cmp ecx, 0ffffh
    je L_dp_tk_chain_done
    test r8d, r8d
    jz L_dp_tk_chain_done
    mov eax, r13d
    sub eax, ecx
    jbe L_dp_tk_chain_done
    cmp eax, 32768
    ja L_dp_tk_chain_done
    lea rsi, [rbx + rcx + D_WINDOW]
    mov r11b, byte ptr [rsi]
    cmp r11b, byte ptr [rdx]
    je L_dp_tk_chain_cmp
    cmp r8d, DEFLATE_MAX_CHAIN
    jne L_dp_tk_chain_next
    mov r8d, DEFLATE_CHAIN_GATE
    jmp L_dp_tk_chain_next
L_dp_tk_chain_cmp:
    xor eax, eax
L_dp_tk_cmp8:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_diff
    add eax, 8
    cmp eax, r10d
    jae L_dp_tk_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_diff
    add eax, 8
    cmp eax, r10d
    jb L_dp_tk_cmp8
    jmp L_dp_tk_cmp_done
L_dp_tk_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
L_dp_tk_cmp_done:
    cmp eax, r10d
    jbe L_dp_tk_len_ok
    mov eax, r10d
L_dp_tk_len_ok:
    cmp eax, r9d
    jbe L_dp_tk_chain_next
    mov r9d, eax
    mov r15d, r13d
    sub r15d, ecx
    cmp eax, r10d
    jae L_dp_tk_chain_done
L_dp_tk_chain_next:
    dec r8d
    mov eax, r13d
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae L_dp_tk_chain_done
    mov esi, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [rbx + rax*2 + D_DYN_CHAIN]
    cmp ecx, esi
    jae L_dp_tk_chain_done
    jmp L_dp_tk_chain_loop
L_dp_tk_chain_done:
    test r15d, r15d
    jz L_dp_tk_count_lit
L_dp_tk_after_match_found:
    ; Lazy check at the next position when the match can still grow.
    cmp r9d, r10d
    jae L_dp_tk_emit_match
    lea eax, [r13 + 1]
    cmp eax, r14d
    jae L_dp_tk_emit_match
    mov dword ptr [rsp + 32], r9d
    mov dword ptr [rsp + 36], r15d
    mov r10d, r14d
    sub r10d, r13d
    add r10d, 1
    cmp r10d, 258
    jbe L_dp_tk_lazy_max_ok
    mov r10d, 258
L_dp_tk_lazy_max_ok:
    cmp r10d, ebp
    cmova r10d, ebp
    lea rdx, [rbx + r13 + D_WINDOW + 1]
    mov eax, dword ptr [rdx]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov r9d, dword ptr [rsp + 32]
    xor r15d, r15d
    mov r8d, DEFLATE_MAX_CHAIN
L_dp_tk_lazy_loop:
    cmp ecx, 0ffffh
    je L_dp_tk_lazy_done
    test r8d, r8d
    jz L_dp_tk_lazy_done
    lea eax, [r13 + 1]
    sub eax, ecx
    jbe L_dp_tk_lazy_done
    cmp eax, 32768
    ja L_dp_tk_lazy_done
    lea rsi, [rbx + rcx + D_WINDOW]
    mov r11b, byte ptr [rsi]
    cmp r11b, byte ptr [rdx]
    je L_dp_tk_lazy_cmp
    cmp r8d, DEFLATE_MAX_CHAIN
    jne L_dp_tk_lazy_next
    mov r8d, DEFLATE_CHAIN_GATE
    jmp L_dp_tk_lazy_next
L_dp_tk_lazy_cmp:
    xor eax, eax
L_dp_tk_lazy_cmp8:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_lazy_diff
    add eax, 8
    cmp eax, r10d
    jae L_dp_tk_lazy_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz L_dp_tk_lazy_diff
    add eax, 8
    cmp eax, r10d
    jb L_dp_tk_lazy_cmp8
    jmp L_dp_tk_lazy_cmp_done
L_dp_tk_lazy_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
L_dp_tk_lazy_cmp_done:
    cmp eax, r10d
    jbe L_dp_tk_lazy_len_ok
    mov eax, r10d
L_dp_tk_lazy_len_ok:
    cmp eax, r9d
    jbe L_dp_tk_lazy_next
    mov r9d, eax
    lea r15d, [r13 + 1]
    sub r15d, ecx
    cmp eax, r10d
    jae L_dp_tk_lazy_done
L_dp_tk_lazy_next:
    dec r8d
    lea eax, [r13 + 1]
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae L_dp_tk_lazy_done
    mov esi, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [rbx + rax*2 + D_DYN_CHAIN]
    cmp ecx, esi
    jae L_dp_tk_lazy_done
    jmp L_dp_tk_lazy_loop
L_dp_tk_lazy_done:
    cmp r9d, dword ptr [rsp + 32]
    ja L_dp_tk_count_lit
    mov r9d, dword ptr [rsp + 32]
    mov r15d, dword ptr [rsp + 36]
L_dp_tk_emit_match:
    mov edi, r15d
    mov dword ptr [rbx + D_AUX], 1
    mov r11d, r9d
    or r11d, 8000h
    mov word ptr [rbx + r12 + D_DYN_TOKENS], r11w
    mov word ptr [rbx + r12 + D_DYN_TOKENS + 2], r15w
    add r12d, 4
    ; Insert interior positions for short matches only.
    cmp r9d, 32
    ja L_dp_tk_ins_done
    lea ecx, [r13 + 1]
    lea r8d, [r13 + r9]
    mov r10d, dword ptr [rbx + D_BUF_LEN]
    sub r10d, 3
    cmp r8d, r10d
    cmova r8d, r10d
    lea rsi, [rbx + D_WINDOW]
    cmp ecx, r8d
    jae L_dp_tk_ins_done
L_dp_tk_emit_hash_loop:
    mov eax, dword ptr [rsi + rcx]
    imul eax, eax, -7A143595h
    shr eax, 20
    movzx r10d, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], cx
    mov r11d, ecx
    and r11d, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + r11*2 + D_DYN_CHAIN], r10w
    inc ecx
    cmp ecx, r8d
    jb L_dp_tk_emit_hash_loop
L_dp_tk_ins_done:
    add r13d, r9d
    mov eax, r9d
    call asmgz_len_code
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov eax, r15d
    call asmgz_dist_code
    inc word ptr [rbx + rax*2 + D_DYN_DIST_COUNT]
    jmp L_dp_tk_count_loop
L_dp_tk_count_lit:
    movzx eax, byte ptr [rbx + r13 + D_WINDOW]
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov word ptr [rbx + r12 + D_DYN_TOKENS], ax
    add r12d, 2
    inc r13d
    jmp L_dp_tk_count_loop
L_dp_tk_count_tail:
    add r14d, 2
L_dp_tk_tail_start:
    cmp r13d, r14d
    jae L_dp_tk_count_done
L_dp_tk_tail_lit:
    movzx eax, byte ptr [rbx + r13 + D_WINDOW]
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov word ptr [rbx + r12 + D_DYN_TOKENS], ax
    add r12d, 2
    inc r13d
    cmp r13d, r14d
    jb L_dp_tk_tail_lit
L_dp_tk_count_done:
    mov dword ptr [rbx + D_AUX3], r12d
    mov dword ptr [rbx + D_MATCH_DIST], edi
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; -----| build trees for the accumulated tokens and choose coding
asmgz_dyn_finish:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov rbx, rdi
    mov r12d, dword ptr [rbx + D_AUX3]
    inc word ptr [rbx + 512 + D_DYN_LIT_COUNT]
    lea rdi, [rbx + D_DYN_LIT_COUNT]
    mov esi, 286
    mov edx, 15
    lea rcx, [rbx + D_DYN_LIT_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl L_dp_fallback
    lea rdi, [rbx + D_DYN_DIST_COUNT]
    mov esi, 30
    mov edx, 15
    lea rcx, [rbx + D_DYN_DIST_LENS]
    call asmgz_dyn_make_lens
    test eax, eax
    js L_dp_fallback
    lea rdi, [rbx + D_DYN_LIT_LENS]
    lea rsi, [rbx + D_DYN_LIT_CODES]
    mov edx, 286
    call asmgz_dyn_build_codes
    lea rdi, [rbx + D_DYN_DIST_LENS]
    lea rsi, [rbx + D_DYN_DIST_CODES]
    mov edx, 30
    call asmgz_dyn_build_codes
    mov ecx, 285
L_dp_hlit_loop:
    cmp ecx, 257
    jb L_dp_hlit_min
    cmp byte ptr [rbx + rcx + D_DYN_LIT_LENS], 0
    jne L_dp_hlit_found
    dec ecx
    jmp L_dp_hlit_loop
L_dp_hlit_min:
    mov ecx, 256
L_dp_hlit_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HLIT], ecx
    mov ecx, 29
L_dp_hdist_loop:
    cmp ecx, 0
    jl L_dp_hdist_min
    cmp byte ptr [rbx + rcx + D_DYN_DIST_LENS], 0
    jne L_dp_hdist_found
    dec ecx
    jmp L_dp_hdist_loop
L_dp_hdist_min:
    mov ecx, 0
L_dp_hdist_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HDIST], ecx
    mov r15d, dword ptr [rbx + D_DYN_HLIT]
    mov r12d, r15d
    add r12d, dword ptr [rbx + D_DYN_HDIST]
    xor r13d, r13d
    xor r14d, r14d
L_dp_rle_outer:
    cmp r13d, r12d
    jae L_dp_rle_done
    cmp r13d, r15d
    jae L_dp_rle_getd1
    movzx r9d, byte ptr [rbx + r13 + D_DYN_LIT_LENS]
    jmp L_dp_rle_got1
L_dp_rle_getd1:
    mov eax, r13d
    sub eax, r15d
    movzx r9d, byte ptr [rbx + rax + D_DYN_DIST_LENS]
L_dp_rle_got1:
    mov r8d, 1
    inc r13d
L_dp_rle_count:
    cmp r13d, r12d
    jae L_dp_rle_count_done
    cmp r13d, r15d
    jae L_dp_rle_getd2
    movzx r10d, byte ptr [rbx + r13 + D_DYN_LIT_LENS]
    jmp L_dp_rle_got2
L_dp_rle_getd2:
    mov eax, r13d
    sub eax, r15d
    movzx r10d, byte ptr [rbx + rax + D_DYN_DIST_LENS]
L_dp_rle_got2:
    cmp r10d, r9d
    jne L_dp_rle_count_done
    inc r8d
    inc r13d
    jmp L_dp_rle_count
L_dp_rle_count_done:
    test r9d, r9d
    jnz L_dp_rle_nonzero
L_dp_rle_z18_loop:
    cmp r8d, 11
    jb L_dp_rle_z17_loop
    mov ecx, r8d
    cmp ecx, 138
    jbe L_dp_rle_z18_n
    mov ecx, 138
L_dp_rle_z18_n:
    mov edx, ecx
    sub edx, 11
    shl edx, 8
    or edx, 18
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp L_dp_rle_z18_loop
L_dp_rle_z17_loop:
    cmp r8d, 3
    jb L_dp_rle_zlit_loop
    mov ecx, r8d
    cmp ecx, 10
    jbe L_dp_rle_z17_n
    mov ecx, 10
L_dp_rle_z17_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 17
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp L_dp_rle_z17_loop
L_dp_rle_zlit_loop:
    test r8d, r8d
    jz L_dp_rle_outer
    xor edx, edx
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
    jmp L_dp_rle_zlit_loop
L_dp_rle_nonzero:
    mov edx, r9d
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
L_dp_rle_n16_loop:
    cmp r8d, 3
    jb L_dp_rle_nlit_loop
    mov ecx, r8d
    cmp ecx, 6
    jbe L_dp_rle_n16_n
    mov ecx, 6
L_dp_rle_n16_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 16
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp L_dp_rle_n16_loop
L_dp_rle_nlit_loop:
    test r8d, r8d
    jz L_dp_rle_outer
    mov edx, r9d
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
    jmp L_dp_rle_nlit_loop
L_dp_rle_done:
    mov dword ptr [rbx + D_DYN_RLE_LEN], r14d
    lea rdi, [rbx + D_DYN_CL_COUNT]
    xor eax, eax
    mov ecx, 19
    rep stosw
    xor ecx, ecx
L_dp_cl_count_loop:
    cmp ecx, r14d
    jae L_dp_cl_count_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_RLE]
    and eax, 0ffh
    inc word ptr [rbx + rax*2 + D_DYN_CL_COUNT]
    inc ecx
    jmp L_dp_cl_count_loop
L_dp_cl_count_done:
    lea rdi, [rbx + D_DYN_CL_COUNT]
    mov esi, 19
    mov edx, 7
    lea rcx, [rbx + D_DYN_CL_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl L_dp_fallback
    lea rdi, [rbx + D_DYN_CL_LENS]
    lea rsi, [rbx + D_DYN_CL_CODES]
    mov edx, 19
    call asmgz_dyn_build_codes
    lea rsi, asmgz_cl_order
    mov ecx, 18
L_dp_hclen_loop:
    cmp ecx, 3
    jbe L_dp_hclen_min
    movzx eax, byte ptr [rsi + rcx]
    cmp byte ptr [rbx + rax + D_DYN_CL_LENS], 0
    jne L_dp_hclen_found
    dec ecx
    jmp L_dp_hclen_loop
L_dp_hclen_min:
    mov ecx, 3
L_dp_hclen_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HCLEN], ecx
    xor r8d, r8d
    xor ecx, ecx
L_dp_wlit:
    cmp ecx, 286
    jae L_dp_wlit_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_LIT_COUNT]
    test eax, eax
    jz L_dp_wlit_next
    movzx edx, byte ptr [rbx + rcx + D_DYN_LIT_LENS]
    imul eax, edx
    add r8d, eax
L_dp_wlit_next:
    inc ecx
    jmp L_dp_wlit
L_dp_wlit_done:
    xor ecx, ecx
L_dp_wdist:
    cmp ecx, 30
    jae L_dp_wdist_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_DIST_COUNT]
    test eax, eax
    jz L_dp_wdist_next
    movzx edx, byte ptr [rbx + rcx + D_DYN_DIST_LENS]
    imul eax, edx
    add r8d, eax
L_dp_wdist_next:
    inc ecx
    jmp L_dp_wdist
L_dp_wdist_done:
    mov eax, dword ptr [rbx + D_DYN_HCLEN]
    lea r8d, [r8 + rax*2]
    add r8d, eax
    add r8d, 17
    xor ecx, ecx
L_dp_wrle:
    cmp ecx, r14d
    jae L_dp_wrle_done
    movzx r9d, word ptr [rbx + rcx*2 + D_DYN_RLE]
    mov edx, r9d
    and edx, 0ffh
    movzx eax, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    add r8d, eax
    cmp edx, 16
    je L_dp_wrle16
    cmp edx, 17
    je L_dp_wrle17
    cmp edx, 18
    je L_dp_wrle18
    jmp L_dp_wrle_next
L_dp_wrle16:
    add r8d, 2
    jmp L_dp_wrle_next
L_dp_wrle17:
    add r8d, 3
    jmp L_dp_wrle_next
L_dp_wrle18:
    add r8d, 7
L_dp_wrle_next:
    inc ecx
    jmp L_dp_wrle
L_dp_wrle_done:
    mov rdi, rbx
    call asmgz_dyn_stored_cost
    ; Matched stored blocks copy raw bytes from the 32 KiB window.
    cmp dword ptr [rbx + D_POS], DEFLATE_HISTORY
    jbe L_dp_cost_check
    cmp dword ptr [rbx + D_POS], DEFLATE_STORED_MAX
    ja L_dp_sel_dyn
    cmp dword ptr [rbx + D_AUX], 0
    jne L_dp_sel_dyn
L_dp_cost_check:
    cmp edx, r8d
    jae L_dp_sel_dyn
    mov eax, 1
    jmp L_dp_ret
L_dp_sel_dyn:
    mov eax, 2
    jmp L_dp_ret
L_dp_fallback:
    ; Stored fallback can only copy from the window when the block fits.
    cmp dword ptr [rbx + D_POS], DEFLATE_HISTORY
    jbe L_dp_fb_stored
    cmp dword ptr [rbx + D_POS], DEFLATE_STORED_MAX
    ja L_dp_fb_bad
    cmp dword ptr [rbx + D_AUX], 0
    je L_dp_fb_stored
L_dp_fb_bad:
    mov eax, -1
    jmp L_dp_ret
L_dp_fb_stored:
    mov eax, 1
L_dp_ret:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
PUBLIC asmgz_deflate_init
; -----| initialise compressor state with the default level
asmgz_deflate_init:
    mov edx, 9
    xor r8d, r8d
    jmp asmgz_deflate_init_format
PUBLIC asmgz_deflate_init_level
; -----| initialise compressor state with a level
asmgz_deflate_init_level:
    xor r8d, r8d
    jmp asmgz_deflate_init_format
PUBLIC asmgz_deflate_init_format
; -----| initialise compressor state with a level and format
asmgz_deflate_init_format:
    test rcx, rcx
    jz L_dif_arg
    cmp edx, 1
    jb L_dif_arg
    cmp edx, 9
    ja L_dif_arg
    cmp r8d, 2
    ja L_dif_arg
    push rdi
    push rsi
    push rbx
    sub rsp, 32
    mov rdi, rcx
    mov esi, edx
    mov ebx, r8d
    call asmgz_deflate_reset
    mov dword ptr [rdi + D_LEVEL], esi
    mov dword ptr [rdi + D_FORMAT], ebx
    xor eax, eax
    add rsp, 32
    pop rbx
    pop rsi
    pop rdi
    ret
L_dif_arg:
    mov eax, -1
    ret
PUBLIC asmgz_deflate_reset
; -----| reset compressor state to the default level
asmgz_deflate_reset:
    push rdi
    sub rsp, 32
    mov rdi, rcx
    test rdi, rdi
    jz L_dr_arg
    xor eax, eax
    mov dword ptr [rdi + D_FORMAT], eax
    mov ecx, 13
    rep stosq
    mov dword ptr [rdi - 92], -1
    call asmgz_cpu_pclmul
    mov dword ptr [rdi - 60], eax
    mov dword ptr [rdi - 44], 9
    xor eax, eax
    add rsp, 32
    pop rdi
    ret
L_dr_arg:
    mov eax, -1
    add rsp, 32
    pop rdi
    ret
; -----| deflate phase jump table
asmgz_deflate_jt     dd L_df_head - asmgz_deflate_jt
    dd L_df_fill - asmgz_deflate_jt
    dd L_df_block - asmgz_deflate_jt
    dd L_df_st_hdr - asmgz_deflate_jt
    dd L_df_st_copy - asmgz_deflate_jt
    dd L_df_pad - asmgz_deflate_jt
    dd L_df_trailer - asmgz_deflate_jt
    dd L_df_next - asmgz_deflate_jt
    dd L_df_done - asmgz_deflate_jt
    dd L_df_dyn_hdr - asmgz_deflate_jt
    dd L_df_dyn_cl - asmgz_deflate_jt
    dd L_df_dyn_rle - asmgz_deflate_jt
    dd L_df_dyn_tok - asmgz_deflate_jt
    dd L_df_dyn_eob - asmgz_deflate_jt
PUBLIC asmgz_deflate
; -----| compress input to a gzip, zlib, or raw DEFLATE stream
asmgz_deflate:
    mov r10, qword ptr [rsp + 40]
    mov r11d, dword ptr [rsp + 48]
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
    mov qword ptr [rsp], rdx
    mov qword ptr [rsp + 8], r8
    mov qword ptr [rsp + 16], r9
    mov qword ptr [rsp + 24], r10
    test rbx, rbx
    jz L_def_err_arg
    mov rax, qword ptr [rdx]
    mov qword ptr [rbx + D_INPTR], rax
    mov rax, qword ptr [r8]
    mov qword ptr [rbx + D_INLEFT], rax
    mov rax, qword ptr [r9]
    mov qword ptr [rbx + D_OUTPTR], rax
    mov rax, qword ptr [r10]
    mov qword ptr [rbx + D_OUTLEFT], rax
    test r11d, r11d
    jz L_def_dispatch
    cmp r11d, 1
    jne L_def_err_state
    mov dword ptr [rbx + D_FINISHING], 1
L_def_dispatch:
    mov eax, dword ptr [rbx + D_PHASE]
    cmp eax, DF_DYN_EOB
    ja L_def_err_state
    lea rdx, asmgz_deflate_jt
    movsxd rax, dword ptr [rdx + rax*4]
    add rax, rdx
    jmp rax
L_df_head:
    mov eax, dword ptr [rbx + D_FORMAT]
    cmp eax, FMT_RAW
    je L_df_head_raw
    cmp eax, FMT_ZLIB
    je L_df_head_zlib
    cmp dword ptr [rbx + D_HDR_IDX], 0
    jne L_df_head_flush
    cmp dword ptr [rbx + D_CRC], -1
    je L_df_head_flush
    mov dword ptr [rbx + D_CRC], -1
    mov dword ptr [rbx + D_LEVEL], 9
    sub rsp, 32
    call asmgz_cpu_pclmul
    add rsp, 32
    mov dword ptr [rbx + D_CRC_OPT], eax
    jmp L_df_head_flush
L_df_head_zlib:
    mov dword ptr [rbx + D_CRC], 1
L_df_head_flush:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [rbx + D_HDR_IDX]
    cmp dword ptr [rbx + D_FORMAT], FMT_ZLIB
    je L_df_head_zsel
    cmp eax, 10
    jae L_df_head_done
    lea rdx, asmgz_gzip_header
    jmp L_df_head_emit
L_df_head_zsel:
    cmp eax, 2
    jae L_df_head_done
    lea rdx, asmgz_zlib_header
L_df_head_emit:
    movzx eax, byte ptr [rdx + rax]
    mov rdi, rbx
    mov ecx, 8
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    inc dword ptr [rbx + D_HDR_IDX]
    jmp L_df_head_flush
L_df_head_raw:
    jmp L_df_head_done
L_df_head_done:
    mov dword ptr [rbx + D_HIST_LEN], 0
    mov dword ptr [rbx + D_MATCH_DIST], 0
    lea rdi, [rbx + D_HEAD]
    mov eax, 0ffffh
    mov ecx, D_HEAD_COUNT
    rep stosw
    mov rdi, rbx
    sub rsp, 32
    call asmgz_dyn_clear_block
    add rsp, 32
    mov dword ptr [rbx + D_PHASE], DF_FILL
L_df_fill:
L_df_fill_loop:
    mov ecx, dword ptr [rbx + D_BUF_LEN]
    mov eax, dword ptr [rbx + D_HIST_LEN]
    add eax, DEFLATE_SEGMENT
    cmp ecx, eax
    jae L_df_fill_ready
    mov rdx, qword ptr [rbx + D_INLEFT]
    test rdx, rdx
    jz L_df_fill_ready
    sub eax, ecx
    cmp rdx, rax
    cmovb rax, rdx
    mov r8, rax
    mov r9, qword ptr [rbx + D_INPTR]
    lea rdi, [rbx + rcx + D_WINDOW]
    mov rsi, r9
    mov rcx, rax
    rep movsb
    add qword ptr [rbx + D_INPTR], r8
    sub qword ptr [rbx + D_INLEFT], r8
    mov eax, dword ptr [rbx + D_BUF_LEN]
    add eax, r8d
    mov dword ptr [rbx + D_BUF_LEN], eax
    add dword ptr [rbx + D_TOTAL_IN], r8d
    mov eax, dword ptr [rbx + D_CRC]
    mov rsi, r9
    mov rdx, r8
    mov ecx, dword ptr [rbx + D_FORMAT]
    cmp ecx, FMT_RAW
    je L_df_crc_done
    cmp ecx, FMT_ZLIB
    je L_df_fill_adler
    cmp dword ptr [rbx + D_CRC_OPT], 0
    je L_df_fill_crc_tab
    sub rsp, 32
    call asmgz_crc_pclmul
    add rsp, 32
    jmp L_df_crc_done
L_df_fill_crc_tab:
    sub rsp, 32
    call asmgz_crc_raw
    add rsp, 32
    jmp L_df_crc_done
L_df_fill_adler:
    sub rsp, 32
    call asmgz_adler32_update
    add rsp, 32
L_df_crc_done:
    mov dword ptr [rbx + D_CRC], eax
    jmp L_df_fill_loop
L_df_fill_ready:
    mov eax, dword ptr [rbx + D_BUF_LEN]
    mov ecx, dword ptr [rbx + D_HIST_LEN]
    mov edx, eax
    sub edx, ecx
    test edx, edx
    jz L_df_no_segment
    cmp edx, DEFLATE_SEGMENT
    je L_df_do_segment
    cmp dword ptr [rbx + D_FINISHING], 0
    je L_def_need_in
    jmp L_df_do_segment
L_df_no_segment:
    cmp dword ptr [rbx + D_FINISHING], 0
    je L_def_need_in
    mov ecx, 1
    jmp L_df_set_final
L_df_do_segment:
    add dword ptr [rbx + D_POS], edx
    mov rdi, rbx
    sub rsp, 32
    call asmgz_dyn_tokenize
    add rsp, 32
    mov rdi, rbx
    sub rsp, 32
    call asmgz_dyn_shift
    add rsp, 32
    cmp dword ptr [rbx + D_FINISHING], 0
    je L_df_check_cap
    cmp qword ptr [rbx + D_INLEFT], 0
    jne L_df_check_cap
    mov ecx, 1
    jmp L_df_set_final
L_df_check_cap:
    cmp dword ptr [rbx + D_AUX3], DEFLATE_TOKEN_FLUSH
    jbe L_df_fill
    xor ecx, ecx
L_df_set_final:
    mov dword ptr [rbx + D_BLOCK_FINAL], ecx
    mov dword ptr [rbx + D_PHASE], DF_BLOCK
L_df_block:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_dyn_finish
    add rsp, 32
    cmp eax, 2
    je L_df_choose_dynamic
    cmp eax, 1
    jne L_def_err_state
L_df_choose_stored:
    mov eax, dword ptr [rbx + D_POS]
    mov dword ptr [rbx + D_AUX2], eax
    mov dword ptr [rbx + D_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_ST_HDR
    jmp L_def_dispatch
L_df_choose_dynamic:
    mov dword ptr [rbx + D_PHASE], DF_DYN_HDR
    jmp L_def_dispatch
L_df_st_hdr:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov ecx, dword ptr [rbx + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    lea r8d, [rcx + 3]
    mov eax, dword ptr [rbx + D_AUX2]
    movzx eax, ax
    mov edx, eax
    not edx
    and edx, 0ffffh
    shl edx, 16
    or eax, edx
    mov ecx, r8d
    shl rax, cl
    mov edx, dword ptr [rbx + D_BLOCK_FINAL]
    or rax, rdx
    lea ecx, [r8 + 32]
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov dword ptr [rbx + D_PHASE], DF_ST_COPY
L_df_st_copy:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 0
    jne L_def_need_out
L_df_st_copy_loop:
    mov r9d, dword ptr [rbx + D_AUX2]
    sub r9d, dword ptr [rbx + D_POS]
    jz L_df_st_copy_done
    mov r10, qword ptr [rbx + D_OUTLEFT]
    test r10, r10
    jz L_def_need_out
    mov ecx, r9d
    cmp r10, rcx
    cmovb rcx, r10
    mov r8, rcx
    mov rdi, qword ptr [rbx + D_OUTPTR]
    cmp dword ptr [rbx + D_AUX], 0
    jne L_df_st_copy_window
    mov eax, dword ptr [rbx + D_POS]
    lea rsi, [rbx + rax*2 + D_DYN_TOKENS]
L_df_st_copy_lit:
    mov al, byte ptr [rsi]
    mov byte ptr [rdi], al
    add rsi, 2
    inc rdi
    dec rcx
    jnz L_df_st_copy_lit
    jmp L_df_st_copy_done_bytes
L_df_st_copy_window:
    mov eax, dword ptr [rbx + D_HIST_LEN]
    sub eax, dword ptr [rbx + D_AUX2]
    add eax, dword ptr [rbx + D_POS]
    lea rsi, [rbx + rax + D_WINDOW]
    rep movsb
L_df_st_copy_done_bytes:
    add qword ptr [rbx + D_OUTPTR], r8
    sub qword ptr [rbx + D_OUTLEFT], r8
    add dword ptr [rbx + D_POS], r8d
    jmp L_df_st_copy_loop
L_df_st_copy_done:
    cmp dword ptr [rbx + D_BLOCK_FINAL], 0
    jne L_df_st_final
    mov dword ptr [rbx + D_PHASE], DF_NEXT
    jmp L_def_dispatch
L_df_st_final:
    mov dword ptr [rbx + D_PHASE], DF_PAD
    jmp L_def_dispatch
L_df_dyn_hdr:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [rbx + D_BLOCK_FINAL]
    or eax, 4
    mov ecx, 3
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov eax, dword ptr [rbx + D_DYN_HLIT]
    sub eax, 257
    mov ecx, 5
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov eax, dword ptr [rbx + D_DYN_HDIST]
    dec eax
    mov ecx, 5
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov eax, dword ptr [rbx + D_DYN_HCLEN]
    sub eax, 4
    mov ecx, 4
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov dword ptr [rbx + D_DYN_IDX], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_CL
L_df_dyn_cl:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [rbx + D_DYN_IDX]
    cmp eax, dword ptr [rbx + D_DYN_HCLEN]
    jae L_df_dyn_cl_done
    lea rdx, asmgz_cl_order
    movzx edx, byte ptr [rdx + rax]
    movzx eax, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    mov ecx, 3
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    inc dword ptr [rbx + D_DYN_IDX]
    jmp L_df_dyn_cl
L_df_dyn_cl_done:
    mov dword ptr [rbx + D_DYN_RLE_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_RLE
L_df_dyn_rle:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov eax, dword ptr [rbx + D_DYN_RLE_POS]
    cmp eax, dword ptr [rbx + D_DYN_RLE_LEN]
    jae L_df_dyn_rle_done
    movzx edx, word ptr [rbx + rax*2 + D_DYN_RLE]
    mov r9d, edx
    shr r9d, 8
    mov dword ptr [rbx + D_AUX], r9d
    and edx, 0ffh
    mov dword ptr [rbx + D_AUX2], edx
    movzx ecx, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    test ecx, ecx
    jz L_def_err_state
    movzx eax, word ptr [rbx + rdx*2 + D_DYN_CL_CODES]
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    mov edx, dword ptr [rbx + D_AUX2]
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
    mov eax, dword ptr [rbx + D_AUX]
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
L_df_dyn_rle_advance:
    inc dword ptr [rbx + D_DYN_RLE_POS]
    jmp L_df_dyn_rle
L_df_dyn_rle_done:
    mov dword ptr [rbx + D_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_TOK
L_df_dyn_tok:
    mov r12, qword ptr [rbx + D_OUTPTR]
    mov r13, qword ptr [rbx + D_OUTLEFT]
    mov r14, qword ptr [rbx + D_OBITS]
    mov r15d, dword ptr [rbx + D_OCNT]
    mov ebp, dword ptr [rbx + D_POS]
L_df_tok_loop:
    cmp r15d, 8
    jb L_df_tok_room
    test r13, r13
    jz L_df_tok_outfull
L_df_tok_flush:
    mov byte ptr [r12], r14b
    inc r12
    dec r13
    shr r14, 8
    sub r15d, 8
    cmp r15d, 8
    jb L_df_tok_room
    test r13, r13
    jnz L_df_tok_flush
L_df_tok_outfull:
    sub rsp, 32
    call L_df_tok_sync
    add rsp, 32
    jmp L_def_need_out
L_df_tok_room:
    cmp ebp, dword ptr [rbx + D_AUX3]
    jae L_df_tok_done
    movzx r9d, word ptr [rbx + rbp + D_DYN_TOKENS]
    add ebp, 2
    test r9d, 8000h
    jz L_df_dyn_lit
    movzx edx, word ptr [rbx + rbp + D_DYN_TOKENS]
    add ebp, 2
    and r9d, 7fffh
    jmp L_df_dyn_match
L_df_dyn_lit:
    movzx ecx, byte ptr [rbx + r9 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_LIT_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    jmp L_df_tok_loop
L_df_dyn_match:
    mov dword ptr [rbx + D_MATCH_DIST], edx
    mov eax, r9d
    sub rsp, 32
    call asmgz_len_code
    add rsp, 32
    mov r11d, edx
    mov r10d, ecx
    mov r9d, eax
    movzx ecx, byte ptr [rbx + r9 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_LIT_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    test r10d, r10d
    jz L_df_dyn_no_lenextra
    mov eax, r11d
    mov r9d, r10d
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
L_df_dyn_no_lenextra:
    mov eax, dword ptr [rbx + D_MATCH_DIST]
    sub rsp, 32
    call asmgz_dist_code
    add rsp, 32
    mov r11d, edx
    mov r10d, ecx
    mov r9d, eax
    movzx ecx, byte ptr [rbx + r9 + D_DYN_DIST_LENS]
    test ecx, ecx
    jz L_df_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_DIST_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    test r10d, r10d
    jz L_df_tok_loop
    mov eax, r11d
    mov r9d, r10d
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    jmp L_df_tok_loop
L_df_tok_bad:
    sub rsp, 32
    call L_df_tok_sync
    add rsp, 32
    jmp L_def_err_state
L_df_tok_done:
    sub rsp, 32
    call L_df_tok_sync
    add rsp, 32
    jmp L_df_dyn_eob
L_df_tok_sync:
    mov qword ptr [rbx + D_OUTPTR], r12
    mov qword ptr [rbx + D_OUTLEFT], r13
    mov qword ptr [rbx + D_OBITS], r14
    mov dword ptr [rbx + D_OCNT], r15d
    mov dword ptr [rbx + D_POS], ebp
    ret
L_df_dyn_eob:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    movzx ecx, byte ptr [rbx + 256 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz L_def_err_state
    movzx eax, word ptr [rbx + 512 + D_DYN_LIT_CODES]
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    cmp dword ptr [rbx + D_BLOCK_FINAL], 0
    jne L_df_dyn_final
    mov dword ptr [rbx + D_PHASE], DF_NEXT
    jmp L_def_dispatch
L_df_dyn_final:
    mov dword ptr [rbx + D_PHASE], DF_PAD
L_df_pad:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    mov ecx, dword ptr [rbx + D_OCNT]
    neg ecx
    and ecx, 7
    add dword ptr [rbx + D_OCNT], ecx
    mov dword ptr [rbx + D_PHASE], DF_TRAILER
    jmp L_def_dispatch
L_df_next:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_dyn_clear_block
    add rsp, 32
    mov dword ptr [rbx + D_PHASE], DF_FILL
    jmp L_def_dispatch
L_df_trailer:
L_df_trailer_loop:
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_flush
    add rsp, 32
    cmp dword ptr [rbx + D_OCNT], 8
    jae L_def_need_out
    cmp dword ptr [rbx + D_FORMAT], FMT_RAW
    je L_df_trailer_done
    mov eax, dword ptr [rbx + D_TR_IDX]
    cmp dword ptr [rbx + D_FORMAT], FMT_ZLIB
    je L_df_ztrailer
    cmp eax, 8
    jae L_df_trailer_done
    mov ecx, eax
    cmp ecx, 4
    jae L_df_tr_isize
    mov edx, dword ptr [rbx + D_CRC]
    not edx
    jmp L_df_tr_shift
L_df_tr_isize:
    mov edx, dword ptr [rbx + D_TOTAL_IN]
    sub ecx, 4
    jmp L_df_tr_shift
L_df_ztrailer:
    cmp eax, 4
    jae L_df_trailer_done
    mov ecx, 3
    sub ecx, eax
    mov edx, dword ptr [rbx + D_CRC]
L_df_tr_shift:
    shl ecx, 3
    shr edx, cl
    movzx eax, dl
    mov ecx, 8
    mov rdi, rbx
    sub rsp, 32
    call asmgz_def_put
    add rsp, 32
    inc dword ptr [rbx + D_TR_IDX]
    jmp L_df_trailer_loop
L_df_trailer_done:
    mov dword ptr [rbx + D_PHASE], DF_DONE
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
    mov rcx, qword ptr [rsp]
    mov rdx, qword ptr [rbx + D_INPTR]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 8]
    mov rdx, qword ptr [rbx + D_INLEFT]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 16]
    mov rdx, qword ptr [rbx + D_OUTPTR]
    mov qword ptr [rcx], rdx
    mov rcx, qword ptr [rsp + 24]
    mov rdx, qword ptr [rbx + D_OUTLEFT]
    mov qword ptr [rcx], rdx
L_def_out_sync:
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

        END
