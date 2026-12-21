; 复刻 main.bin 的完整骨架 + 段间探针
; 探针 'S' pos20 : 启动存活（cpumode 之后）
; 探针 'P' pos21 : sp=0x400 + 光标清零之后
; 探针 'M' pos22 : call main + push r13 + add r13,sp 之后
; 正文 'H' 'i' pos0/pos1 : _rt_putchar（load→hdmi_str→store 递增）
; 预期 "SPMHi"
;   缺 S        → cpumode 后就没走
;   缺 P        → mov sp / store 清零段有问题
;   缺 M        → call main / push r13 / add r13,sp 有问题
;   缺 Hi       → _rt_putchar 段有问题
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    mov r6, 0x14          ; pos 20
    mov r8, 0x53          ; 'S'
    hdmi_str r6, r8

    mov sp, 0x400
    mov r2, 0x300
    store_32 zr, zr, r2

    mov r6, 0x15          ; pos 21
    mov r8, 0x50          ; 'P'
    hdmi_str r6, r8

    call [main]

_halt:
    IF_JMP [_halt]

main:
    push r13
    add r13, sp, [0]

    mov r6, 0x16          ; pos 22
    mov r8, 0x4D          ; 'M'
    hdmi_str r6, r8

    mov r1, 0x48          ; 'H'
    call [_rt_putchar]
    mov r1, 0x69          ; 'i'
    call [_rt_putchar]

    add sp, r13, [0]
    pop r13
    ret

_rt_putchar:
    mov r2, 0x300
    load_32 r3, r2
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 zr, r3, r2
    ret
