; C 程序的去 push/pop 版本：验证 main 里 push r13 / pop r13 是否就是卡住的原因
; 预期：屏幕出现 "Hello World FPGA!"
;   出现      → 元凶是 push r13 / pop r13 与 call 的组合
;   只出前几个 → 卡在 _rt_putchar 的某处
;   空白       → call [main] 本身没跳
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    mov r2, 0x300
    store_32 zr, zr, r2
    call [main]

_halt:
    IF_JMP [_halt]

main:
    mov r1, 0x48          ; 'H'
    call [_rt_putchar]
    mov r1, 0x65          ; 'e'
    call [_rt_putchar]
    mov r1, 0x6C          ; 'l'
    call [_rt_putchar]
    mov r1, 0x6C          ; 'l'
    call [_rt_putchar]
    mov r1, 0x6F          ; 'o'
    call [_rt_putchar]
    mov r1, 0x20          ; ' '
    call [_rt_putchar]
    mov r1, 0x57          ; 'W'
    call [_rt_putchar]
    mov r1, 0x6F          ; 'o'
    call [_rt_putchar]
    mov r1, 0x72          ; 'r'
    call [_rt_putchar]
    mov r1, 0x6C          ; 'l'
    call [_rt_putchar]
    mov r1, 0x64          ; 'd'
    call [_rt_putchar]
    mov r1, 0x20          ; ' '
    call [_rt_putchar]
    mov r1, 0x46          ; 'F'
    call [_rt_putchar]
    mov r1, 0x50          ; 'P'
    call [_rt_putchar]
    mov r1, 0x47          ; 'G'
    call [_rt_putchar]
    mov r1, 0x41          ; 'A'
    call [_rt_putchar]
    mov r1, 0x21          ; '!'
    call [_rt_putchar]
    mov r1, 0x0A          ; 换行
    call [_rt_putchar]
    ret

_rt_putchar:
    mov r2, 0x300
    load_32 r3, r2
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 zr, r3, r2
    ret
