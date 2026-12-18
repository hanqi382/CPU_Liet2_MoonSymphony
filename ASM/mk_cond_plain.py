r"""
生成 cond_plain.bin —— 最小"只显示 ABC"程序, 用于隔离启动/CPU/COND 问题

不含任何条件跳转, 也不打开 COND 新模式:
    0  mov r0,0        占位(上电第一条写回可能被吞)
    1  mov r3,'A'
    2  mov r4,0
    3  hdmi_str r4,r3  位置0 <- 'A'
    ... 'B' 到位置1, 'C' 到位置2
    10 jmp 10          停机

屏幕左上角出现 ABC => 启动/CPU/HDMI 写字符链路都正常, 问题只在条件跳转。
什么都不变        => 启动或 CPU 根本没跑, 与 COND 无关。
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):    return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def hdmi_str(a, b): return B32(0x0B000000 | (a << 16) | (b << 8))

code = []
code.append(mov(0, 0))          # 0 占位
for i, ch in enumerate("ABC"):
    code.append(mov(3, ord(ch)))   # 1,4,7
    code.append(mov(4, i))         # 2,5,8
    code.append(hdmi_str(4, 3))    # 3,6,9
code.append(B32(0x58000000 | len(code)))   # 10: jmp 10 停机

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_plain.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
for i, w in enumerate(code):
    print(f"  {i:2d}: {struct.unpack('>I', w)[0]:08X}")
