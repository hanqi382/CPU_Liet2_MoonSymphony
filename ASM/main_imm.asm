; C 程序改用立即数寻址：绕过 mov r2 / load r3,r2 的寄存器依赖
; 预期：屏幕出现 "Hello World FPGA!"
;   出现       → 原来失败是因为光标变量 0x300 没读对（寄存器寻址问题）
;   仍然空白   → call [main] 或 _rt_putchar 的通路本身有问题
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    ; 光标变量直接清零，不用 r2
    store_32 [0x0300], zr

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
    load_32 r3, [0x0300]  ; 光标：立即数寻址
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 [0x0300], r3
    ret
