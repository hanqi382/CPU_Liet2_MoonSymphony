r"""
生成 cond_mode_on.bin —— 判断新 COND 直接比较模式到底有没有生效

思路: r0 恒为 0, 用一条 "相等跳转" je r0,r0 来区分两种模式:
    直接比较模式: r0 == r0 成立 -> 跳转 -> 屏幕显示 1
    标志位模式  : 读 r15, 复位后为 0, 相等不成立 -> 不跳 -> 屏幕显示 0

屏幕左上角只有 1 个字符:
    1 = cpumode 生效, 新模式已打开
    0 = cpumode 没生效 (新模式没打开, 跳转还在走老的 r15 标志位)
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):     return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def hdmi_str(a, b):  return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(a, imm): return B32(0x90000000 | ((a & 0xF) << 24) | (imm & 0xFFFF))
def je(ra, rb, t):   return B32(0x51000000 | ((rb & 0xF) << 20) | ((ra & 0xF) << 16) | (t & 0xFFFF))
def jmp(t):          return B32(0x58000000 | (t & 0xFFFF))

code = [
    mov(0, 0),        # 0  占位
    cpumode(0, 2),    # 1  打开直接比较模式
    je(0, 0, 7),      # 2  r0==r0: 直接模式必跳, 标志模式(mode=0)不跳
    mov(3, ord('0')), # 3  未跳: 显示 0
    mov(4, 0),        # 4
    hdmi_str(4, 3),   # 5
    jmp(6),           # 6  停机
    mov(3, ord('1')), # 7  已跳: 显示 1
    mov(4, 0),        # 8
    hdmi_str(4, 3),   # 9
    jmp(10),          # 10 停机
]

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_mode_on.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
for i, w in enumerate(code):
    print(f"  {i:2d}: {struct.unpack('>I', w)[0]:08X}")
