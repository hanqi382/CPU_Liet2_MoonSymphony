r"""
生成 cond_yes.bin —— 最小 COND 直接比较测试

打开新 COND 直接比较模式后, 判断 r1(5) == r2(5):
    成立 -> 屏幕左上角显示 YES
    不成立 -> 屏幕左上角显示 ---
    什么都没变 -> CPU 没跑到测试(卡在前面)

指令流(字地址):
    0  mov r1,5
    1  mov r2,5
    2  cpumode 0,2        ; cond_direct_cmp=1
    3  je r1,r2,12
    4-10  --- 路径
    11 jmp 11 (停机)
    12-20 YES 路径
    21 jmp 21 (停机)
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):     return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def hdmi_str(a, b):  return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(a, imm): return B32(0x90000000 | ((a & 0xF) << 24) | (imm & 0xFFFF))
def je(ra, rb, t):   return B32(0x51000000 | ((rb & 0xF) << 20) | ((ra & 0xF) << 16) | (t & 0xFFFF))
def jmp(t):          return B32(0x58000000 | (t & 0xFFFF))

r1, r2, r3, r4 = 1, 2, 3, 4

code = []
code.append(mov(r1, 5))          # 0
code.append(mov(r2, 5))          # 1
code.append(cpumode(0, 2))       # 2  打开直接比较模式
code.append(je(r1, r2, 12))      # 3  相等 -> YES(12)

# 4-10: 不成立, 显示 "---"
code.append(mov(r3, ord('-')))   # 4
for pos in (0, 1, 2):
    code.append(mov(r4, pos))
    code.append(hdmi_str(r4, r3))
code.append(jmp(11))             # 11 停机

# 12-20: 成立, 显示 "YES"
code.append(mov(r3, ord('Y')))   # 12
code.append(mov(r4, 0))
code.append(hdmi_str(r4, r3))
code.append(mov(r3, ord('E')))   # 15
code.append(mov(r4, 1))
code.append(hdmi_str(r4, r3))
code.append(mov(r3, ord('S')))   # 18
code.append(mov(r4, 2))
code.append(hdmi_str(r4, r3))
code.append(jmp(21))             # 21 停机

assert len(code) == 22, len(code)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_yes.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
for i, w in enumerate(code):
    print(f"  {i:2d}: {struct.unpack('>I', w)[0]:08X}")
