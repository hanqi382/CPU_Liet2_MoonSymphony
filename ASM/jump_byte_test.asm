; JUMP_BYTE 字节地址模式最小测试
; 预期：屏幕左上角出现 "AJ"，且画面稳定不花屏、不冻结
;   出现 "AJ" 且稳定  → CPU_JUMP_BYTE 正常
;   无输出 / 花屏 / 冻结 → CPU_JUMP_BYTE 有问题（PC 换算错误）
#include "text.isa"

#ruledef
{
    cpu_nop => 0xE0000000
}

    ; 开直比 + 字节地址模式（C 编译器用的就是这一组）
    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]

    ; 写两个字符：'A' 和 'J'
    mov r6, 0x0
    mov r8, 0x41
    hdmi_str r6, r8
    add r6, r6, [0x1]
    mov r8, 0x4A
    hdmi_str r6, r8

    ; 标签是字节地址，JUMP_BYTE=1 时 PC 会 >>2 换算成字地址
L1:
    IF_JMP [L1]
