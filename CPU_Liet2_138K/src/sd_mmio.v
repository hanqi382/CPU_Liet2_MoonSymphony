`timescale 1ns / 1ps
// sd_mmio.v — CPU 内存映射 SD 卡读写接口 + 512B 扇区缓冲
// 地址映射 (CPU RAM_ADDR[15:12]==4'hF 选通, 低 4 位译码):
//   0xF000  STATUS/CMD : 读 bit0=busy bit1=done bit2=error bit3=card_ok
//                        写 1=触发读扇区, 2=触发写扇区 (自动清 done/error)
//   0xF004  SD_LBA     : 32 位扇区号 (LBA)
//   0xF008  SD_BUF_IDX : 缓冲字节索引 0..511 (访问 DATA 后自增)
//   0xF00C  SD_BUF_DATA: 读/写缓冲当前字节 (索引自增)
module sd_mmio(
    input             clk,
    input             rst,
    input             enable,       // 运行时才工作 (= sd_boot_done, 启动期间屏蔽)

    // ===== CPU 内存映射接口 =====
    input      [15:0] addr,
    input             we,
    input             re,
    input      [31:0] wdata,
    output reg [31:0] rdata,

    // ===== sd_reader 接口 =====
    input      [ 1:0] card_type,
    // 读
    output reg        rstart,
    output reg [31:0] rsector,
    input             rdone,
    input             outen,
    input      [ 8:0] outaddr,
    input      [ 7:0] outbyte,
    // 写
    output reg        wstart,
    output reg [31:0] wsector,
    input             wdone,
    input             werror,
    input      [ 8:0] inaddr,       // sd_reader 请求的字节索引
    output     [ 7:0] inbyte,       // 缓冲对应字节 (组合输出)
    output     [ 1:0] dbg_st,       // 0=IDLE 1=READ 2=WRITE
    input      [25:0] pc_addr       // 当前指令 PC: 用来区分"新的一条指令"
);

    // 512B 扇区缓冲
    reg [7:0] sector_buf [0:511];

    // 寄存器
    reg [31:0] lba     = 32'b0;
    reg [ 8:0] sector_buf_idx = 9'b0;
    reg        busy    = 1'b0;
    reg        done    = 1'b0;
    reg        error   = 1'b0;

    localparam IDLE=0, OP_READ=1, OP_WRITE=2;
    reg [1:0] st = IDLE;

    wire card_ok = (card_type != 2'd0);

    // CPU 一次 store/load 只应动作一次。不能用电平边沿检测: 程序里常有
    // 连续的 store_8 [0xF00C] 写缓冲区, we 会一直保持 1, 边沿只识别到第一条,
    // 后面的字节全被丢掉 (现象: 写状态 0A 成功, 读回来永远是 0)。
    // 改用 PC 变化识别"新指令": PC 没变说明还是同一条指令(PC 被 hold), 不重复动作。
    reg [25:0] pc_d;
    wire new_instr = (pc_addr != pc_d);
    wire cpu_wr = we & new_instr;
    wire cpu_rd = re & new_instr;

    always @(posedge clk) begin
        if (rst)
            pc_d <= 26'b0;
        else
            pc_d <= pc_addr;
    end

    // SD 写取数: 组合读缓冲
    assign inbyte = sector_buf[inaddr];
    assign dbg_st = st;

    // 寄存器读 (组合)
    always @(*) begin
        rdata = 32'b0;
        case (addr[3:0])
            4'h0: rdata = {28'b0, card_ok, error, done, busy};
            4'h4: rdata = lba;
            4'h8: rdata = {23'b0, sector_buf_idx};
            4'hC: rdata = {24'b0, sector_buf[sector_buf_idx]};
            default: rdata = 32'b0;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            lba<=0; sector_buf_idx<=0; busy<=0; done<=0; error<=0;
            rstart<=0; rsector<=0; wstart<=0; wsector<=0; st<=IDLE;
        end else begin
            // ---- 命令 FSM ----
            case (st)
                IDLE: begin
                    rstart <= 1'b0;
                    wstart <= 1'b0;
                    if (enable && cpu_wr && addr[3:0]==4'h0) begin
                        if (wdata[1:0]==2'd1) begin        // 读扇区
                            done<=0; error<=0; busy<=1;
                            rstart<=1; rsector<=lba; st<=OP_READ;
                        end else if (wdata[1:0]==2'd2) begin  // 写扇区
                            done<=0; error<=0; busy<=1;
                            wstart<=1; wsector<=lba; st<=OP_WRITE;
                        end
                    end
                end
                OP_READ: begin
                    if (rdone) begin
                        rstart<=1'b0; busy<=1'b0; done<=1'b1; st<=IDLE;
                    end
                end
                OP_WRITE: begin
                    // 注意: werror 是单周期脉冲且超时路径不会拉 wdone,
                    // 必须同时判 werror, 否则出错时会永久卡在 OP_WRITE
                    if (wdone || werror) begin
                        wstart<=1'b0; busy<=1'b0; done<=1'b1;
                        if (werror) error<=1'b1;
                        st<=IDLE;
                    end
                end
                default: st<=IDLE;
            endcase

            // ---- LBA / IDX 寄存器写 ----
            if (cpu_wr && addr[3:0]==4'h4) lba <= wdata;
            if (cpu_wr && addr[3:0]==4'h8) sector_buf_idx <= wdata[8:0];

            // ---- 缓冲字节写 ----
            // CPU 写入只在真正读扇区 (st==OP_READ) 期间让位给 SD 填充。
            // 原来只看 outen: 读命令结束后 outen/outaddr/outbyte 可能还挂着旧值,
            // 会把 CPU 刚写进去的 4 个字节连续覆盖掉, 结果写卡时送出去的是全 0
            // (现象: 写状态 0A 成功, 但读回来永远是 0)。
            if (outen && enable && (st == OP_READ)) begin
                sector_buf[outaddr] <= outbyte;
            end else if (cpu_wr && addr[3:0]==4'hC) begin
                sector_buf[sector_buf_idx] <= wdata[7:0];
                sector_buf_idx <= sector_buf_idx + 9'd1;
            end

            // ---- 缓冲字节读 (CPU load): 读完自增 ----
            if (cpu_rd && addr[3:0]==4'hC) begin
                sector_buf_idx <= sector_buf_idx + 9'd1;
            end
        end
    end

endmodule
