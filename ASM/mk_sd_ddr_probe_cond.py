r"""
生成 sd_ddr_probe_cond.bin —— SD + DDR 联合测试, 使用【新 COND 直接比较模式】(cpumode Q0[1]=1)

屏幕:
    SD+DDR PROBE
    ST:-        '-' 循环开始  'R' SD读已发  'r' SD读完成  'S' DDR store 完成
                'L' DDR load 返回  'W' SD写已发  'w' SD写完成  'T' 超时
    DDR:000     DDR 0x4000 读回值 (应等于上一轮 CNT)
    CNT:000     软件计数 0..999
    SD :000     扇区10前3字节 (上一轮写回的 CNT ASCII)

流程: CNT显示 -> 启动SD读(不等待) -> DDR写/读并显示 -> 查SD读done -> 显示SD
      -> SD写回扇区10 -> 查done -> 延时 -> 循环

跳转编码 (direct): ((0x50|cond)<<24) | (rB<<20) | (rA<<16) | target
  cond: 1=JE 9=JNE 2=JB 3=JBE 10=JAE 11=JA 8=JMP
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def store_8(adr, v):   return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def load_8(d, adr):    return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm): return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))

JE, JNE, JB, JBE, JAE, JA, JMP = 1, 9, 2, 3, 10, 11, 8

def jw(cond, ra, rb):
    return B32(((0x50 | cond) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16))

r0, r1, r2, r3, r4, r5, r6 = 0, 1, 2, 3, 4, 5, 6
r7, r8, r9, r10, r11, r12, r13, r14 = 7, 8, 9, 10, 11, 12, 13, 14
r15 = 15

TPL = "SD+DDR PROBE V3\nST:-\nDDR:000\nCNT:000\nSD :000\n"
P_ST  = TPL.index("-")
P_DDR = TPL.index("000")
P_CNT = TPL.index("000", P_DDR + 3)
P_SD  = TPL.index("000", P_CNT + 3)
assert (P_ST, P_DDR, P_CNT, P_SD) == (19, 25, 33, 41), (P_ST, P_DDR, P_CNT, P_SD)

code = bytearray()
labels, jumps = {}, []

def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)
def jump(cond, ra, rb, name):
    off = len(code); emit(jw(cond, ra, rb)); jumps.append((off, name))

_seq = [0]
def uniq(p):
    _seq[0] += 1; return f"{p}{_seq[0]}"

def bin2dec():
    h, t = uniq("H"), uniq("T")
    emit(mov(r8, 0x30))
    here(h); jump(JB, r7, r2, h + "d")
    emit(subi(r7, r7, 100)); emit(addi(r8, r8, 1)); jump(JMP, 0, 0, h)
    here(h + "d")
    emit(mov(r9, 0x30))
    here(t); jump(JB, r7, r3, t + "d")
    emit(subi(r7, r7, 10)); emit(addi(r9, r9, 1)); jump(JMP, 0, 0, t)
    here(t + "d")
    emit(addi(r10, r7, 0x30))

def show3(base):
    emit(mov(r14, base));    emit(hdmi_str(r14, r8))
    emit(addi(r14, r14, 1)); emit(hdmi_str(r14, r9))
    emit(addi(r14, r14, 1)); emit(hdmi_str(r14, r10))

def mark(ch):
    emit(mov(r6, ord(ch))); emit(mov(r14, P_ST)); emit(hdmi_str(r14, r6))

def sd_poll(ok, tmo):
    o = uniq("P")
    emit(mov(r15, 60000)); emit(mov(r10, 200))   # 超时上限(每轮都重设, r10 会被 bin2dec 改写)
    emit(mov(r12, 0))                       # 外层计数(递增)
    here(o); emit(mov(r11, 0))              # 内层计数(递增)
    here(o + "i")
    emit(load_8(r6, 0xF000)); emit(andi(r6, r6, 2))
    jump(JE, r6, r5, ok)
    emit(addi(r11, r11, 1)); jump(JB, r11, r15, o + "i")
    emit(addi(r12, r12, 1)); jump(JB, r12, r10, o)
    jump(JMP, 0, 0, tmo)

# ---------------- 初始化 ----------------
emit(mov(r2, 100)); emit(mov(r3, 10)); emit(mov(r4, 256))
emit(mov(r5, 2)); emit(mov(r13, 1000))
emit(cpumode(0, 0x0002))            # 打开 COND 直接比较模式

emit(mov(r14, 0)); emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))
jump(JB, r14, r4, "CLR")            # 单调条件(小于才继续), 判错不会死循环

emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r6, ord(ch))); emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))

emit(mov(r1, 0))

# ---------------- 主循环 ----------------
here("LOOP")
emit(addi(r7, r1, 0)); bin2dec(); show3(P_CNT)
mark('-')

# 1. 启动 SD 读 (不等)
emit(mov(r6, 10)); emit(store_32(0xF004, r6))
emit(mov(r6, 1));  emit(store_8(0xF000, r6))
mark('R')

# 2. SD 读进行中, CPU 同时做 DDR 写/读
emit(store_32(0x4000, r1))
mark('S')
emit(load_32(r7, 0x4000))
mark('L')
emit(addi(r7, r7, 0)); bin2dec(); show3(P_DDR)

# 3. 回头等 SD 读完成并显示
sd_poll("ROK", "TMO")
here("ROK")
mark('r')
emit(mov(r6, 0)); emit(store_8(0xF008, r6))
emit(load_8(r8, 0xF00C)); emit(load_8(r9, 0xF00C)); emit(load_8(r10, 0xF00C))
show3(P_SD)
jump(JMP, 0, 0, "SDD")
here("TMO")
mark('T')
emit(mov(r8, 0x54)); emit(mov(r9, 0x4D)); emit(mov(r10, 0x4F)); show3(P_SD)
here("SDD")

# 4. SD 写回扇区10
emit(mov(r6, 10)); emit(store_32(0xF004, r6))
emit(mov(r6, 0));  emit(store_8(0xF008, r6))
emit(addi(r7, r1, 0)); bin2dec()
emit(store_8(0xF00C, r8)); emit(store_8(0xF00C, r9)); emit(store_8(0xF00C, r10))
emit(mov(r6, 2)); emit(store_8(0xF000, r6))
mark('W')
sd_poll("WOK", "WTMO")
here("WOK")
mark('w')
jump(JMP, 0, 0, "CONT")
here("WTMO")
mark('T')
emit(mov(r8, 0x57)); emit(mov(r9, 0x45)); emit(mov(r10, 0x21)); show3(P_SD)
here("CONT")

# 5. CNT++ / 延时
emit(addi(r1, r1, 1))
jump(JB, r1, r13, "SKIP")       # r1 < 1000 -> 不回零
emit(mov(r1, 0))
here("SKIP")

emit(mov(r12, 0)); emit(mov(r15, 60000)); emit(mov(r10, 200))
here("D1")
emit(mov(r11, 0))
here("D2")
emit(addi(r11, r11, 1)); jump(JB, r11, r15, "D2")
emit(addi(r12, r12, 1)); jump(JB, r12, r10, "D1")

jump(JMP, 0, 0, "LOOP")

for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sd_ddr_probe_cond.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
print(f"生成: {out}  ({len(code)//4} words, {len(code)} 字节)")
print(f"P_ST={P_ST} P_DDR={P_DDR} P_CNT={P_CNT} P_SD={P_SD}")
print("--- labels ---")
for n, a in sorted(labels.items(), key=lambda kv: kv[1]):
    print(f"  {a:4d}  {n}")
print("--- jumps ---")
for off, name in jumps:
    print(f"  word {off//4:4d} -> {name} @ {labels[name]}")
