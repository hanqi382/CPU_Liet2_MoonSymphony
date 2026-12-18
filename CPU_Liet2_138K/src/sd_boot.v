`timescale 1ns / 1ps
// sd_boot.v — 拷 SD 前 8 扇区(4096字节)到 Gowin_DPB
module sd_boot(
    input            clk,
    input            rst,
    input            enum_done,
    input            sec_done,
    input            sec_ok,
    output reg       sec_req,
    output reg [31:0] sec_lba,
    input  [4095:0]  sec_data,
    output reg       dpb_wr_en,
    output reg [9:0] dpb_wr_addr,
    output reg [31:0] dpb_wr_data,
    output reg       cpu_hold,
    output [2:0]     dbg_st
);
    assign dbg_st = st;
    reg [2:0] st;
    reg [3:0] sec_idx;
    reg [11:0] word_idx;
    reg [9:0]  total_wr;
    reg [24:0] to_cnt;

    localparam B_INIT=0, B_READ=1, B_WAIT=2, B_CPY=3, B_END=4;

    always @(posedge clk) begin
        if (rst) begin
            st<=B_INIT; cpu_hold<=1; sec_req<=0; dpb_wr_en<=0;
            sec_idx<=0; word_idx<=0; total_wr<=0; to_cnt<=0;
        end else begin
            sec_req<=0; dpb_wr_en<=0;
            case (st)
            B_INIT: begin
                to_cnt<=to_cnt+1;
                if (enum_done) begin sec_idx<=0; total_wr<=0; to_cnt<=0; st<=B_READ; end
                else if (to_cnt==25'd25_000_000) begin cpu_hold<=0; st<=B_END; end
            end
            B_READ: begin sec_lba<={28'd0,sec_idx}; sec_req<=1; st<=B_WAIT; end
            B_WAIT: if (sec_done) begin
                if (!sec_ok) begin cpu_hold<=0; st<=B_END; end
                else begin word_idx<=0; st<=B_CPY; end
            end
            B_CPY: begin
                dpb_wr_addr<=total_wr;
                dpb_wr_data<={sec_data[word_idx*32+24 +:8],
                              sec_data[word_idx*32+16 +:8],
                              sec_data[word_idx*32+8  +:8],
                              sec_data[word_idx*32   +:8]};
                dpb_wr_en<=1;
                word_idx<=word_idx+1;
                total_wr<=total_wr+1;
                if (word_idx==12'd511) begin
                    sec_idx<=sec_idx+4'd1;
                    if (sec_idx==4'd7) begin cpu_hold<=0; st<=B_END; end
                    else st<=B_READ;
                end
            end
            B_END: begin end
            default: st<=B_END;
            endcase
        end
    end
endmodule
