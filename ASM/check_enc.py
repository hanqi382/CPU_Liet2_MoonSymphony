"""
验证指令编码 —— 跟 hello.bin 对比
"""
import struct

# 从 hello.bin 已知: mov r6, 0x48 = 34 60 00 48
hello_bin = open(r"f:\project\FPGA\CPU_Liet2_138K\ASM\hello.bin","rb").read()
print("hello.bin 前 16 字节:", ' '.join(f'{b:02X}' for b in hello_bin[:16]))

# 反推编码
def check(name, expected, actual):
    ok = "✅" if expected == actual else "❌"
    print(f"  {ok} {name}: 期望 {expected:08X}, 计算 {actual:08X}")

# mov r6, 0x0048 = 0b00110100@0b0110@0b0000@0x0048
mov_code = 0b00110100 << 24 | 0b0110 << 20 | 0b0000 << 16 | 0x0048
check("mov r6, 0x48", 0x34600048, mov_code)

# addi r3, r3, 0x0001 = 0b00110100@0b0011@0b0011@0x0001
addi_code = 0b00110100 << 24 | 0b0011 << 20 | 0b0011 << 16 | 0x0001
check("addi r3, r3, 1", 0x34330001, addi_code)

# hdmi_str r3, r6 = 0b00001011@0b0000@r3@0b0000@r6@0b00000000
# 等下 text.isa 格式: 0b00001011@0b0000@a@0b0000@b@0b00000000
# = 00001011 0000 aaaa 0000 bbbb 00000000
# = 0x0B_00_A0_B0... 不对，让我重新数
# 00001011 = 8bit
# 0000 = 4bit
# a = 4bit
# 0000 = 4bit
# b = 4bit
# 00000000 = 8bit
# 总共 = 32bit
# = 00001011_0000_aaaa_0000_bbbb_00000000
# = 0x0B_0_A0_B0... 
# 让我数清楚:
hdmi_code = (0b00001011 << 24) | (0b0000 << 20) | (3 << 16) | (0b0000 << 12) | (6 << 8) | 0
print(f"  hdmi_str r3, r6 = {hdmi_code:08X}")

# jmpi {a:u16}=>0b01011000@0b00001111@a
# = 01011000_00001111_aaaaaaaaaaaaaaaa
jmpi_code = (0b01011000 << 24) | (0b00001111 << 16) | 0x1234
print(f"  jmpi 0x1234 = {jmpi_code:08X}")

# jnei {a:u16}=>0b01011001@0b00001111@a
jnei_code = (0b01011001 << 24) | (0b00001111 << 16) | 0x1234
print(f"  jnei 0x1234 = {jnei_code:08X}")

# nop
nop_code = 0
check("nop", 0x00000000, nop_code)

# addi ra, rb, imm (通用)
def addi_enc(ra, rb, imm):
    return (0b00110100 << 24) | (ra << 20) | (rb << 16) | (imm & 0xFFFF)

# subi ra, rb, imm = 0b00110101@ra@rb@imm
def subi_enc(ra, rb, imm):
    return (0b00110101 << 24) | (ra << 20) | (rb << 16) | (imm & 0xFFFF)

print()
print("=== 编码函数定义 ===")
print(f"mov(r, imm):    {(0b00110100 << 24) | (0 << 20) | 0b0000 << 16 | 1234:08X}")
print(f"addi(ra,rb,imm):0x34 + ra<<20 + rb<<16 + imm")
print(f"subi(ra,rb,imm):0x35 + ra<<20 + rb<<16 + imm")
print(f"hdmi_str(a,b):  0x0B00 + a<<16 + b<<8")
print(f"jmpi(addr):     0x580F0000 + addr")
print(f"jnei(addr):     0x590F0000 + addr")
