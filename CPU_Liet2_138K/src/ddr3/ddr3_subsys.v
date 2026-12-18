// ddr3_subsys.v
// Wraps the Gowin DDR3 memory-interface IP + its PLL and presents a simple
// 4-phase handshake request/response interface to the 50MHz CPU clock domain.
//
// CPU side (clk50 domain):
//   req        : level, assert to start a transaction; hold until ack seen.
//   req_write  : 1 = write, 0 = read
//   req_addr   : 256-bit-line-aligned WORD address (drives IP app_addr)
//   req_wdata  : 256-bit write data
//   req_wmask  : 32-bit byte mask (1 = mask byte / do not write)
//   ack        : level, 1 = operation complete; for reads ack_rdata is valid.
//                Deassert req after sampling; subsys drops ack once req is low.
//   calib_done : DDR3 init_calib_complete synchronized into clk50 domain.
//
// The 4-phase handshake is safe across any clock ratio; here clk50 (50MHz) is
// exactly half of the DDR UI clock (clk_x1, 100MHz) which makes it extra safe.
`timescale 1ns/1ps

module ddr3_subsys (
    input  wire         clk50,
    input  wire         rst50_n,        // active-low reset (clk50 domain)
    // CPU-side 4-phase interface (clk50 domain)
    input  wire         req,
    input  wire         req_write,
    input  wire [28:0]  req_addr,
    input  wire [255:0] req_wdata,
    input  wire [31:0]  req_wmask,
    output reg          ack,
    output reg  [255:0] ack_rdata,
    output reg          calib_done,
    // 调试指示: {pll_lock, ddr_rst_n, clk_x1_alive}
    output wire [2:0]   dbg_clk,
    // DDR3 physical pads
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

    // ------------------------------------------------------------------
    //  PLL : 50MHz -> clk100M (UI) + memory_clk (400MHz DDR PHY)
    // ------------------------------------------------------------------
    wire pll_lock;   // PLL lock -> 必须接到 IP 的 pll_lock 输入
    wire clk100M;
    wire memory_clk;
    wire pll_stop;   // from DDR IP, gates PHY clock when in self-refresh

    Gowin_PLL_DDR upll (
        .lock   (pll_lock),
        .clkout0 (),
        .clkout1 (clk100M),
        .clkout2 (memory_clk),
        .clkin  (clk50),
        .reset  (~rst50_n),
        .enclk0 (1'b1),
        .enclk1 (1'b1),
        .enclk2 (pll_stop)
    );

    // ------------------------------------------------------------------
    //  UI clock + resets in the 100MHz (clk_x1) domain
    // ------------------------------------------------------------------
    wire clk_x1;          // user-interface clock, output of DDR IP
    wire init_calib_complete;

    // hold DDR IP in reset for ~10us after power-up.
    // 关键: 这个复位必须由 50MHz 独立时钟产生, 不能用 IP 自己的 clk_out。
    // 用 clk_x1 计数的话, 只要 IP 复位期间 clk_out 不翻转, 计数器就永远不动,
    // 复位永远不放 -> IP 永远不校准 (现象就是 calib_done 一直为 0)。
    // 官方 demo 同样是用 sys_clk 域的计数 (rst_n = rcnt[9])。
    reg [9:0] rcnt;
    always @(posedge clk50) begin
        // PLL 未锁定时持续保持 DDR IP 复位；锁定后再完整等待约 10us。
        // 避免冷上电时时钟尚未稳定就释放复位，导致校准偶发不完成。
        if (!rst50_n || !pll_lock) rcnt <= 10'd0;
        else if (!(&rcnt)) rcnt <= rcnt + 10'd1;
    end
    wire ddr_rst_n = &rcnt;

    // clk_x1 是否真的在跑: 计数到 2^20 (~10ms @100MHz) 后置位一个 sticky 锁存。
    // 注意: 原来的 x1_alive = &x1_cnt 只是一个 10ns 的组合脉冲, 且没有同步进像素
    // 时钟域, 极容易被采样漏掉 -> 造成 X 恒 0 的假阴性, 无法判断 clk_x1 是否真死。
    // 改成 sticky 电平锁存后, 一旦 clk_x1 翻转计数到顶就永久置 1, 像素时钟域能可靠
    // 采到; 若 clk_x1 真的不跑, x1_seen 永远为 0。复位释放后才开始观测。
    reg [19:0] x1_cnt;
    always @(posedge clk_x1 or negedge ddr_rst_n) begin
        if (!ddr_rst_n) x1_cnt <= 20'd0;
        else            x1_cnt <= x1_cnt + 20'd1;
    end
    reg x1_seen;
    always @(posedge clk_x1 or negedge ddr_rst_n) begin
        if (!ddr_rst_n)   x1_seen <= 1'b0;
        else if (&x1_cnt) x1_seen <= 1'b1;
    end

    assign dbg_clk = {pll_lock, ddr_rst_n, x1_seen};

    // ------------------------------------------------------------------
    //  CPU-side 4-phase signals synchronized into clk_x1 domain
    // ------------------------------------------------------------------
    reg req_m, req_x1;
    always @(posedge clk_x1) begin
        req_m  <= req;
        req_x1 <= req_m;
    end
    reg req_x1_d;               // previous cycle, for edge detect
    always @(posedge clk_x1) req_x1_d <= req_x1;
    wire req_rise = req_x1 & ~req_x1_d;

    // response (ack) generated in clk_x1, synchronized back to clk50
    reg ack_x1;
    reg [255:0] rd_line;       // held stable while ack_x1 is asserted
    always @(posedge clk50) begin
        ack <= ack_x1;          // single-FF is enough: 50M is half of 100M
    end

    // synchronize init_calib_complete into clk50
    reg cal_m, cal_x1_to50;
    always @(posedge clk50) begin
        cal_m      <= init_calib_complete;
        calib_done <= cal_m;
    end

    // capture read data on the rising edge of ack (data is stable then)
    reg ack_d;
    always @(posedge clk50) begin
        ack_d <= ack;
        if (ack && !ack_d) ack_rdata <= rd_line;
    end

    // ------------------------------------------------------------------
    //  100MHz command FSM driving the DDR3 IP user interface
    // ------------------------------------------------------------------
    localparam D_IDLE      = 3'd0,
               D_WRITE     = 3'd1,
               D_WRITE_DONE= 3'd2,
               D_READ      = 3'd3,
               D_READ_DONE = 3'd4,
               D_WAITLOW   = 3'd5;

    reg [2:0]  dstate;
    reg [28:0] h_addr;
    reg        h_write;
    reg [255:0] h_wdata;
    reg [31:0] h_wmask;
    reg        cmd_accepted;

    // IP user-interface signals
    reg        app_en;
    reg        app_wdf_wren;
    reg        app_wdf_end;
    reg  [2:0] app_cmd;
    reg  [28:0] app_addr;
    reg  [255:0] app_wdf_data;
    reg  [31:0] app_wdf_mask;
    wire       app_rdy;
    wire       app_wdf_rdy;
    wire [255:0] app_rd_data;
    wire       app_rd_data_valid;

    always @(posedge clk_x1) begin
        if (!ddr_rst_n) begin
            dstate       <= D_IDLE;
            ack_x1       <= 1'b0;
            app_en       <= 1'b0;
            app_wdf_wren <= 1'b0;
            app_wdf_end  <= 1'b0;
            cmd_accepted <= 1'b0;
        end else begin
            // defaults
            app_en       <= 1'b0;
            app_wdf_wren <= 1'b0;
            app_wdf_end  <= 1'b0;

            case (dstate)
                D_IDLE: begin
                    ack_x1 <= 1'b0;
                    if (req_x1) begin
                        h_addr  <= req_addr;
                        h_write <= req_write;
                        h_wdata <= req_wdata;
                        h_wmask <= req_wmask;
                        cmd_accepted <= 1'b0;
                        dstate <= req_write ? D_WRITE : D_READ;
                    end
                end

                // ---- write: present cmd + data until both accepted ----
                D_WRITE: begin
                    app_cmd      <= 3'd0;
                    app_addr     <= h_addr;
                    app_wdf_data <= h_wdata;
                    app_wdf_mask <= h_wmask;
                    if (!cmd_accepted) begin
                        // 必须等 app_en 已经拉高整整一个周期后再采样 ready,
                        // 否则会在命令还没送出的那一拍就误判为"已接受"
                        // (此时 IP 的 ready 只代表空闲, 命令实际未发出),
                        // 紧接着 app_en 被撤掉 -> 命令丢失.
                        // 写数据 wr_data_en 同理: 接受当拍立即撤销, 避免多发一拍.
                        if (app_en && app_rdy && app_wdf_rdy) begin
                            cmd_accepted <= 1'b1;
                            app_en       <= 1'b0;
                            app_wdf_wren <= 1'b0;
                            app_wdf_end  <= 1'b0;
                        end else begin
                            app_en       <= 1'b1;
                            app_wdf_wren <= 1'b1;
                            app_wdf_end  <= 1'b1;
                        end
                    end
                    if (cmd_accepted) dstate <= D_WRITE_DONE;
                end

                D_WRITE_DONE: begin
                    ack_x1 <= 1'b1;
                    dstate <= D_WAITLOW;
                end

                // ---- read: issue cmd, wait for data ----
                D_READ: begin
                    app_cmd  <= 3'd1;
                    app_addr <= h_addr;
                    if (!cmd_accepted) begin
                        // 同上: 先让 app_en 真实拉高一拍, 再采 ready
                        if (app_en && app_rdy) begin
                            cmd_accepted <= 1'b1;
                            app_en       <= 1'b0;   // 同拍撤销, 避免重复发读命令
                        end else begin
                            app_en <= 1'b1;
                        end
                    end
                    if (app_rd_data_valid) begin
                        rd_line      <= app_rd_data;
                        cmd_accepted <= 1'b0;
                        dstate       <= D_READ_DONE;
                    end
                end

                D_READ_DONE: begin
                    ack_x1 <= 1'b1;
                    dstate <= D_WAITLOW;
                end

                // wait for CPU to deassert req, then drop ack
                D_WAITLOW: begin
                    if (!req_x1) begin
                        ack_x1 <= 1'b0;
                        dstate <= D_IDLE;
                    end
                end

                default: dstate <= D_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    //  Gowin DDR3 Memory Interface IP
    // ------------------------------------------------------------------
    DDR3_Memory_Interface_Top u_ddr3 (
        .clk               (clk100M),
        .memory_clk        (memory_clk),
        .clk_out           (clk_x1),
        .pll_lock          (pll_lock),
        .rst_n             (ddr_rst_n),
        .pll_stop          (pll_stop),
        .init_calib_complete (init_calib_complete),
        .cmd               (app_cmd),
        .cmd_en            (app_en),
        .addr              (app_addr),
        .cmd_ready         (app_rdy),
        .wr_data           (app_wdf_data),
        .wr_data_en        (app_wdf_wren),
        .wr_data_end       (app_wdf_end),
        .wr_data_mask      (app_wdf_mask),
        .wr_data_rdy       (app_wdf_rdy),
        .rd_data           (app_rd_data),
        .rd_data_valid     (app_rd_data_valid),
        .rd_data_end       (),
        .sr_req            (1'b0),
        .ref_req           (1'b0),
        .sr_ack            (),
        .ref_ack           (),
        .burst             (1'b0),
        .ddr_rst           (),                 // 用户侧复位脉冲, 这里不用
        .O_ddr_addr        (ddr_addr),
        .O_ddr_ba          (ddr_bank),
        .O_ddr_cs_n        (ddr_cs),
        .O_ddr_ras_n       (ddr_ras),
        .O_ddr_cas_n       (ddr_cas),
        .O_ddr_we_n        (ddr_we),
        .O_ddr_clk         (ddr_ck),
        .O_ddr_clk_n       (ddr_ck_n),
        .O_ddr_cke         (ddr_cke),
        .O_ddr_odt         (ddr_odt),
        .O_ddr_reset_n     (ddr_reset_n),      // 芯片 RESET# 由 IP 驱动
        .O_ddr_dqm         (ddr_dm),
        .IO_ddr_dq         (ddr_dq),
        .IO_ddr_dqs        (ddr_dqs),
        .IO_ddr_dqs_n      (ddr_dqs_n)
    );

endmodule
