`timescale 1ns/1ps
// tb_ddr_sd.v —— 在 tb_cpu.v 基础上加入最小 DDR 读写模型(word 地址 >=0x400),
// 用于仿真验证 cond_ddr_sd 的控制流与 COND 直比跳转。SD 用简化应答模型。
module tb;
    reg clk = 0;
    always #10 clk = ~clk;
    reg rst = 1;

    reg  [31:0] pmem [0:1023];
    reg  [31:0] ddr_mem [0:16383];  // word 地址 0x400..0x43FF 的 DDR 内容
    reg  [31:0] instr_r;
    wire [25:0] PC_ADDR;
    wire        jump;
    wire [31:0] jump_addr;

    integer i, cyc;
    initial begin
        for (i=0;i<1024;i=i+1) pmem[i]=32'hE0000000;
        for (i=0;i<16384;i=i+1) ddr_mem[i]=32'h00000000;
        $readmemh("sim/program.hex", pmem);
        #100 rst = 0;
        for (cyc=0; cyc<400000; cyc=cyc+1) begin
            @(posedge clk);
            if (cyc % 50000 == 0) $display("[dbg] cyc=%0d pc=%0d instr=%08x", cyc, PC_ADDR, INSTR);
        end
        $display("=== sim end, pc=%0d ===", PC_ADDR);
        $finish;
    end

    always @(posedge clk) begin
        instr_r <= pmem[PC_ADDR[9:0]];
        if (!rst && PC_ADDR > 26'd400)
            $display("[%0t] !! PC IN DDR REGION pc=%0d", $time, PC_ADDR);
    end

    wire [31:0] INSTR = instr_r;

    wire [2:0] Mode; wire [3:0] Opcode, Destination, Argument_A, Argument_B;
    wire Is_Immedia; wire [15:0] Immediate;
    CU cu(.Instructio(INSTR), .Mode(Mode), .Opcode(Opcode), .Destination(Destination),
          .Argument_A(Argument_A), .Argument_B(Argument_B),
          .Is_Immedia(Is_Immedia), .Immediate(Immediate));

    reg IO_MODE, ALU_MODE, JUMP_MODE, RAM_MODE, CPU_Mode_cfg;
    always @(*) begin
        IO_MODE=0; ALU_MODE=0; JUMP_MODE=0; RAM_MODE=0; CPU_Mode_cfg=0;
        case (Mode)
            3'b000: IO_MODE=1;
            3'b001: ALU_MODE=1;
            3'b010: JUMP_MODE=1;
            3'b011: RAM_MODE=1;
            3'b100: CPU_Mode_cfg=1;
        endcase
    end

    wire [31:0] A_DBUS, B_DBUS, WR_BUS_ALU, WR_BUS_val, J_wr_data;
    CPU_ALU alu(.EN(ALU_MODE), .imm(Is_Immedia), .Opcode(Opcode),
                .A(A_DBUS), .B(B_DBUS), .Immediate(Immediate), .Result(WR_BUS_ALU));

    RegFiles rf(.clk(clk), .rst(rst), .Write_EN(~JUMP_MODE),
                .Write_Address({1'b0,Destination}), .Write_Data(WR_BUS_val),
                .RDA_EN(1'b1), .Address_A(Argument_A), .RDA(A_DBUS),
                .RDB_EN(1'b1), .Address_B(Argument_B), .RDB(B_DBUS),
                .wr_data(J_wr_data));

    reg cond_direct;
    always @(posedge clk) begin
        if (rst) cond_direct <= 1'b0;
        else if (CPU_Mode_cfg && Opcode == 4'd0)
            cond_direct <= Is_Immedia ? Immediate[1] : A_DBUS[1];
    end

    cond c0(.clk(clk), .Mode(Mode[0]), .jump_en(JUMP_MODE),
            .cond_direct_cmp(cond_direct), .Flags(A_DBUS), .DATA_B(B_DBUS),
            .Condition(Opcode), .jump(jump), .wr_data(J_wr_data),
            .jump_addr(jump_addr), .imm(Is_Immedia), .Immediate(Immediate));

    PC pc(.clk(clk), .rst(~rst), .hold(1'b0), .pc_out(PC_ADDR),
          .pc_jump_en(jump), .pc_in(jump_addr));

    wire [31:0] RAM_ADDR, RAM_OUT_DATA, RAM_IN_DATA;
    wire RAM_RE, RAM_WE;
    wire sd_region  = (RAM_ADDR[15:12] == 4'hF);
    wire ddr_region = (RAM_ADDR[31:10] != 0) && !sd_region;
    wire [25:0] ddr_idx = RAM_ADDR[25:0] - 26'h400;

    reg  [7:0] sd_buf [0:511];
    integer s;
    initial for (s=0;s<512;s=s+1) sd_buf[s]=8'h00;
    reg  [8:0] buf_idx;
    reg        sd_done;
    reg  [3:0] sd_cnt;
    // SD 状态字 bit0=busy bit1=done bit2=error bit3=card_ok (与 sd_mmio.v 一致)
    wire [7:0]  sd_status = 8'h08 | (sd_done ? 8'h02 : 8'h00) | ((sd_cnt != 0) ? 8'h01 : 8'h00);
    wire [31:0] sd_rdata = (RAM_ADDR[3:0]==4'h0) ? {24'b0, sd_status} :
                           (RAM_ADDR[3:0]==4'h4) ? 32'd100 :
                           (RAM_ADDR[3:0]==4'h8) ? {23'b0, buf_idx} :
                           (RAM_ADDR[3:0]==4'hC) ? {24'b0, sd_buf[buf_idx]} : 32'b0;
    wire [31:0] mem_rdata = sd_region ? sd_rdata :
                            (ddr_region ? ddr_mem[ddr_idx] : pmem[RAM_ADDR[9:0]]);

    RAM_controller rc(.clk(clk), .rst(rst), .RAM_en(RAM_MODE), .Opcode(Opcode),
                      .addr(RAM_ADDR), .addr_in(B_DBUS), .imm(Is_Immedia),
                      .Immediate(Immediate), .data_in(A_DBUS), .data_out(RAM_OUT_DATA),
                      .RAM_out(mem_rdata), .RAM_in(RAM_IN_DATA),
                      .RAM_RE(RAM_RE), .RAM_WE(RAM_WE));

    always @(posedge clk) begin
        if (!rst && RAM_WE && !sd_region && !ddr_region)
            pmem[RAM_ADDR[9:0]] <= RAM_IN_DATA;
        if (!rst && RAM_WE && ddr_region)
            ddr_mem[ddr_idx] <= RAM_IN_DATA;
        if (rst) begin sd_done<=0; sd_cnt<=0; buf_idx<=0; end
        else begin
            if (RAM_WE && sd_region) begin
                case (RAM_ADDR[3:0])
                    4'h0: if (RAM_IN_DATA[1:0]==1 || RAM_IN_DATA[1:0]==2) begin sd_done<=0; sd_cnt<=4; end
                    4'h8: buf_idx <= RAM_IN_DATA[8:0];
                    4'hC: begin sd_buf[buf_idx] <= RAM_IN_DATA[7:0]; buf_idx <= buf_idx+1; end
                endcase
            end
            if (RAM_RE && sd_region && RAM_ADDR[3:0]==4'hC) buf_idx <= buf_idx+1;
            if (sd_cnt != 0) begin sd_cnt <= sd_cnt-1; if (sd_cnt==1) sd_done<=1; end
        end
    end

    WR_BUS wb(.mux_1(RAM_RE), .mux_2(IO_MODE), .ALU_Result(WR_BUS_ALU),
              .IO_Wr(32'b0), .RAM_out(RAM_OUT_DATA), .wr_out(WR_BUS_val));

    // HDMI char capture
    reg [7:0] screen [0:255];
    integer k;
    initial for (k=0;k<256;k=k+1) screen[k]=8'h20;
    always @(posedge clk) if (!rst && Mode==3'b000 && Opcode==4'hB) begin
        screen[A_DBUS[7:0]] <= B_DBUS[7:0];
        if (A_DBUS < 60)
            $display("[%0t] str pos=%0d ch='%c'(%02x)", $time, A_DBUS, B_DBUS[7:0], B_DBUS[7:0]);
    end

    always @(posedge clk) if (!rst && JUMP_MODE && jump)
        $display("[%0t] JUMP pc=%0d -> %0d cond=%0d a=%0d b=%0d direct=%b",
                 $time, PC_ADDR, jump_addr, Opcode, A_DBUS, B_DBUS, cond_direct);

    always @(posedge clk) if (!rst && PC_ADDR==26'd10)
        $display("[%0t] DDR write seen r8=%08x", $time, rf.registers[8]);

    // 关键区间指令级监视
    always @(posedge clk) if (!rst && PC_ADDR >= 26'd150 && PC_ADDR <= 26'd205)
        $display("[%0t] PC=%0d w=%08x r3=%08x r15=%08x jump=%b",
                 $time, PC_ADDR, instr_r, rf.registers[3], rf.registers[15], jump);

    always @(posedge clk) if (!rst && rf.Write_EN && rf.Write_Address == 4'd15)
        $display("[%0t] R15 WRITE pc=%0d data=%08x alu=%08x op=%0d",
                 $time, PC_ADDR, WR_BUS_val, WR_BUS_ALU, Opcode);

    // 最终屏显 dump
    integer p;
    initial begin
        #200000;
        $display("=== FINAL SCREEN ===");
        for (p=0; p<64; p=p+1) begin
            if (screen[p] == 8'h0A) $write("\n");
            else $write("%c", screen[p]);
        end
        $write("\n");
        $display("r5(pass)=%0d r8=%08x r9=%08x pc=%0d", rf.registers[5], rf.registers[8], rf.registers[9], PC_ADDR);
        $finish;
    end
endmodule
