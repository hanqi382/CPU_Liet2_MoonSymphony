r"""
生成 normal_cond_ddr_sd.bin —— 普通 COND 标志位模式下 DDR/SD 固定延迟循环读写。

不做状态检查、数据比较、错误处理或重试，也没有 FAIL 停机分支。
r15 从 0 开始：写 DDR/SD -> 读回显示 -> 固定延迟 -> +1 -> 无限循环。

普通 COND 跳转方式：
    ALU Opcode=10 把比较结果写入 r8：bit0=EQ, bit1=无符号 LT, bit2=有符号 LT。
    JUMP Condition=2 检查 r8[1]；Condition=8 为无条件跳转。
    cpumode(0) 关闭 cond_direct_cmp，使用 COND.v 的旧标志位分支。

屏幕：
    NORM DDR+SD V1
    DDR:00000000 SD:00000000
"""
import struct

BASE = r"f:\project\FPGA\CPU_Liet2_138K\ASM"
OUT = BASE + r"\normal_cond_ddr_sd.bin"


def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def lsr(ra, rb, imm):  return B32(0x38000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def store_8(adr, v):   return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def load_8(d, adr):    return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(imm):      return B32(0x90000000 | (imm & 0xFFFF))
def nop():             return B32(0xE0000000)


def cmp_flags(rd, ra, rb):
    """非立即数 ALU 比较：rd = {signed_lt, unsigned_lt, equal}。"""
    return B32(0x2A000000 | (rd << 20) | (ra << 16) | (rb << 8))


r0, r4, r6, r7, r8 = 0, 4, 6, 7, 8
r9, r10, r11, r12, r13, r14, r15 = 9, 10, 11, 12, 13, 14, 15
JF_LT, JMP = 2, 8

SECTOR = 200
DDR_A1 = 0x0400
DDR_A2 = 0x2200
DDR_DELAY = 401
SD_WRITE_WAIT_INNER = 30000
SD_WRITE_WAIT_OUTER = 500
SD_READ_WAIT_INNER = 20000
SD_READ_WAIT_OUTER = 125

TPL = "NORM DDR+SD V1\nDDR:00000000 SD:00000000\n"
P_DDR = TPL.index("DDR:00000000") + 4
P_SD = TPL.index("SD:00000000") + 3

code = bytearray()
labels = {}
patches = []
seq = [0]


def uniq(p):
    seq[0] += 1
    return f"{p}_{seq[0]}"


def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)


def jump_flags(cond, flags, name):
    """普通 COND：Flags=A_DBUS=reg[flags]，imm=1 时目标为 Immediate。"""
    off = len(code)
    emit(B32((0x50 | cond) << 24 | (flags << 16)))
    patches.append((off, name))


def jmp(name):
    jump_flags(JMP, r0, name)


def putc(pos, reg):
    emit(mov(r14, pos))
    emit(hdmi_str(r14, reg))


def put_nibble(pos, reg):
    """把 reg 低 4 位写成 0..9/A..F; 比较标志保存在 r8。"""
    o = uniq("NIB")
    emit(andi(r6, reg, 0xF))
    emit(mov(r13, 10))
    emit(cmp_flags(r8, r6, r13))
    jump_flags(JF_LT, r8, o + "D")
    emit(addi(r6, r6, 55))
    jmp(o + "P")
    here(o + "D")
    emit(addi(r6, r6, 48))
    here(o + "P")
    putc(pos, r6)


def puthex32(pos, reg):
    for i in range(8):
        shift = (7 - i) * 4
        if shift:
            emit(lsr(r13, reg, shift))
            put_nibble(pos + i, r13)
        else:
            put_nibble(pos + i, reg)


def puthex8(pos, reg):
    emit(lsr(r13, reg, 4))
    put_nibble(pos, r13)
    put_nibble(pos + 1, reg)


def delay(n):
    o = uniq("DLY")
    emit(mov(r11, n))
    emit(mov(r12, 0))
    here(o)
    emit(addi(r12, r12, 1))
    emit(cmp_flags(r8, r12, r11))
    jump_flags(JF_LT, r8, o)


def delay_long(inner, outer):
    """普通 COND 标志位双重循环，不使用 r15。"""
    o = uniq("WAIT")
    i = o + "I"
    emit(mov(r11, inner))
    emit(mov(r10, outer))
    emit(mov(r13, 0))
    here(o)
    emit(mov(r12, 0))
    here(i)
    emit(addi(r12, r12, 1))
    emit(cmp_flags(r8, r12, r11))
    jump_flags(JF_LT, r8, i)
    emit(addi(r13, r13, 1))
    emit(cmp_flags(r8, r13, r10))
    jump_flags(JF_LT, r8, o)


def sd_cmd(val):
    emit(mov(r6, val))
    emit(store_8(0xF000, r6))


def sd_set_lba():
    emit(mov(r6, SECTOR))
    emit(store_32(0xF004, r6))


def sd_set_idx0():
    emit(mov(r6, 0))
    emit(store_8(0xF008, r6))


def put_counter_byte_to_sd(i):
    if i:
        emit(lsr(r6, r15, i * 8))
        emit(andi(r6, r6, 0xFF))
    else:
        emit(andi(r6, r15, 0xFF))
    emit(store_8(0xF00C, r6))


# 选择普通 COND 标志位模式。
emit(cpumode(0x0000))
emit(nop())

# 清屏并写固定模板。
emit(mov(r4, 256))
emit(mov(r14, 0))
emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r14, r6))
emit(addi(r14, r14, 1))
emit(cmp_flags(r8, r14, r4))
jump_flags(JF_LT, r8, "CLR")

emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r6, ord(ch)))
    emit(hdmi_str(r14, r6))
    emit(addi(r14, r14, 1))

emit(mov(r15, 0))
here("LOOP")

# DDR：只写、读、显示，不做数据校验。
emit(store_32(DDR_A1, r15))
emit(store_32(DDR_A2, r15))
delay(DDR_DELAY)
emit(load_32(r9, DDR_A1))
puthex32(P_DDR, r9)

# SD：写计数器前 4 字节，固定等待后直接读回显示。
sd_set_lba()
sd_set_idx0()
for i in range(4):
    put_counter_byte_to_sd(i)
sd_cmd(2)
delay_long(SD_WRITE_WAIT_INNER, SD_WRITE_WAIT_OUTER)

sd_set_lba()
sd_set_idx0()
sd_cmd(1)
delay_long(SD_READ_WAIT_INNER, SD_READ_WAIT_OUTER)
sd_set_idx0()
for i in range(4):
    emit(load_8(r7, 0xF00C))
    puthex8(P_SD + (3 - i) * 2, r7)

emit(addi(r15, r15, 1))
jmp("LOOP")

for off, name in patches:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

assert len(code) // 4 < 1024, len(code) // 4
with open(OUT, "wb") as f:
    f.write(code)

print(f"生成: {OUT} ({len(code)//4} words, {len(code)} bytes)")
print(f"普通 COND Flags 模式, LBA={SECTOR}, 无检查/无重试/无FAIL")
print(f"positions DDR={P_DDR} SD={P_SD}, LOOP={labels['LOOP']}")
