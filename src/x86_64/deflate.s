# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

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
.equ D_INLEFT,       80
.equ D_OUTPTR,       88
.equ D_OUTLEFT,      96
.equ D_WINDOW,       104
.equ D_HEAD,         65640
.equ D_HEAD_COUNT,   4096

# -----| dynamic-Huffman state offsets
.equ D_DYN_LIT_COUNT,        73832
.equ D_DYN_DIST_COUNT,        74404
.equ D_DYN_CL_COUNT,          74464
.equ D_DYN_LIT_LENS,          74502
.equ D_DYN_DIST_LENS,          74788
.equ D_DYN_CL_LENS,            74818
.equ D_DYN_LIT_CODES,          74838
.equ D_DYN_DIST_CODES,         75410
.equ D_DYN_CL_CODES,           75470
.equ D_DYN_RLE,        75508
.equ D_DYN_RLE_LEN,    76140
.equ D_DYN_HLIT,       76144
.equ D_DYN_HDIST,      76148
.equ D_DYN_HCLEN,      76152
.equ D_DYN_IDX,        76156
.equ D_DYN_RLE_POS,    76160
.equ D_DYN_TOKENS,     76164
.equ D_FORMAT,        207236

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
.section .text.asmgz_def_flush,"ax",@progbits
.type asmgz_def_flush, @function
asmgz_def_flush:
    mov r8, qword ptr [rdi + D_OUTPTR]
    mov r9, qword ptr [rdi + D_OUTLEFT]
    mov rax, qword ptr [rdi + D_OBITS]
    mov ecx, dword ptr [rdi + D_OCNT]
.Ldf_flush_loop:
    cmp ecx, 8
    jb .Ldf_flush_done
    test r9, r9
    jz .Ldf_flush_done
    mov byte ptr [r8], al
    inc r8
    dec r9
    shr rax, 8
    sub ecx, 8
    jmp .Ldf_flush_loop
.Ldf_flush_done:
    mov qword ptr [rdi + D_OUTPTR], r8
    mov qword ptr [rdi + D_OUTLEFT], r9
    mov qword ptr [rdi + D_OBITS], rax
    mov dword ptr [rdi + D_OCNT], ecx
    ret
.size asmgz_def_flush, .-asmgz_def_flush
# -----| append bits to the output bit buffer
.section .text.asmgz_def_put,"ax",@progbits
.type asmgz_def_put, @function
asmgz_def_put:
    mov r9d, ecx
    mov ecx, dword ptr [rdi + D_OCNT]
    shl rax, cl
    or qword ptr [rdi + D_OBITS], rax
    add dword ptr [rdi + D_OCNT], r9d
    ret
.size asmgz_def_put, .-asmgz_def_put
# -----| map match length to symbol and extra bits
.section .text.asmgz_len_code,"ax",@progbits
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
.size asmgz_len_code, .-asmgz_len_code
# -----| map match distance to symbol and extra bits
.section .text.asmgz_dist_code,"ax",@progbits
.type asmgz_dist_code, @function
asmgz_dist_code:
    cmp eax, 4
    ja .Ldc_gt4
    dec eax
    xor edx, edx
    xor ecx, ecx
    ret
.Ldc_gt4:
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
.size asmgz_dist_code, .-asmgz_dist_code
# -----| estimate the bit cost of a stored block
.section .text.asmgz_dyn_stored_cost,"ax",@progbits
.type asmgz_dyn_stored_cost, @function
asmgz_dyn_stored_cost:
    mov ecx, dword ptr [rdi + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    mov edx, dword ptr [rdi + D_POS]
    shl edx, 3
    lea edx, [rdx + rcx + 35]
    ret
.size asmgz_dyn_stored_cost, .-asmgz_dyn_stored_cost
# -----| build length-limited Huffman code lengths
.section .text.asmgz_dyn_make_lens,"ax",@progbits
.type asmgz_dyn_make_lens, @function
asmgz_dyn_make_lens:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4104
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
.Ldml_init:
    cmp ebx, r12d
    jae .Ldml_init_done
    movzx eax, word ptr [r15 + rbx*2]
    test eax, eax
    jz .Ldml_init_zero
    mov dword ptr [rsp + rbx*4], eax
    mov word ptr [rsp + rbx*2 + 2288], 0xffff
    mov word ptr [rsp + rbp*2 + 3432], bx
    inc ebp
    jmp .Ldml_init_next
.Ldml_init_zero:
    mov dword ptr [rsp + rbx*4], 0
    mov word ptr [rsp + rbx*2 + 2288], 0xfffe
.Ldml_init_next:
    inc ebx
    jmp .Ldml_init
.Ldml_init_done:
    test ebp, ebp
    jz .Ldml_ret_zero
    cmp ebp, 1
    je .Ldml_single
    xor ebx, ebx
.Ldml_sort_outer:
    cmp ebx, ebp
    jae .Ldml_tree_start
    movzx eax, word ptr [rsp + rbx*2 + 3432]
    movzx edx, word ptr [r15 + rax*2]
    mov ecx, ebx
.Ldml_sort_inner:
    test ecx, ecx
    jz .Ldml_sort_place
    movzx r8d, word ptr [rsp + rcx*2 + 3430]
    movzx r9d, word ptr [r15 + r8*2]
    cmp r9d, edx
    jbe .Ldml_sort_place
    mov word ptr [rsp + rcx*2 + 3432], r8w
    dec ecx
    jmp .Ldml_sort_inner
.Ldml_sort_place:
    mov word ptr [rsp + rcx*2 + 3432], ax
    inc ebx
    jmp .Ldml_sort_outer
.Ldml_tree_start:
    xor r8d, r8d
    mov r9d, r12d
    mov r10d, r12d
    mov r11d, ebp
    dec r11d
.Ldml_merge:
    test r11d, r11d
    jz .Ldml_tree_done
    mov ecx, 0xffffffff
    cmp r8d, ebp
    jae .Ldml_p1_intchk
    movzx eax, word ptr [rsp + r8*2 + 3432]
    movzx ecx, word ptr [r15 + rax*2]
.Ldml_p1_intchk:
    mov edx, 0xffffffff
    cmp r9d, r10d
    jae .Ldml_p1_choose
    mov edx, dword ptr [rsp + r9*4]
.Ldml_p1_choose:
    cmp ecx, edx
    ja .Ldml_p1_take_int
    mov ebx, eax
    mov edi, ecx
    inc r8d
    jmp .Ldml_p1_done
.Ldml_p1_take_int:
    mov ebx, r9d
    mov edi, edx
    inc r9d
.Ldml_p1_done:
    mov ecx, 0xffffffff
    cmp r8d, ebp
    jae .Ldml_p2_intchk
    movzx eax, word ptr [rsp + r8*2 + 3432]
    movzx ecx, word ptr [r15 + rax*2]
.Ldml_p2_intchk:
    mov edx, 0xffffffff
    cmp r9d, r10d
    jae .Ldml_p2_choose
    mov edx, dword ptr [rsp + r9*4]
.Ldml_p2_choose:
    cmp ecx, edx
    ja .Ldml_p2_take_int
    mov esi, eax
    mov edx, ecx
    inc r8d
    jmp .Ldml_p2_done
.Ldml_p2_take_int:
    mov esi, r9d
    inc r9d
.Ldml_p2_done:
    mov eax, edi
    add eax, edx
    mov dword ptr [rsp + r10*4], eax
    mov word ptr [rsp + r10*2 + 2288], 0xffff
    mov word ptr [rsp + rbx*2 + 2288], r10w
    mov word ptr [rsp + rsi*2 + 2288], r10w
    inc r10d
    dec r11d
    jmp .Ldml_merge
.Ldml_tree_done:
    xor eax, eax
    mov qword ptr [rsp + 4004], rax
    mov qword ptr [rsp + 4012], rax
    mov qword ptr [rsp + 4020], rax
    mov qword ptr [rsp + 4028], rax
    xor ebx, ebx
.Ldml_depth_loop:
    cmp ebx, r12d
    jae .Ldml_depth_done
    cmp word ptr [rsp + rbx*2 + 2288], 0xfffe
    je .Ldml_depth_next
    xor edx, edx
    mov eax, ebx
.Ldml_parent:
    movzx ecx, word ptr [rsp + rax*2 + 2288]
    cmp ecx, 0xffff
    je .Ldml_depth_got
    inc edx
    mov eax, ecx
    jmp .Ldml_parent
.Ldml_depth_got:
    cmp edx, r13d
    jbe .Ldml_no_clamp
    mov edx, r13d
.Ldml_no_clamp:
    inc word ptr [rsp + rdx*2 + 4004]
.Ldml_depth_next:
    inc ebx
    jmp .Ldml_depth_loop
.Ldml_depth_done:
    mov r8d, 1
    mov ecx, r13d
    shl r8d, cl
    xor r9d, r9d
    mov r10d, 1
.Ldml_kraft:
    cmp r10d, r13d
    ja .Ldml_kraft_done
    movzx eax, word ptr [rsp + r10*2 + 4004]
    mov ecx, r13d
    sub ecx, r10d
    shl eax, cl
    add r9d, eax
    inc r10d
    jmp .Ldml_kraft
.Ldml_kraft_done:
    sub r9d, r8d
    jle .Ldml_assign_start
.Ldml_fix:
    mov ecx, r13d
    dec ecx
.Ldml_find_bits:
    cmp ecx, 1
    jl .Ldml_bad
    cmp word ptr [rsp + rcx*2 + 4004], 0
    jne .Ldml_found_bits
    dec ecx
    jmp .Ldml_find_bits
.Ldml_found_bits:
    dec word ptr [rsp + rcx*2 + 4004]
    add word ptr [rsp + rcx*2 + 4006], 2
    dec word ptr [rsp + r13*2 + 4004]
    dec r9d
    jg .Ldml_fix
.Ldml_assign_start:
    xor ebx, ebx
    mov ecx, r13d
.Ldml_assign_bits:
    test ecx, ecx
    jz .Ldml_assign_done
    movzx edx, word ptr [rsp + rcx*2 + 4004]
    test edx, edx
    jz .Ldml_next_bits
.Ldml_assign_one:
    movzx eax, word ptr [rsp + rbx*2 + 3432]
    mov byte ptr [r14 + rax], cl
    inc ebx
    dec edx
    jnz .Ldml_assign_one
.Ldml_next_bits:
    dec ecx
    jmp .Ldml_assign_bits
.Ldml_assign_done:
    mov eax, ebp
    jmp .Ldml_ret
.Ldml_single:
    movzx eax, word ptr [rsp + 3432]
    mov byte ptr [r14 + rax], 1
    mov eax, 1
    jmp .Ldml_ret
.Ldml_ret_zero:
    xor eax, eax
    jmp .Ldml_ret
.Ldml_bad:
    mov eax, -1
.Ldml_ret:
    add rsp, 4104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size asmgz_dyn_make_lens, .-asmgz_dyn_make_lens
# -----| build canonical Huffman codes
.section .text.asmgz_dyn_build_codes,"ax",@progbits
.type asmgz_dyn_build_codes, @function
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
.Ldbc_count:
    cmp ebx, r14d
    jae .Ldbc_count_done
    movzx eax, byte ptr [r12 + rbx]
    test eax, eax
    jz .Ldbc_count_next
    inc word ptr [rsp + rax*2]
.Ldbc_count_next:
    inc ebx
    jmp .Ldbc_count
.Ldbc_count_done:
    xor eax, eax
    mov ecx, 1
.Ldbc_next:
    cmp ecx, 15
    ja .Ldbc_next_done
    movzx edx, word ptr [rsp + rcx*2 - 2]
    add eax, edx
    shl eax, 1
    mov word ptr [rsp + 32 + rcx*2], ax
    inc ecx
    jmp .Ldbc_next
.Ldbc_next_done:
    xor ebx, ebx
    lea r11, [rip + asmgz_rev4]
.Ldbc_sym:
    cmp ebx, r14d
    jae .Ldbc_done
    movzx ecx, byte ptr [r12 + rbx]
    test ecx, ecx
    jz .Ldbc_sym_next
    movzx eax, word ptr [rsp + 32 + rcx*2]
    lea edx, [rax + 1]
    mov word ptr [rsp + 32 + rcx*2], dx
    movzx r8d, al
    mov r9d, eax
    shr r9d, 8
    mov r10d, r8d
    and r10d, 0x0f
    shr r8d, 4
    movzx r8d, byte ptr [r11 + r8]
    movzx r10d, byte ptr [r11 + r10]
    shl r10d, 4
    or r8d, r10d
    mov r10d, r9d
    and r10d, 0x0f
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
.Ldbc_sym_next:
    inc ebx
    jmp .Ldbc_sym
.Ldbc_done:
    add rsp, 64
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size asmgz_dyn_build_codes, .-asmgz_dyn_build_codes
# -----| clear per-block token state and symbol counts
.section .text.asmgz_dyn_clear_block,"ax",@progbits
.type asmgz_dyn_clear_block, @function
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
.size asmgz_dyn_clear_block, .-asmgz_dyn_clear_block
# -----| keep the last 32 KiB of window history and fix hash positions
.section .text.asmgz_dyn_shift,"ax",@progbits
.type asmgz_dyn_shift, @function
asmgz_dyn_shift:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, dword ptr [rbx + D_BUF_LEN]
    cmp eax, DEFLATE_HISTORY
    jbe .Lsh_keep
    lea r12d, [rax - DEFLATE_HISTORY]
    lea rsi, [rbx + r12 + D_WINDOW]
    lea rdi, [rbx + D_WINDOW]
    mov ecx, DEFLATE_HISTORY
    rep movsb
    lea rdi, [rbx + D_HEAD]
    xor ecx, ecx
.Lsh_loop:
    movzx eax, word ptr [rdi + rcx*2]
    cmp eax, 0xffff
    je .Lsh_next
    cmp eax, r12d
    jb .Lsh_drop
    sub eax, r12d
    mov word ptr [rdi + rcx*2], ax
    jmp .Lsh_next
.Lsh_drop:
    mov word ptr [rdi + rcx*2], 0xffff
.Lsh_next:
    inc ecx
    cmp ecx, D_HEAD_COUNT
    jb .Lsh_loop
    mov eax, DEFLATE_HISTORY
.Lsh_keep:
    mov dword ptr [rbx + D_HIST_LEN], eax
    mov dword ptr [rbx + D_BUF_LEN], eax
    pop r12
    pop rbx
    ret
.size asmgz_dyn_shift, .-asmgz_dyn_shift
# -----| tokenize one input segment into packed tokens
.section .text.asmgz_dyn_tokenize,"ax",@progbits
.type asmgz_dyn_tokenize, @function
asmgz_dyn_tokenize:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov rbx, rdi
    mov eax, dword ptr [rbx + D_LEVEL]
    dec eax
    cmp eax, 8
    jbe .Ldp_level_ok
    mov eax, 8
.Ldp_level_ok:
    lea rdx, [rip + asmgz_level_maxlen]
    movzx ebp, word ptr [rdx + rax*2]
    mov r12d, dword ptr [rbx + D_AUX3]
    mov r13d, dword ptr [rbx + D_HIST_LEN]
    mov edi, dword ptr [rbx + D_MATCH_DIST]
    mov r14d, dword ptr [rbx + D_BUF_LEN]
    # Clear the hash head table and rebuild it, plus the chain ring, from the
    # 32 KiB history. The window shift does not need to adjust these again.
    lea rdx, [rbx + D_HEAD]
    mov eax, 0xffff
    mov ecx, D_HEAD_COUNT
.Ldp_clear_head:
    mov word ptr [rdx], ax
    add rdx, 2
    dec ecx
    jnz .Ldp_clear_head
    test r13d, r13d
    jz .Ldp_rebuild_done
    lea r8, [rbx + D_WINDOW]
    xor r11d, r11d
.Ldp_rebuild_loop:
    mov eax, dword ptr [r8 + r11]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], r11w
    mov edx, r11d
    and edx, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + rdx*2 + D_DYN_CHAIN], cx
    inc r11d
    cmp r11d, r13d
    jb .Ldp_rebuild_loop
.Ldp_rebuild_done:
    cmp r14d, 3
    jb .Ldp_tail_start
    sub r14d, 2
.Ldp_count_loop:
    cmp r13d, r14d
    jae .Ldp_count_tail
    # Hash the current 4 bytes and insert the current position.
    lea rdx, [rbx + r13 + D_WINDOW]
    mov eax, dword ptr [rdx]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], r13w
    mov r10d, r13d
    and r10d, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + r10*2 + D_DYN_CHAIN], cx
    # Longest match that fits in this segment and the level limit.
    mov r10d, r14d
    sub r10d, r13d
    add r10d, 2
    cmp r10d, 258
    jbe .Ldp_max_ok
    mov r10d, 258
.Ldp_max_ok:
    cmp r10d, ebp
    cmova r10d, ebp
    # A repeated last distance is checked directly.
    test edi, edi
    jz .Ldp_chain_start
    cmp r13d, edi
    jb .Ldp_chain_start
    mov r9d, r13d
    sub r9d, edi
    lea rsi, [rbx + r9 + D_WINDOW]
    mov r11d, dword ptr [rsi]
    cmp r11d, dword ptr [rdx]
    jne .Ldp_chain_start
    mov ecx, r9d
    mov r9d, 2
    xor r15d, r15d
    xor eax, eax
.Ldp_rep_cmp:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_rep_diff
    add eax, 8
    cmp eax, r10d
    jae .Ldp_rep_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_rep_diff
    add eax, 8
    cmp eax, r10d
    jb .Ldp_rep_cmp
    jmp .Ldp_rep_cmp_done
.Ldp_rep_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
.Ldp_rep_cmp_done:
    cmp eax, r10d
    jbe .Ldp_rep_len_ok
    mov eax, r10d
.Ldp_rep_len_ok:
    mov r9d, eax
    mov r15d, edi
    jmp .Ldp_after_match_found
.Ldp_chain_start:
    mov r9d, 2
    xor r15d, r15d
    mov r8d, DEFLATE_MAX_CHAIN
.Ldp_chain_loop:
    cmp ecx, 0xffff
    je .Ldp_chain_done
    test r8d, r8d
    jz .Ldp_chain_done
    mov eax, r13d
    sub eax, ecx
    jbe .Ldp_chain_done
    cmp eax, 32768
    ja .Ldp_chain_done
    lea rsi, [rbx + rcx + D_WINDOW]
    mov r11b, byte ptr [rsi]
    cmp r11b, byte ptr [rdx]
    je .Ldp_chain_cmp
    cmp r8d, DEFLATE_MAX_CHAIN
    jne .Ldp_chain_next
    mov r8d, DEFLATE_CHAIN_GATE
    jmp .Ldp_chain_next
.Ldp_chain_cmp:
    xor eax, eax
.Ldp_cmp8:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_diff
    add eax, 8
    cmp eax, r10d
    jae .Ldp_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_diff
    add eax, 8
    cmp eax, r10d
    jb .Ldp_cmp8
    jmp .Ldp_cmp_done
.Ldp_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
.Ldp_cmp_done:
    cmp eax, r10d
    jbe .Ldp_len_ok
    mov eax, r10d
.Ldp_len_ok:
    cmp eax, r9d
    jbe .Ldp_chain_next
    mov r9d, eax
    mov r15d, r13d
    sub r15d, ecx
    cmp eax, r10d
    jae .Ldp_chain_done
.Ldp_chain_next:
    dec r8d
    mov eax, r13d
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae .Ldp_chain_done
    mov esi, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [rbx + rax*2 + D_DYN_CHAIN]
    cmp ecx, esi
    jae .Ldp_chain_done
    jmp .Ldp_chain_loop
.Ldp_chain_done:
    test r15d, r15d
    jz .Ldp_count_lit
.Ldp_after_match_found:
    # Lazy check at the next position when the match can still grow.
    cmp r9d, r10d
    jae .Ldp_emit_match
    lea eax, [r13 + 1]
    cmp eax, r14d
    jae .Ldp_emit_match
    mov dword ptr [rsp], r9d
    mov dword ptr [rsp + 4], r15d
    mov r10d, r14d
    sub r10d, r13d
    add r10d, 1
    cmp r10d, 258
    jbe .Ldp_lazy_max_ok
    mov r10d, 258
.Ldp_lazy_max_ok:
    cmp r10d, ebp
    cmova r10d, ebp
    lea rdx, [rbx + r13 + D_WINDOW + 1]
    mov eax, dword ptr [rdx]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx ecx, word ptr [rbx + rax*2 + D_HEAD]
    mov r9d, dword ptr [rsp]
    xor r15d, r15d
    mov r8d, DEFLATE_MAX_CHAIN
.Ldp_lazy_loop:
    cmp ecx, 0xffff
    je .Ldp_lazy_done
    test r8d, r8d
    jz .Ldp_lazy_done
    lea eax, [r13 + 1]
    sub eax, ecx
    jbe .Ldp_lazy_done
    cmp eax, 32768
    ja .Ldp_lazy_done
    lea rsi, [rbx + rcx + D_WINDOW]
    mov r11b, byte ptr [rsi]
    cmp r11b, byte ptr [rdx]
    je .Ldp_lazy_cmp
    cmp r8d, DEFLATE_MAX_CHAIN
    jne .Ldp_lazy_next
    mov r8d, DEFLATE_CHAIN_GATE
    jmp .Ldp_lazy_next
.Ldp_lazy_cmp:
    xor eax, eax
.Ldp_lazy_cmp8:
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_lazy_diff
    add eax, 8
    cmp eax, r10d
    jae .Ldp_lazy_cmp_done
    mov r11, qword ptr [rsi + rax]
    xor r11, qword ptr [rdx + rax]
    jnz .Ldp_lazy_diff
    add eax, 8
    cmp eax, r10d
    jb .Ldp_lazy_cmp8
    jmp .Ldp_lazy_cmp_done
.Ldp_lazy_diff:
    bsf r11, r11
    shr r11d, 3
    add eax, r11d
.Ldp_lazy_cmp_done:
    cmp eax, r10d
    jbe .Ldp_lazy_len_ok
    mov eax, r10d
.Ldp_lazy_len_ok:
    cmp eax, r9d
    jbe .Ldp_lazy_next
    mov r9d, eax
    lea r15d, [r13 + 1]
    sub r15d, ecx
    cmp eax, r10d
    jae .Ldp_lazy_done
.Ldp_lazy_next:
    dec r8d
    lea eax, [r13 + 1]
    sub eax, ecx
    cmp eax, DEFLATE_CHAIN_SIZE
    jae .Ldp_lazy_done
    mov esi, ecx
    mov eax, ecx
    and eax, DEFLATE_CHAIN_MASK
    movzx ecx, word ptr [rbx + rax*2 + D_DYN_CHAIN]
    cmp ecx, esi
    jae .Ldp_lazy_done
    jmp .Ldp_lazy_loop
.Ldp_lazy_done:
    cmp r9d, dword ptr [rsp]
    ja .Ldp_count_lit
    mov r9d, dword ptr [rsp]
    mov r15d, dword ptr [rsp + 4]
.Ldp_emit_match:
    mov edi, r15d
    mov dword ptr [rbx + D_AUX], 1
    mov r11d, r9d
    or r11d, 0x8000
    mov word ptr [rbx + r12 + D_DYN_TOKENS], r11w
    mov word ptr [rbx + r12 + D_DYN_TOKENS + 2], r15w
    add r12d, 4
    # Insert interior positions for short matches only.
    cmp r9d, 32
    ja .Ldp_ins_done
    lea ecx, [r13 + 1]
    lea r8d, [r13 + r9]
    mov r10d, dword ptr [rbx + D_BUF_LEN]
    sub r10d, 3
    cmp r8d, r10d
    cmova r8d, r10d
    lea rsi, [rbx + D_WINDOW]
    cmp ecx, r8d
    jae .Ldp_ins_done
.Ldp_emit_hash_loop:
    mov eax, dword ptr [rsi + rcx]
    imul eax, eax, 0x85ebca6b
    shr eax, 20
    movzx r10d, word ptr [rbx + rax*2 + D_HEAD]
    mov word ptr [rbx + rax*2 + D_HEAD], cx
    mov r11d, ecx
    and r11d, DEFLATE_CHAIN_MASK
    mov word ptr [rbx + r11*2 + D_DYN_CHAIN], r10w
    inc ecx
    cmp ecx, r8d
    jb .Ldp_emit_hash_loop
.Ldp_ins_done:
    add r13d, r9d
    mov eax, r9d
    call asmgz_len_code
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov eax, r15d
    call asmgz_dist_code
    inc word ptr [rbx + rax*2 + D_DYN_DIST_COUNT]
    jmp .Ldp_count_loop
.Ldp_count_lit:
    movzx eax, byte ptr [rbx + r13 + D_WINDOW]
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov word ptr [rbx + r12 + D_DYN_TOKENS], ax
    add r12d, 2
    inc r13d
    jmp .Ldp_count_loop
.Ldp_count_tail:
    add r14d, 2
.Ldp_tail_start:
    cmp r13d, r14d
    jae .Ldp_count_done
.Ldp_tail_lit:
    movzx eax, byte ptr [rbx + r13 + D_WINDOW]
    inc word ptr [rbx + rax*2 + D_DYN_LIT_COUNT]
    mov word ptr [rbx + r12 + D_DYN_TOKENS], ax
    add r12d, 2
    inc r13d
    cmp r13d, r14d
    jb .Ldp_tail_lit
.Ldp_count_done:
    mov dword ptr [rbx + D_AUX3], r12d
    mov dword ptr [rbx + D_MATCH_DIST], edi
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size asmgz_dyn_tokenize, .-asmgz_dyn_tokenize
# -----| build trees for the accumulated tokens and choose coding
.section .text.asmgz_dyn_finish,"ax",@progbits
.type asmgz_dyn_finish, @function
asmgz_dyn_finish:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12d, dword ptr [rbx + D_AUX3]
    inc word ptr [rbx + 512 + D_DYN_LIT_COUNT]
    lea rdi, [rbx + D_DYN_LIT_COUNT]
    mov esi, 286
    mov edx, 15
    lea rcx, [rbx + D_DYN_LIT_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl .Ldp_fallback
    lea rdi, [rbx + D_DYN_DIST_COUNT]
    mov esi, 30
    mov edx, 15
    lea rcx, [rbx + D_DYN_DIST_LENS]
    call asmgz_dyn_make_lens
    test eax, eax
    js .Ldp_fallback
    lea rdi, [rbx + D_DYN_LIT_LENS]
    lea rsi, [rbx + D_DYN_LIT_CODES]
    mov edx, 286
    call asmgz_dyn_build_codes
    lea rdi, [rbx + D_DYN_DIST_LENS]
    lea rsi, [rbx + D_DYN_DIST_CODES]
    mov edx, 30
    call asmgz_dyn_build_codes
    mov ecx, 285
.Ldp_hlit_loop:
    cmp ecx, 257
    jb .Ldp_hlit_min
    cmp byte ptr [rbx + rcx + D_DYN_LIT_LENS], 0
    jne .Ldp_hlit_found
    dec ecx
    jmp .Ldp_hlit_loop
.Ldp_hlit_min:
    mov ecx, 256
.Ldp_hlit_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HLIT], ecx
    mov ecx, 29
.Ldp_hdist_loop:
    cmp ecx, 0
    jl .Ldp_hdist_min
    cmp byte ptr [rbx + rcx + D_DYN_DIST_LENS], 0
    jne .Ldp_hdist_found
    dec ecx
    jmp .Ldp_hdist_loop
.Ldp_hdist_min:
    mov ecx, 0
.Ldp_hdist_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HDIST], ecx
    mov r15d, dword ptr [rbx + D_DYN_HLIT]
    mov r12d, r15d
    add r12d, dword ptr [rbx + D_DYN_HDIST]
    xor r13d, r13d
    xor r14d, r14d
.Ldp_rle_outer:
    cmp r13d, r12d
    jae .Ldp_rle_done
    cmp r13d, r15d
    jae .Ldp_rle_getd1
    movzx r9d, byte ptr [rbx + r13 + D_DYN_LIT_LENS]
    jmp .Ldp_rle_got1
.Ldp_rle_getd1:
    mov eax, r13d
    sub eax, r15d
    movzx r9d, byte ptr [rbx + rax + D_DYN_DIST_LENS]
.Ldp_rle_got1:
    mov r8d, 1
    inc r13d
.Ldp_rle_count:
    cmp r13d, r12d
    jae .Ldp_rle_count_done
    cmp r13d, r15d
    jae .Ldp_rle_getd2
    movzx r10d, byte ptr [rbx + r13 + D_DYN_LIT_LENS]
    jmp .Ldp_rle_got2
.Ldp_rle_getd2:
    mov eax, r13d
    sub eax, r15d
    movzx r10d, byte ptr [rbx + rax + D_DYN_DIST_LENS]
.Ldp_rle_got2:
    cmp r10d, r9d
    jne .Ldp_rle_count_done
    inc r8d
    inc r13d
    jmp .Ldp_rle_count
.Ldp_rle_count_done:
    test r9d, r9d
    jnz .Ldp_rle_nonzero
.Ldp_rle_z18_loop:
    cmp r8d, 11
    jb .Ldp_rle_z17_loop
    mov ecx, r8d
    cmp ecx, 138
    jbe .Ldp_rle_z18_n
    mov ecx, 138
.Ldp_rle_z18_n:
    mov edx, ecx
    sub edx, 11
    shl edx, 8
    or edx, 18
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp .Ldp_rle_z18_loop
.Ldp_rle_z17_loop:
    cmp r8d, 3
    jb .Ldp_rle_zlit_loop
    mov ecx, r8d
    cmp ecx, 10
    jbe .Ldp_rle_z17_n
    mov ecx, 10
.Ldp_rle_z17_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 17
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp .Ldp_rle_z17_loop
.Ldp_rle_zlit_loop:
    test r8d, r8d
    jz .Ldp_rle_outer
    xor edx, edx
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
    jmp .Ldp_rle_zlit_loop
.Ldp_rle_nonzero:
    mov edx, r9d
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
.Ldp_rle_n16_loop:
    cmp r8d, 3
    jb .Ldp_rle_nlit_loop
    mov ecx, r8d
    cmp ecx, 6
    jbe .Ldp_rle_n16_n
    mov ecx, 6
.Ldp_rle_n16_n:
    mov edx, ecx
    sub edx, 3
    shl edx, 8
    or edx, 16
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    sub r8d, ecx
    jmp .Ldp_rle_n16_loop
.Ldp_rle_nlit_loop:
    test r8d, r8d
    jz .Ldp_rle_outer
    mov edx, r9d
    mov word ptr [rbx + r14*2 + D_DYN_RLE], dx
    inc r14d
    dec r8d
    jmp .Ldp_rle_nlit_loop
.Ldp_rle_done:
    mov dword ptr [rbx + D_DYN_RLE_LEN], r14d
    lea rdi, [rbx + D_DYN_CL_COUNT]
    xor eax, eax
    mov ecx, 19
    rep stosw
    xor ecx, ecx
.Ldp_cl_count_loop:
    cmp ecx, r14d
    jae .Ldp_cl_count_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_RLE]
    and eax, 0xff
    inc word ptr [rbx + rax*2 + D_DYN_CL_COUNT]
    inc ecx
    jmp .Ldp_cl_count_loop
.Ldp_cl_count_done:
    lea rdi, [rbx + D_DYN_CL_COUNT]
    mov esi, 19
    mov edx, 7
    lea rcx, [rbx + D_DYN_CL_LENS]
    call asmgz_dyn_make_lens
    cmp eax, 2
    jl .Ldp_fallback
    lea rdi, [rbx + D_DYN_CL_LENS]
    lea rsi, [rbx + D_DYN_CL_CODES]
    mov edx, 19
    call asmgz_dyn_build_codes
    lea rsi, [rip + asmgz_cl_order]
    mov ecx, 18
.Ldp_hclen_loop:
    cmp ecx, 3
    jbe .Ldp_hclen_min
    movzx eax, byte ptr [rsi + rcx]
    cmp byte ptr [rbx + rax + D_DYN_CL_LENS], 0
    jne .Ldp_hclen_found
    dec ecx
    jmp .Ldp_hclen_loop
.Ldp_hclen_min:
    mov ecx, 3
.Ldp_hclen_found:
    inc ecx
    mov dword ptr [rbx + D_DYN_HCLEN], ecx
    xor r8d, r8d
    xor ecx, ecx
.Ldp_wlit:
    cmp ecx, 286
    jae .Ldp_wlit_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_LIT_COUNT]
    test eax, eax
    jz .Ldp_wlit_next
    movzx edx, byte ptr [rbx + rcx + D_DYN_LIT_LENS]
    imul eax, edx
    add r8d, eax
.Ldp_wlit_next:
    inc ecx
    jmp .Ldp_wlit
.Ldp_wlit_done:
    xor ecx, ecx
.Ldp_wdist:
    cmp ecx, 30
    jae .Ldp_wdist_done
    movzx eax, word ptr [rbx + rcx*2 + D_DYN_DIST_COUNT]
    test eax, eax
    jz .Ldp_wdist_next
    movzx edx, byte ptr [rbx + rcx + D_DYN_DIST_LENS]
    imul eax, edx
    add r8d, eax
.Ldp_wdist_next:
    inc ecx
    jmp .Ldp_wdist
.Ldp_wdist_done:
    mov eax, dword ptr [rbx + D_DYN_HCLEN]
    lea r8d, [r8 + rax*2]
    add r8d, eax
    add r8d, 17
    xor ecx, ecx
.Ldp_wrle:
    cmp ecx, r14d
    jae .Ldp_wrle_done
    movzx r9d, word ptr [rbx + rcx*2 + D_DYN_RLE]
    mov edx, r9d
    and edx, 0xff
    movzx eax, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    add r8d, eax
    cmp edx, 16
    je .Ldp_wrle16
    cmp edx, 17
    je .Ldp_wrle17
    cmp edx, 18
    je .Ldp_wrle18
    jmp .Ldp_wrle_next
.Ldp_wrle16:
    add r8d, 2
    jmp .Ldp_wrle_next
.Ldp_wrle17:
    add r8d, 3
    jmp .Ldp_wrle_next
.Ldp_wrle18:
    add r8d, 7
.Ldp_wrle_next:
    inc ecx
    jmp .Ldp_wrle
.Ldp_wrle_done:
    mov rdi, rbx
    call asmgz_dyn_stored_cost
    # Matched stored blocks copy raw bytes from the 32 KiB window.
    cmp dword ptr [rbx + D_POS], DEFLATE_HISTORY
    jbe .Ldp_cost_check
    cmp dword ptr [rbx + D_POS], DEFLATE_STORED_MAX
    ja .Ldp_sel_dyn
    cmp dword ptr [rbx + D_AUX], 0
    jne .Ldp_sel_dyn
.Ldp_cost_check:
    cmp edx, r8d
    jae .Ldp_sel_dyn
    mov eax, 1
    jmp .Ldp_ret
.Ldp_sel_dyn:
    mov eax, 2
    jmp .Ldp_ret
.Ldp_fallback:
    # Stored fallback can only copy from the window when the block fits.
    cmp dword ptr [rbx + D_POS], DEFLATE_HISTORY
    jbe .Ldp_fb_stored
    cmp dword ptr [rbx + D_POS], DEFLATE_STORED_MAX
    ja .Ldp_fb_bad
    cmp dword ptr [rbx + D_AUX], 0
    je .Ldp_fb_stored
.Ldp_fb_bad:
    mov eax, -1
    jmp .Ldp_ret
.Ldp_fb_stored:
    mov eax, 1
.Ldp_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size asmgz_dyn_finish, .-asmgz_dyn_finish
.globl asmgz_deflate_init
# -----| initialise compressor state with the default level
.section .text.asmgz_deflate_init,"ax",@progbits
.type asmgz_deflate_init, @function
asmgz_deflate_init:
    push 9
    pop rsi
    xor edx, edx
    jmp asmgz_deflate_init_format
.size asmgz_deflate_init, .-asmgz_deflate_init
.globl asmgz_deflate_init_level
# -----| initialise compressor state with a level
.section .text.asmgz_deflate_init_level,"ax",@progbits
.type asmgz_deflate_init_level, @function
asmgz_deflate_init_level:
    xor edx, edx
    jmp asmgz_deflate_init_format
.size asmgz_deflate_init_level, .-asmgz_deflate_init_level
.globl asmgz_deflate_init_format
# -----| initialise compressor state with a level and format
.section .text.asmgz_deflate_init_format,"ax",@progbits
.type asmgz_deflate_init_format, @function
asmgz_deflate_init_format:
    test rdi, rdi
    jz .Ldif_arg
    cmp esi, 1
    jb .Ldif_arg
    cmp esi, 9
    ja .Ldif_arg
    cmp edx, 2
    ja .Ldif_arg
    push rdi
    push rsi
    push rdx
    call asmgz_deflate_reset
    pop rdx
    pop rsi
    pop rdi
    mov dword ptr [rdi + D_LEVEL], esi
    mov dword ptr [rdi + D_FORMAT], edx
    xor eax, eax
    ret
.Ldif_arg:
    mov eax, -1
    ret
.size asmgz_deflate_init_format, .-asmgz_deflate_init_format
.globl asmgz_deflate_reset
# -----| reset compressor state to the default level
.section .text.asmgz_deflate_reset,"ax",@progbits
.type asmgz_deflate_reset, @function
asmgz_deflate_reset:
    test rdi, rdi
    jz .Ldr_arg
    xor eax, eax
    mov dword ptr [rdi + D_FORMAT], eax
    mov ecx, 13
    rep stosq
    mov dword ptr [rdi - 92], -1
    call asmgz_cpu_pclmul
    mov dword ptr [rdi - 60], eax
    mov dword ptr [rdi - 44], 9
    xor eax, eax
    ret
.Ldr_arg:
    mov eax, -1
    ret
.size asmgz_deflate_reset, .-asmgz_deflate_reset
.globl asmgz_deflate
# -----| compress input to a gzip, zlib, or raw DEFLATE stream
.section .text.asmgz_deflate,"ax",@progbits
.type asmgz_deflate, @function
asmgz_deflate:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov rbx, rdi
    mov qword ptr [rsp], rsi
    mov qword ptr [rsp + 8], rdx
    mov qword ptr [rsp + 16], rcx
    mov qword ptr [rsp + 24], r8
    test rbx, rbx
    jz .Ldef_err_arg
    mov rax, qword ptr [rsi]
    mov qword ptr [rbx + D_INPTR], rax
    mov rax, qword ptr [rdx]
    mov qword ptr [rbx + D_INLEFT], rax
    mov rax, qword ptr [rcx]
    mov qword ptr [rbx + D_OUTPTR], rax
    mov rax, qword ptr [r8]
    mov qword ptr [rbx + D_OUTLEFT], rax
    test r9d, r9d
    jz .Ldef_dispatch
    cmp r9d, 1
    jne .Ldef_err_state
    mov dword ptr [rbx + D_FINISHING], 1
.Ldef_dispatch:
    mov eax, dword ptr [rbx + D_PHASE]
    cmp eax, DF_DYN_EOB
    ja .Ldef_err_state
    lea rdx, [rip + asmgz_deflate_jt]
    movsxd rax, dword ptr [rdx + rax*4]
    add rax, rdx
    jmp rax
.Ldf_head:
    mov eax, dword ptr [rbx + D_FORMAT]
    cmp eax, FMT_RAW
    je .Ldf_head_raw
    cmp eax, FMT_ZLIB
    je .Ldf_head_zlib
    cmp dword ptr [rbx + D_HDR_IDX], 0
    jne .Ldf_head_flush
    cmp dword ptr [rbx + D_CRC], -1
    je .Ldf_head_flush
    mov dword ptr [rbx + D_CRC], -1
    mov dword ptr [rbx + D_LEVEL], 9
    call asmgz_cpu_pclmul
    mov dword ptr [rbx + D_CRC_OPT], eax
    jmp .Ldf_head_flush
.Ldf_head_zlib:
    mov dword ptr [rbx + D_CRC], 1
.Ldf_head_flush:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [rbx + D_HDR_IDX]
    cmp dword ptr [rbx + D_FORMAT], FMT_ZLIB
    je .Ldf_head_zsel
    cmp eax, 10
    jae .Ldf_head_done
    lea rdx, [rip + asmgz_gzip_header]
    jmp .Ldf_head_emit
.Ldf_head_zsel:
    cmp eax, 2
    jae .Ldf_head_done
    lea rdx, [rip + asmgz_zlib_header]
.Ldf_head_emit:
    movzx eax, byte ptr [rdx + rax]
    mov rdi, rbx
    mov ecx, 8
    call asmgz_def_put
    inc dword ptr [rbx + D_HDR_IDX]
    jmp .Ldf_head_flush
.Ldf_head_raw:
    jmp .Ldf_head_done
.Ldf_head_done:
    mov dword ptr [rbx + D_HIST_LEN], 0
    mov dword ptr [rbx + D_MATCH_DIST], 0
    lea rdi, [rbx + D_HEAD]
    mov eax, 0xffff
    mov ecx, D_HEAD_COUNT
    rep stosw
    mov rdi, rbx
    call asmgz_dyn_clear_block
    mov dword ptr [rbx + D_PHASE], DF_FILL
.Ldf_fill:
.Ldf_fill_loop:
    mov ecx, dword ptr [rbx + D_BUF_LEN]
    mov eax, dword ptr [rbx + D_HIST_LEN]
    add eax, DEFLATE_SEGMENT
    cmp ecx, eax
    jae .Ldf_fill_ready
    mov rdx, qword ptr [rbx + D_INLEFT]
    test rdx, rdx
    jz .Ldf_fill_ready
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
    je .Ldf_crc_done
    cmp ecx, FMT_ZLIB
    je .Ldf_fill_adler
    cmp dword ptr [rbx + D_CRC_OPT], 0
    je .Ldf_fill_crc_tab
    call asmgz_crc_pclmul
    jmp .Ldf_crc_done
.Ldf_fill_crc_tab:
    call asmgz_crc_raw
    jmp .Ldf_crc_done
.Ldf_fill_adler:
    call asmgz_adler32_update
.Ldf_crc_done:
    mov dword ptr [rbx + D_CRC], eax
    jmp .Ldf_fill_loop
.Ldf_fill_ready:
    mov eax, dword ptr [rbx + D_BUF_LEN]
    mov ecx, dword ptr [rbx + D_HIST_LEN]
    mov edx, eax
    sub edx, ecx
    test edx, edx
    jz .Ldf_no_segment
    cmp edx, DEFLATE_SEGMENT
    je .Ldf_do_segment
    cmp dword ptr [rbx + D_FINISHING], 0
    je .Ldef_need_in
    jmp .Ldf_do_segment
.Ldf_no_segment:
    cmp dword ptr [rbx + D_FINISHING], 0
    je .Ldef_need_in
    mov ecx, 1
    jmp .Ldf_set_final
.Ldf_do_segment:
    add dword ptr [rbx + D_POS], edx
    mov rdi, rbx
    call asmgz_dyn_tokenize
    mov rdi, rbx
    call asmgz_dyn_shift
    cmp dword ptr [rbx + D_FINISHING], 0
    je .Ldf_check_cap
    cmp qword ptr [rbx + D_INLEFT], 0
    jne .Ldf_check_cap
    mov ecx, 1
    jmp .Ldf_set_final
.Ldf_check_cap:
    cmp dword ptr [rbx + D_AUX3], DEFLATE_TOKEN_FLUSH
    jbe .Ldf_fill
    xor ecx, ecx
.Ldf_set_final:
    mov dword ptr [rbx + D_BLOCK_FINAL], ecx
    mov dword ptr [rbx + D_PHASE], DF_BLOCK
.Ldf_block:
    mov rdi, rbx
    call asmgz_dyn_finish
    cmp eax, 2
    je .Ldf_choose_dynamic
    cmp eax, 1
    jne .Ldef_err_state
.Ldf_choose_stored:
    mov eax, dword ptr [rbx + D_POS]
    mov dword ptr [rbx + D_AUX2], eax
    mov dword ptr [rbx + D_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_ST_HDR
    jmp .Ldef_dispatch
.Ldf_choose_dynamic:
    mov dword ptr [rbx + D_PHASE], DF_DYN_HDR
    jmp .Ldef_dispatch
.Ldf_st_hdr:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov ecx, dword ptr [rbx + D_OCNT]
    add ecx, 3
    neg ecx
    and ecx, 7
    lea r8d, [rcx + 3]
    mov eax, dword ptr [rbx + D_AUX2]
    movzx eax, ax
    mov edx, eax
    not edx
    and edx, 0xffff
    shl edx, 16
    or eax, edx
    mov ecx, r8d
    shl rax, cl
    mov edx, dword ptr [rbx + D_BLOCK_FINAL]
    or rax, rdx
    lea ecx, [r8 + 32]
    mov rdi, rbx
    call asmgz_def_put
    mov dword ptr [rbx + D_PHASE], DF_ST_COPY
.Ldf_st_copy:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 0
    jne .Ldef_need_out
.Ldf_st_copy_loop:
    mov r9d, dword ptr [rbx + D_AUX2]
    sub r9d, dword ptr [rbx + D_POS]
    jz .Ldf_st_copy_done
    mov r10, qword ptr [rbx + D_OUTLEFT]
    test r10, r10
    jz .Ldef_need_out
    mov ecx, r9d
    cmp r10, rcx
    cmovb rcx, r10
    mov r8, rcx
    mov rdi, qword ptr [rbx + D_OUTPTR]
    cmp dword ptr [rbx + D_AUX], 0
    jne .Ldf_st_copy_window
    mov eax, dword ptr [rbx + D_POS]
    lea rsi, [rbx + rax*2 + D_DYN_TOKENS]
.Ldf_st_copy_lit:
    mov al, byte ptr [rsi]
    mov byte ptr [rdi], al
    add rsi, 2
    inc rdi
    dec rcx
    jnz .Ldf_st_copy_lit
    jmp .Ldf_st_copy_done_bytes
.Ldf_st_copy_window:
    mov eax, dword ptr [rbx + D_HIST_LEN]
    sub eax, dword ptr [rbx + D_AUX2]
    add eax, dword ptr [rbx + D_POS]
    lea rsi, [rbx + rax + D_WINDOW]
    rep movsb
.Ldf_st_copy_done_bytes:
    add qword ptr [rbx + D_OUTPTR], r8
    sub qword ptr [rbx + D_OUTLEFT], r8
    add dword ptr [rbx + D_POS], r8d
    jmp .Ldf_st_copy_loop
.Ldf_st_copy_done:
    cmp dword ptr [rbx + D_BLOCK_FINAL], 0
    jne .Ldf_st_final
    mov dword ptr [rbx + D_PHASE], DF_NEXT
    jmp .Ldef_dispatch
.Ldf_st_final:
    mov dword ptr [rbx + D_PHASE], DF_PAD
    jmp .Ldef_dispatch
.Ldf_dyn_hdr:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [rbx + D_BLOCK_FINAL]
    or eax, 4
    mov ecx, 3
    mov rdi, rbx
    call asmgz_def_put
    mov eax, dword ptr [rbx + D_DYN_HLIT]
    sub eax, 257
    mov ecx, 5
    mov rdi, rbx
    call asmgz_def_put
    mov eax, dword ptr [rbx + D_DYN_HDIST]
    dec eax
    mov ecx, 5
    mov rdi, rbx
    call asmgz_def_put
    mov eax, dword ptr [rbx + D_DYN_HCLEN]
    sub eax, 4
    mov ecx, 4
    mov rdi, rbx
    call asmgz_def_put
    mov dword ptr [rbx + D_DYN_IDX], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_CL
.Ldf_dyn_cl:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [rbx + D_DYN_IDX]
    cmp eax, dword ptr [rbx + D_DYN_HCLEN]
    jae .Ldf_dyn_cl_done
    lea rdx, [rip + asmgz_cl_order]
    movzx edx, byte ptr [rdx + rax]
    movzx eax, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    mov ecx, 3
    mov rdi, rbx
    call asmgz_def_put
    inc dword ptr [rbx + D_DYN_IDX]
    jmp .Ldf_dyn_cl
.Ldf_dyn_cl_done:
    mov dword ptr [rbx + D_DYN_RLE_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_RLE
.Ldf_dyn_rle:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov eax, dword ptr [rbx + D_DYN_RLE_POS]
    cmp eax, dword ptr [rbx + D_DYN_RLE_LEN]
    jae .Ldf_dyn_rle_done
    movzx edx, word ptr [rbx + rax*2 + D_DYN_RLE]
    mov r9d, edx
    shr r9d, 8
    mov dword ptr [rbx + D_AUX], r9d
    and edx, 0xff
    mov dword ptr [rbx + D_AUX2], edx
    movzx ecx, byte ptr [rbx + rdx + D_DYN_CL_LENS]
    test ecx, ecx
    jz .Ldef_err_state
    movzx eax, word ptr [rbx + rdx*2 + D_DYN_CL_CODES]
    mov rdi, rbx
    call asmgz_def_put
    mov edx, dword ptr [rbx + D_AUX2]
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
    mov eax, dword ptr [rbx + D_AUX]
    mov rdi, rbx
    call asmgz_def_put
.Ldf_dyn_rle_advance:
    inc dword ptr [rbx + D_DYN_RLE_POS]
    jmp .Ldf_dyn_rle
.Ldf_dyn_rle_done:
    mov dword ptr [rbx + D_POS], 0
    mov dword ptr [rbx + D_PHASE], DF_DYN_TOK
.Ldf_dyn_tok:
    mov r12, qword ptr [rbx + D_OUTPTR]
    mov r13, qword ptr [rbx + D_OUTLEFT]
    mov r14, qword ptr [rbx + D_OBITS]
    mov r15d, dword ptr [rbx + D_OCNT]
    mov ebp, dword ptr [rbx + D_POS]
.Ldf_tok_loop:
    cmp r15d, 8
    jb .Ldf_tok_room
    test r13, r13
    jz .Ldf_tok_outfull
.Ldf_tok_flush:
    mov byte ptr [r12], r14b
    inc r12
    dec r13
    shr r14, 8
    sub r15d, 8
    cmp r15d, 8
    jb .Ldf_tok_room
    test r13, r13
    jnz .Ldf_tok_flush
.Ldf_tok_outfull:
    call .Ldf_tok_sync
    jmp .Ldef_need_out
.Ldf_tok_room:
    cmp ebp, dword ptr [rbx + D_AUX3]
    jae .Ldf_tok_done
    movzx r9d, word ptr [rbx + rbp + D_DYN_TOKENS]
    add ebp, 2
    test r9d, 0x8000
    jz .Ldf_dyn_lit
    movzx edx, word ptr [rbx + rbp + D_DYN_TOKENS]
    add ebp, 2
    and r9d, 0x7fff
    jmp .Ldf_dyn_match
.Ldf_dyn_lit:
    movzx ecx, byte ptr [rbx + r9 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_LIT_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    jmp .Ldf_tok_loop
.Ldf_dyn_match:
    mov dword ptr [rbx + D_MATCH_DIST], edx
    mov eax, r9d
    call asmgz_len_code
    mov r11d, edx
    mov r10d, ecx
    mov r9d, eax
    movzx ecx, byte ptr [rbx + r9 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_LIT_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    test r10d, r10d
    jz .Ldf_dyn_no_lenextra
    mov eax, r11d
    mov r9d, r10d
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
.Ldf_dyn_no_lenextra:
    mov eax, dword ptr [rbx + D_MATCH_DIST]
    call asmgz_dist_code
    mov r11d, edx
    mov r10d, ecx
    mov r9d, eax
    movzx ecx, byte ptr [rbx + r9 + D_DYN_DIST_LENS]
    test ecx, ecx
    jz .Ldf_tok_bad
    movzx eax, word ptr [rbx + r9*2 + D_DYN_DIST_CODES]
    mov r9d, ecx
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    test r10d, r10d
    jz .Ldf_tok_loop
    mov eax, r11d
    mov r9d, r10d
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, r9d
    jmp .Ldf_tok_loop
.Ldf_tok_bad:
    call .Ldf_tok_sync
    jmp .Ldef_err_state
.Ldf_tok_done:
    call .Ldf_tok_sync
    jmp .Ldf_dyn_eob
.Ldf_tok_sync:
    mov qword ptr [rbx + D_OUTPTR], r12
    mov qword ptr [rbx + D_OUTLEFT], r13
    mov qword ptr [rbx + D_OBITS], r14
    mov dword ptr [rbx + D_OCNT], r15d
    mov dword ptr [rbx + D_POS], ebp
    ret
.Ldf_dyn_eob:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    movzx ecx, byte ptr [rbx + 256 + D_DYN_LIT_LENS]
    test ecx, ecx
    jz .Ldef_err_state
    movzx eax, word ptr [rbx + 512 + D_DYN_LIT_CODES]
    mov rdi, rbx
    call asmgz_def_put
    cmp dword ptr [rbx + D_BLOCK_FINAL], 0
    jne .Ldf_dyn_final
    mov dword ptr [rbx + D_PHASE], DF_NEXT
    jmp .Ldef_dispatch
.Ldf_dyn_final:
    mov dword ptr [rbx + D_PHASE], DF_PAD
.Ldf_pad:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    mov ecx, dword ptr [rbx + D_OCNT]
    neg ecx
    and ecx, 7
    add dword ptr [rbx + D_OCNT], ecx
    mov dword ptr [rbx + D_PHASE], DF_TRAILER
    jmp .Ldef_dispatch
.Ldf_next:
    mov rdi, rbx
    call asmgz_dyn_clear_block
    mov dword ptr [rbx + D_PHASE], DF_FILL
    jmp .Ldef_dispatch
.Ldf_trailer:
.Ldf_trailer_loop:
    mov rdi, rbx
    call asmgz_def_flush
    cmp dword ptr [rbx + D_OCNT], 8
    jae .Ldef_need_out
    cmp dword ptr [rbx + D_FORMAT], FMT_RAW
    je .Ldf_trailer_done
    mov eax, dword ptr [rbx + D_TR_IDX]
    cmp dword ptr [rbx + D_FORMAT], FMT_ZLIB
    je .Ldf_ztrailer
    cmp eax, 8
    jae .Ldf_trailer_done
    mov ecx, eax
    cmp ecx, 4
    jae .Ldf_tr_isize
    mov edx, dword ptr [rbx + D_CRC]
    not edx
    jmp .Ldf_tr_shift
.Ldf_tr_isize:
    mov edx, dword ptr [rbx + D_TOTAL_IN]
    sub ecx, 4
    jmp .Ldf_tr_shift
.Ldf_ztrailer:
    cmp eax, 4
    jae .Ldf_trailer_done
    mov ecx, 3
    sub ecx, eax
    mov edx, dword ptr [rbx + D_CRC]
.Ldf_tr_shift:
    shl ecx, 3
    shr edx, cl
    movzx eax, dl
    mov ecx, 8
    mov rdi, rbx
    call asmgz_def_put
    inc dword ptr [rbx + D_TR_IDX]
    jmp .Ldf_trailer_loop
.Ldf_trailer_done:
    mov dword ptr [rbx + D_PHASE], DF_DONE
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
.Ldef_out_sync:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size asmgz_deflate, .-asmgz_deflate
.section .text.asmgz_deflate,"ax",@progbits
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
