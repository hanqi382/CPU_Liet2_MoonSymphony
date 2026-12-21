; 验证：call 位置靠前是否导致字节地址模式未生效
; 与 main_imm 内容完全相同，只是在 call 之前垫 6 条无害指令，把 call 从 word 2 推到 word 8
; 预期：屏幕出现 "Hello World FPGA!"
;   出现   → 根因就是 cpumode(CPU_JUMP_BYTE) 生效太晚，靠前的 call/jmp 按 word 地址解释
;   仍空白 → 假设不成立，问题在别处
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    store_32 [0x0300], zr     ; word 1

    ; 垫 6 条无害指令，把 call 推到 word 8
    mov r7, 0x0
    mov r7, 0x1
    mov r7, 0x2
    mov r7, 0x3
    mov r7, 0x4
    mov r7, 0x5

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
    load_32 r3, [0x0300]
    hdmi_str r3, r1
    add r3, r3, [0x1]
    store_32 [0x0300], r3
    ret
