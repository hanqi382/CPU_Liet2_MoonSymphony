"""
生成 SD 卡运行时读写测试程序 sd_rw_test.bin
分阶段诊断: 屏幕显示字母标记定位卡在哪一步
  行3 (0x00): "SD RW TEST" + 阶段标记 A B C D E F
  行4 (0x40): 读扇区0 的前16字节
  行5 (0x80): 写扇区8 后读回的前16字节 (应为 "HELLO SD WRITE!")

内存映射 (sd_mmio):
  0xF000 STATUS/CMD  读: bit0 busy bit1 done bit2 error bit3 card_ok ; 写: 1=读 2=写
  0xF004 LBA (32bit)
  0xF008 BUF_IDX
  0xF00C BUF_DATA (字节, 访问自增)
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def load_8(d, adr):    return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def store_8(adr, v):   return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def jei(addr):         return B32(0x510F0000 | (addr & 0xFFFF))
def jnei(addr):        return B32(0x590F0000 | (addr & 0xFFFF))
def jmpi(addr):        return B32(0x580F0000 | (addr & 0xFFFF))
def nop():             return B32(0x00000000)

zr,r1,r2,r3,r4,r5,r6,r7,r8,r9 = 0,1,2,3,4,5,6,7,8,9

ADDR_STAT = 0xF000
ADDR_LBA  = 0xF004
ADDR_IDX  = 0xF008
ADDR_DATA = 0xF00C

def putchar(pos, ch):
    """在 HDMI 位置 pos 显示字符 ch"""
    out = bytearray()
    out += mov(r3, pos)
    out += mov(r6, ord(ch) if isinstance(ch, str) else ch)
    out += hdmi_str(r3, r6)
    return bytes(out)

def putstr(pos, s):
    out = bytearray()
    out += mov(r3, pos)
    for ch in s:
        out += mov(r6, ord(ch))
        out += hdmi_str(r3, r6)
        out += addi(r3, r3, 1)
    return bytes(out)

code = bytearray()

# ===== 清屏: 写 256 个空格 =====
code += mov(r3, 0)
code += mov(r6, 0x20)           # ' '
CLR = len(code)//4
code += hdmi_str(r3, r6)
code += addi(r3, r3, 1)
code += cmpi(r3, 256)
code += jnei(CLR)               # r3 != 256 继续清

# ===== 标题 "SD RW TEST:" 位置 0 =====
code += putstr(0, "SD RW TEST:")

# 标记 A = 程序启动
code += putchar(12, 'A')

# ============================================================
# 阶段1: 读扇区 0, 显示前 16 字节到 0x40 (行4)
# ============================================================
code += mov(r1, 0)
code += store_32(ADDR_LBA, r1)     # LBA = 0
code += mov(r1, 1)
code += store_32(ADDR_STAT, r1)    # cmd = 读

code += putchar(13, 'B')           # B = 读命令已发

# 轮询 done (bit1)
POLL1 = len(code)//4
code += load_32(r2, ADDR_STAT)
code += andi(r2, r2, 2)
code += cmpi(r2, 0)
code += jei(POLL1)                 # done==0 (r2==0) → 继续等

code += putchar(14, 'C')           # C = 读完成

# 读 16 字节显示到 0x40
code += mov(r3, 0x40)
code += mov(r1, 0)
code += store_32(ADDR_IDX, r1)     # idx = 0
code += mov(r5, 16)
RD1 = len(code)//4
code += load_8(r6, ADDR_DATA)
code += hdmi_str(r3, r6)
code += addi(r3, r3, 1)
code += subi(r5, r5, 1)
code += cmpi(r5, 0)
code += jnei(RD1)

# ============================================================
# 阶段2: 写 "HELLO SD WRITE!" (16字节) 到扇区 8
# ============================================================
code += putchar(15, 'D')           # D = 准备写缓冲

# 填缓冲前 16 字节 (idx=0 开始, store_8 自增)
code += mov(r1, 0)
code += store_32(ADDR_IDX, r1)
for ch in "HELLO SD WRITE!":
    code += mov(r6, ord(ch))
    code += store_8(ADDR_DATA, r6)

# 写命令
code += mov(r1, 8)
code += store_32(ADDR_LBA, r1)     # LBA = 8
code += mov(r1, 2)
code += store_32(ADDR_STAT, r1)    # cmd = 写

code += putchar(16, 'E')           # E = 写命令已发

# 轮询 done
POLL2 = len(code)//4
code += load_32(r2, ADDR_STAT)
code += andi(r2, r2, 2)
code += cmpi(r2, 0)
code += jei(POLL2)

# 检查 error (bit2)
code += load_32(r2, ADDR_STAT)
code += andi(r2, r2, 4)
code += cmpi(r2, 0)
# 错误块 = putchar X(3) + nop(1) + jmpi(1) = 5 条, 从 jei 下一条算起
NOERR = len(code)//4 + 1 + 5      # error==0 → 跳过整个错误块, 落到 F
code += jei(NOERR)
# 有错误: 显示 X 然后停机
code += putchar(17, 'X')
HALT_X = len(code)//4
code += nop()
code += jmpi(HALT_X)

code += putchar(17, 'F')           # F = 写成功无错

# ============================================================
# 阶段3: 读回扇区 8, 显示前 16 字节到 0x80 (行5)
# ============================================================
code += mov(r1, 8)
code += store_32(ADDR_LBA, r1)
code += mov(r1, 1)
code += store_32(ADDR_STAT, r1)    # cmd = 读

POLL3 = len(code)//4
code += load_32(r2, ADDR_STAT)
code += andi(r2, r2, 2)
code += cmpi(r2, 0)
code += jei(POLL3)

code += mov(r3, 0x80)
code += mov(r1, 0)
code += store_32(ADDR_IDX, r1)
code += mov(r5, 16)
RD2 = len(code)//4
code += load_8(r6, ADDR_DATA)
code += hdmi_str(r3, r6)
code += addi(r3, r3, 1)
code += subi(r5, r5, 1)
code += cmpi(r5, 0)
code += jnei(RD2)

# 停机
HALT = len(code)//4
code += nop()
code += jmpi(HALT)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sd_rw_test.bin"
with open(out, "wb") as f:
    f.write(bytes(code))

# 同时覆盖 sdboot.bin, 这样 sd_flash.py 不用改就能刷
out2 = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin"
with open(out2, "wb") as f:
    f.write(bytes(code))

print(f"生成: {out}")
print(f"  大小: {len(code)} 字节 ({len(code)//4} 条指令)")
print()
print("预期屏幕显示:")
print("  行3: SD RW TEST: A B C D E F  (全到F=读写都成功)")
print("  行4: 扇区0 前16字节 (启动程序的前16字节, 应为乱码/可打印字符)")
print("  行5: HELLO SD WRITE!  (写后读回, 证明写成功)")
print()
print("诊断: 若停在某个字母:")
print("  A→B 间: store_32 不通")
print("  B→C 间: 读命令未完成 (SD 读问题)")
print("  C 后无行4数据: load_8 不通")
print("  D→E 间: 写命令未发出")
print("  E→F 间: 写未完成 (SD 写问题); 出现 X = 写返回 error")
