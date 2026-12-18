; =====================================================================
;  sd_ddr_probe_cond.asm
;  SD + DDR 联合测试，全程使用【新 COND 直接比较模式】
;  对应机器码: sd_ddr_probe_cond.bin (305 words / 1220 字节)
;
;  寄存器约定:
;    r0  = 常量 0 (硬件强制)
;    r1  = CNT (0..999)
;    r2  = 100, r3 = 10        (bin2dec 常量)
;    r4  = 256                 (清屏用)
;    r5  = 2                   (SD 状态位 mask: bit1=done)
;    r6  = 临时字符 / SD 命令字
;    r7  = bin2dec 的工作值
;    r8/r9/r10 = 百/十/个位 ASCII
;    r11 = 内层计数, r12 = 外层计数
;    r13 = 1000 (CNT 回零阈值)
;    r14 = 屏幕字符位置
;    r15 = 内层上限 60000
;
;  跳转编码 (direct): ((0x50|cond)<<24) | (rB<<20) | (rA<<16) | target
;    cond: 1=je 9=jne 2=jb 3=jbe 10=jae 11=ja 8=jmp
;    rA -> 比较左值, rB -> 比较右值, target -> 16 位字地址
; =====================================================================

; ---------------- 初始化 ----------------
        mov  r2, 100
        mov  r3, 10
        mov  r4, 256
        mov  r5, 2
        mov  r13, 1000
        cpumode CFG_CPU, [CPU_COND_DIRECT]   ; 打开 COND 直接比较模式

; ---------------- 清屏: 位置 255..0 写空格 ----------------
        mov  r14, 0
        mov  r6, 0x20               ; ' '
CLR:    hdmi_str r14, r6
        addi r14, r14, 1
        jb   r14, r4, CLR           ; 单调条件: r14 < 256 继续

; ---------------- 打印模板 ----------------
; 展开为 61 组: mov r6,'字符' ; hdmi_str r14,r6 ; addi r14,r14,1
; 模板 "SD+DDR PROBE V3\nST:-\nDDR:000\nCNT:000\nSD :000\n"
; 关键位置: P_ST=19  P_DDR=25  P_CNT=33  P_SD=41
        mov  r14, 0
        ; ... 模板字符逐个写入 (见 .bin 反汇编清单 word 15..182) ...

        mov  r1, 0                  ; CNT = 0

; ---------------- 主循环 ----------------
LOOP:
; 显示 CNT
        addi r7, r1, 0
        bin2dec                     ; 宏: r1 -> r8/r9/r10 (三位十进制)
        show3 33                    ; 宏: 把 r8/r9/r10 写到位置 33,34,35
        mark  '-'                   ; 宏: 把 '-' 写到 ST 位置

; 1. 启动 SD 读扇区 10 (不等待, 硬件后台搬)
        mov  r6, 10
        store_32 [0xF004], r6       ; SD_LBA = 10
        mov  r6, 1
        store_8  [0xF000], r6       ; SD_CMD = 1 (读)
        mark 'R'

; 2. SD 读进行中, CPU 同时访问 DDR
        store_32 [0x4000], r1       ; DDR 写: 0x4000 <- CNT
        mark 'S'
        load_32  r7, [0x4000]       ; DDR 读: r7 <- 0x4000
        mark 'L'
        addi r7, r7, 0
        bin2dec
        show3 25                    ; DDR: 显示读回值

; 3. 等 SD 读完成
        sd_poll ROK, TMO             ; 宏: 轮询 0xF000.bit1(done)
ROK:    mark 'r'
        mov  r6, 0
        store_8  [0xF008], r6       ; SD_BUF_IDX = 0
        load_8   r8, [0xF00C]       ; 读缓冲区字节, 地址自增
        load_8   r9, [0xF00C]
        load_8   r10,[0xF00C]
        show3 41                    ; SD: 显示三个字节
        jmp  SDD
TMO:    mark 'T'
        mov  r8, 'T'
        mov  r9, 'M'
        mov  r10,'O'
        show3 41                    ; 超时显示 "TMO"

; 4. SD 写回扇区 10
SDD:    mov  r6, 10
        store_32 [0xF004], r6
        mov  r6, 0
        store_8  [0xF008], r6
        addi r7, r1, 0
        bin2dec                     ; CNT -> 三位 ASCII
        store_8  [0xF00C], r8       ; 写回三个字节
        store_8  [0xF00C], r9
        store_8  [0xF00C], r10
        mov  r6, 2
        store_8  [0xF000], r6       ; SD_CMD = 2 (写)
        mark 'W'
        sd_poll WOK, WTMO
WOK:    mark 'w'
        jmp  CONT
WTMO:   mark 'T'
        mov  r8, 'W'
        mov  r9, 'E'
        mov  r10,'!'
        show3 41                    ; 写超时显示 "WE!"

; 5. CNT++ / 回零 / 延时
CONT:   addi r1, r1, 1
        jb   r1, r13, SKIP          ; r1 < 1000 不回零
        mov  r1, 0
SKIP:
        mov  r12, 0
        mov  r15, 60000
        mov  r10, 200
D1:     mov  r11, 0
D2:     addi r11, r11, 1
        jb   r11, r15, D2           ; 内层: r11 < 60000
        addi r12, r12, 1
        jb   r12, r10, D1           ; 外层: r12 < 200
        jmp  LOOP

; =====================================================================
;  宏 (在生成时内联展开)
; =====================================================================
; bin2dec: r7 -> r8/r9/r10 (百/十/个位 ASCII)
;   mov  r8, 0x30
; H: jb   r7, r2, Hd               ; r7 < 100 ?
;   subi r7, r7, 100
;   addi r8, r8, 1
;   jmp  H
; Hd: mov r9, 0x30
; T: jb   r7, r3, Td               ; r7 < 10 ?
;   subi r7, r7, 10
;   addi r9, r9, 1
;   jmp  T
; Td: addi r10, r7, 0x30

; show3 base: 把 r8/r9/r10 写到 base, base+1, base+2
;   mov  r14, base
;   hdmi_str r14, r8
;   addi r14, r14, 1
;   hdmi_str r14, r9
;   addi r14, r14, 1
;   hdmi_str r14, r10

; mark c: 把字符 c 写到 ST 位置(19)
;   mov  r6, c
;   mov  r14, 19
;   hdmi_str r14, r6

; sd_poll ok, tmo: 轮询 SD 完成位, 超时约 0.7s
;   mov  r15, 60000
;   mov  r10, 200
;   mov  r12, 0
; P:  mov  r11, 0
; Pi: load_8 r6, [0xF000]
;   andi r6, r6, 2
;   je   r6, r5, ok                ; done=1 -> 成功
;   addi r11, r11, 1
;   jb   r11, r15, Pi
;   addi r12, r12, 1
;   jb   r12, r10, P
;   jmp  tmo                       ; 超时
