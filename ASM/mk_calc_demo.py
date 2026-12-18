r"""
生成 calc_demo.bin  ——  计算过程演示程序 (SD 卡启动)

做什么:
  1. 计算斐波那契数列: a,b -> next=a+b ; 每轮 a,b 都变化
  2. 把计算过程实时显示在 HDMI 上:
        FIBONACCI DEMO
        A  :000      <- 当前 a (十进制)
        B  :001      <- 当前 b
        DDR:001      <- 从 DDR 0x4004 读回的值 (证明写进 DDR 且在变)
        SD :000      <- 从 SD 卡扇区 10 读回的值 (证明写进卡且在变)
  3. 每轮把 a 写进 DDR (word 0x4000), b 写进 DDR (word 0x4004)
  4. 每轮把 "FIB a=xxx b=xxx\n" 写进 SD 卡扇区 10 (拔卡可读, 内容每轮变化)

镜像: 主程序 < 4KB 装进 DPB; 不依赖 DDR 取指 (纯 DPB 运行),
      只对 DDR 做 load/store, 对 SD 做扇区读写.

寄存器:
  r0 = 0 (零寄存器)
  r3 = 屏幕光标位置
  r4 = a  r5 = b   (二进制, 0..999)
  r6 = 暂存 / hdmi 字符
  r7 = 十进制转换输入
  r8,r9,r10 = 百/十/个 位 ASCII (转换输出)
  r11,r12,r13 = SD 轮询/延时 计数器
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)

# ---- 指令编码 (与 text.isa / CU.v 位域一致, 同 mk_ddr_cnt / mk_full_test) ----
def mov(r, imm):       return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def subi(ra, rb, imm): return B32(0x35000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def andi(ra, rb, imm): return B32(0x32000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def add(rd, ra, rb):   return B32(0x24000000 | (rd << 20) | (ra << 16) | (rb << 8))
def sub(rd, ra, rb):   return B32(0x25000000 | (rd << 20) | (ra << 16) | (rb << 8))
def cmpi(rb, imm):     return B32(0x3A000000 | (0xF << 20) | (rb << 16) | (imm & 0xFFFF))
def jmpi(a):           return B32(0x580F0000 | (a & 0xFFFF))
def jei(a):            return B32(0x510F0000 | (a & 0xFFFF))
def jnei(a):           return B32(0x590F0000 | (a & 0xFFFF))
def jbi(a):            return B32(0x520F0000 | (a & 0xFFFF))   # unsigned <
def load_8(d, adr):    return B32(0x70000000 | (d << 20) | (adr & 0xFFFF))
def load_32(d, adr):   return B32(0x72000000 | (d << 20) | (adr & 0xFFFF))
def store_8(adr, v):   return B32(0x74000000 | (v << 16) | (adr & 0xFFFF))
def store_32(adr, v):  return B32(0x76000000 | (v << 16) | (adr & 0xFFFF))
def hdmi_str(a, b):    return B32(0x0B000000 | (a << 16) | (b << 8))
def nop():             return B32(0x00000000)

r0,r1,r2,r3,r4,r5,r6,r7 = 0,1,2,3,4,5,6,7
r8,r9,r10,r11,r12,r13 = 8,9,10,11,12,13

# ---- 屏幕模板 & 数字位置 ----
TPL = "FIBONACCI DEMO\nA  :000\nB  :000\nDDR:000\nSD :000\n"
POS = [i for i in range(len(TPL)) if TPL.startswith("000", i)]
assert len(POS) == 4, POS
P_A, P_B, P_DDR, P_SD = POS

code = bytearray()
labels = {}
jumps = []
_uid = [0]
def here(name): labels[name] = len(code) // 4
def emit(b): code.extend(b)
def jmp(enc, name):
    off = len(code); emit(enc(0)); jumps.append((off, name))
def uniq(p):
    _uid[0] += 1; return f"{p}_{_uid[0]}"

def putstr_seq(s):
    emit(mov(r3, 0))
    for ch in s:
        emit(mov(r6, ord(ch)))
        emit(hdmi_str(r3, r6))
        emit(addi(r3, r3, 1))

def show3(base):
    """把 r8(百) r9(十) r10(个) 显示到 base, base+1, base+2"""
    emit(mov(r3, base));       emit(hdmi_str(r3, r8))
    emit(addi(r3, r3, 1));     emit(hdmi_str(r3, r9))
    emit(addi(r3, r3, 1));     emit(hdmi_str(r3, r10))

def emit_bin2dec(src):
    """src(0..999) -> 十进制 ASCII 到 r8/r9/r10; 破坏 src 和 r7(用 src 本身).
       调用前先把要转的值放进 r7: addi(r7, src, 0)"""
    h = uniq("b2dh"); t = uniq("b2dt")
    emit(mov(r8, 0x30))
    here(h + "_loop")
    emit(cmpi(r7, 100));          jmp(jbi, h + "_done")
    emit(subi(r7, r7, 100));      emit(addi(r8, r8, 1));  jmp(jmpi, h + "_loop")
    here(h + "_done")
    emit(mov(r9, 0x30))
    here(t + "_loop")
    emit(cmpi(r7, 10));           jmp(jbi, t + "_done")
    emit(subi(r7, r7, 10));       emit(addi(r9, r9, 1));  jmp(jmpi, t + "_loop")
    here(t + "_done")
    emit(addi(r10, r7, 0x30))

def sd_poll_done(ok_label, tmo_label):
    """等 0xF000 bit1 (done); 嵌套超时 ~2s, 完成跳 ok_label, 超时跳 tmo_label"""
    o = uniq("po"); i = uniq("pi")
    emit(mov(r12, 0x00C8))
    here(o + "_o")
    emit(mov(r11, 0xFFFF))
    here(o + "_i")
    emit(load_8(r5, 0xF000)); emit(andi(r5, r5, 2)); emit(cmpi(r5, 2)); jmp(jei, ok_label)
    emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jmp(jnei, o + "_i")
    emit(subi(r12, r12, 1)); emit(cmpi(r12, 0)); jmp(jnei, o + "_o")
    jmp(jmpi, tmo_label)

def wrap1000(reg):
    """若 reg>=1000 则 reg-=1000"""
    w = uniq("wr")
    emit(cmpi(reg, 1000)); jmp(jbi, w)
    emit(subi(reg, reg, 1000))
    here(w)

# ============================================================
# 清屏 + 打印模板
# ============================================================
emit(mov(r3, 0)); emit(mov(r6, 0x20))
here("CLR")
emit(hdmi_str(r3, r6)); emit(addi(r3, r3, 1)); emit(cmpi(r3, 256)); jmp(jnei, "CLR")
putstr_seq(TPL)

# 初值 a=0, b=1
emit(mov(r4, 0)); emit(mov(r5, 1))

# ============================================================
# 主循环
# ============================================================
here("LOOP")

# ---- 显示 A (r4) ----
emit(addi(r7, r4, 0)); emit_bin2dec(r7); show3(P_A)
# ---- 显示 B (r5) ----
emit(addi(r7, r5, 0)); emit_bin2dec(r7); show3(P_B)

# ---- DDR: 写 a->0x4000, b->0x4004, 读回 0x4004 显示 ----
emit(store_32(0x4000, r4))
emit(store_32(0x4004, r5))
emit(load_32(r7, 0x4004)); emit_bin2dec(r7); show3(P_DDR)

# ---- SD: 把 "FIB a=xxx b=xxx\n" 写进扇区 10, 读回显示 ----
emit(mov(r1, 10)); emit(store_32(0xF004, r1))      # LBA = 10
emit(mov(r2, 0));  emit(store_8(0xF008, r2))       # BUF_IDX = 0
# 填 "FIB a="
for ch in "FIB a=":
    emit(mov(r1, ord(ch))); emit(store_8(0xF00C, r1))
# a 的三位数字
emit(addi(r7, r4, 0)); emit_bin2dec(r7)
emit(store_8(0xF00C, r8)); emit(store_8(0xF00C, r9)); emit(store_8(0xF00C, r10))
# 填 " b="
for ch in " b=":
    emit(mov(r1, ord(ch))); emit(store_8(0xF00C, r1))
# b 的三位数字
emit(addi(r7, r5, 0)); emit_bin2dec(r7)
emit(store_8(0xF00C, r8)); emit(store_8(0xF00C, r9)); emit(store_8(0xF00C, r10))
# 换行
emit(mov(r1, 0x0A)); emit(store_8(0xF00C, r1))
# 把缓冲剩余字节填 0 (512 - 16 = 496 字节), 避免旧数据残留
emit(mov(r11, 496))
here("PAD")
emit(store_8(0xF00C, r0)); emit(subi(r11, r11, 1)); emit(cmpi(r11, 0)); jmp(jnei, "PAD")
# 触发写
emit(mov(r2, 2)); emit(store_8(0xF000, r2))
sd_poll_done("SD_WOK", "SD_TMO")
here("SD_WOK")
# 读回验证: 触发读
emit(mov(r2, 1)); emit(store_8(0xF000, r2))
sd_poll_done("SD_ROK", "SD_TMO")
here("SD_ROK")
# 跳过 "FIB a=" (6 字节), 读 3 位数字显示到 P_SD
emit(mov(r2, 6)); emit(store_8(0xF008, r2))
emit(load_8(r8, 0xF00C)); emit(load_8(r9, 0xF00C)); emit(load_8(r10, 0xF00C))
show3(P_SD)
jmp(jmpi, "SD_DONE")
here("SD_TMO")
# SD 超时: 在 SD 位置显示 'T','M','O' 不影响主循环继续
emit(mov(r8, 0x54)); emit(mov(r9, 0x4D)); emit(mov(r10, 0x4F)); show3(P_SD)
here("SD_DONE")

# ---- 计算下一轮斐波那契: next=a+b; a=b; b=next; 各自 wrap 到 <1000 ----
emit(add(r6, r4, r5))      # next
emit(addi(r4, r5, 0))      # a = b
emit(addi(r5, r6, 0))      # b = next
wrap1000(r5)
wrap1000(r4)

# ---- 延时 ~0.4s (同 ddr_cnt) ----
emit(mov(r12, 200))
here("D1")
emit(mov(r13, 25000))
here("D2")
emit(addi(r13, r13, 1)); emit(cmpi(r13, 50000)); jmp(jnei, "D2")
emit(addi(r12, r12, 1)); emit(cmpi(r12, 400)); jmp(jnei, "D1")

jmp(jmpi, "LOOP")

# ---- 回填跳转 ----
for off, name in jumps:
    struct.pack_into(">H", code, off + 2, labels[name] & 0xFFFF)

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\calc_demo.bin"
with open(out, "wb") as f:
    f.write(bytes(code))

print(f"生成: {out}")
print(f"  主程序: {len(code)//4} words ({len(code)} 字节), 装 DPB (<4KB)")
print(f"  数字位置: A={P_A} B={P_B} DDR={P_DDR} SD={P_SD}")
print()
print("预期屏幕 (第3行起, 约0.4s刷新):")
print("  FIBONACCI DEMO")
print("  A  :000  B  :001 -> 001 001 -> 001 002 -> 002 003 -> 003 005 ...")
print("  DDR:001   (从 DDR 读回, 每轮变 = DDR 写读通)")
print("  SD :000   (从 SD 卡读回, 每轮变 = SD 写读通)")
print()
print("验证 SD 内容变化: 跑几秒后拔卡, 读扇区 10 (LBA10), 应看到")
print("  'FIB a=xxx b=xxx\\n' 且 xxx 是最新值 (每轮都在变)")
print()
print("诊断:")
print("  完全黑屏          => 比特流是修复前的旧版, 必须重新综合!")
print("  A/B 变化但 DDR/SD 不动 => 对应子系统有问题")
print("  SD 位置显示 TMO   => SD 卡写/读超时 (卡没插好/不兼容)")
