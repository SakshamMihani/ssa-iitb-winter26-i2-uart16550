// Step 8: register block (16550 register map, 3-bit address, 8-bit data).
//
// Bus timing: synchronous. Put addr (+ wdata and wr_en, or rd_en) before a rising clock edge and hold
// it through that edge. rdata is combinational from addr (valid in the same cycle). Read side effects
// (RBR pop, LSR/MSR clear, IIR clear) happen on the clock edge where rd_en = 1.
//
//  addr  DLAB  Read      Write     Reset
//   0     0    RBR       THR       -
//   0     1    DLL       DLL       00
//   1     0    IER       IER       00
//   1     1    DLM       DLM       00
//   2     x    IIR       FCR       IIR = 01
//   3     x    LCR       LCR       00
//   4     x    MCR       MCR       00
//   5     x    LSR       (ignored) 60
//   6     x    MSR       (ignored) 00
//   7     x    SCR       SCR       00
module uart_regs (
    input  wire        clk,
    input  wire        rst,
    input  wire [2:0]  addr,
    input  wire        wr_en,
    input  wire        rd_en,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata,
    output wire        intr,
    // settings going to the UART core
    output wire [15:0] divisor,
    output wire [1:0]  wls,
    output wire        stb,
    output wire        pen,
    output wire        eps,
    output wire        sp,
    output wire        break_ctl,
    output wire        loop,
    output wire [3:0]  mcr_out,
    // TX FIFO side
    output wire        txf_wr,
    output wire [7:0]  txf_din,
    output reg         txf_clr,
    input  wire        txf_empty,
    input  wire        txf_full,
    input  wire        tx_busy,
    // RX FIFO side (entry = {break, framing err, parity err, data[7:0]})
    output wire        rxf_pop,
    output reg         rxf_clr,
    output wire        rxf_wr,
    output wire [10:0] rxf_din,
    input  wire [10:0] rxf_dout,
    input  wire        rxf_empty,
    input  wire        rxf_full,
    input  wire [4:0]  rxf_count,
    // events from the receiver
    input  wire        rx_valid,
    input  wire [7:0]  rx_data,
    input  wire        rx_perr,
    input  wire        rx_ferr,
    input  wire        rx_brk,
    // modem inputs (active low)
    input  wire        cts_n,
    input  wire        dsr_n,
    input  wire        ri_n,
    input  wire        dcd_n
);
    reg [7:0] lcr, scr, dll, dlm;
    reg [3:0] ier;
    reg [4:0] mcr;
    reg       fifo_en;
    reg [1:0] trig;

    wire dlab = lcr[7];

    assign divisor   = {dlm, dll};
    assign wls       = lcr[1:0];
    assign stb       = lcr[2];
    assign pen       = lcr[3];
    assign eps       = lcr[4];
    assign sp        = lcr[5];
    assign break_ctl = lcr[6];
    assign loop      = mcr[4];
    assign mcr_out   = mcr[3:0];

    // ---------------- bus strobes ----------------
    wire wr_thr = wr_en && (addr == 3'd0) && !dlab;
    wire rd_rbr = rd_en && (addr == 3'd0) && !dlab;
    wire rd_iir = rd_en && (addr == 3'd2);
    wire rd_lsr = rd_en && (addr == 3'd5);
    wire rd_msr = rd_en && (addr == 3'd6);

    // ---------------- TX path ----------------
    // FIFO mode: 16 deep. No-FIFO mode: holds one byte (accepts only when empty).
    assign txf_wr  = wr_thr && (fifo_en ? !txf_full : txf_empty);
    assign txf_din = wdata;

    // ---------------- RX path ----------------
    wire rxf_can    = fifo_en ? !rxf_full : rxf_empty;
    wire overrun_ev = rx_valid && !rxf_can;           // new byte arrived, no room: it is dropped
    assign rxf_wr   = rx_valid && rxf_can;
    assign rxf_din  = {rx_brk, rx_ferr, rx_perr, rx_data};
    assign rxf_pop  = rd_rbr && !rxf_empty;

    wire hd_pe = !rxf_empty & rxf_dout[8];
    wire hd_fe = !rxf_empty & rxf_dout[9];
    wire hd_bi = !rxf_empty & rxf_dout[10];

    wire wr_err = rxf_wr  & (rx_perr | rx_ferr | rx_brk);
    wire rd_err = rxf_pop & (rxf_dout[8] | rxf_dout[9] | rxf_dout[10]);
    reg [4:0] err_cnt;                                 // how many errored bytes sit in the RX FIFO
    always @(posedge clk) begin
        if (rst || rxf_clr) err_cnt <= 5'd0;
        else err_cnt <= err_cnt + (wr_err ? 5'd1 : 5'd0) - (rd_err ? 5'd1 : 5'd0);
    end

    reg oe, ls_pending;
    always @(posedge clk) begin
        if (rst) begin oe <= 1'b0; ls_pending <= 1'b0; end
        else begin
            if (rd_lsr) begin oe <= 1'b0; ls_pending <= 1'b0; end
            if (overrun_ev) oe <= 1'b1;
            if (overrun_ev || wr_err) ls_pending <= 1'b1;
        end
    end

    // ---------------- LSR ----------------
    wire [7:0] lsr = {(err_cnt != 5'd0),            // 7: error somewhere in RX FIFO
                      (txf_empty & ~tx_busy),       // 6: TEMT
                      txf_empty,                    // 5: THRE
                      hd_bi, hd_fe, hd_pe,          // 4,3,2: BI, FE, PE of the byte at the head
                      oe,                           // 1: overrun
                      ~rxf_empty};                  // 0: data ready

    // ---------------- MSR ----------------
    wire [3:0] m_in = loop ? {mcr[3], mcr[2], mcr[0], mcr[1]}          // {DCD,RI,DSR,CTS}
                           : {~dcd_n, ~ri_n, ~dsr_n, ~cts_n};
    reg  [3:0] m_prev, m_delta;                                         // delta: [3]DDCD [2]TERI [1]DDSR [0]DCTS
    always @(posedge clk) begin
        if (rst) begin m_prev <= m_in; m_delta <= 4'd0; end
        else begin
            m_prev <= m_in;
            if (rd_msr) m_delta <= 4'd0;
            if (m_in[0] != m_prev[0]) m_delta[0] <= 1'b1;
            if (m_in[1] != m_prev[1]) m_delta[1] <= 1'b1;
            if (m_prev[2] & ~m_in[2]) m_delta[2] <= 1'b1;
            if (m_in[3] != m_prev[3]) m_delta[3] <= 1'b1;
        end
    end
    wire [7:0] msr = {m_in, m_delta};

    // ---------------- interrupts / IIR ----------------
    reg txe_d, thre_flag;
    wire [4:0] trig_lvl = (trig == 2'd0) ? 5'd1 : (trig == 2'd1) ? 5'd4 :
                          (trig == 2'd2) ? 5'd8 : 5'd14;
    wire ls_int   = ier[2] & ls_pending;
    wire rda_int  = ier[0] & (fifo_en ? (rxf_count >= trig_lvl) : ~rxf_empty);
    wire thre_int = ier[1] & thre_flag;
    wire ms_int   = ier[3] & (|m_delta);
    wire [3:0] iir_lo = ls_int   ? 4'b0110 :
                        rda_int  ? 4'b0100 :
                        thre_int ? 4'b0010 :
                        ms_int   ? 4'b0000 : 4'b0001;
    wire [7:0] iir = {fifo_en, fifo_en, 2'b00, iir_lo};
    assign intr = (iir_lo != 4'b0001);

    always @(posedge clk) begin
        if (rst) begin txe_d <= 1'b1; thre_flag <= 1'b0; end
        else begin
            txe_d <= txf_empty;
            if (wr_thr) thre_flag <= 1'b0;
            if (rd_iir && iir_lo == 4'b0010) thre_flag <= 1'b0;
            if (txf_empty && !txe_d) thre_flag <= 1'b1;
            if (wr_en && addr == 3'd1 && !dlab && wdata[1] && !ier[1] && txf_empty) thre_flag <= 1'b1;
        end
    end

    // ---------------- register writes ----------------
    always @(posedge clk) begin
        txf_clr <= 1'b0;
        rxf_clr <= 1'b0;
        if (rst) begin
            lcr <= 8'h00; ier <= 4'h0; mcr <= 5'h00; scr <= 8'h00;
            dll <= 8'h00; dlm <= 8'h00; fifo_en <= 1'b0; trig <= 2'b00;
        end else if (wr_en) begin
            case (addr)
                3'd0: if (dlab) dll <= wdata;
                3'd1: if (dlab) dlm <= wdata; else ier <= wdata[3:0];
                3'd2: begin                                   // FCR
                    if (wdata[0] != fifo_en) begin txf_clr <= 1'b1; rxf_clr <= 1'b1; end
                    fifo_en <= wdata[0];
                    trig    <= wdata[7:6];
                    if (wdata[1]) rxf_clr <= 1'b1;
                    if (wdata[2]) txf_clr <= 1'b1;
                end
                3'd3: lcr <= wdata;
                3'd4: mcr <= wdata[4:0];
                3'd7: scr <= wdata;
                default: ;                                    // LSR, MSR are read-only
            endcase
        end
    end

    // ---------------- register reads ----------------
    always @* begin
        case (addr)
            3'd0:    rdata = dlab ? dll : (rxf_empty ? 8'h00 : rxf_dout[7:0]);
            3'd1:    rdata = dlab ? dlm : {4'h0, ier};
            3'd2:    rdata = iir;
            3'd3:    rdata = lcr;
            3'd4:    rdata = {3'b000, mcr};
            3'd5:    rdata = lsr;
            3'd6:    rdata = msr;
            default: rdata = scr;
        endcase
    end
endmodule
