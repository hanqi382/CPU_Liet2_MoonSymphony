import struct
p = r"F:\project\FPGA\CPU_Liet2_138K\C\Demo0\build\main.bin"
data = open(p, "rb").read()
n = len(data)//4
print(f"size={len(data)} bytes, {n} instrs")
for i in range(n):
    w = struct.unpack(">I", data[i*4:i*4+4])[0]
    mode = (w>>29)&7
    imm = w & 0xFFFF
    argb = (w>>8)&0xF
    arga = (w>>16)&0xF
    dest = (w>>20)&0xF
    op = (w>>24)&0xF
    if mode == 0:
        names = {1:"in",2:"out",3:"keyboard",4:"screen",5:"time_0",6:"time_1",7:"counter",8:"sys_uart_tx",9:"sys_uart_rx",10:"outdio",11:"hdmi_str",13:"tmr_rd"}
        desc = f"IO.{names.get(op,str(op))} dest={dest} a={arga} b={argb} imm={imm}"
    elif mode == 1:
        names = {0:"nand",1:"or",2:"and",3:"nor",4:"add",5:"sub",6:"xor",7:"lsl",8:"lsr",9:"asr",10:"cmp"}
        desc = f"ALU.{names.get(op,str(op))} dest={dest} a={arga} b={argb} imm={imm}"
    elif mode == 2:
        names = {1:"je",2:"jb",3:"jbe",4:"jl",5:"jle",9:"jne",10:"jae",11:"ja",12:"jge",13:"jg",8:"jmp"}
        desc = f"JUMP.{names.get(op,str(op))} dest={dest} a={arga} b={argb} imm={imm} (word={imm>>2})"
    elif mode == 3:
        names = {0:"load_8",1:"load_16",2:"load_32",3:"pload",4:"store_8",5:"store_16",6:"store_32",7:"pstore",8:"pop",9:"push",10:"call",11:"ret"}
        desc = f"RAM.{names.get(op,str(op))} dest={dest} a={arga} b={argb} imm={imm} (word={imm>>2})"
    elif mode == 4:
        desc = f"CFG dest={dest} a={arga} b={argb} imm={imm}"
    else:
        desc = f"mode={mode} op={op}"
    print(f"[{i:3d}] 0x{i*4:04X}  {w:08X}  {desc}")
