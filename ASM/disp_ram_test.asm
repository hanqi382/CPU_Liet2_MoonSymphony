; 二分定位：store_32 是否破坏显示
; 预期：屏幕左上角出现 "XYZ"
;   "XYZ" → 内存写不影响显示，问题在别处
;   "XY"  → 写 0x300 没事，写 0x100 破坏了显示
;   "X"   → 写 0x300 就破坏了显示
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0

    ; ---- X：先证明显示通路正常 ----
    mov r8, 0x58          ; 'X'
    hdmi_str r6, r8

    ; ---- 写 0x300 再打 Y ----
    mov r2, 0x300
    mov r9, 0x99
    store_32 zr, r9, r2

    add r6, r6, [0x1]
    mov r8, 0x59          ; 'Y'
    hdmi_str r6, r8

    ; ---- 写 0x100 再打 Z ----
    mov r2, 0x100
    mov r9, 0x88
    store_32 zr, r9, r2

    add r6, r6, [0x1]
    mov r8, 0x5A          ; 'Z'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]
