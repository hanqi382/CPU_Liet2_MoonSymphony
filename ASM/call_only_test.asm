; 定位 main_probe 卡在 call 的具体环节
; 前缀与 main_probe 完全相同（mov sp, 0x400 + store_32 清 0x300）
; pos20 'S' / pos21 'P' / pos23 'F'(函数内) / pos22 'A'(call 返回后)
; 预期 "SPFA"
;   只有 SP → call [fn] 没跳转
;   SPF     → 跳进函数了，ret 没回来
;   SPFA    → call/ret 都正常，问题在 main 里紧跟 call 的 push r13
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
    ret
