r"""
cond_jump.bin —— 只看"到底有没有跳转"

  0  mov r0,0
  1  cpumode 0,2          ; 打开新 COND 直接比较模式
  2  jmp 7                ; ---- 测试1: 无条件跳转 ----
  3  mov r3,'N' 4 mov r4,0 5 hdmi_str   ; 没跳 -> 位置0 = N
  6  jmp 10
  7  mov r3,'J' 8 mov r4,0 9 hdmi_str   ; 跳了 -> 位置0 = J
 10  je r0,r0,15          ; ---- 测试2: 直接比较条件跳转 ----
 11  mov r3,'n' 12 mov r4,1 13 hdmi_str  ; 没跳 -> 位置1 = n
 14  jmp 18
 15  mov r3,'j' 16 mov r4,1 17 hdmi_str  ; 跳了 -> 位置1 = j
 18  jmp 18               ; 停机

屏幕前两个字符:
    J j  -> 两种跳转都正常
    J n  -> 无条件跳转正常, 条件跳转没生效
    N j  -> 无条件跳转失效
    N n  -> 两种都没跳
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):    return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def hdmi_str(a, b): return B32(0x0B000000 | (a << 16) | (b << 8))

code = [
    mov(0, 0),                    # 0
    B32(0x90000002),              # 1  cpumode 0,2
    B32(0x58000007),              # 2  jmp 7
    mov(3, ord('N')),             # 3
    mov(4, 0),                    # 4
    hdmi_str(4, 3),               # 5
    B32(0x5800000A),              # 6  jmp 10
    mov(3, ord('J')),             # 7
    mov(4, 0),                    # 8
    hdmi_str(4, 3),               # 9
    B32(0x5100000F),              # 10 je r0,r0,15
    mov(3, ord('n')),             # 11
    mov(4, 1),                    # 12
    hdmi_str(4, 3),               # 13
    B32(0x58000012),              # 14 jmp 18
    mov(3, ord('j')),             # 15
    mov(4, 1),                    # 16
    hdmi_str(4, 3),               # 17
    B32(0x58000012),              # 18 jmp 18
]

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_jump.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
