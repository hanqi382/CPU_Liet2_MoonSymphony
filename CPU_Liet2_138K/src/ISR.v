module isr(
    input clk,
    input rst,                     // 硬件复位，高有效
    input EN,                      // 模块使能
    input isr_j,                   // 中断请求，上升沿触发
    input [7:0] isr_id,            // 请求中断号
    input isr_w,                   // 配置写使能（cpumode ADDR=2/3）
    input [7:0] cfg_id,            // 配置中断号
    input [25:0] cfg_vec,          // 配置入口字地址
    input jump_byte_mode,          // 1: PC 入口需要字节地址（与 CALL 返回地址一致）
    input [31:0] pc_now,           // 中断点 PC（已指向被打断指令的下一条）

    output reg [31:0] pc_next,     // 中断入口地址，送 PC 装载
    output reg jump,               // 跳转使能，送 PC
    output reg PUSH,               // 压栈使能，送硬件 Stack
    output reg [31:0] push_data    // 压栈数据：中断返回地址
);
    localparam ISR_NUM = 256;
    reg [31:0] isr_vec [0:ISR_NUM-1];   // 向量表：isr_id -> 中断入口字地址
    reg isr_j_d;                        // 中断请求上一拍，用于取上升沿
    integer vi;                         // 复位时逐项清零用

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            // 整表复位：既让未配置项跳到 0，也强制该表用寄存器实现（组合读）。
            // 不做复位时，256 项会被综合成 BSRAM，读延迟变 1 拍，pc_next 取到错值导致 PC 跑飞。
            for (vi = 0; vi < ISR_NUM; vi = vi + 1)
                isr_vec[vi] <= 32'b0;
            pc_next   <= 32'b0;
            jump      <= 1'b0;
            PUSH      <= 1'b0;
            push_data <= 32'b0;
            isr_j_d   <= 1'b0;
        end else begin
            // 默认拉低：jump / PUSH 都是单拍脉冲。
            jump      <= 1'b0;
            PUSH      <= 1'b0;
            push_data <= 32'b0;
            isr_j_d   <= isr_j;

            if (EN && isr_w) begin
                // cpumode ADDR=2：中断号 + 入口地址一条指令写入向量表。
                isr_vec[cfg_id] <= {6'b0, cfg_vec};
            end else if (EN && isr_j && !isr_j_d) begin
                // 中断请求上升沿 → 返回地址压硬件 Stack，PC 跳中断入口。
                // 中断服务程序末尾用 ret 弹出 push_data 返回。
                PUSH      <= 1'b1;
                push_data <= jump_byte_mode ? (pc_now << 2) : pc_now;
                jump      <= 1'b1;
                pc_next   <= jump_byte_mode ? (isr_vec[isr_id] << 2) : isr_vec[isr_id];
            end
        end
    end

endmodule
