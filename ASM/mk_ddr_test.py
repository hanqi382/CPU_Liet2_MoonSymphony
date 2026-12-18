"""
生成 DDR3 测试程序 ddr_test.bin  (CPU_Liet2 138K, SD 启动)

镜像布局 (sd_boot_sdio 读 LBA0 起的扇区):
  word 0x000 .. 0x3FF : 主程序 (装进 DPB, 4KB)
  word 0x400 .. 0x40F : 魔术数据 (装进 DDR 物理字 0..3, 用于验证启动期 DDR 写入)
  word 0x410 ..       : DDR 常驻例程 (只能从 DDR 取指才能执行)

屏幕 (顺序写入 + '\n', 由 char_display 重新排版):
  DDR TEST
  RAM:--      DPB 写/读自检
  ROM:--      启动期写入 DDR 的魔术数据回读
  RW :--      运行期 DDR 写 -> 读回
  RUN:--      跳到 DDR 区执行后由那边改写为 OK

内存映射: word 0x000~0x3FF=DPB, 0x400 起=DDR (物理字 = 地址-0x400),
          word 0xF000~0xF00F=sd_mmio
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

TRUE_NOP = B32(0xE0000000)      # Mode=111 -> 所有控制信号为 0, 可安全填充

r0, r1, r2, r3, r4, r5, r6, r7, r8 = 0, 1, 2, 3, 4, 5, 6, 7, 8

DPB_RAM_ADDR  = 0x3E0        # DPB 自检用字 (程序不会执行到这里)
DDR_ROM_ADDR  = 0x400        # 启动期写入 DDR 的魔术数据
DDR_RW_ADDR   = 0x2000       # 运行期 DDR 写测试 (远在镜像之外)
DDR_ROUTINE   = 0x410        # DDR 常驻例程

MAGIC = [0x5AA5, 0x0777, 0x1234, 0x0BAD]

code = bytearray()
labels = {}
jumps = []

def here(name): labels[name] = len(code) // 4

def emit(b): code.extend(b)

def jmp(enc, name):
    off = len(code)
    emit(enc(0))
    jumps.append((off, name))

def putch(pos, ch):
    emit(mov(r3, pos))
    emit(mov(r6, ord(ch) if isinstance(ch, str) else ch))
    emit(hdmi_str(r3, r6))

def putstr_seq(s):
    """从当前位置起顺序写 s (含 '\\n'), 用 r3 做光标"""
    emit(mov(r3, 0))
    for ch in s:
        emit(mov(r6, ord(ch)))
        emit(hdmi_str(r3, r6))
        emit(addi(r3, r3, 1))

def patch_result(pos, ok):
    putch(pos, 'O' if ok else 'N')
    putch(pos + 1, 'K' if ok else 'G')

# ============================================================
# 清屏 + 打印模板
# ============================================================
emit(mov(r3, 0))
emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r3, r6))
emit(addi(r3, r3, 1))
emit(cmpi(r3, 256))
jmp(jnei, "CLR")

putstr_seq("DDR TEST\nRAM:--\nROM:--\nRW :--\nRUN:--\n")

# ============================================================
# 1) DPB 写/读自检
# ============================================================
emit(mov(r1, 0x1234))
emit(store_32(DPB_RAM_ADDR, r1))
emit(load_32(r2, DPB_RAM_ADDR))
emit(cmpi(r2, 0x1234))
jmp(jnei, "RAM_NG")
patch_result(13, True)
jmp(jmpi, "ROM_T")
here("RAM_NG")
patch_result(13, False)

# ============================================================
# 2) 启动期写入 DDR 的内容回读 (验证 boot 把 >4KB 的部分写进 DDR)
# ============================================================
here("ROM_T")
for i, v in enumerate(MAGIC):
    emit(load_32(r8, DDR_ROM_ADDR + 4 * i))
    emit(cmpi(r8, v))
    jmp(jnei, "ROM_NG")
patch_result(20, True)
jmp(jmpi, "RW_T")
here("ROM_NG")
patch_result(20, False)

# ============================================================
# 3) 运行期 DDR 写 -> 读回
# ============================================================
here("RW_T")
vals = [0x1111, 0x2222, 0x3333]
for i, v in enumerate(vals):
    emit(mov(r1, v))
    emit(store_32(DDR_RW_ADDR + 0x100 * i, r1))
for i, v in enumerate(vals):
    emit(load_32(r8, DDR_RW_ADDR + 0x100 * i))
    emit(cmpi(r8, v))
    jmp(jnei, "RW_NG")
patch_result(27, True)
jmp(jmpi, "RUN_T")
here("RW_NG")
patch_result(27, False)

# ============================================================
# 4) 跳到 DDR 区执行 (验证取指 from DDR), 由那边把 RUN 改成 OK
# ============================================================
here("RUN_T")
jmp(jmpi, "DDR_ENTRY")
here("BACK")
emit(nop())
jmp(jmpi, "BACK")

# ============================================================
# 对齐到 word 0x400, 放魔术数据
# ============================================================
assert len(code) <= 0x400 * 4, f"主程序超过 4KB ({(len(code)+3)//4} words)"
while len(code) < 0x400 * 4:
    emit(TRUE_NOP)

for v in MAGIC:
    emit(B32(v))

while len(code) < DDR_ROUTINE * 4:
    emit(TRUE_NOP)

# ============================================================
# DDR 常驻例程 (word 0x410 起)
# ============================================================
assert len(code) == DDR_ROUTINE * 4, f"例程起点错位: {len(code)//4}"
here("DDR_ENTRY")
putch(34, 'O')
putch(35, 'K')
jmp(jmpi, "BACK")

# ---- 回填跳转地址 ----
for off, name in jumps:
    addr = labels[name]
    struct.pack_into(">H", code, off + 2, addr & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\ddr_test.bin"
with open(out, "wb") as f:
    f.write(bytes(code))

print(f"生成: {out}")
print(f"  大小: {len(code)} 字节 ({(len(code)+511)//512} 扇区), 主程序 {0x400} words = 4KB")
print(f"  DDR 例程入口 word 0x{DDR_ROUTINE:X}, BACK word 0x{labels['BACK']:X}")
print()
print("预期屏幕:")
print("  DDR TEST")
print("  RAM:OK      DPB 写读正常")
print("  ROM:OK      boot 已把 0x400 起的部分写进 DDR (4 个字回读一致)")
print("  RW :OK      运行期 DDR 写 0x2000/0x2100/0x2400 后读回一致")
print("  RUN:OK      从 DDR (word 0x410) 取指执行成功")
print()
print("诊断: NG 出现在哪一行就说明那一段坏了; RUN 一直是 '--' 说明 DDR 取指没通")
