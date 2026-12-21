import struct
p = r"F:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin"
data = open(p, "rb").read()
n = len(data)//4
print(f"size={len(data)} bytes, {n} instrs")
for i in range(n):
    w = struct.unpack(">I", data[i*4:i*4+4])[0]
    mode = (w>>29)&7
    imm = w & 0xFFFF
    if i < 5 or i >= n-6:
        desc = f"mode={mode} imm={imm} (word={imm>>2})"
        print(f"[{i:3d}] 0x{i*4:04X}  {w:08X}  {desc}")
# ?????? jmp ? imm
w = struct.unpack(">I", data[(n-1)*4:n*4])[0]
print(f"LAST jmp = {w:08X} imm={w & 0xFFFF}")
