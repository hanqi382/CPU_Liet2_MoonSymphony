; main.asm 的对照版：唯一改动 = 光标从内存 0x300 搬到寄存器 r4
; 用来区分"内存光标读写"和"call/栈结构"到底哪个是元凶
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    mov sp, 0x400
    mov r4, 0x0
    call [main]
_halt:
    IF_JMP [_halt]

main:
    push r13
    add r13, sp, [0]
    mov r1, 0x48
    call [_rt_putchar]
    mov r1, 0x65
    call [_rt_putchar]
    mov r1, 0x6C
    call [_rt_putchar]
    mov r1, 0x6C
    call [_rt_putchar]
    mov r1, 0x6F
    call [_rt_putchar]
    mov r1, 0x20
    call [_rt_putchar]
    mov r1, 0x57
    call [_rt_putchar]
    mov r1, 0x6F
    call [_rt_putchar]
    mov r1, 0x72
    call [_rt_putchar]
    mov r1, 0x6C
    call [_rt_putchar]
    mov r1, 0x64
    call [_rt_putchar]
    mov r1, 0x20
    call [_rt_putchar]
    mov r1, 0x46
    call [_rt_putchar]
    mov r1, 0x50
    call [_rt_putchar]
    mov r1, 0x47
    call [_rt_putchar]
    mov r1, 0x41
    call [_rt_putchar]
    mov r1, 0x21
    call [_rt_putchar]
    mov r1, 0xA
    call [_rt_putchar]
    mov r1, 0x0
    IF_JMP [_L1]
_L1:
    add sp, r13, [0]
    pop r13
    ret

; 光标放在 r4，不再读写 0x300
_rt_putchar:
    hdmi_str r4, r1
    add r4, r4, [0x1]
    ret
