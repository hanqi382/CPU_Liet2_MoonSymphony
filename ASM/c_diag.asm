; c_diag.asm —— C 编译器依赖指令集自检
; 屏幕 0..7 依次显示每一位的测试结果：'1'=通过，'0'=失败
;   0: mov/alu 立即数基线
;   1: push/pop 单级
;   2: push/pop 两级（LIFO 顺序）
;   3: 寄存器间接 store_32 + 立即数 load_32
;   4: 寄存器间接 load_32
;   5: sp 相对 store_32（软件栈传参方式）
;   6: call/ret 与 push/pop 混用（表达式临时 + 函数调用）
;   7: add r13, sp, [0] 帧指针 + 负偏移寻址
; 汇编：customasm ASM\c_diag.asm -f binary -o ASM\c_diag.bin

#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    ; ---- 清屏 ----
    mov r1, 0
    mov r2, 0x20
    mov r6, 0x100
CLR:
    hdmi_str r1, r2
    add r1, r1, [1]
    IF_LT r1, r6, [CLR]

    mov r9, 0x30            ; '0'
    mov r10, 0x31           ; '1'

; ---- 0: ALU 立即数 ----
T0:
    mov r4, 0
    mov r5, 0x5A
    add r5, r5, [1]
    mov r6, 0x5B
    IF_EQ r5, r6, [T0P]
    hdmi_str r4, r9
    IF_JMP [T1]
T0P:
    hdmi_str r4, r10

; ---- 1: push/pop 单级 ----
T1:
    mov r4, 1
    mov r5, 0x11
    push r5
    mov r5, 0
    pop r5
    mov r6, 0x11
    IF_EQ r5, r6, [T1P]
    hdmi_str r4, r9
    IF_JMP [T2]
T1P:
    hdmi_str r4, r10

; ---- 2: 两级 push/pop 顺序 ----
T2:
    mov r4, 2
    mov r5, 0x21
    mov r6, 0x22
    push r5
    push r6
    mov r5, 0
    mov r6, 0
    pop r6
    pop r5
    mov r3, 0x21
    IF_NE r5, r3, [T2F]
    mov r3, 0x22
    IF_EQ r6, r3, [T2P]
T2F:
    hdmi_str r4, r9
    IF_JMP [T3]
T2P:
    hdmi_str r4, r10

; ---- 3: 间接 store + 立即数 load ----
T3:
    mov r4, 3
    mov r2, 0x350
    mov r1, 0x33
    store_32 zr, r1, r2
    load_32 r1, [0x350]
    mov r3, 0x33
    IF_EQ r1, r3, [T3P]
    hdmi_str r4, r9
    IF_JMP [T4]
T3P:
    hdmi_str r4, r10

; ---- 4: 间接 load ----
T4:
    mov r4, 4
    mov r2, 0x350
    mov r1, 0
    load_32 r1, r2
    mov r3, 0x33
    IF_EQ r1, r3, [T4P]
    hdmi_str r4, r9
    IF_JMP [T5]
T4P:
    hdmi_str r4, r10

; ---- 5: sp 相对存取 ----
T5:
    mov r4, 5
    mov sp, 0x400
    mov r1, 0x55
    sub sp, sp, [1]
    store_32 zr, r1, sp
    load_32 r1, [0x3FF]
    mov r3, 0x55
    IF_EQ r1, r3, [T5P]
    hdmi_str r4, r9
    IF_JMP [T6]
T5P:
    hdmi_str r4, r10

; ---- 6: call 与 push/pop 混用 ----
T6:
    mov r4, 6
    mov r5, 0x66
    push r5
    call [FN]
    pop r5
    mov r3, 0x66
    IF_NE r5, r3, [T6F]
    mov r3, 0x99
    IF_EQ r1, r3, [T6P]
T6F:
    hdmi_str r4, r9
    IF_JMP [T7]
T6P:
    hdmi_str r4, r10

; ---- 7: 帧指针 + 负偏移 ----
T7:
    mov r4, 7
    mov sp, 0x3F0
    add r13, sp, [0]
    mov r1, 0x77
    sub sp, sp, [1]
    store_32 zr, r1, sp
    sub r2, r13, [1]
    load_32 r1, r2
    mov r3, 0x77
    IF_EQ r1, r3, [T7P]
    hdmi_str r4, r9
    IF_JMP [DONE]
T7P:
    hdmi_str r4, r10

DONE:
    IF_JMP [DONE]

FN:
    mov r1, 0x99
    ret
