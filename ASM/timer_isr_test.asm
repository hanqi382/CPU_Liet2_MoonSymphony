; 定时器中断测试 V13 — 中断服务程序放在 0x300（3 位十六进制地址），中断内带延时循环便于 GAO 观察
; 第 3~5 行:
;   第 3 行: "A12345B"        跳转自检
;   第 4 行: "TMR" + 数字     数字由主循环 +1（r11）
;   第 5 行: "ISR" + 数字     数字由中断服务程序 +1（r13）
; 地址布局:
;   0x000~0x04A  主程序（75 条）
;   0x04B~0x2FF  NOP 填充（693 条）
;   0x300~0x30D  中断服务程序（14 条，含中断内延时循环）
;   0x30E~0x3FF  NOP 填充（242 条，把 .bin 撑满整个 4KB 指令区）
; 汇编: customasm ASM\timer_isr_test.asm -f binary -o ASM\timer_isr_test.bin
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    ; 开 COND 直比 + 时间功能区；不开 JUMP_BYTE（PC 直接装载字地址）
    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_TIME_EN]

    ; 通道 0：周期 0x100 = 256 个 LSE 节拍（约 7.8ms），占空比 50%
    cpumode CFG_TMR0_PER,  0, [0x100]
    cpumode CFG_TMR0_DUTY, 0, [0x80]

    ; 通道 0 开中断，上报 ISR_ID = 5；入口在 0x300 字
    cpumode CFG_TMR0_ISR,  0, [TMR_ISR_EN | 5]
    cpumode CFG_ISR,       5, [TMR_ISR/4]

    ; ---- 清 0x00~0x3F 为空格 ----
    mov r6, 0x0
    mov r7, 0x40
    mov r8, 0x20
CLR:
    hdmi_str r6, r8
    add r6, r6, [0x1]
    IF_LT r6, r7, [CLR/4]

    ; ---- 第 3 行: "A12345B" + 换行 ----
    mov r6, 0x0
    mov r8, 0x41
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r9, 0x31
L1:
    hdmi_str r6, r9
    add r6, r6, [0x1]
    add r9, r9, [0x1]
    mov r10, 0x36
    IF_LT r9, r10, [L1/4]
    mov r8, 0x42
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0xA
    hdmi_str r6, r8
    add r6, r6, [0x1]

    ; ---- 第 4 行: "TMR" + 数字（0x0B）+ 换行 ----
    mov r8, 0x54
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x4D
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x52
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x30
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0xA
    hdmi_str r6, r8
    add r6, r6, [0x1]

    ; ---- 第 5 行: "ISR" + 初值 '0'（数字由中断改写，0x10） ----
    mov r8, 0x49
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x53
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x52
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x30
    hdmi_str r6, r8

    ; ---- 主循环：LED + 主循环计数（TMR 数字）+ 延时 ----
    mov r3, 0x1
    mov r13, 0x0
    mov r11, 0x0
    mov r4, 0x8000
MAIN:
    outdio r3
    lsl r3, r3, [0x1]
    and r3, r3, [0xFF]
    IF_NE r3, zr, [LED_OK/4]
    mov r3, 0x1
LED_OK:
    ; TMR 后面的数字由主循环自己 +1
    add r11, r11, [0x1]
    and r9, r11, [0xF]
    mov r10, 0xA
    IF_LT r9, r10, [TMR_D/4]
    add r9, r9, [0x37]
    IF_JMP [TMR_P/4]
TMR_D:
    add r9, r9, [0x30]
TMR_P:
    mov r8, 0xB
    hdmi_str r8, r9
    ; 延时
    mov r5, 0x0
DLY:
    add r5, r5, [0x1]
    IF_LT r5, r4, [DLY/4]
    IF_JMP [MAIN/4]

    ; ---- 主程序到此结束，下面用 NOP 填到 0x300 字 ----
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop

; ---- 定时器中断服务程序：0x300 ~ 0x30D（3 位十六进制地址） ----
TMR_ISR:
    add r13, r13, [0x1]
    and r2, r13, [0xF]
    mov r1, 0xA
    IF_LT r2, r1, [ISR_HEX_D/4]
    add r2, r2, [0x37]
    IF_JMP [ISR_HEX_P/4]
ISR_HEX_D:
    add r2, r2, [0x30]
ISR_HEX_P:
    mov r1, 0x10
    hdmi_str r1, r2
    ; ---- 中断内延时：sp=0x2000 次，PC 会停在 ISR_DLY 上，GAO 容易抓 ----
    mov sp, 0x2000
    mov r12, 0x0
ISR_DLY:
    add r12, r12, [0x1]
    IF_LT r12, sp, [ISR_DLY/4]
    ret
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
    cpu_nop
