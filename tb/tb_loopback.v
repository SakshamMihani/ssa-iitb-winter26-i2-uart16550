`timescale 1ns/1ps
// TX output wired straight into RX input. Sends bytes in several formats and checks what arrives.
module tb_loopback;
    reg clk = 0, rst = 1;
    reg [15:0] divisor = 16'd2;
    wire tick16, sout, busy;
    reg start = 0; reg [7:0] tdata = 0; reg [1:0] wls = 2'd3;
    reg stb = 0, pen = 0, eps = 0, sp = 0, bc = 0, rx_eps = 0;
    wire [7:0] rdata; wire valid, perr, ferr, brk;
    integer errors = 0;

    baud_gen bg (.clk(clk), .rst(rst), .divisor(divisor), .tick16(tick16));
    uart_tx  tx (.clk(clk), .rst(rst), .tick16(tick16), .start(start), .data(tdata), .wls(wls),
                 .stb(stb), .pen(pen), .eps(eps), .sp(sp), .bc(bc), .sout(sout), .busy(busy));
    uart_rx  rx (.clk(clk), .rst(rst), .tick16(tick16), .sin(sout), .wls(wls),
                 .pen(pen), .eps(rx_eps), .sp(sp), .data(rdata), .valid(valid),
                 .perr(perr), .ferr(ferr), .brk(brk));
    always #5 clk = ~clk;

    reg got = 0; reg [7:0] g_data; reg g_perr, g_ferr, g_brk;
    always @(posedge clk) if (valid) begin
        got <= 1; g_data <= rdata; g_perr <= perr; g_ferr <= ferr; g_brk <= brk;
    end

    task wait_rx;
        integer t;
        begin t = 0; while (!got && t < 20000) begin @(posedge clk); t = t + 1; end end
    endtask

    task send_check(input [7:0] d, input [7:0] exp_d, input e_perr, input e_ferr, input e_brk, input integer id);
        begin
            got = 0; tdata = d;
            @(posedge clk); start = 1; @(posedge clk); start = 0;
            wait_rx;
            wait (!busy);
            repeat (40) @(posedge clk);
            if (!got) begin errors = errors + 1; $display("FAIL L%0d: nothing received", id); end
            else if (g_data !== exp_d || g_perr !== e_perr || g_ferr !== e_ferr || g_brk !== e_brk) begin
                errors = errors + 1;
                $display("FAIL L%0d: data %h (exp %h) perr %b ferr %b brk %b", id, g_data, exp_d, g_perr, g_ferr, g_brk);
            end else $display("L%0d ok: data %h perr %b ferr %b brk %b", id, g_data, g_perr, g_ferr, g_brk);
        end
    endtask

    task cfg(input [1:0] w, input s, input p, input e, input st, input rxe);
        begin wls = w; stb = s; pen = p; eps = e; sp = st; rx_eps = rxe; repeat (4) @(posedge clk); end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst = 0; repeat (4) @(posedge clk);

        cfg(2'd3, 0, 0, 0, 0, 0); send_check(8'hA5, 8'hA5, 0, 0, 0, 1);   // 8N1
        cfg(2'd3, 0, 1, 1, 0, 1); send_check(8'h3C, 8'h3C, 0, 0, 0, 2);   // 8E1
        cfg(2'd3, 0, 1, 0, 0, 0); send_check(8'hFF, 8'hFF, 0, 0, 0, 3);   // 8O1
        cfg(2'd2, 0, 1, 1, 0, 1); send_check(8'h55, 8'h55, 0, 0, 0, 4);   // 7E1
        cfg(2'd0, 1, 0, 0, 0, 0); send_check(8'h15, 8'h15, 0, 0, 0, 5);   // 5N2
        cfg(2'd3, 0, 1, 0, 1, 0); send_check(8'h00, 8'h00, 0, 0, 0, 6);   // 8 + stick parity
        cfg(2'd3, 0, 1, 1, 0, 0); send_check(8'h5A, 8'h5A, 1, 0, 0, 7);   // parity mismatch -> perr

        // break: TX holds line low; RX must flag break + framing error, then recover
        cfg(2'd3, 0, 0, 0, 0, 0);
        got = 0; bc = 1; wait_rx; repeat (20) @(posedge clk);
        if (!(got && g_brk && g_ferr && g_data === 8'h00)) begin
            errors = errors + 1; $display("FAIL L8: break not detected (got=%b brk=%b ferr=%b)", got, g_brk, g_ferr);
        end else $display("L8 ok: break detected");
        bc = 0; repeat (200) @(posedge clk);
        send_check(8'h5A, 8'h5A, 0, 0, 0, 9);                              // works again after break

        if (errors == 0) $display("LOOPBACK: PASS"); else $display("LOOPBACK: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
