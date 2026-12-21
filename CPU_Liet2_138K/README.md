# CPU\_Liet2\_138K —— FPGA RTL 主工程

> **作用**: 整个项目的核心——在高云 **GW5AST-138** 上实现的 32 位多周期 CPU 的 Verilog RTL 工程。
> 顶层模块 [CPU_Liet2_Top.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CPU_Liet2_Top.v)
> 集成了 DDR3 主存、SD 卡启动、HDMI 字符显示、定时器/中断、UART、DIO 等全部外设。

---

## 一、顶层模块

[CPU_Liet2_Top.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CPU_Liet2_Top.v) 的主要端口：

| 端口组 | 方向 | 说明 |
| ------ | ---- | ---- |
| `clk_in` / `clk_modk` / `rsti` | in | 时钟输入 / 复位 |
| `OUT[7:0]` / `DIO_OUT` / `DIO_OUT_EN` | out | 通用输出 / DIO 外设 |
| `tx` / `rx` | out/in | UART |
| `sdclk` / `sdcmd` / `sddat0` | - | SD 卡 SDIO 1-bit |
| `tmds_*` | out | HDMI/DVI TMDS 差分输出 |
| `ddr_*` | - | DDR3 接口（地址/数据/DQS/DM 等） |

---

## 二、源码目录结构（`src/`）

| 模块 | 说明 |
| ---- | ---- |
| [PC.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/PC.v) | 程序计数器（26bit，支持 `hold` 暂停取指） |
| [CU.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CU.v) | 控制单元（译码 Mode/Opcode/操作数） |
| [ALU.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/ALU.v) | 算术逻辑单元（NAND/OR/AND/NOR/ADD/SUB/XOR/移位/CMP） |
| [RegFile.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/RegFile.v) | 寄存器文件（16×32bit，r0 恒 0） |
| [COND.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/COND.v) | 条件跳转（直比模式 / r15 标志位模式） |
| [CPU_MODE.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CPU_MODE.v) | cpumode 配置区（功能位 / ISR 向量 / 定时器） |
| [ISR.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/ISR.v) | 中断控制器（256 项向量表 + 压栈返回地址） |
| [Stack.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/Stack.v) | 硬件栈 |
| [RAM controller.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/RAM%20controller.v) | 内存读写控制器 |
| [WR_BUS.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/WR_BUS.v) | 写回总线多路选择器 |
| [IO.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/IO.v) | IO 外设控制器 |
| [SYS_CLK.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/SYS_CLK.v) | 系统时钟管理 |
| [sd_boot_sdio.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/sd_boot_sdio.v) | SD 卡启动控制器（DPB + DDR3 搬运） |
| [sd_mmio.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/sd_mmio.v) | 运行时 SD 卡读写（内存映射 `0xF000~0xF00F`） |
| `sd_card.v` / `sd_boot.v` | SD 卡其它版本控制器 |
| `Assembly line level 5.v` | 5 级流水线方案（已暂时放弃，当前为多周期） |

### 子目录

| 目录 | 说明 |
| ---- | ---- |
| `Timer/` | 定时器子系统：[LSE.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/Timer/LSE.v)（分频 → 32.768kHz 时基）、[Timer.v](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/Timer/Timer.v)（32 通道周期/占空比/中断） |
| `ddr3/` | DDR3 子系统：`cpu_ddr_ctrl.v`（取指缓存+load/store+暂停 FSM）、`ddr3_subsys.v`（PLL+DDR3 IP+4 相 CDC）、`ddr3_memory_interface/`（Gowin DDR3 IP 加密核） |
| `sd_sdio/` | SDIO 底层：[sd_reader.sv](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/sd_sdio/sd_reader.sv)、`sdcmd_ctrl.sv` |
| `hdmi/` | HDMI/DVI 视频输出（`top.v` + DVI TMDS 发送器 + 字符显示 + PLL），见 `hdmi/src/` |
| `gowin_dp/` `gowin_dpb/` `gowin_prom/` | 高云存储 IP（双端口块 RAM / PROM） |
| `spi_master/` | SPI 主控制器 IP |
| `uart_y/` | UART（`fifo.v` `uart_rx/tx/tick/top.v`） |

---

## 三、约束文件

| 文件 | 说明 |
| ---- | ---- |
| [CPU_Liet2.cst](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CPU_Liet2.cst) | 物理约束（引脚分配，多个 `.bak` 为合并历史备份） |
| [CPU_Liet2.sdc](file:///F:/project/FPGA/CPU_Liet2_138K/CPU_Liet2_138K/src/CPU_Liet2.sdc) | 时序约束（DDR3 时钟等） |

---

## 四、构建与综合

工程文件为 `CPU_Liet2.gprj`（Gowin IDE）。命令行综合/布局布线：

```powershell
# 综合 + 布局布线 + 生成位流
gw_sh build_all.tcl        # 等价: open_project + run all
```

- 综合日志：`syn_run.log`；布局布线日志：`pnr_run.log`。
- 最终位流产物：`.gowin_mcp/runs/*/artifacts/ao_0.fs`（下载到 FPGA 的位流文件）。
- 其它辅助脚本：`build_syn.tcl` / `build_pnr.tcl` / `build_dbg_pc.tcl` 等为分阶段构建脚本。

---

## 五、地址映射

| 区域 | 地址 | 说明 |
| ---- | ---- | ---- |
| 片内 DPB | 字 `0x000 - 0x3FF`（4KB） | 指令/数据（A 口指令、B 口数据） |
| DDR3 | 字 `>= 0x400`（字节 `>= 0x1000`） | 主存（程序 + 数据） |
| SD MMIO | `0xF000 - 0xF00F` | 运行时 SD 卡读写 |