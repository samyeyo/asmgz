; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_crc_tab:BYTE
        EXTERN asmgz_pclmul_k:BYTE

; -----| cached PCLMULQDQ detection: 0 = unknown, 1 = busy, 2 = no, 3 = yes
IFNDEF ASMGZ_FORCE_CRC_TABLE
.data?
        ALIGN 4
asmgz_cpu_cache dd ?
ENDIF

.code
PUBLIC asmgz_crc_raw
; -----| compute raw CRC-32 with the byte table
asmgz_crc_raw:
    lea r8, asmgz_crc_tab
    test rdx, rdx
    jz L_crc_done
L_crc_1:
    movzx ecx, byte ptr [rsi]
    xor cl, al
    shr eax, 8
    xor eax, dword ptr [r8 + rcx*4]
    inc rsi
    dec rdx
    jnz L_crc_1
L_crc_done:
    ret
PUBLIC asmgz_adler32_update
; -----| update packed Adler-32 (s2 << 16 | s1) over rsi[0..rdx)
; Uses 5552-byte blocks so the accumulators stay below 2^32.
asmgz_adler32_update:
    movzx r8d, ax
    mov r9d, eax
    shr r9d, 16
    mov r10, rdx
    test r10, r10
    jz L_ad_done
L_ad_block:
    mov rcx, r10
    cmp rcx, 5552
    jbe L_ad_n_ok
    mov ecx, 5552
L_ad_n_ok:
    sub r10, rcx
L_ad_byte:
    movzx eax, byte ptr [rsi]
    add r8d, eax
    add r9d, r8d
    inc rsi
    dec rcx
    jnz L_ad_byte
    mov r11d, 65521
    mov eax, r8d
    xor edx, edx
    div r11d
    mov r8d, edx
    mov eax, r9d
    xor edx, edx
    div r11d
    mov r9d, edx
    test r10, r10
    jnz L_ad_block
L_ad_done:
    shl r9d, 16
    mov eax, r8d
    or eax, r9d
    ret
PUBLIC asmgz_cpu_pclmul
; -----| return 1 when CPUID reports PCLMULQDQ
asmgz_cpu_pclmul:
IFDEF ASMGZ_FORCE_CRC_TABLE
    xor eax, eax
    ret
ELSE
L_cpu_retry:
    mov eax, dword ptr [asmgz_cpu_cache]
    cmp eax, 1
    je L_cpu_wait
    test eax, eax
    jz L_cpu_detect
    sub eax, 2
    ret
L_cpu_wait:
    pause
    jmp L_cpu_retry
L_cpu_detect:
    push rbx
    push rcx
    push rdx
    mov ecx, 1
    xor eax, eax
    lock cmpxchg dword ptr [asmgz_cpu_cache], ecx
    jne L_cpu_lost
    mov eax, 1
    cpuid
    shr ecx, 1
    and ecx, 1
    mov eax, ecx
    add eax, 2
    mov dword ptr [asmgz_cpu_cache], eax
    pop rdx
    pop rcx
    pop rbx
    sub eax, 2
    ret
L_cpu_lost:
    pop rdx
    pop rcx
    pop rbx
    jmp L_cpu_retry
ENDIF
PUBLIC asmgz_crc_pclmul
; -----| compute raw CRC-32 with PCLMULQDQ folding
asmgz_crc_pclmul:
    cmp rdx, 64
    jb asmgz_crc_raw
    sub rsp, 32
    movdqu xmmword ptr [rsp], xmm6
    movdqu xmmword ptr [rsp + 16], xmm7
    mov r9, rdx
    and rdx, -16
    sub r9, rdx
    movdqu xmm1, xmmword ptr [rsi]
    movdqu xmm2, xmmword ptr [rsi + 16]
    movdqu xmm3, xmmword ptr [rsi + 32]
    movdqu xmm4, xmmword ptr [rsi + 48]
    movd xmm0, eax
    pxor xmm1, xmm0
    add rsi, 64
    sub rdx, 64
    cmp rdx, 64
    jb L_pc_fold4
    movdqa xmm5, xmmword ptr [asmgz_pclmul_k]
L_pc_loop64:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [rsi]
    pxor xmm1, xmm7
    movdqa xmm6, xmm2
    pclmulqdq xmm2, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm2, xmm6
    movdqu xmm7, xmmword ptr [rsi + 16]
    pxor xmm2, xmm7
    movdqa xmm6, xmm3
    pclmulqdq xmm3, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm3, xmm6
    movdqu xmm7, xmmword ptr [rsi + 32]
    pxor xmm3, xmm7
    movdqa xmm6, xmm4
    pclmulqdq xmm4, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm4, xmm6
    movdqu xmm7, xmmword ptr [rsi + 48]
    pxor xmm4, xmm7
    add rsi, 64
    sub rdx, 64
    cmp rdx, 64
    jae L_pc_loop64
L_pc_fold4:
    movdqa xmm5, xmmword ptr [asmgz_pclmul_k + 16]
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    pxor xmm1, xmm2
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    pxor xmm1, xmm3
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    pxor xmm1, xmm4
    test rdx, rdx
    jz L_pc_reduce
L_pc_loop16:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [rsi]
    pxor xmm1, xmm7
    add rsi, 16
    sub rdx, 16
    jnz L_pc_loop16
L_pc_reduce:
    movdqa xmm6, xmm5
    pclmulqdq xmm6, xmm1, 01h
    psrldq xmm1, 8
    pxor xmm1, xmm6
    movdqa xmm2, xmm1
    psrldq xmm2, 4
    movdqa xmm3, xmmword ptr [asmgz_pclmul_k + 48]
    movdqa xmm5, xmmword ptr [asmgz_pclmul_k + 32]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 00h
    pxor xmm1, xmm2
    movdqa xmm2, xmm1
    movdqa xmm5, xmmword ptr [asmgz_pclmul_k + 64]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 10h
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 00h
    pxor xmm1, xmm2
    psrldq xmm1, 4
    movd eax, xmm1
    test r9, r9
    jz L_pc_done
    lea r8, asmgz_crc_tab
L_pc_tail:
    movzx ecx, byte ptr [rsi]
    xor cl, al
    shr eax, 8
    xor eax, dword ptr [r8 + rcx*4]
    inc rsi
    dec r9
    jnz L_pc_tail
L_pc_done:
    movdqu xmm6, xmmword ptr [rsp]
    movdqu xmm7, xmmword ptr [rsp + 16]
    add rsp, 32
    ret
PUBLIC asmgz_crc_byte
; -----| update raw CRC-32 with one byte
asmgz_crc_byte:
    lea r8, asmgz_crc_tab
    movzx r9d, dl
    xor r9b, al
    shr eax, 8
    xor eax, dword ptr [r8 + r9*4]
    ret
PUBLIC asmgz_crc32_update
; -----| update the public incremental CRC-32
asmgz_crc32_update:
    push rdi
    push rsi
    sub rsp, 40
    mov edi, ecx
    mov rsi, rdx
    mov rdx, r8
    cmp rdx, 64
    jb L_cu_tab
    call asmgz_cpu_pclmul
    test eax, eax
    jz L_cu_tab
    mov eax, edi
    not eax
    call asmgz_crc_pclmul
    not eax
    jmp L_cu_ret
L_cu_tab:
    mov eax, edi
    not eax
    call asmgz_crc_raw
    not eax
L_cu_ret:
    add rsp, 40
    pop rsi
    pop rdi
    ret

        END
