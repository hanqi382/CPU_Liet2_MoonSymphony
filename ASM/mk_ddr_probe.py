r"""
生成 ddr_probe.bin —— DDR 读写分步打点测试 (SD 卡启动, 纯 DPB 运行)

屏幕:
    DDR PROBE
    ST:-          <- 打点: '-' 初始, 'S' 已发出 store, 'L' load 返回并显示
    VAL:000       <- 从 DDR 0x4000 读回的值 (0..999)
    CNT:000       <- 软件计数器 (每轮 +1, 到 1000 归零)

判读:
    停在 ST:- 且 CNT:000      => 还没执行到 store (可能卡在别处/程序没跑)
    ST:S 一直不变             => 卡在 load_32 [0x4000] (读命令/数据没回来)
    ST:L 且 VAL 不增          => load 回来了但值为 0 (写没落地/掩码错)
    ST:L 且 VAL/CNT 递增      => DDR 读写正常

编码与 text.isa / CU.v 位域一致:
  Mode=[31:29]  Is_Imm=[28]  Opcode=[27:24]  Dest=[23:20]  A=[19:16]  B=[11:8]  Imm=[15:0]
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm): return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))
def jmpword(cond, ra, rd):
    return B32(((0x50 | cond) << 24) | ((rd & 0xF) << 20) | ((ra & 0xF) << 16))

JE, JNE, JB, JMP = 1, 9, 2, 8

r0, r1, r2, r3, r4, r5, r6 = 0, 1, 2, 3, 4, 5, 6
r7, r8, r9, r10, r11, r12, r13, r14, r15 = 7, 8, 9, 10, 11, 12, 13, 14, 15

TPL = "DDR PROBE\nST:-\nVAL:000\nCNT:000\n"
P_ST  = TPL.index("-")                     # 13
P_VAL = TPL.index("000")
P_CNT = TPL.index("000", P_VAL + 3)
assert P_ST == 13 and P_VAL == 19 and P_CNT == 27, (P_ST, P_VAL, P_CNT)

code = bytearray()
labels, jumps = {}, []

def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)
def jump(cond, ra, rb, name):
    off = len(code); emit(jmpword(cond, ra, rb)); jumps.append((off, name))

_seq = [0]
def uniq(p):
    _seq[0] += 1; return f"{p}{_seq[0]}"

def bin2dec():
    """r7 (0..999) -> r8/r9/r10 ASCII; 用 r15 作为常量 0"""
    h, t = uniq("H"), uniq("T")
    emit(mov(r8, 0x30))
    here(h); jump(JB, r7, r2, h + "d")       # r7 < 100
    emit(subi(r7, r7, 100)); emit(addi(r8, r8, 1)); jump(JMP, 0, 0, h)
    here(h + "d")
    emit(mov(r9, 0x30))
    here(t); jump(JB, r7, r3, t + "d")       # r7 < 10
    emit(subi(r7, r7, 10)); emit(addi(r9, r9, 1)); jump(JMP, 0, 0, t)
    here(t + "d")
    emit(addi(r10, r7, 0x30))

def show3(base):
    emit(mov(r14, base));        emit(hdmi_str(r14, r8))
    emit(addi(r14, r14, 1));     emit(hdmi_str(r14, r9))
    emit(addi(r14, r14, 1));     emit(hdmi_str(r14, r10))

def mark(ch):
    emit(mov(r6, ord(ch))); emit(mov(r14, P_ST)); emit(hdmi_str(r14, r6))

# ---------------- 初始化 ----------------
emit(mov(r2, 100)); emit(mov(r3, 10)); emit(mov(r4, 256))
emit(mov(r13, 1000))
emit(cpumode(0, 0x0002))            # COND 直接比较模式

# 清屏 0..255
emit(mov(r14, 0)); emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))
jump(JNE, r14, r4, "CLR")

# 打印模板
emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r6, ord(ch))); emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))

emit(mov(r1, 0))                    # 计数器

# ---------------- 主循环 ----------------
here("LOOP")
emit(mov(r6, 0x2D)); emit(mov(r14, P_ST)); emit(hdmi_str(r14, r6))   # '-'

emit(store_32(0x4000, r1))
mark('S')

emit(load_32(r7, 0x4000))
mark('L')

emit(addi(r7, r7, 0))
bin2dec(); show3(P_VAL)

# 显示计数器
emit(addi(r7, r1, 0)); bin2dec(); show3(P_CNT)

# r1++, 到 1000 归零
emit(addi(r1, r1, 1))
sk = uniq("W")
jump(JB, r1, r13, sk)
emit(mov(r1, 0))
here(sk)

# 延时 (~0.25s)
emit(mov(r12, 60))
here("D1")
emit(mov(r11, 0xFFFF))
here("D2")
emit(subi(r11, r11, 1)); jump(JNE, r11, r15, "D2")
emit(subi(r12, r12, 1)); jump(JNE, r12, r15, "D1")

jump(JMP, 0, 0, "LOOP")

# 回填
for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\ddr_probe.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
print(f"生成: {out}  ({len(code)//4} words, {len(code)} 字节)")
print(f"P_ST={P_ST} P_VAL={P_VAL} P_CNT={P_CNT}")
