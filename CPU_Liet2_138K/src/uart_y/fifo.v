module fifo #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 8  // 深度 = 256
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  wr_en,
    input  wire                  rd_en,
    input  wire [DATA_WIDTH-1:0] w_data,
    output wire [DATA_WIDTH-1:0] r_data,
    output wire                  full,
    output wire                  empty
);

    localparam FIFO_DEPTH = (1 << ADDR_WIDTH);
    (* syn_ramstyle = "distributed" *) reg [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];
    reg [ADDR_WIDTH-1:0] w_ptr, r_ptr;
    reg [ADDR_WIDTH:0]   count;

    assign full  = (count == FIFO_DEPTH);
    assign empty = (count == 0);
    assign r_data = mem[r_ptr];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_ptr <= 0;
            r_ptr <= 0;
            count <= 0;
        end else begin
            if (wr_en && !full) begin
                mem[w_ptr] <= w_data;
                w_ptr <= w_ptr + 1'b1;
            end
            if (rd_en && !empty) begin
                r_ptr <= r_ptr + 1'b1;
            end
            case ({wr_en && !full, rd_en && !empty})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: ;
            endcase
        end
    end
endmodule