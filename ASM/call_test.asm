#include "text.isa"

; 嵌套函数调用测试：MAIN -> FUNC_A -> FUNC_B -> FUNC_A -> MAIN。
; 全部标签使用 customasm 原始字节地址，正常显示 FBA!。

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]
    mov r1, 0                       ; 先清屏，避免显示上一次测试残留
    mov r2, 0x20
    mov r6, 256
CLEAR_SCREEN:
    hdmi_str r1, r2
    add r1, r1, [1]
    IF_LT r1, r6, [CLEAR_SCREEN]
    IF_JMP [MAIN]

FUNC_A:
    mov r3, 0x46                   ; 'F'
    mov r4, 0
    hdmi_str r4, r3
    call [FUNC_B]
    mov r3, 0x41                   ; 'A'：FUNC_B 返回后执行
    mov r4, 2
    hdmi_str r4, r3
    ret

FUNC_B:
    mov r3, 0x42                   ; 'B'
    mov r4, 1
    hdmi_str r4, r3
    ret

MAIN:
    call [FUNC_A]
    mov r3, 0x21                   ; '!'：FUNC_A 返回后执行
    mov r4, 3
    hdmi_str r4, r3

HALT:
    nop
    IF_JMP [HALT]
