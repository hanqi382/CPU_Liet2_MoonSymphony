#include "text.isa"

; ============================================================
; SD 读写测试 (基于 sd_probe.asm 的 CNT 程序扩展)
;
; 流程:  写扇区8(填 'A') -> 等完成 -> 读扇区8 -> 显示前 8 字节
;
; 屏幕第4行:  SD RW TEST  S:<阶段>
;             '.'=开始  'W'=正在写  'R'=正在读  'V'=读写成功
;             'E'=写返回错误  'T'=写超时  'X'=读超时
; 屏幕第5行:  RD:AAAAAAAA   (读回的数据, 期望 8 个 'A')
;
; 跳转目标 = 字节地址 / 4 (PC 是字计数, jump_addr = Immediate)
; ============================================================

; ---- 清屏: 256 个空格 ----
    mov r3, 0
    mov r6, 0x20
clr:
    hdmi_str r3, r6
    add r3, r3, [1]
    cmp r3, [256]
    jne [(clr/4)]

; ---- 第4行: "SD RW TEST  S:." ----
    mov r3, 0
    mov r6, 0x53            ; 'S'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x44            ; 'D'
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
    mov r6, 0x20            ; ' '
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x54            ; 'T'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x45            ; 'E'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x53            ; 'S'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x54            ; 'T'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x20            ; ' '
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x53            ; 'S'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x3A            ; ':'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x2E            ; '.' 阶段 0
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0A            ; '\n'
    hdmi_str r3, r6

; ---- 第5行: "RD:" + 换行 ----
    mov r3, 15
    mov r6, 0x52            ; 'R'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x44            ; 'D'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x3A            ; ':'
    hdmi_str r3, r6
    add r3, r3, [1]
    mov r6, 0x0A            ; '\n'  (第5行只有 "RD:")
    hdmi_str r3, r6

; ============================================================
; 阶段 1: 写扇区 8  (缓冲填 512 个 'A')
; ============================================================
    mov r1, 8
    store_32 [0xF004], r1   ; LBA = 8

    mov r2, 0
    store_8 [0xF008], r2    ; BUF_IDX = 0
    mov r1, 0x41            ; 'A'
    mov r13, 2
filo:
    mov r9, 256
fili:
    store_8 [0xF00C], r1    ; 写缓冲, idx 自增
    sub r9, r9, [1]
    cmp r9, [0]
    jne [(fili/4)]
    sub r13, r13, [1]
    cmp r13, [0]
    jne [(filo/4)]

; ---- 阶段字符 'W' ----
    mov r6, 0x57            ; 'W'
    mov r3, 13
    hdmi_str r3, r6

    mov r2, 2
    store_8 [0xF000], r2    ; 触发写扇区

; ---- 等待写完成 (嵌套超时 ~2s) ----
    mov r13, 0x00C8
pollw_o:
    mov r9, 0xFFFF
pollw:
    load_8 r5, [0xF000]
    and r5, r5, [2]          ; bit1 = done
    cmp r5, [2]
    je [(wok/4)]
    sub r9, r9, [1]
    cmp r9, [0]
    jne [(pollw/4)]
    sub r13, r13, [1]
    cmp r13, [0]
    jne [(pollw_o/4)]
    jmp [(wtmo/4)]

wok:
    load_8 r5, [0xF000]
    and r5, r5, [4]          ; bit2 = error
    cmp r5, [4]
    je [(werr/4)]

; ============================================================
; 阶段 2: 读回扇区 8
; ============================================================
; ---- 阶段字符 'R' ----
    mov r6, 0x52            ; 'R'
    mov r3, 13
    hdmi_str r3, r6

; ---- 先把缓冲前 16 字节填 '.' (读成功后应变成 'A') ----
    mov r2, 0
    store_8 [0xF008], r2
    mov r1, 0x2E            ; '.'
    mov r9, 16
filld:
    store_8 [0xF00C], r1
    sub r9, r9, [1]
    cmp r9, [0]
    jne [(filld/4)]

    mov r2, 1
    store_8 [0xF000], r2    ; 触发读扇区

; ---- 等待读完成 ----
    mov r13, 0x00C8
pollr_o:
    mov r9, 0xFFFF
pollr:
    load_8 r5, [0xF000]
    and r5, r5, [2]
    cmp r5, [2]
    je [(rok/4)]
    sub r9, r9, [1]
    cmp r9, [0]
    jne [(pollr/4)]
    sub r13, r13, [1]
    cmp r13, [0]
    jne [(pollr_o/4)]
    jmp [(rtmo/4)]

rok:
; ---- 阶段字符 'V' (成功) ----
    mov r6, 0x56            ; 'V'
    mov r3, 13
    hdmi_str r3, r6

; ---- 显示读回的前 8 字节 ----
    mov r2, 0
    store_8 [0xF008], r2    ; BUF_IDX = 0
    mov r3, 18
    mov r11, 8
disp:
    load_8 r7, [0xF00C]     ; 读缓冲, idx 自增
    hdmi_str r3, r7
    add r3, r3, [1]
    sub r11, r11, [1]
    cmp r11, [0]
    jne [(disp/4)]

    jmp [(halt/4)]

; ============================================================
; 错误 / 超时分支
; ============================================================
werr:
    mov r6, 0x45            ; 'E' 写错误
    mov r3, 13
    hdmi_str r3, r6
    jmp [(halt/4)]

wtmo:
    mov r6, 0x54            ; 'T' 写超时
    mov r3, 13
    hdmi_str r3, r6
    jmp [(halt/4)]

rtmo:
    mov r6, 0x58            ; 'X' 读超时
    mov r3, 13
    hdmi_str r3, r6

halt:
    nop
    jmp [(halt/4)]
