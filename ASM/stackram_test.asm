; 二分定位：push/pop 与 load_32/store_32
; 预期：屏幕左上角出现 "AC"
;   "AC"      → 两项都正常，问题在别处（mov sp / 调用嵌套层次）
;   只有 "A"  → push/pop 正常，load_32/store_32 有问题
;   空白/飞了 → push/pop 有问题
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0

    ; ---- 第一项：push / pop ----
    mov r8, 0x41          ; 'A'
    push r8
    mov r8, 0x42          ; 覆盖成 'B'
    pop r8                ; 应恢复成 'A'
    hdmi_str r6, r8
    add r6, r6, [0x1]

    ; ---- 第二项：store_32 / load_32 ----
    mov r2, 0x300
    mov r8, 0x43          ; 'C'
    store_32 zr, r8, r2
    load_32 r9, r2
    hdmi_str r6, r9

_h:
    IF_JMP [_h]
