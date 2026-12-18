r"""
生成 sd_ddr_test.bin —— DDR + SD 测试, 全程使用 COND 新模式 (直接比较)

COND 新模式 (Q0[1]=1, 用 cpumode 0,2 打开):
  跳转条件 = rArgument_A <cond> rArgument_B     (不依赖 r15 标志位)
  跳转目标 = Immediate 字段 (16 位字地址, 组合路径, 无流水延迟)
  一条指令完成条件跳转, 不需要先把目标地址装进寄存器.

指令编码 (Mode=010, Is_Imm=1):
  byte[31:24] = 0101_xxxx, xxxx = 条件码
    0=je 1=jne 2=jb 3=jbe 4=ja 5=jae 8=jmp(无条件)
  word = ((0x50|cond)<<24) | (rA<<16) | (rB<<8) | 目标地址

寄存器:
  r0=0  r1=计数器(0..999)  r2=100  r3=10  r4=256  r5=2  r13=1000
  r6=字符/状态  r7=十进制输入  r8/r9/r10=百/十/个
  r11=轮询内/延时期内  r12=轮询外/延时外  r14=屏幕光标
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):        return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm):  return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm):  return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm):  return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def store_8(adr, v):    return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):   return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def load_8(d, adr):     return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):    return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def hdmi_str(a, b):     return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm): return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))
def jmpword(cond, ra, rd):
    """直接比较模式跳转指令: 目标地址回填到低16位, 第二操作数在 Destination 字段"""
    return B32(((0x50 | cond) << 24) | ((rd & 0xF) << 20) | ((ra & 0xF) << 16))

JE, JNE, JB, JBE, JA, JAE, JMP = 1, 9, 2, 3, 11, 10, 8

TPL = "SD+DDR TEST\nDDR:000\nSD :000\n"
POS = [i for i in range(len(TPL)) if TPL.startswith("000", i)]
assert len(POS) == 2, POS
P_DDR, P_SD = POS

code = bytearray()
labels, jumps = {}, []
def here(n): labels[n] = len(code)//4
def emit(b): code.extend(b)

def jump(cond, ra, rb, name):
    off = len(code); emit(jmpword(cond, ra, rb)); jumps.append((off, name))

def putstr_seq(s):
    emit(mov(14, 0))
    for ch in s:
        emit(mov(6, ord(ch))); emit(hdmi_str(14, 6)); emit(addi(14, 14, 1))

def show3(base):
    emit(mov(14, base))
    emit(hdmi_str(14, 8)); emit(addi(14, 14, 1))
    emit(hdmi_str(14, 9)); emit(addi(14, 14, 1))
    emit(hdmi_str(14, 10))

_seq = [0]
def uniq(p):
    _seq[0] += 1; return f"{p}{_seq[0]}"

def bin2dec():
    """r7(0..999) -> r8/r9/r10 ASCII, 用 jb r7, r100 / r10"""
    h, t = uniq("H"), uniq("T")
    emit(mov(8, 0x30))
    here(h); jump(JB, 7, 2, h + "d")          # r7 < 100 -> 结束
    emit(subi(7, 7, 100)); emit(addi(8, 8, 1)); jump(JMP, 0, 0, h)
    here(h + "d")
    emit(mov(9, 0x30))
    here(t); jump(JB, 7, 3, t + "d")          # r7 < 10 -> 结束
    emit(subi(7, 7, 10)); emit(addi(9, 9, 1)); jump(JMP, 0, 0, t)
    here(t + "d")
    emit(addi(10, 7, 0x30))

def sd_poll(ok, tmo):
    """等 0xF000 的 bit1(done): je r6, r2(常量2)"""
    o = uniq("P")
    emit(mov(12, 0x00C8))
    here(o); emit(mov(11, 0xFFFF))
    here(o + "i")
    emit(load_8(6, 0xF000)); emit(andi(6, 6, 2))
    jump(JE, 6, 5, ok)
    emit(subi(11, 11, 1)); jump(JNE, 11, 0, o + "i")
    emit(subi(12, 12, 1)); jump(JNE, 12, 0, o)
    jump(JMP, 0, 0, tmo)

# ============================================================
emit(mov(2, 100))
emit(mov(3, 10))
emit(mov(4, 256))
emit(mov(5, 2))
emit(mov(13, 1000))
emit(cpumode(0, 0x0002))          # Q0[1]=1 -> COND 直接比较模式

# ---- 清屏: jne r14, r4(256) ----
emit(mov(14, 0)); emit(mov(6, 0x20))
here("CLR")
emit(hdmi_str(14, 6)); emit(addi(14, 14, 1))
jump(JNE, 14, 4, "CLR")

putstr_seq(TPL)
emit(mov(1, 0))

here("LOOP")

# ============ SD: 先读扇区10 ============
emit(mov(6, 10)); emit(store_32(0xF004, 6))       # LBA = 10
emit(mov(6, 1));  emit(store_8(0xF000, 6))        # 触发读
sd_poll("ROK", "TMO")
here("ROK")
emit(mov(6, 0)); emit(store_8(0xF008, 6))         # BUF_IDX = 0
emit(load_8(8, 0xF00C)); emit(load_8(9, 0xF00C)); emit(load_8(10, 0xF00C))
show3(P_SD)
jump(JMP, 0, 0, "SDD")
here("TMO")
emit(mov(8, 0x54)); emit(mov(9, 0x4D)); emit(mov(10, 0x4F)); show3(P_SD)  # "TMO"
here("SDD")

# ============ DDR: 写 r1 -> 0x4000, 读回显示 ============
emit(store_32(0x4000, 1))
emit(load_32(7, 0x4000)); bin2dec(); show3(P_DDR)

# ============ 计数器 +1, 到 1000 归零 ============
emit(addi(1, 1, 1))
sk = uniq("S")
jump(JB, 1, 13, sk)                # r1 < 1000 -> 跳过归零
emit(mov(1, 0))
here(sk)

# ============ SD: 写回扇区10 ============
emit(mov(6, 10)); emit(store_32(0xF004, 6))       # LBA = 10
emit(mov(6, 0));  emit(store_8(0xF008, 6))        # BUF_IDX = 0
emit(addi(7, 1, 0)); bin2dec()
emit(store_8(0xF00C, 8)); emit(store_8(0xF00C, 9)); emit(store_8(0xF00C, 10))
emit(mov(6, 2)); emit(store_8(0xF000, 6))         # 触发写
sd_poll("WOK", "WTMO")
here("WOK")
jump(JMP, 0, 0, "CONT")
here("WTMO")
emit(mov(8, 0x57)); emit(mov(9, 0x45)); emit(mov(10, 0x21)); show3(P_SD)  # "WE!"
here("CONT")

# ============ 延时 ~1s ============
emit(mov(12, 0x0100))
here("DYO"); emit(mov(11, 0xFFFF))
here("DYI")
emit(subi(11, 11, 1)); jump(JNE, 11, 0, "DYI")
emit(subi(12, 12, 1)); jump(JNE, 12, 0, "DYO")

jump(JMP, 0, 0, "LOOP")

for off, name in jumps:
    struct.pack_into(">H", code, off+2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sd_ddr_test.bin"
open(out, "wb").write(bytes(code))
print(f"生成: {out}")
print(f"  主程序: {len(code)//4} words ({len(code)} 字节)")
print(f"  DDR位置={P_DDR} SD位置={P_SD}")
print("\n烧录: python sd_flash.py ASM\\sd_ddr_test.bin")
