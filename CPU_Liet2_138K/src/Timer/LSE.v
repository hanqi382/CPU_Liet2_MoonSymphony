// LSE 时基：由系统时钟分频产生 32.768kHz 左右的时间基准，供 Timer 使用，
// 不再依赖外部 LSE 晶振引脚。
//   27MHz / 824 = 32767Hz，接近 32.768kHz，误差约 0.003%。
module lse(
    input clk,                  // 系统时钟（与 clk_in / sys_clk 同源）
    input rst,                  // 高有效
    output reg lse_clk          // 分频后的时基时钟，50% 占空比
);
    parameter DIV = 824;        // 分频系数：lse_clk 频率 = clk / DIV
    localparam HALF = DIV / 2;  // 半周期计数，用于翻转

    reg [9:0] cnt;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt     <= 10'd0;
            lse_clk <= 1'b0;
        end else if (cnt >= HALF - 1) begin
            cnt     <= 10'd0;
            lse_clk <= ~lse_clk;
        end else begin
            cnt <= cnt + 10'd1;
        end
    end

endmodule
