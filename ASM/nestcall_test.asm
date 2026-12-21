; 二分定位：push 与 call/ret 混用（中间嵌套调用）
; 预期：屏幕左上角出现 "1234"
;   "1234"    → 混用正常，问题在 mov sp 0x400 或更深的嵌套
;   只有 "1"   → push 之后的第一次 call 就坏了（栈指针被 push 影响）
;   "123"     → pop 之后再 call 坏了
;   空白/飞了  → push 与 call 共用栈时指针冲突
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0

    ; 1) 干净状态下先打一个 '1'
    mov r8, 0x31
    hdmi_str r6, r8
    add r6, r6, [0x1]

    ; 2) 压栈一个值，然后在这之上做两次 call/ret
    mov r13, 0x123
    push r13

    mov r8, 0x32          ; '2'
    call [put]
    mov r8, 0x33          ; '3'
    call [put]

    ; 3) 弹栈后再 call 一次
    pop r13
    mov r8, 0x34          ; '4'
    call [put]

_h:
    IF_JMP [_h]

put:
    hdmi_str r6, r8
    add r6, r6, [0x1]
    ret
