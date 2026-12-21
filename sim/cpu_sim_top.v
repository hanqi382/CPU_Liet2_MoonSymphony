//======================================================================
// cpu_sim_top —— 可综合的 CPU 仿真顶层（纯 RTL，不含任何 Gowin IP）
//
// 用途：Verilog IDE / yosys 综合后看完整数据通路电路图和波形。
//
// 与 CPU_Liet2_Top.v 的替换关系：
//   Gowin_DPB（双口 RAM） → imem（指令，同步读）+ dmem（数据，组合读）
//   sd_mmio              → 去掉，load/store 只访问 dmem
//   DDR3 / HDMI / IO     → 去掉，定时器读出直接接观察点
//   其余连线（含 LSE / Timer / ISR / cpu_modereg）与 CPU_Liet2_Top 一一对应
//
// 内置演示程序（定时器每 8 个 LSE 节拍中断一次，主循环 r1 累加、ISR 里 r3 累加）：
//   w0  cpumode CFG_CPU,#0xA          直比模式 + 时间功能区使能
//   w1  cpumode CFG_TMR0_PER,#8       通道 0 周期 = 8 个 LSE 节拍
//   w2  cpumode CFG_TMR0_DUTY,#4      通道 0 占空比
//   w3  cpumode CFG_TMR0_ISR,#0x8005  通道 0 中断使能 + 上报中断号 5
//   w4  cpumode CFG_ISR,5,#0x0C       中断号 5 → 入口字地址 0x0C
//   w5  mov  r1,0
//   w6  mov  r2,1
//   w7  add  r1,r1,r2                 主循环：r1++
//   w8  jmp  w7
//   w12 add  r3,r3,r2                 ISR：r3++
//   w13 ret                           ret 弹栈返回（PUSH 的返回地址）
//
// Verilog IDE 里建议把时钟周期设为 20ns（50MHz），仿真范围设 20~50us。
// 观察点 o_isr_jump 出现单拍脉冲 = 进入中断；o_r3 递增 = ISR 在跑。
//======================================================================
module cpu_sim_top(
    input  clk,
    input  rst,               // 高有效复位（与外部 rst 输入或门）

    output [25:0] o_pc,       // 观察点：程序计数器
    output [31:0] o_instr,    // 观察点：当前指令
    output [31:0] o_r1,       // 观察点：r1（主循环计数）
    output [31:0] o_r2,       // 观察点：r2
    output [31:0] o_r3,       // 观察点：r3（中断次数）
    output [31:0] o_r4,       // 观察点：r4
    output [31:0] o_ram_addr, // 观察点：访存地址
    output        o_jump,     // 观察点：跳转有效
    output        o_irq,      // 观察点：定时器中断请求
    output        o_isr_jump, // 观察点：中断进入（单拍）
    output [15:0] o_tmr_cnt   // 观察点：定时器通道 0 计数器（TMR_RD）
);

    //==================================================================
    // 1. 指令存储 + 数据存储（替代 Gowin_DPB）
    //    指令用组合 ROM，数据用 16 深数组：Verilog IDE 的 RTL 流程会
    //    执行 memory_map 把数组展开成触发器，深度过大会生成巨型网表。
    //    要换程序，直接改下面的 case 常量即可（4 位地址，最多 16 条）。
    //==================================================================
    reg [31:0] imem_q;
    reg [31:0] dmem [0:15];
    reg [31:0] instr_r;
    integer i;

    always @(*) begin
        case (o_pc[3:0])
            4'd0:    imem_q = 32'h9000000A;  // cpumode CFG_CPU, 直比 + 时间功能区
            4'd1:    imem_q = 32'h90400008;  // cpumode CFG_TMR0_PER, 0x0008
            4'd2:    imem_q = 32'h90500004;  // cpumode CFG_TMR0_DUTY, 0x0004
            4'd3:    imem_q = 32'h90C080C8;  // cpumode CFG_TMR0_ISR, 使能 + ID 200
            4'd4:    imem_q = 32'h341000C8;  // mov  r1, 200
            4'd5:    imem_q = 32'h80110000;  // cpumode CFG_ISR_ID, r1 → 影子号 200
            4'd6:    imem_q = 32'h9030000C;  // cpumode CFG_ISR_VEC, [0x0C] → 向量 200 = 0x0C
            4'd7:    imem_q = 32'h34100000;  // mov  r1, 0
            4'd8:    imem_q = 32'h34200001;  // mov  r2, 1
            4'd9:    imem_q = 32'h24110200;  // add  r1, r1, r2
            4'd10:   imem_q = 32'h58000009;  // jmp  w9
            4'd12:   imem_q = 32'h24330200;  // add  r3, r3, r2  (ISR)
            4'd13:   imem_q = 32'h6B000000;  // ret
            default: imem_q = 32'hE0000000;  // NOP
        endcase
    end

    initial begin
        for (i = 0; i < 16; i = i + 1) dmem[i] = 32'h00000000;
    end

    // 指令同步读：对应 DPB A 口 clk -> Q 一拍延迟
    always @(posedge clk) instr_r <= imem_q;

    wire [31:0] INSTR = instr_r;

    //==================================================================
    // 2. 自动复位：前 8 拍保持复位，之后释放（避免 PC 上电为 X）
    //    与顶层约定一致：模块内部 rst 高有效，PC.rst 低有效。
    //==================================================================
    reg [3:0] boot_rst = 4'd8;
    always @(posedge clk) begin
        if (boot_rst != 4'd0) boot_rst <= boot_rst - 4'd1;
    end
    wire rst_int = rst | (boot_rst != 4'd0);

    //==================================================================
    // 3. 译码
    //==================================================================
    wire [2:0]  Mode;
    wire [3:0]  Opcode;
    wire [3:0]  Destination;
    wire [3:0]  Argument_A;
    wire [3:0]  Argument_B;
    wire        Is_Immedia;
    wire [15:0] Immediate;

    CU CU_inst(
        .Instructio(INSTR),
        .Mode(Mode),
        .Opcode(Opcode),
        .Destination(Destination),
        .Argument_A(Argument_A),
        .Argument_B(Argument_B),
        .Is_Immedia(Is_Immedia),
        .Immediate(Immediate)
    );

    //==================================================================
    // 4. 指令类别译码（与 CPU_Liet2_Top 完全一致）
    //==================================================================
    reg IO_MODE;
    reg ALU_MODE;
    reg JUMP_MODE;
    reg RAM_MODE;
    reg CPU_Mode_cfg;

    always @(*) begin
        IO_MODE      = 1'b0;
        ALU_MODE     = 1'b0;
        JUMP_MODE    = 1'b0;
        RAM_MODE     = 1'b0;
        CPU_Mode_cfg = 1'b0;
        case (Mode)
            3'b000: IO_MODE      = 1'b1;
            3'b001: ALU_MODE     = 1'b1;
            3'b010: JUMP_MODE    = 1'b1;
            3'b011: RAM_MODE     = 1'b1;
            3'b100: CPU_Mode_cfg = 1'b1;
            default: begin
                IO_MODE      = 1'b0;
                ALU_MODE     = 1'b0;
                JUMP_MODE    = 1'b0;
                RAM_MODE     = 1'b0;
                CPU_Mode_cfg = 1'b0;
            end
        endcase
    end

    //==================================================================
    // 5. 数据通路
    //==================================================================
    wire [31:0] WR_BUS_ALU;
    wire [31:0] WR_BUS;
    wire [31:0] A_DBUS;
    wire [31:0] B_DBUS;
    wire [31:0] J_wr_data;
    wire [31:0] RAM_ADDR;
    wire [31:0] RAM_OUT_DATA;
    wire [31:0] RAM_IN_DATA;
    wire [31:0] dmem_rdata;
    wire        RAM_RE;
    wire        RAM_WE;
    wire [25:0] PC_ADDR;      // 程序计数器（PC 例化前先声明，供 RAM_controller 使用）

    // ALU
    CPU_ALU ALU_inst(
        .EN(ALU_MODE),
        .imm(Is_Immedia),
        .Opcode(Opcode),
        .A(A_DBUS),
        .B(B_DBUS),
        .Immediate(Immediate),
        .Result(WR_BUS_ALU)
    );

    // 寄存器堆
    RegFiles RegFiles_inst(
        .clk(clk),
        .rst(rst_int),
        .Write_EN(1'b1 & ~JUMP_MODE & ~CPU_Mode_cfg),
        .Write_Address(Destination),
        .Write_Data(WR_BUS),
        .RDA_EN(1'b1),
        .Address_A(Argument_A),
        .RDA(A_DBUS),
        .RDB_EN(1'b1),
        .Address_B(Argument_B),
        .RDB(B_DBUS),
        .wr_data(J_wr_data)
    );

    // 配置寄存器：ADDR=0 功能位 / ADDR=2,3 ISR 向量 / ADDR=4~15 定时器
    wire        cond_direct_mode;
    wire        jump_byte_mode;
    wire        isr_wr;
    wire [7:0]  isr_cfg_id;
    wire [25:0] isr_cfg_vec;
    wire        timer_wr;
    wire [31:0] timer_cfg;
    wire [31:0] CPU_Mode_Data = Is_Immedia ? {16'b0, Immediate} : A_DBUS;

    cpu_modereg cpu_modereg_inst(
        .clk(clk),
        .rst(rst_int),
        .EN(CPU_Mode_cfg),
        .ADDR(Destination),
        .Data(CPU_Mode_Data),
        .ArgA(Argument_A),
        .cond_direct_mode(cond_direct_mode),
        .jump_byte_mode(jump_byte_mode),
        .isr_wr(isr_wr),
        .isr_cfg_id(isr_cfg_id),
        .isr_cfg_vec(isr_cfg_vec),
        .timer_wr(timer_wr),
        .timer_cfg(timer_cfg)
    );

    // LSE 时基：sys_clk 分频出 ~32.768kHz，供 Timer 使用
    wire lse_clk;

    lse lse_inst(
        .clk(clk),
        .rst(rst_int),
        .lse_clk(lse_clk)
    );

    // 定时器：32 通道，本仿真只用通道 0，读出固定选通道 0 计数器
    wire        timer_irq;
    wire [7:0]  timer_irq_id;
    wire [31:0] timer_pwm;
    wire [15:0] tmr_rd_data;

    // ISR 输出
    wire        isr_jump;
    wire [31:0] isr_pc_next;
    wire        isr_push;
    wire [31:0] isr_push_data;

    // 中断线（与顶层一致：定时器请求 → ISR，ISR 跳转即中断响应 ack）
    wire        isr_req    = timer_irq;
    wire [7:0]  isr_req_id = timer_irq_id;
    wire        timer_ack  = isr_jump;

    timer timer_inst(
        .lse_clk(lse_clk),
        .clk(clk),
        .rst(rst_int),
        .wr(timer_wr),
        .cfg(timer_cfg),
        .ack(timer_ack),
        .pwm(timer_pwm),
        .irq(timer_irq),
        .irq_id(timer_irq_id),
        .rd_ch(5'd0),
        .rd_sel(2'b00),
        .rd_data(tmr_rd_data)
    );

    // 中断控制器：进入时把返回地址压硬件 Stack，PC 跳向量入口
    isr isr_inst(
        .clk(clk),
        .rst(rst_int),
        .EN(1'b1),
        .isr_j(isr_req),
        .isr_id(isr_req_id),
        .isr_w(isr_wr),
        .cfg_id(isr_cfg_id),
        .cfg_vec(isr_cfg_vec),
        .jump_byte_mode(jump_byte_mode),
        .pc_now({6'b0, PC_ADDR}),
        .pc_next(isr_pc_next),
        .jump(isr_jump),
        .PUSH(isr_push),
        .push_data(isr_push_data)
    );

    // 条件判断（纯组合）
    wire        jump;
    wire [31:0] jump_addr;

    cond cond_inst(
        .clk(clk),
        .Mode(Mode),
        .jump_en(JUMP_MODE),
        .cond_direct_cmp(cond_direct_mode),
        .Flags(A_DBUS),
        .DATA_B(B_DBUS),
        .Condition(Opcode),
        .jump(jump),
        .wr_data(J_wr_data),
        .jump_addr(jump_addr),
        .imm(Is_Immedia),
        .Immediate(Immediate)
    );

    // 访存控制器（内含 32 位硬件栈，PUSH/POP 与 ISR 压栈共用）
    wire [31:0] stack_data;

    RAM_controller RAM_inst(
        .clk(clk),
        .rst(rst_int),
        .RAM_en(RAM_MODE),
        .Opcode(Opcode),
        .addr(RAM_ADDR),
        .addr_in(B_DBUS),
        .imm(Is_Immedia),
        .Immediate(Immediate),
        .data_in(A_DBUS),
        .data_out(RAM_OUT_DATA),
        .RAM_out(dmem_rdata),
        .RAM_in(RAM_IN_DATA),
        .RAM_RE(RAM_RE),
        .RAM_WE(RAM_WE),
        .pc_addr(PC_ADDR),
        .jump_byte_mode(jump_byte_mode),
        .isr_push(isr_push),
        .isr_push_data(isr_push_data),
        .stack_data(stack_data)
    );

    // 写回选择：RAM_load / IO / ALU
    WR_BUS WR_BUS_inst(
        .mux_1(RAM_RE),
        .mux_2(IO_MODE),
        .ALU_Result(WR_BUS_ALU),
        .IO_Wr(32'b0),
        .RAM_out(RAM_OUT_DATA),
        .wr_out(WR_BUS)
    );

    //==================================================================
    // 6. 数据存储器（替代 DPB B 口）
    //    组合读 + 同步写，与 sim/tb_cpu.v 的行为模型一致
    //==================================================================
    assign dmem_rdata = dmem[RAM_ADDR[3:0]];

    always @(posedge clk) begin
        if (!rst_int && RAM_WE) dmem[RAM_ADDR[3:0]] <= RAM_IN_DATA;
    end

    //==================================================================
    // 7. 程序计数器（中断进入与 CALL/RET/跳转统一在 negedge 装载，中断优先）
    //==================================================================
    wire call_mode = RAM_MODE && (Opcode == 4'b1010);
    wire ret_mode  = RAM_MODE && (Opcode == 4'b1011);
    wire [31:0] call_target = {16'b0, Immediate};

    PC PC_inst(
        .clk(clk),
        .rst(~rst_int),
        .hold(1'b0),
        .pc_out(PC_ADDR),
        .pc_jump_en(jump | call_mode | ret_mode | isr_jump),
        .jump_byte_mode(jump_byte_mode),
        .pc_in(isr_jump ? isr_pc_next :
               (ret_mode ? stack_data : (call_mode ? call_target : jump_addr)))
    );

    //==================================================================
    // 8. 观察点输出
    //==================================================================
    assign o_pc       = PC_ADDR;
    assign o_instr    = INSTR;
    assign o_r1       = RegFiles_inst.registers[1];
    assign o_r2       = RegFiles_inst.registers[2];
    assign o_r3       = RegFiles_inst.registers[3];
    assign o_r4       = RegFiles_inst.registers[4];
    assign o_ram_addr = RAM_ADDR;
    assign o_jump     = jump;
    assign o_irq      = timer_irq;
    assign o_isr_jump = isr_jump;
    assign o_tmr_cnt  = tmr_rd_data;

endmodule
