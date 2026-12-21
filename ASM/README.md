# ASM —— 汇编工具链与测试程序集

> **作用**: CPU\_Liet2 的汇编层。用 [customasm](https://github.com/hlorenzi/customasm) 语法编写
> 测试/启动程序，编译为 `.bin` 机器码后经 SD 卡加载到 FPGA 上运行。
> 本目录是整个工程中**最早、最底层**的软件入口，其它所有上层工具（C 编译器 `CC/`、C 演示 `C/`）
> 最终都生成 customasm 文本再交回这里定义的指令集。

---

## 一、核心文件

| 文件 | 说明 |
| ---- | ---- |
| [text.isa](file:///F:/project/FPGA/CPU_Liet2_138K/ASM/text.isa) | **指令集定义文件**（customasm `#ruledef`），汇编器按此把助记符编码成 32 位机器码 |
| `*.asm` | 汇编源文件（测试程序） |
| `*.bin` | 编译出的机器码（32 位字，SD 卡启动/烧录用） |
| `*.hex` | 十六进制文本格式机器码（仿真载入用） |
| `*.lst` | 反汇编列表（核对编码与跳转目标） |
| `sdboot.asm` / `sdboot.bin` | **SD 卡启动引导程序**（上电后由硬件 `sd_boot_sdio` 搬运进 DPB+DDR3 执行） |

---

## 二、指令集总览（text.isa）

指令为 32 位，按高 3 位 `Mode` 分为 5 大类（详见根目录 README 的指令格式图）。

| Mode | 类别 | 助记符 |
| ---- | ---- | ------ |
| `000` IO | 输入输出 | `nop` `in` `keyboard` `time_0` `time_1` `counter` `out` `outdio` `sys_uart_tx` `sys_uart_rx` `tmr_rd` `hdmi_str` `screen` |
| `001` ALU | 算术逻辑 | `nand` `or` `and` `nor` `add` `sub` `xor` `lsl` `lsr` `asr` `cmp` `mov` `neg` `not` |
| `010` JUMP | 跳转/分支 | `jmp` `je` `jne` `jb` `jae` `jbe` `ja` `jl` `jge` `jle` `jg`（含 `IF_*` 变体） |
| `011` RAM | 内存/栈 | `load_8/16/32` `pload` `store_8/16/32` `pstore` `pop` `push` `call` `ret` |
| `100` CFG | CPU 配置 | `cpumode`（CPU 功能位 / ISR 向量 / 定时器周期·占空比·中断） |

- **寄存器**：`r0`(zr, 恒 0) `r1~r12` `r13`(帧指针) `r14`(sp) `r15`(flags)。
- **立即数**：`[u16]` 形式；跳转/`call` 目标为**字地址**，标签需 `label/4` 换算。
- **CFG 区**（见 [text.isa](file:///F:/project/FPGA/CPU_Liet2_138K/ASM/text.isa) 顶部常量）：
  - `CFG_CPU`：功能位 `CPU_COND_DIRECT` / `CPU_JUMP_BYTE` / `CPU_TIME_EN`；
  - `CFG_ISR` / `CFG_ISR_ID` / `CFG_ISR_VEC`：中断向量配置；
  - `CFG_TMR0~3_PER/DUTY/ISR`：32 通道定时器配置。

---

## 三、测试程序

本目录积累了大量验证用例，分两类：

**1. 直接手写的 `.asm`**（语法清晰、用于功能验证）：

| 程序 | 验证内容 |
| ---- | -------- |
| `hello.asm` | Hello World（HDMI + UART 双路输出） |
| `text.asm` | 基础文本输出 |
| `cond*.asm` | 条件跳转（直比模式 / r15 标志位模式） |
| `call*.asm` / `nestcall*.asm` / `callret_test.asm` | 调用/返回/嵌套调用 |
| `loaduse_test.asm` / `jump_byte_test.asm` | 装载使用 / 字节跳转 |
| `main_imm.asm` / `main_imm2.asm` / `main_nopush.asm` | 立即数、压栈行为 |
| `put5_test.asm` / `putram_test.asm` / `stackram_test.asm` / `sp_test.asm` | 栈与 RAM |
| `disp_ram_test.asm` | 显示 + RAM |
| `timer_isr_test.asm` | 定时器中断 |
| `sd_*.asm` | SD 卡读写（`sd_probe` `sd_ddr_test` `sd_rw_test` 等） |
| `c_call_test.asm` / `c_diag.asm` | C 调用约定 / 诊断 |

**2. Python 生成器 `mk_*.py`**：按参数化逻辑生成测试 `.bin`（如 `mk_ddr_cnt.py` → `ddr_cnt.bin`、
`mk_cond_*.py` → `cond_*.bin`、`mk_sd_ddr_probe_cond.py` → `sd_ddr_probe_cond.bin` 等）。

---

## 四、辅助脚本

| 脚本 | 说明 |
| ---- | ---- |
| `HEX-MI.py` | `.hex` → Memory Initialization 文件（供 FPGA 存储 IP 初始化） |
| `bin2asm.py` | `.bin` → `.lst` 反汇编（核对编码/跳转目标） |
| `check_enc.py` | 指令编码校验 |

---

## 五、编译与烧录流程

```powershell
# 1. 用 customasm 汇编（需已安装 customasm）
customasm hello.asm -f binary -o hello.bin

# 2. 烧录到 SD 卡（裸写 LBA0，前 8 扇区 = 4KB）
#    或直接调用根目录脚本（默认刷 sdboot.bin）
python ..\sd_flash.py hello.bin
```

- SD 卡启动机制：上电后 `sd_boot_sdio` 把 SD 卡**前 4KB** 搬运到片内 DPB、其余搬入 DDR3，
  随后从 DPB `word 0` 开始取指执行。
- 注意：烧录脚本直接写物理盘 `PhysicalDrive`，需管理员权限（脚本会自动触发 UAC 提权）。