; asmgz
; Copyright (c) 2027 Tine Samir
; MIT License

        MACRO
$lab    MOV64 $reg, $val
        movz $reg, #(($val) & 0xffff)
        movk $reg, #((($val) >> 16) & 0xffff), lsl #16
        MEND

        MACRO
$lab    LDR32 $reg, $base, $off
        IF ($off) > 16380
        MOV64 x16, $off
        ldr $reg, [$base, x16]
        ELSE
        ldr $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    STR32 $reg, $base, $off
        IF ($off) > 16380
        MOV64 x16, $off
        str $reg, [$base, x16]
        ELSE
        str $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    LDR64 $reg, $base, $off
        IF ($off) > 32760
        MOV64 x16, $off
        ldr $reg, [$base, x16]
        ELSE
        ldr $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    STR64 $reg, $base, $off
        IF ($off) > 32760
        MOV64 x16, $off
        str $reg, [$base, x16]
        ELSE
        str $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    LDR16 $reg, $base, $off
        IF ($off) > 8190
        MOV64 x16, $off
        ldrh $reg, [$base, x16]
        ELSE
        ldrh $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    STR16 $reg, $base, $off
        IF ($off) > 8190
        MOV64 x16, $off
        strh $reg, [$base, x16]
        ELSE
        strh $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    LDR8 $reg, $base, $off
        IF ($off) > 4095
        MOV64 x16, $off
        ldrb $reg, [$base, x16]
        ELSE
        ldrb $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    STR8 $reg, $base, $off
        IF ($off) > 4095
        MOV64 x16, $off
        strb $reg, [$base, x16]
        ELSE
        strb $reg, [$base, #($off)]
        ENDIF
        MEND

        MACRO
$lab    ADD_OFF $dst, $base, $off
        IF ($off) > 4095
        MOV64 x16, $off
        add $dst, $base, x16
        ELSE
        add $dst, $base, #($off)
        ENDIF
        MEND

        MACRO
$lab    LOAD_ADDR $reg, $sym
        adrp $reg, $sym
        add $reg, $reg, $sym
        MEND
        END
