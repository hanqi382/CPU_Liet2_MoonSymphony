`timescale 1ns/1ps
// CPU 核心仿真：从 main.hex 载入指令到 DPB 行为模型，
// 逐拍打印 PC/INSTR/写回，捕获 hdmi_str 输出。
module tb_cpu;

    reg clk = 1'b0;
    reg rsti = 1'b0;

    // ---- 先声明所有 inter-module 线，避免 Verilog 隐式 1 位 net ----
    wire [31:0] INSTR;
    wire [25:0] PC_ADDR;
    wire [31:0] RAM_ADDR, RAM_OUT_DATA, RAM_IN_DATA;
    wire        RAM_RE, RAM_WE;
    wire [31:0] A_DBUS, B_DBUS, J_wr_data_inst;
    wire [31:0] WR_BUS, WR_BUS_ALU, IO_WR_BUS;
    wire [31:0] stack_data;

    // ---------------- DPB 行为模型（双口，对应 Gowin_DPB）----------------
    // A 口: clka = clk,     同步读（posedge 锁存地址）
    // B 口: clkb = ~clk,    load/store 读写
    reg [31:0] dpb [0:1023];
    reg [31:0] douta_r = 32'b0;
    reg [31:0] doutb_r = 32'b0;
    wire [9:0]  ada = PC_ADDR[9:0];
    wire [9:0]  adb = RAM_ADDR[9:0];
    always @(posedge clk) begin
        douta_r <= dpb[ada];
    end
    always @(negedge clk) begin
        if (RAM_WE) dpb[adb] <= RAM_IN_DATA;
        doutb_r <= dpb[adb];
    end
    assign INSTR        = douta_r;
    assign WR_BUS_RAM_w = doutb_r;
    wire [31:0] WR_BUS_RAM_w;

    // ---------------- 复位 / 启动释放 ----------------
    // 模拟 sd_boot: 上电后压 ~20 拍再放 CPU（对应 boot_hold_cnt）
    reg [7:0] hold_cnt = 8'd0;
    always @(posedge clk) begin
        if (!rsti) hold_cnt <= 8'd0;
        else if (hold_cnt != 8'd255) hold_cnt <= hold_cnt + 8'd1;
    end
    wire boot_hold = (hold_cnt != 8'd255);
    // rst 高有效：RegFiles/Stack/cpu_modereg 用 rst，PC 用 ~rst
    wire rst = ~rsti | boot_hold;

    always #5 clk = ~clk;   // 100MHz

    // ---------------- 译码信号 ----------------
    wire [2:0] Mode;
    wire [3:0] Opcode, Destination, Argument_A, Argument_B;
    wire       Is_Immedia;
    wire [15:0] Immediate;
    wire        jump, jump_byte_mode;
    wire [31:0] jump_addr;
    wire        cond_direct_mode;
    wire        isr_wr, timer_wr;
    wire [7:0]  isr_cfg_id;
    wire [25:0] isr_cfg_vec;
    wire [31:0] timer_cfg;

    // ---------------- 模式译码（复刻 Top 的组合逻辑）----------------
    reg IO_MODE, ALU_MODE, JUMP_MODE, RAM_MODE, CPU_Mode_cfg;
    always @(*) begin
        IO_MODE = 1'b0; ALU_MODE = 1'b0; JUMP_MODE = 1'b0;
        RAM_MODE = 1'b0; CPU_Mode_cfg = 1'b0;
        case (Mode)
            3'b000: IO_MODE = 1'b1;
            3'b001: ALU_MODE = 1'b1;
            3'b010: JUMP_MODE = 1'b1;
            3'b011: RAM_MODE = 1'b1;
            3'b100: CPU_Mode_cfg = 1'b1;
            default: ;
        endcase
    end

    // ---------------- 例化 ----------------
    CU CU_inst(
        .Instructio(INSTR),
        .Mode(Mode), .Opcode(Opcode), .Destination(Destination),
        .Argument_A(Argument_A), .Argument_B(Argument_B),
        .Is_Immedia(Is_Immedia), .Immediate(Immediate)
    );

    wire [31:0] CPU_Mode_Data = Is_Immedia ? {16'b0, Immediate} : A_DBUS;

    cpu_modereg cpu_modereg_inst(
        .clk(clk), .rst(rst), .EN(CPU_Mode_cfg), .ADDR(Destination),
        .Data(CPU_Mode_Data), .ArgA(Argument_A),
        .cond_direct_mode(cond_direct_mode),
        .jump_byte_mode(jump_byte_mode),
        .isr_wr(isr_wr), .isr_cfg_id(isr_cfg_id), .isr_cfg_vec(isr_cfg_vec),
        .timer_wr(timer_wr), .timer_cfg(timer_cfg)
    );

    RegFiles RegFiles_inst(
        .clk(clk), .rst(rst),
        .Write_EN(1'b1 & ~JUMP_MODE),   // 仿真里 reg_wr_en 恒 1
        .Write_Address(Destination), .Write_Data(WR_BUS),
        .RDA_EN(1'b1), .Address_A(Argument_A), .RDA(A_DBUS),
        .RDB_EN(1'b1), .Address_B(Argument_B), .RDB(B_DBUS),
        .wr_data(J_wr_data_inst)
    );

    CPU_ALU ALU_inst(
        .EN(ALU_MODE), .imm(Is_Immedia), .Opcode(Opcode),
        .A(A_DBUS), .B(B_DBUS), .Immediate(Immediate),
        .Result(WR_BUS_ALU)
    );

    wire call_mode = RAM_MODE && (Opcode == 4'b1010);
    wire ret_mode  = RAM_MODE && (Opcode == 4'b1011);
    wire [31:0] call_target = {16'b0, Immediate};

    PC PC_Liet2_0(
        .clk(clk), .rst(~rst), .hold(1'b0),
        .pc_out(PC_ADDR),
        .pc_jump_en(jump | call_mode | ret_mode),
        .jump_byte_mode(jump_byte_mode),
        .pc_in(ret_mode ? stack_data : (call_mode ? call_target : jump_addr))
    );

    cond cond_inst(
        .clk(clk), .Mode(Mode), .jump_en(JUMP_MODE),
        .cond_direct_cmp(cond_direct_mode),
        .Flags(A_DBUS), .DATA_B(B_DBUS), .Condition(Opcode),
        .jump(jump), .wr_data(J_wr_data_inst), .jump_addr(jump_addr),
        .imm(Is_Immedia), .Immediate(Immediate)
    );

    RAM_controller RAM_inst(
        .clk(clk), .rst(rst), .RAM_en(RAM_MODE), .Opcode(Opcode),
        .addr(RAM_ADDR), .addr_in(B_DBUS), .imm(Is_Immedia), .Immediate(Immediate),
        .data_in(A_DBUS), .data_out(RAM_OUT_DATA), .RAM_out(WR_BUS_RAM_w),
        .RAM_in(RAM_IN_DATA), .RAM_RE(RAM_RE), .RAM_WE(RAM_WE),
        .pc_addr(PC_ADDR), .jump_byte_mode(jump_byte_mode),
        .isr_push(1'b0), .isr_push_data(32'b0), .stack_data(stack_data)
    );

    WR_BUS WR_BUS_inst(
        .mux_1(RAM_RE), .mux_2(IO_MODE),
        .ALU_Result(WR_BUS_ALU), .IO_Wr(IO_WR_BUS), .RAM_out(RAM_OUT_DATA),
        .wr_out(WR_BUS)
    );

    // ---------------- 简化 IO：只捕获 hdmi_str（negedge 采样，复刻 IO.v）----------------
    reg [7:0] hdmi_addr, hdmi_data;
    reg       hdmi_ce;
    always @(negedge clk) begin
        hdmi_ce <= 1'b0;
        if (rst) begin
            hdmi_ce <= 1'b0;
        end else if (IO_MODE) begin
            case (Opcode)
                4'b1011: begin  // hdmi_str
                    hdmi_addr <= A_DBUS[7:0];
                    hdmi_data <= B_DBUS[7:0];
                    hdmi_ce   <= 1'b1;
                end
                default: ;
            endcase
        end
    end

    // ---------------- 载入程序 ----------------
    integer i;
    initial begin
        for (i = 0; i < 1024; i = i + 1) dpb[i] = 32'b0;
        $readmemh("F:/project/FPGA/CPU_Liet2_138K/sim/main.hex", dpb);
        $display("dpb[0]=%h dpb[1]=%h dpb[2]=%h dpb[3]=%h dpb[4]=%h dpb[5]=%h",
                 dpb[0], dpb[1], dpb[2], dpb[3], dpb[4], dpb[5]);
    end

    // ---------------- 波形 / 打印 ----------------
    initial begin
        $dumpfile("tb_cpu.vcd");
        $dumpvars(0, tb_cpu);
    end

    integer cyc = 0;
    always @(posedge clk) begin
        if (rst) begin
            cyc <= 0;
        end else begin
            cyc <= cyc + 1;
            if (cyc < 400) begin
                $display("cyc=%0d PC=%0d INSTR=%h Mode=%b Op=%b D=%0d A=%0d B=%0d imm=%b I=%h jb=%b jump=%b call=%b ret=%b ramre=%b ramwe=%b rdB=%h",
                    cyc, PC_ADDR, INSTR, Mode, Opcode, Destination, Argument_A, Argument_B,
                    Is_Immedia, Immediate, jump_byte_mode, jump, call_mode, ret_mode,
                    RAM_RE, RAM_WE, B_DBUS);
            end
        end
    end

    always @(posedge clk) begin
        if (hdmi_ce) begin
            $display("  >>> hdmi_str pos=%0d (%h) ch=%h '%s'",
                hdmi_addr, hdmi_addr, hdmi_data, hdmi_data);
        end
    end

    // 打印关键寄存器
    always @(posedge clk) begin
        if (cyc < 400 && !rst)
            $display("      regs: r1=%h r2=%h r3=%h r4=%h r13=%h sp=%h",
                RegFiles_inst.registers[1], RegFiles_inst.registers[2],
                RegFiles_inst.registers[3], RegFiles_inst.registers[4],
                RegFiles_inst.registers[13], RegFiles_inst.registers[14]);
    end

    initial begin
        rsti = 1'b0;
        #50 rsti = 1'b1;
        #9000 $finish;
    end

endmodule
