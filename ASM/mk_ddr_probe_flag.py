r"""
生成 ddr_probe_flag.bin —— SD + DDR 联合打点测试, 全程普通 cond (r15 标志位)

屏幕:
    SD+DDR PROBE
    ST:-        '-' 循环开始  'R' SD读已发  'r' SD读完成  'S' DDR store 完成
                'L' DDR load 返回  'W' SD写已发  'w' SD写完成  'T' 超时
    VAL:000     DDR 0x4000 读回值 (应等于上一轮的 CNT)
    CNT:000     软件计数, 每轮 +1 (0..999)
    SD :000     扇区10前3字节 (写回的是上一轮 CNT 的 ASCII, 读回应能看到)

流程: CNT显示 -> 启动SD读 -> (不等) DDR写/读并显示 -> 查SD读完成并显示
      -> 启动SD写回 -> 查完成 -> 延时 -> 循环   (SD 硬件与 CPU 的 DDR 访问重叠)
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def store_8(adr, v):   return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def load_8(d, adr):    return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))

def jmpi(a): return B32(0x580F0000 | (a & 0xFFFF))
def jei(a):  return B32(0x510F0000 | (a & 0xFFFF))
def jnei(a): return B32(0x590F0000 | (a & 0xFFFF))
def jbi(a):  return B32(0x520F0000 | (a & 0xFFFF))

r0, r1, r2, r3, r4, r5, r6 = 0, 1, 2, 3, 4, 5, 6
r7, r8, r9, r10, r11, r12, r13, r14 = 7, 8, 9, 10, 11, 12, 13, 14

TPL = "SD+DDR PROBE\nST:-\nDDR:000\nCNT:000\nSD :000\n"
P_ST  = TPL.index("-")
P_VAL = TPL.index("000")
P_CNT = TPL.index("000", P_VAL + 3)
P_SD  = TPL.index("000", P_CNT + 3)
assert (P_ST, P_VAL, P_CNT, P_SD) == (16, 22, 30, 38), (P_ST, P_VAL, P_CNT, P_SD)

code = bytearray()
labels, jumps = {}, []

def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)
def jump(enc, name):
    off = len(code); emit(enc(0)); jumps.append((off, name))

_seq = [0]
def uniq(p):
    _seq[0] += 1; return f"{p}{_seq[0]}"

def bin2dec():
    h, t = uniq("H"), uniq("T")
    emit(mov(r8, 0x30))
    here(h); emit(cmpi(r7, 100)); jump(jbi, h + "d")
    emit(subi(r7, r7, 100)); emit(addi(r8, r8, 1)); jump(jmpi, h)
    here(h + "d")
    emit(mov(r9, 0x30))
    here(t); emit(cmpi(r7, 10)); jump(jbi, t + "d")
    emit(subi(r7, r7, 10)); emit(addi(r9, r9, 1)); jump(jmpi, t)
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
    emit(mov(r12, 0x00C8))
    here(o); emit(mov(r11, 0xFFFF))
    here(o + "i")
    emit(load_8(r6, 0xF000)); emit(andi(r6, r6, 2))
    emit(cmpi(r6, 2)); jump(jei, ok)
    emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jump(jnei, o + "i")
    emit(subi(r12, r12, 1)); emit(cmpi(r12, 0)); jump(jnei, o)
    jump(jmpi, tmo)

# ---------------- 初始化 ----------------
emit(mov(r2, 100)); emit(mov(r3, 10)); emit(mov(r4, 256)); emit(mov(r13, 1000))

emit(mov(r14, 0)); emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))
emit(cmpi(r14, 256)); jump(jnei, "CLR")

emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r6, ord(ch))); emit(hdmi_str(r14, r6)); emit(addi(r14, r14, 1))

emit(mov(r1, 0))

# ---------------- 主循环 ----------------
here("LOOP")
emit(addi(r7, r1, 0)); bin2dec(); show3(P_CNT)
mark('-')

# ---- 1. 启动 SD 读扇区10 (启动后立即返回, 硬件后台搬运) ----
emit(mov(r6, 10)); emit(store_32(0xF004, r6))
emit(mov(r6, 1));  emit(store_8(0xF000, r6))
mark('R')

# ---- 2. SD 读进行中, CPU 同时访问 DDR (写+读回) ----
emit(store_32(0x4000, r1))
mark('S')
emit(load_32(r7, 0x4000))
mark('L')
emit(addi(r7, r7, 0)); bin2dec(); show3(P_VAL)

# ---- 3. 回头再等 SD 读完成, 显示前3字节 ----
sd_poll("ROK", "TMO")
here("ROK")
mark('r')
emit(mov(r6, 0)); emit(store_8(0xF008, r6))
emit(load_8(r8, 0xF00C)); emit(load_8(r9, 0xF00C)); emit(load_8(r10, 0xF00C))
show3(P_SD)
jump(jmpi, "SDD")
here("TMO")
mark('T')
emit(mov(r8, 0x54)); emit(mov(r9, 0x4D)); emit(mov(r10, 0x4F)); show3(P_SD)
here("SDD")

# ---- SD 写回扇区 10 ----
emit(mov(r6, 10)); emit(store_32(0xF004, r6))
emit(mov(r6, 0));  emit(store_8(0xF008, r6))
emit(addi(r7, r1, 0)); bin2dec()
emit(store_8(0xF00C, r8)); emit(store_8(0xF00C, r9)); emit(store_8(0xF00C, r10))
emit(mov(r6, 2)); emit(store_8(0xF000, r6))
mark('W')
sd_poll("WOK", "WTMO")
here("WOK")
mark('w')
jump(jmpi, "CONT")
here("WTMO")
mark('T')
emit(mov(r8, 0x57)); emit(mov(r9, 0x45)); emit(mov(r10, 0x21)); show3(P_SD)
here("CONT")

# ---- CNT++ / 延时 ----
emit(addi(r1, r1, 1))
emit(cmpi(r1, 1000)); jump(jbi, "SKIP"); emit(mov(r1, 0))
here("SKIP")

emit(mov(r12, 60))
here("D1")
emit(mov(r11, 0xFFFF))
here("D2")
emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jump(jnei, "D2")
emit(subi(r12, r12, 1)); emit(cmpi(r12, 0)); jump(jnei, "D1")

jump(jmpi, "LOOP")

for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\ddr_probe_flag.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
print(f"生成: {out}  ({len(code)//4} words, {len(code)} 字节)")
print(f"P_ST={P_ST} P_VAL={P_VAL} P_CNT={P_CNT} P_SD={P_SD}")
