#include "text.isa"

; ==========================================
; Hello World 程序
; 同时通过 HDMI 和 UART 输出 "Hello World!"
; ==========================================

    ; customasm 标签是字节地址, 跳转目标自己除以 4 转成 word 地址

    mov r3, 0x0000      ; HDMI 显示位置/控制初始化
    sys_uart_tx zr
    hdmi_str zr, zr

    mov r6, 0x0048      ; 'H'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0065      ; 'e'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x006C      ; 'l'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x006C      ; 'l'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x006F      ; 'o'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0020      ; ' '
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0057      ; 'W'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x006F      ; 'o'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0072      ; 'r'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x006C      ; 'l'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0064      ; 'd'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x0021      ; '!'
    sys_uart_tx r6
    hdmi_str r3, r6
    add r3, r3, [0x0001]

    mov r6, 0x000A      ; '\n' (换行)
    sys_uart_tx r6
    hdmi_str r3, r6

halt:
    nop                 ; 程序结束，空转等待
    jmp [(halt/4)]