; 区分：call 之后失效的是 load_32 还是 hdmi_str
; pos0 'A' 主程序直接 hdmi_str（对照，已知能过）
; pos1 'B' call 内第一条就是 hdmi_str（不经 load）
; pos2 'C' call 内先 load_32 再 hdmi_str（main.bin / putram_test 的形态）
; pos3 'D' call 内先 mov 再 hdmi_str（间隔一条，看是否需要缓冲拍）
; 预期 "ABCD"
;   "AB D"  → call 内 load_32 拿不到数据（写回被吃）
;   "A  D"  → call 内第一条 hdmi_str 就丢，需要间隔
;   "ABCD"  → 全部正常
;   "A"     → call 之后就整体异常
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    ; ---- pos0：主程序直接打 ----
    mov r6, 0x0
    mov r3, 0x41          ; 'A'
    hdmi_str r6, r3

    ; ---- pos1：call 内第一条就是 hdmi_str ----
    mov r6, 0x1
    mov r3, 0x42          ; 'B'
    call [put_direct]

    ; ---- pos2：call 内 load_32 -> hdmi_str ----
    mov r2, 0x302
    mov r9, 0x43          ; 'C'
    store_32 zr, r9, r2
    mov r6, 0x2
    call [put_load]

    ; ---- pos3：call 内 mov -> hdmi_str（中间隔一条）----
    mov r6, 0x3
    call [put_gap]

_h:
    IF_JMP [_h]

put_direct:
    hdmi_str r6, r3
    ret

put_load:
    load_32 r3, r2
    hdmi_str r6, r3
    ret

put_gap:
    mov r3, 0x44          ; 'D'
    hdmi_str r6, r3
    ret
