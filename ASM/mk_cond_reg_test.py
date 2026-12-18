r"""
生成 cond_reg_test.bin —— 新 COND 直接比较模式的寄存器自检

全程只使用寄存器(不碰内存/DDR/SD), 六个条件各判一次"应成立"的用例:
    EQ  5 == 5
    NE  5 != 3
    LT  3 <  5
    LE  5 <= 5
    GE  5 >= 3
    GT  7 >  5
每通过一个, r6 += 1; 六个全过 -> 屏幕左上角显示 YES, 否则显示 NO。

第 0 条是 `mov r0,0` 占位: 上电释放那一拍 DDR 控制器可能还没回 IDLE,
写使能为 0, 第一条指令的写回会被吞掉(实测 r1 应为 5 却是 0)。
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):     return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def add(a, b, c):    return B32(0x24000000 | (a << 20) | (b << 16) | (c << 8))
def hdmi_str(a, b):  return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(a, imm): return B32(0x90000000 | ((a & 0xF) << 24) | (imm & 0xFFFF))

# 新 COND 直接比较跳转: ((0x50|cond)<<24) | rB<<20 | rA<<16 | target
COND = {"EQ": 1, "NE": 9, "LT": 2, "LE": 3, "GE": 10, "GT": 11, "JMP": 8}

code = []
labels = {}
patches = []          # (word_offset, label)


def emit(w):
    code.append(w)


def jcc(cond, ra, rb, label):
    off = len(code)
    emit(B32(((0x50 | COND[cond]) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16)))
    patches.append((off, label))


def label(name):
    labels[name] = len(code)


def jmp(label):
    off = len(code)
    emit(B32(0x58000000))
    patches.append((off, label))


r1, r2, r3, r4, r6, r7 = 1, 2, 3, 4, 6, 7

# ---- 初始化 ----
emit(mov(0, 0))          # 0 占位
emit(mov(r7, 1))         # r7 = 1 (自增常量)
emit(mov(r6, 0))         # r6 = 通过计数
emit(cpumode(0, 2))      # 打开直接比较模式

# ---- 六组用例: 条件成立则跳过 NO, 否则跳 NO ----
# EQ
emit(mov(r1, 5)); emit(mov(r2, 5))
jcc("EQ", r1, r2, "N1")
jmp("NO")
label("N1"); emit(add(r6, r6, r7))

# NE
emit(mov(r2, 3))
jcc("NE", r1, r2, "N2")
jmp("NO")
label("N2"); emit(add(r6, r6, r7))

# LT
emit(mov(r1, 3)); emit(mov(r2, 5))
jcc("LT", r1, r2, "N3")
jmp("NO")
label("N3"); emit(add(r6, r6, r7))

# LE
emit(mov(r1, 5)); emit(mov(r2, 5))
jcc("LE", r1, r2, "N4")
jmp("NO")
label("N4"); emit(add(r6, r6, r7))

# GE
emit(mov(r2, 3))
jcc("GE", r1, r2, "N5")
jmp("NO")
label("N5"); emit(add(r6, r6, r7))

# GT
emit(mov(r1, 7)); emit(mov(r2, 5))
jcc("GT", r1, r2, "N6")
jmp("NO")
label("N6"); emit(add(r6, r6, r7))

# ---- 汇总判定 r6 == 6 ----
emit(mov(r1, 6))
jcc("EQ", r6, r1, "YES")
jmp("NO")

def show_digit(reg, pos):
    """把寄存器 0~9 显示成一个数字字符"""
    emit(mov(r4, 0x30))
    emit(add(r3, reg, r4))
    emit(mov(r4, pos)); emit(hdmi_str(r4, r3))


# ---- NO 分支: 显示 r6(通过个数) r7(自增常量) N O ----
label("NO")
show_digit(r6, 0)
show_digit(r7, 1)
emit(mov(r3, ord('N')))
emit(mov(r4, 2)); emit(hdmi_str(r4, r3))
emit(mov(r3, ord('O')))
emit(mov(r4, 3)); emit(hdmi_str(r4, r3))
label("HALT_NO")
jcc("JMP", 0, 0, "HALT_NO")

# ---- YES 分支: 显示 6 1 Y E S ----
label("YES")
show_digit(r6, 0)
show_digit(r7, 1)
emit(mov(r3, ord('Y')))
emit(mov(r4, 2)); emit(hdmi_str(r4, r3))
emit(mov(r3, ord('E')))
emit(mov(r4, 3)); emit(hdmi_str(r4, r3))
emit(mov(r3, ord('S')))
emit(mov(r4, 4)); emit(hdmi_str(r4, r3))
label("HALT_YES")
jcc("JMP", 0, 0, "HALT_YES")

# ---- 回填跳转目标 ----
for off, name in patches:
    w = struct.unpack(">I", code[off])[0]
    t = labels[name]
    if not (0 <= t <= 0xFFFF):
        raise ValueError(f"target {t} out of range")
    code[off] = B32((w & 0xFFFF0000) | t)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_reg_test.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
print("labels:", labels)
for i, w in enumerate(code):
    print(f"  {i:3d}: {struct.unpack('>I', w)[0]:08X}")
