r"""
cond_prim.bin —— 用最直白的直线程序测 addi 和 jmp 两个原语

  0  mov r0,0
  1  cpumode 0,2
  2  mov r13,3
  3  addi r3,r13,0x30    ; r3 = '0'+3 = '3'
  4  mov r4,0
  5  hdmi_str r4,r3      ; 位置0 = '3'
  6  addi r13,r13,1      ; r13 = 4
  7  addi r3,r13,0x30    ; r3 = '4'
  8  mov r4,1
  9  hdmi_str r4,r3      ; 位置1 = '4'
 10  mov r3,'A'
 11  mov r4,2
 12  hdmi_str r4,r3      ; 位置2 = 'A'
 13  jmp 17              ; 跳过下面的 'B'
 14  mov r3,'B'
 15  mov r4,3
 16  hdmi_str r4,r3      ; 位置3 = 'B' (只有 jmp 失效才会执行)
 17  mov r3,'C'
 18  mov r4,4
 19  hdmi_str r4,r3      ; 位置4 = 'C'
 20  jmp 20

预期屏幕前 5 个字符:  3 4 A ? C   (? 是原来背景字符)
   变成 3 3 A ? C -> addi 没生效
   变成 3 4 A B C -> jmp 没生效
"""
import struct

def B32(x): return struct.pack(">I", x & 0xFFFFFFFF)
def mov(r, imm):    return B32(0x34000000 | (r << 20) | (imm & 0xFFFF))
def addi(ra, rb, imm): return B32(0x34000000 | (ra << 20) | (rb << 16) | (imm & 0xFFFF))
def hdmi_str(a, b): return B32(0x0B000000 | (a << 16) | (b << 8))

code = [
    mov(0, 0),                      # 0
    B32(0x90000002),                # 1  cpumode 0,2
    mov(13, 3),                     # 2
    addi(3, 13, 0x30),              # 3
    mov(4, 0),                      # 4
    hdmi_str(4, 3),                 # 5
    addi(13, 13, 1),                # 6
    addi(3, 13, 0x30),              # 7
    mov(4, 1),                      # 8
    hdmi_str(4, 3),                 # 9
    mov(3, ord('A')),               # 10
    mov(4, 2),                      # 11
    hdmi_str(4, 3),                 # 12
    B32(0x58000011),                # 13 jmp 17
    mov(3, ord('B')),               # 14
    mov(4, 3),                      # 15
    hdmi_str(4, 3),                 # 16
    mov(3, ord('C')),               # 17
    mov(4, 4),                      # 18
    hdmi_str(4, 3),                 # 19
    B32(0x58000014),                # 20 jmp 20
]

out = r"f:\project\FPGA\CPU_Liet2_138K\ASM\cond_prim.bin"
with open(out, "wb") as f:
    f.write(b"".join(code))
print(f"生成: {out}  ({len(code)} words, {len(code)*4} 字节)")
