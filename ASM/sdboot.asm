#include "text.isa"

; ==========================================
; SD Card Boot Test Program
; 明显不同于默认的 Hello World!
; ==========================================

    mov r3, 0x0100      ; HDMI 从第 256 偏移 (行1起点) 开始写
    hdmi_str zr, zr

    mov r6, 0x0053      ; 'S'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0044      ; 'D'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0020      ; ' '
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0042      ; 'B'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x004F      ; 'O'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x004F      ; 'O'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0054      ; 'T'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0020      ; ' '
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x004F      ; 'O'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x004B      ; 'K'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0021      ; '!'
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x000A      ; '\n'
    hdmi_str r3, r6

halt:
    nop
    jmp [(halt/2)]
