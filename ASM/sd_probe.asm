#include "text.isa"

; ============================================================
; SD Probe — 验证 SD 启动读真实有效
; 屏幕第4行显示 "SD CNT=" + 数字, 0..9 循环跳动
; 跳转目标 = 字节地址 / 4 (PC 是字计数, jump_addr = Immediate)
; ============================================================

; ---- 清屏: 写 256 个空格 ----
    mov r3, 0
    mov r6, 0x20
clr:
    hdmi_str r3, r6
    add r3, r3, [1]
    cmp r3, [256]
    jne [(clr/4)]

; ---- 写 "SD CNT=" 到位置 0..6 ----
    mov r3, 0
    mov r6, 0x0053      ; 'S'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0044      ; 'D'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0020      ; ' '
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0043      ; 'C'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x004E      ; 'N'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0054      ; 'T'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x003D      ; '='
    hdmi_str r3, r6
    add r3, r3, [1]

; ---- 数字 0..9 循环 ----
    mov r12, 0x0030     ; '0'
loop:
    mov r3, 7
    hdmi_str r3, r12    ; 显示数字到位置 7

    mov r8, 0x0080      ; 外层延时次数
outer:
    mov r7, 0
inner:
    add r7, r7, [1]
    cmp r7, [0xFFFF]     ; 内层计数到 65535
    jne [(inner/4)]
    sub r8, r8, [1]      ; 必须 subi (立即数零扩展, addi -1 ≠ 减1)
    cmp r8, [0]
    jne [(outer/4)]

    add r12, r12, [1]
    cmp r12, [0x3A]      ; 到 ':' 则回绕
    jne [(loop/4)]
    mov r12, 0x0030
    jmp [(loop/4)]
