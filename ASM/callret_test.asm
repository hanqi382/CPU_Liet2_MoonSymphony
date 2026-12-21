; 二分定位：只测 call / ret（不含 push/pop、不含 load/store）
; 预期：屏幕左上角出现 "AB" 后停住
;   出现 AB   → call/ret 正常，问题在 push/pop 或 load_32/store_32
;   无输出    → call 或 ret 本身有问题
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    mov r6, 0x0
    mov r8, 0x41          ; 'A'
    call [sub]
    mov r8, 0x42          ; 'B'（ret 之后执行）
    hdmi_str r6, r8

_h:
    IF_JMP [_h]

sub:
    hdmi_str r6, r8       ; 先把 'A' 打出来
    add r6, r6, [0x1]
    ret
