; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        .686
        .XMM
        .model flat
        OPTION CASEMAP:NONE

        EXTERN _asmgz_crc_tab:BYTE
        EXTERN _asmgz_pclmul_k:BYTE

LOAD_ADDR MACRO dst, src
        mov dst, offset src
ENDM

; -----| cached PCLMULQDQ detection: 0 = unknown, 1 = busy, 2 = no, 3 = yes
IFNDEF ASMGZ_FORCE_CRC_TABLE
.data?
        ALIGN 4
_asmgz_cpu_cache dd ?
ENDIF

.code
PUBLIC _asmgz_crc_raw
; -----| compute raw CRC-32 with the byte table
_asmgz_crc_raw:
    push esi
    push edi
    mov eax, dword ptr [esp + 12]
    mov esi, dword ptr [esp + 16]
    mov ecx, dword ptr [esp + 20]
    LOAD_ADDR edi, _asmgz_crc_tab
    test ecx, ecx
    jz L_crc_done
L_crc_1:
    movzx edx, byte ptr [esi]
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [edi + edx*4]
    inc esi
    dec ecx
    jnz L_crc_1
L_crc_done:
    pop edi
    pop esi
    ret

PUBLIC _asmgz_adler32_update
; -----| update packed Adler-32 (s2 << 16 | s1), 5552-byte blocks
_asmgz_adler32_update:
    push ebx
    push esi
    push edi
    push ebp
    mov eax, dword ptr [esp + 20]
    movzx ebx, ax
    mov ebp, eax
    shr ebp, 16
    mov esi, dword ptr [esp + 24]
    mov edi, dword ptr [esp + 28]
    test edi, edi
    jz L_ad_done
L_ad_block:
    mov ecx, edi
    cmp ecx, 5552
    jbe L_ad_n_ok
    mov ecx, 5552
L_ad_n_ok:
    sub edi, ecx
L_ad_byte:
    movzx eax, byte ptr [esi]
    add ebx, eax
    add ebp, ebx
    inc esi
    dec ecx
    jnz L_ad_byte
    mov ecx, 65521
    mov eax, ebx
    xor edx, edx
    div ecx
    mov ebx, edx
    mov eax, ebp
    xor edx, edx
    div ecx
    mov ebp, edx
    test edi, edi
    jnz L_ad_block
L_ad_done:
    shl ebp, 16
    mov eax, ebx
    or eax, ebp
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

PUBLIC _asmgz_cpu_pclmul
; -----| return 1 when CPUID reports SSE2 and PCLMULQDQ
_asmgz_cpu_pclmul:
IFDEF ASMGZ_FORCE_CRC_TABLE
    xor eax, eax
    ret
ELSE
    push ecx
    LOAD_ADDR ecx, _asmgz_cpu_cache
L_cpu_retry:
    mov eax, dword ptr [ecx]
    cmp eax, 1
    je L_cpu_wait
    test eax, eax
    jz L_cpu_detect
    pop ecx
    sub eax, 2
    ret
L_cpu_wait:
    nop
    jmp L_cpu_retry
L_cpu_detect:
    push ebx
    push edx
    push ecx
    mov edx, 1
    xor eax, eax
    lock cmpxchg dword ptr [ecx], edx
    jne L_cpu_lost
    mov eax, 1
    cpuid
    mov eax, ecx
    shr eax, 1
    and eax, 1
    test edx, 04000000h
    jnz L_cpu_have
    xor eax, eax
L_cpu_have:
    add eax, 2
    pop ecx
    mov dword ptr [ecx], eax
    sub eax, 2
    pop edx
    pop ebx
    pop ecx
    ret
L_cpu_lost:
    pop ecx
    pop edx
    pop ebx
    jmp L_cpu_retry
ENDIF

PUBLIC _asmgz_crc_pclmul
; -----| compute raw CRC-32 with PCLMULQDQ folding
_asmgz_crc_pclmul:
    push ebx
    push esi
    push edi
    push ebp
    mov eax, dword ptr [esp + 20]
    mov esi, dword ptr [esp + 24]
    mov ecx, dword ptr [esp + 28]
    cmp ecx, 64
    jb L_pc_raw
    sub esp, 32
    movdqu xmmword ptr [esp], xmm6
    movdqu xmmword ptr [esp + 16], xmm7
    mov ebx, ecx
    and ecx, -16
    sub ebx, ecx
    LOAD_ADDR ebp, _asmgz_pclmul_k
    movdqu xmm1, xmmword ptr [esi]
    movdqu xmm2, xmmword ptr [esi + 16]
    movdqu xmm3, xmmword ptr [esi + 32]
    movdqu xmm4, xmmword ptr [esi + 48]
    movd xmm0, eax
    pxor xmm1, xmm0
    add esi, 64
    sub ecx, 64
    cmp ecx, 64
    jb L_pc_fold4
    movdqa xmm5, xmmword ptr [ebp]
L_pc_loop64:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [esi]
    pxor xmm1, xmm7
    movdqa xmm6, xmm2
    pclmulqdq xmm2, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm2, xmm6
    movdqu xmm7, xmmword ptr [esi + 16]
    pxor xmm2, xmm7
    movdqa xmm6, xmm3
    pclmulqdq xmm3, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm3, xmm6
    movdqu xmm7, xmmword ptr [esi + 32]
    pxor xmm3, xmm7
    movdqa xmm6, xmm4
    pclmulqdq xmm4, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm4, xmm6
    movdqu xmm7, xmmword ptr [esi + 48]
    pxor xmm4, xmm7
    add esi, 64
    sub ecx, 64
    cmp ecx, 64
    jae L_pc_loop64
L_pc_fold4:
    movdqa xmm5, xmmword ptr [ebp + 16]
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
    test ecx, ecx
    jz L_pc_reduce
L_pc_loop16:
    movdqa xmm6, xmm1
    pclmulqdq xmm1, xmm5, 00h
    pclmulqdq xmm6, xmm5, 11h
    pxor xmm1, xmm6
    movdqu xmm7, xmmword ptr [esi]
    pxor xmm1, xmm7
    add esi, 16
    sub ecx, 16
    jnz L_pc_loop16
L_pc_reduce:
    movdqa xmm6, xmm5
    pclmulqdq xmm6, xmm1, 01h
    psrldq xmm1, 8
    pxor xmm1, xmm6
    movdqa xmm2, xmm1
    psrldq xmm2, 4
    movdqa xmm3, xmmword ptr [ebp + 48]
    movdqa xmm5, xmmword ptr [ebp + 32]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 00h
    pxor xmm1, xmm2
    movdqa xmm2, xmm1
    movdqa xmm5, xmmword ptr [ebp + 64]
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 10h
    pand xmm1, xmm3
    pclmulqdq xmm1, xmm5, 00h
    pxor xmm1, xmm2
    psrldq xmm1, 4
    movd eax, xmm1
    test ebx, ebx
    jz L_pc_done
    LOAD_ADDR ebp, _asmgz_crc_tab
L_pc_tail:
    movzx edx, byte ptr [esi]
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [ebp + edx*4]
    inc esi
    dec ebx
    jnz L_pc_tail
L_pc_done:
    movdqu xmm6, xmmword ptr [esp]
    movdqu xmm7, xmmword ptr [esp + 16]
    add esp, 32
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
L_pc_raw:
    pop ebp
    pop edi
    pop esi
    pop ebx
    jmp _asmgz_crc_raw

PUBLIC _asmgz_crc_byte
; -----| update raw CRC-32 with one byte
_asmgz_crc_byte:
    push edi
    mov eax, dword ptr [esp + 8]
    movzx edx, byte ptr [esp + 12]
    LOAD_ADDR edi, _asmgz_crc_tab
    xor dl, al
    shr eax, 8
    xor eax, dword ptr [edi + edx*4]
    pop edi
    ret

PUBLIC _asmgz_crc32_update
; -----| update the public incremental CRC-32
_asmgz_crc32_update:
    push esi
    push edi
    push ebx
    mov edi, dword ptr [esp + 16]
    mov esi, dword ptr [esp + 20]
    mov ebx, dword ptr [esp + 24]
    not edi
    cmp ebx, 64
    jb L_cu_raw
    call _asmgz_cpu_pclmul
    test eax, eax
    jz L_cu_raw
    mov eax, edi
    push ebx
    push esi
    push eax
    call _asmgz_crc_pclmul
    add esp, 12
    jmp L_cu_done
L_cu_raw:
    mov eax, edi
    push ebx
    push esi
    push eax
    call _asmgz_crc_raw
    add esp, 12
L_cu_done:
    not eax
    pop ebx
    pop edi
    pop esi
    ret


        END
