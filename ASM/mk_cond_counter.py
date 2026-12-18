r"""
cond_counter.bin —— 最小计数循环探针(无延时版)

  0: mov r0,0
  1: mov r13,0
  2: cpumode 0,2
  3: addi r3,r13,0x30     ; 字符 = '0'+CNT
  4: mov r4,0
  5: hdmi_str r4,r3       ; 写到位置0
  6: addi r13,r13,1
  7: jmp 3

没有延时, 循环每 ~10 条指令刷新一次, 屏幕左上角会高频闪变。
只要字符在变, 就说明 自增 + 回跳 + 新模式比较 都正常;
连闪都不闪(固定字符), 说明循环体或回跳有问题。
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)

code = [
    B32(0x34000000),      # 0 mov r0,0
    B32(0x34D00000),      # 1 mov r13,0
    B32(0x90000002),      # 2 cpumode 0,2
    B32(0x34D30030),      # 3 addi r3,r13,0x30
    B32(0x34400000),      # 4 mov r4,0
    B32(0x0B040300),      # 5 hdmi_str r4,r3
    B32(0x34DD0001),      # 6 addi r13,r13,1
    B32(0x58000003),      # 7 jmp 3
]

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_counter.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
