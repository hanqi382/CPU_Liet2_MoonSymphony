`timescale 1ns/1ps
// CPU control-flow testbench: PC + CU + ALU + COND + RegFiles + RAM_ctrl
// + behavioural DPB + minimal sd_mmio model + HDMI char capture.
module tb;
    reg clk = 0;
    always #10 clk = ~clk;
    reg rst = 1;

    reg  [31:0] pmem [0:1023];
    reg  [31:0] instr_r;
    wire [25:0] PC_ADDR;
    wire        jump;
    wire [31:0] jump_addr;

    integer i, cyc;
    initial begin
        for (i=0;i<1024;i=i+1) pmem[i]=32'hE0000000;
        $readmemh("sim/program.hex", pmem);
        #100 rst = 0;
        for (cyc=0; cyc<5000000; cyc=cyc+1) begin
            @(posedge clk);
            if (cyc % 500000 == 0) $display("[dbg] cyc=%0d pc=%0d instr=%08x", cyc, PC_ADDR, INSTR);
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

    reg cond_direct, jump_byte;
    always @(posedge clk) begin
        if (rst) begin cond_direct <= 0; jump_byte <= 0; end
        else if (CPU_Mode_cfg && Opcode == 4'd0 && Is_Immedia) begin
            cond_direct <= Immediate[1];
            jump_byte   <= Immediate[2];
        end
    end

    cond c0(.clk(clk), .Mode(Mode[0]), .jump_en(JUMP_MODE),
            .cond_direct_cmp(cond_direct), .Flags(A_DBUS), .DATA_B(B_DBUS),
            .Condition(Opcode), .jump(jump), .wr_data(J_wr_data),
            .jump_addr(jump_addr), .imm(Is_Immedia), .Immediate(Immediate));

    // PC 和 RAM controller 都需要知道 jump_byte_mode
    PC pc(.clk(clk), .rst(~rst), .hold(1'b0), .pc_out(PC_ADDR),
          .pc_jump_en(jump), .jump_byte_mode(jump_byte), .pc_in(jump_addr));

    wire [31:0] RAM_ADDR, RAM_OUT_DATA, RAM_IN_DATA;
    wire RAM_RE, RAM_WE;
    wire sd_region  = (RAM_ADDR[15:12] == 4'hF);
    wire ddr_region = (RAM_ADDR[31:10] != 0) && !sd_region;

    reg  [7:0] sd_buf [0:2];
    reg  [7:0] buf_idx;
    reg        sd_done;
    reg  [3:0] sd_cnt;
    wire [31:0] sd_rdata = (RAM_ADDR[3:0]==4'h0) ? {30'b0, sd_done, 1'b0} :
                           (RAM_ADDR[3:0]==4'hC) ? {24'b0, sd_buf[buf_idx]} : 32'b0;
    wire [31:0] mem_rdata = sd_region ? sd_rdata : (ddr_region ? 32'h0 : pmem[RAM_ADDR[9:0]]);

    RAM_controller rc(.clk(clk), .rst(rst), .RAM_en(RAM_MODE), .Opcode(Opcode),
                      .addr(RAM_ADDR), .addr_in(B_DBUS), .imm(Is_Immedia),
                      .Immediate(Immediate), .data_in(A_DBUS), .data_out(RAM_OUT_DATA),
                      .RAM_out(mem_rdata), .RAM_in(RAM_IN_DATA),
                      .RAM_RE(RAM_RE), .RAM_WE(RAM_WE),
                      .pc_addr(PC_ADDR), .jump_byte_mode(jump_byte));

    always @(posedge clk) begin
        if (!rst && RAM_WE && !sd_region && !ddr_region)
            pmem[RAM_ADDR[9:0]] <= RAM_IN_DATA;
        if (rst) begin sd_done<=0; sd_cnt<=0; buf_idx<=0; sd_buf[0]<=0; sd_buf[1]<=0; sd_buf[2]<=0; end
        else begin
            if (RAM_WE && sd_region) begin
                case (RAM_ADDR[3:0])
                    4'h0: if (RAM_IN_DATA[1:0]==1 || RAM_IN_DATA[1:0]==2) begin sd_done<=0; sd_cnt<=4; end
                    4'h8: buf_idx <= RAM_IN_DATA[7:0];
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

    always @(posedge clk) if (!rst && PC_ADDR==26'd139 && !JUMP_MODE)
        $display("[%0t] --- loop top r1=%0d r7=%0d direct=%b", $time, rf.registers[1], rf.registers[7], cond_direct);
endmodule
