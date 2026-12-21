; ============================================================
; 由 ccliet 生成（Rust 前端 -> customasm 后端）
; 内存布局: 代码 0x000-0x2FF | 全局数据 0x300- | 软件栈 0x3FF 向下
; ============================================================
; ---- 以下为内联 ISA 定义（来自 F:\project\FPGA\CPU_Liet2_138K\ASM\text.isa）----
zr = 0b0000
r1 = 0b0001
r2 = 0b0010
r3 = 0b0011
r4 = 0b0100
r5 = 0b0101
r6 = 0b0110
r7 = 0b0111
r8 = 0b1000
r9 = 0b1001
r10 = 0b1010
r11 = 0b1011
r12 = 0b1100
r13 = 0b1101
sp = 0b1110
flags = 0b1111
; CPUMODE 配置区地址
CFG_CPU = 0b0000
; 定时器配置区：每区 8 个通道，第二个参数传区内通道号 0~7。通道 0~7 用 TMR0，8~15 用 TMR1，16~23 用 TMR2，24~31 用 TMR3。
CFG_TMR0_PER = 0b0100
CFG_TMR0_DUTY = 0b0101
CFG_TMR1_PER = 0b0110
CFG_TMR1_DUTY = 0b0111
CFG_TMR2_PER = 0b1000
CFG_TMR2_DUTY = 0b1001
CFG_TMR3_PER = 0b1010
CFG_TMR3_DUTY = 0b1011
; 定时器中断配置区：每区 8 个通道，第二个参数同样传区内通道号 0~7。
CFG_TMR0_ISR = 0b1100
CFG_TMR1_ISR = 0b1101
CFG_TMR2_ISR = 0b1110
CFG_TMR3_ISR = 0b1111
; 中断设置值：bit15=该通道中断使能，bit4:0=该通道上报的 ISR_ID
TMR_ISR_EN = 0b1000000000000000
CFG_ISR = 0b0010
CFG_ISR_R = 0b0011

; CFG_CPU 功能位，可按位或组合
CPU_COND_DIRECT = 0b0000000000000010
CPU_JUMP_BYTE = 0b0000000000000100
; 时间功能区使能：必须先置 1，4~15 号区的定时器配置才生效（0 时全部忽略）
CPU_TIME_EN = 0b0000000000001000

Q0 = 0b0000
Q1 = 0b0001
Q2 = 0b0010
Q3 = 0b0011

#ruledef
{


nop=>0b00000000000000000000000000000000

in {a:u4}=>0b00000001@a@0b000000000000000000000000
keyboard {a:u4}=>0b00000011@a@0b000000000000000000000000
time_0 {a:u4}=>0b00000101@a@0b000000000000000000000000
time_1 {a:u4}=>0b00000110@a@0b000000000000000000000000
counter {a:u4}=>0b00000111@a@0b000000000000000000000000

out {a:u4}=>0b00000010@0b00000000@a@0b000000000000
out [{a:u16}]=>0b00010010@0b00000000@a

outdio {a:u4}=>0b00001010@0b000000000000@a@0b00000000
outdio [{a:u16}]=>0b00011010@0b00000000@a

sys_uart_tx {a:u4}=>0b00001000@0b000000000000@a@0b00000000
sys_uart_tx [{a:u16}]=>0b00011000@0b00000000@a

sys_uart_rx {a:u4}=>0b00001001@a@0b00000000000000000000

; 定时器读出：索引 = 寄存器选择<<5 | 通道号（00 计数器，01 周期，10 占空比，11 中断配置）
; 例：tmr_rd r1, [0x05]  → 读通道 5 的当前计数器
tmr_rd {a:u4},{b:u4}=>0b00001101@a@b@0b0000000000000000
tmr_rd {a:u4},[{b:u16}]=>0b00011101@a@0b0000@b

hdmi_str {a:u4},{b:u4}=>0b00001011@0b0000@a@0b0000@b@0b00000000
hdmi-str {a:u4},[{b:u16}]=>0b00011011@0b0000@a@b

screen {a:u4},{b:u4}=>0b00000100@0b0000@a@0b0000@b@0b00000000
screen {a:u4},{b:u16}=>0b00010100@0b0000@a@b

nand {a:u4},{b:u4},{c:u4}=>0b00100000@a@b@0b0000@c@0b00000000
or {a:u4},{b:u4},{c:u4}=>0b00100001@a@b@0b0000@c@0b00000000
and {a:u4},{b:u4},{c:u4}=>0b00100010@a@b@0b0000@c@0b00000000
nor {a:u4},{b:u4},{c:u4}=>0b00100011@a@b@0b0000@c@0b00000000
add {a:u4},{b:u4},{c:u4}=>0b00100100@a@b@0b0000@c@0b00000000
sub {a:u4},{b:u4},{c:u4}=>0b00100101@a@b@0b0000@c@0b00000000
xor {a:u4},{b:u4},{c:u4}=>0b00100110@a@b@0b0000@c@0b00000000
lsl {a:u4},{b:u4},{c:u4}=>0b00100111@a@b@0b0000@c@0b00000000
lsr {a:u4},{b:u4},{c:u4}=>0b00101000@a@b@0b0000@c@0b00000000
asr {a:u4},{b:u4},{c:u4}=>0b00101001@a@b@0b0000@c@0b00000000
cmp {a:u4},{b:u4}=>0b00101010@0b1111@a@0b0000@b@0b00000000



nand {a:u4},{b:u4},[{c:u16}]=>0b00110000@a@b@c
or {a:u4},{b:u4},[{c:u16}]=>0b00110001@a@b@c
and {a:u4},{b:u4},[{c:u16}]=>0b00110010@a@b@c
nor {a:u4},{b:u4},[{c:u16}]=>0b00110011@a@b@c
add {a:u4},{b:u4},[{c:u16}]=>0b00110100@a@b@c
sub {a:u4},{b:u4},[{c:u16}]=>0b00110101@a@b@c
xor {a:u4},{b:u4},[{c:u16}]=>0b00110110@a@b@c
lsl {a:u4},{b:u4},[{c:u16}]=>0b00110111@a@b@c
lsr {a:u4},{b:u4},[{c:u16}]=>0b00111000@a@b@c
asr {a:u4},{b:u4},[{c:u16}]=>0b00111001@a@b@c
cmp {a:u4},[{b:u16}]=>0b00111010@0b1111@a@b

mov {a:u4},{b:u16}=>0b00110100@a@0b0000@b

jmp {a:u4}=>0b01001000@0b00001111@0b0000@a@0b00000000
jmp [{a:u16}]=>0b01011000@0b00001111@a

je {a:u4}=>0b01000001@0b00001111@0b0000@a@0b00000000
jne {a:u4}=>0b01001001@0b00001111@0b0000@a@0b00000000
jb {a:u4}=>0b01000010@0b00001111@0b0000@a@0b00000000
jae {a:u4}=>0b01001010@0b00001111@0b0000@a@0b00000000
jbe {a:u4}=>0b01000011@0b00001111@0b0000@a@0b00000000
ja {a:u4}=>0b01001011@0b00001111@0b0000@a@0b00000000
jl {a:u4}=>0b01000100@0b00001111@0b0000@a@0b00000000
jge {a:u4}=>0b01001100@0b00001111@0b0000@a@0b00000000
jle {a:u4}=>0b01000101@0b00001111@0b0000@a@0b00000000
jg {a:u4}=>0b01001101@0b00001111@0b0000@a@0b00000000

je [{a:u16}]=>0b01010001@0b00001111@a
jne [{a:u16}]=>0b01011001@0b00001111@a
jb [{a:u16}]=>0b01010010@0b00001111@a
jae [{a:u16}]=>0b01011010@0b00001111@a
jbe [{a:u16}]=>0b01010011@0b00001111@a
ja [{a:u16}]=>0b01011011@0b00001111@a
jl [{a:u16}]=>0b01010100@0b00001111@a
jge [{a:u16}]=>0b01011100@0b00001111@a
jle [{a:u16}]=>0b01010101@0b00001111@a
jg [{a:u16}]=>0b01011101@0b00001111@a

IF_JMP [{adr:u16}]=>0b01011000@0b0000@0b0000@adr
IF_EQ {ra:u4},{rd:u4},[{adr:u16}]=>0b01010001@rd@ra@adr
IF_NE {ra:u4},{rd:u4},[{adr:u16}]=>0b01011001@rd@ra@adr
IF_LT {ra:u4},{rd:u4},[{adr:u16}]=>0b01010010@rd@ra@adr
IF_LE {ra:u4},{rd:u4},[{adr:u16}]=>0b01010011@rd@ra@adr
IF_GT {ra:u4},{rd:u4},[{adr:u16}]=>0b01011011@rd@ra@adr
IF_GE {ra:u4},{rd:u4},[{adr:u16}]=>0b01011010@rd@ra@adr
IF_JMP_R {rt:u4}=>0b01001000@rt@0b0000@0b0000@0b0000@0b00000000
IF_EQ_R {ra:u4},{rb:u4},{rt:u4}=>0b01000001@rt@ra@0b0000@rb@0b00000000
IF_NE_R {ra:u4},{rb:u4},{rt:u4}=>0b01001001@rt@ra@0b0000@rb@0b00000000
IF_LT_R {ra:u4},{rb:u4},{rt:u4}=>0b01000010@rt@ra@0b0000@rb@0b00000000
IF_LE_R {ra:u4},{rb:u4},{rt:u4}=>0b01000011@rt@ra@0b0000@rb@0b00000000
IF_GT_R {ra:u4},{rb:u4},{rt:u4}=>0b01001011@rt@ra@0b0000@rb@0b00000000
IF_GE_R {ra:u4},{rb:u4},{rt:u4}=>0b01001010@rt@ra@0b0000@rb@0b00000000
cpumode CFG_CPU,[{b:u16}]=>0b10010000@0b0000@0b0000@b
; 定时器配置（需先 cpumode CFG_CPU, [CPU_TIME_EN]）：通道号 0~7 为区内偏移，值为 LSE 节拍数(0~65535)。
cpumode CFG_TMR0_PER,{ch:u3},[{v:u16}]=>0b10010000@0b0100@0b0@ch@v
cpumode CFG_TMR0_DUTY,{ch:u3},[{v:u16}]=>0b10010000@0b0101@0b0@ch@v
cpumode CFG_TMR1_PER,{ch:u3},[{v:u16}]=>0b10010000@0b0110@0b0@ch@v
cpumode CFG_TMR1_DUTY,{ch:u3},[{v:u16}]=>0b10010000@0b0111@0b0@ch@v
cpumode CFG_TMR2_PER,{ch:u3},[{v:u16}]=>0b10010000@0b1000@0b0@ch@v
cpumode CFG_TMR2_DUTY,{ch:u3},[{v:u16}]=>0b10010000@0b1001@0b0@ch@v
cpumode CFG_TMR3_PER,{ch:u3},[{v:u16}]=>0b10010000@0b1010@0b0@ch@v
cpumode CFG_TMR3_DUTY,{ch:u3},[{v:u16}]=>0b10010000@0b1011@0b0@ch@v
; 定时器中断配置：值为 TMR_ISR_EN | ISR_ID
cpumode CFG_TMR0_ISR,{ch:u3},[{v:u16}]=>0b10010000@0b1100@0b0@ch@v
cpumode CFG_TMR1_ISR,{ch:u3},[{v:u16}]=>0b10010000@0b1101@0b0@ch@v
cpumode CFG_TMR2_ISR,{ch:u3},[{v:u16}]=>0b10010000@0b1110@0b0@ch@v
cpumode CFG_TMR3_ISR,{ch:u3},[{v:u16}]=>0b10010000@0b1111@0b0@ch@v
; ISR 向量配置：中断号放 [19:16]，入口字地址放 [15:0]，一条指令完成。
cpumode CFG_ISR,{id:u4},[{vec:u16}]=>0b10010000@0b0010@id@vec
; 寄存器形式：bit28=0，Data 取寄存器值，Data[31:27]=中断号，Data[25:0]=入口地址。
cpumode CFG_ISR,{r:u4}=>0b10000000@0b0011@r@0b0000@0b0000@0b00000000
CONDIMM_SET=>0b10010000@0b0000@0b0000@0b0000000000000010
CONDIMM_RESET=>0b10010000@0b0000@0b0000@0b0000000000000000
JMPOFFSET_SET=>0b10010000@0b0000@0b0000@0b0000000000000100
JMPOFFSET_RESET=>0b10010000@0b0000@0b0000@0b0000000000000000

load_8 {dest:u4},{adr:u4}=>0b01100000@dest@0b0000@0b0000@adr@0b00000000
load_16 {dest:u4},{adr:u4}=>0b01100001@dest@0b0000@0b0000@adr@0b00000000
load_32 {dest:u4},{adr:u4}=>0b01100010@dest@0b0000@0b0000@adr@0b00000000
pload {dest:u4},{adr:u4}=>0b01100011@dest@0b0000@0b0000@adr@0b00000000

load_8 {dest:u4},[{adr:u16}]=>0b01110000@dest@0b0000@adr
load_16 {dest:u4},[{adr:u16}]=>0b01110001@dest@0b0000@adr
load_32 {dest:u4},[{adr:u16}]=>0b01110010@dest@0b0000@adr
pload {dest:u4},[{adr:u16}]=>0b01110011@dest@0b0000@adr

store_8 {dest:u4},{val:u4},{adr:u4}=>0b01100100@0b0000@val@0b0000@adr@0b00000000
store_16 {dest:u4},{val:u4},{adr:u4}=>0b01100101@0b0000@val@0b0000@adr@0b00000000
store_32 {dest:u4},{val:u4},{adr:u4}=>0b01100110@0b0000@val@0b0000@adr@0b00000000
pstore {dest:u4},{val:u4},{adr:u4}=>0b01100111@0b0000@val@0b0000@adr@0b00000000

store_8 [{adr:u16}],{val:u4}=>0b01110100@0b0000@val@adr
store_16 [{adr:u16}],{val:u4}=>0b01110101@0b0000@val@adr
store_32 [{adr:u16}],{val:u4}=>0b01110110@0b0000@val@adr
pstore [{adr:u16}],{val:u4}=>0b01110111@0b0000@val@adr

pop {dest:u4}=>0b01101000@dest@0b00000000000000000000
push {val:u4}=>0b01101001@0b0000@val@0b0000000000000000
call [{adr:u16}]=>0b01111010@0b0000@0b0000@adr
ret=>0b01101011@0b000000000000000000000000

neg {a:u4},{b:u4}=>0b00100101@a@b@0b0000@0b0000@0b00000000
not {a:u4},{b:u4}=>0b00100011@a@b@0b0000@0b0000@0b00000000
}
; ---- ISA 定义结束 ----

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

_start:
    mov sp, 0x400
    call [main]
_halt:
    IF_JMP [_halt]

; ---- 函数 fact ----
fact:
    push r13
    add r13, sp, [0]
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    IF_GT r1, r2, [_L3]
    mov r1, 0x1
    IF_JMP [_L1]
_L3:
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    sub r1, r1, r2
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [fact]
    add sp, sp, [1]
    add r2, r1, [0]
    pop r1
    call [_rt_mul]
    IF_JMP [_L1]
_L1:
    add sp, r13, [0]
    pop r13
    ret

; ---- 函数 add3 ----
add3:
    push r13
    add r13, sp, [0]
    add r2, r13, [2]
    load_32 r1, r2
    push r1
    add r2, r13, [1]
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    add r2, r13, [0]
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    IF_JMP [_L4]
_L4:
    add sp, r13, [0]
    pop r13
    ret

; ---- 函数 fill ----
fill:
    push r13
    add r13, sp, [0]
    sub sp, sp, [1]
    mov r1, 0x0
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
_L6:
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    add r2, r13, [0]
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    IF_GE r1, r2, [_L8]
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    mov r1, 0x2
    add r2, r1, [0]
    pop r1
    call [_rt_mul]
    push r1
    add r2, r13, [1]
    load_32 r1, r2
    add r2, r1, [0]
    push r2
    sub r2, r13, [1]
    load_32 r1, r2
    pop r2
    add r2, r2, r1
    pop r1
    store_32 zr, r1, r2
_L7:
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
    IF_JMP [_L6]
_L8:
_L5:
    add sp, r13, [0]
    pop r13
    ret

; ---- 函数 sum_to ----
sum_to:
    push r13
    add r13, sp, [0]
    sub sp, sp, [2]
    mov r1, 0x0
    sub r2, r13, [1]
    store_32 zr, r1, r2
    mov r1, 0x1
    push r1
    sub r2, r13, [2]
    pop r1
    store_32 zr, r1, r2
_L10:
    sub r2, r13, [2]
    load_32 r1, r2
    push r1
    add r2, r13, [0]
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    IF_GT r1, r2, [_L12]
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    sub r2, r13, [2]
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
_L11:
    sub r2, r13, [2]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [2]
    pop r1
    store_32 zr, r1, r2
    IF_JMP [_L10]
_L12:
    sub r2, r13, [1]
    load_32 r1, r2
    IF_JMP [_L9]
_L9:
    add sp, r13, [0]
    pop r13
    ret

; ---- 函数 print3 ----
print3:
    push r13
    add r13, sp, [0]
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    add r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0x64
    add r2, r1, [0]
    pop r1
    call [_rt_div]
    push r1
    mov r1, 0x30
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    pop r2
    hdmi_str r2, r1
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    add r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0xA
    add r2, r1, [0]
    pop r1
    call [_rt_div]
    push r1
    mov r1, 0xA
    add r2, r1, [0]
    pop r1
    call [_rt_div]
    add r1, r2, [0]
    push r1
    mov r1, 0x30
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    pop r2
    hdmi_str r2, r1
    add r2, r13, [0]
    load_32 r1, r2
    push r1
    mov r1, 0x2
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    add r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0xA
    add r2, r1, [0]
    pop r1
    call [_rt_div]
    add r1, r2, [0]
    push r1
    mov r1, 0x30
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    pop r2
    hdmi_str r2, r1
_L13:
    add sp, r13, [0]
    pop r13
    ret

; ---- 函数 main ----
main:
    push r13
    add r13, sp, [0]
    sub sp, sp, [2]
    mov r1, 0x0
    sub r2, r13, [1]
    store_32 zr, r1, r2
    mov r2, 0x301
    add r1, r2, [0]
    sub sp, sp, [1]
    store_32 zr, r1, sp
    mov r1, 0x8
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [fill]
    add sp, sp, [2]
    mov r1, 0x0
    push r1
    sub r2, r13, [2]
    pop r1
    store_32 zr, r1, r2
_L15:
    sub r2, r13, [2]
    load_32 r1, r2
    push r1
    mov r1, 0x8
    add r2, r1, [0]
    pop r1
    IF_GE r1, r2, [_L17]
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r2, 0x301
    push r2
    sub r2, r13, [2]
    load_32 r1, r2
    pop r2
    add r2, r2, r1
    load_32 r1, r2
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
_L16:
    sub r2, r13, [2]
    push r2
    load_32 r1, r2
    add r1, r1, [1]
    pop r2
    store_32 zr, r1, r2
    sub r1, r1, [1]
    IF_JMP [_L15]
_L17:
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0x1
    sub sp, sp, [1]
    store_32 zr, r1, sp
    mov r1, 0x2
    sub sp, sp, [1]
    store_32 zr, r1, sp
    mov r1, 0x3
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [add3]
    add sp, sp, [3]
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    mov r1, 0x4
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [fact]
    add sp, sp, [1]
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
    sub r2, r13, [1]
    load_32 r1, r2
    push r1
    mov r1, 0x64
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [sum_to]
    add sp, sp, [1]
    push r1
    mov r1, 0x64
    add r2, r1, [0]
    pop r1
    call [_rt_div]
    add r1, r2, [0]
    add r2, r1, [0]
    pop r1
    add r1, r1, r2
    push r1
    sub r2, r13, [1]
    pop r1
    store_32 zr, r1, r2
    sub r2, r13, [1]
    load_32 r1, r2
    sub sp, sp, [1]
    store_32 zr, r1, sp
    mov r1, 0x0
    sub sp, sp, [1]
    store_32 zr, r1, sp
    call [print3]
    add sp, sp, [2]
    sub r2, r13, [1]
    load_32 r1, r2
    IF_JMP [_L14]
_L14:
    add sp, r13, [0]
    pop r13
    ret

; ---- 运行时: 乘法 r1 = r1 * r2（破坏 r3/r4/r5）----
_rt_mul:
    mov r3, 0
_rt_mul_loop:
    mov r4, 0
    IF_EQ r2, r4, [_rt_mul_end]
    and r5, r2, [1]
    IF_EQ r5, r4, [_rt_mul_skip]
    add r3, r3, r1
_rt_mul_skip:
    lsl r1, r1, [1]
    lsr r2, r2, [1]
    IF_JMP [_rt_mul_loop]
_rt_mul_end:
    add r1, r3, [0]
    ret

; ---- 运行时: 除法 r1 = r1 / r2, r2 = 余数（破坏 r3-r6）----
_rt_div:
    mov r3, 0
    mov r4, 0
    mov r5, 32
_rt_div_loop:
    lsr r6, r1, [31]
    lsl r3, r3, [1]
    or r3, r3, r6
    lsl r1, r1, [1]
    lsl r4, r4, [1]
    IF_LT r3, r2, [_rt_div_skip]
    sub r3, r3, r2
    add r4, r4, [1]
_rt_div_skip:
    sub r5, r5, [1]
    mov r6, 0
    IF_NE r5, r6, [_rt_div_loop]
    add r1, r4, [0]
    add r2, r3, [0]
    ret

; ---- 初始化数据段（随镜像装入 DPB）----
#addr 0xC00
    #d32 0x00000309
#addr 0xC24
    #d32 0x00000054
    #d32 0x0000003A
    #d32 0x00000000

