r"""
生成 cond_tens.bin —— 复现 "CNT 到 10 卡住" 的最小诊断

只做 sd_ddr_probe_cond.bin 里 bin2dec 的十位循环:
    r7 = 10, r3 = 10, r8 = '0'
  L:
    实时显示 r7 低4位(转 ASCII) 和 r8
    JB r7, r3, DONE     ; r7 < 10 -> 退出
    subi r7, r7, 10     ; 第一次执行 SUB
    addi r8, r8, 1
    jmp L
  DONE:
    显示 D, r7, r8
  HALT: jmp HALT

判读:
  D + r7=0 + r8=1  -> SUB/比较/回跳全部正常, 问题在别处
  一直循环且 r7=':'(10)  -> SUB 没生效/没写回
  r7='0' 但 r8 一直涨     -> 减成功了, 但 JB 退出判断失败
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi(a, b):        return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(imm):      return B32(0x90000000 | (imm & 0xFFFF))

JB, JMP = 2, 8
def jw(cond, ra, rb):
    return B32(((0x50 | cond) << 24) | ((rb & 0xF) << 20) | ((ra & 0xF) << 16))

code = bytearray()
labels, patches = {}, []

def here(n): labels[n] = len(code) // 4
def emit(x): code.extend(x)
def jump(cond, ra, rb, name):
    off = len(code)
    emit(jw(cond, ra, rb))
    patches.append((off, name))

def put(pos, r):
    emit(mov(14, pos))
    emit(hdmi(14, r))

def putc(pos, ch):
    emit(mov(6, ord(ch)))
    put(pos, 6)

# 位置: 0='R'/'D', 4=r7, 6=r8, 8=r10低4位, 11='S', 12=首次SUB结果, 15='T', 16=r3
emit(cpumode(2))

# ---- 单独测一次 SUB: 10-10, 结果应显示 '0' ----
emit(mov(7, 10))
emit(subi(7, 7, 10))
putc(11, 'S')
emit(andi(6, 7, 0xF))
emit(addi(6, 6, 0x30))
put(12, 6)

emit(mov(3, 10))          # r3 = 十位上限
emit(mov(7, 10))          # r7 = 待转换值
emit(mov(8, 0x30))        # r8 = 十位 ASCII
emit(mov(10, 0))          # r10 = 循环次数
putc(15, 'T')
emit(andi(6, 3, 0xF))
emit(addi(6, 6, 0x30))
put(16, 6)
putc(0, 'R')

here("L")
# 实时显示 r7 低4位 (0..15 -> '0'..'?')
emit(andi(6, 7, 0xF))
emit(addi(6, 6, 0x30))
put(4, 6)
# 实时显示 r8
put(6, 8)
# 循环计数低4位
emit(andi(6, 10, 0xF))
emit(addi(6, 6, 0x30))
put(8, 6)
emit(addi(10, 10, 1))

jump(JB, 7, 3, "DONE")    # 0<10 第二次应退出
emit(subi(7, 7, 10))
emit(addi(8, 8, 1))
jump(JMP, 0, 0, "L")

here("DONE")
putc(0, 'D')
emit(andi(6, 7, 0xF))
emit(addi(6, 6, 0x30))
put(4, 6)
put(6, 8)

here("HALT")
jump(JMP, 0, 0, "HALT")

for off, name in patches:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_tens.bin"
open(out, "wb").write(code)
print(f"{out}: {len(code)//4} words")
for n, a in labels.items():
    print(f"  {a:3d} {n}")
for i in range(0, len(code), 4):
    w = struct.unpack(">I", code[i:i+4])[0]
    print(f"{i//4:3d}: {w:08X}")
