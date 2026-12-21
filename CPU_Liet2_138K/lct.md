CPU_Liet2 整体架构
```mermaid
graph TB
    subgraph TOP["CPU_Liet2_Top 顶层模块"]
        direction TB

        subgraph CLK["时钟模块 SYS_CLK"]
            OSC["Gowin_OSC 内部振荡器"]
            PLL["Gowin_rPLL 锁相环<br/>→ sys_clk 50M"]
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
            CMODE["cpu_modereg 配置寄存器<br/>ADDR=0 CPU 功能位 (bit1 直比 / bit2 跳转字节 / bit3 时间使能)<br/>ADDR=1 影子中断号  ADDR=2/3 ISR 向量表  ADDR=4~15 定时器"]
        end

        subgraph TMRSYS["定时器 / 中断（新增）"]
            LSE["LSE 分频器<br/>sys_clk ÷ 824 → 32.768kHz"]
            TIMER["Timer 32 通道<br/>per / dty / isr_en / isr_id"]
            ISR["isr 中断控制器<br/>向量表 256 项（号 0~255）"]
        end

        subgraph MEMIO["存储与外设"]
            SD_BOOT["sd_boot_sdio<br/>启动搬运 DPB+DDR3"]
            SD_MMIO["sd_mmio<br/>运行时 SD 0xF000~0xF00F"]
            SD_READER["sd_reader<br/>SDIO 1-bit 底层"]
            HDMI["hdmi_top<br/>字符显示 + 调试行"]
        end

        subgraph WB["写回阶段"]
            WR_MUX{"WR_BUS MUX<br/>SD > DDR > DPB > IO > ALU"}
            REG["RegFiles 寄存器堆 16×32bit<br/>Write_EN = reg_wr_en &amp; ~JUMP_MODE"]
        end

        subgraph BOOTREL["启动 / 复位释放"]
            BHC["boot_hold_cnt[3:0]<br/>启动完成后再压 16 拍<br/>→ cpu_hold_ext"]
        end

        DDR3_CHIP[("DDR3 芯片<br/>片外 1GB")]
        SDCARD[("SD 卡")]
    end

    %% 时钟
    PLL -->|"sys_clk"| PC
    PLL -->|"sys_clk"| DPB
    PLL -->|"sys_clk"| CU
    PLL -->|"sys_clk"| REG
    PLL -->|"clk50"| DDR_CTRL
    PLL -->|"clk50"| DDRSUB
    DDR_PLL -->|"clk_x1 100M"| DDR_IP

    %% 取指
    PC -->|"PC_ADDR"| DDR_CTRL
    PC -->|"PC_ADDR[9:0]"| DPB
    DPB -->|"dpb_instr"| DDR_CTRL
    DDR_CTRL -->|"instr_out(INSTR)"| CU
    DDR_CTRL -->|"pc_hold 冻结PC"| PC
    DDR_CTRL -->|"reg_wr_en"| REG

    %% 译码 → 执行
    CU --> MODE_DEC
    MODE_DEC -->|ALU| ALU
    MODE_DEC -->|JUMP| COND
    MODE_DEC -->|RAM| RAM_CTRL
    MODE_DEC -->|IO| IO_UNIT

    %% 数据通路
    REG -->|"A/B_DBUS"| ALU
    REG -->|"Flags=A_DBUS"| COND
    REG -->|"DATA_B"| COND
    REG -->|"wr_data=Dest寄存器(第二操作数)"| COND
    REG -->|"data_in"| RAM_CTRL
    REG -->|"OUT_CPU"| IO_UNIT
    ALU -->|"WR_BUS_ALU"| WR_MUX
    RAM_CTRL -->|"RAM_OUT_DATA"| WR_MUX
    IO_UNIT -->|"IO_WR_BUS"| WR_MUX
    WR_MUX -->|"WR_BUS"| REG
    COND -->|"jump/jump_addr(组合,单周期)"| PC

    %% COND 模式选择
    CU -->|"Mode/Opcode/Is_Immedia/Imm"| CMODE
    MODE_DEC -->|"100 CPU_Mode_cfg"| CMODE
    CMODE -->|"cond_direct_cmp(优先)"| COND
    CMODE -->|"jump_byte_mode"| PC
    CMODE -->|"timer_wr / timer_cfg"| TIMER
    CMODE -->|"isr_wr / isr_cfg_id / isr_cfg_vec"| ISR

    %% 定时器 → 中断 → PC
    PLL -->|"sys_clk"| LSE
    LSE -->|"lse_clk 32.768kHz"| TIMER
    TIMER -->|"irq / irq_id[4:0]"| ISR
    TIMER -->|"TMR_RD(计数/周期/占空比回读)"| IO_UNIT
    ISR -->|"pc_next / jump(最高优先)"| PC
    ISR -->|"PUSH / push_data(返回地址)"| RAM_CTRL

    %% RAM 访问 → 三区域仲裁
    RAM_CTRL -->|"RAM_ADDR/RE/WE/WDATA"| DDR_CTRL
    RAM_CTRL -->|"RAM_ADDR[9:0]"| DPB
    RAM_CTRL -->|"addr 0xF000~"| SD_MMIO
    DDR_CTRL -->|"load_rdata"| RAM_CTRL
    DPB -->|"WR_BUS_RAM"| RAM_CTRL

    %% DDR3 4-phase 跨时钟握手
    DDR_CTRL <-->|"req/ack 4-phase"| DDRSUB
    DDRSUB --> DDR3_CHIP

    %% SD 启动 & 运行时
    SD_BOOT -->|"写 DPB"| DPB
    SD_BOOT -->|"boot 写 DDR"| DDR_CTRL
    SD_BOOT -->|"cpu_hold"| BHC
    BHC -->|"cpu_hold_ext → rst"| PC
    BHC -->|"rst"| REG
    SD_BOOT --> SD_READER
    SD_MMIO --> SD_READER
    SD_READER <--> SDCARD

    %% HDMI 调试
    IO_UNIT -->|"字符写"| HDMI
    DDRSUB -->|"dbg_clk: pll_lock / ddr_rst_n / x1_seen → P R X"| HDMI
    SD_BOOT -->|"SD 状态 / BDON / boot_dbg"| HDMI
```
RTL 模块连接图（端口级，替代综合网表截图）
```mermaid
graph TB
    CLK["SYS_CLK<br/>sys_clk · clk50"]

    subgraph CORE["CPU 核心数据通路"]
        PC["PC<br/>rst · hold · pc_jump_en<br/>pc_out[25:0]"]
        DPB["Gowin_DPB<br/>A口 指令 · B口 数据"]
        CU["CU<br/>Instructio → Mode · Opcode · Dest · ArgA · ArgB · Imm"]
        ALU["CPU_ALU<br/>EN · imm · Opcode · A · B · Immediate"]
        CONDN["cond<br/>Flags · DATA_B · wr_data · Immediate<br/>cond_direct_cmp"]
        RAMC["RAM_controller<br/>RAM_en · Opcode · addr · imm · Immediate"]
        MUX{"WR_BUS MUX<br/>SD · DDR · DPB · IO · ALU"}
        REG["RegFiles<br/>Write_EN = reg_wr_en &amp; ~JUMP_MODE<br/>A_DBUS · B_DBUS · wr_data"]
    end

    subgraph STORE["存储与外设"]
        DDRC["cpu_ddr_ctrl<br/>取指行缓存 + load/store + 暂停FSM"]
        DDRS["ddr3_subsys<br/>PLL + DDR3 IP + 4-phase"]
        SDB["sd_boot_sdio<br/>B_RST→B_READ→B_WAITD→B_WRITE"]
        SDM["sd_mmio<br/>0xF000~0xF00F"]
        SDR["sd_reader<br/>SDIO 1-bit"]
        IO["IO<br/>UART · SPI · DIO"]
        HDMI["hdmi_top<br/>字符 + 调试行"]
    end

    CLK -->|"sys_clk"| PC
    CLK -->|"sys_clk"| CU
    CLK -->|"sys_clk"| REG

    PC -->|"pc_out"| DPB
    PC -->|"pc_addr"| DDRC
    DPB -->|"dpb_instr"| DDRC
    DDRC -->|"instr_out"| CU
    DDRC -->|"pc_hold"| PC
    DDRC -->|"reg_wr_en"| REG

    CU -->|"Mode · Opcode · Imm"| ALU
    CU -->|"Mode · Opcode · Imm"| CONDN
    CU -->|"Mode · Opcode · Imm"| RAMC
    CU -->|"Mode · Opcode"| IO

    REG -->|"A_DBUS · B_DBUS"| ALU
    REG -->|"Flags · DATA_B · wr_data"| CONDN
    ALU -->|"WR_BUS_ALU"| MUX
    RAMC -->|"RAM_OUT_DATA"| MUX
    IO -->|"IO_WR_BUS"| MUX
    MUX -->|"WR_BUS"| REG

    CONDN -->|"jump · jump_addr"| PC
    RAMC -->|"ADDR · RE · WE"| DPB
    RAMC -->|"ADDR · RE · WE"| DDRC
    DDRC <-->|"req / ack"| DDRS
    DDRC -->|"load_rdata"| RAMC

    SDB -->|"boot 写 DPB"| DPB
    SDB -->|"boot 写 DDR"| DDRC
    SDB --> SDR
    SDM --> SDR
    SDM -->|"0xF000 区 load/store"| RAMC
    RAMC -->|"字符/端口写"| IO
    IO --> HDMI
    DDRS -->|"P · R · X"| HDMI
    SDB -->|"SD · BDON"| HDMI

    classDef core fill:#E5FFF2,stroke:#0FDC78,color:#004D26
    classDef mem fill:#F7F7F8,stroke:#9CA3AF,color:#1F2937
    classDef focus fill:#0FDC78,stroke:#02743B,color:#004D26
    class PC,REG core
    class CONDN focus
    class DPB,DDRC,DDRS,SDB,SDM,SDR,IO,HDMI mem
```
指令执行流程
```mermaid
graph LR
    A["取指<br/>PC → DPB/DDR3 → INSTR"] --> B["译码<br/>CU 解析指令字段"]
    B --> C{"Mode 选择"}
    C -->|"001"| D["ALU 运算<br/>结果写回寄存器"]
    C -->|"010"| E["条件跳转<br/>jump → PC"]
    C -->|"000"| G["IO 操作<br/>UART/SPI/HDMI"]
    C -->|"011"| F{"RAM 地址区域"}
    F -->|"DPB 区 0~0x3FF"| F1["DPB 读写<br/>单周期完成"]
    F -->|"DDR3 区 ≥0x400"| F2["DDR3 事务<br/>pc_hold 暂停, 等 ack"]
    F -->|"SD MMIO 0xF000~"| F3["SD 卡读写<br/>pc_hold 暂停"]
    F2 --> F4["数据返回<br/>写回寄存器"]
    F1 --> H["写回<br/>WR_BUS MUX → RegFile"]
    F3 --> H
    F4 --> H
    D --> H
    G --> H
    H --> A
```
DDR 访问暂停时序（load 为例）
```mermaid
graph LR
    S0["CPU 执行 load<br/>RAM_RE=1, addr∈DDR"] --> S1["data_need=1<br/>pc_hold=1 冻结PC<br/>reg_wr_en=0 禁写<br/>instr_freeze 保持指令"]
    S1 --> S2["FSM: IDLE→BUSY<br/>发 req 给 DDR3"]
    S2 --> S3["BUSY 等 ack<br/>(DDR 读延迟 几十~几百ns)"]
    S3 --> S4["ack=1 → DROP<br/>捕获 cap_word ← ack_rdata"]
    S4 --> S5["REL: pc_hold=0<br/>PC+1, reg_wr_en=1<br/>目标寄存器 ← cap_word"]
    S5 --> S6["下一条指令"]
```
COND 条件跳转的三种模式
```mermaid
graph TB
    J0["JUMP 指令<br/>Mode=010 → JUMP_MODE=1"] --> SEL{"cond_direct_cmp<br/>cpumode Q0 的 Immediate[1]"}
    SEL -->|"=1 直比模式"| D1["CMP1 = Flags (A_DBUS = rA)<br/>CMP2 = imm ? wr_data(Dest) : DATA_B"]
    SEL -->|"=0 且 Mode=000"| F1["标志位模式<br/>cmpi 写 r15: bit0=EQ bit1=LT<br/>jcc 只查 r15"]
    SEL -->|"=0 其它"| R1["寄存器比较模式<br/>Flags 与 DATA_B 比较"]

    D1 --> D2["比较器拆高低 16 位并行<br/>EQ = HI_EQ &amp; LO_EQ<br/>LT = HI_LT | (HI_EQ &amp; LO_LT)<br/>(无符号)"]
    D2 --> D3{"Condition = Opcode[3:0]"}
    D3 -->|"0001 EQ"| O1["CMP_EQ"]
    D3 -->|"1001 NE"| O2["~CMP_EQ"]
    D3 -->|"0010 LT"| O3["CMP_LT"]
    D3 -->|"0011 LE"| O4["CMP_LT | CMP_EQ"]
    D3 -->|"1010 GE"| O5["~CMP_LT"]
    D3 -->|"1011 GT"| O6["~CMP_LT &amp; ~CMP_EQ"]
    D3 -->|"1000 JMP"| O7["恒 1"]
    O1 --> JOUT["jump 组合输出<br/>单周期生效, 不打拍"]
    O2 --> JOUT
    O3 --> JOUT
    O4 --> JOUT
    O5 --> JOUT
    O6 --> JOUT
    O7 --> JOUT
    F1 --> JOUT
    R1 --> JOUT
    JOUT --> ADDR["jump_addr<br/>imm=1 → Immediate (word 地址)<br/>否则 → wr_data"]
    ADDR --> PCX["PC 在 negedge 装载目标地址<br/>无等待拍 · 不做字节换算"]
```
启动 → 复位释放 → 首条指令
```mermaid
graph LR
    T0["上电 / rsti=0"] --> T1["sd_boot_sdio 进 B_RST<br/>先复位 sd_reader 重新做卡初始化<br/>(修: 复位后不再用旧 card_type)"]
    T1 --> T2["B_READ: LBA0~7 → DPB 0x000~0x3FF"]
    T2 --> T3["B_WAITD: 等 ddr_calib_done<br/>(最多 0.5s 超时)"]
    T3 --> T4["B_WRITE: LBA8+ → DDR3 word 0x400+"]
    T4 --> T5["boot_done=1, sd_boot_cpu_hold 撤"]
    T5 --> T6["boot_hold_cnt 0→15<br/>~(&amp;cnt)=1 → rst 仍为 1"]
    T6 --> T7["cnt=15 → cpu_hold_ext=0<br/>rst 真正释放"]
    T7 --> T8["PC=0 取 DPB[0]<br/>首条指令写回不再被吞<br/>(修: mov r7,1 不再变成 0)"]
```
> `B_FAIL` 失败路径同样会置 `boot_done=1`，所以屏幕 `BDON:1` 只代表启动流程结束，不代表加载成功；要看 `SD:x` 与回读数据判断。
定时器 → 中断 → 返回 全链路
```mermaid
graph TB
    C0["cpumode CFG_CPU [CPU_TIME_EN]<br/>时间功能区使能"] --> C1["cpumode CFG_TMR0_PER / DUTY<br/>写 per / dty"]
    C1 --> C2["cpumode CFG_TMR0_ISR<br/>{使能, ISR_ID}"]
    C2 --> C3["cpumode CFG_ISR_ID, r1 + CFG_ISR_VEC, [入口]<br/>号址分离写向量表（号 0~255）<br/>或一条指令 CFG_ISR, id(0~15), [入口]"]

    C3 --> T0["LSE 域: cnt 从 0 数到 per<br/>每 LSE 拍 cnt+1"]
    T0 --> T1["cnt 到顶 → tick_t 翻转"]
    T1 --> T2["两级同步 sync[2:0]<br/>tick_d 边沿检测"]
    T2 --> T3["sys 域: pend[ch] ← isr_en[ch]"]
    T3 --> T4{"仲裁: pend 非空?"}
    T4 -->|"是"| T5["irq=1, irq_id=最低通道"]
    T5 --> T6["isr_j = isr_req &amp; ~pc_hold<br/>取上升沿 isr_j &amp; ~isr_j_d"]
    T6 --> T7["PUSH 返回地址 (pc_now，<br/>即被打断指令的下一条)<br/>jump=1, pc_next=向量表[id]"]
    T7 --> T8["PC 装载 → 执行 ISR"]
    T8 --> T9["ret 弹栈 → 回到主程序"]
    T7 --> TA["timer_ack = isr_jump<br/>清 pend[ch_sel]"]
    TA --> T4

    style T3 fill:#0FDC78,color:#004D26,stroke:#02743B
    style T6 fill:#0FDC78,color:#004D26,stroke:#02743B
    style T7 fill:#0FDC78,color:#004D26,stroke:#02743B
```
> 注意：ISR 入口必须是 **字地址** 且 ≤ `0x3FF`（DPB 指令区）；`.bin` 要用 NOP 填到该地址，否则 SD 上那块仍是上次残留。
#Maixcam
```mermaid
graph TB
    START["程序启动"] --> MQTT_INIT["初始化 MQTT 客户端\n连接 192.168.137.1:1883\n启动 loop_start 后台循环"]
    MQTT_INIT --> YOLO_INIT["加载 YOLOv5 模型\nmodel_283603.mud\n类别: Apple Scab / Apple Healthy"]
    YOLO_INIT --> CAM_INIT["初始化摄像头 640×480\n初始化显示屏"]
    CAM_INIT --> LOOP_START{"主循环\napp.need_exit()?"}

    LOOP_START -->|"否"| CAPTURE["cam.read() 读取一帧图像"]
    LOOP_START -->|"是"| EXIT["程序退出"]

    CAPTURE --> DETECT["detector.detect()\nconf_th=0.4, iou_th=0.45"]
    DETECT --> DRAW["遍历检测结果 objs"]
    DRAW --> DRAW_RECT["画红色矩形框\n标注类别名 + 置信度"]
    DRAW_RECT --> CHECK_DISEASE{"标签 ==\nApple Scab?"}
    CHECK_DISEASE -->|"是"| SET_FLAG["has_disease = True"]
    CHECK_DISEASE -->|"否"| NEXT_OBJ{"还有下一个\n检测目标?"}
    SET_FLAG --> NEXT_OBJ
    NEXT_OBJ -->|"是"| DRAW
    NEXT_OBJ -->|"否(遍历结束)"| COOL_CHECK{"has_disease\n且距上次发送\n>= 1秒?"}

    COOL_CHECK -->|"否"| SHOW["disp.show(img)\n显示画面"]
    SHOW --> LOOP_START

    COOL_CHECK -->|"是"| UPDATE_TIME["更新 last_send_time"]
    UPDATE_TIME --> ENCODE["get_img_binary()\n图像保存为 JPEG\n读取二进制 → 删除临时文件"]
    ENCODE --> THREAD["创建子线程\ndaemon=True"]
    THREAD --> SHOW

    subgraph 子线程异步发送
        THREAD --> MQTT_PUB["mqtt_client.publish()\n发布到 image_topic"]
        MQTT_PUB --> PUB_OK{"发布成功\nrc == 0?"}
        PUB_OK -->|"是"| LOG_OK["打印发送成功"]
        PUB_OK -->|"否"| LOG_FAIL["打印失败码"]
    end

```
