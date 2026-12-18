"""从 program.hex 中解码所有写屏指令 (mov r6,imm / mov r14,pos / hdmi_str)，输出 (位置, 字符)。"""
import sys

path = sys.argv[1] if len(sys.argv) > 1 else r"f:\project\FPGA\CPU_Liet2_138K\sim\program.hex"
words = []
with open(path) as f:
    for line in f:
        line = line.strip()
        if line:
            words.append(int(line, 16))

def fields(w):
    return dict(mode=(w >> 29) & 7, imm=(w >> 28) & 1, op=(w >> 24) & 0xF,
                dst=(w >> 20) & 0xF, ra=(w >> 16) & 0xF, rb=(w >> 8) & 0xF, im=w & 0xFFFF)

screen = {}
pending_char = None
for i, w in enumerate(words):
    f = fields(w)
    # mov rX, imm  (ALU add, imm=1) 记录目标寄存器值
    if f["mode"] == 1 and f["imm"] == 1 and f["op"] == 4:
        if f["dst"] == 6:
            pending_char = f["im"]
        elif f["dst"] == 14:
            screen.setdefault(f["im"], []).append(pending_char)
            pending_char = None

for pos in sorted(screen):
    chars = "".join(chr(c) if c and 32 <= c < 127 else ("\\n" if c == 10 else ".") for c in screen[pos])
    print(f"  pos {pos:3d} (0x{pos:02X}) <- {chars}")
