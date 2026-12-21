; 唯一区分：call 到底有没有跳转（函数内不 ret，直接跳 halt）
; pos20 'S' / pos21 'P' / pos23 'F'(函数内) / pos22 'A'(call 之后)
;   "SPF" → call 跳进去了，且函数内 hdmi_str 正常  => 问题在 ret
;   "SPA" → call 根本没有跳转
;   "SP"  → call 跳了但函数内 hdmi_str 失效
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x14
    mov r8, 0x53          ; 'S'
    hdmi_str r6, r8

    mov sp, 0x400
    mov r2, 0x300
    store_32 zr, zr, r2

    mov r6, 0x15
    mov r8, 0x50          ; 'P'
    hdmi_str r6, r8

    call [fn]

    mov r6, 0x16
    mov r8, 0x41          ; 'A'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

fn:
    mov r6, 0x17
    mov r8, 0x46          ; 'F'
    hdmi_str r6, r8
    IF_JMP [_h]           ; 不 ret，直接停在 halt
