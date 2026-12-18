"""
生成 DDR 计数器测试程序 ddr_cnt.bin
行为和之前 SD 卡那版一样: 读 -> +1 -> 写回 -> 回读 -> 显示

做法: DDR 里放三个字 (百/十/个位)。上电先把它们清零, 之后每次循环
      读出 -> 加 1 (带进位) -> 写回 -> 再读回来显示。
      "写回后回读显示"能直接证明 DDR 写真的落地了。

地址 (word): 0x4000 / 0x4004 / 0x4008 = 百 / 十 / 个
  这几个字远在 boot 搬运范围 (word 0..0x1FFF) 之外, 不会被开机镜像覆盖。

屏幕:  DDR CNT RW VAL:001
                       ^^^ 百十个位
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def jei(addr):         return B32(0x510F0000 | (addr & 0xFFFF))
def jnei(addr):        return B32(0x590F0000 | (addr & 0xFFFF))
def jmpi(addr):        return B32(0x580F0000 | (addr & 0xFFFF))

r0, r1, r2, r3, r7 = 0, 1, 2, 3, 7     # r3=光标 r7=字符
r4, r5, r6 = 4, 5, 6                   # r4=个位 r5=十位 r6=百位
r12, r13 = 12, 13                      # 延时

ADR_HUND = 0x4000
ADR_TENS = 0x4004
ADR_ONES = 0x4008

code = bytearray()
labels = {}
jumps = []

def here(name): labels[name] = len(code) // 4
def emit(b): code.extend(b)
def jmp(enc, name):
    off = len(code)
    emit(enc(0))
    jumps.append((off, name))

def putstr_seq(s):
    emit(mov(r3, 0))
    for ch in s:
        emit(mov(r7, ord(ch)))
        emit(hdmi_str(r3, r7))
        emit(addi(r3, r3, 1))

def show_digit(pos, reg):
    emit(addi(reg, reg, 0x30))      # ASCII
    emit(mov(r3, pos))
    emit(hdmi_str(r3, reg))

# ============ 上电: 把三个字清零 (DDR 上电内容是随机的) ============
emit(mov(r4, 0))
emit(store_32(ADR_HUND, r4))
emit(store_32(ADR_TENS, r4))
emit(store_32(ADR_ONES, r4))

putstr_seq("DDR CNT RW VAL:")

# ============ 主循环 ============
here("LOOP")

emit(load_32(r4, ADR_ONES))
emit(load_32(r5, ADR_TENS))
emit(load_32(r6, ADR_HUND))

emit(addi(r4, r4, 1))
emit(cmpi(r4, 10))
jmp(jnei, "STORE")

emit(mov(r4, 0))
emit(addi(r5, r5, 1))
emit(cmpi(r5, 10))
jmp(jnei, "STORE")

emit(mov(r5, 0))
emit(addi(r6, r6, 1))
emit(cmpi(r6, 10))
jmp(jnei, "STORE")
emit(mov(r6, 0))

here("STORE")
emit(store_32(ADR_HUND, r6))
emit(store_32(ADR_TENS, r5))
emit(store_32(ADR_ONES, r4))

# 回读 (写不进去就会一直显示 000)
emit(load_32(r4, ADR_ONES))
emit(load_32(r5, ADR_TENS))
emit(load_32(r6, ADR_HUND))

show_digit(15, r6)
show_digit(16, r5)
show_digit(17, r4)

# ============ 延时 ~0.4s ============
emit(mov(r12, 200))
here("D1")
emit(mov(r13, 25000))
here("D2")
emit(addi(r13, r13, 1))
emit(cmpi(r13, 50000))
jmp(jnei, "D2")
emit(addi(r12, r12, 1))
emit(cmpi(r12, 400))
jmp(jnei, "D1")

jmp(jmpi, "LOOP")

for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\ddr_cnt.bin"
open(out, "wb").write(bytes(code))

print(f"生成: {out}")
print(f"  大小: {len(code)} 字节 ({(len(code)+511)//512} 扇区), {len(code)//4} words")
print(f"  主循环 word 0x{labels['LOOP']:X}, 显示位置 15/16/17")
print()
print("预期屏幕:  DDR CNT RW VAL:001 -> 002 -> 003 ... 约 0.4s 加一次")
print("  一直 000 不动  => DDR 写没落地")
print("  值不乱跳但每轮回到 001 => 读回来是 0, 写读都不通")
