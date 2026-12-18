"""
SD 读链路验证探针 —— 计数器会动版 (纯显示, 不碰 load/store)
旧 bitstream 上也能完整跑完, 数字跳动实锤 CPU 在跑 SD 加载的程序。

显示:
  行3 (0x00): "SD CNT=" + 一个数字 (0~9 循环, 每秒左右 +1)
数字在动 = SD 启动读真实工作 (指令从 SD 加载到 RAM 执行)。

延时参数 DLY_OUTER: 越大越慢。先 0x2000, 太快/太慢再调。
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def jei(addr):         return B32(0x510F0000 | (addr & 0xFFFF))
def jnei(addr):        return B32(0x590F0000 | (addr & 0xFFFF))
def jmpi(addr):        return B32(0x580F0000 | (addr & 0xFFFF))

r3,r6,r7,r8,r12 = 3,6,7,8,12
# 注意: 本 CPU 无硬件 flags, jnei 判断 r15 (只被 cmpi 改写),
#       所以每轮循环必须 addi 后紧跟 cmpi, 不能直接 jnei!
DLY_INNER = 0xFFFF     # 内层计数目标 (16位立即数上限), 越大越慢
DLY_OUTER = 0x0080     # 外层次数, 越大越慢

code = bytearray()

# 清屏 256 空格
code += mov(r3, 0)
code += mov(r6, 0x20)
CLR = len(code)//4
code += hdmi_str(r3, r6)
code += addi(r3, r3, 1)
code += cmpi(r3, 256)
code += jnei(CLR)

# 固定文本 "SD CNT=" 在位置 0
code += mov(r3, 0)
for ch in "SD CNT=":
    code += mov(r6, ord(ch))
    code += hdmi_str(r3, r6)
    code += addi(r3, r3, 1)

# 数字初始 '0'
code += mov(r12, 0x30)

LOOP = len(code)//4
# 显示当前数字到位置 7
code += mov(r3, 7)
code += hdmi_str(r3, r12)

# ---- 延时: 内层 r7 计到 DLY_INNER, 外层 r8 计 DLY_OUTER 次 ----
# 每轮必须 cmpi 再 jnei (jnei 读 r15, 只被 cmpi 改写)
code += mov(r8, DLY_OUTER)
OUTER = len(code)//4
code += mov(r7, 0)
INNER = len(code)//4
code += addi(r7, r7, 1)
code += cmpi(r7, DLY_INNER)
code += jnei(INNER)        # r7 != DLY_INNER → 继续内层
code += subi(r8, r8, 1)    # 必须 subi! 立即数零扩展, addi -1 ≠ 减1
code += cmpi(r8, 0)
code += jnei(OUTER)        # r8 != 0 → 重新内层

# ---- 数字 +1, 到 ':'(0x3A) 则回绕到 '0' ----
code += addi(r12, r12, 1)
code += cmpi(r12, 0x3A)
code += jnei(LOOP)         # 没到 ':' → 回 LOOP 显示新数字
# 到了 ':': 重置
code += mov(r12, 0x30)
code += jmpi(LOOP)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sd_probe.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
with open(r"f:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin", "wb") as f:
    f.write(bytes(code))

print(f"生成: {out}  ({len(code)} 字节, {len(code)//4} 条指令)")
print(f"已覆盖 sdboot.bin, 管理员运行: python sd_flash.py")
print(f"预期: 行3 = 'SD CNT=' 后面数字 0,1,2...9,0,1... 循环跳动")
print(f"延时参数 DLY_OUTER = 0x{DLY_OUTER:X} (太快就加大, 太慢就减小)")
