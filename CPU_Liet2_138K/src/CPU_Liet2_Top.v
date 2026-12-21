module CPU_Liet2_Top(
    input clk_in,
    input clk_modk,
    input rsti,
    //input [0:2] clk_mod,
    output reg clk_out,
    output [7:0] OUT,

    output DIO_OUT_EN,
    output [7:0]DIO_OUT,
    output tx,
    input rx,

    // === SD 卡 SDIO 1-bit (官方方案, 不需要 CS) ===
    output sdclk,
    inout  sdcmd,
    inout  sddat0,


      output       tmds_clk_n_0,
      output       tmds_clk_p_0,
      output [2:0] tmds_d_n_0,
      output [2:0] tmds_d_p_0,

    // === DDR3 (mapped right after DPB: byte addr >= 0x1000 / word >= 0x400) ===
    output [13:0] ddr_addr,
    output [2:0]  ddr_bank,
    output        ddr_cs,
    output        ddr_ras,
    output        ddr_cas,
    output        ddr_we,
    output        ddr_ck,
    output        ddr_ck_n,
    output        ddr_cke,
    output        ddr_odt,
    output        ddr_reset_n,
    output [3:0]  ddr_dm,
    inout  [31:0] ddr_dq,
    inout  [3:0]  ddr_dqs,
    inout  [3:0]  ddr_dqs_n
);
    wire [31:0] INSTR;
    //指令
    wire sys_clk;
    wire clk_fix;          // 固定硬件时钟: DDR/SD/HDMI/DPB
    wire [1:0] clk_mode;
    //跳转信号线
    wire jump;
    wire [31:0] jump_addr;
    wire jump_byte_mode;
    // ISR：向量配置 + 硬件栈保存返回地址
    wire        isr_wr;
    wire [7:0]  isr_cfg_id;
    wire [25:0] isr_cfg_vec;
    wire [7:0]  isr_req_id;              // 当前中断号（定时器通道上报）
    wire        isr_req;                 // 定时器中断请求
    wire        isr_jump;
    wire [31:0] isr_pc_next;
    wire        isr_push;
    wire [31:0] isr_push_data;
    wire        timer_wr;
    wire [31:0] timer_cfg;
    wire        timer_irq;
    wire [7:0]  timer_irq_id;
    wire [31:0] timer_pwm;               // 后续映射到 GPIO
    wire [4:0]  tmr_rd_ch;               // 定时器读出通道
    wire [1:0]  tmr_rd_sel;              // 定时器读出寄存器选择
    wire [15:0] tmr_rd_data;             // 定时器读出数据
    wire        timer_ack = isr_jump;    // 中断响应后清除当前通道挂起

    assign isr_req    = timer_irq;
    assign isr_req_id = timer_irq_id;
    //
    wire [2:0] Mode;
    wire [3:0]Opcode;
    wire [3:0] Destination;
    wire [3:0] Argument_A;
    wire [3:0] Argument_B;
    wire Is_Immedia;
    wire [15:0] Immediate;

    wire [31:0] WR_BUS_RAM;
    wire [31:0] WR_BUS_ALU;
    wire [31:0] WR_BUS;
    wire [31:0] A_DBUS;
    wire [31:0] B_DBUS;
    wire [31:0] J_wr_data_inst;
    wire [31:0] RAM_ADDR;
    wire [31:0] RAM_OUT_DATA;
    wire [31:0] RAM_IN_DATA;
    wire [31:0] IO_WR_BUS;
    wire RAM_RE;
    wire RAM_WE;
    wire High_CLK;
    //hdmi_str
    wire [7:0] hdmistr_addr;
    wire [7:0] hdmistr_din;
    wire hdmistr_ce;
    wire hdmistr_we;
    wire [7:0] hdmistr_dout;

    reg IO_MODE;
    reg ALU_MODE;
    reg JUMP_MODE;
    reg RAM_MODE;
    reg CPU_Mode_cfg;
    //译码信号


    wire rst;
    wire [25:0] PC_ADDR;
    // sd_boot_sdio 写 DPB 信号
    wire        sd_boot_wr_en;
    wire [9:0]  sd_boot_wr_addr;
    wire [31:0] sd_boot_wr_data;
    wire        sd_boot_cpu_hold;
    // sd_reader (官方 SDIO) 信号
    wire [3:0]  sd_card_stat;
    wire [1:0]  sd_card_type;
    wire        sd_rstart;
    wire [31:0] sd_rsector;
    wire        sd_rdone;
    wire        sd_outen;
    wire [8:0]  sd_outaddr;
    wire [7:0]  sd_outbyte;
    wire        sd_boot_done;
    wire [2:0]  sd_boot_dbg;
    wire [255:0] sd_cap;
    wire        sd_rdr_reset;
    // DPB 回读诊断
    wire        sd_boot_rd_en;
    wire [9:0]  sd_boot_rd_addr;
    wire [255:0] sd_boot_rdbk;
    // ===== DDR3 (mapped right after DPB: byte addr >= 0x1000 / word >= 0x400) =====
    wire        ddr_calib_done;
    wire [31:0] dpb_instr;        // raw DPB A-port read (non-DDR fetch / boot readback)
    wire [31:0] ddr_instr;        // muxed instruction: DDR fetch line or DPB
    wire [31:0] ddr_load_rdata;   // load result from DDR
    wire        ddr_region;       // load/store targets DDR (from cpu_ddr_ctrl)
    wire        ddr_req, ddr_req_write, ddr_ack;
    wire [28:0]  ddr_req_addr;
    wire [255:0] ddr_req_wdata;
    wire [255:0] ddr_ack_rdata;
    wire [31:0]  ddr_req_wmask;
    wire        pc_hold;          // freezes PC during DDR access
    wire        reg_wr_en;        // gates RegFile writeback during DDR stall
    wire        boot_ddr_wr_req, boot_ddr_wr_accept;
    wire [28:0] boot_ddr_wr_word;
    wire [31:0] boot_ddr_wr_data;
    // ===== sd_mmio: 运行时 SD 卡读写 (内存映射到 load/store 地址 0xFxxx) =====
    wire        sd_region = (RAM_ADDR[15:12] == 4'hF);   // 0xF000~0xFFFF 选通 SD 寄存器区
    wire [31:0] sdmmio_rdata;
    wire [31:0] mem_rdata  = sd_region ? sdmmio_rdata : (ddr_region ? ddr_load_rdata : WR_BUS_RAM);  // load: SD / DDR / DPB
    assign INSTR = ddr_instr;
    wire        sd_boot_rstart;                          // 启动期 sd_boot 驱动
    wire [31:0] sd_boot_rsector;
    wire        sdmmio_rstart, sdmmio_wstart;            // 运行期 sd_mmio 驱动
    wire [31:0] sdmmio_rsector, sdmmio_wsector;
    wire        sd_wdone, sd_werror;
    wire [8:0]  sd_inaddr;
    wire [7:0]  sd_inbyte;
    // 仲裁: 启动期 (cpu_hold=1) sd_boot 占用 rstart/rsector, 运行期交 sd_mmio
    assign sd_rstart  = sd_boot_cpu_hold ? sd_boot_rstart  : sdmmio_rstart;
    assign sd_rsector = sd_boot_cpu_hold ? sd_boot_rsector : sdmmio_rsector;
    wire [527:0] hdmi_debug_state;
    wire [2:0]   ddr_dbg_clk;   // {pll_lock, ddr_rst_n, clk_x1_alive}
    wire [2:0]   ddr_ctrl_st;
    wire [1:0]   sd_mmio_st;
    wire [2:0]   sd_wdat_stat;
    // 调试显示:
    //   [527:272]=rdbk (DPB[0]..DPB[7] 回读, 第5行 "DB:"),
    //   [207:16] 保留为 0; [79:16]=cpu_dbg (底部 PC/FSM 现场),
    //   [15:12]=card_stat(0~10), [11]=X(clk_x1), [10]=R(ddr_rst_n), [9]=C(calib),
    //   [8]=boot_done, [7:6]=clk_mode, [5:4]=card_type, [3]=P(pll_lock),
    //   [2:0]=boot_dbg
    // 底部原 CAP 行临时改为 CPU 现场，格式见 char_display.v。
    // cpu_dbg[63:48]=PC, [47:45]=DDR ctrl st, [44]=pc_hold, [43]=jump,
    // [42]=ddr_req, [41]=ddr_ack, [40:39]=sd_mmio st,
    // [38:35]=SD cmd stat, [34:32]=SD write data st, [31:0]=保留。
    wire [63:0] cpu_dbg = {PC_ADDR[15:0], ddr_ctrl_st, pc_hold, jump,
                           ddr_req, ddr_ack, sd_mmio_st,
                           sd_card_stat[3:0], sd_wdat_stat,
                           32'd0};
    assign hdmi_debug_state = {sd_boot_rdbk, 192'd0, cpu_dbg,
                               sd_card_stat[3:0],
                               ddr_dbg_clk[0], ddr_dbg_clk[1], ddr_calib_done,
                               sd_boot_done, clk_mode[1:0], sd_card_type[1:0],
                               ddr_dbg_clk[2], sd_boot_dbg[2:0]};
    // 启动完成后额外保持 16 个时钟再释放 CPU:
    // sd_boot 一撤 cpu_hold, DPB 写入/DDR 事务可能还没完全收尾, 直接放 CPU 会吞掉
    // 最前面 1~2 条指令的写回(实测 mov r7,1 丢失, r7 读到 0)。多压 16 拍即可规避。
    reg [3:0] boot_hold_cnt;
    always @(posedge sys_clk) begin
        if (!rsti || sd_boot_cpu_hold)
            boot_hold_cnt <= 4'd0;
        else if (!(&boot_hold_cnt))
            boot_hold_cnt <= boot_hold_cnt + 4'd1;
    end
    wire cpu_hold_ext = sd_boot_cpu_hold | ~(&boot_hold_cnt);
    assign rst = ~rsti | cpu_hold_ext;
    // 调试 LED
    assign OUT[7:0] = {sd_boot_done, sd_boot_cpu_hold, sd_card_stat[3:0]};
    //
    SYS_CLK clk_inst(
        .clk_modk(clk_modk),
        .High_CLK(High_CLK),
        .clk_in(clk_in),
        .clk_out(sys_clk),

        .clk_mode(clk_mode)
    );
    //系统时钟

    // LSE 时基：由 sys_clk 分频得到 ~32.768kHz，供定时器使用
    wire lse_clk;
    lse lse_inst(
        .clk(sys_clk),
        .rst(rst),
        .lse_clk(lse_clk)
    );

    //
    // CALL/RET 与 PUSH/POP 共用 RAM_controller 内的 32 位 Stack。
    wire call_mode = RAM_MODE && (Opcode == 4'b1010);
    wire ret_mode  = RAM_MODE && (Opcode == 4'b1011);
    wire [31:0] call_target = {16'b0, Immediate};
    wire [31:0] stack_data;

    // PC: 跳转、函数调用、返回和中断进入统一在 negedge 装载；中断优先。
    PC PC_Liet2_0(
        .clk(sys_clk),
        .rst(~rst),
        .hold(pc_hold),
        .pc_out(PC_ADDR),
        .pc_jump_en(jump | call_mode | ret_mode | isr_jump),
        .jump_byte_mode(jump_byte_mode),
        .pc_in(isr_jump ? isr_pc_next :
               (ret_mode ? stack_data : (call_mode ? call_target : jump_addr)))
    );
    //计数器 (原来 OUT=PC_ADDR 被调试 LED 替代)

    //
        CU CU_inst(
            .Instructio(INSTR),
            .Mode(Mode),
            .Opcode(Opcode),
            .Destination(Destination),
            .Argument_A(Argument_A),
            .Argument_B(Argument_B),
            .Is_Immedia(Is_Immedia),
            .Immediate(Immediate)
        );
    //CU译码

    //

	Gowin_DPB DP_inst(
		// A口：sd_boot 写 + 正常 PC 读 mux
        // 固定时钟: 启动写入发生在固定域, 指令读也要与之同步; 慢速时
        // 地址 PC 稳定不变, 50MHz 采样读出的内容仍然正确。
        .clka(sys_clk),
        .ocea(1'b1),
        .cea(1'b1),
        .reseta(1'b0),
        .wrea(sd_boot_wr_en),
        .ada(sd_boot_wr_en ? sd_boot_wr_addr : (sd_boot_rd_en ? sd_boot_rd_addr : PC_ADDR[9:0])),
        .dina(sd_boot_wr_data),
        .douta(dpb_instr),

		// B口：CPU RAM 读写
        .clkb(~sys_clk),
        .oceb(1'b1),
        .ceb(1'b1),
        .resetb(1'b0),
        .wreb(RAM_WE & ~sd_region & ~ddr_region),  // SD 区 / DDR 区 store 不写 DPB
        .adb(sd_region ? 10'd0 : RAM_ADDR[9:0]),
        .dinb(RAM_IN_DATA),
        .doutb(WR_BUS_RAM)
    );


    /*Gowin_pROM pROM_inst(
        .oce(1'b1),
        .clk(sys_clk),
        .reset(1'b0),
        .dout(INSTR),
        .ce(1'b1),
        .ad(PC_ADDR[10:0])
    );*/
    //RAM
    always @(*) begin
        case (Mode)
            3'b000: begin
                IO_MODE = 1'b1;
                ALU_MODE = 1'b0;
                JUMP_MODE = 1'b0;
                RAM_MODE = 1'b0;
                CPU_Mode_cfg = 1'b0;
            end
            3'b001: begin
                IO_MODE = 1'b0;
                ALU_MODE = 1'b1;
                JUMP_MODE = 1'b0;
                RAM_MODE = 1'b0;
                CPU_Mode_cfg = 1'b0;
            end
            3'b010: begin
                IO_MODE = 1'b0;
                ALU_MODE = 1'b0;
                JUMP_MODE = 1'b1;
                RAM_MODE = 1'b0;
                CPU_Mode_cfg = 1'b0;
            end
            3'b011: begin
                IO_MODE = 1'b0;
                ALU_MODE = 1'b0;
                JUMP_MODE = 1'b0;
                RAM_MODE = 1'b1;
                CPU_Mode_cfg = 1'b0;
            end
            3'b100: begin
                IO_MODE = 1'b0;
                ALU_MODE = 1'b0;
                JUMP_MODE = 1'b0;
                RAM_MODE = 1'b0;
                CPU_Mode_cfg = 1'b1;
            end
            default: begin
                IO_MODE = 1'b0;
                ALU_MODE = 1'b0;
                JUMP_MODE = 1'b0;
                RAM_MODE = 1'b0;
                CPU_Mode_cfg = 1'b0;
            end
        endcase
    end

    //
    CPU_ALU ALU_inst(
        .EN(ALU_MODE),
        .imm(Is_Immedia),
        .Opcode(Opcode),
        .A(A_DBUS),
        .B(B_DBUS),
        .Immediate(Immediate),
        .Result(WR_BUS_ALU)
    );
    //ALU

    RegFiles RegFiles_inst(
        .clk(sys_clk),
        .rst(rst),
        .Write_EN(reg_wr_en & ~JUMP_MODE),
        .Write_Address(Destination),
        .Write_Data(WR_BUS),
        .RDA_EN(1'b1),
        .Address_A(Argument_A),
        .RDA(A_DBUS),
        .RDB_EN(1'b1),
        .Address_B(Argument_B),
        .RDB(B_DBUS),
        .wr_data(J_wr_data_inst)
        );

    // CPUMODE ADDR=0：Data[1]=COND 直比，Data[2]=PC 入口字节地址 >>2；
    // ADDR=2：Data[31:27]=中断号，Data[25:0]=ISR 入口字地址；
    // ADDR=4~11：定时器配置（ArgA[2:0]=区内通道号，Data[15:0]=计数值）。
    wire cond_direct_mode;
    wire [31:0] CPU_Mode_Data = Is_Immedia ? {16'b0, Immediate} : A_DBUS;
    cpu_modereg cpu_modereg_inst(
        .clk(sys_clk),
        .rst(rst),
        .EN(CPU_Mode_cfg),
        .ADDR(Destination),
        .Data(CPU_Mode_Data),
        .ArgA(Argument_A),
        .cond_direct_mode(cond_direct_mode),
        .jump_byte_mode(jump_byte_mode),
        .isr_wr(isr_wr),
        .isr_cfg_id(isr_cfg_id),
        .isr_cfg_vec(isr_cfg_vec),
        .timer_wr(timer_wr),
        .timer_cfg(timer_cfg)
    );

    // LSE 多通道定时器：32.768kHz 时基分频，各通道可配高低电平与中断号。
    // 后期可再增加 SYS_CLK 时基的定时器配置区。
    timer timer_inst(
        .lse_clk(lse_clk),
        .clk(sys_clk),
        .rst(rst),
        .wr(timer_wr),
        .cfg(timer_cfg),
        .ack(timer_ack),
        .pwm(timer_pwm),
        .irq(timer_irq),
        .irq_id(timer_irq_id),
        .rd_ch(tmr_rd_ch),
        .rd_sel(tmr_rd_sel),
        .rd_data(tmr_rd_data)
    );

    // ISR：中断进入时把返回地址压入 RAM_controller 内的硬件 Stack 并跳到向量入口，
    // 服务程序用 ret 弹栈返回。
    isr isr_inst(
        .clk(sys_clk),
        .rst(rst),
        .EN(1'b1),
        .isr_j(isr_req & ~pc_hold),      // DDR 暂停期间不响应中断
        .isr_id(isr_req_id),
        .isr_w(isr_wr),
        .cfg_id(isr_cfg_id),
        .cfg_vec(isr_cfg_vec),
        .jump_byte_mode(jump_byte_mode),
        .pc_now({6'b0, PC_ADDR}),
        .pc_next(isr_pc_next),
        .jump(isr_jump),
        .PUSH(isr_push),
        .push_data(isr_push_data)
    );

    // 直接比较模式: 组合比较, 单周期生效。这里不再打拍/停 PC。
    cond cond_inst(
        .clk(sys_clk),
        .Mode(Mode),
        .jump_en(JUMP_MODE),
        .cond_direct_cmp(cond_direct_mode),
        .Flags(A_DBUS),
        .DATA_B(B_DBUS),
        .Condition(Opcode),
        .jump(jump),
        .wr_data(J_wr_data_inst),
        .jump_addr(jump_addr),
        .imm(Is_Immedia),
        .Immediate(Immediate)
    );

        RAM_controller RAM_inst(
            .clk(sys_clk),
            .rst(rst),
            .RAM_en(RAM_MODE),
            .Opcode(Opcode),

            .addr(RAM_ADDR),
            .addr_in(B_DBUS),
            .imm(Is_Immedia),
            .Immediate(Immediate),

            .data_in(A_DBUS),
            .data_out(RAM_OUT_DATA),
            .RAM_out(mem_rdata),                // SD 区 load 走 sd_mmio, 否则主 RAM
            .RAM_in(RAM_IN_DATA),
            .RAM_RE(RAM_RE),
            .RAM_WE(RAM_WE),
            .pc_addr(PC_ADDR),
            .jump_byte_mode(jump_byte_mode),
            .isr_push(isr_push),
            .isr_push_data(isr_push_data),
            .stack_data(stack_data)
        );


WR_BUS WR_BUS_inst(
    .mux_1(RAM_RE),
    .mux_2(IO_MODE),
    .ALU_Result(WR_BUS_ALU),
    .IO_Wr(IO_WR_BUS),
    .RAM_out(RAM_OUT_DATA),
    .wr_out(WR_BUS)
    );

IO IO_inst(
    .clk(sys_clk),
    .rst(rst),
    .EN(IO_MODE),
    .Opcode(Opcode),
    .IN_CPU(IO_WR_BUS),
    .OUT_CPU(B_DBUS),
    .A_DBUS(A_DBUS),
    .DIO_OUT(DIO_OUT),
    .DIO_OUT_EN(DIO_OUT_EN),
    .immediate(Immediate),
    .Is_Immedia(Is_Immedia),
    .tx(tx),
    .Highclk(High_CLK),
    .rx(rx),

    .HDMI_STR_ADDR(hdmistr_addr),
    .HDMI_STR_DATA(hdmistr_din),
    .HDMI_STR_CE(hdmistr_ce),
    .HDMI_STR_WE(hdmistr_we),
    .HDMI_STR_INDATA(hdmistr_dout),

    .TMR_CH(tmr_rd_ch),
    .TMR_SEL(tmr_rd_sel),
    .TMR_RD(tmr_rd_data)

    );

    // === SD 卡 SDIO 1-bit 读取器 (官方方案, 无 CS, 绕开 BL616 占用 DAT3) ===
    sd_reader #(.CLK_DIV(3'd1)) sd_reader_inst (
        .rstn(rsti & ~sd_rdr_reset),
        .clk(sys_clk),
        .sdclk(sdclk),
        .sdcmd(sdcmd),
        .sddat0(sddat0),
        .card_stat(sd_card_stat),
        .card_type(sd_card_type),
        .rstart(sd_rstart),
        .rsector(sd_rsector),
        .rbusy(),
        .rdone(sd_rdone),
        .outen(sd_outen),
        .outaddr(sd_outaddr),
        .outbyte(sd_outbyte),
        .dbg_wdat_stat(sd_wdat_stat),
        // 写扇区接口 (运行时 sd_mmio 驱动)
        .wstart(sdmmio_wstart),
        .wsector(sdmmio_wsector),
        .wbusy(),
        .wdone(sd_wdone),
        .werror(sd_werror),
        .inaddr(sd_inaddr),
        .inbyte(sd_inbyte)
    );

    // === SD 启动控制器: 读前 8 扇区 (LBA0~7) 写入 Gowin_DPB ===
    sd_boot_sdio sd_boot_inst (
        .clk(sys_clk),
        .rst(~rsti),
        .card_type(sd_card_type),
        .card_stat(sd_card_stat),
        .rstart(sd_boot_rstart),
        .rsector(sd_boot_rsector),
        .rdone(sd_rdone),
        .outen(sd_outen),
        .outaddr(sd_outaddr),
        .outbyte(sd_outbyte),
        .ddr_calib_done(ddr_calib_done),
        .ddr_wr_req(boot_ddr_wr_req),
        .ddr_wr_word(boot_ddr_wr_word),
        .ddr_wr_data(boot_ddr_wr_data),
        .ddr_wr_accept(boot_ddr_wr_accept),
        .dpb_wr_en(sd_boot_wr_en),
        .dpb_wr_addr(sd_boot_wr_addr),
        .dpb_wr_data(sd_boot_wr_data),
        .dpb_dout(dpb_instr),
        .rd_en(sd_boot_rd_en),
        .rd_addr(sd_boot_rd_addr),
        .rdbk(sd_boot_rdbk),
        .cpu_hold(sd_boot_cpu_hold),
        .boot_done(sd_boot_done),
        .dbg_st(sd_boot_dbg),
        .cap(sd_cap),
        .rdr_reset(sd_rdr_reset)
    );

    // === 运行时 SD 卡读写: 内存映射到 CPU load/store 地址 0xF000~0xF00F ===
    sd_mmio sd_mmio_inst (
        .clk(sys_clk),
        .rst(~rsti),
        .enable(sd_boot_done),              // 启动完成后才允许运行时访问
        .addr(RAM_ADDR[15:0]),
        .we(RAM_WE & sd_region),
        .re(RAM_RE & sd_region),
        .wdata(RAM_IN_DATA),
        .rdata(sdmmio_rdata),
        .card_type(sd_card_type),
        .rstart(sdmmio_rstart),
        .rsector(sdmmio_rsector),
        .rdone(sd_rdone),
        .outen(sd_outen),
        .outaddr(sd_outaddr),
        .outbyte(sd_outbyte),
        .wstart(sdmmio_wstart),
        .wsector(sdmmio_wsector),
        .wdone(sd_wdone),
        .werror(sd_werror),
        .inaddr(sd_inaddr),
        .inbyte(sd_inbyte),
        .dbg_st(sd_mmio_st),
        .pc_addr(PC_ADDR)                   // 新指令识别: 连续 store 不被漏掉
    );

    hdmi_top hdmi_srt(
        .clk(sys_clk),
        .resetn(rsti),
        .tmds_clk_n_0(tmds_clk_n_0),
        .tmds_clk_p_0(tmds_clk_p_0),
        .tmds_d_n_0(tmds_d_n_0),
        .tmds_d_p_0(tmds_d_p_0),
        .cpu_addr(hdmistr_addr),
        .cpu_din(hdmistr_din),
        .cpu_dout(hdmistr_dout),
        .cpu_ce(hdmistr_ce),
        .cpu_we(hdmistr_we),
        .debug_state(hdmi_debug_state)
    );

    // === DDR3 CPU-domain controller (fetch cache + load/store + boot write) ===
    cpu_ddr_ctrl u_ddr_ctrl (
        .clk             (sys_clk),
        .rst_n           (rsti),
        .calib_done      (ddr_calib_done),
        // fetch
        .pc_addr         (PC_ADDR),
        .dpb_instr       (dpb_instr),
        .instr_out       (ddr_instr),
        // load/store
        .ram_addr        (RAM_ADDR),
        .ram_re          (RAM_RE),
        .ram_we          (RAM_WE),
        .ram_wdata       (RAM_IN_DATA),
        .load_rdata      (ddr_load_rdata),
        .data_ddr_region (ddr_region),
        // boot write port (priority while boot_active)
        .boot_active     (sd_boot_cpu_hold),
        .boot_wr_req     (boot_ddr_wr_req),
        .boot_wr_word    (boot_ddr_wr_word),
        .boot_wr_data    (boot_ddr_wr_data),
        .boot_wr_accept  (boot_ddr_wr_accept),
        // 4-phase to ddr3_subsys
        .req             (ddr_req),
        .req_write       (ddr_req_write),
        .req_addr        (ddr_req_addr),
        .req_wdata       (ddr_req_wdata),
        .req_wmask       (ddr_req_wmask),
        .ack             (ddr_ack),
        .ack_rdata       (ddr_ack_rdata),
        // CPU control
        .pc_hold         (pc_hold),
        .reg_wr_en       (reg_wr_en),
        .dbg_st          (ddr_ctrl_st)
    );

    // === DDR3 subsystem (PLL + Gowin DDR3 IP + 4-phase CDC) ===
    ddr3_subsys u_ddr3_subsys (
        .clk50       (sys_clk),
        .rst50_n     (rsti),
        .req         (ddr_req),
        .req_write   (ddr_req_write),
        .req_addr    (ddr_req_addr),
        .req_wdata   (ddr_req_wdata),
        .req_wmask   (ddr_req_wmask),
        .ack         (ddr_ack),
        .ack_rdata   (ddr_ack_rdata),
        .calib_done  (ddr_calib_done),
        .dbg_clk     (ddr_dbg_clk),
        .ddr_addr    (ddr_addr),
        .ddr_bank    (ddr_bank),
        .ddr_cs      (ddr_cs),
        .ddr_ras     (ddr_ras),
        .ddr_cas     (ddr_cas),
        .ddr_we      (ddr_we),
        .ddr_ck      (ddr_ck),
        .ddr_ck_n    (ddr_ck_n),
        .ddr_cke     (ddr_cke),
        .ddr_odt     (ddr_odt),
        .ddr_reset_n (ddr_reset_n),
        .ddr_dm      (ddr_dm),
        .ddr_dq      (ddr_dq),
        .ddr_dqs     (ddr_dqs),
        .ddr_dqs_n   (ddr_dqs_n)
    );

endmodule
