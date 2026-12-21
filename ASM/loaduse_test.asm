; 定位 load_32 结果到寄存器写回是否有 1 拍延迟（load -> use 冒险）
; pos0: load -> 紧邻 hdmi_str（main.bin / putram_test 的形态）
; pos1: load -> 1 条无关指令 -> hdmi_str
; pos2: 被调函数内 load -> 紧邻 hdmi_str
; 预期 "ABC"
;   "ABC"  → load 写回无延迟，问题在别处
;   " BC"  → 紧邻 use 丢数据，需要间隔 1 条
;   "AB"   → call 内失败
;   空白    → 预置 store 就没生效
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    ; ---- pos0：load 后紧邻使用 ----
    mov r2, 0x300
    mov r9, 0x41          ; 'A'
    store_32 zr, r9, r2

    mov r6, 0x0
    load_32 r3, r2
    hdmi_str r6, r3

    ; ---- pos1：load 后隔 1 条无关指令 ----
    mov r2, 0x301
    mov r9, 0x42          ; 'B'
    store_32 zr, r9, r2

    mov r6, 0x1
    load_32 r3, r2
    add r7, r7, [0x0]     ; 无害间隔指令
    hdmi_str r6, r3

    ; ---- pos2：被调函数内 load 后紧邻使用 ----
    mov r2, 0x302
    mov r9, 0x43          ; 'C'
    store_32 zr, r9, r2

    mov r6, 0x2
    call [put]

_h:
    IF_JMP [_h]

put:
    load_32 r3, r2
    hdmi_str r6, r3
    ret
