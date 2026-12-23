# asmgz
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/i686/macros.inc"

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
.type asmgz_crc_raw, @function
asmgz_crc_raw:
    push esi
    push edi
    mov eax, dword ptr [esp + 12]
    mov esi, dword ptr [esp + 16]
    mov ecx, dword ptr [esp + 20]
    LOAD_ADDR edi, asmgz_crc_tab
    test ecx, ecx
    jz .Lcrc_done
.Lcrc_1:
    movzx edx, byte ptr [esi]
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [edi + edx*4]
    inc esi
    dec ecx
    jnz .Lcrc_1
.Lcrc_done:
    pop edi
    pop esi
    ret
.size asmgz_crc_raw, .-asmgz_crc_raw
.globl asmgz_adler32_update
.hidden asmgz_adler32_update
# -----| update packed Adler-32 (s2 << 16 | s1) over data[0..len)
# Stack arguments: initial packed value, data pointer, length.
.type asmgz_adler32_update, @function
asmgz_adler32_update:
    push ebx
    push esi
    push edi
    mov eax, dword ptr [esp + 16]
    mov esi, dword ptr [esp + 20]
    mov edi, dword ptr [esp + 24]
    movzx ebx, ax
    mov edx, eax
    shr edx, 16
    test edi, edi
    jz .Lad_done
.Lad_block:
    mov ecx, edi
    cmp ecx, 5552
    jbe .Lad_n_ok
    mov ecx, 5552
.Lad_n_ok:
    sub edi, ecx
.Lad_byte:
    movzx eax, byte ptr [esi]
    add ebx, eax
    add edx, ebx
    inc esi
    dec ecx
    jnz .Lad_byte
    mov ecx, 65521
    push edx
    mov eax, ebx
    xor edx, edx
    div ecx
    mov ebx, edx
    pop eax
    xor edx, edx
    div ecx
    test edi, edi
    jnz .Lad_block
.Lad_done:
    shl edx, 16
    mov eax, ebx
    or eax, edx
    pop edi
    pop esi
    pop ebx
    ret
.size asmgz_adler32_update, .-asmgz_adler32_update

.globl asmgz_cpu_pclmul
.hidden asmgz_cpu_pclmul
# -----| return 1 when CPUID reports SSE2 and PCLMULQDQ
.type asmgz_cpu_pclmul, @function
asmgz_cpu_pclmul:
.ifdef ASMGZ_FORCE_CRC_TABLE
    xor eax, eax
    ret
.else
    push ecx
    LOAD_ADDR ecx, .Lcpu_cache
.Lcpu_retry:
    mov eax, dword ptr [ecx]
    cmp eax, 1
    je .Lcpu_wait
    test eax, eax
    jz .Lcpu_detect
    pop ecx
    sub eax, 2
    ret
.Lcpu_wait:
    nop
    jmp .Lcpu_retry
.Lcpu_detect:
    push ebx
    push edx
    push ecx
    mov edx, 1
    xor eax, eax
    lock cmpxchg dword ptr [ecx], edx
    jne .Lcpu_lost
    mov eax, 1
    cpuid
    mov eax, ecx
    shr eax, 1
    and eax, 1
    test edx, 0x04000000
    jnz .Lcpu_have
    xor eax, eax
.Lcpu_have:
    add eax, 2
    pop ecx
    mov dword ptr [ecx], eax
    sub eax, 2
    pop edx
    pop ebx
    pop ecx
    ret
.Lcpu_lost:
    pop ecx
    pop edx
    pop ebx
    jmp .Lcpu_retry
.endif
.size asmgz_cpu_pclmul, .-asmgz_cpu_pclmul

.globl asmgz_crc_pclmul
.hidden asmgz_crc_pclmul
# -----| compute raw CRC-32 with PCLMULQDQ folding
.type asmgz_crc_pclmul, @function
asmgz_crc_pclmul:
    push ebx
    push esi
    push edi
    push ebp
    mov eax, dword ptr [esp + 20]
    mov esi, dword ptr [esp + 24]
    mov ecx, dword ptr [esp + 28]
    cmp ecx, 64
    jb .Lpc_raw
    mov ebx, ecx
    and ecx, -16
    sub ebx, ecx
    LOAD_ADDR ebp, asmgz_pclmul_k
    movdqu xmm1, xmmword ptr [esi]
    movdqu xmm2, xmmword ptr [esi + 16]
    movdqu xmm3, xmmword ptr [esi + 32]
    movdqu xmm4, xmmword ptr [esi + 48]
    movd xmm0, eax
    pxor xmm1, xmm0
    add esi, 64
    sub ecx, 64
    cmp ecx, 64
    jb .Lpc_fold4
    movdqa xmm5, xmmword ptr [ebp]
.Lpc_loop64:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [esi]
    pxor xmm1, xmm7
    movdqa xmm6, xmm2
    pclmulqdq xmm2, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm2, xmm6
    movdqu xmm7, xmmword ptr [esi + 16]
    pxor xmm2, xmm7
    movdqa xmm6, xmm3
    pclmulqdq xmm3, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm3, xmm6
    movdqu xmm7, xmmword ptr [esi + 32]
    pxor xmm3, xmm7
    movdqa xmm6, xmm4
    pclmulqdq xmm4, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm4, xmm6
    movdqu xmm7, xmmword ptr [esi + 48]
    pxor xmm4, xmm7
    add esi, 64
    sub ecx, 64
    cmp ecx, 64
    jae .Lpc_loop64
.Lpc_fold4:
    movdqa xmm5, xmmword ptr [ebp + 16]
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
    test ecx, ecx
    jz .Lpc_reduce
.Lpc_loop16:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 0x00
    pclmulqdq xmm6, xmm5, 0x11
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [esi]
    pxor xmm1, xmm7
    add esi, 16
    sub ecx, 16
    jnz .Lpc_loop16
.Lpc_reduce:
    movdqa xmm6, xmm5
    pclmulqdq xmm6, xmm1, 0x01
    psrldq xmm1, 8
    pxor xmm1, xmm6
    movdqa xmm2, xmm1
    psrldq xmm2, 4
    movdqa xmm3, xmmword ptr [ebp + 48]
    movdqa xmm5, xmmword ptr [ebp + 32]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x00
    pxor xmm1, xmm2
    movdqa xmm2, xmm1
    movdqa xmm5, xmmword ptr [ebp + 64]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x10
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 0x00
    pxor xmm1, xmm2
    psrldq xmm1, 4
    movd eax, xmm1
    test ebx, ebx
    jz .Lpc_done
    LOAD_ADDR ebp, asmgz_crc_tab
.Lpc_tail:
    movzx edx, byte ptr [esi]
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [ebp + edx*4]
    inc esi
    dec ebx
    jnz .Lpc_tail
.Lpc_done:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.Lpc_raw:
    pop ebp
    pop edi
    pop esi
    pop ebx
    jmp asmgz_crc_raw
.size asmgz_crc_pclmul, .-asmgz_crc_pclmul

.globl asmgz_crc_byte
.hidden asmgz_crc_byte
# -----| update raw CRC-32 with one byte
.type asmgz_crc_byte, @function
asmgz_crc_byte:
    push edi
    mov eax, dword ptr [esp + 8]
    movzx edx, byte ptr [esp + 12]
    LOAD_ADDR edi, asmgz_crc_tab
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [edi + edx*4]
    pop edi
    ret
.size asmgz_crc_byte, .-asmgz_crc_byte

.globl asmgz_crc32_update
# -----| update the public incremental CRC-32
.type asmgz_crc32_update, @function
asmgz_crc32_update:
    push esi
    push edi
    push ebx
    mov edi, dword ptr [esp + 16]
    mov esi, dword ptr [esp + 20]
    mov ebx, dword ptr [esp + 24]
    not edi
    cmp ebx, 64
    jb .Lcu_raw
    call asmgz_cpu_pclmul
    test eax, eax
    jz .Lcu_raw
    mov eax, edi
    push ebx
    push esi
    push eax
    call asmgz_crc_pclmul
    add esp, 12
    jmp .Lcu_done
.Lcu_raw:
    mov eax, edi
    push ebx
    push esi
    push eax
    call asmgz_crc_raw
    add esp, 12
.Lcu_done:
    not eax
    pop ebx
    pop edi
    pop esi
    ret
.size asmgz_crc32_update, .-asmgz_crc32_update

.section .note.GNU-stack,"",@progbits
