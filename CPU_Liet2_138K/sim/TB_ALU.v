`timescale 1ns / 1ps

module TB_ALU;

    // 信号定义
    reg EN;
    reg imm;
    reg [3:0] Opcode;
    reg [31:0] A;
    reg [31:0] B;
    reg [31:0] Immediate;
    wire [31:0] Result;

    // 实例化待测模块
    ALU uut (
        .EN(EN),
        .imm(imm),
        .Opcode(Opcode),
        .A(A),
        .B(B),
        .Immediate(Immediate),
        .Result(Result)
    );

    initial begin
        // 波形生成放在激励最开头，保证优先执行
        $dumpfile("alu_wave.vcd");
        $dumpvars(0, TB_ALU);

        // 初始化
        EN = 0; imm = 0; Opcode = 0;
        A = 0; B = 0; Immediate = 0;

        #10;
        $display("========================================");
        $display("           ALU Testbench Start          ");
        $display("========================================");

        // --- 测试 1: 使能关闭 ---
        EN = 0; imm = 0; Opcode = 4'd4; A = 32'h10; B = 32'h20;
        #10;
        check_result("EN=0 (Disable)", 32'h00000000);

        // --- 测试 2: 立即数选择 ---
        EN = 1; imm = 1; Opcode = 4'd4; A = 32'h10; B = 32'h20; Immediate = 32'hFF;
        #10;
        check_result("IMM=1 (ADD A+Imm)", 32'h10F); // 0x10 + 0xFF

        EN = 1; imm = 0; Opcode = 4'd4; A = 32'h10; B = 32'h20; Immediate = 32'hFF;
        #10;
        check_result("IMM=0 (ADD A+B)", 32'h30);    // 0x10 + 0x20

        // --- 测试 3: 逻辑运算 ---
        A = 32'hF0F0F0F0; B = 32'hFF00FF00;

        EN = 1; imm = 0; Opcode = 4'd0; // NAND
        #10; check_result("NAND", ~(32'hF0F0F0F0 & 32'hFF00FF00));

        Opcode = 4'd1; // OR
        #10; check_result("OR", 32'hF0F0F0F0 | 32'hFF00FF00);

        Opcode = 4'd2; // AND
        #10; check_result("AND", 32'hF0F0F0F0 & 32'hFF00FF00);

        Opcode = 4'd3; // NOR
        #10; check_result("NOR", ~(32'hF0F0F0F0 | 32'hFF00FF00));

        Opcode = 4'd6; // XOR
        #10; check_result("XOR", 32'hF0F0F0F0 ^ 32'hFF00FF00);

        // --- 测试 4: 算术运算 ---
        A = 32'h00000010; B = 32'h00000020;
        Opcode = 4'd4; // ADD
        #10; check_result("ADD", 32'h30);

        Opcode = 4'd5; // SUB
        #10; check_result("SUB", 32'hFFFFFFF0); // 16 - 32 = -16 (补码)

        // --- 测试 5: 移位运算 ---
        A = 32'h80000001; B = 32'h00000004; // 移位量 = 4

        Opcode = 4'd7; // LSL
        #10; check_result("LSL", 32'h00000010);

        Opcode = 4'd8; // LSR
        #10; check_result("LSR", 32'h08000000);

        Opcode = 4'd9; // ASR (关键测试：符号位扩展)
        #10; check_result("ASR", 32'hF8000000); // 1111...1000

        // --- 测试 6: 比较运算 ---
        A = 32'hFFFFFFF0; // -16 (有符号), 4294967280 (无符号)
        B = 32'h00000010; // 16

        Opcode = 4'd10;
        #10;
        // Result[0]: EQ (False), Result[1]: LT Unsigned (False), Result[2]: LT Signed (True, -16 < 16)
        // 预期: 32'b100 (即 4)
        check_result("CMP (-16 vs 16)", 32'h00000004);

        A = 32'h00000010; B = 32'h00000010;
        #10;
        // Result[0]: EQ (True) -> 32'b001 (即 1)
        check_result("CMP (10 vs 10)", 32'h00000001);

        $display("========================================");
        $display("           All Tests Completed          ");
        $display("========================================");
        #100;
        $finish;
    end

    // 辅助检查任务
    task check_result;
        input [255:0] test_name;
        input [31:0] expected;
        begin
            if (Result === expected) begin
                $display("[PASS] %-20s | Result: 0x%08h", test_name, Result);
            end else begin
                $display("[FAIL] %-20s | Expected: 0x%08h, Got: 0x%08h", test_name, expected, Result);
            end
        end
    endtask

endmodule