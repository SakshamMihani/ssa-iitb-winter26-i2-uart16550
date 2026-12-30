// Step 9: top level. Joins register block, baud generator, TX, RX and the two 16-byte FIFOs.
module uart_top (
    input  wire       clk,
    input  wire       rst,
    // CPU-side bus
    input  wire [2:0] addr,
    input  wire       wr_en,
    input  wire       rd_en,
    input  wire [7:0] wdata,
    output wire [7:0] rdata,
    output wire       intr,
    // serial pins
    input  wire       sin,
    output wire       sout,
    // modem pins (active low)
    input  wire       cts_n,
    input  wire       dsr_n,
    input  wire       ri_n,
    input  wire       dcd_n,
    output wire       dtr_n,
    output wire       rts_n,
    output wire       out1_n,
    output wire       out2_n
);
    wire [15:0] divisor;
    wire [1:0]  wls;
    wire        stb, pen, eps, sp, break_ctl, loop;
    wire [3:0]  mcr_out;

    wire        tick16;
    wire        tx_sout, tx_busy;
    wire [7:0]  txf_dout, txf_din;
    wire        txf_wr, txf_clr, txf_full, txf_empty;
    wire [10:0] rxf_dout, rxf_din;
    wire        rxf_wr, rxf_pop, rxf_clr, rxf_full, rxf_empty;
    wire [4:0]  rxf_count;
    wire [7:0]  rx_data;
    wire        rx_valid, rx_perr, rx_ferr, rx_brk;

    wire tx_start = !txf_empty && !tx_busy;           // feed the transmitter whenever it is free

    // modem pins are asynchronous: 2-flop synchronizers
    (* ASYNC_REG = "TRUE" *) reg [3:0] modem_m = 4'hF, modem_s = 4'hF;
    always @(posedge clk) begin
        modem_m <= {dcd_n, ri_n, dsr_n, cts_n};
        modem_s <= modem_m;
    end

    // loopback (MCR bit 4): TX is connected to RX inside the chip, pin stays high
    wire rx_in = loop ? tx_sout : sin;
    assign sout   = loop ? 1'b1 : tx_sout;
    assign dtr_n  = loop ? 1'b1 : ~mcr_out[0];
    assign rts_n  = loop ? 1'b1 : ~mcr_out[1];
    assign out1_n = loop ? 1'b1 : ~mcr_out[2];
    assign out2_n = loop ? 1'b1 : ~mcr_out[3];

    uart_regs regs (
        .clk(clk), .rst(rst), .addr(addr), .wr_en(wr_en), .rd_en(rd_en), .wdata(wdata),
        .rdata(rdata), .intr(intr),
        .divisor(divisor), .wls(wls), .stb(stb), .pen(pen), .eps(eps), .sp(sp),
        .break_ctl(break_ctl), .loop(loop), .mcr_out(mcr_out),
        .txf_wr(txf_wr), .txf_din(txf_din), .txf_clr(txf_clr),
        .txf_empty(txf_empty), .txf_full(txf_full), .tx_busy(tx_busy),
        .rxf_pop(rxf_pop), .rxf_clr(rxf_clr), .rxf_wr(rxf_wr), .rxf_din(rxf_din),
        .rxf_dout(rxf_dout), .rxf_empty(rxf_empty), .rxf_full(rxf_full), .rxf_count(rxf_count),
        .rx_valid(rx_valid), .rx_data(rx_data), .rx_perr(rx_perr), .rx_ferr(rx_ferr), .rx_brk(rx_brk),
        .cts_n(modem_s[0]), .dsr_n(modem_s[1]), .ri_n(modem_s[2]), .dcd_n(modem_s[3])
    );

    baud_gen bg (.clk(clk), .rst(rst), .divisor(divisor), .tick16(tick16));

    uart_fifo #(.WIDTH(8)) txf (
        .clk(clk), .rst(rst), .clr(txf_clr), .wr_en(txf_wr), .rd_en(tx_start), .din(txf_din),
        .dout(txf_dout), .full(txf_full), .empty(txf_empty), .count(), .overflow()
    );

    uart_tx tx (
        .clk(clk), .rst(rst), .tick16(tick16), .start(tx_start), .data(txf_dout),
        .wls(wls), .stb(stb), .pen(pen), .eps(eps), .sp(sp), .bc(break_ctl),
        .sout(tx_sout), .busy(tx_busy)
    );

    uart_rx rx (
        .clk(clk), .rst(rst), .tick16(tick16), .sin(rx_in),
        .wls(wls), .pen(pen), .eps(eps), .sp(sp),
        .data(rx_data), .valid(rx_valid), .perr(rx_perr), .ferr(rx_ferr), .brk(rx_brk)
    );

    uart_fifo #(.WIDTH(11)) rxf (
        .clk(clk), .rst(rst), .clr(rxf_clr), .wr_en(rxf_wr), .rd_en(rxf_pop), .din(rxf_din),
        .dout(rxf_dout), .full(rxf_full), .empty(rxf_empty), .count(rxf_count), .overflow()
    );
endmodule
