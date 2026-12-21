# CPU\_Liet2 —— 自研32位多周期CPU

> **目标平台**: 高云 GW5AST-138 (GW5AST-LV138PG484AC1/I0)\
> **前代平台**: GW2AR-18 (已成功运行，本项目为移植升级版本)\
> **设计灵感**: Turing Complete 游戏 Overture/LEG/Symphony 架构

***

## 项目概述

CPU\_Liet2 是一个从零设计的 **32位多周期CPU**，在高云 FPGA 上实现。

- **架构**: 多周期（非流水线），每个时钟周期执行一条指令；访问慢速存储器（DDR3 / SD）时通过 `pc_hold` 暂停流水线等待事务完成
- **流水线状态**: ⚠️ 5级流水线方案已**暂时放弃**（`Assembly line level 5.v` 为空），当前聚焦于稳定可靠的多周期架构
- **前代兼容**: 本项目从 GW2AR-18 移植而来，前代版本已通过验证，可以正常工作
- **当前版本（138K）已实现**: 片外 **DDR3 作为主存**（程序+数据）、**SD 卡启动**（前 4KB→DPB，其余→DDR3）、**HDMI 字符显示**（含运行时调试行）

***

## 目标平台

| 项目      | 型号                 | 资源       |
| ------- | ------------------ | -------- |
| FPGA 芯片 | GW5AST-138B        | 138K LUT |
| 封装      | PG484              | 484 引脚   |
| 速度等级    | C1/I0              | -        |
| 开发工具    | Gowin IDE V1.9.11+ | -        |

***

## 目录结构

```
CPU_Liet2_138K/
├── ASM/                          # 汇编工具链 / 测试程序生成脚本
│   ├── text.asm                  # 汇编源文件（测试程序）
│   ├── text.isa                  # 指令集定义文件 (customasm)
│   ├── text.hex                  # 编译输出的机器码
│   ├── HEX-MI.py                 # hex 转 Memory Initialization 脚本
│   ├── mk_ddr_test.py            # 生成 DDR 读写 OK/NG 测试程序 ddr_test.bin
│   ├── mk_ddr_cnt.py             # 生成 DDR 计数器程序 ddr_cnt.bin（验证数据通路）
│   ├── mk_cond_*.py              # 生成 COND 直比模式测试程序 cond_*.bin
│   ├── mk_sd_ddr_probe_cond.py   # 生成 SD+DDR3 联合探针 sd_ddr_probe_cond.bin
│   └── bin2asm.py                # .bin → .lst 反汇编（核对编码/跳转目标）
├── sd_flash.py                   # SD 卡烧录脚本（python sd_flash.py <bin>）
├── CPU_Liet2_138K/               # FPGA 工程主目录
│   ├── CPU_Liet2.gprj            # Gowin IDE 工程文件
│   └── src/
│       ├── CPU_Liet2_Top.v       # 顶层模块
│       ├── PC.v                  # 程序计数器（支持 hold 暂停）
│       ├── CU.v                  # 控制单元（指令译码）
│       ├── ALU.v                 # 算术逻辑单元
│       ├── RegFile.v             # 寄存器文件 (16×32bit)
│       ├── COND.v                # 条件判断/跳转模块
│       ├── CPU_MODE.v            # cpumode 配置区（CPU 功能位 / ISR 向量 / 定时器）
│       ├── ISR.v                 # 中断控制器（256 项向量表 + 压栈返回地址）
│       ├── Timer/                # 定时器子系统
│       │   ├── LSE.v             # sys_clk 分频 → 32.768kHz 时基
│       │   └── Timer.v           # 32 通道（周期/占空比/中断使能）
│       ├── RAM controller.v      # 内存读写控制器
│       ├── WR_BUS.v              # 写回总线多路选择器
│       ├── IO.v                  # IO 外设控制器
│       ├── SYS_CLK.v             # 系统时钟管理
│       ├── sd_boot_sdio.v        # SD 卡启动控制器（DPB + DDR3 搬运）
│       ├── sd_mmio.v             # 运行时 SD 卡读写（内存映射 0xF000~0xF00F）
│       ├── sd_reader.v           # SDIO 1-bit 底层读写器
│       ├── ddr3/                 # DDR3 子系统
│       │   ├── cpu_ddr_ctrl.v    # CPU 域控制器（取指缓存+load/store+暂停FSM）
│       │   ├── ddr3_subsys.v     # PLL + Gowin DDR3 IP + 4-phase CDC
│       │   └── ddr3_memory_interface/  # Gowin DDR3 IP（加密核）
│       ├── CPU_Liet2.cst         # 物理约束文件
│       ├── gowin_dpb/            # 双端口块 RAM IP（DPB，4KB 指令/数据）
│       ├── gowin_prom/           # PROM IP
│       ├── spi_master/           # SPI 主控制器
│       ├── uart_y/               # UART 模块 (含 FIFO)
│       └── hdmi/                 # HDMI/DVI 视频输出（含字符显示 & 调试行）
│           └── src/
│               ├── top.v         # HDMI 顶层
│               ├── dvi-tx/       # DVI TMDS 发送器
│               ├── video-misc/   # 视频时序 & 字符显示
│               └── gowin_pll/    # PLL IP
├── DIO-IO/                       # 配套 STM32 驱动 (STM32F103)
├── README.md
└── LICENSE
```

***

## 架构总览

### 指令格式 (32-bit)

```
┌──────┬───┬────────┬──────┬───────┬──────┬──────────────┐
│ Mode │ I │ Opcode │ Dest │ ArgA  │ ArgB │  Immediate   │
│31:29 │28 │ 27:24  │23:20 │ 19:16 │ 11:8 │    15:0      │
└──────┴───┴────────┴──────┴───────┴──────┴──────────────┘
I=1: [15:0] = 16 位立即数（覆盖 [15:12] 保留位与 [11:8] ArgB）
I=0: [11:8] = 第二操作数寄存器
```

| Mode\[31:29] | 含义   | 说明                    |
| ------------ | ---- | --------------------- |
| `000`        | IO   | 输入输出操作                |
| `001`        | ALU  | 算术逻辑运算                |
| `010`        | JUMP | 跳转/分支                 |
| `011`        | RAM  | 内存读写                  |
| `100`        | CFG  | CPU 配置（`cpumode`，见下节） |

- **I (Is\_Immediate)**: bit\[28] = 1 时使用 Immediate 字段
- **Opcode**: bit\[27:24]，子操作码（JUMP 模式下即条件码）
- **Dest**: bit\[23:20]，目标寄存器
- **ArgA**: bit\[19:16]，源操作数 A
- **ArgB**: bit\[11:8]（非立即数模式），源操作数 B
- **Immediate**: bit\[15:0]（立即数模式），16位立即数

### 寄存器

- 16 个 32 位通用寄存器 (r0 \~ r15)
- r0 恒为 0（硬件写死）
- r15 (flags) 用作标志寄存器（ALU 比较结果）
- r14 (sp) 预留为栈指针

```mermaid
graph LR
    I["32-bit 指令"] --> M["Mode [31:29]"]
    I --> IM["Is_Immedia [28]"]
    I --> OP["Opcode [27:24]"]
    I --> D["Destination [23:20]"]
    I --> A["Argument_A [19:16]"]
    I --> B["Argument_B [11:8]"]
    I --> IMM["Immediate [15:0]"]
```

```mermaid
graph LR
    OP2["Opcode[3:0]<br/>(ALU 模式)"] --> o0["0 NAND"]
    OP2 --> o1["1 OR"]
    OP2 --> o2["2 AND"]
    OP2 --> o3["3 NOR"]
    OP2 --> o4["4 ADD"]
    OP2 --> o5["5 SUB"]
    OP2 --> o6["6 XOR"]
    OP2 --> o7["7 LSL"]
    OP2 --> o8["8 LSR"]
    OP2 --> o9["9 ASR"]
    OP2 --> o10["10 CMP"]
```

```mermaid
graph TB
    subgraph TOP["CPU_Liet2_Top 顶层模块"]
        direction TB

        subgraph CLK["时钟模块 SYS_CLK"]
            PLL["Gowin_rPLL<br/>→ sys_clk 50M"]
        end

        subgraph FETCH["取指阶段"]
            PC["PC 程序计数器 26bit<br/>(hold 输入可冻结)"]
            DPB["Gowin_DPB 双口RAM 4KB<br/>A口:指令 / B口:数据"]
            DDR_CTRL["cpu_ddr_ctrl<br/>取指行缓存 + load/store + 暂停FSM"]
        end

        subgraph DDRSUB["DDR3 子系统 ddr3_subsys"]
            DDR_PLL["Gowin_PLL_DDR<br/>50M→100M UI + 400M mem"]
            DDR_IP["Gowin DDR3 IP<br/>PHY 校准 → calib_done"]
        end

        subgraph DECODE["译码阶段 CU"]
            CU["CU 控制单元<br/>Mode[31:29] / Opcode[27:24]<br/>Dest / ArgA / ArgB / Imm"]
        end

        MODE_DEC{"Mode 译码<br/>000:IO 001:ALU 010:JUMP 011:RAM 100:CFG"}

        subgraph EXEC["执行阶段"]
            ALU["ALU 算术逻辑单元"]
            COND["COND 条件跳转<br/>直比模式 / r15 标志位模式"]
            RAM_CTRL["RAM_controller<br/>load/store"]
            IO_UNIT["IO 外设模块"]
        end

        subgraph CFG["CPU 配置 cpumode (Mode=100)"]
            CMODE["cond_direct_mode 触发器<br/>cpumode Q0 → Immediate[1]"]
        end

        subgraph MEMIO["存储与外设"]
            SD_BOOT["sd_boot_sdio<br/>启动搬运 DPB+DDR3"]
            SD_MMIO["sd_mmio<br/>运行时 SD 0xF000~0xF00F"]
            SD_READER["sd_reader<br/>SDIO 1-bit 底层"]
            HDMI["hdmi_top<br/>字符显示 + 调试行"]
        end

        subgraph TMR["定时器 / 中断"]
            LSE["LSE 分频器<br/>sys_clk ÷ 824 → 32.768kHz"]
            TIMER["Timer 32 通道<br/>周期 / 占空比 / 独立 ISR 使能 + ISR_ID"]
            ISR["isr 中断控制器<br/>256 项向量表 · 请求上升沿触发"]
        end

        subgraph WB["写回阶段"]
            WR_MUX{"WR_BUS MUX<br/>SD > DDR > DPB > IO > ALU"}
            REG["RegFiles 寄存器堆 16×32bit<br/>Write_EN = reg_wr_en &amp; ~JUMP_MODE"]
        end

        subgraph BOOTREL["启动 / 复位释放"]
            BHC["boot_hold_cnt[3:0]<br/>启动完成后再压 16 拍"]
        end

        DDR3_CHIP[("DDR3 芯片<br/>片外 1GB")]
        SDCARD[("SD 卡")]
    end

    PLL -->|"sys_clk"| PC
    PLL -->|"sys_clk"| DPB
    PLL -->|"sys_clk"| CU
    PLL -->|"sys_clk"| REG
    PLL -->|"clk50"| DDR_CTRL
    DDR_PLL -->|"clk_x1 100M"| DDR_IP

    PC -->|"PC_ADDR"| DDR_CTRL
    PC -->|"PC_ADDR[9:0]"| DPB
    DPB -->|"dpb_instr"| DDR_CTRL
    DDR_CTRL -->|"instr_out(INSTR)"| CU
    DDR_CTRL -->|"pc_hold 冻结PC"| PC
    DDR_CTRL -->|"reg_wr_en"| REG

    CU --> MODE_DEC
    MODE_DEC -->|ALU| ALU
    MODE_DEC -->|JUMP| COND
    MODE_DEC -->|RAM| RAM_CTRL
    MODE_DEC -->|IO| IO_UNIT
    MODE_DEC -->|"100 CPU_Mode_cfg"| CMODE
    CMODE -->|"cond_direct_cmp(优先)"| COND
    CMODE -->|"jump_byte_mode"| PC
    CMODE -->|"timer_wr / timer_cfg"| TIMER
    CMODE -->|"isr_wr / cfg_id / cfg_vec"| ISR

    PLL -->|"sys_clk"| LSE
    LSE -->|"lse_clk 32.768kHz"| TIMER
    TIMER -->|"irq / irq_id[4:0]"| ISR
    TIMER -->|"TMR_RD 计数器回读"| IO_UNIT
    ISR -->|"pc_next / jump"| PC
    ISR -->|"PUSH / push_data"| RAM_CTRL

    REG -->|"A/B_DBUS"| ALU
    REG -->|"Flags=A_DBUS"| COND
    REG -->|"DATA_B / wr_data"| COND
    ALU -->|"WR_BUS_ALU"| WR_MUX
    RAM_CTRL -->|"RAM_OUT_DATA"| WR_MUX
    IO_UNIT -->|"IO_WR_BUS"| WR_MUX
    WR_MUX -->|"WR_BUS"| REG
    COND -->|"jump / jump_addr(组合,单周期)"| PC

    RAM_CTRL -->|"RAM_ADDR/RE/WE/WDATA"| DDR_CTRL
    RAM_CTRL -->|"RAM_ADDR[9:0]"| DPB
    RAM_CTRL -->|"addr 0xF000~"| SD_MMIO
    DDR_CTRL -->|"load_rdata"| RAM_CTRL
    DPB -->|"WR_BUS_RAM"| RAM_CTRL

    DDR_CTRL <-->|"req/ack 4-phase"| DDRSUB
    DDRSUB --> DDR3_CHIP

    SD_BOOT -->|"写 DPB"| DPB
    SD_BOOT -->|"boot 写 DDR"| DDR_CTRL
    SD_BOOT -->|"cpu_hold"| BHC
    BHC -->|"cpu_hold_ext → rst"| PC
    SD_BOOT --> SD_READER
    SD_MMIO --> SD_READER
    SD_READER <--> SDCARD

    IO_UNIT -->|"字符写"| HDMI
    DDRSUB -->|"P / R / X"| HDMI
    SD_BOOT -->|"SD / BDON"| HDMI

    style TOP fill:#ffffff,stroke:#2c3e50,stroke-width:3px
    style DECODE fill:#3498db,color:#ffffff,stroke:#2980b9
    style EXEC fill:#2ecc71,color:#ffffff,stroke:#27ae60
    style MEMIO fill:#f39c12,color:#ffffff,stroke:#e67e22
    style TMR fill:#9b59b6,color:#ffffff,stroke:#8e44ad
    style WB fill:#1abc9c,color:#ffffff,stroke:#16a085
    style BOOTREL fill:#e74c3c,color:#ffffff,stroke:#c0392b
```

### 条件跳转（COND）

COND 有三种工作模式，`cond_direct_cmp` 优先级最高：

| 模式         | 触发条件                            | 比较对象                      | 说明                               |
| ---------- | ------------------------------- | ------------------------- | -------------------------------- |
| 直比模式（新）    | `cpumode Q0` 置 `Immediate[1]=1` | `Flags(A_DBUS)` vs `CMP2` | 一条 JUMP 指令完成比较+跳转，无需先 `cmpi`     |
| 标志位模式（老）   | 未开直比且 `Mode=000`                | r15 的 bit0(EQ) / bit1(LT) | 先 `cmpi` 写 r15，再 `je/jne/jb/jmp` |
| 寄存器比较模式（老） | 其它                              | `Flags` vs `DATA_B`       | 老的 `EQ/NE/LT/LE/GT/GE`           |

直比模式的操作数：

- `Is_Immedia=1`：`CMP2 = wr_data`，即 **Destination 字段**指向的寄存器（由 RegFiles 写端口读出），跳转目标放 `Immediate[15:0]`
- `Is_Immedia=0`：`CMP2 = DATA_B`（Argument\_B 寄存器），跳转目标放 Destination 寄存器

条件码（`Opcode[3:0]`，无符号比较）：

| Opcode | 条件  | 判定式                 |
| ------ | --- | ------------------- |
| `0001` | EQ  | `CMP_EQ`            |
| `1001` | NE  | `~CMP_EQ`           |
| `0010` | LT  | `CMP_LT`            |
| `0011` | LE  | `CMP_LT \| CMP_EQ`  |
| `1010` | GE  | `~CMP_LT`           |
| `1011` | GT  | `~CMP_LT & ~CMP_EQ` |
| `1000` | JMP | 恒跳                  |

- 比较器拆成高低 16 位并行：`EQ = HI_EQ & LO_EQ`，`LT = HI_LT | (HI_EQ & LO_LT)`
- `jump` / `jump_addr` 为**纯组合、单周期**，PC 在 negedge 直接装载，不插等待拍
- `RegFiles.Write_EN = reg_wr_en & ~JUMP_MODE`：跳转指令不写目的寄存器（否则直比模式会把第二操作数寄存器写坏）

直比模式指令编码（生成脚本 `ASM/mk_cond_*.py`）：

```
instr = ((0x50 | cond) << 24) | (rB << 20) | (rA << 16) | target
        │        │                  │           │            └ Immediate 跳转目标(字地址)
        │        │                  │           └──────────── ArgA = 被比较的寄存器 rA
        │        │                  └──────────────────────── Dest = rB（imm=1 时作为第二操作数）
        │        └─────────────────────────────────────────── Opcode = 条件码 (0001/1001/0010/…)
        └──────────────────────────────────────────────────── 0x50 = Mode 010 + Is_Immedia 1
```

### cpumode 配置指令

`cpumode <配置区>, <参数>, [值]`：Mode=`100`，Opcode=`0000`，
`Destination[23:20]` 即**配置区地址 ADDR**（共 16 个区）。

- `Is_Immedia=1`：值取 `Immediate[15:0]`
- `Is_Immedia=0`：值取 `A_DBUS`（Destination 字段指向的寄存器，适用于 32 位数据）

#### 配置区分配

| ADDR     | 名称（ISA 别名）                       | 参数         | 作用                                                      |
| -------- | -------------------------------- | ---------- | ------------------------------------------------------- |
| 0        | `CFG_CPU`                        | —          | CPU 功能位：`bit1` COND 直比、`bit2` 跳转字节地址、`bit3` **时间功能区使能** |
| 1        | `CFG_ISR_ID`                     | —          | **影子中断号**：`Data` 整块存入，供 ADDR=3 提交时取低 8 位做表索引            |
| 2        | `CFG_ISR`                        | 中断号 `ArgA` | 一条指令形式：中断号 `0~15`，`[入口字地址]`                              |
| 3        | `CFG_ISR_VEC`                    | —          | 提交形式：中断号取 `CFG_ISR_ID` 的影子值，`Data[25:0]`=入口字地址            |
| 4 / 5    | `CFG_TMR0_PER` / `CFG_TMR0_DUTY` | 通道 0\~7    | 通道 0\~7 的周期 / 占空比                                       |
| 6 / 7    | `CFG_TMR1_PER` / `CFG_TMR1_DUTY` | 通道 8\~15   | 通道 8\~15 的周期 / 占空比                                      |
| 8 / 9    | `CFG_TMR2_*`                     | 通道 16\~23  | 同上                                                      |
| 10 / 11  | `CFG_TMR3_*`                     | 通道 24\~31  | 同上                                                      |
| 12 \~ 15 | `CFG_TMR0_ISR` ~ `CFG_TMR3_ISR`  | 通道分组       | 中断设置：`bit15` 使能、`bit[7:0]` ISR\_ID（0\~255）                |

- 复位后 `time_en=0`，**ADDR 4\~15 全部忽略**，必须先 `cpumode CFG_CPU, [CPU_TIME_EN]` 才生效（只门控配置写，不停止已运行的定时器）
- 定时器配置字：`{通道[31:27], 寄存器[26:25], 9'b0, 值[15:0]}`，寄存器 `00`=周期、`01`=占空比、`10`=中断设置

#### CPU 功能位（ADDR=0）

| 位              | ISA 别名            | 值示例                                                 | 功能                       |
| -------------- | ----------------- | --------------------------------------------------- | ------------------------ |
| `immediate[1]` | `CPU_COND_DIRECT` | `cpumode CFG_CPU, [CPU_COND_DIRECT]` = `0x90000002` | COND 直比模式                |
| `immediate[2]` | `CPU_JUMP_BYTE`   | `0x90000004`                                        | 跳转目标按字节地址装载（PC 入口右移 2 位） |
| `immediate[3]` | `CPU_TIME_EN`     | `0x90000008`                                        | 时间功能区使能（ADDR 4\~15）      |

- 复位默认全 0（老程序行为不变）
- 当前测试程序统一使用 **不开 `CPU_JUMP_BYTE`、跳转目标写字地址** 的约定

### 定时器与中断

#### 定时器（`src/Timer/Timer.v`）

- **32 个通道**，每通道两个 16 位寄存器：周期计数器 `per`、PWM 占空比 `dty`
- 每通道独立中断配置：`isr_en`（使能）+ `isr_id[7:0]`（上报的中断号，0\~255）
- 时基来自 `LSE`（`src/Timer/LSE.v`）：`sys_clk ÷ 824` → **32.768 kHz**，50% 占空比
- 计数在 `lse_clk` 域，边沿经 `sync[2:0]` 两级同步 + 边沿检测后，在 `sys_clk` 域置 `pend[ch]`
- 仲裁：最低通道优先，`irq` 电平 + `irq_id` 上报；`timer_ack`（= ISR 跳转）清 `pend[ch_sel]`

| 配置  | 写法                                                   |
| --- | ---------------------------------------------------- |
| 周期  | `cpumode CFG_TMR0_PER, 0, [0x4000]`（16384 拍 ≈ 0.5 s） |
| 占空比 | `cpumode CFG_TMR0_DUTY, 0, [0x2000]`                 |
| 开中断 | `cpumode CFG_TMR0_ISR, 0, [TMR_ISR_EN \| 5]`         |

#### 中断链路

```
timer.irq / irq_id → isr.isr_j(isr_req & ~pc_hold) → 上升沿
                   → PUSH 返回地址 (pc_now，即被打断指令的下一条) 到硬件 Stack
                   → pc_next = 向量表[isr_id] → PC 装载（最高优先）
ret                → 弹栈返回
timer_ack = isr_jump → 清 pend
```

- 向量表 **256 项**，两种写入口的方式：

| 方式 | 写法 | 可用中断号 | 说明 |
| --- | --- | --- | --- |
| 一条指令 | `cpumode CFG_ISR, 5, [入口字地址]` | `0~15` | 中断号只能放 `ArgA[3:0]` |
| 号址分离（推荐） | `cpumode CFG_ISR_ID, r1` → `cpumode CFG_ISR_VEC, [入口字地址]` | `0~255` | 中断号用完整 32 位寄存器传，不与地址挤同一个值 |

```asm
; 号 200 → 入口 0x300
mov  r1, 200
cpumode CFG_ISR_ID, r1       ; ADDR=1 写影子中断号
cpumode CFG_ISR_VEC, [0x300] ; ADDR=3 提交入口地址
; 定时器侧同样写 200
cpumode CFG_TMR0_ISR, 0, [TMR_ISR_EN | 200]
```

- 入口地址范围 `0x000~0x3FF`（DPB 指令区）；`.bin` 必须用 NOP 填到该地址，否则 SD 上那块还是旧内容
- 中断服务程序里 `push/pop` 需自行保存现场，硬件只压返回地址
- 实际能挂多少个 ISR 取决于入口代码放在哪：DPB 只有 1024 字，装满后其余入口要放 DDR3（响应会慢几拍）

#### 定时器计数器回读

`tmr_rd`（IO 指令，Opcode `1101`）读回定时器内部寄存器：

| 选择           | 内容                 |
| ------------ | ------------------ |
| `TMR_SEL=00` | 当前计数 `cnt[ch]`     |
| `TMR_SEL=01` | 周期 `per[ch]`       |
| `TMR_SEL=10` | 占空比 `dty[ch]`      |
| `TMR_SEL=11` | `{isr_en, 7'b0, isr_id[7:0]}`（`bit15` 使能，`bit[7:0]` 中断号） |

```asm
tmr_rd r4, 0b000001          ; 读通道 0 的计数
tmr_rd r4, [0b000001]        ; 立即数形式：bit[6:5]=寄存器选择，bit[4:0]=通道
```

### 跳转目标要自己换算

默认（不开 `CPU_JUMP_BYTE`）硬件**不做**字节地址 → word 地址的换算。customasm 的标签是
字节地址（每条指令 4 字节），汇编里的跳转目标要自己除以 4：

```
halt:
    nop
    jmp [(halt/4)]      ; 除以 4 得到 word 地址
```

写 `/2` 会跳到两倍远处，是错的。

RTL 里另有 `CPU_JUMP_BYTE`（`CFG_CPU` 的 `immediate[2]`）模式：置 1 后 `PC` 在装载前把
目标 `>>2`（`jump_byte_mode`），此时标签可以直接写字节地址。两种约定不要混用：
**现有测试程序全部使用"不开 JUMP\_BYTE + 字地址"**，ISR 向量也写字地址。

## 硬件平台与存储系统

### 存储器地址映射（word 地址，32 位字）

| 地址范围                | 介质                  | 说明                              |
| ------------------- | ------------------- | ------------------------------- |
| `0x0000` – `0x03FF` | **DPB**（片内双端口块 RAM） | 4KB / 1024 字，启动程序驻留区，取指 + 数据均走此 |
| `0x0400` – …        | **DDR3**（片外）        | 主存，程序与数据                        |
| `0xF000` – `0xF00F` | SD 卡 MMIO           | 运行时读写 SD 卡的寄存器窗口                |

区域判定（在 `cpu_ddr_ctrl` 中）：

- 取指：`pc_in_ddr = |pc_addr[25:10]`，即 `pc_addr >= 0x400` 时取指走 DDR3
- 数据：`ddr_region = (ram_addr[31:10] != 0) && !sd_region`，即地址 `>= 0x400` 且不在 SD MMIO 区时走 DDR3
- DPB 的 B 口写使能被 `~sd_region & ~ddr_region` 门控：SD / DDR 区的 store **不会**误写进 DPB

### DDR3 子系统

分两层，跨 `clk50`（CPU 域，50MHz）与 `clk_x1`（DDR UI 域，100MHz）两个时钟域，用 **4-phase 握手 + 2FF 同步器**通信：

1. **`ddr3_subsys`**（clk50 域）
   - `Gowin_PLL_DDR`：50MHz → 100MHz（UI 时钟）+ 400MHz（mem 时钟）
   - `Gowin DDR3 IP`：PHY 校准，输出 `init_calib_complete` → `calib_done`
   - 复位链放在独立的 `clk50` 上（~10us 计数释放），不依赖 IP 自己的 `clk_out`，避免"clk\_out 不起 → 复位不释放 → 不校准"的死锁
   - 把 CPU 侧的 `req` 翻译成 IP 的 `app_cmd/app_addr/app_wdf_data/app_wdf_mask`，把读回的 256-bit 行数据和 `ack` 同步回 clk50
2. **`cpu_ddr_ctrl`**（sys\_clk / clk50 域）—— CPU 与 DDR 之间的桥梁
   - **取指缓存**：PC 进入 DDR 区且 cache miss → 读一整行（256-bit = 8 字）缓存，按 `pc_addr[2:0]` 选字输出指令；命中则零等待直接输出
   - **load/store**：`data_need` 触发 → 发 4-phase 请求；写时按字选生成 32-bit 字节掩码（`~(0xF << word_sel*4)`，0=写 1=屏蔽）；读回后按字选移位截取目标字
   - **暂停 FSM**：`ST_IDLE → ST_BUSY（发请求等 ack）→ ST_DROP（捕获读数据）→ ST_REL（释放 PC / 写回寄存器）→ IDLE`
   - 所有请求均被 `calib_done` 门控，校准未完成不发请求

#### CPU 暂停信号（DDR 访问期间冻结流水线）

`cpu_ddr_ctrl` 产生三个信号接回 CPU：

| 信号             | 接到                  | 作用                      | 逻辑                                  |
| -------------- | ------------------- | ----------------------- | ----------------------------------- |
| `pc_hold`      | `PC.hold`           | 冻结 PC（=1 时不 +1）         | `IDLE ? need : (REL ? 0 : 1)`       |
| `reg_wr_en`    | `RegFiles.Write_EN` | stall 期间禁写寄存器，防错/旧值写入   | `REL ? 1 : (IDLE ? !data_need : 0)` |
| `instr_freeze` | 内部冻结 `ddr_instr_r`  | stall 期间保持当前指令，不让下一条溜进来 | `data_need && (st != REL)`          |

`PC` 在 `negedge clk` 采样 `hold`（电平敏感），`pc_hold` 组合自状态寄存器 `st`（posedge 更新），正好在 negedge 采到稳定值，无亚稳态。

#### 一次 load 的完整时序

```
CPU 执行 load → RAM_RE=1, addr∈DDR区 → data_need=1
  → pc_hold=1 (PC冻结), reg_wr_en=0 (不写回), instr_freeze=1 (保持指令)
  → FSM 发 req, ST_BUSY 等 DDR (几十~几百ns)
  → ack=1 → ST_DROP 捕获 cap_word ← ack_rdata (按字选移位)
  → ST_REL: pc_hold=0 (PC+1), reg_wr_en=1 (目标寄存器 ← cap_word)
  → 下一条指令
```

> store 也走完整 FSM（虽不返回数据），等写被 DDR 接受才退休，保证后续 load 能读到新值。

### SD 卡启动流程（`sd_boot_sdio`）

上电时 `sd_boot_cpu_hold` 把 CPU 拉在复位，搬运完成后释放：

1. 进 **`B_RST`**：先复位 `sd_reader` 重新做卡初始化——不复位会沿用旧 `card_type`，复位后读卡失败（"复位有时不重载"）
2. 初始化 SD 卡
3. 读 **LBA0\~7**（前 4KB）→ 写入 **DPB** word `0x000`\~`0x3FF`
4. 读完 LBA7 后进入 **`B_WAITD`**：等 `ddr_calib_done`（最多 0.5s 超时）——防止 DDR 校准慢于 8 扇区读取而提前放弃
5. 读 **LBA8+** → 写入 **DDR3**（从 word `0x400` 开始）
6. `boot_done=1`，撤 `sd_boot_cpu_hold`
7. **`boot_hold_cnt` 再压 16 拍**后才释放 `rst`：`cpu_hold_ext = sd_boot_cpu_hold | ~(&boot_hold_cnt)`，`rst = ~rsti | cpu_hold_ext`

> **写入约定**：`ASM/*.bin` 写入 SD 时按 512 字节扇区补齐，**超出文件长度的地址不会被写**，
> 卡上保留旧内容。程序里最远的代码（例如放在 `0x300` 的 ISR）必须用 NOP 一路填到那个地址，
> 否则跳过去执行的是上次残留的指令。

> 第 7 步是必须的：`sd_boot` 一撤 hold，DPB 写入 / DDR 事务还没完全收尾，直接放 CPU 会吞掉最前面 1~2 条指令的写回（实测 `mov r7,1` 丢失，r7 读到 0）。
>
> `B_FAIL` 失败路径同样会置 `boot_done=1`，所以 `BDON:1` 只代表启动流程结束，不代表加载成功。

**烧录 SD 卡**（管理员 PowerShell）：

```
python sd_flash.py <bin>            # 自动算扇区数 = max(8, ceil(len/512))
python sd_flash.py <bin> <sectors> <drive>   # 可指定扇区数和物理盘
```

脚本把 `<bin>` 按 512 字节切片：前 8 扇区 → DPB，第 9 扇区起 → DDR3。

> ⚠️ **Verilog 改动必须重烧 FPGA 比特流**：关闭 Gowin IDE → 删除 `impl/` 和 `impl/temp/` → 重新全量综合/布局布线 → 烧录。只烧 SD 卡不会改变 FPGA 逻辑。

### HDMI 调试行

屏幕 `char_row 2` 显示运行时状态：`SD:x BDON:x T:xx C:x P:x R:x X:x`

`hdmi_debug_state` 位映射：

| 位         | 信号               | 屏幕     | 含义                            |
| --------- | ---------------- | ------ | ----------------------------- |
| `[15:12]` | `sd_card_stat`   | `SD`   | SD 卡状态                        |
| `[11]`    | `x1_seen`        | `X`    | clk\_x1 是否翻转（sticky 锁存，校准后可靠） |
| `[10]`    | `ddr_rst_n`      | `R`    | DDR 复位是否释放                    |
| `[9]`     | `ddr_calib_done` | `C`    | PHY 校准是否完成                    |
| `[8]`     | `boot_done`      | `BDON` | SD 启动是否完成                     |
| `[7:6]`   | `2'b00`          | —      | 预留                            |
| `[5:4]`   | `sd_card_type`   | `T`    | SD 卡类型                        |
| `[3]`     | `pll_lock`       | `P`    | DDR PLL 是否锁定                  |
| `[2:0]`   | `sd_boot_dbg`    | —      | 启动状态机调试                       |

DDR 故障定位决策表：

| P | R | X | C | 结论                      |
| - | - | - | - | ----------------------- |
| 0 | – | – | – | PLL 未锁定（时钟源 / `.reset`） |
| 1 | 0 | 0 | 0 | 复位未释放（计数未启动）            |
| 1 | 1 | 0 | 0 | clk\_x1 未翻转（IP 时钟链问题）   |
| 1 | 1 | 1 | 0 | 时钟复位 OK，PHY 校准失败（引脚/时序） |
| 1 | 1 | 1 | 1 | DDR 正常工作                |

***

## 使用方法

### 环境要求

- Gowin IDE (推荐 v1.9.11 以上版本)
- **Sipeed Tang Mega 138K** 开发板（GW5AST-LV138PG484AC1/I0，载 1GB DDR3）
- [customasm](https://github.com/hlorenzi/customasm.git) 汇编器工具（传统汇编流程）
- Python 3.x（运行 `sd_flash.py` 烧录 SD 卡、`ASM/mk_*.py` 生成测试程序）
- iverilog（可选，`F:\tool\iverilog\bin\iverilog.exe`，用于不改比特流的语法/逻辑仿真验证）

### 编译与烧录步骤

1. 导入 `CPU_Liet2.gprj` 到 Gowin IDE，设置顶层为 `CPU_Liet2_Top`
2. 综合、布局布线，生成比特流并**烧录 FPGA**（Verilog 改动必须走这步，见上文警告）
3. 准备程序二进制：用 `ASM/mk_*.py` 生成 `.bin`，或 customasm 汇编后转 bin
4. **烧录 SD 卡**（管理员 PowerShell，目标为 SD 卡物理盘如 `\\.\PhysicalDrive3`）：
   ```
   python sd_flash.py ASM\ddr_cnt.bin
   ```
   前 4KB → DPB，其余 → DDR3；插卡上电即自动启动

### 测试程序

| 程序                      | 生成脚本                          | 用途                                                   |
| ----------------------- | ----------------------------- | ---------------------------------------------------- |
| `ddr_cnt.bin`           | `ASM/mk_ddr_cnt.py`           | DDR 数据通路计数器：读→+1→写回→回读显示，`VAL` 自增即读写正常               |
| `ddr_test.bin`          | `ASM/mk_ddr_test.py`          | DDR 全套 OK/NG 测试（RAM/ROM/RW/RUN）                      |
| `cond_demo.bin`         | `ASM/mk_cond_demo.py`         | COND 直比模式六条件（EQ/NE/LT/LE/GE/GT）逐条验证                  |
| `cond_prim.bin`         | `ASM/mk_cond_prim.py`         | 边界值比较（0/最大数/跨高低 16 位边界）                              |
| `cond_counter.bin`      | `ASM/mk_cond_counter.py`      | 用 `jb` 单调比较做循环计数（延迟循环不能用 `jne` 判边界）                  |
| `cond_reg_test.bin`     | `ASM/mk_cond_reg_test.py`     | `imm=0` 模式：第二操作数取 ArgB 寄存器                           |
| `cond_jump.bin`         | `ASM/mk_cond_jump.py`         | 无条件/条件跳转目标地址正确性                                      |
| `sd_ddr_probe_cond.bin` | `ASM/mk_sd_ddr_probe_cond.py` | SD + DDR3 联合探针（首行 `SD+DDR PROBE V3`），用直比 COND 校验回读数据 |

> `ASM/bin2asm.py` 可把 `.bin` 反汇编成 `.lst`，用来核对编码与跳转目标。

## 图灵完备性说明

本项目的设计目标是实现一个图灵完备的CPU，这意味着它能够模拟任何图灵机的行为，具有执行任意可计算函数的能力。通过实现基本的算术逻辑运算、条件跳转和内存访问功能，我们的5级流水线CPU可以执行复杂的算法和程序。设计灵感来源于Turing Complete游戏，该游戏引导玩家从基本逻辑门开始逐步构建复杂的计算系统。

## 项目灵感

本项目的设计灵感主要来源于 [Turing Complete](https://turingcomplete.game/) 游戏，特别是游戏中的Overture架构。Turing Complete是一款教育类游戏，引导玩家从基本的逻辑门（如NAND门）开始，逐步构建复杂的逻辑电路，直至完成一个完整的CPU。该游戏展示了计算机架构、汇编语言和电子元件的工作原理，是本项目的重要参考。

## 开源协议

本项目采用 MIT 许可证，详情请参见 LICENSE 文件。

## 项目状态

**当前阶段**: 138K 平台基础功能已跑通（CPU + DPB + DDR3 主存 + SD 卡启动 + HDMI 显示），DDR3 数据通路已验证可用

### 已完成

- [x] 基础指令集实现 (R型、I型指令)
- [x] ALU 算术逻辑单元
- [x] 寄存器文件 (16×32 位，r0 恒 0，r15 标志位)
- [x] 程序计数器（支持 `hold` 暂停）
- [x] 控制单元 / 条件判断单元
- [x] 内存控制器 + 双端口 RAM（DPB，4KB）集成
- [x] IO 接口模块（UART / SPI / DIO / HDMI 字符输出）
- [x] **片外 DDR3 作为主存**（程序 + 数据，256-bit 行缓存取指 + load/store）
- [x] **SD 卡启动**（前 4KB→DPB，其余→DDR3，含 DDR 校准等待）
- [x] **HDMI 运行时调试行**（P/R/X/C/SD/BDON 状态位）
- [x] 多周期 CPU 对慢速存储器的暂停机制（`pc_hold` / `reg_wr_en` / `instr_freeze`）
- [x] **COND 直接比较模式**（`cpumode Q0` 开启，单周期六条件跳转，不依赖 r15）
- [x] **跳转偏移**（`cpumode Q0[2]` 独立开关，硬件把 label 的字节地址 `>>2`，汇编不用写 `/2`）
- [x] **启动后延迟 16 拍释放复位**（`boot_hold_cnt`），修首条指令写回丢失
- [x] **32 通道定时器**（`Timer.v`，每通道 16 位周期计数器 + 16 位 PWM 占空比）
- [x] **LSE 时基**（`LSE.v`，`sys_clk ÷ 824` → 32.768 kHz，Timer 内部两级同步保留）
- [x] **中断系统**（`isr.v` 256 项向量表 + 硬件栈返回地址，`ret` 返回；`cpumode CFG_ISR_ID/CFG_ISR_VEC` 配置）
- [x] **每通道独立中断**（`isr_en` + `isr_id[7:0]` 独立配置，仲裁最低通道优先）
- [x] **时间功能区使能位**（`CPU_TIME_EN`，ADDR 4\~15 统一门控）
- [x] **定时器寄存器回读**（`tmr_rd`，读 `cnt / per / dty / {isr_en,isr_id}`）

### 进行中

- [ ] DDR3 程序驻留验证（当前 `ddr_cnt` 在 DPB 运行、数据在 DDR；下一步把程序主体搬到 DDR 运行）
- [ ] DDR 校准偶发不过（屏幕 `C:0`）：重新 Place & Route 后可恢复，根因未定位
- [ ] 时序约束优化（`DPB→COND→PC` 组合路径 slack 为负，但 `sys_clk` 未加约束，报告数值不可信）
- [ ] 资源使用优化
- [ ] 分支预测机制
- [ ] LSE 分频系数核对（板上实测中断周期比 `27 MHz/824` 推算值快约 1.85 倍，疑为 50 MHz 晶振，待 GAO 量 `lse_clk` 确认后改 `DIV`）

### 待实现

- [ ] 完整的异常处理
- [ ] `timer_pwm[31:0]` 映射到 GPIO 输出
- [ ] SYS\_CLK 域时基定时器（可复用 ADDR=1 之外的扩展配置区）
- [ ] 扩展指令集

### 修复记录（138K DDR bring-up）

| 问题                                | 根因                                                                                                                                       | 修复                                                                                   |
| --------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| 启动时 DDR 区 store 误写进 DPB           | DPB B 口写使能未区分区域                                                                                                                          | `wreb = RAM_WE & ~sd_region & ~ddr_region`                                           |
| 启动在读 8 扇区后就放弃，不读 DDR              | DDR 校准（\~几 ms）慢于 8 扇区读取（\~1–2 ms），`calib_done` 未就绪                                                                                       | 新增 `B_WAITD` 状态：读完 LBA7 后等 `ddr_calib_done`，0.5s 超时                                  |
| 复位死锁风险                            | `ddr_rst_n` 由 IP 自己的 `clk_out` 计数产生，clk\_out 不起则永不释放                                                                                     | 复位链移到独立的 `clk50` 域（\~10us 计数），与官方 demo 一致                                            |
| `X` 指示恒 0（假阴性）                    | `x1_alive = &x1_cnt` 是 10ns 组合脉冲，未同步进像素时钟域被漏采                                                                                            | 改为 sticky 电平锁存（`x1_seen`，复位释放后计数到顶永久置 1）                                             |
| **DDR load 读回恒 0，VAL 不自增**        | `cpu_ddr_ctrl` 在 `ST_BUSY` 看到 ack 的同一拍就采样 `ack_rdata`，但 `ddr3_subsys` 的 `ack_rdata` 在 ack 上升沿之后一拍才更新 → 永远采到旧值（上电为 0）                     | 把 `cap_word` / `fetch_line` 的捕获从 `ST_BUSY` 移到 `ST_DROP`（ack 已高一拍，`ack_rdata` 稳定）     |
| 上电头几条指令写回被吞（`mov r7,1` 后 r7 仍为 0） | `sd_boot` 撤 `cpu_hold` 时 DPB 写入 / DDR 事务尚未收尾，CPU 立刻运行                                                                                    | 顶层加 `boot_hold_cnt[3:0]`，再压 16 拍才释放 `rst`                                            |
| 启动期普通指令写回被误伤                      | `cpu_ddr_ctrl` 的 `reg_wr_en` 在启动期非 IDLE 时被拉 0                                                                                            | `reg_wr_en = (!data_need) \|\| (st == ST_REL)`                                       |
| 复位后 SD 卡有时不重载                     | 复位直接进读卡，`sd_reader` 沿用旧 `card_type`，读卡失败                                                                                                 | 复位分支先进 `B_RST`，先复位 `sd_reader` 重新做卡初始化                                               |
| DDR 读命令偶发丢失                       | `app_en` 未等 IP `app_rdy` 就撤销；采样早一拍                                                                                                       | 加 `cmd_accepted` 握手：`app_en` 真实拉高一拍再采 `ready`，接受后才撤                                  |
| COND 直比模式下目的寄存器被写坏                | 跳转指令仍走写回，`Destination` 被当作结果寄存器写入                                                                                                        | `Write_EN = reg_wr_en & ~JUMP_MODE`                                                  |
| 屏幕 `C/P/R/X` 显示假值                 | 调试位未接真实信号                                                                                                                                | `ddr3_subsys` 输出 `dbg_clk = {pll_lock, ddr_rst_n, x1_seen}` 接顶层重排                    |
| ISR 放在 `0x100` 不执行                | `.bin` 只有 560 字节，补齐到 1024 字节后只写了 `0x000~0xFF`，卡上 `0x100` 之后仍是旧内容                                                                         | 用 NOP 把 `.bin` 填到 ISR 地址（现在整份 4096 字节写满前 4KB）                                        |
| 屏幕多行文字挤成一行                        | `char_display` 只在 DPB 内容里遇到 `0x0A` 才换行，程序从没写过换行符                                                                                         | 每行末尾写 `0x0A`；显示区为 DPB `0x00~0xFF`（共 8 行 × 128 列）                                     |
| 定时器中断周期比配置值快                      | 按视频帧估算约 0.27 s（配置 0.5 s），与 50/27 比例吻合，疑板上晶振为 50 MHz                                                                                      | 待用 GAO 量 `lse_clk` 确认后把 `LSE.v` 的 `DIV` 改为 1526                                      |
| **中断返回后跳过一条指令**                   | `ISR.v` 压栈用 `pc_now+1`，但 `PC_ADDR` 在中断那一拍已经指向下一条（正在执行的指令是 `PC_ADDR-1`），多 +1 就跳过了被打断指令的下一条；仿真里 `ret` 之后 `jmp` 被跳过，PC 顺着 NOP 走进 ISR 造成重复进入 | `push_data = pc_now`（`jump_byte_mode` 时 `pc_now<<2`），`iverilog` 复现/验证：每次中断 `r3` 只 +1 |
| **`cpumode` 顺带清掉一个寄存器**           | `Write_EN = reg_wr_en & ~JUMP_MODE` 未排除 CFG 模式，而 CFG 指令的 `Dest` 是配置区号；ALU `EN=0` 时 `Result=0`，于是配置指令把 `Dest` 指向的寄存器清 0（ADDR=2 清 `r2`、ADDR=3 清 `r3`、ADDR=4 清 `r4`、ADDR=15 清 `r15`） | `Write_EN` 增加 `& ~CPU_Mode_cfg`；仿真中 `r2` 保持为 1 验证 |

> 最后一项用 iverilog 行为级仿真（给 Gowin DDR3 IP 写 stub 模型）复现并定位，修复后 T1–T5（读写、部分字掩码、未写地址、DDR 取指）全部 PASS。

## 贡献指南

欢迎提交Issue和Pull Request来改进项目。对于重大变更，请先开Issue或者邮箱讨论变更内容。

## 致谢

感谢Gowin半导体提供的开发工具和FPGA器件支持。
感谢 [customasm](https://github.com/hlorenzi/customasm.git) 项目的开发者，为我们提供了优秀的汇编器工具。
感谢Turing Complete游戏的开发者，为我提供了构建CPU的教育性指导。

## 联系方式

邮箱：\[<hanqi38@outlook.com>]
如有问题或建议，请通过Issue或邮箱联系我。
