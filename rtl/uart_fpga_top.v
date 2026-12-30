// FPGA pin wrapper: one register on every input and output, so that no path
// runs from a pin to a pin in a single clock. uart_top (the core) is unchanged.
// At the pins: rdata is valid after the 2nd rising edge (1 = input, 2 = output register).
module uart_fpga_top (
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] addr,
    input  wire       wr_en,
    input  wire       rd_en,
    input  wire [7:0] wdata,
    output reg  [7:0] rdata,
    output reg        intr,
    input  wire       sin,
    output reg        sout,
    input  wire       cts_n,
    input  wire       dsr_n,
    input  wire       ri_n,
    input  wire       dcd_n,
    output reg        dtr_n,
    output reg        rts_n,
    output reg        out1_n,
    output reg        out2_n
);
    reg       rst_r = 1'b1, wr_r = 1'b0, rd_r = 1'b0, sin_r = 1'b1;
    reg [2:0] addr_r;
    reg [7:0] wdata_r;
    reg [3:0] modem_r = 4'hF;

    wire [7:0] rdata_w;
    wire       intr_w, sout_w, dtr_w, rts_w, out1_w, out2_w;

    always @(posedge clk) begin
        rst_r   <= rst;
        addr_r  <= addr;
        wr_r    <= wr_en;
        rd_r    <= rd_en;
        wdata_r <= wdata;
        sin_r   <= sin;
        modem_r <= {dcd_n, ri_n, dsr_n, cts_n};

        rdata  <= rdata_w;
        intr   <= intr_w;
        sout   <= sout_w;
        dtr_n  <= dtr_w;
        rts_n  <= rts_w;
        out1_n <= out1_w;
        out2_n <= out2_w;
    end

    uart_top core (
        .clk(clk), .rst(rst_r), .addr(addr_r), .wr_en(wr_r), .rd_en(rd_r), .wdata(wdata_r),
        .rdata(rdata_w), .intr(intr_w), .sin(sin_r), .sout(sout_w),
        .cts_n(modem_r[0]), .dsr_n(modem_r[1]), .ri_n(modem_r[2]), .dcd_n(modem_r[3]),
        .dtr_n(dtr_w), .rts_n(rts_w), .out1_n(out1_w), .out2_n(out2_w)
    );
endmodule
