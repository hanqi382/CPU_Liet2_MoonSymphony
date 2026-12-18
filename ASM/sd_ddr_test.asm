; sd_ddr_test.asm  (由 sd_ddr_test.bin 反汇编生成)
; 全程 CPU_COND_DIRECT=1 (COND 直接比较模式), 跳转全部为寄存器间接跳转
; 寄存器: r0=0 r1=计数 r2=100 r3=10 r4=256 r5=2 r13=1000
;         r6=字符/状态 r7=十进制输入 r8/r9/r10=百/十/个
;         r11/r12=轮询与延时计数 r14=屏幕光标 r15=跳转目标

000: 34200064  mov    r2, 100  ; 'd'
001: 3430000A  mov    r3, 10
002: 34400100  mov    r4, 256
003: 34500002  mov    r5, 2
004: 34D003E8  mov    r13, 1000
005: 90000002  cpumode  CFG_CPU, [CPU_COND_DIRECT]
006: 34E00000  mov    r14, 0
007: 34600020  mov    r6, 32  ; ' '
L008:
008: 0B0E0600  hdmi_str r14, r6
009: 34EE0001  addi   r14, r14, 1
00A: 34F00008  mov    r15, L008
00B: 41FE0400  jne  r14, r4 -> r15
00C: 34E00000  mov    r14, 0
00D: 34600053  mov    r6, 83  ; 'S'
00E: 0B0E0600  hdmi_str r14, r6
00F: 34EE0001  addi   r14, r14, 1
010: 34600044  mov    r6, 68  ; 'D'
011: 0B0E0600  hdmi_str r14, r6
012: 34EE0001  addi   r14, r14, 1
013: 3460002B  mov    r6, 43  ; '+'
014: 0B0E0600  hdmi_str r14, r6
015: 34EE0001  addi   r14, r14, 1
016: 34600044  mov    r6, 68  ; 'D'
017: 0B0E0600  hdmi_str r14, r6
018: 34EE0001  addi   r14, r14, 1
019: 34600044  mov    r6, 68  ; 'D'
01A: 0B0E0600  hdmi_str r14, r6
01B: 34EE0001  addi   r14, r14, 1
01C: 34600052  mov    r6, 82  ; 'R'
01D: 0B0E0600  hdmi_str r14, r6
01E: 34EE0001  addi   r14, r14, 1
01F: 34600020  mov    r6, 32  ; ' '
020: 0B0E0600  hdmi_str r14, r6
021: 34EE0001  addi   r14, r14, 1
022: 34600054  mov    r6, 84  ; 'T'
023: 0B0E0600  hdmi_str r14, r6
024: 34EE0001  addi   r14, r14, 1
025: 34600045  mov    r6, 69  ; 'E'
026: 0B0E0600  hdmi_str r14, r6
027: 34EE0001  addi   r14, r14, 1
028: 34600053  mov    r6, 83  ; 'S'
029: 0B0E0600  hdmi_str r14, r6
02A: 34EE0001  addi   r14, r14, 1
02B: 34600054  mov    r6, 84  ; 'T'
02C: 0B0E0600  hdmi_str r14, r6
02D: 34EE0001  addi   r14, r14, 1
02E: 3460000A  mov    r6, 10
02F: 0B0E0600  hdmi_str r14, r6
030: 34EE0001  addi   r14, r14, 1
031: 34600044  mov    r6, 68  ; 'D'
032: 0B0E0600  hdmi_str r14, r6
033: 34EE0001  addi   r14, r14, 1
034: 34600044  mov    r6, 68  ; 'D'
035: 0B0E0600  hdmi_str r14, r6
036: 34EE0001  addi   r14, r14, 1
037: 34600052  mov    r6, 82  ; 'R'
038: 0B0E0600  hdmi_str r14, r6
039: 34EE0001  addi   r14, r14, 1
03A: 3460003A  mov    r6, 58  ; ':'
03B: 0B0E0600  hdmi_str r14, r6
03C: 34EE0001  addi   r14, r14, 1
03D: 34600030  mov    r6, 48  ; '0'
03E: 0B0E0600  hdmi_str r14, r6
03F: 34EE0001  addi   r14, r14, 1
040: 34600030  mov    r6, 48  ; '0'
041: 0B0E0600  hdmi_str r14, r6
042: 34EE0001  addi   r14, r14, 1
043: 34600030  mov    r6, 48  ; '0'
044: 0B0E0600  hdmi_str r14, r6
045: 34EE0001  addi   r14, r14, 1
046: 3460000A  mov    r6, 10
047: 0B0E0600  hdmi_str r14, r6
048: 34EE0001  addi   r14, r14, 1
049: 34600053  mov    r6, 83  ; 'S'
04A: 0B0E0600  hdmi_str r14, r6
04B: 34EE0001  addi   r14, r14, 1
04C: 34600044  mov    r6, 68  ; 'D'
04D: 0B0E0600  hdmi_str r14, r6
04E: 34EE0001  addi   r14, r14, 1
04F: 34600020  mov    r6, 32  ; ' '
050: 0B0E0600  hdmi_str r14, r6
051: 34EE0001  addi   r14, r14, 1
052: 3460003A  mov    r6, 58  ; ':'
053: 0B0E0600  hdmi_str r14, r6
054: 34EE0001  addi   r14, r14, 1
055: 34600030  mov    r6, 48  ; '0'
056: 0B0E0600  hdmi_str r14, r6
057: 34EE0001  addi   r14, r14, 1
058: 34600030  mov    r6, 48  ; '0'
059: 0B0E0600  hdmi_str r14, r6
05A: 34EE0001  addi   r14, r14, 1
05B: 34600030  mov    r6, 48  ; '0'
05C: 0B0E0600  hdmi_str r14, r6
05D: 34EE0001  addi   r14, r14, 1
05E: 3460000A  mov    r6, 10
05F: 0B0E0600  hdmi_str r14, r6
060: 34EE0001  addi   r14, r14, 1
061: 34100000  mov    r1, 0
L062:
062: 3460000A  mov    r6, 10
063: 7606F004  store_32 [0xF004], r6
064: 34600001  mov    r6, 1
065: 7406F000  store_8  [0xF000], r6
066: 34C000C8  mov    r12, 200
L067:
067: 34B0FFFF  mov    r11, 65535
L068:
068: 7060F000  load_8   r6, [0xF000]
069: 32660002  andi   r6, r6, 2
06A: 34F00074  mov    r15, L074
06B: 40F60500  je  r6, r5 -> r15
06C: 35BB0001  subi   r11, r11, 1
06D: 34F00068  mov    r15, L068
06E: 41FB0000  jne  r11, r0 -> r15
06F: 35CC0001  subi   r12, r12, 1
070: 34F00067  mov    r15, L067
071: 41FC0000  jne  r12, r0 -> r15
072: 34F00081  mov    r15, L081
073: 48F00000  jmp    -> r15
L074:
074: 34600000  mov    r6, 0
075: 7406F008  store_8  [0xF008], r6
076: 7080F00C  load_8   r8, [0xF00C]
077: 7090F00C  load_8   r9, [0xF00C]
078: 70A0F00C  load_8   r10, [0xF00C]
079: 34E00018  mov    r14, 24
07A: 0B0E0800  hdmi_str r14, r8
07B: 34EE0001  addi   r14, r14, 1
07C: 0B0E0900  hdmi_str r14, r9
07D: 34EE0001  addi   r14, r14, 1
07E: 0B0E0A00  hdmi_str r14, r10
07F: 34F0008A  mov    r15, L08A
080: 48F00000  jmp    -> r15
L081:
081: 34800054  mov    r8, 84  ; 'T'
082: 3490004D  mov    r9, 77  ; 'M'
083: 34A0004F  mov    r10, 79  ; 'O'
084: 34E00018  mov    r14, 24
085: 0B0E0800  hdmi_str r14, r8
086: 34EE0001  addi   r14, r14, 1
087: 0B0E0900  hdmi_str r14, r9
088: 34EE0001  addi   r14, r14, 1
089: 0B0E0A00  hdmi_str r14, r10
L08A:
08A: 76014000  store_32 [0x4000], r1
08B: 72704000  load_32  r7, [0x4000]
08C: 34800030  mov    r8, 48  ; '0'
L08D:
08D: 34F00093  mov    r15, L093
08E: 42F70200  jb  r7, r2 -> r15
08F: 35770064  subi   r7, r7, 100
090: 34880001  addi   r8, r8, 1
091: 34F0008D  mov    r15, L08D
092: 48F00000  jmp    -> r15
L093:
093: 34900030  mov    r9, 48  ; '0'
L094:
094: 34F0009A  mov    r15, L09A
095: 42F70300  jb  r7, r3 -> r15
096: 3577000A  subi   r7, r7, 10
097: 34990001  addi   r9, r9, 1
098: 34F00094  mov    r15, L094
099: 48F00000  jmp    -> r15
L09A:
09A: 34A70030  addi   r10, r7, 48
09B: 34E00010  mov    r14, 16
09C: 0B0E0800  hdmi_str r14, r8
09D: 34EE0001  addi   r14, r14, 1
09E: 0B0E0900  hdmi_str r14, r9
09F: 34EE0001  addi   r14, r14, 1
0A0: 0B0E0A00  hdmi_str r14, r10
0A1: 34110001  addi   r1, r1, 1
0A2: 34F000A5  mov    r15, L0A5
0A3: 42F10D00  jb  r1, r13 -> r15
0A4: 34100000  mov    r1, 0
L0A5:
0A5: 3460000A  mov    r6, 10
0A6: 7606F004  store_32 [0xF004], r6
0A7: 34600000  mov    r6, 0
0A8: 7406F008  store_8  [0xF008], r6
0A9: 34710000  mov    r7, r1
0AA: 34800030  mov    r8, 48  ; '0'
L0AB:
0AB: 34F000B1  mov    r15, L0B1
0AC: 42F70200  jb  r7, r2 -> r15
0AD: 35770064  subi   r7, r7, 100
0AE: 34880001  addi   r8, r8, 1
0AF: 34F000AB  mov    r15, L0AB
0B0: 48F00000  jmp    -> r15
L0B1:
0B1: 34900030  mov    r9, 48  ; '0'
L0B2:
0B2: 34F000B8  mov    r15, L0B8
0B3: 42F70300  jb  r7, r3 -> r15
0B4: 3577000A  subi   r7, r7, 10
0B5: 34990001  addi   r9, r9, 1
0B6: 34F000B2  mov    r15, L0B2
0B7: 48F00000  jmp    -> r15
L0B8:
0B8: 34A70030  addi   r10, r7, 48
0B9: 7408F00C  store_8  [0xF00C], r8
0BA: 7409F00C  store_8  [0xF00C], r9
0BB: 740AF00C  store_8  [0xF00C], r10
0BC: 34600002  mov    r6, 2
0BD: 7406F000  store_8  [0xF000], r6
0BE: 34C000C8  mov    r12, 200
L0BF:
0BF: 34B0FFFF  mov    r11, 65535
L0C0:
0C0: 7060F000  load_8   r6, [0xF000]
0C1: 32660002  andi   r6, r6, 2
0C2: 34F000CC  mov    r15, L0CC
0C3: 40F60500  je  r6, r5 -> r15
0C4: 35BB0001  subi   r11, r11, 1
0C5: 34F000C0  mov    r15, L0C0
0C6: 41FB0000  jne  r11, r0 -> r15
0C7: 35CC0001  subi   r12, r12, 1
0C8: 34F000BF  mov    r15, L0BF
0C9: 41FC0000  jne  r12, r0 -> r15
0CA: 34F000CE  mov    r15, L0CE
0CB: 48F00000  jmp    -> r15
L0CC:
0CC: 34F000D7  mov    r15, L0D7
0CD: 48F00000  jmp    -> r15
L0CE:
0CE: 34800057  mov    r8, 87  ; 'W'
0CF: 34900045  mov    r9, 69  ; 'E'
0D0: 34A00021  mov    r10, 33  ; '!'
0D1: 34E00018  mov    r14, 24
0D2: 0B0E0800  hdmi_str r14, r8
0D3: 34EE0001  addi   r14, r14, 1
0D4: 0B0E0900  hdmi_str r14, r9
0D5: 34EE0001  addi   r14, r14, 1
0D6: 0B0E0A00  hdmi_str r14, r10
L0D7:
0D7: 34C00100  mov    r12, 256
L0D8:
0D8: 34B0FFFF  mov    r11, 65535
L0D9:
0D9: 35BB0001  subi   r11, r11, 1
0DA: 34F000D9  mov    r15, L0D9
0DB: 41FB0000  jne  r11, r0 -> r15
0DC: 35CC0001  subi   r12, r12, 1
0DD: 34F000D8  mov    r15, L0D8
0DE: 41FC0000  jne  r12, r0 -> r15
0DF: 34F00062  mov    r15, L062
0E0: 48F00000  jmp    -> r15
