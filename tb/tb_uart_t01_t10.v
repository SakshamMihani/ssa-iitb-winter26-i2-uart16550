`timescale 1ns/1ps
// Step 10: the T01-T10 tests from the mentor's list, run on the full uart_top.
//  T01 reset values        T02 register read/write   T03 DLAB            T04 initialisation
//  T05 transmit            T06 receive               T07 parity          T08 framing error + break
//  T09 back-to-back bytes  T10 FIFO full / overrun   (X1 = extra: MCR loopback + MSR)
module tb_uart_t01_t10;
    localparam DIV    = 4;                     // baud divisor used in all tests
    localparam BIT_NS = DIV * 16 * 10;         // one serial bit = 640 ns (clock = 10 ns)

    reg clk = 0, rst = 1;
    reg [2:0] addr = 0;
    reg wr_en = 0, rd_en = 0;
    reg [7:0] wdata = 0;
    wire [7:0] rdata;
    wire intr, sout;
    reg man_en = 0, man_sin = 1;               // man_en = 1: testbench drives the RX pin by hand
    wire sin = man_en ? man_sin : sout;        // man_en = 0: TX pin wired back to RX pin

    uart_top dut (
        .clk(clk), .rst(rst), .addr(addr), .wr_en(wr_en), .rd_en(rd_en), .wdata(wdata),
        .rdata(rdata), .intr(intr), .sin(sin), .sout(sout),
        .cts_n(1'b1), .dsr_n(1'b1), .ri_n(1'b1), .dcd_n(1'b1),
        .dtr_n(), .rts_n(), .out1_n(), .out2_n()
    );
    always #5 clk = ~clk;

    integer errors = 0, t_err = 0, i;
    reg [7:0] r;

    // ---------------- helpers ----------------
    task bus_write(input [2:0] a, input [7:0] d);
        begin
            @(negedge clk); addr = a; wdata = d; wr_en = 1;
            @(negedge clk); wr_en = 0;
        end
    endtask

    task bus_read(input [2:0] a, output [7:0] d);
        begin
            @(negedge clk); addr = a; rd_en = 1; #1; d = rdata;
            @(negedge clk); rd_en = 0;
        end
    endtask

    task chk(input [7:0] got, input [7:0] exp, input [127:0] nm);
        begin
            if (got !== exp) begin
                t_err = t_err + 1;
                $display("    FAIL %0s: got %h, expected %h", nm, got, exp);
            end
        end
    endtask

    task start_test(input [255:0] title);
        begin t_err = 0; end
    endtask

    task end_test(input integer id, input [255:0] title);
        begin
            if (t_err == 0) $display("T%02d PASS  %0s", id, title);
            else begin $display("T%02d FAIL  %0s (%0d errors)", id, title, t_err); errors = errors + t_err; end
        end
    endtask

    task do_reset;
        begin
            man_en = 0; man_sin = 1; rst = 1;
            repeat (4) @(posedge clk); #1 rst = 0;
            repeat (2) @(posedge clk);
        end
    endtask

    task init_uart(input [7:0] lcr_val, input [7:0] fcr_val);
        begin
            bus_write(3, 8'h80);
            bus_write(0, DIV[7:0]);
            bus_write(1, DIV[15:8]);
            bus_write(3, lcr_val);
            bus_write(2, fcr_val);
        end
    endtask

    task wait_lsr(input [7:0] mask, input [7:0] val, output [7:0] last);
        integer n;
        begin
            n = 0; bus_read(5, last);
            while (((last & mask) != val) && n < 20000) begin bus_read(5, last); n = n + 1; end
            if (n >= 20000) begin t_err = t_err + 1; $display("    FAIL: timeout waiting for LSR %h/%h", mask, val); end
        end
    endtask

    // drive one frame on the RX pin by hand
    task send_manual(input [7:0] d, input integer nbits, input has_par, input par_bit, input stop_bit);
        integer k;
        begin
            man_en = 1; man_sin = 0; #(BIT_NS);
            for (k = 0; k < nbits; k = k + 1) begin man_sin = d[k]; #(BIT_NS); end
            if (has_par) begin man_sin = par_bit; #(BIT_NS); end
            man_sin = stop_bit; #(BIT_NS);
            man_sin = 1;
        end
    endtask

    // watch a frame on the TX pin: frame[0] = start bit, then data LSB first, parity, stop
    task wire_check(input [11:0] frame, input integer nb);
        integer k;
        begin
            @(negedge sout); #(BIT_NS/2);
            for (k = 0; k < nb; k = k + 1) begin
                if (sout !== frame[k]) begin
                    t_err = t_err + 1; $display("    FAIL: TX bit %0d expected %b got %b", k, frame[k], sout);
                end
                #(BIT_NS);
            end
        end
    endtask

    // ---------------- tests ----------------
    initial begin
        repeat (3) @(posedge clk);

        // T01: every register has its reset value
        start_test("");
        do_reset;
        bus_read(0, r); chk(r, 8'h00, "RBR");
        bus_read(1, r); chk(r, 8'h00, "IER");
        bus_read(2, r); chk(r, 8'h01, "IIR");
        bus_read(3, r); chk(r, 8'h00, "LCR");
        bus_read(4, r); chk(r, 8'h00, "MCR");
        bus_read(5, r); chk(r, 8'h60, "LSR");
        bus_read(6, r); chk(r, 8'h00, "MSR");
        bus_read(7, r); chk(r, 8'h00, "SCR");
        chk({7'b0, intr}, 8'h00, "INTR");
        end_test(1, "reset values");

        // T02: write a value, read it back (and read-only registers ignore writes)
        start_test(""); do_reset;
        bus_write(3, 8'h1B); bus_read(3, r); chk(r, 8'h1B, "LCR=1B");
        bus_write(3, 8'h03); bus_read(3, r); chk(r, 8'h03, "LCR=03");
        bus_write(1, 8'h0F); bus_read(1, r); chk(r, 8'h0F, "IER=0F");
        bus_write(1, 8'hFF); bus_read(1, r); chk(r, 8'h0F, "IER top bits");
        bus_write(1, 8'h00);
        bus_write(4, 8'h0F); bus_read(4, r); chk(r, 8'h0F, "MCR=0F");
        bus_write(4, 8'h05); bus_read(4, r); chk(r, 8'h05, "MCR=05");
        bus_write(4, 8'h00);
        bus_write(7, 8'hA5); bus_read(7, r); chk(r, 8'hA5, "SCR=A5");
        bus_write(7, 8'h5A); bus_read(7, r); chk(r, 8'h5A, "SCR=5A");
        bus_write(5, 8'hFF); bus_read(5, r); chk(r, 8'h60, "LSR read-only");
        bus_write(6, 8'hFF); bus_read(6, r); chk(r, 8'h00, "MSR read-only");
        end_test(2, "register read/write");

        // T03: DLAB switches addresses 0 and 1 between data/IER and divisor latch
        start_test(""); do_reset;
        bus_write(1, 8'h05);                                   // IER = 05 (DLAB = 0)
        bus_write(3, 8'h80); bus_read(3, r); chk(r, 8'h80, "LCR=80");
        bus_write(0, 8'h34); bus_write(1, 8'h12);              // DLL, DLM
        bus_read(0, r); chk(r, 8'h34, "DLL");
        bus_read(1, r); chk(r, 8'h12, "DLM");
        bus_write(3, 8'h00);                                   // DLAB = 0 again
        bus_read(1, r); chk(r, 8'h05, "IER kept");
        bus_read(0, r); chk(r, 8'h00, "RBR not DLL");
        bus_write(3, 8'h80);
        bus_read(0, r); chk(r, 8'h34, "DLL kept");
        bus_read(1, r); chk(r, 8'h12, "DLM kept");
        bus_write(3, 8'h00); bus_write(1, 8'h00);
        end_test(3, "DLAB");

        // T04: initialise the UART (divisor, 8N1, FIFOs on, trigger level 14)
        start_test(""); do_reset;
        init_uart(8'h03, 8'hC7);
        bus_read(3, r); chk(r, 8'h03, "LCR");
        bus_read(2, r); chk(r, 8'hC1, "IIR (FIFO on)");
        bus_read(5, r); chk(r, 8'h60, "LSR");
        bus_write(3, 8'h83);
        bus_read(0, r); chk(r, DIV[7:0], "DLL=div");
        bus_read(1, r); chk(r, 8'h00, "DLM=0");
        bus_write(3, 8'h03);
        end_test(4, "initialisation");

        // T05: transmit. Write THR, watch the TX pin.
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        bus_write(0, 8'h55); wire_check(12'h2AA, 10);          // 0 10101010 1
        wait_lsr(8'h40, 8'h40, r);                             // TEMT
        bus_write(3, 8'h1B);                                   // 8 bits, even parity
        bus_write(0, 8'h07); wire_check(12'h60E, 11);          // 0 11100000 1(parity) 1
        wait_lsr(8'h40, 8'h40, r);
        end_test(5, "transmit");

        // T06: receive. Drive the RX pin by hand, read RBR.
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        send_manual(8'hA5, 8, 0, 0, 1);
        send_manual(8'h3C, 8, 0, 0, 1);
        wait_lsr(8'h01, 8'h01, r); chk(r & 8'h9E, 8'h00, "no error flags");
        bus_read(0, r); chk(r, 8'hA5, "first byte");
        bus_read(0, r); chk(r, 8'h3C, "second byte");
        bus_read(5, r); chk(r & 8'h01, 8'h00, "DR cleared");
        end_test(6, "receive");

        // T07: parity. Good frame is accepted, bad frame raises PE and the line-status interrupt.
        start_test(""); do_reset;
        init_uart(8'h1B, 8'h07);                               // 8E1
        bus_write(1, 8'h04);                                   // enable line-status interrupt
        send_manual(8'h07, 8, 1, 1'b1, 1);                     // correct even parity
        chk({7'b0, intr}, 8'h00, "no INTR on good frame");
        bus_read(0, r); chk(r, 8'h07, "good byte");
        bus_read(5, r); chk(r & 8'h04, 8'h00, "PE clear");
        send_manual(8'h07, 8, 1, 1'b0, 1);                     // wrong parity
        chk({7'b0, intr}, 8'h01, "INTR on bad parity");
        bus_read(2, r); chk(r, 8'hC6, "IIR line status");
        bus_read(5, r); chk(r & 8'h85, 8'h85, "PE + FIFO error + DR");
        bus_read(2, r); chk(r, 8'hC1, "IIR cleared by LSR read");
        bus_read(0, r); chk(r, 8'h07, "bad byte still readable");
        bus_read(5, r); chk(r & 8'h9E, 8'h00, "flags gone after read");
        bus_write(1, 8'h00);
        end_test(7, "parity");

        // T08: framing error (stop bit = 0) and break
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        send_manual(8'h55, 8, 0, 0, 1'b0);                     // stop bit is 0
        wait_lsr(8'h01, 8'h01, r);
        chk(r & 8'h18, 8'h08, "FE set, BI clear");
        bus_read(0, r); chk(r, 8'h55, "framing-error byte");
        bus_read(5, r); chk(r & 8'h9E, 8'h00, "flags gone");
        man_en = 0;                                            // back to wire mode
        bus_write(3, 8'h43);                                   // LCR bit 6 = send break
        wait_lsr(8'h01, 8'h01, r);
        chk(r & 8'h18, 8'h18, "BI + FE set");
        bus_read(0, r); chk(r, 8'h00, "break byte = 00");
        bus_write(3, 8'h03);                                   // release break
        #(BIT_NS * 3);
        bus_write(0, 8'h5A);                                   // normal byte works afterwards
        wait_lsr(8'h01, 8'h01, r); chk(r & 8'h9E, 8'h00, "clean after break");
        bus_read(0, r); chk(r, 8'h5A, "byte after break");
        end_test(8, "framing error and break");

        // T09: four bytes queued at once go out and come in back to back, in order, nothing lost
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        bus_write(0, 8'h11); bus_write(0, 8'h22); bus_write(0, 8'h33); bus_write(0, 8'h44);
        bus_read(5, r); chk(r & 8'h20, 8'h00, "THRE = 0 while queued");
        #(BIT_NS * 41);                                        // 4 frames = 40 bit times, 1 spare
        bus_read(5, r); chk(r & 8'h9F, 8'h01, "DR, no errors");
        bus_read(0, r); chk(r, 8'h11, "byte 1");
        bus_read(0, r); chk(r, 8'h22, "byte 2");
        bus_read(0, r); chk(r, 8'h33, "byte 3");
        bus_read(0, r); chk(r, 8'h44, "byte 4");
        bus_read(5, r); chk(r & 8'h01, 8'h00, "FIFO empty");
        end_test(9, "back-to-back bytes");

        // T10: send 17 bytes without reading. FIFO holds 16, the 17th is lost and OE is set.
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        for (i = 0; i < 17; i = i + 1) begin bus_write(0, 8'h40 + i); #(BIT_NS * 11); end
        #(BIT_NS * 2);
        bus_read(5, r); chk(r & 8'h9F, 8'h03, "OE + DR");
        for (i = 0; i < 16; i = i + 1) begin bus_read(0, r); chk(r, 8'h40 + i, "FIFO order"); end
        bus_read(5, r); chk(r & 8'h9F, 8'h00, "empty, OE cleared");
        end_test(10, "FIFO full and overrun");

        // X1 (extra): MCR loopback and modem status
        start_test(""); do_reset;
        init_uart(8'h03, 8'h07);
        bus_write(4, 8'h10);                                   // loopback on
        bus_write(0, 8'h77);
        #(BIT_NS * 3); chk({7'b0, sout}, 8'h01, "pin idle in loopback");
        wait_lsr(8'h01, 8'h01, r);
        bus_read(0, r); chk(r, 8'h77, "loopback byte");
        bus_write(4, 8'h12);                                   // loopback + RTS -> CTS
        bus_read(6, r); chk(r, 8'h11, "MSR CTS + DCTS");
        bus_read(6, r); chk(r, 8'h10, "MSR delta cleared");
        end_test(11, "EXTRA (not in T01-T10): loopback + MSR");

        if (errors == 0) $display("ALL TESTS PASSED (T01-T10)");
        else $display("FAILED: %0d errors", errors);
        $finish;
    end

    initial begin #20_000_000; $display("TIMEOUT"); $finish; end
endmodule
