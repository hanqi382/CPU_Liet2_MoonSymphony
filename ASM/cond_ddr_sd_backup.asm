; COND DDR+SD V15 — 新 COND 直比模式 DDR/SD 读-改-写循环
; DDR 和 SD 都使用实际读回值：读出 -> 显示 -> +1 -> 写回 -> 再读。
; DDR 地址 0x2200，SD 使用 LBA200，前四字节低字节在前。
; 从当前存储内容开始，不清零；无数据比较、重试和 FAIL 停机。
; SD 必须等本次读完成，拔卡后不会继续把旧缓冲区当作新数据。
; 汇编：customasm ASM\cond_ddr_sd.asm -f binary -o ASM\cond_ddr_sd.bin

#include "text.isa"

r0  = 0b0000
r15 = 0b1111

#ruledef
{
    cpu_nop => 0xE0000000
}

    CONDIMM_SET                                 ; 000: 90000002
    cpu_nop                                     ; 001: E0000000
    mov r4, 0x100                               ; 002: 34400100
    mov sp, 0x0                                 ; 003: 34E00000
    mov r6, 0x20                                ; 004: 34600020
CLR:
    hdmi_str sp, r6                             ; 005: 0B0E0600
    add sp, sp, [0x1]                           ; 006: 34EE0001
    IF_LT sp, r4, [CLR/4]                       ; 007: 524E0005
    mov sp, 0x0                                 ; 008: 34E00000
    mov r6, 0x43                                ; 009: 34600043
    hdmi_str sp, r6                             ; 010: 0B0E0600
    add sp, sp, [0x1]                           ; 011: 34EE0001
    mov r6, 0x4F                                ; 012: 3460004F
    hdmi_str sp, r6                             ; 013: 0B0E0600
    add sp, sp, [0x1]                           ; 014: 34EE0001
    mov r6, 0x4E                                ; 015: 3460004E
    hdmi_str sp, r6                             ; 016: 0B0E0600
    add sp, sp, [0x1]                           ; 017: 34EE0001
    mov r6, 0x44                                ; 018: 34600044
    hdmi_str sp, r6                             ; 019: 0B0E0600
    add sp, sp, [0x1]                           ; 020: 34EE0001
    mov r6, 0x20                                ; 021: 34600020
    hdmi_str sp, r6                             ; 022: 0B0E0600
    add sp, sp, [0x1]                           ; 023: 34EE0001
    mov r6, 0x44                                ; 024: 34600044
    hdmi_str sp, r6                             ; 025: 0B0E0600
    add sp, sp, [0x1]                           ; 026: 34EE0001
    mov r6, 0x44                                ; 027: 34600044
    hdmi_str sp, r6                             ; 028: 0B0E0600
    add sp, sp, [0x1]                           ; 029: 34EE0001
    mov r6, 0x52                                ; 030: 34600052
    hdmi_str sp, r6                             ; 031: 0B0E0600
    add sp, sp, [0x1]                           ; 032: 34EE0001
    mov r6, 0x2B                                ; 033: 3460002B
    hdmi_str sp, r6                             ; 034: 0B0E0600
    add sp, sp, [0x1]                           ; 035: 34EE0001
    mov r6, 0x53                                ; 036: 34600053
    hdmi_str sp, r6                             ; 037: 0B0E0600
    add sp, sp, [0x1]                           ; 038: 34EE0001
    mov r6, 0x44                                ; 039: 34600044
    hdmi_str sp, r6                             ; 040: 0B0E0600
    add sp, sp, [0x1]                           ; 041: 34EE0001
    mov r6, 0x20                                ; 042: 34600020
    hdmi_str sp, r6                             ; 043: 0B0E0600
    add sp, sp, [0x1]                           ; 044: 34EE0001
    mov r6, 0x56                                ; 045: 34600056
    hdmi_str sp, r6                             ; 046: 0B0E0600
    add sp, sp, [0x1]                           ; 047: 34EE0001
    mov r6, 0x31                                ; 048: 34600031
    hdmi_str sp, r6                             ; 049: 0B0E0600
    add sp, sp, [0x1]                           ; 050: 34EE0001
    mov r6, 0x35                                ; 051: 34600035
    hdmi_str sp, r6                             ; 052: 0B0E0600
    add sp, sp, [0x1]                           ; 053: 34EE0001
    mov r6, 0xA                                 ; 054: 3460000A
    hdmi_str sp, r6                             ; 055: 0B0E0600
    add sp, sp, [0x1]                           ; 056: 34EE0001
    mov r6, 0x44                                ; 057: 34600044
    hdmi_str sp, r6                             ; 058: 0B0E0600
    add sp, sp, [0x1]                           ; 059: 34EE0001
    mov r6, 0x44                                ; 060: 34600044
    hdmi_str sp, r6                             ; 061: 0B0E0600
    add sp, sp, [0x1]                           ; 062: 34EE0001
    mov r6, 0x52                                ; 063: 34600052
    hdmi_str sp, r6                             ; 064: 0B0E0600
    add sp, sp, [0x1]                           ; 065: 34EE0001
    mov r6, 0x3A                                ; 066: 3460003A
    hdmi_str sp, r6                             ; 067: 0B0E0600
    add sp, sp, [0x1]                           ; 068: 34EE0001
    mov r6, 0x30                                ; 069: 34600030
    hdmi_str sp, r6                             ; 070: 0B0E0600
    add sp, sp, [0x1]                           ; 071: 34EE0001
    mov r6, 0x30                                ; 072: 34600030
    hdmi_str sp, r6                             ; 073: 0B0E0600
    add sp, sp, [0x1]                           ; 074: 34EE0001
    mov r6, 0x30                                ; 075: 34600030
    hdmi_str sp, r6                             ; 076: 0B0E0600
    add sp, sp, [0x1]                           ; 077: 34EE0001
    mov r6, 0x30                                ; 078: 34600030
    hdmi_str sp, r6                             ; 079: 0B0E0600
    add sp, sp, [0x1]                           ; 080: 34EE0001
    mov r6, 0x30                                ; 081: 34600030
    hdmi_str sp, r6                             ; 082: 0B0E0600
    add sp, sp, [0x1]                           ; 083: 34EE0001
    mov r6, 0x30                                ; 084: 34600030
    hdmi_str sp, r6                             ; 085: 0B0E0600
    add sp, sp, [0x1]                           ; 086: 34EE0001
    mov r6, 0x30                                ; 087: 34600030
    hdmi_str sp, r6                             ; 088: 0B0E0600
    add sp, sp, [0x1]                           ; 089: 34EE0001
    mov r6, 0x30                                ; 090: 34600030
    hdmi_str sp, r6                             ; 091: 0B0E0600
    add sp, sp, [0x1]                           ; 092: 34EE0001
    mov r6, 0x20                                ; 093: 34600020
    hdmi_str sp, r6                             ; 094: 0B0E0600
    add sp, sp, [0x1]                           ; 095: 34EE0001
    mov r6, 0x53                                ; 096: 34600053
    hdmi_str sp, r6                             ; 097: 0B0E0600
    add sp, sp, [0x1]                           ; 098: 34EE0001
    mov r6, 0x44                                ; 099: 34600044
    hdmi_str sp, r6                             ; 100: 0B0E0600
    add sp, sp, [0x1]                           ; 101: 34EE0001
    mov r6, 0x3A                                ; 102: 3460003A
    hdmi_str sp, r6                             ; 103: 0B0E0600
    add sp, sp, [0x1]                           ; 104: 34EE0001
    mov r6, 0x30                                ; 105: 34600030
    hdmi_str sp, r6                             ; 106: 0B0E0600
    add sp, sp, [0x1]                           ; 107: 34EE0001
    mov r6, 0x30                                ; 108: 34600030
    hdmi_str sp, r6                             ; 109: 0B0E0600
    add sp, sp, [0x1]                           ; 110: 34EE0001
    mov r6, 0x30                                ; 111: 34600030
    hdmi_str sp, r6                             ; 112: 0B0E0600
    add sp, sp, [0x1]                           ; 113: 34EE0001
    mov r6, 0x30                                ; 114: 34600030
    hdmi_str sp, r6                             ; 115: 0B0E0600
    add sp, sp, [0x1]                           ; 116: 34EE0001
    mov r6, 0x30                                ; 117: 34600030
    hdmi_str sp, r6                             ; 118: 0B0E0600
    add sp, sp, [0x1]                           ; 119: 34EE0001
    mov r6, 0x30                                ; 120: 34600030
    hdmi_str sp, r6                             ; 121: 0B0E0600
    add sp, sp, [0x1]                           ; 122: 34EE0001
    mov r6, 0x30                                ; 123: 34600030
    hdmi_str sp, r6                             ; 124: 0B0E0600
    add sp, sp, [0x1]                           ; 125: 34EE0001
    mov r6, 0x30                                ; 126: 34600030
    hdmi_str sp, r6                             ; 127: 0B0E0600
    add sp, sp, [0x1]                           ; 128: 34EE0001
    mov r6, 0xA                                 ; 129: 3460000A
    hdmi_str sp, r6                             ; 130: 0B0E0600
    add sp, sp, [0x1]                           ; 131: 34EE0001
    ; ===== 指令自检: 结果写屏幕第 6 行 0x50~0x54, '1'=通过 '0'=失败 =====
    ; 顺序: 0x50 call/ret, 0x51 push/pop, 0x52 普通COND, 0x53 新COND, 0x54 跳转偏移
    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]   ; 开 COND 直比 + 跳转字节地址

    ; --- T0: call + ret ---
    mov r1, 0x0
    call [T_SUB]
    mov r2, 0x5
    mov r7, 0x30
    IF_EQ r1, r2, [T0_P]
    IF_JMP [T0_D]
T0_P:
    mov r7, 0x31
T0_D:
    mov sp, 0x50
    hdmi_str sp, r7

    ; --- T1: push + pop ---
    mov r1, 0x37
    push r1
    mov r1, 0x0
    pop r1
    mov r2, 0x37
    mov r7, 0x30
    IF_EQ r1, r2, [T1_P]
    IF_JMP [T1_D]
T1_P:
    mov r7, 0x31
T1_D:
    mov sp, 0x51
    hdmi_str sp, r7

    ; --- T2: 普通 COND (cmp 置标志 + je) 需要关直比 ---
    cpumode CFG_CPU, [CPU_JUMP_BYTE]             ; 直比关, 字节偏移仍开
    mov r1, 0x7
    mov r2, 0x7
    cmp r1, r2
    mov r7, 0x30
    je [T2_P]
    IF_JMP [T2_D]
T2_P:
    mov r7, 0x31
T2_D:
    mov sp, 0x52
    hdmi_str sp, r7

    ; --- T3: 新 COND (寄存器直比) ---
    cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]
    mov r1, 0x9
    mov r2, 0x9
    mov r7, 0x30
    IF_EQ r1, r2, [T3_P]
    IF_JMP [T3_D]
T3_P:
    mov r7, 0x31
T3_D:
    mov sp, 0x53
    hdmi_str sp, r7

    ; --- T4: 跳转偏移 (标签直接写字节地址) ---
    mov r1, 0xAA
    IF_JMP [T4_A]
    mov r1, 0x0                                 ; 偏移错时会执行到这里
T4_A:
    mov r2, 0xAA
    mov r7, 0x30
    IF_EQ r1, r2, [T4_P]
    IF_JMP [T4_D]
T4_P:
    mov r7, 0x31
T4_D:
    mov sp, 0x54
    hdmi_str sp, r7

    ; 自检期间用的是字节地址, 回到主循环前必须恢复成 word 地址(/4)模式
    CONDIMM_SET

    ; ---- 初始化: DDR3 上电是随机值, 显式写 0 让计数从 0 开始 ----
    mov r5, 0x0
    store_32 [0x2200], r5
LOOP:
    load_32 r5, [0x2200]                        ; 132: 72502200
    mov r6, 0x8                                 ; 诊断: 改用 LBA8 (启动区 0-7 之后)
    store_32 [0xF004], r6                       ; 134: 7606F004
    mov r6, 0x0                                 ; 135: 34600000
    store_8 [0xF008], r6                        ; 136: 7406F008
    mov r6, 0x1                                 ; 137: 34600001
    store_8 [0xF000], r6                        ; 138: 7406F000
SD_READ_POLL:
    load_8 r6, [0xF000]                         ; 139: 7060F000
    and r6, r6, [0x2]                           ; 140: 32660002
    IF_EQ r6, r0, [SD_READ_POLL/4]              ; 141: 5106008B
    ; ---- 显示 SD 读状态字节 (0x32/0x33) ----
    load_8 r6, [0xF000]
    lsr r7, r6, [0x4]
    and r6, r6, [0xF]
    mov r13, 0xA
    IF_LT r7, r13, [RD_HI_D/4]
    add r7, r7, [0x37]
    IF_JMP [RD_HI_P/4]
RD_HI_D:
    add r7, r7, [0x30]
RD_HI_P:
    mov sp, 0x32
    hdmi_str sp, r7
    mov r13, 0xA
    IF_LT r6, r13, [RD_LO_D/4]
    add r6, r6, [0x37]
    IF_JMP [RD_LO_P/4]
RD_LO_D:
    add r6, r6, [0x30]
RD_LO_P:
    mov sp, 0x33
    hdmi_str sp, r6
    mov r6, 0x0                                 ; 142: 34600000
    store_8 [0xF008], r6                        ; 143: 7406F008
    load_8 r7, [0xF00C]                         ; 144: 7070F00C
    load_8 r8, [0xF00C]                         ; 145: 7080F00C
    load_8 r9, [0xF00C]                         ; 146: 7090F00C
    load_8 r15, [0xF00C]                        ; 147: 70F0F00C
    lsr r13, r5, [0x1C]                         ; 148: 38D5001C
    and r6, r13, [0xF]                          ; 149: 326D000F
    mov r13, 0xA                                ; 150: 34D0000A
    IF_LT r6, r13, [NIB_1D/4]                   ; 151: 52D6009A
    add r6, r6, [0x37]                          ; 152: 34660037
    IF_JMP [NIB_1P/4]                           ; 153: 5800009B
NIB_1D:
    add r6, r6, [0x30]                          ; 154: 34660030
NIB_1P:
    mov sp, 0x14                                ; 155: 34E00014
    hdmi_str sp, r6                             ; 156: 0B0E0600
    lsr r13, r5, [0x18]                         ; 157: 38D50018
    and r6, r13, [0xF]                          ; 158: 326D000F
    mov r13, 0xA                                ; 159: 34D0000A
    IF_LT r6, r13, [NIB_2D/4]                   ; 160: 52D600A3
    add r6, r6, [0x37]                          ; 161: 34660037
    IF_JMP [NIB_2P/4]                           ; 162: 580000A4
NIB_2D:
    add r6, r6, [0x30]                          ; 163: 34660030
NIB_2P:
    mov sp, 0x15                                ; 164: 34E00015
    hdmi_str sp, r6                             ; 165: 0B0E0600
    lsr r13, r5, [0x14]                         ; 166: 38D50014
    and r6, r13, [0xF]                          ; 167: 326D000F
    mov r13, 0xA                                ; 168: 34D0000A
    IF_LT r6, r13, [NIB_3D/4]                   ; 169: 52D600AC
    add r6, r6, [0x37]                          ; 170: 34660037
    IF_JMP [NIB_3P/4]                           ; 171: 580000AD
NIB_3D:
    add r6, r6, [0x30]                          ; 172: 34660030
NIB_3P:
    mov sp, 0x16                                ; 173: 34E00016
    hdmi_str sp, r6                             ; 174: 0B0E0600
    lsr r13, r5, [0x10]                         ; 175: 38D50010
    and r6, r13, [0xF]                          ; 176: 326D000F
    mov r13, 0xA                                ; 177: 34D0000A
    IF_LT r6, r13, [NIB_4D/4]                   ; 178: 52D600B5
    add r6, r6, [0x37]                          ; 179: 34660037
    IF_JMP [NIB_4P/4]                           ; 180: 580000B6
NIB_4D:
    add r6, r6, [0x30]                          ; 181: 34660030
NIB_4P:
    mov sp, 0x17                                ; 182: 34E00017
    hdmi_str sp, r6                             ; 183: 0B0E0600
    lsr r13, r5, [0xC]                          ; 184: 38D5000C
    and r6, r13, [0xF]                          ; 185: 326D000F
    mov r13, 0xA                                ; 186: 34D0000A
    IF_LT r6, r13, [NIB_5D/4]                   ; 187: 52D600BE
    add r6, r6, [0x37]                          ; 188: 34660037
    IF_JMP [NIB_5P/4]                           ; 189: 580000BF
NIB_5D:
    add r6, r6, [0x30]                          ; 190: 34660030
NIB_5P:
    mov sp, 0x18                                ; 191: 34E00018
    hdmi_str sp, r6                             ; 192: 0B0E0600
    lsr r13, r5, [0x8]                          ; 193: 38D50008
    and r6, r13, [0xF]                          ; 194: 326D000F
    mov r13, 0xA                                ; 195: 34D0000A
    IF_LT r6, r13, [NIB_6D/4]                   ; 196: 52D600C7
    add r6, r6, [0x37]                          ; 197: 34660037
    IF_JMP [NIB_6P/4]                           ; 198: 580000C8
NIB_6D:
    add r6, r6, [0x30]                          ; 199: 34660030
NIB_6P:
    mov sp, 0x19                                ; 200: 34E00019
    hdmi_str sp, r6                             ; 201: 0B0E0600
    lsr r13, r5, [0x4]                          ; 202: 38D50004
    and r6, r13, [0xF]                          ; 203: 326D000F
    mov r13, 0xA                                ; 204: 34D0000A
    IF_LT r6, r13, [NIB_7D/4]                   ; 205: 52D600D0
    add r6, r6, [0x37]                          ; 206: 34660037
    IF_JMP [NIB_7P/4]                           ; 207: 580000D1
NIB_7D:
    add r6, r6, [0x30]                          ; 208: 34660030
NIB_7P:
    mov sp, 0x1A                                ; 209: 34E0001A
    hdmi_str sp, r6                             ; 210: 0B0E0600
    and r6, r5, [0xF]                           ; 211: 3265000F
    mov r13, 0xA                                ; 212: 34D0000A
    IF_LT r6, r13, [NIB_8D/4]                   ; 213: 52D600D8
    add r6, r6, [0x37]                          ; 214: 34660037
    IF_JMP [NIB_8P/4]                           ; 215: 580000D9
NIB_8D:
    add r6, r6, [0x30]                          ; 216: 34660030
NIB_8P:
    mov sp, 0x1B                                ; 217: 34E0001B
    hdmi_str sp, r6                             ; 218: 0B0E0600
    lsr r13, r15, [0x4]                         ; 219: 38DF0004
    and r6, r13, [0xF]                          ; 220: 326D000F
    mov r13, 0xA                                ; 221: 34D0000A
    IF_LT r6, r13, [NIB_9D/4]                   ; 222: 52D600E1
    add r6, r6, [0x37]                          ; 223: 34660037
    IF_JMP [NIB_9P/4]                           ; 224: 580000E2
NIB_9D:
    add r6, r6, [0x30]                          ; 225: 34660030
NIB_9P:
    mov sp, 0x20                                ; 226: 34E00020
    hdmi_str sp, r6                             ; 227: 0B0E0600
    and r6, r15, [0xF]                          ; 228: 326F000F
    mov r13, 0xA                                ; 229: 34D0000A
    IF_LT r6, r13, [NIB_10D/4]                  ; 230: 52D600E9
    add r6, r6, [0x37]                          ; 231: 34660037
    IF_JMP [NIB_10P/4]                          ; 232: 580000EA
NIB_10D:
    add r6, r6, [0x30]                          ; 233: 34660030
NIB_10P:
    mov sp, 0x21                                ; 234: 34E00021
    hdmi_str sp, r6                             ; 235: 0B0E0600
    lsr r13, r9, [0x4]                          ; 236: 38D90004
    and r6, r13, [0xF]                          ; 237: 326D000F
    mov r13, 0xA                                ; 238: 34D0000A
    IF_LT r6, r13, [NIB_11D/4]                  ; 239: 52D600F2
    add r6, r6, [0x37]                          ; 240: 34660037
    IF_JMP [NIB_11P/4]                          ; 241: 580000F3
NIB_11D:
    add r6, r6, [0x30]                          ; 242: 34660030
NIB_11P:
    mov sp, 0x22                                ; 243: 34E00022
    hdmi_str sp, r6                             ; 244: 0B0E0600
    and r6, r9, [0xF]                           ; 245: 3269000F
    mov r13, 0xA                                ; 246: 34D0000A
    IF_LT r6, r13, [NIB_12D/4]                  ; 247: 52D600FA
    add r6, r6, [0x37]                          ; 248: 34660037
    IF_JMP [NIB_12P/4]                          ; 249: 580000FB
NIB_12D:
    add r6, r6, [0x30]                          ; 250: 34660030
NIB_12P:
    mov sp, 0x23                                ; 251: 34E00023
    hdmi_str sp, r6                             ; 252: 0B0E0600
    lsr r13, r8, [0x4]                          ; 253: 38D80004
    and r6, r13, [0xF]                          ; 254: 326D000F
    mov r13, 0xA                                ; 255: 34D0000A
    IF_LT r6, r13, [NIB_13D/4]                  ; 256: 52D60103
    add r6, r6, [0x37]                          ; 257: 34660037
    IF_JMP [NIB_13P/4]                          ; 258: 58000104
NIB_13D:
    add r6, r6, [0x30]                          ; 259: 34660030
NIB_13P:
    mov sp, 0x24                                ; 260: 34E00024
    hdmi_str sp, r6                             ; 261: 0B0E0600
    and r6, r8, [0xF]                           ; 262: 3268000F
    mov r13, 0xA                                ; 263: 34D0000A
    IF_LT r6, r13, [NIB_14D/4]                  ; 264: 52D6010B
    add r6, r6, [0x37]                          ; 265: 34660037
    IF_JMP [NIB_14P/4]                          ; 266: 5800010C
NIB_14D:
    add r6, r6, [0x30]                          ; 267: 34660030
NIB_14P:
    mov sp, 0x25                                ; 268: 34E00025
    hdmi_str sp, r6                             ; 269: 0B0E0600
    lsr r13, r7, [0x4]                          ; 270: 38D70004
    and r6, r13, [0xF]                          ; 271: 326D000F
    mov r13, 0xA                                ; 272: 34D0000A
    IF_LT r6, r13, [NIB_15D/4]                  ; 273: 52D60114
    add r6, r6, [0x37]                          ; 274: 34660037
    IF_JMP [NIB_15P/4]                          ; 275: 58000115
NIB_15D:
    add r6, r6, [0x30]                          ; 276: 34660030
NIB_15P:
    mov sp, 0x26                                ; 277: 34E00026
    hdmi_str sp, r6                             ; 278: 0B0E0600
    and r6, r7, [0xF]                           ; 279: 3267000F
    mov r13, 0xA                                ; 280: 34D0000A
    IF_LT r6, r13, [NIB_16D/4]                  ; 281: 52D6011C
    add r6, r6, [0x37]                          ; 282: 34660037
    IF_JMP [NIB_16P/4]                          ; 283: 5800011D
NIB_16D:
    add r6, r6, [0x30]                          ; 284: 34660030
NIB_16P:
    mov sp, 0x27                                ; 285: 34E00027
    hdmi_str sp, r6                             ; 286: 0B0E0600
    add r5, r5, [0x1]                           ; 287: 34550001
    store_32 [0x2200], r5                       ; 288: 76052200
    mov r11, 0x191                              ; 289: 34B00191
    mov r12, 0x0                                ; 290: 34C00000
DLY_17:
    add r12, r12, [0x1]                         ; 291: 34CC0001
    IF_LT r12, r11, [DLY_17/4]                  ; 292: 52BC0123
    add r7, r7, [0x1]                           ; 293: 34770001
    mov r6, 0x100                               ; 294: 34600100
    IF_EQ r7, r6, [SD_CARRY1/4]                 ; 295: 51670129
    IF_JMP [SD_WRITE_BACK/4]                    ; 296: 58000139
SD_CARRY1:
    mov r7, 0x0                                 ; 297: 34700000
    add r8, r8, [0x1]                           ; 298: 34880001
    mov r6, 0x100                               ; 299: 34600100
    IF_EQ r8, r6, [SD_CARRY2/4]                 ; 300: 5168012E
    IF_JMP [SD_WRITE_BACK/4]                    ; 301: 58000139
SD_CARRY2:
    mov r8, 0x0                                 ; 302: 34800000
    add r9, r9, [0x1]                           ; 303: 34990001
    mov r6, 0x100                               ; 304: 34600100
    IF_EQ r9, r6, [SD_CARRY3/4]                 ; 305: 51690133
    IF_JMP [SD_WRITE_BACK/4]                    ; 306: 58000139
SD_CARRY3:
    mov r9, 0x0                                 ; 307: 34900000
    add r15, r15, [0x1]                         ; 308: 34FF0001
    mov r6, 0x100                               ; 309: 34600100
    IF_EQ r15, r6, [SD_WRAP/4]                  ; 310: 516F0138
    IF_JMP [SD_WRITE_BACK/4]                    ; 311: 58000139
SD_WRAP:
    mov r15, 0x0                                ; 312: 34F00000
SD_WRITE_BACK:
    mov r6, 0x8                                 ; 313: 改用 LBA8
    store_32 [0xF004], r6                       ; 314: 7606F004
    mov r6, 0x0                                 ; 315: 34600000
    store_8 [0xF008], r6                        ; 316: 7406F008
    store_8 [0xF00C], r7                        ; 317: 7407F00C
    store_8 [0xF00C], r8                        ; 318: 7408F00C
    store_8 [0xF00C], r9                        ; 319: 7409F00C
    store_8 [0xF00C], r15                       ; 320: 740FF00C
    mov r6, 0x2                                 ; 321: 34600002
    store_8 [0xF000], r6                        ; 322: 7406F000
SD_WRITE_POLL:
    load_8 r6, [0xF000]                         ; 323: 7060F000
    and r6, r6, [0x2]                           ; 324: 32660002
    IF_EQ r6, r0, [SD_WRITE_POLL/4]             ; 325: 51060143
    ; ---- 显示 SD 状态字节: bit3=card_ok bit2=error bit1=done bit0=busy ----
    load_8 r6, [0xF000]
    lsr r7, r6, [0x4]
    and r6, r6, [0xF]
    mov r13, 0xA
    IF_LT r7, r13, [ST_HI_D/4]
    add r7, r7, [0x37]
    IF_JMP [ST_HI_P/4]
ST_HI_D:
    add r7, r7, [0x30]
ST_HI_P:
    mov sp, 0x30
    hdmi_str sp, r7
    mov r13, 0xA
    IF_LT r6, r13, [ST_LO_D/4]
    add r6, r6, [0x37]
    IF_JMP [ST_LO_P/4]
ST_LO_D:
    add r6, r6, [0x30]
ST_LO_P:
    mov sp, 0x31
    hdmi_str sp, r6
    mov r11, 0x7530                             ; 326: 34B07530
    mov r10, 0x1F4                              ; 327: 34A001F4
    mov r13, 0x0                                ; 328: 34D00000
WAIT_18:
    mov r12, 0x0                                ; 329: 34C00000
WAIT_18I:
    add r12, r12, [0x1]                         ; 330: 34CC0001
    IF_LT r12, r11, [WAIT_18I/4]                ; 331: 52BC014A
    add r13, r13, [0x1]                         ; 332: 34DD0001
    IF_LT r13, r10, [WAIT_18/4]                 ; 333: 52AD0149
; ---- LED 流水灯: 每轮循环左移一位, 0x80 之后回到 0x01 ----
; r3 复位后为 0, 这里自动装载初值 1, 不需要改前面的程序。
LED_RUN:
    IF_NE r3, r0, [LED_SHOW/4]
    mov r3, 0x1
LED_SHOW:
    outdio r3
    lsl r3, r3, [0x1]
    and r3, r3, [0xFF]
    IF_JMP [LOOP/4]                             ; 334: 58000084

; ---- T0 用的子程序: 把 r1 置 5 后 ret 回调用点 ----
T_SUB:
    mov r1, 0x5
    ret
