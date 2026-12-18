// cpu_ddr_ctrl.v
// 50MHz CPU-domain controller for the DDR3 subsystem.
//
// Address convention: the CPU is WORD addressed (RAM_controller produces a
// word address; the DPB is indexed with RAM_ADDR[9:0]). DDR therefore starts
// at word 0x400 (right after the 1024-word DPB) and the IP app_addr is a word
// address aligned to the 8-word (256-bit) line.
//
// Responsibilities:
//   1. Instruction fetch cache: one 256-bit (8x32-bit) line buffer. When the
//      program counter (PC word address) is in the DDR region (>= 0x400) and
//      the line is not cached, issue a DDR read and stall the CPU until the
//      line arrives. Subsequent fetches within the same 8-word line hit the
//      cache (no stall).
//   2. Load/store access: when a load or store targets the DDR region, issue a
//      DDR read (or a word-masked write) and stall.
//   3. Boot write port (priority while boot_active): sd_boot streams 32-bit
//      words into DDR; each becomes a masked 256-bit write.
//
// calib_done gating: no request is ever issued before DDR calibration
// completes. Without the gate a request would sit in the 100MHz FSM forever
// (the IP ignores app_en until calibrated), ack would never come and pc_hold
// would freeze the CPU permanently. Instead, DDR fetches read as NOP and DDR
// loads return 0 until calibration is done.
//
// Stall / retire model (the CPU is a single-cycle machine: PC advances on the
// negedge, INSTR/RegFile writeback on the posedge, so INSTR belongs to the
// address PC held when it was latched):
//   IDLE : normal instruction cycle. Held only if a DDR transaction must be
//          started. A data access starts with reg_wr_en=0 (the load/store must
//          not retire yet); a fetch miss starts with reg_wr_en=1 because the
//          instruction in INSTR is still the previous, valid one.
//   BUSY : request presented, waiting for the 100MHz ack. PC held, no retire.
//   DROP : request already deasserted, wait for ack to fall. PC held.
//   REL  : exactly one cycle that retires the stalled load/store with the
//          captured data and lets PC advance once. Requests are ignored here
//          so the same store is not issued twice.
//   After a fetch fill the FSM returns to IDLE instead of REL, so an
//   instruction that is both at a line boundary and a DDR load/store still
//   gets its data cycle.
`timescale 1ns/1ps

module cpu_ddr_ctrl (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         calib_done,

    // ---- fetch ----
    input  wire [25:0]  pc_addr,        // word address from PC
    input  wire [31:0]  dpb_instr,      // instruction from DPB (for non-DDR)
    output wire [31:0]  instr_out,

    // ---- load/store ----
    input  wire [31:0]  ram_addr,       // word address from RAM_controller
    input  wire         ram_re,
    input  wire         ram_we,
    input  wire [31:0]  ram_wdata,      // value to store (from RAM_IN_DATA)
    output wire [31:0]  load_rdata,
    output wire         data_ddr_region,

    // ---- boot write port (priority when boot_active) ----
    input  wire         boot_active,
    input  wire         boot_wr_req,
    input  wire [28:0]  boot_wr_word,   // DDR physical word address
    input  wire [31:0]  boot_wr_data,
    output reg          boot_wr_accept,

    // ---- 4-phase interface to ddr3_subsys ----
    output reg          req,
    output reg          req_write,
    output reg  [28:0]  req_addr,
    output reg  [255:0] req_wdata,
    output reg  [31:0]  req_wmask,
    input  wire         ack,
    input  wire [255:0] ack_rdata,

    // ---- CPU control ----
    output wire         pc_hold,
    output wire         reg_wr_en,
    output wire [2:0]   dbg_st
);

    localparam [25:0] DDR_BASE_WORD = 26'h400;   // DPB is words 0..0x3FF

    // Mode=3'b111 drives every control signal (IO/ALU/JUMP/RAM/CPU_MODE) to 0,
    // i.e. an instruction with no side effects at all.
    localparam [31:0] INSTR_NOP = 32'hE000_0000;

    localparam [1:0] SRC_FETCH = 2'd0,
                     SRC_DATA  = 2'd1,
                     SRC_BOOT  = 2'd2;

    localparam [2:0] ST_IDLE = 3'd0,
                     ST_BUSY = 3'd1,
                     ST_DROP = 3'd2,
                     ST_REL  = 3'd3;

    // ---------------- region decode ----------------
    wire pc_in_ddr   = |pc_addr[25:10];                 // pc word >= 0x400
    wire [25:0] pc_phys = pc_addr - DDR_BASE_WORD;
    wire [22:0] pc_line_tag = pc_phys[25:3];
    wire [2:0]  pc_word_sel = pc_addr[2:0];

    reg         fetch_valid;
    reg  [22:0] fetch_tag;
    reg  [255:0] fetch_line;
    wire pc_hit  = fetch_valid && (fetch_tag == pc_line_tag);
    wire pc_need = pc_in_ddr && !pc_hit && calib_done;

    wire sd_region  = (ram_addr[15:12] == 4'hF);
    wire ddr_region = (ram_addr[31:10] != 22'd0) && !sd_region;  // word >= 0x400
    assign data_ddr_region = ddr_region;
    wire data_need = ddr_region && (ram_re || ram_we) && calib_done;
    wire [31:0] data_phys      = ram_addr - 32'h400;            // physical word addr
    wire [2:0]  data_word_sel  = data_phys[2:0];

    wire need = (calib_done && boot_active && boot_wr_req) || pc_need || data_need;

    reg [2:0]  st;
    reg [1:0]  src;

    // ---------------- candidates (combinational) ----------------
    wire [28:0] fetch_app_addr = {3'b0, pc_phys[25:3], 3'b0};
    wire [28:0] data_app_addr  = {3'b0, data_phys[28:3], 3'b0};
    wire [28:0] boot_app_addr  = {boot_wr_word[28:3], 3'b0};

    // The DPB store path has no byte granularity (RAM_controller zero-extends
    // store8/16 into a full word), so a store always replaces a whole word.
    reg [255:0] data_wdata; reg [31:0] data_wmask;
    reg [255:0] boot_wdata; reg [31:0] boot_wmask;
    always @(*) begin
        data_wmask = ~(32'hF << {data_word_sel, 2'b0});
        data_wdata = ({224'b0, ram_wdata}) << ({data_word_sel, 2'b0}*8);
        boot_wmask = ~(32'hF << {boot_wr_word[2:0], 2'b0});
        boot_wdata = ({224'b0, boot_wr_data[31:0]}) << ({boot_wr_word[2:0], 2'b0}*8);
    end

    // ---------------- registered instruction path ----------------
    // The DPB A-port output is registered on the posedge (address = PC at that
    // posedge). The DDR line word must be registered at the same edge with the
    // same address, otherwise INSTR would change mid-cycle when PC advances on
    // the negedge and the CPU would retire the wrong instruction. The DPB path
    // is passed through untouched so its timing is identical to the baseline.
    wire [31:0] fetch_word = fetch_line[{pc_word_sel, 5'b0} +: 32];

    reg  [31:0] ddr_instr_r;
    reg         ddr_sel_r;

    // A DDR load/store must stay in INSTR until it retires (its line may be
    // left behind when PC moves on). data_need is evaluated on INSTR itself,
    // so it is stable for the whole stalled transaction.
    wire instr_freeze = data_need && (st != ST_REL);

    always @(posedge clk) begin
        if (!rst_n) begin
            ddr_instr_r <= 32'd0;
            ddr_sel_r   <= 1'b0;
        end else if (!instr_freeze) begin
            ddr_instr_r <= (pc_in_ddr && !pc_hit) ? INSTR_NOP : fetch_word;
            ddr_sel_r   <= pc_in_ddr;
        end
    end

    assign instr_out = ddr_sel_r ? ddr_instr_r : dpb_instr;

    // ---------------- FSM ----------------
    reg [31:0] cap_word;   // captured load result

    always @(posedge clk) begin
        if (!rst_n) begin
            st      <= ST_IDLE;
            src     <= SRC_FETCH;
            req     <= 1'b0;
            req_write <= 1'b0;
            req_addr  <= 29'd0;
            req_wdata <= 256'd0;
            req_wmask <= 32'hFFFF_FFFF;
            fetch_valid <= 1'b0;
            fetch_tag   <= 23'd0;
            fetch_line  <= 256'd0;
            cap_word    <= 32'd0;
            boot_wr_accept <= 1'b0;
        end else begin
            boot_wr_accept <= 1'b0;
            case (st)
                ST_IDLE: begin
                    if (boot_active && boot_wr_req && calib_done) begin
                        req_addr  <= boot_app_addr;
                        req_write <= 1'b1;
                        req_wdata <= boot_wdata;
                        req_wmask <= boot_wmask;
                        src       <= SRC_BOOT;
                        req       <= 1'b1;
                        st        <= ST_BUSY;
                    end else if (pc_need) begin
                        req_addr  <= fetch_app_addr;
                        req_write <= 1'b0;
                        src       <= SRC_FETCH;
                        req       <= 1'b1;
                        st        <= ST_BUSY;
                    end else if (data_need) begin
                        req_addr  <= data_app_addr;
                        req_write <= ram_we;
                        req_wdata <= data_wdata;
                        req_wmask <= data_wmask;
                        src       <= SRC_DATA;
                        req       <= 1'b1;
                        st        <= ST_BUSY;
                    end
                end

                ST_BUSY: begin
                    if (ack) begin
                        // NOTE: do NOT capture read data (cap_word / fetch_line)
                        // here. In ddr3_subsys, ack_rdata is registered on the
                        // rising edge of ack (`ack && !ack_d`), so it is only
                        // valid one clk50 cycle AFTER ack is first observed.
                        // Capturing it in this same cycle would latch the stale
                        // (pre-capture) value -> loads always return 0 on real
                        // hardware (cap_word/ack_rdata power up to 0). Capture
                        // is done one cycle later in ST_DROP instead.
                        if (src == SRC_BOOT) boot_wr_accept <= 1'b1;
                        req <= 1'b0;
                        st  <= ST_DROP;
                    end
                end

                ST_DROP: begin
                    // ack has been high for at least one cycle here, so ack_rdata
                    // is stable and valid. (ack is a level held until req drops.)
                    if (src == SRC_FETCH) begin
                        fetch_line  <= ack_rdata;
                        fetch_tag   <= pc_line_tag;
                        fetch_valid <= 1'b1;
                    end else if (src == SRC_DATA && !req_write) begin
                        cap_word <= ack_rdata >> ({data_word_sel, 5'b0});
                    end
                    // after a data access: one release cycle retires it;
                    // after a fetch: go back to IDLE so the instruction can
                    // still issue its own data access if it needs one.
                    if (!ack) st <= (src == SRC_DATA) ? ST_REL : ST_IDLE;
                end

                ST_REL: st <= ST_IDLE;   // single cycle, requests ignored

                default: st <= ST_IDLE;
            endcase
        end
    end

    // ---------------- control outputs (combinational) ----------------
    assign dbg_st    = st;
    assign pc_hold   = (st == ST_IDLE) ? need : (st == ST_REL ? 1'b0 : 1'b1);
    assign reg_wr_en = (st == ST_REL)  ? 1'b1 :
                       (st == ST_IDLE) ? !data_need : 1'b0;

    assign load_rdata = calib_done ? cap_word : 32'd0;

endmodule
