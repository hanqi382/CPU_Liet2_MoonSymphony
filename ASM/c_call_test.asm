; 复刻 C 运行时的最小结构：call/ret + DPB 读写 + 字节模式
; 预期：屏幕左上角出现 "HI" 后换行
;   出现 HI      → call/ret、load/store 在字节模式下都正常，问题在 C 生成的其他指令
;   无输出       → call/ret 或 load/store 有问题，继续二分
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    mov sp, 0x400
    mov r2, 0x300
    store_32 zr, zr, r2
    call [main]

_halt:
    IF_JMP [_halt]

main:
    push r13
    add r13, sp, [0]
    mov r1, 0x48          ; 'H'
    call [_rt_putchar]
    mov r1, 0x49          ; 'I'
    call [_rt_putchar]
    mov r1, 0xA           ; 换行
    call [_rt_putchar]
    add sp, r13, [0]
    pop r13
    ret

_rt_putchar:
    mov r2, 0x300
    load_32 r3, r2
    hdmi_str r3, r1
    add r3, r3, [1]
    store_32 zr, r3, r2
    ret
