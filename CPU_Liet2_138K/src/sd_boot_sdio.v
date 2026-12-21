`timescale 1ns / 1ps
// sd_boot_sdio.v — SD card boot loader.
// Reads the first NUM_SECTORS sectors (default 64 = 32KB) from the SD card.
//   * Words 0..1023 (first 4KB)  -> Gowin_DPB (instruction RAM, A-port write)
//   * Words 1024.. (rest)        -> DDR3 (physical word addr = word - 1024)
// Uses a 512-byte sector buffer so the (slow) SD stream is decoupled from the
// DDR write handshake. Waits for DDR calibration (with timeout) before
// starting, so DDR-targeted words are written correctly; if DDR never
// calibrates, DPB-targeted programs still boot after the timeout.
module sd_boot_sdio(
    input            clk,
    input            rst,
    // sd_reader interface
    input  [1:0]     card_type,
    input  [3:0]     card_stat,
    output reg       rstart,
    output reg [31:0] rsector,
    input            rdone,
    input            outen,
    input  [8:0]     outaddr,
    input  [7:0]     outbyte,
    // DDR3 status / write port (overflow words go here)
    input            ddr_calib_done,
    output reg       ddr_wr_req,
    output reg [28:0] ddr_wr_word,
    output reg [31:0] ddr_wr_data,
    input            ddr_wr_accept,
    // DPB interface (A口写 + 回读)
    output reg       dpb_wr_en,
    output reg [9:0] dpb_wr_addr,
    output reg [31:0] dpb_wr_data,
    input  [31:0]    dpb_dout,      // DPB A口读出 (回读用, 1周期延迟)
    output reg       rd_en,         // 1=回读, A口地址切到 rd_addr
    output reg [9:0] rd_addr,
    output reg [255:0] rdbk,        // 回读: DPB[0]..DPB[7] (诊断)
    // 控制
    output reg       cpu_hold,
    output reg       boot_done,
    output [2:0]     dbg_st,
    output reg [255:0] cap,         // 捕获 SD 前 32 字节 (HDMI 诊断用)
    output reg       rdr_reset      // 1=复位 sd_reader (初始化超时后重试)
);
    assign dbg_st = st;

    parameter NUM_SECTORS = 6'd8;   // 64 sectors = 32KB (first 4KB -> DPB, rest -> DDR)

    // === 上电自复位 (POR) ===
    reg [7:0] por_cnt = 8'd0;
    wire por = (por_cnt != 8'hFF);
    always @(posedge clk) begin
        if (por_cnt != 8'hFF) por_cnt <= por_cnt + 8'd1;
    end

    // === 512-byte sector buffer ===
    reg [7:0] sec_buf [0:511];
    integer k;
    initial for (k=0; k<512; k=k+1) sec_buf[k] = 8'd0;

    localparam B_WAIT=0, B_READ=1, B_WRITE=2, B_DONE=3, B_RST=4, B_RDBK=5, B_FAIL=6, B_WAITD=7;
    reg [2:0] st;
    reg [5:0]  sector;      // 0..63
    reg [27:0] to_cnt;      // 超时
    reg [5:0]  cap_cnt;
    reg [3:0]  retry_cnt;
    reg [3:0]  rst_cnt;
    reg [4:0]  rd_step;
    reg [27:0] calib_cnt;   // DDR calibration wait timeout
    reg [6:0]  widx;        // word index within sector (0..127)

    // global word address = sector*128 + widx
    wire [31:0] gword = {26'd0, sector, 7'd0} + {25'd0, widx};  // sector*128 + widx
    wire        to_dpb  = (gword < 32'd1024);
    wire [28:0] ddr_word = gword[28:0] - 29'd1024;

    // form 32-bit word from buffer (big-endian byte order, matches original)
    wire [31:0] buf_word = {sec_buf[{widx,2'b00}], sec_buf[{widx,2'b01}],
                            sec_buf[{widx,2'b10}], sec_buf[{widx,2'b11}]};

    always @(posedge clk) begin
        if (rst || por) begin
            cpu_hold<=1; rstart<=0; rsector<=0; sector<=0;
            boot_done<=0; dpb_wr_en<=0; to_cnt<=0;
            cap<=0; cap_cnt<=0; retry_cnt<=0; rst_cnt<=0; rdr_reset<=0;
            rd_en<=0; rd_addr<=0; rdbk<=0; rd_step<=0;
            calib_cnt<=0; widx<=0;
            ddr_wr_req<=0; ddr_wr_word<=0; ddr_wr_data<=0;
            st<=B_RST;   // 复位后先重新初始化 SD 读卡器, 再读卡(否则 card_type 是旧值, 读卡会失败)
        end else begin
            dpb_wr_en<=0;
            case (st)
            B_WAIT: begin
                to_cnt<=to_cnt+1;
                if (ddr_calib_done) calib_cnt <= 28'd50_000_000;   // mark ready
                else if (calib_cnt != 28'd50_000_000) calib_cnt <= calib_cnt + 28'd1;
                // start once card present AND (DDR calibrated or 1s timeout)
                if (card_type != 2'd0 && (ddr_calib_done || calib_cnt == 28'd50_000_000)) begin
                    sector<=0; to_cnt<=0; st<=B_READ;
                end
                // SD 卡初始化(ACMD41 轮询)可能超过 1s。超时后绝不能再复位 sd_reader,
                // 否则每次都把它从初始化中途推倒重来, 永远等不到 card_type 置位,
                // 表现为加载失败但屏幕仍显示 SD:8(读卡器已就绪)。
                // 改为原地继续等, 累计 3 个 5s 窗口仍未就绪才判失败。
                else if (to_cnt==28'd250_000_000) begin   // 5s 仍未就绪
                    if (retry_cnt >= 4'd3) st<=B_FAIL;
                    else begin
                        to_cnt<=28'd0;
                        retry_cnt<=retry_cnt+4'd1;
                    end
                end
            end
            B_RST: begin
                rstart<=0;
                rst_cnt<=rst_cnt+1;
                if (rst_cnt==4'd15) begin
                    rdr_reset<=0; to_cnt<=0; cap<=0; cap_cnt<=0;
                    retry_cnt<=retry_cnt+1; st<=B_WAIT;
                end
            end
            B_FAIL: begin
                // 卡不在/加载失败时仍释放 CPU：保持 cpu_hold=1 会让屏幕完全空白,
                // 无法区分"加载失败"和"程序没输出"。释放后 PC 空转, 屏幕上 SD:/BDON: 可辅助判断。
                rstart<=0; rdr_reset<=0;
                cpu_hold<=0; boot_done<=1;
                st<=B_DONE;
            end
            B_READ: begin
                rstart<=1;
                rsector<={26'd0, sector};
                if (rdone) begin
                    rstart<=0;
                    widx<=0;
                    st<=B_WRITE;
                end
            end
            B_WRITE: begin
                rstart<=0;
                ddr_wr_req<=0;
                if (to_dpb) begin
                    // write one word to DPB (single cycle)
                    dpb_wr_en   <= 1;
                    dpb_wr_addr <= gword[9:0];
                    dpb_wr_data <= buf_word;
                    if (widx == 7'd127) begin
                        // DPB 已装满 4KB: 后面的程序要落 DDR, 先等 DDR 校准
                        if (sector == NUM_SECTORS - 6'd1) begin
                            rd_step<=0; st<=B_RDBK;
                        end else if (ddr_calib_done) begin
                            sector<=sector+6'd1; st<=B_READ;
                        end else begin
                            to_cnt<=0; st<=B_WAITD;   // 校准未完成 -> 等一会, 别直接放弃
                        end
                    end else widx <= widx + 7'd1;
                end else if (ddr_calib_done) begin
                    // write one word to DDR (handshake) — only when DDR is calibrated
                    ddr_wr_req  <= 1;
                    ddr_wr_word <= ddr_word;
                    ddr_wr_data <= buf_word;
                    if (ddr_wr_accept) begin
                        ddr_wr_req <= 0;
                        if (widx == 7'd127) begin
                            if (sector == NUM_SECTORS - 6'd1) begin rd_step<=0; st<=B_RDBK; end
                            else begin sector<=sector+6'd1; st<=B_READ; end
                        end else widx <= widx + 7'd1;
                    end
                end else begin
                    // DDR not calibrated: skip the write, do not stall boot.
                    // (Safety net — normally we stop at sector 7 above.)
                    if (widx == 7'd127) begin rd_step<=0; st<=B_RDBK; end
                    else widx <= widx + 7'd1;
                end
            end
            B_WAITD: begin
                // 等 DDR 校准完成再往 DDR 里搬数据 (最多 ~0.5s)
                // 超时就放弃 DDR, 只跑 DPB 里的 4KB 程序
                rstart<=0; ddr_wr_req<=0;
                to_cnt<=to_cnt+28'd1;
                if (ddr_calib_done) begin
                    to_cnt<=0; sector<=sector+6'd1; st<=B_READ;
                end else if (to_cnt==28'd25_000_000) begin
                    rd_step<=0; st<=B_RDBK;
                end
            end
            B_RDBK: begin
                rstart<=0;
                rd_en<=1;
                case (rd_step)
                    5'd0:  begin rd_addr<=10'd0; rd_step<=5'd1;  end
                    5'd1:  begin rd_step<=5'd2;  end
                    5'd2:  begin rdbk[255:224]<=dpb_dout; rd_addr<=10'd1; rd_step<=5'd3;  end
                    5'd3:  begin rd_step<=5'd4;  end
                    5'd4:  begin rdbk[223:192]<=dpb_dout; rd_addr<=10'd2; rd_step<=5'd5;  end
                    5'd5:  begin rd_step<=5'd6;  end
                    5'd6:  begin rdbk[191:160]<=dpb_dout; rd_addr<=10'd3; rd_step<=5'd7;  end
                    5'd7:  begin rd_step<=5'd8;  end
                    5'd8:  begin rdbk[159:128]<=dpb_dout; rd_addr<=10'd4; rd_step<=5'd9;  end
                    5'd9:  begin rd_step<=5'd10; end
                    5'd10: begin rdbk[127:96] <=dpb_dout; rd_addr<=10'd5; rd_step<=5'd11; end
                    5'd11: begin rd_step<=5'd12; end
                    5'd12: begin rdbk[95:64]  <=dpb_dout; rd_addr<=10'd6; rd_step<=5'd13; end
                    5'd13: begin rd_step<=5'd14; end
                    5'd14: begin rdbk[63:32]  <=dpb_dout; rd_addr<=10'd7; rd_step<=5'd15; end
                    5'd15: begin rd_step<=5'd16; end
                    5'd16: begin rdbk[31:0]   <=dpb_dout; rd_step<=5'd17; end
                    5'd17: begin rd_en<=0; cpu_hold<=0; boot_done<=1; st<=B_DONE; end
                    default: st<=B_DONE;
                endcase
            end
            B_DONE: begin rstart<=0; rd_en<=0; end
            default: st<=B_WAIT;
            endcase

            // stream incoming bytes into the sector buffer + capture first 32 bytes
            if (outen && !boot_done) begin
                sec_buf[outaddr] <= outbyte;
                if (cap_cnt < 6'd32) begin
                    cap <= {cap[247:0], outbyte};
                    cap_cnt <= cap_cnt + 6'd1;
                end
            end
        end
    end
endmodule
