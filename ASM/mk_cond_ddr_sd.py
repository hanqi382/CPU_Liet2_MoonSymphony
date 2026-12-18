r"""
生成 cond_ddr_sd.bin —— 新 COND 直比模式下 DDR/SD 真正的读-改-写循环。

DDR 和 SD 都使用各自存储器读出的数字，不使用独立的 CPU 计数器：
    读出当前值 -> 显示读回值 -> 对读回值 +1 -> 写回 -> 下一轮重新读出。
从当前存储内容开始，不清零，不做数据正确性比较、重试或 FAIL 停机。

SD 每次必须等读命令完成才从扇区缓冲区取数，防止拔卡后把旧缓冲区当作新读回数据。
SD 字节序为低字节在前，屏幕按高字节在前显示 8 位十六进制数字。

屏幕：
    COND DDR+SD V15
    DDR:00000000 SD:00000000
"""
import struct

BASE = r"f:\project\FPGA\CPU_Liet2_138K\ASM"
OUT = BASE + r"\cond_ddr_sd.bin"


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


r0, r4, r5, r6, r7, r8, r9 = 0, 4, 5, 6, 7, 8, 9
r10, r11, r12, r13, r14, r15 = 10, 11, 12, 13, 14, 15
EQ, LT, JMP = 1, 2, 8

SECTOR = 200
DDR_ADDR = 0x2200      # 避开启动区，使用 DDR 中实际保存的 32 位数字
DDR_DELAY = 401
SD_WRITE_WAIT_INNER = 30000
SD_WRITE_WAIT_OUTER = 500   # 约 0.6 秒，覆盖写状态误报的 0.5 秒超时

TPL = "COND DDR+SD V15\nDDR:00000000 SD:00000000\n"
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


def jump(cond, ra, rb, name):
    off = len(code)
    emit(B32((0x50 | cond) << 24 | (rb << 20) | (ra << 16)))
    patches.append((off, name))


def jmp(name):
    jump(JMP, r0, r0, name)


def putc(pos, reg):
    emit(mov(r14, pos))
    emit(hdmi_str(r14, reg))


def put_nibble(pos, reg):
    """把 reg 低 4 位写成 0..9/A..F; 只破坏 r6/r13/r14。"""
    o = uniq("NIB")
    emit(andi(r6, reg, 0xF))
    emit(mov(r13, 10))
    jump(LT, r6, r13, o + "D")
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
    jump(LT, r12, r11, o)


def delay_long(inner, outer):
    """固定写后等待，不使用 r5/r7/r8/r9/r15 中的读回数据。"""
    o = uniq("WAIT")
    i = o + "I"
    emit(mov(r11, inner))
    emit(mov(r10, outer))
    emit(mov(r13, 0))
    here(o)
    emit(mov(r12, 0))
    here(i)
    emit(addi(r12, r12, 1))
    jump(LT, r12, r11, i)
    emit(addi(r13, r13, 1))
    jump(LT, r13, r10, o)


def sd_cmd(val):
    emit(mov(r6, val))
    emit(store_8(0xF000, r6))


def sd_set_lba():
    emit(mov(r6, SECTOR))
    emit(store_32(0xF004, r6))


def sd_set_idx0():
    emit(mov(r6, 0))
    emit(store_8(0xF008, r6))


# 新 COND 直比模式。
emit(cpumode(0x0002))
emit(nop())

# 清屏并写固定模板。
emit(mov(r4, 256))
emit(mov(r14, 0))
emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r14, r6))
emit(addi(r14, r14, 1))
jump(LT, r14, r4, "CLR")

emit(mov(r14, 0))
for ch in TPL:
    emit(mov(r6, ord(ch)))
    emit(hdmi_str(r14, r6))
    emit(addi(r14, r14, 1))

here("LOOP")

# 1) 从 DDR 读出当前数字，r5 保存真实读回值。
emit(load_32(r5, DDR_ADDR))

# 2) 从 SD 重新读扇区；必须等本次读完成，不能使用拔卡后的旧缓冲区。
sd_set_lba()
sd_set_idx0()
sd_cmd(1)
here("SD_READ_POLL")
emit(load_8(r6, 0xF000))
emit(andi(r6, r6, 2))              # done=1 才表示本次读卡完成
jump(EQ, r6, r0, "SD_READ_POLL")

# 读出 SD 的 4 个字节：r7/r8/r9/r15 = 低/次低/次高/高字节。
sd_set_idx0()
emit(load_8(r7, 0xF00C))
emit(load_8(r8, 0xF00C))
emit(load_8(r9, 0xF00C))
emit(load_8(r15, 0xF00C))

# 3) 显示的值全部来自本轮 DDR/SD 读回。
puthex32(P_DDR, r5)
puthex8(P_SD + 0, r15)
puthex8(P_SD + 2, r9)
puthex8(P_SD + 4, r8)
puthex8(P_SD + 6, r7)

# 4) DDR 读回值 +1 并写回；下一轮会重新从 DDR 读出。
emit(addi(r5, r5, 1))
emit(store_32(DDR_ADDR, r5))
delay(DDR_DELAY)

# 5) SD 的 32 位读回值 +1，按低字节向高字节传播进位。
byte_regs = [r7, r8, r9, r15]
for i, reg in enumerate(byte_regs):
    if i:
        here(f"SD_CARRY{i}")
        emit(mov(byte_regs[i - 1], 0))
    emit(addi(reg, reg, 1))
    emit(mov(r6, 256))
    if i < 3:
        jump(EQ, reg, r6, f"SD_CARRY{i + 1}")
        jmp("SD_WRITE_BACK")
    else:
        jump(EQ, reg, r6, "SD_WRAP")
        jmp("SD_WRITE_BACK")
        here("SD_WRAP")
        emit(mov(reg, 0))

# 6) 将 +1 后的实际字节写回 SD，固定等待后进入下一轮重新读卡。
here("SD_WRITE_BACK")
sd_set_lba()
sd_set_idx0()
for reg in byte_regs:
    emit(store_8(0xF00C, reg))
sd_cmd(2)
delay_long(SD_WRITE_WAIT_INNER, SD_WRITE_WAIT_OUTER)
jmp("LOOP")

for off, name in patches:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

assert len(code) // 4 < 1024, len(code) // 4
with open(OUT, "wb") as f:
    f.write(code)

write_cycles = 3 + SD_WRITE_WAIT_OUTER * (2 * SD_WRITE_WAIT_INNER + 3)
print(f"生成: {OUT} ({len(code)//4} words, {len(code)} bytes)")
print(f"新 COND, DDR={DDR_ADDR:#x}, SD=LBA{SECTOR}, 读回->显示->+1->写回->再读")
print(f"SD写后固定等待约 {write_cycles/50_000_000:.5f}s, LOOP={labels['LOOP']}")
