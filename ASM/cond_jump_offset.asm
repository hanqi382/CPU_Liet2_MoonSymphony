#include "text.isa"

; CFG_CPU 的 CPU_JUMP_BYTE=1：所有跳转目标使用 customasm 原始字节地址，不再手写 /4。
; 正常结果显示 JjR!：
;   J = 立即数无条件跳转；j = 立即数条件跳转；R = 寄存器目标跳转。

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]   ; 同时开启 COND 直比和 PC 字节地址偏移
    mov r1, 0                      ; 先清屏，避免显示上一次测试残留
    mov r2, 0x20
    mov r6, 256
CLEAR_SCREEN:
    hdmi_str r1, r2
    add r1, r1, [1]
    IF_LT r1, r6, [CLEAR_SCREEN]

; ---------- 1. 立即数无条件跳转 ----------
    IF_JMP [UNCOND_OK]
    mov r3, 0x4E                   ; 'N'：未跳转
    mov r4, 0
    hdmi_str r4, r3
    IF_JMP [TEST_COND]
UNCOND_OK:
    mov r3, 0x4A                   ; 'J'
    mov r4, 0
    hdmi_str r4, r3

; ---------- 2. 立即数条件跳转 ----------
TEST_COND:
    IF_EQ zr, zr, [COND_OK]
    mov r3, 0x6E                   ; 'n'：条件跳转未发生
    mov r4, 1
    hdmi_str r4, r3
    IF_JMP [TEST_REG]
COND_OK:
    mov r3, 0x6A                   ; 'j'
    mov r4, 1
    hdmi_str r4, r3

; ---------- 3. 寄存器目标跳转 ----------
TEST_REG:
    mov r5, REG_OK                 ; customasm 标签原始字节地址
    IF_JMP_R r5
    mov r3, 0x78                   ; 'x'：寄存器目标跳转未发生
    mov r4, 2
    hdmi_str r4, r3
    IF_JMP [SHOW_RESULT]
REG_OK:
    mov r3, 0x52                   ; 'R'
    mov r4, 2
    hdmi_str r4, r3

SHOW_RESULT:
    mov r3, 0x21                   ; '!'
    mov r4, 3
    hdmi_str r4, r3

HALT:
    nop
    IF_JMP [HALT]
