r"""
bin2asm.py —— 把 CPU_Liet2 的 .bin 反汇编成可读的 .asm 清单

用法:
    python bin2asm.py ASM\sd_ddr_probe_cond.bin

输出:
    同名 .asm 文件, 含地址、机器码、汇编助记符、跳转目标标签。
    跳转目标会自动生成 L_<地址> 标签, 便于对照。
"""
import sys
import os

COND = {1: "je", 9: "jne", 2: "jb", 3: "jbe", 10: "jae", 11: "ja", 8: "jmp"}


def decode(w):
    """返回 (助记符文本, 跳转目标或 None)"""
    op = (w >> 24) & 0xFF
    mode = op >> 5
    imm = (w >> 28) & 1
    ident = op & 0xF
    d = (w >> 20) & 0xF
    a = (w >> 16) & 0xF
    b = (w >> 8) & 0xF
    im16 = w & 0xFFFF

    if mode == 0b000:                                  # IO
        if ident == 0xB:
            return f"hdmi_str r{a}, r{b}", None
        return f"io(0x{op:02x}) r{a}, r{b}, 0x{im16:04x}", None

    if mode == 0b100:                                  # CPU 配置
        return f"cpumode Q{a}, 0x{im16:04x}", None

    if mode == 0b001:                                  # ALU
        alu = {4: "add", 5: "sub", 2: "and", 1: "or", 3: "xor"}.get(ident, f"alu{ident}")
        if imm:
            if a == 0 and ident == 4:
                return f"mov  r{d}, 0x{im16:04x}", None
            return f"{alu}i r{d}, r{a}, 0x{im16:04x}", None
        return f"{alu}  r{d}, r{a}, r{b}", None

    if mode == 0b010:                                  # 跳转
        m = COND.get(ident, f"j{ident}")
        if imm:
            return f"{m} r{a}, r{d}, L_{im16}", im16
        return f"{m} [0x{im16:04x}]", im16

    if mode == 0b011:                                  # RAM
        ram = {0x0: "load_8", 0x2: "load_32", 0x4: "store_8", 0x6: "store_32"}
        m = ram.get(ident, f"ram{ident:x}")
        if m.startswith("load"):
            return f"{m} r{d}, [0x{im16:04x}]", None
        return f"{m} [0x{im16:04x}], r{a}", None

    return f".word 0x{w:08x}", None


def main(path):
    data = open(path, "rb").read()
    words = [int.from_bytes(data[i:i + 4], "big") for i in range(0, len(data), 4)]

    lines = []
    labeled = set()
    for i, w in enumerate(words):
        _, tgt = decode(w)
        if tgt is not None and tgt < len(words):
            labeled.add(tgt)

    lines.append(f"; {os.path.basename(path)}  反汇编清单")
    lines.append(f"; 共 {len(words)} words ({len(words) * 4} 字节)")
    lines.append("")
    for i, w in enumerate(words):
        if i in labeled:
            lines.append(f"L_{i}:")
        text, _ = decode(w)
        lines.append(f"    {i:4d}: 0x{w:08x}    {text}")

    out = os.path.splitext(path)[0] + ".lst"
    open(out, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print(f"生成: {out}  ({len(words)} words)")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else r"ASM\sd_ddr_probe_cond.bin")
