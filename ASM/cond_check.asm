; cond_check.asm —— 判定 COND 直接比较模式是否真的生效
; 预期: A B O  -> 新模式工作
;       A B N  -> 新模式没生效(还在标志位模式)
;       A B    -> cpumode 之后卡死
;       A      -> cpumode 指令本身卡死
#include "text.isa"

        mov  sp, 0
        mov  r6, 65          ; 'A'
        hdmi_str sp, r6
        add  sp, sp, [1]

        CONDIMM_SET          ; cpumode CFG_CPU, [CPU_COND_DIRECT]

        mov  r6, 66          ; 'B'
        hdmi_str sp, r6
        add  sp, sp, [1]

        mov  r1, 2
        mov  r2, 2
        IF_EQ r1, r2, [14]   ; 新模式: 2==2 -> 跳; 标志位模式: r1[0]=0 -> 不跳

        mov  r6, 78          ; 'N'
        hdmi_str sp, r6
        jmp  [16]
ok:
        mov  r6, 79          ; 'O'
        hdmi_str sp, r6
end:
        add  sp, sp, [1]
here:   jmp  [17]
