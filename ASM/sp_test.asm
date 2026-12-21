; 二分定位：sp (r14) 的读写
; 预期：屏幕左上角出现 "AB"
;   "AB"     → sp 读写正常，问题在别处
;   空白/飞了 → 写 sp 破坏了某个硬件信号（r14 可能被接到别处）
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0

    ; ---- 写入 sp（C 编译器每条函数序言都会这么干）----
    mov sp, 0x400
    add r13, sp, [0]

    mov r8, 0x41          ; 'A'
    hdmi_str r6, r8
    add r6, r6, [0x1]

    ; ---- 再写回 sp（函数尾声）----
    add sp, r13, [0]

    mov r8, 0x42          ; 'B'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]
