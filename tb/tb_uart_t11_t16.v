`timescale 1ns/1ps
// Week 3 tests on the full uart_top.
//  T11 RX trigger levels 1/4/8/14   T12 FIFO reset   T13 IIR priority codes
//  T14 interrupt clearing           T15 loopback     T16 random stress (10,000 bytes)
module tb_uart_t11_t16;
    localparam DIV    = 1;                     // fastest baud divisor
    localparam BIT_NS = DIV * 16 * 10;         // one serial bit (clock = 10 ns)
    localparam NBYTES = 10000;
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
            repeat (4) @(posedge clk);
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


    integer f1, f2, n, lvl, sent, got, gap, seed, bad;
    reg [7:0] exp_q [0:15];
    reg [7:0] b, s;

    // send n bytes and wait until all have arrived
    task send_bytes(input integer cnt, input [7:0] first);
        integer k;
        begin
            for (k = 0; k < cnt; k = k + 1) begin
                bus_write(0, first + k);
                #(BIT_NS * 13);
            end
        end
    endtask

    task result(input integer id, input [255:0] title);
        begin
            if (t_err == 0) begin $display("T%0d PASS  %0s", id, title); $fdisplay(f1, "T%0d PASS  %0s", id, title); end
            else begin
                $display("T%0d FAIL  %0s (%0d errors)", id, title, t_err);
                $fdisplay(f1, "T%0d FAIL  %0s (%0d errors)", id, title, t_err);
                errors = errors + t_err;
            end
            t_err = 0;
        end
    endtask

    initial begin
        f1 = $fopen("T11_T15.log", "w");
        f2 = $fopen("T16_random.log", "w");
        repeat (3) @(posedge clk);

        // T11: RX data interrupt starts exactly at the trigger level
        do_reset;
        for (i = 0; i < 4; i = i + 1) begin
            lvl = (i == 0) ? 1 : (i == 1) ? 4 : (i == 2) ? 8 : 14;
            init_uart(8'h03, {i[1:0], 6'b000111});   // trigger level, FIFOs on and cleared
            bus_write(1, 8'h01);                     // enable RX data interrupt
            if (lvl > 1) send_bytes(lvl - 1, 8'h20);
            chk({7'b0, intr}, 8'h00, "below level");
            send_bytes(1, 8'h60);
            chk({7'b0, intr}, 8'h01, "at level");
            bus_read(2, r); chk(r, 8'hC4, "IIR RDA");
            bus_read(0, r);
            chk({7'b0, intr}, 8'h00, "cleared by read");
            bus_write(1, 8'h00);
        end
        result(11, "RX trigger levels 1/4/8/14");

        // T12: FIFO reset bits in FCR
        do_reset; init_uart(8'h03, 8'h07);
        send_bytes(5, 8'h30);
        bus_read(5, r); chk(r & 8'h01, 8'h01, "DR before reset");
        bus_write(2, 8'h03);                         // clear RX FIFO
        bus_read(5, r); chk(r & 8'h01, 8'h00, "RX FIFO cleared");
        for (i = 0; i < 6; i = i + 1) bus_write(0, 8'h50 + i);
        bus_write(2, 8'h05);                         // clear TX FIFO
        bus_read(5, r); chk(r & 8'h20, 8'h20, "TX FIFO cleared");
        #(BIT_NS * 15);                              // byte already in the shifter still finishes
        bus_read(0, r); chk(r, 8'h50, "in-flight byte");
        bus_read(5, r); chk(r & 8'h01, 8'h00, "nothing else sent");
        result(12, "FIFO reset");

        // T13: IIR codes in priority order: 06 > 04 > 02 > 00, none = 01
        do_reset; init_uart(8'h03, 8'h07);
        bus_read(2, r); chk(r, 8'hC1, "none");
        for (i = 0; i < 17; i = i + 1) begin bus_write(0, i[7:0]); #(BIT_NS * 13); end   // 17th = overrun
        bus_write(4, 8'h10); bus_write(4, 8'h12);    // loopback: RTS drives CTS, so modem status changes
        bus_write(1, 8'h0F);                         // enable all four interrupts
        bus_read(2, r); chk(r, 8'hC6, "line status first");
        bus_read(5, s);
        bus_read(2, r); chk(r, 8'hC4, "then RX data");
        for (i = 0; i < 16; i = i + 1) bus_read(0, r);
        bus_read(2, r); chk(r, 8'hC2, "then THR empty");
        bus_read(2, r); chk(r, 8'hC0, "then modem status");
        bus_read(6, r);
        bus_read(2, r); chk(r, 8'hC1, "none left");
        chk({7'b0, intr}, 8'h00, "INTR low");
        result(13, "IIR priority codes");

        // T14: each interrupt is cleared by the right action
        do_reset; init_uart(8'h03, 8'h07);
        bus_write(1, 8'h02);                         // THRE, enabled while empty
        chk({7'b0, intr}, 8'h01, "THRE raised");
        bus_read(2, r); chk(r, 8'hC2, "IIR THRE");
        chk({7'b0, intr}, 8'h00, "THRE cleared by IIR read");
        bus_write(1, 8'h00); bus_write(1, 8'h02);
        bus_write(0, 8'hAA);
        chk({7'b0, intr}, 8'h00, "THRE cleared by THR write");
        #(BIT_NS * 15); bus_read(0, r);
        bus_write(1, 8'h04);                         // line status
        bus_write(3, 8'h43); #(BIT_NS * 15); bus_write(3, 8'h03); #(BIT_NS * 3);
        chk({7'b0, intr}, 8'h01, "LS raised by break");
        bus_read(5, r);
        chk({7'b0, intr}, 8'h00, "LS cleared by LSR read");
        bus_read(0, r);
        bus_write(1, 8'h01);                         // RX data
        send_bytes(1, 8'h99);
        chk({7'b0, intr}, 8'h01, "RDA raised");
        bus_read(0, r);
        chk({7'b0, intr}, 8'h00, "RDA cleared by RBR read");
        bus_write(1, 8'h00); bus_write(4, 8'h10); bus_read(6, r);
        bus_write(1, 8'h08); bus_write(4, 8'h12);    // modem status
        @(negedge clk); @(negedge clk);
        chk({7'b0, intr}, 8'h01, "MS raised");
        bus_read(6, r);
        chk({7'b0, intr}, 8'h00, "MS cleared by MSR read");
        result(14, "interrupt clearing");

        // T15: loopback. TX pin stays high, outside RX pin ignored, modem lines looped back
        do_reset; init_uart(8'h03, 8'h07);
        bus_write(4, 8'h10);
        man_en = 1; man_sin = 0;                     // hold outside RX pin low
        for (i = 0; i < 8; i = i + 1) begin
            b = 8'hC3 ^ (i * 37);
            bus_write(0, b);
            #(BIT_NS * 5); chk({7'b0, sout}, 8'h01, "TX pin idle");
            #(BIT_NS * 8);
            bus_read(5, r); chk(r & 8'h9F, 8'h01, "DR, no errors");
            bus_read(0, r); chk(r, b, "loop byte");
        end
        bus_read(6, r);
        bus_write(4, 8'h1F); @(negedge clk); @(negedge clk);
        bus_read(6, r); chk(r & 8'hF0, 8'hF0, "modem loop");
        man_en = 0; man_sin = 1;
        result(15, "loopback mode");
        $fclose(f1);

        // T16: random bytes with random gaps, TX pin wired to RX pin
        do_reset; init_uart(8'h03, 8'h07);
        sent = 0; got = 0; gap = 0; bad = 0; seed = 32'h1234ABCD; n = 0;
        $fdisplay(f2, "T16 random stress: %0d bytes, random gaps, seed 1234ABCD, 8N1", NBYTES);
        while (got < NBYTES && n < 5000000) begin
            n = n + 1;
            bus_read(5, s);
            if (s & 8'h9E) begin bad = bad + 1; $fdisplay(f2, "LSR error %h after byte %0d", s, got); end
            if (s[0]) begin
                bus_read(0, r);
                if (r !== exp_q[got % 16]) begin
                    bad = bad + 1;
                    $fdisplay(f2, "byte %0d: expected %h got %h", got, exp_q[got % 16], r);
                end
                got = got + 1;
                if (got % 1000 == 0) $fdisplay(f2, "%0d bytes received, %0d errors", got, bad);
            end
            if (gap > 0) gap = gap - 1;
            else if (sent < NBYTES && (sent - got) < 16) begin
                b = $random(seed);
                exp_q[sent % 16] = b;
                bus_write(0, b);
                sent = sent + 1;
                // mostly short gaps (bursts), sometimes a long idle line
                gap = ({$random(seed)} % 4 == 0) ? ({$random(seed)} % 400) : ({$random(seed)} % 4);
            end
        end
        #(BIT_NS * 20);
        bus_read(5, s); if (s !== 8'h60) begin bad = bad + 1; $fdisplay(f2, "final LSR %h", s); end
        if (got != NBYTES) bad = bad + 1;
        $fdisplay(f2, "sent %0d, received %0d, errors %0d", sent, got, bad);
        $fdisplay(f2, "%0s", (bad == 0) ? "T16 PASS" : "T16 FAIL");
        $fclose(f2);
        $display("T16 %0s  sent %0d, received %0d, errors %0d", (bad == 0) ? "PASS" : "FAIL", sent, got, bad);
        errors = errors + bad;
        if (errors == 0) $display("ALL TESTS PASSED (T11-T16)");
        else $display("FAILED: %0d errors", errors);
        $finish;
    end

    initial begin #200_000_000; $display("TIMEOUT"); $finish; end
endmodule
