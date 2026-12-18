module cond(
    input clk,                    // 保留：条件比较为纯组合逻辑
    input Mode,
    input jump_en,
    input cond_direct_cmp,        // cpumode Q0[1]：1=寄存器/立即数直接比较
    input [31:0] Flags,           // 直接比较模式下为 Argument_A(rA)
    input [31:0] DATA_B,          // 非立即数跳转的 rB
    input [31:0] wr_data,         // 立即数跳转时为 Destination 字段指定的 rB
    input [3:0] Condition,
    input imm,
    input [31:0] Immediate,
    output reg jump,
    output reg [31:0] jump_addr
);

    // 跳转指令的两个操作数：
    //   imm=1：rA 与 Destination[23:20] 对应的 rB 比较，目标地址在 Immediate；
    //   imm=0：rA 与 Argument_B[11:8] 对应的 rB 比较，目标地址来自 wr_data。
    // COND 只选择原始目标地址；字节地址到 word 地址的换算由 PC 入口完成。
    wire [31:0] cmp_b = imm ? wr_data : DATA_B;

    always @(*) begin
        // 所有分支均显式赋值，避免组合逻辑锁存。
        jump      = 1'b0;
        jump_addr = (Mode == 1'b1 || imm == 1'b0) ? wr_data : Immediate;

        if (jump_en) begin
            if (cond_direct_cmp) begin
                // 新 COND：无符号直接比较。
                case (Condition)
                    4'h1: jump = (Flags == cmp_b);                  // EQ
                    4'h9: jump = (Flags != cmp_b);                  // NE
                    4'h2: jump = (Flags <  cmp_b);                  // LT
                    4'h3: jump = (Flags <= cmp_b);                  // LE
                    4'hA: jump = (Flags >= cmp_b);                  // GE
                    4'hB: jump = (Flags >  cmp_b);                  // GT
                    4'h8: jump = 1'b1;                              // JMP
                    default: jump = 1'b0;
                endcase
            end else if (Condition == 4'h8) begin
                jump = 1'b1;                              // JMP 不依赖直比模式
            end else if (Mode == 1'b0) begin
                // 兼容旧标志位模式。
                if (Condition[3]) begin
                    jump = ~(Flags[0] & Condition[0] |
                             Flags[1] & Condition[1] |
                             Flags[2] & Condition[2]);
                end else begin
                    jump = Flags[0] & Condition[0] |
                           Flags[1] & Condition[1] |
                           Flags[2] & Condition[2];
                end
            end else begin
                // 兼容旧比较模式，保留原操作码含义。
                case (Condition)
                    4'h0: jump = (Flags == DATA_B);
                    4'h1: jump = (Flags != DATA_B);
                    4'h2: jump = (Flags <  DATA_B);
                    4'h3: jump = (Flags <= DATA_B);
                    4'h4: jump = (Flags >  DATA_B);
                    4'h5: jump = (Flags >= DATA_B);
                    default: jump = 1'b0;
                endcase
            end
        end
    end

endmodule
