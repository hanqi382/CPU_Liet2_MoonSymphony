module Stack(
    input POP,
    input PHSH,
    input clk,
    input rst,
    input [31:0] input_Stack,
    output [31:0] output_Stack
);
    // 256 项 x 32 位；stack_pointer 指向下一个可写位置。
    reg [31:0] Stackfile[0:255];
    reg [8:0] stack_pointer;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            stack_pointer <= 9'd0;
        end else if (POP && !PHSH) begin
            if (stack_pointer > 0)
                stack_pointer <= stack_pointer - 1'b1;
        end else if (PHSH && !POP) begin
            if (stack_pointer < 256) begin
                Stackfile[stack_pointer[7:0]] <= input_Stack;
                stack_pointer <= stack_pointer + 1'b1;
            end
        end
    end

    assign output_Stack = (stack_pointer > 0) ? Stackfile[stack_pointer-1'b1] : 32'b0;

endmodule
