// 32 通道 LSE 定时器：每个通道两个 16 位计数寄存器（周期 / 占空比），
// 另加一组中断配置（独立使能 + 独立 ISR_ID）。
// 配置字（cpumode ADDR=4~15 写入，由 CPU_MODE 拼好）：
//   cfg[31:27] = 通道号 0~31
//   cfg[26:25] = 寄存器（00=周期，01=占空比，10=中断设置）
//   cfg[15:0]  = 值
//     周期/占空比：LSE 32.768kHz 节拍数，周期写 0 停止该通道
//     中断设置  ：cfg[15]=中断使能，cfg[7:0]=该通道上报的中断号（0~255）
// 每周期结束产生一次中断节拍；挂起位在使能时置位，响应后由 ack 清除。
module timer(
    input lse_clk,              // LSE 时基，由 LSE.v 从 sys_clk 分频得到
    input clk,                  // 系统时钟：配置锁存与中断请求域
    input rst,                  // 高有效
    input wr,                   // 配置写使能
    input [31:0] cfg,           // 配置字
    input ack,                  // 中断响应，清除当前通道挂起
    output [31:0] pwm,          // 32 路波形，后续可映射到 GPIO
    output reg irq,             // 中断请求（电平，保持到 ack）
    output reg [7:0] irq_id,    // 当前请求通道上报的中断号

    // 读出接口（由 IO 指令 tmr_rd 访问）
    input [4:0]  rd_ch,         // 读通道号
    input [1:0]  rd_sel,        // 00=计数器 01=周期 10=占空比 11=中断配置
    output [15:0] rd_data       // 读出的数据
);

    localparam CH = 32;

    // ---- 系统时钟域锁存配置 ----
    reg [15:0] per [0:CH-1];
    reg [15:0] dty [0:CH-1];
    reg        isr_en [0:CH-1];  // 该通道中断使能
    reg [7:0]  isr_id [0:CH-1];  // 该通道上报的中断号
    integer k;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (k = 0; k < CH; k = k + 1) begin
                per[k]    <= 16'd0;
                dty[k]    <= 16'd0;
                isr_en[k] <= 1'b0;
                isr_id[k] <= 8'd0;
            end
        end else if (wr) begin
            case (cfg[26:25])
                2'b00: per[cfg[31:27]] <= cfg[15:0];
                2'b01: dty[cfg[31:27]] <= cfg[15:0];
                2'b10: begin
                    isr_en[cfg[31:27]] <= cfg[15];
                    isr_id[cfg[31:27]] <= cfg[7:0];
                end
                default: ;
            endcase
        end
    end

    // ---- 配置同步到 LSE 域（两级） ----
    reg [15:0] per_s1 [0:CH-1];
    reg [15:0] per_s2 [0:CH-1];
    reg [15:0] dty_s1 [0:CH-1];
    reg [15:0] dty_s2 [0:CH-1];
    integer m;
    always @(posedge lse_clk or posedge rst) begin
        if (rst) begin
            for (m = 0; m < CH; m = m + 1) begin
                per_s1[m] <= 16'd0;
                per_s2[m] <= 16'd0;
                dty_s1[m] <= 16'd0;
                dty_s2[m] <= 16'd0;
            end
        end else begin
            for (m = 0; m < CH; m = m + 1) begin
                per_s1[m] <= per[m];
                per_s2[m] <= per_s1[m];
                dty_s1[m] <= dty[m];
                dty_s2[m] <= dty_s1[m];
            end
        end
    end

    // ---- LSE 域周期计数 ----
    reg [15:0] cnt [0:CH-1];
    reg        tick_t [0:CH-1];  // 每周期结束翻转一次，供系统域同步
    integer n;
    always @(posedge lse_clk or posedge rst) begin
        if (rst) begin
            for (n = 0; n < CH; n = n + 1) begin
                cnt[n]    <= 16'd0;
                tick_t[n] <= 1'b0;
            end
        end else begin
            for (n = 0; n < CH; n = n + 1) begin
                if (per_s2[n] == 16'd0) begin
                    cnt[n] <= 16'd0;
                end else if (cnt[n] >= per_s2[n] - 16'd1) begin
                    cnt[n]    <= 16'd0;
                    tick_t[n] <= ~tick_t[n];
                end else begin
                    cnt[n] <= cnt[n] + 16'd1;
                end
            end
        end
    end

    // ---- PWM 输出：计数器小于占空比时为高 ----
    genvar g;
    generate
        for (g = 0; g < CH; g = g + 1) begin : pwm_gen
            assign pwm[g] = (per_s2[g] != 16'd0) && (cnt[g] < dty_s2[g]);
        end
    endgenerate

    // ---- 系统时钟域：同步节拍并维护中断挂起 ----
    reg [2:0]      sync [0:CH-1];
    reg            tick_d [0:CH-1];
    reg [CH-1:0]   pend;
    reg [4:0]      ch_sel;       // 当前请求通道：最低有效挂起位
    integer p;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (p = 0; p < CH; p = p + 1) begin
                sync[p]   <= 3'd0;
                tick_d[p] <= 1'b0;
            end
            pend <= {CH{1'b0}};
        end else begin
            for (p = 0; p < CH; p = p + 1) begin
                sync[p]   <= {sync[p][1:0], tick_t[p]};
                tick_d[p] <= sync[p][2];
                if (sync[p][2] != tick_d[p]) begin
                    pend[p] <= isr_en[p];   // 未使能中断的通道不产生挂起
                end
            end
            if (ack) begin
                pend[ch_sel] <= 1'b0;
            end
        end
    end

    always @(*) begin
        ch_sel = 5'd0;
        irq_id = 8'd0;
        irq    = 1'b0;
        for (p = CH - 1; p >= 0; p = p - 1) begin
            if (pend[p] && isr_en[p]) begin
                ch_sel = p[4:0];        // 最低通道优先，ack 按通道清挂起
                irq_id = isr_id[p];     // 上报该通道配置的中断号
                irq    = 1'b1;
            end
        end
    end

    // ---- 读出：计数器/周期/占空比/中断配置 ----
    // LSE 时基由 sys_clk 分频而来，两个域同源，计数器可直接读出。
    assign rd_data = (rd_sel == 2'b00) ? cnt[rd_ch] :
                     (rd_sel == 2'b01) ? per[rd_ch] :
                     (rd_sel == 2'b10) ? dty[rd_ch] :
                                         {isr_en[rd_ch], 7'b0, isr_id[rd_ch]};

endmodule
