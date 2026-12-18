`timescale 1ns / 1ps
// sd_card.v — SPI Mode0 SD 卡驱动
// 修复:
//  1. POR 真正 100ms 延时 (24位计数器, 之前 11'd50000 被截断成 17us 卡没上电完)
//  2. 完整初始化: CMD0 -> CMD8 -> CMD55/ACMD41(循环到ready) (SDHC 必须, 之前缺失)
module sd_card(
    input            clk,
    input            rst,
    input            sd_miso,
    output reg       sd_clk,
    output reg       sd_cs,
    output reg       sd_mosi,
    input            sec_req,
    input  [31:0]    sec_lba,
    output reg [4095:0] sec_data,
    output reg       sec_done,
    output reg       sec_ok,
    output reg       enum_done,
    output [5:0]     dbg_st,
    output [7:0]     r1_dbg,
    output [7:0]     dbg_miso
);
    assign dbg_st = st;
    assign r1_dbg = r1_byte;  // SD 卡最后响应字节 (0xFF=无响应/空闲高)
    assign dbg_miso = miso_edge_cnt;  // MISO 边沿计数 (>0 = MISO 引脚有信号!)

    // === MISO 活动检测 ===
    reg        miso_prev;
    reg [7:0]  miso_edge_cnt;
    always @(posedge clk) begin
        if (rst) begin miso_prev<=sd_miso; miso_edge_cnt<=0; end
        else begin
            miso_prev <= sd_miso;
            if (sd_miso != miso_prev) miso_edge_cnt <= miso_edge_cnt + 1;
        end
    end

    // === SPI 引擎 ===
    reg [7:0]  pre_cnt;      // 分频计数器 (8位)
    reg        fast_mode;    // 0=慢(390kHz) 1=快(6.25MHz)
    reg        clk_phase;
    reg [7:0]  tx_shift;
    reg [2:0]  tx_bit;
    reg        tx_busy;
    reg [7:0]  rx_shift;
    reg [7:0]  rx_byte;
    reg        rx_valid;
    reg [7:0]  tx_d;
    reg        tx_pulse;

    // === 主 FSM ===
    reg [3:0]  st;
    reg [3:0]  tx_step;      // 命令内字节步 0..5
    reg [3:0]  r1_cnt;       // 响应字节计数
    reg [7:0]  r1_byte;      // 最近收到的 R1
    reg [23:0] por_cnt;      // 上电延时 (24位, ~100ms @50MHz)
    reg [7:0]  acmd_cnt;     // ACMD41 重试计数
    reg [31:0] lba_val;
    reg [9:0]  bcnt;
    reg [8:0]  bidx;

    localparam S_POR=0, S_CLK=1, S_CMD0=2, S_CMD8=3, S_CMD55=4, S_ACMD=5,
               S_OK=6, S_IDLE=7, S_RD=8, S_DATA=9, S_CRC=10;

    // 分频: slow = 128 分频 (390kHz), fast = 8 分频 (6.25MHz)
    wire [7:0] div_max = fast_mode ? 8'd7 : 8'd127;
    wire clk_en = (pre_cnt == div_max);
    wire tx_idle = !tx_busy;

    always @(posedge clk) begin
        if (rst) begin
            pre_cnt<=0; fast_mode<=0; clk_phase<=0;
            sd_clk<=0; sd_mosi<=1;
            tx_busy<=0; tx_shift<=8'hFF; tx_bit<=0;
            rx_shift<=8'hFF; rx_byte<=8'hFF; rx_valid<=0;
            tx_pulse<=0;
            st<=S_POR; sd_cs<=1; enum_done<=0; sec_done<=0; sec_ok<=0;
            por_cnt<=0; tx_step<=0; r1_cnt<=0; r1_byte<=0; acmd_cnt<=0;
            bcnt<=0; bidx<=0; sec_data<=0;
        end else begin
            rx_valid<=0; sec_done<=0; tx_pulse<=0;

            // === SPI 时钟引擎 ===
            if (clk_en) begin
                pre_cnt<=0;
                clk_phase<=~clk_phase;
                if (~clk_phase) begin sd_clk<=0; sd_mosi<=tx_busy?tx_shift[7]:1; end
                else begin
                    sd_clk<=1;
                    if (tx_busy) begin
                        rx_shift<={rx_shift[6:0],sd_miso};
                        tx_shift<={tx_shift[6:0],1'b1};
                        tx_bit<=tx_bit-3'd1;
                        if (tx_bit==0) begin tx_busy<=0; rx_byte<=rx_shift; rx_valid<=1; end
                    end else rx_shift<={rx_shift[6:0],sd_miso};
                end
            end else begin
                pre_cnt<=pre_cnt+8'd1;
            end
            if (tx_pulse && !tx_busy) begin tx_shift<=tx_d; tx_bit<=7; tx_busy<=1; end

            // === 主 FSM ===
            case (st)
            // 上电: CS=1, 等 100ms 让 SD 卡上电完成
            S_POR: begin
                sd_cs<=1;
                por_cnt<=por_cnt+1;
                if (por_cnt==24'd5_000_000) begin st<=S_CLK; por_cnt<=0; end
            end
            // 发 80+ 个 0xFF 时钟 (CS=1)
            S_CLK: begin
                if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; por_cnt<=por_cnt+1; end
                if (por_cnt>=24'd80) begin st<=S_CMD0; tx_step<=0; por_cnt<=0; end
            end
            // === CMD0: GO_IDLE_STATE ===
            S_CMD0: begin
                sd_cs<=0;
                case (tx_step)
                0: if (tx_idle) begin tx_d<=8'h40; tx_pulse<=1; tx_step<=1; end
                1: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=2; end
                2: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=3; end
                3: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=4; end
                4: if (tx_idle) begin tx_d<=8'h95; tx_pulse<=1; tx_step<=5; end
                5: if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; tx_step<=6; r1_cnt<=0; end
                default:
                    if (rx_valid) begin
                        r1_byte<=rx_byte;
                        r1_cnt<=r1_cnt+1;
                        if (rx_byte==8'h01) begin tx_step<=0; st<=S_CMD8; end
                        else if (rx_byte!=8'hFF) begin st<=S_POR; end  // 出错重启
                        else if (r1_cnt==8'd200) begin st<=S_POR; end   // 无响应超时重启
                    end else if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                endcase
            end
            // === CMD8: SEND_IF_COND (2.7~3.6V, 0x1AA) ===
            S_CMD8: begin
                case (tx_step)
                0: if (tx_idle) begin tx_d<=8'h48; tx_pulse<=1; tx_step<=1; end
                1: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=2; end
                2: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=3; end
                3: if (tx_idle) begin tx_d<=8'h01; tx_pulse<=1; tx_step<=4; end
                4: if (tx_idle) begin tx_d<=8'hAA; tx_pulse<=1; tx_step<=5; end
                5: if (tx_idle) begin tx_d<=8'h87; tx_pulse<=1; tx_step<=6; r1_cnt<=0; end
                6: if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; tx_step<=7; end
                default:
                    if (rx_valid) begin
                        r1_cnt<=r1_cnt+1;
                        if (tx_step==7) begin
                            r1_byte<=rx_byte;          // 记录 R1
                            tx_step<=8;
                        end else if (tx_step<12) begin
                            tx_step<=tx_step+1;        // 收 R7 的 4 字节
                        end else if (tx_step==12) begin
                            // R1+4R7 收完
                            if (r1_byte!=8'hFF) begin tx_step<=0; st<=S_CMD55; end
                            else st<=S_POR;            // 无响应重启
                        end
                        if (r1_cnt==8'd100) begin st<=S_POR; end // 超时
                    end else if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                endcase
            end
            // === CMD55: APP_CMD ===
            S_CMD55: begin
                case (tx_step)
                0: if (tx_idle) begin tx_d<=8'h77; tx_pulse<=1; tx_step<=1; end
                1: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=2; end
                2: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=3; end
                3: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=4; end
                4: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=5; end
                5: if (tx_idle) begin tx_d<=8'h01; tx_pulse<=1; tx_step<=6; r1_cnt<=0; end
                default:
                    if (rx_valid) begin
                        r1_cnt<=r1_cnt+1;
                        r1_byte<=rx_byte;
                        if (rx_byte==8'h01) begin tx_step<=0; st<=S_ACMD; end   // 正常
                        else if (rx_byte==8'h00) begin tx_step<=0; st<=S_ACMD; end
                        else if (rx_byte!=8'hFF) begin st<=S_POR; end           // 出错
                        else if (r1_cnt==8'd100) begin st<=S_POR; end           // 超时
                    end else if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                endcase
            end
            // === ACMD41: SD_SEND_OP_COND (HCS=1) ===
            S_ACMD: begin
                case (tx_step)
                0: if (tx_idle) begin tx_d<=8'h69; tx_pulse<=1; tx_step<=1; end
                1: if (tx_idle) begin tx_d<=8'h40; tx_pulse<=1; tx_step<=2; end
                2: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=3; end
                3: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=4; end
                4: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=5; end
                5: if (tx_idle) begin tx_d<=8'h77; tx_pulse<=1; tx_step<=6; end
                default:
                    if (rx_valid) begin
                        r1_byte<=rx_byte;
                        if (rx_byte==8'h00) begin st<=S_OK; end          // ready!
                        else if (rx_byte==8'h01) begin
                            // 未 ready, 重试 CMD55+ACMD41
                            acmd_cnt<=acmd_cnt+1;
                            if (acmd_cnt==8'd200) begin st<=S_POR; end   // 超时重启
                            else begin tx_step<=0; st<=S_CMD55; end
                        end
                        else if (rx_byte!=8'hFF) begin st<=S_POR; end
                        else begin
                            // 无响应也重试
                            acmd_cnt<=acmd_cnt+1;
                            if (acmd_cnt==8'd200) begin st<=S_POR; end
                            else begin tx_step<=0; st<=S_CMD55; end
                        end
                    end else if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                endcase
            end
            // 初始化完成
            S_OK: begin
                enum_done<=1; fast_mode<=1; sd_cs<=1; st<=S_IDLE;
            end
            // 空闲等待读请求
            S_IDLE: begin
                if (sec_req) begin st<=S_RD; lba_val<=sec_lba; tx_step<=0; r1_cnt<=0; end
            end
            // === CMD17: READ_SINGLE_BLOCK ===
            S_RD: begin
                sd_cs<=0;
                case (tx_step)
                0: if (tx_idle) begin tx_d<=8'h51; tx_pulse<=1; tx_step<=1; end
                1: if (tx_idle) begin tx_d<=lba_val[31:24]; tx_pulse<=1; tx_step<=2; end
                2: if (tx_idle) begin tx_d<=lba_val[23:16]; tx_pulse<=1; tx_step<=3; end
                3: if (tx_idle) begin tx_d<=lba_val[15:8];  tx_pulse<=1; tx_step<=4; end
                4: if (tx_idle) begin tx_d<=lba_val[7:0];   tx_pulse<=1; tx_step<=5; end
                5: if (tx_idle) begin tx_d<=8'h00; tx_pulse<=1; tx_step<=6; end
                default:
                    if (rx_valid) begin
                        r1_byte<=rx_byte;
                        if (rx_byte==8'hFE) begin st<=S_DATA; bcnt<=0; bidx<=0; sec_data<=0; end
                        else if (rx_byte!=8'hFF) begin st<=S_RD; tx_step<=0; end // 重试 CMD17
                    end else if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                endcase
            end
            // 读 512 字节数据
            S_DATA: begin
                if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; end
                else if (rx_valid) begin
                    sec_data[bidx +: 8] <= rx_byte;
                    bidx<=bidx+9'd8;
                    if (bcnt==9'd511) begin st<=S_CRC; tx_step<=0; end
                    else bcnt<=bcnt+10'd1;
                end
            end
            // 读 2 字节 CRC 后完成
            S_CRC: begin
                if (tx_idle) begin tx_d<=8'hFF; tx_pulse<=1; tx_step<=tx_step+1; end
                else if (rx_valid && tx_step>=2) begin
                    sec_ok<=1; sec_done<=1; st<=S_IDLE; sd_cs<=1;
                end
            end
            default: st<=S_POR;
            endcase
        end
    end
endmodule
