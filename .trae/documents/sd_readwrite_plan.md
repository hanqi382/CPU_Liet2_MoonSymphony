# SD 卡运行时读写（内存映射 load/store）实施方案

## 需求
SD 卡启动已成功（屏幕显示 "SD BOOT OK!"）。现需让 CPU 程序能在运行时**读写 SD 卡扇区**，且尽量复用现有 `load`/`store` 访存指令，不新增指令。

## 仓库调研结论

### 现有架构
- `CPU_Liet2_Top.v`：`sd_reader #(.CLK_DIV(1))` 用 SDIO 1-bit（`sdclk`/`sdcmd`/`sddat0`），初始化卡 + CMD17 读扇区。`sd_boot_sdio` 在启动时读 8 扇区写入指令 RAM（`Gowin_DPB` A 口），完成后释放 `cpu_hold`。
- `sd_reader.sv`：**只读**。状态机 `CMD0→CMD8→CMD55/41→CMD2→CMD3→CMD7→CMD16→CMD17→READING/READING2`，DAT0 数据接收 FSM（`RWAIT/RDURING/RTAIL/RDONE/RTIMEOUT`）。`sddat0` 声明为 `input`（只读）。`sdcmd` 已由 `sdcmd_ctrl.sv` 用三态驱动（`sdcmdoe ? sdcmdout : 1'bz`），可发任意命令号。
- CPU 访存：`CU.v` 译码 `Mode[31:29]` + `Opcode[27:24]`。`Mode=011` → `RAM_MODE` → `RAM_controller` 产生 `RAM_RE/RAM_WE/RAM_ADDR`。`Gowin_DPB` B 口只用 `RAM_ADDR[9:0]`（1024×32），**高位 `[15:12]` 完全空闲**。
- `load_8/16/32` / `store_8/16/32` 已在 `text.isa` 定义，支持 `[{adr:u16}]` 立即数寻址 → **无需改 ISA 或汇编器**。
- 启动阶段 `sd_boot` 独占 `rstart/rsector`；启动完成（`sd_boot_done=1` / `cpu_hold=0`）后 `sd_reader` 停在 `CMD17` 空闲态，可被运行时模块接管。`sddat0` 在 `top.v` 已声明 `inout`，改内部为三态驱动**无需改 `.cst`**。

### 关键约束
- SD 写必须：主机驱动 DAT0（三态输出）发 1 起始位 + 512 字节 + 2 字节 CRC16 + 1 停止位，然后等卡回数据响应 token，再等 DAT0 释放高电平（编程忙）。
- CRC16（多项式 0x1021）必须正确，否则卡拒绝写入。用硬件 LFSR 实时计算。
- CPU 单周期访存，SD 传输慢（ms 级）→ 必须用**命令/状态寄存器 + 轮询**解耦，不能让 load 直接阻塞等 SD。

## 内存映射（CPU 16 位地址，`RAM_ADDR[15:12]==4'hF` 选通 SD 区）

| 地址 | 寄存器 | 读 | 写 |
|------|--------|----|----|
| `0xF000` | SD_STATUS / SD_CMD | bit0=busy, bit1=done(W1C), bit2=error, bit3=card_ok | 1=触发读扇区, 2=触发写扇区 |
| `0xF004` | SD_LBA | 当前 LBA | 32 位扇区号 |
| `0xF008` | SD_BUF_IDX | 当前索引 | 字节索引 0–511（访问 DATA 后自增） |
| `0xF00C` | SD_BUF_DATA | 读出索引处字节 | 写入索引处字节（索引自增） |

主 RAM `0x0000–0x03FF` 不受影响。

## 软件流程示例（读扇区 N 并显示到 HDMI）
```
mov r1, N
store_32 [0xF004], r1     ; LBA = N
mov r1, 1
store_32 [0xF000], r1     ; cmd = read
poll:
  load_32 r2, [0xF000]    ; 读状态
  ; 检查 bit1(done)，未就绪则 jmpi poll
mov r3, 0
store_32 [0xF008], r3     ; idx = 0
mov r4, 0                 ; 屏显位置
rdloop:
  load_8 r5, [0xF00C]     ; 取字节，idx 自增
  hdmi_str r4, r5         ; 显示
  addi r4, r4, 1
  ; idx < 512 继续
```
写扇区同理：先填满 512 字节到 BUF_DATA，再写 cmd=2，轮询 done。

## 涉及文件与改动

### 1. 新建 `src/sd_sdio/sd_reader.sv` —— 增加写能力（原地修改，保持读接口不变）
- `sddat0` 端口 `input` → `inout`，加三态：`assign sddat0 = sddatoe ? sddatout : 1'bz;`，读时 `sddatoe=0` 用 `sddat0` 输入，写数据阶段 `sddatoe=1`。
- 新增写端口：`input wstart; input [31:0] wsector; output wbusy; output wdone;` 以及写数据输入流 `input inena; input [8:0] inaddr; input [7:0] inbyte;`（镜像读的 `outen/outaddr/outbyte`）。
- 状态机新增 `CMD24`/`WRITING` 分支：发 CMD24（arg = LBA，SDHC 用扇区号否则 `<<9`）→ 等响应 → 进入 DAT0 发送 FSM。
- 新增 DAT0 发送 FSM（与现有读 FSM 互斥）：在 `sdclk` 下降沿移位输出（卡在上升沿采样）：起始位 0 → 512 字节（来自 `inbyte`，按 `inaddr` 取）→ 2 字节 CRC16 → 停止位 1 → 释放三态 → 等卡数据响应 token（`xxx0abc1`）→ 等 DAT0 回到高（忙结束）→ `wdone=1`。出错（响应 token 非 0xx1 或超时）→ `werror`。
- CRC16：16 位 LFSR（poly `16'h1021`），在发送 512 数据字节时实时更新，发完 512 字节后连续移出 16 位 CRC。
- 初始化流程末尾加一条 `CMD59`（arg=0，关闭数据 CRC 校验）作为兼容冗余；CRC16 仍正确计算，双保险。
- **读接口完全不变**，`sd_boot_sdio` 无需改动。

### 2. 新建 `src/sd_mmio.v` —— CPU 内存映射接口 + 512B 扇区缓冲
- 端口：`clk, rst`；CPU 侧 `addr[15:0], we, re, wdata[31:0], rdata[31:0]`；SD 侧接 `sd_reader` 的读流（`outen/outaddr/outbyte`）和写流（`inena/inaddr/inbyte`），以及 `rstart/rsector/rdone`、`wstart/wsector/wdone/werror`、`card_type`。
- 扇区缓冲：512×8 双口 RAM（推断 `reg [7:0] buf [0:511]`，CPU 口异步读/同步写，SD 口独立读/写）。
- 寄存器：`status`（busy/done/error/card_ok）、`lba[31:0]`、`buf_idx[8:0]`。
- CPU 写 `0xF000`=1 → 清 done/error，置 busy，脉冲 `rstart`，等 `rdone` → 把 `outbyte` 按 `outaddr` 写入缓冲（这期间持续接收）→ done。
- CPU 写 `0xF000`=2 → 置 busy，脉冲 `wstart`，`sd_reader` 写阶段通过 `inena` 来取字节：`inbyte = buf[inaddr]`，每取一个自增 → 等 `wdone` → done；`werror` → error。
- CPU 读 `0xF00C` → 返回 `buf[buf_idx]`，`buf_idx` 自增；写 → `buf[buf_idx]=wdata[7:0]`，自增。

### 3. 修改 `src/CPU_Liet2_Top.v`
- 例化 `sd_mmio`。
- 地址译码：`wire sd_region = (RAM_ADDR[15:12] == 4'hF);`
- `Gowin_DPB` B 口写门控：`.wreb(RAM_WE & ~sd_region)`，避免 SD 区 store 污染主 RAM；地址在 SD 区时可置 `adb` 为 0。
- 读数据 mux：把送入 `RAM_controller` 的 `RAM_out` 改为 `sd_region ? sdmmio_rdata : WR_BUS_RAM`，使 `load` 在 SD 区拿到寄存器/缓冲数据。
- `sd_reader` 的 `rstart/rsector` 仲裁：启动阶段（`sd_boot_cpu_hold`）由 `sd_boot` 驱动，运行时由 `sd_mmio` 驱动：
  ```
  assign sd_rstart  = sd_boot_cpu_hold ? sd_boot_rstart  : sdmmio_rstart;
  assign sd_rsector = sd_boot_cpu_hold ? sd_boot_rsector : sdmmio_rsector;
  ```
  读数据流 `sd_outen/outaddr/outbyte` 同时喂给 `sd_boot` 和 `sd_mmio`（启动后 `sd_boot` 忽略）。写流仅 `sd_mmio` 用。
- `sd_reader` 端口 `sddat0` 仍连 `inout sddat0`（top 已声明 inout）。

### 4. `.gprj` 同步
- 把 `src/sd_mmio.v` 加入两个工程文件（`CPU_Liet2.gprj` 根 + `impl/gwsynthesis/CPU_Liet2.prj`），确认 `sd_reader.sv` 仍在列表。

### 5. 测试程序 `ASM/sd_rw_test.asm` + 生成脚本
- 程序：读扇区 0 的前 16 字节到 HDMI 显示（验证读）；把一段已知字符串写入扇区 8，再读回显示（验证写 + 读回一致）。
- 用现有 `mk_sdboot.py` 同样的编码方式生成 `sd_rw_test.bin`，刷到 SD 卡 LBA0 测试。

## 实现步骤（依赖序）
1. 修改 `sd_reader.sv`：加三态 DAT0 + CMD24 写状态机 + CRC16 + 写端口 → CLI 综合验证语法。
2. 新建 `sd_mmio.v`：寄存器 + 缓冲 + 命令 FSM → 单独语法检查。
3. 改 `CPU_Liet2_Top.v`：例化 + 地址译码 + 仲裁 mux → CLI 综合通过。
4. 同步 `.gprj` / `.prj` 文件清单。
5. 重新 CLI 综合，确认零 ERROR。
6. 写 `sd_rw_test.asm` + 生成 bin → 管理员刷 SD 卡。
7. IDE PnR（删 `impl\temp`）+ 下载，确认 `[V3]`（或新版本标记）生效，实测屏幕输出。

## 依赖与注意事项
- `sd_reader` 是第三方 IP（WangXuan95），原地修改需小心不破坏现有读时序（已验证可用）。读路径保持不变，只新增写路径与 DAT0 三态。
- `sd_boot_sdio` 完全不动，保证启动功能不回退。
- CRC16 必须正确；若实测写失败，先查响应 token（可把 `werror`/token 映到 HDMI 调试行诊断）。
- 地址约定（字/字节）以现有 `load`/`store` 对主 RAM 的用法为准；SD 区寄存器按 `RAM_ADDR` 低 4 位译码，测试时若读回不对再微调译码位。

## 验证
- CLI 综合 `GowinSynthesis.exe -prj impl\gwsynthesis\CPU_Liet2.prj` → 无 ERROR。
- 硬件：插卡上电，先确认启动显示 "SD BOOT OK!"（启动路径未坏）。
- 运行测试程序：屏幕应显示扇区 0 前 16 字节（读 OK）；写扇区 8 再读回应显示写入的字符串（写 OK）。
- 管理员 `python check_sd.py` 读扇区 8 回 PC，对比写入内容（端到端验证）。

## 风险与对策
- **写时序不工作**：SD 写对 DAT0 相位/CRC 敏感。对策：先仿真/上板抓 `card_stat` + 新增的写状态诊断位（映到 HDMI 状态行），定位卡在命令、数据还是忙等待。
- **DAT0 三态冲突**：写结束必须及时释放 `sddatoe`，否则与卡驱动冲突。对策：FSM 严格在发送完停止位后释放，读阶段恒为高阻。
- **启动期与运行期争用 sd_reader**：用 `sd_boot_cpu_hold` 仲裁，确保启动完成才放行 MMIO。
- **地址译码与 load 延迟不匹配**：SD 寄存器用异步读（组合逻辑），比 DPB 的寄存读更快，不会更差；实测若 `load` 拿到旧值，改为寄存读匹配 DPB 延迟。
