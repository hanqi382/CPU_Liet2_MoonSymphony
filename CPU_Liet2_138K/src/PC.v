module PC(
    input clk,
    input rst,
    input hold,            // 1: freeze PC (DDR access in progress)
    input pc_jump_en,
    input jump_byte_mode,  // 1: pc_in 为字节地址，装载前右移 2 位转成 word 地址
    input [31:0] pc_in,
    output reg [25:0] pc_out
);
    // 所有跳转来源统一在 PC 入口换算，新增跳转类型无需各自处理地址单位。
    wire [31:0] pc_target = jump_byte_mode ? {2'b00, pc_in[31:2]} : pc_in;
    //reg [31:0] pc_out;
    // 跳转与递增共用 negedge，避免把组合目标地址接入异步装载路径。
    always @(negedge clk or negedge rst) begin
        if (!rst) begin
            pc_out <= 26'b0;
        end else if (pc_jump_en) begin
            pc_out <= pc_target[25:0];
        end else if (!hold) begin
            pc_out <= pc_out + 1'b1;
        end
    end
endmodule
