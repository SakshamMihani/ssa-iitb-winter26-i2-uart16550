// Step 7: 16-deep FIFO (use one for TX, one for RX). First-word-fall-through: dout always shows the oldest entry.
// Writing when full is ignored and raises a 1-clock "overflow" pulse. Reading when empty is ignored.
module uart_fifo #(
    parameter WIDTH = 8,
    parameter DEPTH = 16,
    parameter AW    = 4              // log2(DEPTH)
)(
    input  wire             clk,
    input  wire             rst,
    input  wire             clr,     // flush (FCR bits)
    input  wire             wr_en,
    input  wire             rd_en,
    input  wire [WIDTH-1:0] din,
    output wire [WIDTH-1:0] dout,
    output wire             full,
    output wire             empty,
    output wire [AW:0]      count,
    output reg              overflow
);
    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW-1:0]    wp, rp;
    reg [AW:0]      cnt;
    integer i;
    initial for (i = 0; i < DEPTH; i = i + 1) mem[i] = {WIDTH{1'b0}};

    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    assign full  = (cnt == DEPTH);
    assign empty = (cnt == 0);
    assign count = cnt;
    assign dout  = mem[rp];

    always @(posedge clk) begin
        overflow <= 1'b0;
        if (rst || clr) begin
            wp <= 0; rp <= 0; cnt <= 0;
        end else begin
            if (wr_en && full) overflow <= 1'b1;
            if (do_wr) begin mem[wp] <= din; wp <= wp + 1'b1; end
            if (do_rd) rp <= rp + 1'b1;
            cnt <= cnt + (do_wr ? 1 : 0) - (do_rd ? 1 : 0);
        end
    end
endmodule
