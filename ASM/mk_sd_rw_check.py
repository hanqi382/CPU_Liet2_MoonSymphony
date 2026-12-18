r"""
生成 sd_rw_check.bin —— 静态结果的 SD 读/写/回读校验。

只使用 LBA10，不写 LBA0~7 的启动程序区，也不影响其他扇区。
流程：
  1. 读 LBA10（验证读命令和完成状态）；
  2. 把偏移 0..2 写成 "SD7" 并启动扇区写；
  3. 再读 LBA10，逐字节核对 "SD7"。

屏幕字符：
  R/W/V = O 成功，E error，T 超时，X 数据不一致
  I     = 校验失败的字节下标 0~2
  S     = 失败时的 STATUS 低四位，或校验失败时实际字节的低四位
  F     = PASS / FAIL

轮询先查 error 再查 done：sd_mmio 的写失败路径会同时置位两者。
跳转目标全部由生成器回填为 word 地址，不做字节偏移换算。
"""
import struct

OUT = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sd_rw_check.bin"
SECTOR = 10
MARK = b"SD7"


def B32(x):
    return struct.pack(">I", x & 0xFFFFFFFF)


def mov(r, imm):
    return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))


def addi(rd, ra, imm):
    return B32(0x34000000 | (rd << 20) | (ra << 16) | (imm & 0xFFFF))


def andi(rd, ra, imm):
    return B32(0x32000000 | (rd << 20) | (ra << 16) | (imm & 0xFFFF))


def load8(rd, addr):
    return B32(0x70000000 | (rd << 20) | (addr & 0xFFFF))


def store8(addr, rs):
    return B32(0x74000000 | (rs << 16) | (addr & 0xFFFF))


def store32(addr, rs):
    return B32(0x76000000 | (rs << 16) | (addr & 0xFFFF))


def hdmi_str(ra, rb):
    return B32(0x0B000000 | (ra << 16) | (rb << 8))


def cpumode(imm):
    return B32(0x90000000 | (imm & 0xFFFF))


JE, JNE, JB, JMP = 1, 9, 2, 8


def jw(cond, ra, rb):
    return B32(((0x50 | cond) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16))


code = bytearray()
labels = {}
patches = []
seq = [0]


def emit(word):
    code.extend(word)


def here(name):
    assert name not in labels, name
    labels[name] = len(code) // 4


def jump(cond, ra, rb, target):
    off = len(code)
    emit(jw(cond, ra, rb))
    patches.append((off, target))


def unique(prefix):
    seq[0] += 1
    return f"{prefix}_{seq[0]}"


def putc(pos, reg):
    emit(mov(14, pos))
    emit(hdmi_str(14, reg))


def putc_imm(pos, ch):
    emit(mov(6, ord(ch)))
    putc(pos, 6)


def puts(pos, text):
    for i, ch in enumerate(text):
        putc_imm(pos + i, ch)


TPL = "SD RW V3\nR:- W:-\nV:- I:0 S:0\nF:RUN\n"
P_R = TPL.index("R:-") + 2
P_W = TPL.index("W:-") + 2
P_V = TPL.index("V:-") + 2
P_I = TPL.index("I:0") + 2
P_S = TPL.index("S:0") + 2
P_F = TPL.index("F:RUN") + 2

# r0 恒为 0；r10/r11/r12/r15 用于软件超时计数。
emit(cpumode(2))
emit(mov(4, 256))

# 清空程序字符缓冲区，避免上一次测试的残留字符影响判读。
emit(mov(14, 0))
emit(mov(6, ord(" ")))
here("CLEAR")
emit(hdmi_str(14, 6))
emit(addi(14, 14, 1))
jump(JB, 14, 4, "CLEAR")

# 写入固定模板。换行由 HDMI 字符扫描逻辑识别。
for i, ch in enumerate(TPL):
    putc_imm(i, ch)

# ---------------- 1. 初始读 ----------------
emit(mov(6, SECTOR))
emit(store32(0xF004, 6))
emit(mov(6, 0))
emit(store8(0xF008, 6))
emit(mov(6, 1))
emit(store8(0xF000, 6))

def poll(ok_label, err_label, tmo_label):
    """三轮状态轮询；r9 保存最近一次 STATUS 原值。"""
    outer, inner = unique("POLL_O"), unique("POLL_I")
    emit(mov(15, 60000))
    emit(mov(10, 200))
    emit(mov(12, 0))
    here(outer)
    emit(mov(11, 0))
    here(inner)
    emit(load8(6, 0xF000))
    emit(addi(9, 6, 0))
    # 必须先判 error：写失败时 done/error 会同时为 1。
    emit(andi(7, 6, 4))
    jump(JNE, 7, 0, err_label)
    emit(andi(7, 6, 2))
    jump(JNE, 7, 0, ok_label)
    emit(addi(11, 11, 1))
    jump(JB, 11, 15, inner)
    emit(addi(12, 12, 1))
    jump(JB, 12, 10, outer)
    jump(JMP, 0, 0, tmo_label)


rd_ok, rd_err, rd_tmo = "RD_OK", "RD_ERR", "RD_TMO"
poll(rd_ok, rd_err, rd_tmo)
here(rd_ok)
putc_imm(P_R, "O")

# ---------------- 2. 写固定标记 ----------------
emit(mov(6, SECTOR))
emit(store32(0xF004, 6))
emit(mov(6, 0))
emit(store8(0xF008, 6))
for value in MARK:
    emit(mov(6, value))
    emit(store8(0xF00C, 6))
emit(mov(6, 2))
emit(store8(0xF000, 6))

wr_ok, wr_err, wr_tmo = "WR_OK", "WR_ERR", "WR_TMO"
poll(wr_ok, wr_err, wr_tmo)
here(wr_ok)
putc_imm(P_W, "O")

# ---------------- 3. 回读并逐字节校验 ----------------
emit(mov(6, SECTOR))
emit(store32(0xF004, 6))
emit(mov(6, 0))
emit(store8(0xF008, 6))
emit(mov(6, 1))
emit(store8(0xF000, 6))

vr_ok, vr_err, vr_tmo = "VR_OK", "VR_ERR", "VR_TMO"
poll(vr_ok, vr_err, vr_tmo)
here(vr_ok)
emit(mov(6, 0))
emit(store8(0xF008, 6))
emit(mov(9, 0))  # r9 = 当前校验下标

for index, expected in enumerate(MARK):
    emit(load8(7, 0xF00C))
    emit(mov(8, expected))
    jump(JNE, 7, 8, "VR_BAD")
    if index != len(MARK) - 1:
        emit(addi(9, 9, 1))

putc_imm(P_V, "O")
puts(P_F, "PASS")
jump(JMP, 0, 0, "HALT")

# ---------------- 失败出口 ----------------
for label, pos, status_char in (
    (rd_err, P_R, "E"), (rd_tmo, P_R, "T"),
    (wr_err, P_W, "E"), (wr_tmo, P_W, "T"),
    (vr_err, P_V, "E"), (vr_tmo, P_V, "T"),
):
    here(label)
    putc_imm(pos, status_char)
    jump(JMP, 0, 0, "FAIL_STATUS")

here("VR_BAD")
putc_imm(P_V, "X")
# r9=失败下标，r7=实际读到的字节；S 显示实际字节低四位。
emit(addi(6, 9, 0x30))
putc(P_I, 6)
emit(andi(6, 7, 0xF))
emit(addi(6, 6, 0x30))
putc(P_S, 6)
puts(P_F, "FAIL")
jump(JMP, 0, 0, "HALT")

here("FAIL_STATUS")
# 命令失败时 r9 保存最近一次 STATUS 原值，显示其低四位。
emit(andi(6, 9, 0xF))
emit(addi(6, 6, 0x30))
putc(P_S, 6)
puts(P_F, "FAIL")

here("HALT")
jump(JMP, 0, 0, "HALT")

# 回填 word 地址。
for off, name in patches:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

assert len(code) // 4 < 1024, len(code)
with open(OUT, "wb") as f:
    f.write(code)

print(f"生成: {OUT} ({len(code)//4} words, {len(code)} bytes)")
print(f"LBA={SECTOR}, MARK={MARK.decode()}")
print(f"positions R={P_R} W={P_W} V={P_V} I={P_I} S={P_S} F={P_F}")
for name in ("RD_OK", "RD_ERR", "RD_TMO", "WR_OK", "VR_OK", "VR_BAD",
             "FAIL_STATUS", "HALT"):
    print(f"  {labels[name]:4d} {name}")
