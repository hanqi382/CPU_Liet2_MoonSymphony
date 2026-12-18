module SYS_CLK(
    input clk_in,
    input clk_modk,
    output High_CLK,
    output reg clk_out,
    output clk_fix,
    output [1:0] clk_mode
);
    wire OSC_CLK;
    //wire High_CLK;
    reg clk_mod;
    assign clk_mode = clk_mod;

    // 27MHz分频到5Hz需要分频约5,400,000倍
    // 2^22 = 4,194,304, 2^23 = 8,388,608
    // 我们使用23位计数器来实现约5.1Hz的输出
    reg [22:0] counter = 0;
    wire divided_clk;

    always @(posedge clk_in) begin
        counter <= counter + 1;
    end

    assign divided_clk = counter[22]; // 大约5.1Hz

    // 安全时钟选择: 任何模式都必须有真实驱动。
    // 原实现的模式2/3分别选择无驱动的 OSC_CLK/High_CLK, clk_mod 又无复位;
    // clk_modk 悬空或受干扰时会把 CPU 时钟切到无驱动源, 表现为运行中停住。
    always @(*) begin
        case (clk_mod)
            2'd0: clk_out = clk_in;
            //2'd1: clk_out = divided_clk;  // 约 5Hz, 供手动慢速观察
            default: clk_out = clk_in;    // 2/3 无可用时钟源, 回退主时钟
        endcase
    end

    // 固定硬件时钟: 始终等于输入时钟, 不受 clk_mod 切换影响。
    // DDR3 / SD 卡 / HDMI / DPB 等外设必须跑固定频率, 只有 CPU 核心
    // 使用可切换的 clk_out, 否则降速时 SD 协议和 DDR 握手都会失效。
    assign clk_fix = clk_in;

    // 上电/外部复位后固定从主时钟开始, 避免触发器初值不确定。
    initial clk_mod = 2'd0;
    always @(posedge clk_modk) begin
        clk_mod <= clk_mod + 2'd1;
    end
endmodule
