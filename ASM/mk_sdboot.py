"""
生成 SD 卡启动测试程序 —— 循环显示 + 延时计数器
能看到 HDMI 动起来，明显区别于默认 Hello World!

指令编码参考 text.isa (大端序 32bit):
  mov rN, imm16      = 0x34000000 | (N<<20) | imm16
  addi ra, rb, imm16 = 0x34000000 | (ra<<20) | (rb<<16) | imm16
  hdmi_str ra, rb    = 0x0B000000 | (ra<<16) | (rb<<8)      ; 注意: a 在 bit16, b 在 bit8
  nop                = 0x00000000
  jmpi addr16        = 0x580F0000 | addr16                  ; 0x580F, 不是 0x5800F
  jnei addr16        = 0x590F0000 | addr16
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):      return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm):return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):   return B32(0x0B000000 | (a << 16) | (b << 8))
def nop():            return B32(0x00000000)
def jmpi(addr):       return B32(0x580F0000 | (addr & 0xFFFF))
def jnei(addr):       return B32(0x590F0000 | (addr & 0xFFFF))
def subi(ra, rb, imm):return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))

# 寄存器别名
zr,r1,r2,r3,r4,r5,r6,r7,r8,r9,r10,r11,r12,r13,sp,flags = range(16)

code = bytearray()

# === 第 0 行: SD CARD BOOT TEST! ===
# 清前 256 字符 (空格)
code += mov(r3, 0x0000)
code += mov(r4, 0x0020)      # ' '
for i in range(32):
    code += hdmi_str(r3, r4)
    code += addi(r3, r3, 1)

# 写 "SD CARD BOOT TEST!" 从 0x00 开始
msg = "SD CARD BOOT TEST!"
code += mov(r3, 0x0000)
for ch in msg:
    code += mov(r6, ord(ch))
    code += hdmi_str(r3, r6)
    code += addi(r3, r3, 1)

# 第 0 行末尾写换行
code += mov(r6, 0x000A)
code += hdmi_str(r3, r6)

# === 第 1 行: 显示 "RUN #" + 循环计数器 ===
# 先清 0x0100~0x01FF
code += mov(r3, 0x0100)
code += mov(r4, 0x0020)
for i in range(32):
    code += hdmi_str(r3, r4)
    code += addi(r3, r3, 1)

# 写固定文本 "RUN #"
code += mov(r3, 0x0100)
for ch in "RUN #":
    code += mov(r6, ord(ch))
    code += hdmi_str(r3, r6)
    code += addi(r3, r3, 1)

# === 循环体 ===
# 初始化计数器 r12=0
code += mov(r12, 0x0030)     # '0'

# loop: 在 0x0105~0x010E 显示 r12 计数
LOOP_START = len(code) // 4

# 写计数器到 HDMI (0x0105)
code += mov(r3, 0x0105)      # 位置
code += hdmi_str(r3, r12)    # 显示计数
code += mov(r3, 0x0106)
code += mov(r6, 0x0020)      # 空格分隔
code += hdmi_str(r3, r6)

# === 延时 (大循环) ===
# r7 = 0x20000 倒计时
code += mov(r7, 0x0000)
code += mov(r8, 0x2000)      # 外层
DLY_START = len(code) // 4
code += addi(r7, r7, 1)
code += jnei(DLY_START)      # 内层: 65536次

# r8 外层减 1
code += mov(r9, 0xFFFF)
code += addi(r8, r8, -1)
code += jnei(DLY_START)

# === 计数器 +1, 循环 ===
# ASCII 0x30='0' ~ 0x39='9', 超过 9 重置
code += mov(r9, 0x003A)      # ':' (='9'+1)
code += addi(r12, r12, 1)    # 计数器+1
# 比较 r12 vs ':'
code += nop()                # cmp 占位 (简化: 无限递增, 溢出回绕)

# 跳回 loop
code += jnei(LOOP_START)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin"
with open(out, "wb") as f:
    f.write(bytes(code))

print(f"✅ 生成: {out}")
print(f"   大小: {len(code)} 字节")
print(f"   指令数: {len(code)//4}")
print(f"   起始 addr: 0x{LOOP_START*4:04X} ({LOOP_START})")
print()
print("=== 内容预览 ===")
print("前 64 字节:", ' '.join(f'{b:02X}' for b in code[:64]))
print()
print("预期 HDMI 显示:")
print("  行0: SD CARD BOOT TEST!")
print("  行1: RUN #0 1 2 3... (不断递增)")
