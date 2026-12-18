import sys

path = sys.argv[1] if len(sys.argv) > 1 else r"f:\project\FPGA\CPU_Liet2_138K\sim\program.hex"
lo = int(sys.argv[2]) if len(sys.argv) > 2 else 0
hi = int(sys.argv[3]) if len(sys.argv) > 3 else 10**9

words = []
with open(path) as f:
    for line in f:
        line = line.strip()
        if line:
            words.append(int(line, 16))

for i, w in enumerate(words):
    if not (lo <= i <= hi):
        continue
    mode = (w >> 29) & 0x7
    imm = (w >> 28) & 1
    op = (w >> 24) & 0xF
    dst = (w >> 20) & 0xF
    ra = (w >> 16) & 0xF
    rb = (w >> 8) & 0xF
    im = w & 0xFFFF
    print(f"{i:4d} 0x{i:03X} {w:08X}  Mode={mode} imm={imm} Op={op:X} D=r{dst} A=r{ra} B=r{rb} I=0x{im:04X}")
print("total words:", len(words))
