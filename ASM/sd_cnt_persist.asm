#include "text.isa"

; ============================================================
; SD 读写反复测试: 卡上存一个 3 位十进制数, 每轮 "读->显示->+1->写回"
;
; 上电先把 "123" 写入扇区 8, 然后进入循环:
;   读扇区8 -> 显示 VAL:xxx -> 加1 -> 显示 NXT:xxx -> 写回扇区8 -> 延时~1s
;
; 屏幕:  第4行 SD CNT RW
;        第5行 VAL:123    (刚从卡里读出来的值)
;        第6行 NXT:124    (加1后写回卡里的值)

; ---- 清屏 ----
    mov r3, 0
    mov r6, 0x20
clr:
    hdmi_str r3, r6
    add r3, r3, [1]
    cmp r3, [256]
    jne [(clr/4)]

; ---- 标题 "SD CNT RW" + '\n' ----
    mov r3, 0
    mov r6, 0x53            ; 'S'
; ---- 标题 "SD CNT RW" + '\n' ----
    add r3, r3, [1]
    mov r6, 0x44            ; 'D'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x20            ; ' '
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x43            ; 'C'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x4E            ; 'N'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x54            ; 'T'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x20            ; ' '
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x52            ; 'R'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x57            ; 'W'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6

; ---- "VAL:" + '\n' ----
    mov r3, 10
    mov r6, 0x56            ; 'V'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x41            ; 'A'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x4C            ; 'L'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x3A            ; ':'
    hdmi_str r3, r6
    mov r3, 17
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6
    mov r3, 17
; ---- "NXT:" + '\n' ----
    mov r3, 18

; ---- "NXT:" + '\n' ----
    mov r3, 18
    mov r6, 0x4E            ; 'N'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x58            ; 'X'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x54            ; 'T'
    hdmi_str r3, r6
    mov r3, 25
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x3A            ; ':'
    hdmi_str r3, r6
    mov r3, 25
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6

; ============================================================
; 初始化: 往扇区 8 写入 "123"
; ============================================================
    mov r1, 8
    store_32 [0xF004], r1   ; LBA = 8
    mov r2, 0
    store_8 [0xF008], r2    ; BUF_IDX = 0
    mov r1, 0x31            ; '1'
    store_8 [0xF00C], r1
    mov r1, 0x32            ; '2'
    store_8 [0xF00C], r1
    mov r1, 0x33            ; '3'
    store_8 [0xF00C], r1
    mov r2, 2
    store_8 [0xF000], r2    ; 触发写

    mov r12, 0x00C8
p1o:
    mov r11, 0xFFFF
p1:
    load_8 r5, [0xF000]
    and r5, r5, [2]
    cmp r5, [2]
    je [(p1ok/4)]
    sub r11, r11, [1]
    cmp r11, [0]
    jne [(p1/4)]
    sub r12, r12, [1]
    cmp r12, [0]
    jne [(p1o/4)]
    jmp [(halt/4)]
p1ok:

; ============================================================
; 主循环
; ============================================================
loop:
; ---- 读扇区 8 ----
    mov r2, 1
    store_8 [0xF000], r2
    mov r12, 0x00C8
p2o:
    mov r11, 0xFFFF
p2:
    load_8 r5, [0xF000]
    and r5, r5, [2]
    cmp r5, [2]
    je [(p2ok/4)]
    sub r11, r11, [1]
    cmp r11, [0]
    jne [(p2/4)]
    sub r12, r12, [1]
    cmp r12, [0]
    jne [(p2o/4)]
    jmp [(halt/4)]
p2ok:

; ---- 取 3 字节 (百/十/个) ----
; ---- 显示 VAL: ---
    mov r4, 14
    load_8 r8, [0xF00C]     ; 百位
    load_8 r9, [0xF00C]     ; 十位
    load_8 r10, [0xF00C]    ; 个位

; ---- 显示 VAL: ---
    mov r4, 14
    hdmi_str r4, r8
    add r4, r4, [1]
    hdmi_str r4, r9
    add r4, r4, [1]
    hdmi_str r4, r10

; ---- +1 (ASCII 十进制, 带进位) ----
    add r10, r10, [1]
    cmp r10, [0x3A]          ; 个位到 ':' 说明越过 '9'
    jne [(shownxt/4)]
    mov r10, 0x30
    add r9, r9, [1]
    cmp r9, [0x3A]
    jne [(shownxt/4)]
; ---- 显示 NXT: ---
    add r8, r8, [1]
    mov r4, 22
    jne [(shownxt/4)]
    mov r8, 0x30            ; 999 -> 000

; ---- 显示 NXT: ---
shownxt:
    mov r4, 22
    hdmi_str r4, r8
    add r4, r4, [1]
    hdmi_str r4, r9
    add r4, r4, [1]
    hdmi_str r4, r10

; ---- 写回扇区 8 ----
    mov r2, 0
    store_8 [0xF008], r2
    store_8 [0xF00C], r8
    store_8 [0xF00C], r9
    store_8 [0xF00C], r10
    mov r2, 2
    store_8 [0xF000], r2
    mov r12, 0x00C8
p3o:
    mov r11, 0xFFFF
p3:
    load_8 r5, [0xF000]
    and r5, r5, [2]
    cmp r5, [2]
    je [(p3ok/4)]
    sub r11, r11, [1]
    cmp r11, [0]
    jne [(p3/4)]
    sub r12, r12, [1]
    cmp r12, [0]
    jne [(p3o/4)]
    jmp [(halt/4)]
p3ok:

; ---- 延时 ~1s ----
    mov r12, 0x0100
dlyo:
    mov r11, 0xFFFF
dlyi:
    sub r11, r11, [1]
    cmp r11, [0]
    jne [(dlyi/4)]
    sub r12, r12, [1]
    cmp r12, [0]
    jne [(dlyo/4)]

    jmp [(loop/4)]

halt:
    nop
    jmp [(halt/4)]
