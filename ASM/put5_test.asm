; 输出 5 个不同字母，定位字符/光标通路
; 预期 "ABCDE"（pos 0~4）
;   "ABCDE"       → _rt_putchar 完全正常，问题在长字符串或特定字符
;   "GGGGG"/全 G  → 字符参数(r1)没送进去，或 hdmi_str 参数错位
;   空白          → 程序又没跑
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    store_32 [0x0300], zr

    ; 垫几条，避开开机早期窗口
    mov r7, 0x0
    mov r7, 0x1
    mov r7, 0x2
    mov r7, 0x3
    mov r7, 0x4
    mov r7, 0x5

    call [main]

_halt:
    IF_JMP [_halt]

main:
    mov r1, 0x41          ; 'A'
    call [put]
    mov r1, 0x42          ; 'B'
    call [put]
    mov r1, 0x43          ; 'C'
    call [put]
    mov r1, 0x44          ; 'D'
    call [put]
    mov r1, 0x45          ; 'E'
    call [put]
    ret

put:
    load_32 r3, [0x0300]
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 [0x0300], r3
    ret
