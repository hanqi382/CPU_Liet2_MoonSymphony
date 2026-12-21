; 二分定位：在被调用函数内部做 load_32 / store_32
; 预期：屏幕左上角出现 "1A2B3"
;   "1A2B3"  → 组合正常，问题在别处
;   "1A"     → 第一次 put 里 store 之后坏了
;   "1"      → 进入 put 后 load 就坏了
;   空白/飞了 → 被调函数内访问内存会破坏返回地址
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0

    mov r8, 0x31          ; '1'
    hdmi_str r6, r8
    add r6, r6, [0x1]

    mov r1, 0x41          ; 'A'
    call [put]

    mov r8, 0x32          ; '2'
    hdmi_str r6, r8
    add r6, r6, [0x1]

    mov r1, 0x42          ; 'B'
    call [put]

    mov r8, 0x33          ; '3'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

; 被调函数内部做内存读写（C 的 _rt_putchar 就是这样）
put:
    mov r2, 0x300
    load_32 r3, r2
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 zr, r3, r2
    ret
