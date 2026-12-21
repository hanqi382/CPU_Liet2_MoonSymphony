; 二分定位：嵌套调用（深度 2）
; 预期：屏幕左上角出现 "ABCD"
;   "ABCD"    → 嵌套调用正常，问题在 mov sp 0x400
;   "AB"      → 第二层 ret 回不到 f1
;   空白/飞了  → 深度 2 的 call/ret 栈操作有问题
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0
    mov r8, 0x41          ; 'A'
    call [f1]             ; 深度 1
    mov r8, 0x44          ; 'D'：全部返回后执行
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

f1:
    hdmi_str r6, r8       ; 'A'
    add r6, r6, [0x1]
    mov r8, 0x42          ; 'B'
    call [f2]             ; 深度 2
    mov r8, 0x43          ; 'C'：f2 返回后执行
    hdmi_str r6, r8
    add r6, r6, [0x1]
    ret

f2:
    hdmi_str r6, r8       ; 'B'
    add r6, r6, [0x1]
    ret
