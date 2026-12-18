r"""
生成 cond_test.bin —— 验证 COND 直接比较模式 (Q0[1]=1)

原理:
  - 默认 Q0=0 → COND 走标志位模式 (原来的 cmpi/jei 那套)
  - 执行 cpumode 0, 2 把 Q0[1] 置 1 → COND 切到"直接比较模式":
        跳转指令条件 = rArgument_A <cond> rArgument_B   (不依赖 r15)
    且跳转目标 = rDestination 里的值 (寄存器跳转)
  - 注意: 直接比较模式下, 立即数形式的 cmpi/jei 会失效, 所以开关打开后
    只用"寄存器形式"的跳转.

测试:
  T1: r1=5, r2=5, je r1,r2 -> 应跳转, 显示 O (否则 N)
  T2: r5=3, r6=7, je r5,r6 -> 不应跳转, 显示 O (否则 N)

机器码:
  寄存器条件跳转 je rA,rB -> rT : [31:29]=010 [28]=0 [27:24]=Opcode [23:20]=rT [19:16]=rA [11:8]=rB
      = 0x40000000 | (rT<<20) | (rA<<16) | (rB<<8)
  寄存器无条件跳转 jmp rT (Opcode=1000):
      = 0x48000000 | (rT<<20) | (0xF<<16)
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def jnei(a):           return B32(0x590F0000 | (a & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def cpumode(addr, imm):return B32(0x90000000 | ((addr & 0xF) << 24) | (imm & 0xFFFF))
def je_r(ra, rb, rt):  return B32(0x40000000 | (rt << 20) | (ra << 16) | (rb << 8))
def jmp_r(rt):         return B32(0x48000000 | (rt << 20) | (0xF << 16))

TPL = "COND DIRECT\nT1:x\nT2:x\n"
P_T1 = TPL.index("T1:") + 3
P_T2 = TPL.index("T2:") + 3

code = bytearray()
labels = {}
jumps = []
def here(n): labels[n] = len(code) // 4
def emit(b): code.extend(b)

def putstr_seq(s):
    emit(mov(3, 0))
    for ch in s:
        emit(mov(6, ord(ch))); emit(hdmi_str(3, 6)); emit(addi(3, 3, 1))

def put1(pos, ch):
    """在 pos 位置写一个字符 (r8=位置, r9=字符)"""
    emit(mov(8, pos)); emit(mov(9, ord(ch))); emit(hdmi_str(8, 9))

# ---- 清屏 + 模板 (此时 Q0[1]=0, 可用标志位跳转) ----
emit(mov(3, 0)); emit(mov(6, 0x20))
here("CLR")
emit(hdmi_str(3, 6)); emit(addi(3, 3, 1)); emit(cmpi(3, 256)); emit(jnei(0)); jumps.append((len(code)-4, "CLR"))
putstr_seq(TPL)

# ---- 打开直接比较模式: Q0[1]=1 ----
emit(cpumode(0, 0x0002))

# ---- 测试1: r1==r2 (5==5), 应跳转到 OK1 ----
emit(mov(1, 5))
emit(mov(2, 5))
emit(mov(3, 0)); jumps.append((len(code)-4, "OK1"))    # r3 = OK1 地址 (回填)
emit(mov(4, 0)); jumps.append((len(code)-4, "NEXT"))   # r4 = NEXT 地址
emit(je_r(1, 2, 3))                                     # r1==r2 -> 跳 r3
put1(P_T1, 'N')                                         # 没跳 = 错
emit(jmp_r(4))                                          # -> NEXT
here("OK1")
put1(P_T1, 'O')                                         # 跳了 = 对
emit(mov(4, 0)); jumps.append((len(code)-4, "DONE"))    # r4 = DONE

# ---- 测试2: r5!=r6 (3!=7), 不应跳转 ----
here("NEXT")
emit(mov(5, 3))
emit(mov(6, 7))
emit(mov(7, 0)); jumps.append((len(code)-4, "OK2"))     # r7 = OK2 地址
emit(je_r(5, 6, 7))                                     # 3!=7 -> 不跳
put1(P_T2, 'O')                                         # 没跳 = 对
emit(jmp_r(4))                                          # -> DONE
here("OK2")
put1(P_T2, 'N')                                         # 跳了 = 错

# ---- 死循环 ----
here("DONE")
emit(mov(4, 0)); jumps.append((len(code)-4, "DONE"))
emit(jmp_r(4))

# 回填
for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_test.bin"
open(out, "wb").write(bytes(code))
print(f"生成: {out}")
print(f"  主程序: {len(code)//4} words ({len(code)} 字节)")
print(f"  T1位置={P_T1}  T2位置={P_T2}")
print()
print("烧录: python sd_flash.py ASM\\cond_test.bin")
print()
print("屏幕:")
print("  COND DIRECT")
print("  T1:O        <- 5==5 正确跳转 = O")
print("  T2:O        <- 3!=7 正确不跳 = O")
print("  两个都是 O 才算 COND 直接比较模式正常; 出现 N 说明该分支错")
