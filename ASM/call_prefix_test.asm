; 分离 mov sp / store_32 对 call 的影响
; pos20 'S'  干净环境标记
; pos21 'P'  设置 sp + store_32 之后
; pos23 '1'  第一个 call（fn1，干净环境）
; pos24 '2'  第二个 call（fn2，带 mov sp + store_32 前缀）
; pos22 'A'  第二个 call 之后
; 预期 "SP12A"
;   缺 '2' → 带前缀的 call 不跳, 元凶是 mov sp 或 store_32
;   缺 '1' → 连干净的 call 都不跳
;   "SP12A" → 两个 call 都正常
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x14
    mov r8, 0x53          ; 'S'
    hdmi_str r6, r8

    call [fn1]            ; 干净环境的 call

    mov sp, 0x400
    mov r2, 0x300
    store_32 zr, zr, r2

    mov r6, 0x15
    mov r8, 0x50          ; 'P'
    hdmi_str r6, r8

    call [fn2]            ; 带前缀的 call

    mov r6, 0x16
    mov r8, 0x41          ; 'A'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

fn1:
    mov r6, 0x17
    mov r8, 0x31          ; '1'
    hdmi_str r6, r8
    ret

fn2:
    mov r6, 0x18
    mov r8, 0x32          ; '2'
    hdmi_str r6, r8
    ret
