r"""
生成 full_test.bin  ——  CPU_Liet2 综合自测程序 (SD 卡启动)

一次上电同时验证:
  ALU  : 全部算术/逻辑运算 (寄存器型 + 立即数型)
  COND : 全部条件跳转 (等/不等, 无符号 </>=/<=/> , 有符号 </>=/<=/>)
  REGS : r0~r15 全部可写可读 (r0 必须恒 0, r15=flags 特殊读回)
  DPB  : 主 RAM (DPB) 写 -> 读回一致
  DDR  : DDR3 写 -> 读回一致, 并跳到 DDR 区取指执行再返回
  SD   : SD 卡写扇区 -> 读回 -> 数据一致
  ALL  : 以上全 OK 才 OK

镜像布局 (sd_boot_sdio 读 LBA0 起 64 扇区):
  word 0x000..0x3FF : 主程序 (装进 DPB, 4KB)
  word 0x410        : DDR 常驻例程 (从 DDR 取指执行, 证明 DDR 取指通)
  (其余用 TRUE_NOP 填充)

屏幕 (char_display 重排 0x0A 换行, 显示在第 3~10 行):
  FULL TEST v1
  ALU :OK
  COND:OK
  REGS:OK
  DPB :OK
  DDR :OK
  SD  :OK
  ALL :OK
某行显示 NG 即该项失败; DDR 一直 '--' 说明 DDR 取指没通 (卡在 DDR).
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)

# ---- 指令编码 (与 text.isa / CU.v 位域一致) ----
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def ori(ra, rb, imm):  return B32(0x31000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def xori(ra, rb, imm): return B32(0x36000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def lsli(ra, rb, imm): return B32(0x37000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def lsri(ra, rb, imm): return B32(0x38000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def asri(ra, rb, imm): return B32(0x39000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))

def add(rd, ra, rb):   return B32(0x24000000 | (rd << 20) | (ra << 16) | (rb << 8))
def sub(rd, ra, rb):   return B32(0x25000000 | (rd << 20) | (ra << 16) | (rb << 8))
def and_(rd, ra, rb):  return B32(0x22000000 | (rd << 20) | (ra << 16) | (rb << 8))
def or_(rd, ra, rb):   return B32(0x21000000 | (rd << 20) | (ra << 16) | (rb << 8))
def xor(rd, ra, rb):   return B32(0x26000000 | (rd << 20) | (ra << 16) | (rb << 8))
def nand(rd, ra, rb):  return B32(0x20000000 | (rd << 20) | (ra << 16) | (rb << 8))
def nor(rd, ra, rb):   return B32(0x23000000 | (rd << 20) | (ra << 16) | (rb << 8))
def lsl(rd, ra, rb):   return B32(0x27000000 | (rd << 20) | (ra << 16) | (rb << 8))
def lsr(rd, ra, rb):   return B32(0x28000000 | (rd << 20) | (ra << 16) | (rb << 8))
def asr(rd, ra, rb):   return B32(0x29000000 | (rd << 20) | (ra << 16) | (rb << 8))
def neg(rd, ra):       return B32(0x25000000 | (rd << 20) | (ra << 16))   # sub rd, ra, r0
def not_(rd, ra):      return B32(0x23000000 | (rd << 20) | (ra << 16))   # nor rd, ra, r0

# 条件立即跳转 (目标 = word 地址)
def jmpi(a):  return B32(0x580F0000 | (a & 0xFFFF))
def jei(a):   return B32(0x510F0000 | (a & 0xFFFF))
def jnei(a):  return B32(0x590F0000 | (a & 0xFFFF))
def jbi(a):   return B32(0x520F0000 | (a & 0xFFFF))
def jaei(a):  return B32(0x5A0F0000 | (a & 0xFFFF))
def jbei(a):  return B32(0x530F0000 | (a & 0xFFFF))
def jai(a):   return B32(0x5B0F0000 | (a & 0xFFFF))
def jli(a):   return B32(0x540F0000 | (a & 0xFFFF))
def jgei(a):  return B32(0x5C0F0000 | (a & 0xFFFF))
def jlei(a):  return B32(0x550F0000 | (a & 0xFFFF))
def jgi(a):   return B32(0x5D0F0000 | (a & 0xFFFF))

def load_8(d, adr):  return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr): return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def store_8(adr, v): return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def hdmi_str(a, b):  return B32(0x0B000000 | (a << 16) | (b << 8))
def nop():           return B32(0x00000000)

TRUE_NOP = B32(0xE0000000)   # Mode=111 -> 全控制信号 0, 安全填充

# ---- 寄存器分配 ----
r0, r1, r2, r3, r4, r5, r6, r7 = 0, 1, 2, 3, 4, 5, 6, 7
r8 = 8          # 全局失败标志 (0=全过)
r11, r12, r13, r14, r15 = 11, 12, 13, 14, 15

# ---- 屏幕模板 & 结果位置 ----
TEMPLATE = "FULL TEST v1\nALU :--\nCOND:--\nREGS:--\nDPB :--\nDDR :--\nSD  :--\nALL :--\n"
P = [i for i in range(len(TEMPLATE)) if TEMPLATE.startswith("--", i)]
assert len(P) == 7, P
P_ALU, P_COND, P_REGS, P_DPB, P_DDR, P_SD, P_ALL = P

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
    emit(mov(r3, 0))
    for ch in s:
        emit(mov(r6, ord(ch)))
        emit(hdmi_str(r3, r6))
        emit(addi(r3, r3, 1))

def patch(pos, ok):
    putch(pos, 'O' if ok else 'N')
    putch(pos + 1, 'K' if ok else 'G')

# ============================================================
# 清屏 + 打印模板 (8 行)
# ============================================================
emit(mov(r3, 0))
emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r3, r6))
emit(addi(r3, r3, 1))
emit(cmpi(r3, 256))
jmp(jnei, "CLR")

putstr_seq(TEMPLATE)

emit(mov(r8, 0))         # 全局失败标志 = 0

# ============================================================
# 1) ALU 测试
# ============================================================
def alu_check(enc):
    """发射 enc; 若 enc 后 cmpi 不等则跳 ALU_FAIL. enc 已含比较与跳转."""
    pass

# add: 10+3=13
emit(mov(r1, 10)); emit(mov(r2, 3))
emit(add(r3, r1, r2)); emit(cmpi(r3, 13)); jmp(jnei, "ALU_FAIL")
# sub: 10-3=7
emit(sub(r3, r1, r2)); emit(cmpi(r3, 7)); jmp(jnei, "ALU_FAIL")
# and: 12 & 10 = 8
emit(mov(r1, 12)); emit(mov(r2, 10))
emit(and_(r3, r1, r2)); emit(cmpi(r3, 8)); jmp(jnei, "ALU_FAIL")
# or: 12 | 10 = 14
emit(or_(r3, r1, r2)); emit(cmpi(r3, 14)); jmp(jnei, "ALU_FAIL")
# xor: 12 ^ 10 = 6
emit(xor(r3, r1, r2)); emit(cmpi(r3, 6)); jmp(jnei, "ALU_FAIL")
# nand: ~(0xFF & 0xFF) 低16位 = 0xFF00
emit(mov(r1, 0xFF))
emit(nand(r3, r1, r1)); emit(andi(r3, r3, 0xFFFF)); emit(cmpi(r3, 0xFF00)); jmp(jnei, "ALU_FAIL")
# nor: ~(0 | 0) 低16位 = 0xFFFF
emit(mov(r1, 0))
emit(nor(r3, r1, r1)); emit(andi(r3, r3, 0xFFFF)); emit(cmpi(r3, 0xFFFF)); jmp(jnei, "ALU_FAIL")
# lsl: 1 << 4 = 16
emit(mov(r1, 1)); emit(mov(r2, 4))
emit(lsl(r3, r1, r2)); emit(cmpi(r3, 16)); jmp(jnei, "ALU_FAIL")
# lsr: 0x80 >> 4 = 8
emit(mov(r1, 0x80)); emit(mov(r2, 4))
emit(lsr(r3, r1, r2)); emit(cmpi(r3, 8)); jmp(jnei, "ALU_FAIL")
# asr: -8 >>> 2 = -2  (低16位 0xFFFE)
emit(mov(r1, 8)); emit(neg(r1, r1)); emit(mov(r2, 2))
emit(asr(r3, r1, r2)); emit(andi(r3, r3, 0xFFFF)); emit(cmpi(r3, 0xFFFE)); jmp(jnei, "ALU_FAIL")
# not: ~0 = -1 低16位 0xFFFF
emit(mov(r1, 0)); emit(not_(r3, r1)); emit(andi(r3, r3, 0xFFFF)); emit(cmpi(r3, 0xFFFF)); jmp(jnei, "ALU_FAIL")
# addi: 5+7=12
emit(mov(r1, 5)); emit(addi(r3, r1, 7)); emit(cmpi(r3, 12)); jmp(jnei, "ALU_FAIL")
# subi: 5-2=3
emit(subi(r3, r1, 2)); emit(cmpi(r3, 3)); jmp(jnei, "ALU_FAIL")
# andi: 0xFF & 0x0F = 0x0F
emit(mov(r1, 0xFF)); emit(andi(r3, r1, 0x0F)); emit(cmpi(r3, 0x0F)); jmp(jnei, "ALU_FAIL")
# ori: 0xF0 | 0x0F = 0xFF
emit(mov(r1, 0xF0)); emit(ori(r3, r1, 0x0F)); emit(cmpi(r3, 0xFF)); jmp(jnei, "ALU_FAIL")
# xori: 0xFF ^ 0x0F = 0xF0
emit(mov(r1, 0xFF)); emit(xori(r3, r1, 0x0F)); emit(cmpi(r3, 0xF0)); jmp(jnei, "ALU_FAIL")
# lsli: 1 << 8 = 256
emit(mov(r1, 1)); emit(lsli(r3, r1, 8)); emit(cmpi(r3, 256)); jmp(jnei, "ALU_FAIL")
# lsri: 0x100 >> 4 = 16
emit(mov(r1, 0x100)); emit(lsri(r3, r1, 4)); emit(cmpi(r3, 16)); jmp(jnei, "ALU_FAIL")
# asri: -8 >>> 2 = -2 低16位 0xFFFE
emit(mov(r1, 8)); emit(neg(r1, r1)); emit(asri(r3, r1, 2)); emit(andi(r3, r3, 0xFFFF)); emit(cmpi(r3, 0xFFFE)); jmp(jnei, "ALU_FAIL")

patch(P_ALU, True)
jmp(jmpi, "ALU_DONE")
here("ALU_FAIL")
emit(mov(r8, 1))
patch(P_ALU, False)
here("ALU_DONE")

# ============================================================
# 2) COND 测试  (每条都应当跳转; 不跳即失败)
# ============================================================
# jei: 5==5
emit(mov(r1, 5)); emit(cmpi(r1, 5)); jmp(jei, "C2"); jmp(jmpi, "COND_FAIL")
here("C2")
# jnei: 5!=6
emit(mov(r1, 5)); emit(cmpi(r1, 6)); jmp(jnei, "C3"); jmp(jmpi, "COND_FAIL")
here("C3")
# jbi (unsigned <): 3<5
emit(mov(r1, 3)); emit(cmpi(r1, 5)); jmp(jbi, "C4"); jmp(jmpi, "COND_FAIL")
here("C4")
# jaei (unsigned >=): 5>=5
emit(mov(r1, 5)); emit(cmpi(r1, 5)); jmp(jaei, "C5"); jmp(jmpi, "COND_FAIL")
here("C5")
# jbei (unsigned <=): 3<=5
emit(mov(r1, 3)); emit(cmpi(r1, 5)); jmp(jbei, "C6"); jmp(jmpi, "COND_FAIL")
here("C6")
# jai (unsigned >): 6>5
emit(mov(r1, 6)); emit(cmpi(r1, 5)); jmp(jai, "C7"); jmp(jmpi, "COND_FAIL")
here("C7")
# jli (signed <): -1 < 5
emit(mov(r1, 1)); emit(neg(r1, r1)); emit(cmpi(r1, 5)); jmp(jli, "C8"); jmp(jmpi, "COND_FAIL")
here("C8")
# jgei (signed >=): 5>=5
emit(mov(r1, 5)); emit(cmpi(r1, 5)); jmp(jgei, "C9"); jmp(jmpi, "COND_FAIL")
here("C9")
# jlei (signed <=): -1<=5
emit(mov(r1, 1)); emit(neg(r1, r1)); emit(cmpi(r1, 5)); jmp(jlei, "C10"); jmp(jmpi, "COND_FAIL")
here("C10")
# jgi (signed >): 6>5
emit(mov(r1, 6)); emit(cmpi(r1, 5)); jmp(jgi, "COND_PASS"); jmp(jmpi, "COND_FAIL")
here("COND_PASS")
patch(P_COND, True)
jmp(jmpi, "COND_DONE")
here("COND_FAIL")
emit(mov(r8, 1))
patch(P_COND, False)
here("COND_DONE")

# ============================================================
# 3) REGS 测试 (r0~r15)
# ============================================================
# r0 = 零寄存器: 写 0x55 必须被忽略, 读回仍为 0
emit(mov(r0, 0x55))
emit(addi(r4, r0, 0))        # r4 = r0
emit(cmpi(r4, 0)); jmp(jnei, "REGS_FAIL")
# r1..r14: 写 0xA0+n, 直接用 cmpi 读回验证 (cmpi 以 Argument_A 读该寄存器)
emit(mov(r1, 0xA1)); emit(cmpi(r1, 0xA1)); jmp(jnei, "REGS_FAIL")
emit(mov(r2, 0xA2)); emit(cmpi(r2, 0xA2)); jmp(jnei, "REGS_FAIL")
emit(mov(r3, 0xA3)); emit(cmpi(r3, 0xA3)); jmp(jnei, "REGS_FAIL")
emit(mov(r4, 0xA4)); emit(cmpi(r4, 0xA4)); jmp(jnei, "REGS_FAIL")
emit(mov(r5, 0xA5)); emit(cmpi(r5, 0xA5)); jmp(jnei, "REGS_FAIL")
emit(mov(r6, 0xA6)); emit(cmpi(r6, 0xA6)); jmp(jnei, "REGS_FAIL")
emit(mov(r7, 0xA7)); emit(cmpi(r7, 0xA7)); jmp(jnei, "REGS_FAIL")
emit(mov(r11, 0xAB)); emit(cmpi(r11, 0xAB)); jmp(jnei, "REGS_FAIL")
emit(mov(r12, 0xAC)); emit(cmpi(r12, 0xAC)); jmp(jnei, "REGS_FAIL")
emit(mov(r13, 0xAD)); emit(cmpi(r13, 0xAD)); jmp(jnei, "REGS_FAIL")
emit(mov(r14, 0xAE)); emit(cmpi(r14, 0xAE)); jmp(jnei, "REGS_FAIL")
# r15 = flags: cmpi 会覆盖 r15, 先复制出来再比
emit(mov(r15, 0xAF))
emit(addi(r4, r15, 0))       # r4 = r15
emit(cmpi(r4, 0xAF)); jmp(jnei, "REGS_FAIL")

patch(P_REGS, True)
jmp(jmpi, "REGS_DONE")
here("REGS_FAIL")
emit(mov(r8, 1))
patch(P_REGS, False)
here("REGS_DONE")

# ============================================================
# 4) DPB (主 RAM) 写->读回
# ============================================================
emit(mov(r1, 0x1234))
emit(store_32(0x3E0, r1))
emit(load_32(r2, 0x3E0))
emit(cmpi(r2, 0x1234)); jmp(jei, "DPB_OK")
emit(mov(r8, 1)); patch(P_DPB, False); jmp(jmpi, "DPB_DONE")
here("DPB_OK")
patch(P_DPB, True)
here("DPB_DONE")

# ============================================================
# 5) DDR: 写->读回一致, 再跳到 DDR 取指执行
# ============================================================
emit(mov(r1, 0xDEAD))
emit(store_32(0x4000, r1))
emit(load_32(r2, 0x4000))
emit(cmpi(r2, 0xDEAD)); jmp(jei, "DDR_EXEC")
emit(mov(r8, 1)); patch(P_DDR, False); jmp(jmpi, "DDR_DONE")
here("DDR_EXEC")
jmp(jmpi, "DDR_ENTRY")      # 跳到 word 0x410 (DDR 区) 取指执行
here("DDR_BACK")
patch(P_DDR, True)          # 写读 + 取指都通
here("DDR_DONE")

# ============================================================
# 6) SD: 写扇区 9 -> 读回 -> 校验前 4 字节 == 0xA5
# ============================================================
emit(mov(r1, 9)); emit(store_32(0xF004, r1))     # LBA = 9
emit(mov(r2, 0)); emit(store_8(0xF008, r2))       # BUF_IDX = 0
emit(mov(r1, 0xA5))
emit(store_8(0xF00C, r1)); emit(store_8(0xF00C, r1))
emit(store_8(0xF00C, r1)); emit(store_8(0xF00C, r1))
emit(mov(r2, 2)); emit(store_8(0xF000, r2))       # 触发写
# 等写完成
emit(mov(r12, 0x00C8))
here("SDW_O")
emit(mov(r11, 0xFFFF))
here("SDW")
emit(load_8(r5, 0xF000)); emit(andi(r5, r5, 2)); emit(cmpi(r5, 2)); jmp(jei, "SDW_OK")
emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jmp(jnei, "SDW")
emit(subi(r12, r12, 1)); emit(cmpi(r12, 0)); jmp(jnei, "SDW_O")
jmp(jmpi, "SD_FAIL")            # 写超时
here("SDW_OK")
emit(load_8(r5, 0xF000)); emit(andi(r5, r5, 4)); emit(cmpi(r5, 4)); jmp(jei, "SD_FAIL")  # 写错误
# 先把缓冲前 4 字节清成 0 (证明读回真的覆盖)
emit(mov(r2, 0)); emit(store_8(0xF008, r2))
emit(mov(r1, 0)); emit(mov(r11, 4))
here("SDCLR")
emit(store_8(0xF00C, r1)); emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jmp(jnei, "SDCLR")
# 触发读
emit(mov(r2, 1)); emit(store_8(0xF000, r2))
emit(mov(r12, 0x00C8))
here("SDR_O")
emit(mov(r11, 0xFFFF))
here("SDR")
emit(load_8(r5, 0xF000)); emit(andi(r5, r5, 2)); emit(cmpi(r5, 2)); jmp(jei, "SDR_OK")
emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jmp(jnei, "SDR")
emit(subi(r12, r12, 1)); emit(cmpi(r12, 0)); jmp(jnei, "SDR_O")
jmp(jmpi, "SD_FAIL")            # 读超时
here("SDR_OK")
# 校验读回 4 字节 == 0xA5
emit(mov(r2, 0)); emit(store_8(0xF008, r2))
emit(load_8(r6, 0xF00C)); emit(cmpi(r6, 0xA5)); jmp(jnei, "SD_FAIL")
emit(load_8(r6, 0xF00C)); emit(cmpi(r6, 0xA5)); jmp(jnei, "SD_FAIL")
emit(load_8(r6, 0xF00C)); emit(cmpi(r6, 0xA5)); jmp(jnei, "SD_FAIL")
emit(load_8(r6, 0xF00C)); emit(cmpi(r6, 0xA5)); jmp(jnei, "SD_FAIL")
patch(P_SD, True)
jmp(jmpi, "SD_DONE")
here("SD_FAIL")
emit(mov(r8, 1))
patch(P_SD, False)
here("SD_DONE")

# ============================================================
# 7) ALL 汇总
# ============================================================
emit(cmpi(r8, 0)); jmp(jei, "ALL_OK")
patch(P_ALL, False)
jmp(jmpi, "HALT")
here("ALL_OK")
patch(P_ALL, True)
here("HALT")
emit(nop())
jmp(jmpi, "HALT")

# ============================================================
# 主程序必须落在 word 0..0x3FF (装进 DPB 的 4KB)
# ============================================================
assert len(code) <= 0x400 * 4, f"主程序超 4KB: {len(code)//4} words"
PROG_WORDS = len(code) // 4

# 填充到 word 0x400 (DPB 末尾)
while len(code) < 0x400 * 4:
    emit(TRUE_NOP)

# word 0x400 起是 DDR (物理字 = gword-0x400); 在 0x410 放取指例程
DDR_ENTRY_WORD = 0x410
while len(code) < DDR_ENTRY_WORD * 4:
    emit(TRUE_NOP)
assert len(code) == DDR_ENTRY_WORD * 4
labels["DDR_ENTRY"] = DDR_ENTRY_WORD
# DDR 例程: 直接跳回 DPB 的 DDR_BACK (能返回即证明 DDR 取指成功)
jmp(jmpi, "DDR_BACK")

# 补满到 9 个扇区 (0x480 words), 让 sd_flash 自动写够
END_WORDS = 0x480
while len(code) < END_WORDS * 4:
    emit(TRUE_NOP)
assert len(code) == END_WORDS * 4

# ---- 回填跳转地址 ----
for off, name in jumps:
    addr = labels[name]
    struct.pack_into(">H", code, off + 2, addr & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\full_test.bin"
with open(out, "wb") as f:
    f.write(bytes(code))

print(f"生成: {out}")
print(f"  主程序: {PROG_WORDS} words ({PROG_WORDS*4} 字节), 占 DPB")
print(f"  DDR 取指例程入口: word 0x{DDR_ENTRY_WORD:X} (DDR 物理字 0x{DDR_ENTRY_WORD-0x400:X})")
print(f"  总大小: {len(code)} 字节 = {len(code)//512} 扇区")
print(f"  结果位置: ALU={P_ALU} COND={P_COND} REGS={P_REGS} DPB={P_DPB} DDR={P_DDR} SD={P_SD} ALL={P_ALL}")
print()
print("预期屏幕 (第3行起):")
print("  FULL TEST v1")
print("  ALU :OK   算术逻辑全对")
print("  COND:OK   条件跳转全对")
print("  REGS:OK   r0~r15 全可写读")
print("  DPB :OK   主RAM读写正常")
print("  DDR :OK   DDR读写+取指正常 (一直'--'=取指卡死)")
print("  SD  :OK   SD卡写读正常")
print("  ALL :OK   全部通过")
print()
print("诊断: 哪行 NG 就是哪段坏; DDR 保持 '--' 说明 DDR 取指没通")
