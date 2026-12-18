r"""
生成 cond_v3.bin —— 新 COND 直接比较模式自检 + 运行计数器

屏幕:
    COND DIR TEST V3
    EQ:0 NE:0 LT:0
    LE:0 GE:0 GT:0
    SUM:0
    CNT:000

流程:
    1. cpumode Q0,2 打开 COND 直接比较
    2. 打印模板
    3. 六个条件各跑一次(每个用不同的操作数), 通过写 1, 失败写 0
    4. SUM = 通过个数(0~6)
    5. 主循环: CNT 0~999 循环递增, 用来判断程序是否还在跑

跳转编码(direct): ((0x50|cond)<<24) | rb<<20 | ra<<16 | target(word)
    cond: 1=EQ 9=NE 2=LT 3=LE 10=GE 11=GT 8=JMP
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):        return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm):  return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm):  return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):     return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm): return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))

COND = {"EQ": 1, "NE": 9, "LT": 2, "LE": 3, "GE": 10, "GT": 11, "JMP": 8}

code = bytearray()
labels = {}
patches = []
uid = [0]

def emit(b): code.extend(b)
def here(n): labels[n] = len(code) // 4
def uniq(p):
    uid[0] += 1
    return f"{p}_{uid[0]}"

def jump(cond, ra, rb, name):
    off = len(code)
    emit(B32(((0x50 | COND[cond]) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16)))
    patches.append((off, name))

def put(pos, ch):
    emit(mov(3, ch if isinstance(ch, int) else ord(ch)))
    emit(mov(4, pos))
    emit(hdmi_str(4, 3))

def print_str(s):
    for i, ch in enumerate(s):
        put(i, ch)

T = "COND DIR TEST V3\nEQ:0 NE:0 LT:0\nLE:0 GE:0 GT:0\nSUM:0\nCNT:000"
P_SUM = T.index("SUM:") + 4
P_CNT = T.index("CNT:") + 4
POS = {
    "EQ": T.index("EQ:") + 3,
    "NE": T.index("NE:") + 3,
    "LT": T.index("LT:") + 3,
    "LE": T.index("LE:") + 3,
    "GE": T.index("GE:") + 3,
    "GT": T.index("GT:") + 3,
}

r0, r1, r2, r3, r4 = 0, 1, 2, 3, 4
r5, r6, r7, r8, r9 = 5, 6, 7, 8, 9
r10, r11, r12, r13, r14 = 10, 11, 12, 13, 14

# ---------------- 初始化 ----------------
emit(cpumode(0, 0x0002))        # Q0[1]=1 直接比较模式
print_str(T)
emit(mov(r9, 0))                # r9 = 通过计数

# ---------------- 六条件自检 ----------------
def test(name, a, b):
    ok, nxt = uniq(name + "ok"), uniq(name + "nx")
    emit(mov(r7, a)); emit(mov(r8, b))
    jump(name, r7, r8, ok)
    put(POS[name], "0")          # 不满足 -> 0
    jump("JMP", 0, 0, nxt)
    here(ok)
    put(POS[name], "1")          # 满足 -> 1
    emit(addi(r9, r9, 1))
    here(nxt)

test("EQ", 7, 7)                 # 相等
test("NE", 7, 8)                 # 不等
test("LT", 3, 9)                 # 无符号小于
test("LE", 9, 9)                 # 小于等于(相等也算)
test("GE", 9, 9)                 # 大于等于(相等也算)
test("GT", 9, 3)                 # 大于

# SUM = 通过个数
emit(addi(r3, r9, 0x30))
emit(mov(r4, P_SUM)); emit(hdmi_str(r4, r3))

# ---------------- 主循环: CNT 递增 ----------------
emit(mov(r1, 0))                 # CNT
emit(mov(r11, 1000))             # 上限
emit(mov(r12, 100))
emit(mov(r13, 10))
emit(mov(r14, 200))              # 延时

here("LOOP")
emit(addi(r1, r1, 1))
jump("LT", r1, r11, "C_OK")
emit(mov(r1, 0))
here("C_OK")

# 百位
emit(addi(r5, r1, 0)); emit(mov(r6, 0x30))
here("H")
jump("LT", r5, r12, "HD")
emit(subi(r5, r5, 100)); emit(addi(r6, r6, 1))
jump("JMP", 0, 0, "H")
here("HD")
emit(mov(r4, P_CNT)); emit(hdmi_str(r4, r6))

# 十位
emit(mov(r6, 0x30))
here("TT")
jump("LT", r5, r13, "TD")
emit(subi(r5, r5, 10)); emit(addi(r6, r6, 1))
jump("JMP", 0, 0, "TT")
here("TD")
emit(mov(r4, P_CNT + 1)); emit(hdmi_str(r4, r6))

# 个位
emit(addi(r6, r5, 0x30))
emit(mov(r4, P_CNT + 2)); emit(hdmi_str(r4, r6))

# 延时
here("D1")
emit(subi(r14, r14, 1))
jump("NE", r14, r0, "D1")       # 递减到 0 才退出(无符号 GE 在回绕后永真, 会死循环)
emit(mov(r14, 200))
jump("JMP", 0, 0, "LOOP")

# ---------------- 回填跳转目标 ----------------
for off, name in patches:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = "ASM/cond_v3.bin"
with open(out, "wb") as f:
    f.write(code)

print(f"{out}: {len(code)//4} words")
print("positions:", POS, "SUM:", P_SUM, "CNT:", P_CNT)
