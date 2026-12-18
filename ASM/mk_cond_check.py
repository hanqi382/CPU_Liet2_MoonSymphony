r"""
生成 cond_check.bin —— COND 直接比较模式 (cpumode Q0[1]=1) 的自检程序

屏幕:
    COND DIRECT
    EQ NE LT LE GE GT
     R:1 1 1 1 1 1        <- 六位全 1 表示全部通过, 某位 0 表示该条件错

每个条件做两次判断 (期望成立 / 期望不成立), 任一不符就清零对应的位.

寄存器: r1=5 r2=5 r3=3 r13=7   r5=结果位(bit0..5)   r14=光标
        r4=256(清屏)  r11=临时
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):        return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm):  return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm):  return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def srli(ra, rb, imm):  return B32(0x38000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):     return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm): return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))

JE, JNE, JB, JBE, JAE, JA, JMP = 1, 9, 2, 3, 10, 11, 8

def jw(cond, ra, rb):
    return B32(((0x50 | cond) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16))

r1, r2, r3, r4, r5, r11, r13, r14 = 1, 2, 3, 4, 5, 11, 13, 14

TPL = "COND DIRECT\nEQ NE LT LE GE GT\n R:0 0 0 0 0 0\n"
POS = [i for i in range(len(TPL)) if TPL[i] == "0"]
assert POS == [33, 35, 37, 39, 41, 43], POS

code = bytearray()
labels, jumps = {}, []

def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)
def jump(enc, name):
    off = len(code); emit(enc(0)); jumps.append((off, name))

_seq = [0]
def uniq(p):
    _seq[0] += 1; return f"{p}{_seq[0]}"

def cond_test(cc, a, b, bit):
    """cc 成立(取a,b) / 不成立(取另一组) 两次判断, 失败清 bit"""
    mask = (~(1 << bit)) & 0xFFFF
    okA, badB, nxt = uniq("OA"), uniq("BB"), uniq("NX")
    # 期望成立: 没跳 -> 失败
    jump(lambda v: jw(cc, a, b), okA)
    emit(andi(r5, r5, mask))
    here(okA)
    # 期望不成立: 跳了 -> 失败
    jump(lambda v: jw(cc, a, b), badB)
    jump(lambda v: jw(JMP, 0, 0), nxt)
    here(badB); emit(andi(r5, r5, mask))
    here(nxt)

# ---------------- 初始化 ----------------
emit(mov(r1, 5)); emit(mov(r2, 5)); emit(mov(r3, 3)); emit(mov(r13, 7))
emit(mov(r4, 256)); emit(mov(r5, 0x3F))
emit(cpumode(0, 0x0002))            # 打开 COND 直接比较模式

emit(mov(r14, 0)); emit(mov(r11, 0x20))
here("CLR")
emit(hdmi_str(r14, r11)); emit(addi(r14, r14, 1))
jump(lambda v: jw(JNE, r14, r4), "CLR")

emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r11, ord(ch))); emit(hdmi_str(r14, r11)); emit(addi(r14, r14, 1))

# ---------------- 六个条件 ----------------
#         cc    a    b   bit   含义 / 用例
cond_test(JE,  r1, r2, 0)   # 5 == 5 真 ;  5 == 3 假
cond_test(JNE, r1, r3, 1)   # 5 != 3 真 ;  5 != 5 假
cond_test(JB,  r3, r1, 2)   # 3 <  5 真 ;  5 <  3 假
cond_test(JBE, r1, r2, 3)   # 5 <= 5 真 ;  7 <= 5 假
cond_test(JAE, r2, r1, 4)   # 5 >= 5 真 ;  3 >= 7 假
cond_test(JA,  r13, r1, 5)  # 7 >  5 真 ;  3 >  5 假

# JMP: 无条件跳转必须跳过下面这条清零
jok = uniq("JO")
jump(lambda v: jw(JMP, 0, 0), jok)
emit(andi(r5, r5, 0xFFFE))
here(jok)

# ---------------- 显示六位结果 ----------------
for i, pos in enumerate(POS):
    emit(srli(r11, r5, i)); emit(andi(r11, r11, 1)); emit(addi(r11, r11, 0x30))
    emit(mov(r14, pos)); emit(hdmi_str(r14, r11))

here("HALT")
jump(lambda v: jw(JMP, 0, 0), "HALT")

for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_check.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
print(f"生成: {out}  ({len(code)//4} words, {len(code)} 字节)")
print(f"结果位位置: {POS}  (期望全为 1)")
