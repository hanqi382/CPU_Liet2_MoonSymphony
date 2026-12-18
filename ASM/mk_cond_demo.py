r"""
生成 cond_demo.bin —— 新 COND 直接比较模式的可视化自检

屏幕(每行用 '\\n' 换行, 与之前 SD+DDR 程序一致):

    COND DIR TEST
    EQ:0 NE:0 LT:0
    LE:0 GE:0 GT:0
    RES:0
    CNT:000

流程:
    1. 清 256 个字符(这个循环本身就用新 COND 的 jne)
    2. 打印模板
    3. 六个条件各判一次, 通过写 1, 失败写 0
    4. 六个全过 RES 写 1, 否则写 0
    5. 进入计数循环: CNT 每秒 +1 (0~999 循环), 证明程序在持续运行

指令编码:
    jcc = ((0x50|cond)<<24) | rb<<20 | ra<<16 | target
    cond: 1=EQ 9=NE 2=LT(无符号) 3=LE 10=GE 11=GT 8=JMP
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def add(a, b, c):      return B32(0x24000000 | (a << 20) | (b << 16) | (c << 8))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm):return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))

COND = {"EQ": 1, "NE": 9, "LT": 2, "LE": 3, "GE": 10, "GT": 11, "JMP": 8}

code = bytearray()
labels = {}
patches = []
uid = [0]


def emit(b): code.extend(b)
def here(n): labels[n] = len(code) // 4
def uniq(p):
    uid[0] += 1
    return f"{p}{uid[0]}"
def jump(cond, ra, rb, name):
    off = len(code)
    emit(B32(((0x50 | COND[cond]) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16)))
    patches.append((off, name))
def print_str(s):
    for i, ch in enumerate(s):
        emit(mov(3, ord(ch)))
        emit(mov(4, i))
        emit(hdmi_str(4, 3))


# ---------------- 模板与位置 ----------------
T = "COND DIR TEST V2\nEQ:0 NE:0 LT:0\nLE:0 GE:0 GT:0\nRES:0\nCNT:000"
P_EQ  = T.index("EQ:") + 3
P_NE  = T.index("NE:") + 3
P_LT  = T.index("LT:") + 3
P_LE  = T.index("LE:") + 3
P_GE  = T.index("GE:") + 3
P_GT  = T.index("GT:") + 3
P_RES = T.index("RES:") + 4
P_CNT = T.index("CNT:") + 4

r0, r1, r2, r3, r4, r5 = 0, 1, 2, 3, 4, 5
r6, r7, r8, r9, r10 = 6, 7, 8, 9, 10
r11, r12, r13, r14, r15 = 11, 12, 13, 14, 15


def bin2dec():
    h, t = uniq("H"), uniq("T")
    emit(mov(r8, 0x30))
    here(h); jump("LT", r7, r2, h + "d")
    emit(subi(r7, r7, 100)); emit(addi(r8, r8, 1)); jump("JMP", 0, 0, h)
    here(h + "d")
    emit(mov(r9, 0x30))
    here(t); jump("LT", r7, r3, t + "d")
    emit(subi(r7, r7, 10)); emit(addi(r9, r9, 1)); jump("JMP", 0, 0, t)
    here(t + "d")
    emit(addi(r10, r7, 0x30))


def show3(base):
    emit(mov(r14, base));    emit(hdmi_str(r14, r8))
    emit(addi(r14, r14, 1)); emit(hdmi_str(r14, r9))
    emit(addi(r14, r14, 1)); emit(hdmi_str(r14, r10))


def test(cond, a, b, pos):
    emit(mov(r1, a))
    emit(mov(r5, b))
    ok = uniq("OK")
    nxt = uniq("NX")
    jump(cond, r1, r5, ok)
    emit(mov(r3, ord('0'))); emit(mov(r4, pos)); emit(hdmi_str(r4, r3))
    jump("JMP", 0, 0, nxt)
    here(ok)
    emit(add(r6, r6, r12))                      # 通过计数 +1
    emit(mov(r3, ord('1'))); emit(mov(r4, pos)); emit(hdmi_str(r4, r3))
    here(nxt)


# ---------------- 初始化 ----------------
emit(mov(r0, 0))                                # 占位(无害)
emit(mov(r12, 1))                               # 自增常量
emit(mov(r6, 0))                                # 通过计数
emit(cpumode(0, 0x0002))                        # 打开直接比较模式

# 清屏: 255..0 写空格
emit(mov(r4, 256)); emit(mov(r3, ord(' ')))
clr = uniq("CLR"); here(clr)
emit(subi(r4, r4, 1)); emit(hdmi_str(r4, r3)); jump("NE", r4, r0, clr)

# 打印模板
print_str(T)

# 六个条件
test("EQ", 5, 5, P_EQ)
test("NE", 5, 3, P_NE)
test("LT", 3, 5, P_LT)
test("LE", 5, 5, P_LE)
test("GE", 5, 3, P_GE)
test("GT", 7, 5, P_GT)

# 汇总
emit(mov(r1, 6))
rok = uniq("ROK"); cnt0 = uniq("C0")
jump("EQ", r6, r1, rok)
emit(mov(r3, ord('0'))); emit(mov(r4, P_RES)); emit(hdmi_str(r4, r3))
jump("JMP", 0, 0, cnt0)
here(rok)
emit(mov(r3, ord('1'))); emit(mov(r4, P_RES)); emit(hdmi_str(r4, r3))

# ---------------- 计数循环 ----------------
here(cnt0)
emit(mov(r2, 100)); emit(mov(r3, 10))          # bin2dec 常量
emit(mov(r13, 0))                               # CNT
emit(mov(r15, 60000))                           # 延时内层上限
emit(mov(r5, 200))                              # 延时外层上限
loop = uniq("LP"); nowrap = uniq("NW")
here(loop)
emit(addi(r7, r13, 0))                          # r7 = CNT (bin2dec 输入)
bin2dec()
show3(P_CNT)
emit(addi(r13, r13, 1))
emit(mov(r1, 1000))
jump("NE", r13, r1, nowrap)
emit(mov(r13, 0))
here(nowrap)

# 延时 ~0.3s: addi 递增 + LT 比较(单调条件, 判错也不会死循环, 不用 subi)
emit(mov(r14, 0))
ol = uniq("OL"); il = uniq("IL")
here(ol); emit(mov(r11, 0))
here(il); emit(addi(r11, r11, 1)); jump("LT", r11, r15, il)
emit(addi(r14, r14, 1)); jump("LT", r14, r5, ol)

# 回到循环开头
jump("JMP", 0, 0, loop)

# ---------------- 回填 ----------------
nwords = len(code) // 4
for off, name in patches:
    if name not in labels:
        raise KeyError(name)
    t = labels[name]
    if not (0 <= t <= 0xFFFF):
        raise ValueError(f"{name}={t} out of range")
    w = struct.unpack(">I", code[off:off+4])[0]
    code[off:off+4] = B32((w & 0xFFFF0000) | t)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_demo.bin"
with open(out, "wb") as f:
    f.write(bytes(code))
print(f"生成: {out}  ({nwords} words, {nwords*4} 字节)")
print(f"位置: EQ={P_EQ} NE={P_NE} LT={P_LT} LE={P_LE} GE={P_GE} GT={P_GT} RES={P_RES} CNT={P_CNT}")
print("labels:", {k: v for k, v in labels.items() if not k.startswith(("H", "T", "OK", "NX", "P", "D"))})
