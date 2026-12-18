module RAM_controller(
    input clk,
    input rst,
    input RAM_en,
    input imm,
    input [31:0] Immediate,
    input [3:0] Opcode,
    input [31:0] addr_in,
    output reg [31:0] addr,
    input [31:0] data_in,
    output reg [31:0] data_out,
    input [31:0] RAM_out,
    output reg [31:0] RAM_in,
    output reg RAM_RE,
    output reg RAM_WE,
    input [25:0] pc_addr,
    input jump_byte_mode,
    input isr_push,                 // ISR 中断进入：把返回地址压硬件栈
    input [31:0] isr_push_data,     // ISR 压栈数据（返回地址）
    output [31:0] stack_data
);
    wire stack_pop  = RAM_en && ((Opcode == 4'b1000) || (Opcode == 4'b1011));
    // 中断压栈优先：中断进入时即使当前指令是 push/call 也先保存返回地址。
    wire stack_push = isr_push || (RAM_en && ((Opcode == 4'b1001) || (Opcode == 4'b1010)));

    // CALL 执行期间先在 negedge 保存当前 PC，进入 Stack 时再 +1。
    reg [25:0] call_pc;
    always @(negedge clk or posedge rst) begin
        if (rst)
            call_pc <= 26'b0;
        else if (RAM_en && (Opcode == 4'b1010))
            call_pc <= pc_addr;
    end

    wire [31:0] stack_return_addr = jump_byte_mode
                                  ? {call_pc + 1'b1, 2'b00}
                                  : (call_pc + 1'b1);

    Stack Stack_inst(
        .clk(clk),
        .rst(rst),
        .POP(stack_pop),
        .PHSH(stack_push),
        .input_Stack(isr_push ? isr_push_data :
                     ((Opcode == 4'b1010) ? stack_return_addr : data_in)),
        .output_Stack(stack_data)
    );

    always @(*) begin
        // 【关键】全部输出先赋默认值，彻底消除锁存器
        addr      = 32'b0;
        RAM_in    = 32'b0;
        data_out  = 32'b0;
        RAM_RE    = 1'b0;
        RAM_WE    = 1'b0;

        if (RAM_en) begin
                case (Opcode)
                    // ========== LOAD 操作（读内存）==========
                    4'b0000: begin // load8
                        data_out = RAM_out[7:0];
                        RAM_RE = 1'b1;
                        RAM_WE = 1'b0;
                    end
                    4'b0001: begin // load16
                        data_out = RAM_out[15:0];
                        RAM_RE = 1'b1;
                        RAM_WE = 1'b0;
                    end
                    4'b0010: begin // load32
                        data_out = RAM_out[31:0];
                        RAM_RE = 1'b1;
                        RAM_WE = 1'b0;
                    end
                    4'b0011: begin // pload
                        data_out = RAM_out[31:0];
                        RAM_RE = 1'b1;
                        RAM_WE = 1'b0;
                    end

                    // ========== STORE 操作（写内存）==========
                    4'b0100: begin // store8
                        RAM_in = data_in[7:0];
                        RAM_RE = 1'b0;
                        RAM_WE = 1'b1;
                    end
                    4'b0101: begin // store16
                        RAM_in = data_in[15:0];
                        RAM_RE = 1'b0;
                        RAM_WE = 1'b1;
                    end
                    4'b0110: begin // store32
                        RAM_in = data_in[31:0];
                        RAM_RE = 1'b0;
                        RAM_WE = 1'b1;
                    end

                    // ========== STACK 操作 ==========
                    // RAM_RE 在这里兼作写回选择（Top 里 WR_BUS.mux_1），
                    // pop/ret 必须置 1 才能把栈顶值写回寄存器。
                    4'b1000: begin // pop：返回栈顶值，Stack 在 posedge 弹栈
                        data_out = stack_data;
                        RAM_RE = 1'b1;
                    end
                    4'b1001: begin // push：不写内存，目标寄存器固定为 zr
                        data_out = 32'b0;
                        RAM_RE = 1'b1;
                    end
                    4'b1010: begin // call：返回地址压栈，PC 跳转由顶层完成
                        data_out = 32'b0;
                        RAM_RE = 1'b1;
                    end
                    4'b1011: begin // ret：弹出返回地址，PC 装载由顶层完成
                        data_out = stack_data;
                        RAM_RE = 1'b1;
                    end

                    default: begin
                        RAM_in = 32'b0;
                        data_out = 32'b0;
                        RAM_RE = 1'b0;
                        RAM_WE = 1'b0;
                    end
            endcase
        end

        // 地址选择逻辑
        if (imm) begin
            addr = Immediate;
        end else begin
            addr = addr_in;
        end
    end

endmodule