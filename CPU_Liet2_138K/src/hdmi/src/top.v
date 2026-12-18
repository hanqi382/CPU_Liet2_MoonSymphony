module hdmi_top(
    input clk,
    input resetn,

    output       tmds_clk_n_0,
    output       tmds_clk_p_0,
    output [2:0] tmds_d_n_0,
    output [2:0] tmds_d_p_0,

    // === CPU 并行总线 (读写 Gowin_DPB) ===
    input  [7:0] cpu_addr,
    input  [7:0] cpu_din,
    output [7:0] cpu_dout,
    input        cpu_ce,
    input        cpu_we,

    // === SD 调试信号 (sys_clk 域) ===
    (* keep = "true" *) input  [527:0] debug_state
);

    wire  [23:0] dvi_data;
    wire         dvi_den;
    wire         dvi_hsync;
    wire         dvi_vsync;

    wire         pll_lock;
    wire         clk_p5;
    wire         clk_p;
    wire         sys_resetn;

    // === PLL ===
    Gowin_PLL Gowin_PLL_inst(
        .lock   (pll_lock),
        .clkout0(clk_p),
        .clkout1(clk_p5),
        .clkin  (clk)
    );

    // === 复位同步 ===
    Reset_Sync u_Reset_Sync (
        .resetn  (sys_resetn),
        .ext_reset(resetn & pll_lock),
        .clk     (clk_p)
    );

    // === DVI TX ===
    dvi_tx_top dvi_tx_top_inst0(
        .pixel_clock (clk_p),
        .ddr_bit_clock(clk_p5),
        .reset       (~sys_resetn),
        .den         (dvi_den),
        .hsync       (dvi_hsync),
        .vsync       (dvi_vsync),
        .pixel_data  (dvi_data),
        .tmds_clk    ({tmds_clk_p_0, tmds_clk_n_0}),
        .tmds_d0     ({tmds_d_p_0[0], tmds_d_n_0[0]}),
        .tmds_d1     ({tmds_d_p_0[1], tmds_d_n_0[1]}),
        .tmds_d2     ({tmds_d_p_0[2], tmds_d_n_0[2]})
    );

    // =====================================================
    // === 多行消息存储 (4 行 x 160 列, 256 字节行跨度) ===
    // === 地址: {disp_row[2:0], char_col[7:0]} ===
    // =====================================================
    reg [7:0] msg_rom [0:1023];
    integer mi;
    initial begin
        for (mi = 0; mi < 1024; mi = mi + 1) msg_rom[mi] = 8'h20;

        // === 第 0 行 (msg_rom[0] ~ msg_rom[159]) ===  [V3]=bitstream 版本标记, 烧录成功必现
        msg_rom[0] = "["; msg_rom[1] = "V"; msg_rom[2] = "3"; msg_rom[3] = "]";
        msg_rom[4] = "O"; msg_rom[5] = " "; msg_rom[6] = "F"; msg_rom[7] = "P";
        msg_rom[8] = "G"; msg_rom[9] = "A"; msg_rom[10]= "!"; msg_rom[11]= " ";
        msg_rom[12]= "W"; msg_rom[13]= "e"; msg_rom[14]= "l"; msg_rom[15]= "c";
        msg_rom[16]= "o"; msg_rom[17]= "m"; msg_rom[18]= "e"; msg_rom[19]= " ";
        msg_rom[20]= "t"; msg_rom[21]= "o"; msg_rom[22]= " "; msg_rom[23]= "T";
        msg_rom[24]= "a"; msg_rom[25]= "n"; msg_rom[26]= "g"; msg_rom[27]= " ";
        msg_rom[28]= "M"; msg_rom[29]= "e"; msg_rom[30]= "g"; msg_rom[31]= "a";
        msg_rom[32]= " "; msg_rom[33]= "1"; msg_rom[34]= "3"; msg_rom[35]= "8";
        msg_rom[36]= "K";

        // === 第 1 行 (msg_rom[256] ~ msg_rom[415]) ===
        msg_rom[256]= "F"; msg_rom[257]= "P"; msg_rom[258]= "G"; msg_rom[259]= "A";
        msg_rom[260]= " "; msg_rom[261]= "D"; msg_rom[262]= "e"; msg_rom[263]= "m";
        msg_rom[264]= "o"; msg_rom[265]= " "; msg_rom[266]= "-"; msg_rom[267]= " ";
        msg_rom[268]= "7"; msg_rom[269]= "2"; msg_rom[270]= "0"; msg_rom[271]= "p";
        msg_rom[272]= " "; msg_rom[273]= "@"; msg_rom[274]= "6"; msg_rom[275]= "0";
        msg_rom[276]= "H"; msg_rom[277]= "z";

        // === 第 2 行 (msg_rom[512] ~ msg_rom[671]) ===
        msg_rom[512]= "B"; msg_rom[513]= "R"; msg_rom[514]= "A"; msg_rom[515]= "M";
        msg_rom[516]= " "; msg_rom[517]= "R"; msg_rom[518]= "e"; msg_rom[519]= "a";
        msg_rom[520]= "d"; msg_rom[521]= " "; msg_rom[522]= "O"; msg_rom[523]= "n";
        msg_rom[524]= "l"; msg_rom[525]= "y";

        // === 第 3 行 (msg_rom[768] ~ msg_rom[927]) ===
        msg_rom[768]= "L"; msg_rom[769]= "o"; msg_rom[770]= "a"; msg_rom[771]= "d";
        msg_rom[772]= "e"; msg_rom[773]= "d"; msg_rom[774]= " "; msg_rom[775]= "o";
        msg_rom[776]= "n"; msg_rom[777]= " "; msg_rom[778]= "R"; msg_rom[779]= "e";
        msg_rom[780]= "s"; msg_rom[781]= "e"; msg_rom[782]= "t";
    end

    // === 用一级寄存器同步 msg_rom 读出 ===
    wire [9:0] dpb_addr_b;         // char_display 给的读地址
    reg  [7:0] msg_char;

    // === debug_state 跨时钟域同步 (sys_clk → clk_p) ===
    reg [527:0] dbg_s1, dbg_s2;
    always @(posedge clk_p) begin
        dbg_s1 <= debug_state;
        dbg_s2 <= dbg_s1;
    end

    // === msg_rom 读取 ===
    always @(posedge clk_p) begin
        msg_char <= msg_rom[dpb_addr_b];
    end

    // === CPU 输入同步器 (跨时钟域) ===
    reg [7:0] cpu_addr_s1, cpu_addr_s;
    reg [7:0] cpu_din_s1,  cpu_din_s;
    reg       cpu_ce_s1,   cpu_ce_s;
    reg       cpu_we_s1,   cpu_we_s;
    always @(posedge clk_p) begin
        cpu_addr_s1 <= cpu_addr;  cpu_addr_s <= cpu_addr_s1;
        cpu_din_s1  <= cpu_din;   cpu_din_s  <= cpu_din_s1;
        cpu_ce_s1   <= cpu_ce;    cpu_ce_s   <= cpu_ce_s1;
        cpu_we_s1   <= cpu_we;    cpu_we_s   <= cpu_we_s1;
    end

    // === Gowin_DPB 双口 RAM ===
    // 端口A: CPU 读写  端口B: 字符显示读取
    wire [7:0] dpb2_addr;
    wire [7:0] dpb2_dout;
    wire [7:0] dpb_douta;
    wire       dpb_cea = cpu_ce_s;
    wire       dpb_wrea = cpu_ce_s && cpu_we_s;

    Gowin_DPBHDMI u_Gowin_DPB (
        .douta  (dpb_douta),
        .doutb  (dpb2_dout),
        .clka   (clk_p),
        .ocea   (1'b1),
        .cea    (dpb_cea),
        .reseta (~sys_resetn),
        .wrea   (dpb_wrea),
        .clkb   (clk_p),
        .oceb   (1'b1),
        .ceb    (1'b1),
        .resetb (~sys_resetn),
        .wreb   (1'b0),
        .ada    (cpu_addr_s),
        .dina   (cpu_din_s),
        .adb    (dpb2_addr),
        .dinb   (8'd0)
    );

    // === CPU 读数据寄存器 (douta 有 1 周期延迟) ===
    reg [7:0] cpu_dout_r;
    always @(posedge clk_p) begin
        if (dpb_cea && !dpb_wrea)
            cpu_dout_r <= dpb_douta;
    end
    assign cpu_dout = cpu_dout_r;

    // =====================================================
    // === 字符显示 ===
    // =====================================================
    char_display #(
        .video_hlength (1344),
        .video_vlength (635),
        .video_hsync_pol(1),
        .video_hsync_len(136),
        .video_hbp_len (160),
        .video_h_visible(1024),
        .video_vsync_pol(1),
        .video_vsync_len(6),
        .video_vbp_len (26),
        .video_v_visible(600)
    ) char_display_inst0(
        .pixel_clock     (clk_p),
        .reset           (~sys_resetn),
        .video_vsync     (dvi_vsync),
        .video_hsync     (dvi_hsync),
        .video_den       (dvi_den),
        .video_line_start(),
        .video_pixel_even(dvi_data),
        .video_pixel_odd (),
        .dpb_char_addr   (dpb_addr_b),
        .dpb_char_data   (msg_char),
        .dpb2_char_addr  (dpb2_addr),
        .dpb2_char_data  (dpb2_dout),
        .debug_state     (dbg_s2)
    );

endmodule

// === 复位同步模块保留 ===
module Reset_Sync (
    input  clk,
    input  ext_reset,
    output resetn
);
    reg [3:0] reset_cnt = 0;
    always @(posedge clk or negedge ext_reset) begin
        if (~ext_reset)
            reset_cnt <= 4'b0;
        else
            reset_cnt <= reset_cnt + !resetn;
    end
    assign resetn = &reset_cnt;
endmodule