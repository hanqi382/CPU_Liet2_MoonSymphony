`timescale 1ns / 1ps

// 字符显示控制器
// 屏幕顶部一行显示 DPB 中的 240 个 ASCII 字符
module char_display #(
    parameter video_hlength  = 1344,
    parameter video_vlength  = 635,
    parameter video_hsync_pol= 1,
    parameter video_hsync_len= 136,
    parameter video_hbp_len  = 160,
    parameter video_h_visible= 1024,
    parameter video_vsync_pol= 1,
    parameter video_vsync_len= 6,
    parameter video_vbp_len  = 26,
    parameter video_v_visible= 600
)(
    input                pixel_clock,
    input                reset,

    output               video_vsync,
    output               video_hsync,
    output               video_den,
    output               video_line_start,
    output  [23:0]       video_pixel_even,
    output  [23:0]       video_pixel_odd,

    // === msg_rom 读接口 (固定消息, 行0~3) ===
    output  [9:0]        dpb_char_addr,
    input   [7:0]        dpb_char_data,

    // === Gowin_DPB 读接口 (RAM内容, 行4~5, 自动换行) ===
    output  [7:0]        dpb2_char_addr,
    input   [7:0]        dpb2_char_data,

    // === 调试状态 [527:272]=DPB回读, [79:16]=CPU现场, [15:0]=SD/DDR状态 ===
    input   [527:0]      debug_state
);

    wire               den_int;
    wire    [13:0]     pixel_x;
    wire    [13:0]     pixel_y;

    // === 字符坐标 ===
    wire    [7:0]      char_col  = {1'b0, pixel_x[9:3]};  // 列号 (0~127)
    wire    [6:0]      char_row  = pixel_y[9:4];   // 行号 (0~37)
    wire    [2:0]      bit_idx   = pixel_x[2:0];   // 字符内列偏移
    wire    [3:0]      line_idx  = pixel_y[3:0];   // 字符内行偏移

    // === 从 RAM 读 ASCII (多行显示) ===
    // addr[9:8]=行低2位(disp_row[1:0]), addr[7:0]=列号
    wire [2:0] disp_row = char_row[2:0];  // 显示行号 0~7
    assign dpb_char_addr = {disp_row, char_col[7:0]};

    // ============================================================
    // === DPB 换行符(0x0A)扫描 + 显示地址查表 ===
    // === 上电扫描 DPB[0..255], 遇 0x0A 跳到下一行开头   ===
    // ============================================================
    localparam S_IDLE = 2'd0, S_ADDR = 2'd1, S_DATA = 2'd2, S_DONE = 2'd3;

    reg [1:0] st;
    reg [7:0] s_ptr;
    reg [6:0] s_col;
    reg [2:0] s_row;
    reg [7:0] row_st [0:7];
    reg [7:0] row_ln [0:7];
    reg [2:0] rows_n;
    reg       s_done;

    // === 每帧(vsync 上升沿)重扫一次 assicram: 让 CPU 运行时新写入的内容实时显示 ===
    reg vsync_d;
    always @(posedge pixel_clock or posedge reset) begin
        if (reset) vsync_d <= 1'b0;
        else       vsync_d <= video_vsync;
    end
    wire vsync_re = video_vsync & ~vsync_d;

    always @(posedge pixel_clock or posedge reset) begin
        if (reset) begin
            st     <= S_IDLE;
            s_ptr  <= 8'd0;
            s_col  <= 7'd0;
            s_row  <= 3'd0;
            rows_n <= 3'd0;
            s_done <= 1'b0;
        end else case (st)
            S_IDLE: begin
                s_ptr  <= 8'd0; s_col <= 7'd0; s_row <= 3'd0;
                rows_n <= 3'd0; row_st[0] <= 8'd0; st <= S_ADDR;
            end
            S_ADDR: st <= S_DATA;
            S_DATA: begin
                if (dpb2_char_data == 8'h0A) begin
                    row_ln[s_row] <= {1'b0, s_col};
                    s_col <= 7'd0;
                    if (s_ptr < 8'd255 && s_row < 3'd7) begin
                        s_row <= s_row + 3'd1;
                        row_st[s_row + 3'd1] <= s_ptr + 8'd1;
                        s_ptr <= s_ptr + 8'd1;
                        st <= S_ADDR;
                    end else begin
                        rows_n <= s_row + 3'd1; st <= S_DONE;
                    end
                end else if (s_col == 7'd127) begin
                    row_ln[s_row] <= 8'd128;
                    s_col <= 7'd0;
                    if (s_ptr < 8'd255 && s_row < 3'd7) begin
                        s_row <= s_row + 3'd1;
                        row_st[s_row + 3'd1] <= s_ptr + 8'd1;
                        s_ptr <= s_ptr + 8'd1;
                        st <= S_ADDR;
                    end else begin
                        rows_n <= s_row + 3'd1; st <= S_DONE;
                    end
                end else if (s_ptr == 8'd255) begin
                    row_ln[s_row] <= {1'b0, s_col} + 7'd1;
                    rows_n <= s_row + 3'd1; st <= S_DONE;
                end else begin
                    s_col <= s_col + 7'd1;
                    s_ptr <= s_ptr + 8'd1;
                    st <= S_ADDR;
                end
            end
            S_DONE: begin
                s_done <= 1'b1;
                if (vsync_re) st <= S_IDLE;   // 每帧重扫一次, 实时反映 CPU 新写入; 其余时间保持显示
            end
        endcase
    end

    // === 显示时查表计算 DPB 地址 (assicram 内容从 char_row 3 开始显示) ===
    wire [2:0] dpb_r    = char_row[2:0] - 3'd3;
    wire [6:0] dpb_end  = 7'd3 + {4'd0, rows_n};
    wire [7:0] dpb_off  = {1'b0, char_col[6:0]};
    wire       dpb_v    = s_done && (st == S_DONE) && (char_row >= 3'd3) && (char_row < dpb_end)
                          && (dpb_off < row_ln[dpb_r]);
    // 扫描期间(st != S_DONE)读扫描指针 s_ptr; 显示期间(st == S_DONE)读行表地址
    assign dpb2_char_addr = (st == S_DONE) ? (row_st[dpb_r] + dpb_off) : s_ptr;

    // === SD 调试: 第3行 (char_row==2) 前16列显示调试状态 ===
    // 格式: SD:X BDON:Y T:Z W
    function [6:0] dbg_hex;
        input [3:0] n;
        begin
            if (n < 4'd10) dbg_hex = 7'h30 + n;
            else           dbg_hex = 7'h37 + n;
        end
    endfunction
    wire dbg_row = (char_row == 3'd2);
    reg [6:0] dbg_ascii;
    always @(*) begin
        case (char_col[5:0])
            6'd0:  dbg_ascii = 7'h53;   // 'S'
            6'd1:  dbg_ascii = 7'h44;   // 'D'
            6'd2:  dbg_ascii = 7'h3a;   // ':'
            6'd3:  dbg_ascii = dbg_hex(debug_state[15:12]); // card_stat (0~10)
            6'd4:  dbg_ascii = 7'h20;   // ' '
            6'd5:  dbg_ascii = 7'h42;   // 'B'
            6'd6:  dbg_ascii = 7'h44;   // 'D'
            6'd7:  dbg_ascii = 7'h4f;   // 'O'
            6'd8:  dbg_ascii = 7'h4e;   // 'N'
            6'd9:  dbg_ascii = 7'h3a;   // ':'
            6'd10: dbg_ascii = debug_state[8] ? 7'h31 : 7'h30; // boot_done
            6'd11: dbg_ascii = 7'h20;   // ' '
            6'd12: dbg_ascii = 7'h54;   // 'T'
            6'd13: dbg_ascii = 7'h3a;   // ':'
            6'd14: dbg_ascii = dbg_hex({2'b00, debug_state[5:4]}); // card_type (0~3)
            6'd15: dbg_ascii = dbg_hex({1'b0, debug_state[2:0]});  // boot_dbg (0~7)
            6'd16: dbg_ascii = 7'h20;   // ' '
            6'd17: dbg_ascii = 7'h43;   // 'C'
            6'd18: dbg_ascii = 7'h3a;   // ':'
            6'd19: dbg_ascii = debug_state[9] ? 7'h31 : 7'h30; // ddr_calib_done
            6'd20: dbg_ascii = 7'h20;   // ' '
            6'd21: dbg_ascii = 7'h50;   // 'P'  pll_lock
            6'd22: dbg_ascii = debug_state[3] ? 7'h31 : 7'h30;
            6'd23: dbg_ascii = 7'h20;   // ' '
            6'd24: dbg_ascii = 7'h52;   // 'R'  ddr_rst_n
            6'd25: dbg_ascii = debug_state[10] ? 7'h31 : 7'h30;
            6'd26: dbg_ascii = 7'h20;   // ' '
            6'd27: dbg_ascii = 7'h58;   // 'X'  clk_x1 alive
            6'd28: dbg_ascii = debug_state[11] ? 7'h31 : 7'h30;
            6'd29: dbg_ascii = 7'h20;   // ' '
            6'd30: dbg_ascii = 7'h4D;   // 'M' CPU clk_mode (0=27M, 1=5Hz)
            6'd31: dbg_ascii = 7'h3a;   // ':'
            6'd32: dbg_ascii = dbg_hex({2'b00, debug_state[7:6]});
            default: dbg_ascii = 7'h20;
        endcase
    end

    // === CPU 现场: 底部 char_row==30, 仅用于定位卡死位置 ===
    wire         cap_row = (char_row == 7'd30);
    wire [63:0]  cpu_dbg = debug_state[79:16];
    reg [6:0] cap_ascii;
    always @(*) begin
        cap_ascii = 7'h20;
        case (char_col[5:0])
            6'd0:  cap_ascii = 7'h50; // P
            6'd1:  cap_ascii = 7'h43; // C
            6'd2:  cap_ascii = 7'h3a; // :
            6'd3:  cap_ascii = dbg_hex(cpu_dbg[63:60]);
            6'd4:  cap_ascii = dbg_hex(cpu_dbg[59:56]);
            6'd5:  cap_ascii = dbg_hex(cpu_dbg[55:52]);
            6'd6:  cap_ascii = dbg_hex(cpu_dbg[51:48]);
            6'd8:  cap_ascii = 7'h44; // D: DDR ctrl state
            6'd9:  cap_ascii = 7'h3a;
            6'd10: cap_ascii = dbg_hex({1'b0, cpu_dbg[47:45]});
            6'd12: cap_ascii = 7'h48; // H: pc_hold
            6'd13: cap_ascii = 7'h3d;
            6'd14: cap_ascii = cpu_dbg[44] ? 7'h31 : 7'h30;
            6'd16: cap_ascii = 7'h4a; // J: jump
            6'd17: cap_ascii = 7'h3d;
            6'd18: cap_ascii = cpu_dbg[43] ? 7'h31 : 7'h30;
            6'd20: cap_ascii = 7'h51; // Q: ddr_req
            6'd21: cap_ascii = 7'h3d;
            6'd22: cap_ascii = cpu_dbg[42] ? 7'h31 : 7'h30;
            6'd24: cap_ascii = 7'h41; // A: ddr_ack
            6'd25: cap_ascii = 7'h3d;
            6'd26: cap_ascii = cpu_dbg[41] ? 7'h31 : 7'h30;
            6'd28: cap_ascii = 7'h4d; // M: sd_mmio state
            6'd29: cap_ascii = 7'h3d;
            6'd30: cap_ascii = dbg_hex({2'b00, cpu_dbg[40:39]});
            6'd32: cap_ascii = 7'h43; // C: SD command state
            6'd33: cap_ascii = 7'h3d;
            6'd34: cap_ascii = dbg_hex(cpu_dbg[38:35]);
            6'd36: cap_ascii = 7'h57; // W: SD write-data state
            6'd37: cap_ascii = 7'h3d;
            6'd38: cap_ascii = dbg_hex({1'b0, cpu_dbg[34:32]});
            default: cap_ascii = 7'h20;
        endcase
    end

    // === DPB 回读: 移到底部 char_row==31, 避免遮挡程序输出 ===
    wire         db_row = (char_row == 7'd31);
    wire [255:0] db256  = debug_state[527:272];
    wire [6:0]   db_nib = char_col[6:0] - 7'd3;                   // col 3..66 -> 0..63
    wire [3:0]   db_nibble = db256[{(6'd63 - db_nib[5:0]), 2'b00} +: 4];
    reg [6:0] db_ascii;
    always @(*) begin
        if (char_col < 8'd3) begin
            case (char_col[1:0])
                2'd0: db_ascii = 7'h44;   // 'D'
                2'd1: db_ascii = 7'h42;   // 'B'
                2'd2: db_ascii = 7'h3a;   // ':'
                default: db_ascii = 7'h20;
            endcase
        end else if (char_col < 8'd67) begin
            db_ascii = dbg_hex(db_nibble);
        end else begin
            db_ascii = 7'h20;
        end
    end

    // === ASCII 字符选择 (msg_rom 占 row 0~2, row 3 起为 assicram 程序输出) ===
    // 调试行固定占用 col0~32, 不能按 16/32 列边界截断, 否则最后的 M 值会被 ROM 字符替换。
    wire [6:0] ascii_char = (dbg_row && char_col < 8'd33) ? dbg_ascii :
                            (cap_row && char_col < 8'd40)  ? cap_ascii :
                            (db_row  && char_col < 8'd67)  ? db_ascii :
                            (char_row < 3'd3) ? dpb_char_data[6:0] :
                            dpb_v           ? dpb2_char_data[6:0] :
                            7'h20;

    // === 读字模 ROM ===
    wire    [10:0]     font_addr = {(ascii_char - 7'h20), line_idx};
    wire    [7:0]      font_data;

    font_rom u_font_rom (
        .addr(font_addr),
        .clk (pixel_clock),
        .dout(font_data)
    );

    // === 延迟 bit_idx 对齐 font_data 2周期流水线 (修复字符不完整) ===
    reg [2:0] bit_idx_d1, bit_idx_d2;
    always @(posedge pixel_clock or posedge reset) begin
        if (reset) begin
            bit_idx_d1 <= 3'd0;
            bit_idx_d2 <= 3'd0;
        end else begin
            bit_idx_d1 <= pixel_x[2:0];
            bit_idx_d2 <= bit_idx_d1;
        end
    end

    // === 当前像素亮灭 ===
    wire                pixel_on = font_data[3'd7 - bit_idx_d2];

    // === 前景/背景色 ===
    wire [23:0] fg_color = 24'hFFFFFF;  // 白
    wire [23:0] bg_color = 24'h000033;  // 深蓝

    // === 延迟 den_int 对齐 font_data 流水线 (修复左侧粗线) ===
    reg den_int_d1, den_int_d2;
    always @(posedge pixel_clock or posedge reset) begin
        if (reset) begin
            den_int_d1 <= 1'b0;
            den_int_d2 <= 1'b0;
        end else begin
            den_int_d1 <= den_int;
            den_int_d2 <= den_int_d1;
        end
    end

    wire [23:0] pixel_color = den_int_d2 ? (pixel_on ? fg_color : bg_color) : 24'h000000;

    assign video_pixel_even = pixel_color;
    assign video_pixel_odd  = pixel_color;
    assign video_den        = den_int_d2;

    // === 视频时序 ===
    video_timing_ctrl #(
        .video_hlength (video_hlength),
        .video_vlength (video_vlength),
        .video_hsync_pol(video_hsync_pol),
        .video_hsync_len(video_hsync_len),
        .video_hbp_len (video_hbp_len),
        .video_h_visible(video_h_visible),
        .video_vsync_pol(video_vsync_pol),
        .video_vsync_len(video_vsync_len),
        .video_vbp_len (video_vbp_len),
        .video_v_visible(video_v_visible)
    ) video_timing_ctrl_inst0 (
        .pixel_clock     (pixel_clock),
        .reset           (reset),
        .ext_sync        (1'b0),
        .timing_h_pos    (),
        .timing_v_pos    (),
        .pixel_x         (pixel_x),
        .pixel_y         (pixel_y),
        .video_vsync     (video_vsync),
        .video_hsync     (video_hsync),
        .video_den       (den_int),
        .video_line_start(video_line_start)
    );

endmodule