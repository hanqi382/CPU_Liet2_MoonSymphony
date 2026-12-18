`timescale 1ns / 1ps

// 注意：模块名必须与文件名 TB_ALU.v 完全一致
module TB_ALU; 

    reg EN;
    reg imm;
    reg [3:0] Opcode;
    reg [31:0] A;
    reg [31:0] B;
    reg [31:0] Immediate;
    wire [31:0] Result;

    // 实例化你的 ALU 模块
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
        // 初始化信号
        EN = 0; imm = 0; Opcode = 0; 
        A = 0; B = 0; Immediate = 0;

        // 简单测试加法
        #10;
        EN = 1; imm = 0; Opcode = 4'd4; 
        A = 32'h10; B = 32'h20;
        
        #10;
        $display("Test Result = %h", Result);
        
        #100;
        $finish;
    end
endmodule