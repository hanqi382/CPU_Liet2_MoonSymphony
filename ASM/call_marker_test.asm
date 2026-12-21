; 修正版：所有标记都落在 pos 0/1/2（之前 pos 23/24 超出屏幕宽度，导致误判）
; pos0 'Q' 启动标记
; pos1 'Z' 函数内打印（证明 call 跳进去了）
; pos2 'Y' call 之后打印（证明 ret 回来了）
; 预期 "QZY"
;   "QZY" → call + ret 全部正常（之前所有"失败"都是屏幕宽度误判）
;   "QY"  → call 没有跳转
;   "QZ"  → call 跳了但 ret 没回来
;   空白   → 程序没跑
#include "text.isa"

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0
    mov r8, 0x51          ; 'Q'
    hdmi_str r6, r8

    call [fn]

    mov r6, 0x2
    mov r8, 0x59          ; 'Y'
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

fn:
    mov r6, 0x1
    mov r8, 0x5A          ; 'Z'
    hdmi_str r6, r8
    ret
