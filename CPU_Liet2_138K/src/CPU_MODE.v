module cpu_modereg(
    input clk,
    input rst,
    input EN,
    input [3:0] ADDR,
    input [31:0] Data,
    input [3:0] ArgA,            // 指令 [19:16]：ISR 中断号 / 定时器通道号
    output reg cond_direct_mode,
    output reg jump_byte_mode,
    output reg isr_wr,           // ISR 配置写使能（ADDR=2/3）
    output reg [7:0] isr_cfg_id, // 配置的中断号（0~255，由向量表深度决定）
    output reg [25:0] isr_cfg_vec,   // 配置的入口字地址
    output reg timer_wr,         // 定时器配置写使能（ADDR=4~11）
    output reg [31:0] timer_cfg  // 定时器配置字
);

    // 中断向量区：号与入口地址分两条指令传，避免挤同一个 32 位值
    //   ADDR=1（CFG_ISR_ID）：Data 整块存入影子寄存器（32 位），索引取低 8 位
    //   ADDR=3（CFG_ISR_VEC）：用影子号提交，Data[25:0]=入口字地址
    //   ADDR=2（CFG_ISR）  ：一条指令形式，ArgA=中断号 0~15、Data[15:0]=入口
    // 定时器配置区：ADDR=4~11 数值区，ADDR=12~15 中断区，每区 8 个通道，
    // ArgA[2:0] = 区内通道号。
    //   4 / 5   ：通道  0~7   周期 / 占空比
    //   6 / 7   ：通道  8~15  周期 / 占空比
    //   8 / 9   ：通道 16~23  周期 / 占空比
    //   10 / 11 ：通道 24~31  周期 / 占空比
    //   12      ：通道  0~7   中断设置
    //   13      ：通道  8~15  中断设置
    //   14      ：通道 16~23  中断设置
    //   15      ：通道 24~31  中断设置
    // 配置字送 Timer：{通道[31:27], 寄存器[26:25], 9'b0, 值[15:0]}
    //   寄存器 00=周期，01=占空比，10=中断设置（值[15]=使能，值[7:0]=ISR_ID）
    wire       tim_isr = (ADDR >= 4'd12);
    wire [1:0] tim_grp = tim_isr ? ADDR[1:0] : (ADDR[3:1] - 3'd2);
    wire [4:0] tim_ch  = {tim_grp, ArgA[2:0]};
    wire [1:0] tim_reg = tim_isr ? 2'b10 : {1'b0, ADDR[0]};

    // 时间功能区使能：CFG_CPU 的 Data[3]。置 1 后 4~15 号区才是定时器
    // （时间功能区）配置，为 0 时这些区全部忽略，避免误写。
    reg time_en;

    // 影子中断号：ADDR=1 整块存入，ADDR=3 提交时取低 8 位做向量表索引。
    // 中断号因此不再与入口地址共享同一个 32 位配置值。
    reg [31:0] isr_id_shadow;

    // ADDR=0：CPU 内部功能；ADDR=2/3：ISR 配置；ADDR=4~15：时间功能区。
    always @(posedge clk) begin
        if (rst) begin
            cond_direct_mode <= 1'b0;
            jump_byte_mode   <= 1'b0;
            time_en          <= 1'b0;
            isr_id_shadow    <= 32'd0;
        end else if (EN) begin
            case (ADDR)
                4'd0: begin
                    cond_direct_mode <= Data[1];
                    jump_byte_mode   <= Data[2];
                    time_en          <= Data[3];
                end
                4'd1: isr_id_shadow <= Data;   // 影子中断号：完整 32 位
                default: ;
            endcase
        end
    end

    // ADDR=2：立即数形式，ArgA=中断号(0~15)、Data[15:0]=入口地址。
    // ADDR=3：号址分离形式，号取影子寄存器低 8 位、Data[25:0]=入口字地址。
    // ADDR=4~11：定时器周期/占空比；ADDR=12~15：定时器中断使能与 ISR_ID。
    always @(*) begin
        isr_wr      = 1'b0;
        isr_cfg_id  = 8'd0;
        isr_cfg_vec = 26'd0;
        timer_wr    = 1'b0;
        timer_cfg   = 32'd0;
        case (ADDR)
            4'd2: begin
                isr_wr      = EN;
                isr_cfg_id  = {4'b0, ArgA};      // 立即数形式只能写 0~15
                isr_cfg_vec = {10'b0, Data[15:0]};
            end
            4'd3: begin
                isr_wr      = EN;
                isr_cfg_id  = isr_id_shadow[7:0];  // 号来自 CFG_ISR_ID
                isr_cfg_vec = Data[25:0];
            end
            4'd1: ;                      // 影子中断号由时序块写入
            // 定时器周期/占空比（4~11）与中断设置（12~15），共 12 个配置区；
            // 全部要求时间功能区使能（time_en=1），否则忽略。
            4'd4,  4'd5,  4'd6,  4'd7,
            4'd8,  4'd9,  4'd10, 4'd11,
            4'd12, 4'd13, 4'd14, 4'd15: begin
                if (time_en) begin
                    timer_wr  = EN;
                    timer_cfg = {tim_ch, tim_reg, 9'b0, Data[15:0]};
                end
            end
            default: ;   // ADDR=0 由时序块处理，其余未定义配置区忽略
        endcase
    end

endmodule
