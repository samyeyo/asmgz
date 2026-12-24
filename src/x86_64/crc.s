# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

# -----| cached PCLMULQDQ detection: 0 = unknown, 1 = busy, 2 = no, 3 = yes
.ifndef ASMGZ_FORCE_CRC_TABLE
.bss
.p2align 2
.Lcpu_cache:
    .zero 4
.endif

.text
.globl asmgz_crc_raw
.hidden asmgz_crc_raw
# -----| compute raw CRC-32 with the byte table
.section .text.asmgz_crc_raw,"ax",@progbits
.type asmgz_crc_raw, @function
asmgz_crc_raw:
    lea r8, [rip + asmgz_crc_tab]
    test rdx, rdx
    jz .Lcrc_done
.Lcrc_1:
    movzx ecx, byte ptr [rsi]
    xor cl, al
    shr eax, 8
    xor eax, dword ptr [r8 + rcx*4]
    inc rsi
    dec rdx
    jnz .Lcrc_1
.Lcrc_done:
    ret
.size asmgz_crc_raw, .-asmgz_crc_raw
.globl asmgz_adler32_update
.hidden asmgz_adler32_update
# -----| update packed Adler-32 (s2 << 16 | s1) over rsi[0..rdx)
# Uses 5552-byte blocks so the accumulators stay below 2^32.
.section .text.asmgz_adler32_update,"ax",@progbits
.type asmgz_adler32_update, @function
asmgz_adler32_update:
    movzx r8d, ax
    mov r9d, eax
    shr r9d, 16
    mov r10, rdx
    test r10, r10
    jz .Lad_done
.Lad_block:
    mov rcx, r10
    cmp rcx, 5552
    jbe .Lad_n_ok
    mov ecx, 5552
.Lad_n_ok:
    sub r10, rcx
.Lad_byte:
    movzx eax, byte ptr [rsi]
    add r8d, eax
    add r9d, r8d
    inc rsi
    dec rcx
    jnz .Lad_byte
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
    jnz .Lad_block
.Lad_done:
    shl r9d, 16
    mov eax, r8d
    or eax, r9d
    ret
.size asmgz_adler32_update, .-asmgz_adler32_update
.globl asmgz_cpu_pclmul
.hidden asmgz_cpu_pclmul
# -----| return 1 when CPUID reports PCLMULQDQ
.section .text.asmgz_cpu_pclmul,"ax",@progbits
.type asmgz_cpu_pclmul, @function
asmgz_cpu_pclmul:
.ifdef ASMGZ_FORCE_CRC_TABLE
    xor eax, eax
    ret
.else
.Lcpu_retry:
    mov eax, dword ptr [rip + .Lcpu_cache]
    cmp eax, 1
    je .Lcpu_wait
    test eax, eax
    jz .Lcpu_detect
    sub eax, 2
    ret
.Lcpu_wait:
    pause
    jmp .Lcpu_retry
.Lcpu_detect:
    push rbx
    push rcx
    push rdx
    mov ecx, 1
    xor eax, eax
    lock cmpxchg dword ptr [rip + .Lcpu_cache], ecx
    jne .Lcpu_lost
    mov eax, 1
    cpuid
    shr ecx, 1
    and ecx, 1
    lea eax, [rcx + 2]
    mov dword ptr [rip + .Lcpu_cache], eax
    pop rdx
    pop rcx
    pop rbx
    sub eax, 2
    ret
.Lcpu_lost:
    pop rdx
    pop rcx
    pop rbx
    jmp .Lcpu_retry
.endif
.size asmgz_cpu_pclmul, .-asmgz_cpu_pclmul
.globl asmgz_crc_pclmul
.hidden asmgz_crc_pclmul
# -----| compute raw CRC-32 with PCLMULQDQ folding
.section .text.asmgz_crc_pclmul,"ax",@progbits
.type asmgz_crc_pclmul, @function
asmgz_crc_pclmul:
    cmp rdx, 64
    jb asmgz_crc_raw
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
    jb .Lpc_fold4
    movdqa xmm5, xmmword ptr [rip + asmgz_pclmul_k]
.Lpc_loop64:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [rsi]
    pxor xmm1, xmm7
    movdqa xmm6, xmm2
    pclmulqdq xmm2, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm2, xmm6
    movdqu xmm7, xmmword ptr [rsi + 16]
    pxor xmm2, xmm7
    movdqa xmm6, xmm3
    pclmulqdq xmm3, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm3, xmm6
    movdqu xmm7, xmmword ptr [rsi + 32]
    pxor xmm3, xmm7
    movdqa xmm6, xmm4
    pclmulqdq xmm4, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm4, xmm6
    movdqu xmm7, xmmword ptr [rsi + 48]
    pxor xmm4, xmm7
    add rsi, 64
    sub rdx, 64
    cmp rdx, 64
    jae .Lpc_loop64
.Lpc_fold4:
    movdqa xmm5, xmmword ptr [rip + asmgz_pclmul_k + 16]
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    pxor xmm1, xmm2
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    pxor xmm1, xmm3
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    pxor xmm1, xmm4
    test rdx, rdx
    jz .Lpc_reduce
.Lpc_loop16:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [rsi]
    pxor xmm1, xmm7
    add rsi, 16
    sub rdx, 16
    jnz .Lpc_loop16
.Lpc_reduce:
    movdqa xmm6, xmm5
    pclmulqdq xmm6, xmm1, 0x01
    psrldq xmm1, 8
    pxor xmm1, xmm6
    movdqa xmm2, xmm1
    psrldq xmm2, 4
    movdqa xmm3, xmmword ptr [rip + asmgz_pclmul_k + 48]
    movdqa xmm5, xmmword ptr [rip + asmgz_pclmul_k + 32]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x00
    pxor xmm1, xmm2
    movdqa xmm2, xmm1
    movdqa xmm5, xmmword ptr [rip + asmgz_pclmul_k + 64]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x10
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x00
    pxor xmm1, xmm2
    psrldq xmm1, 4
    movd eax, xmm1
    test r9, r9
    jz .Lpc_done
    lea r8, [rip + asmgz_crc_tab]
.Lpc_tail:
    movzx ecx, byte ptr [rsi]
    xor cl, al
    shr eax, 8
    xor eax, dword ptr [r8 + rcx*4]
    inc rsi
    dec r9
    jnz .Lpc_tail
.Lpc_done:
    ret
.size asmgz_crc_pclmul, .-asmgz_crc_pclmul
.globl asmgz_crc_byte
.hidden asmgz_crc_byte
# -----| update raw CRC-32 with one byte
.section .text.asmgz_crc_byte,"ax",@progbits
.type asmgz_crc_byte, @function
asmgz_crc_byte:
    lea r8, [rip + asmgz_crc_tab]
    movzx r9d, dl
    xor r9b, al
    shr eax, 8
    xor eax, dword ptr [r8 + r9*4]
    ret
.size asmgz_crc_byte, .-asmgz_crc_byte
.globl asmgz_crc32_update
# -----| update the public incremental CRC-32
.section .text.asmgz_crc32_update,"ax",@progbits
.type asmgz_crc32_update, @function
asmgz_crc32_update:
    cmp rdx, 64
    jb .Lcu_tab
    call asmgz_cpu_pclmul
    test eax, eax
    jz .Lcu_tab
    mov eax, edi
    not eax
    call asmgz_crc_pclmul
    not eax
    ret
.Lcu_tab:
    mov eax, edi
    not eax
    call asmgz_crc_raw
    not eax
    ret
.size asmgz_crc32_update, .-asmgz_crc32_update

.section .note.GNU-stack,"",@progbits
