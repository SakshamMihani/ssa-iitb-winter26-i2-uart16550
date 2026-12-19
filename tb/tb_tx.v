`timescale 1ns/1ps
module tb_tx;
    reg clk = 0, rst = 1;
    reg [15:0] divisor = 16'd2;          // bit time = 16*2 clocks = 320 ns
    wire tick16, sout, busy;
    reg start = 0; reg [7:0] data = 0; reg [1:0] wls = 2'd3;
    reg stb = 0, pen = 0, eps = 0, sp = 0, bc = 0;
    integer errors = 0;
    localparam BIT_NS = 320;

    baud_gen bg (.clk(clk), .rst(rst), .divisor(divisor), .tick16(tick16));
    uart_tx dut (.clk(clk), .rst(rst), .tick16(tick16), .start(start), .data(data), .wls(wls),
                 .stb(stb), .pen(pen), .eps(eps), .sp(sp), .bc(bc), .sout(sout), .busy(busy));
    always #5 clk = ~clk;

    // frame[0]=start bit, then data LSB first, then parity (if any), then stop
    task run(input [7:0] d, input [11:0] frame, input integer nb);
        integer i;
        begin
            data = d;
            @(posedge clk); start = 1; @(posedge clk); start = 0;
            @(negedge sout);
            #(BIT_NS/2);
            for (i = 0; i < nb; i = i + 1) begin
                if (sout !== frame[i]) begin
                    errors = errors + 1;
                    $display("FAIL: bit %0d expected %b got %b", i, frame[i], sout);
                end
                #(BIT_NS);
            end
            wait (!busy);
            repeat (5) @(posedge clk);
        end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst = 0; repeat (4) @(posedge clk);
        if (sout !== 1'b1) begin errors = errors + 1; $display("FAIL: line not idle-high"); end

        // 0x55, 8 data bits, no parity, 1 stop: 0 10101010 1
        wls = 2'd3; pen = 0;
        run(8'h55, 12'h2AA, 10);

        // 0x07, 8 data bits, even parity (3 ones -> parity bit 1), 1 stop: 0 11100000 1 1
        pen = 1; eps = 1;
        run(8'h07, 12'h60E, 11);

        // break: line forced low
        pen = 0; bc = 1; #(BIT_NS*3);
        if (sout !== 1'b0) begin errors = errors + 1; $display("FAIL: break not low"); end
        bc = 0; #(BIT_NS);
        if (sout !== 1'b1) begin errors = errors + 1; $display("FAIL: line not high after break"); end

        if (errors == 0) $display("TX: PASS"); else $display("TX: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
