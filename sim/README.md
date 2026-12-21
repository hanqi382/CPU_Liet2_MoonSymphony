# 仿真验证工具链（sim / netlist / icarus / prj）

> **作用**: 本工程不依赖 FPGA 单板调试，而是用三类开源仿真/综合工具对 RTL 做**离线验证**：
> Icarus Verilog（行为仿真）、Yosys（逻辑综合/网表检查）、Verilator（交互式仿真）。
> 四个目录分别承担验证流水线的不同环节。

---

## 一、sim/ —— Icarus Verilog 行为仿真

用 `iverilog` 编译 RTL + testbench，逐拍打印 PC/INSTR/写回、捕获 `hdmi_str` 输出，
再经 Python 脚本把字符流还原成屏幕画面，用于在 PC 上复现 FPGA 显示。

| 文件 | 说明 |
| ---- | ---- |
| [tb_cpu.v](file:///F:/project/FPGA/CPU_Liet2_138K/sim/tb_cpu.v) | CPU 核心仿真 testbench（从 `main.hex` 载入指令到 DPB 行为模型） |
| `tb_ddr_sd.v` / `tb_store.v` / `tb_trace.v` | DDR3/SD、store、trace 专项 testbench |
| `cpu_sim_top.v` | 仿真顶层 |
| `main.hex` / `program.hex` | 载入的指令/程序 |
| `sim.cmd` | 仿真控制脚本 |
| `dis.py` | 反汇编 |
| `dec_screen.py` | 把仿真输出字符流解码成屏幕画面 |
| `*.vvp` / `*.vcd` | 编译产物 / 波形 |
| `*_out.txt` / `*.png` | 仿真输出文本 / 还原出的屏幕截图 |

```powershell
iverilog -g2012 -o tb_cpu.vvp tb_cpu.v cpu_sim_top.v   # 编译
vvp tb_cpu.vvp > tb_out.txt                            # 运行
python dec_screen.py                                   # 还原屏幕
```

---

## 二、netlist/ —— Yosys 逻辑综合

用 `yosys` 对单个模块做综合并导出 JSON 网表，检查语法/逻辑正确性与资源规模。

`.ys` 脚本（每个模块一个）例如 [ALU.ys](file:///F:/project/FPGA/CPU_Liet2_138K/netlist/ALU.ys)：

```tcl
read_verilog -sv -formal -overwrite {workspace}/CPU_Liet2_138K/src/ALU.v
design -reset-vlog; proc;
write_json {workspace}/netlist/ALU.json
```

覆盖模块：`ALU` `PC` `COND` `Timer` `ISR` `CPU_ALU` `cpu_sim_top` `CPU_Liet2_Top` 等
（对应 `.json` 为网表，`.log` 为综合日志）。

---

## 三、icarus/ —— Icarus 编译产物

`iverilog` 编译出的 `.vvp` 可执行仿真文件（`ALU.vvp`、`TB_ALU.vvp`），
是 `sim/` 测试的中间产物缓存目录。

---

## 四、prj/ —— Verilator 交互式仿真

`prj/simulation/verilator/` 下为各模块（`CPU_Liet2_Top`、`PC`、`TB_ALU`、`cpu_sim_top`）的
**Verilator 交互式仿真 harness**（`verilator_sim_server.cpp` + nlohmann/json），
用于把 RTL 编译成 C++ 模型做更高速的交互式仿真。

---

## 五、验证流程总览

```
RTL (.v) ──► yosys (netlist/)        逻辑综合 / 网表检查
        ──► iverilog (sim/ + icarus/) 行为仿真 + 屏幕还原
        ──► verilator (prj/)          交互式仿真
        ──► Gowin IDE (CPU_Liet2_138K/) 综合+布局布线+位流 → 上板
```