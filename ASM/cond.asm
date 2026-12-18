#include "text.isa"

; =====================================================================
;  ddr_sd_add1_cond.asm
;  新 COND 模式下 DDR / SD "读+1写回" 循环测试
;
;  寄存器约定:
;    r0  = 0 (zr)
;    r1  = CNT (0..999)
;    r2  = 100
;    r3  = 10
;    r4  = 256 (清屏上限)
;    r5  = 2 (SD done mask)
;    r6  = 临时 / 字符 / SD命令
;    r7  = bin2dec 输入 / DDR读回值
;    r8/r9/r10 = 百/十/个位 ASCII
;    r11 = 延时/轮询 内层计数
;    r12 = 延时/轮询 外层计数
;    r13 = 1000 (CNT上限)
;    sp  = 屏幕光标
;
;  所有条件跳转使用新 COND 直接比较: IF_EQ / IF_LT / IF_NE
; =====================================================================

; ---------------- 初始化 ----------------
    mov  r2, 100
    mov  r3, 10
    mov  r4, 256
    mov  r5, 2
    mov  r13, 1000
    CONDIMM_SET

; ---------------- 清屏 ----------------
    mov  sp, 0
    mov  r6, 0x20                  ; ' '
CLR:
    hdmi_str sp, r6
    add  sp, sp, [1]
    IF_LT sp, r4, [CLR/4]

; ---------------- 打印模板 ----------------
    mov  sp, 0

    ; "DDR+1:"
    mov  r6, 0x44   ; 'D'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x44   ; 'D'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x52   ; 'R'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2B   ; '+'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x31   ; '1'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x3A   ; ':'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x0A   ; \n
    hdmi_str sp, r6

    ; "SD+1 :"
    mov  r6, 0x53   ; 'S'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x44   ; 'D'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2B   ; '+'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x31   ; '1'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x20   ; ' '
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x3A   ; ':'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2E   ; '.'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2E
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2E
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x0A   ; \n
    hdmi_str sp, r6

    ; "CNT  :"
    mov  r6, 0x43   ; 'C'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x4E   ; 'N'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x54   ; 'T'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x20   ; ' '
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x20   ; ' '
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x3A   ; ':'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x30
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x0A   ; \n
    hdmi_str sp, r6

    ; "ST:-"
    mov  r6, 0x53   ; 'S'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x54   ; 'T'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x3A   ; ':'
    hdmi_str sp, r6
    add  sp, sp, [1]
    mov  r6, 0x2D   ; '-'
    hdmi_str sp, r6

    mov  r1, 0                   ; CNT = 0

; =====================================================================
;  主循环
; =====================================================================
LOOP:

; ---------------- (A) DDR: 读 +1 写回 ----------------
    load_32  r7, [0x4000]       ; r7 <- DDR[0x4000]
    add  r7, r7, [1]            ; r7++
    store_32 [0x4000], r7       ; DDR[0x4000] <- r7

    ; r7 -> r8/r9/r10 (bin2dec)
    mov  r8, 0x30
D_HUND:
    IF_LT r7, r2, [D_TEN/4]
    sub  r7, r7, [100]
    add  r8, r8, [1]
    jmp  [D_HUND/4]
D_TEN:
    mov  r9, 0x30
D_TENP:
    IF_LT r7, r3, [D_ONE/4]
    sub  r7, r7, [10]
    add  r9, r9, [1]
    jmp  [D_TENP/4]
D_ONE:
    add  r10, r7, [0x30]

    ; 显示到位置 6,7,8 ("DDR+1:" 后面)
    mov  sp, 6
    hdmi_str sp, r8
    add  sp, sp, [1]
    hdmi_str sp, r9
    add  sp, sp, [1]
    hdmi_str sp, r10

; ---------------- (B) SD: 读扇区10 ----------------
    mov  r6, 0x52               ; 'R' 状态
    mov  sp, 36
    hdmi_str sp, r6

    mov  r6, 10
    store_32 [0xF004], r6
    mov  r6, 1
    store_8  [0xF000], r6

    ; 轮询等待 (嵌套超时)
    mov  r12, 0x00C8             ; 200
SD_R_POL1:
    mov  r11, 0xFFFF             ; 65535
SD_R_POL2:
    load_8  r6, [0xF000]
    and  r6, r6, [2]
    IF_EQ r6, r5, [SD_R_OK/4]    ; done=1 -> OK
    sub  r11, r11, [1]
    IF_NE r11, zr, [SD_R_POL2/4]
    sub  r12, r12, [1]
    IF_NE r12, zr, [SD_R_POL1/4]
    jmp  [SD_TMOUT/4]

SD_R_OK:
    mov  r6, 0
    store_8  [0xF008], r6        ; BUF_IDX = 0
    load_8   r8, [0xF00C]
    load_8   r9, [0xF00C]
    load_8   r10,[0xF00C]
    add  r8, r8, [1]
    add  r9, r9, [1]
    add  r10,r10, [1]

    ; 显示到位置 19,20,21 ("SD+1 :" 后面)
    mov  sp, 19
    hdmi_str sp, r8
    add  sp, sp, [1]
    hdmi_str sp, r9
    add  sp, sp, [1]
    hdmi_str sp, r10

; ---------------- (C) SD: 写回扇区10 ----------------
    mov  r6, 0x57               ; 'W' 状态
    mov  sp, 36
    hdmi_str sp, r6

    mov  r6, 10
    store_32 [0xF004], r6
    mov  r6, 0
    store_8  [0xF008], r6
    store_8  [0xF00C], r8
    store_8  [0xF00C], r9
    store_8  [0xF00C], r10
    mov  r6, 2
    store_8  [0xF000], r6

    mov  r12, 0x00C8
SD_W_POL1:
    mov  r11, 0xFFFF
SD_W_POL2:
    load_8  r6, [0xF000]
    and  r6, r6, [2]
    IF_EQ r6, r5, [SD_W_OK/4]
    sub  r11, r11, [1]
    IF_NE r11, zr, [SD_W_POL2/4]
    sub  r12, r12, [1]
    IF_NE r12, zr, [SD_W_POL1/4]
    jmp  [SD_TMOUT/4]

SD_W_OK:
    mov  r6, 0x53               ; 'S' 成功
    mov  sp, 36
    hdmi_str sp, r6
    jmp  [SHOW_CNT/4]

SD_TMOUT:
    mov  r6, 0x54               ; 'T' 超时
    mov  sp, 36
    hdmi_str sp, r6

; ---------------- (D) CNT 显示 & +1 ----------------
SHOW_CNT:
    add  r7, r1, [0]             ; r7 = CNT
    mov  r8, 0x30
C_HUND:
    IF_LT r7, r2, [C_TEN/4]
    sub  r7, r7, [100]
    add  r8, r8, [1]
    jmp  [C_HUND/4]
C_TEN:
    mov  r9, 0x30
C_TENP:
    IF_LT r7, r3, [C_ONE/4]
    sub  r7, r7, [10]
    add  r9, r9, [1]
    jmp  [C_TENP/4]
C_ONE:
    add  r10, r7, [0x30]

    mov  sp, 40
    hdmi_str sp, r8
    add  sp, sp, [1]
    hdmi_str sp, r9
    add  sp, sp, [1]
    hdmi_str sp, r10

    add  r1, r1, [1]
    IF_LT r1, r13, [DELAY/4]
    mov  r1, 0

; ---------------- (E) 延时 ~0.7s ----------------
DELAY:
    mov  r12, 200
DLY_O:
    mov  r11, 65535
DLY_I:
    sub  r11, r11, [1]
    IF_NE r11, zr, [DLY_I/4]
    sub  r12, r12, [1]
    IF_NE r12, zr, [DLY_O/4]
    jmp  [LOOP/4]