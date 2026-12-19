`timescale 1ns/1ps
module tb_baud_gen;
    reg clk = 0, rst = 1;
    reg [15:0] divisor = 16'd4;
    wire tick16;
    integer errors = 0, cyc = 0;
    baud_gen dut (.clk(clk), .rst(rst), .divisor(divisor), .tick16(tick16));
    always #5 clk = ~clk;
    always @(posedge clk) cyc <= cyc + 1;

    task check_div(input [15:0] d);
        integer first, second, i;
        begin
            divisor = d; rst = 1; repeat (3) @(posedge clk); rst = 0;
            @(posedge tick16); first = cyc;
            for (i = 0; i < 5; i = i + 1) begin
                @(posedge tick16); second = cyc;
                if (second - first != d) begin
                    errors = errors + 1;
                    $display("FAIL: divisor=%0d, ticks %0d clocks apart", d, second - first);
                end
                first = second;
            end
        end
    endtask

    initial begin
        check_div(2); check_div(3); check_div(4); check_div(7); check_div(100);
        divisor = 0; rst = 1; repeat (3) @(posedge clk); rst = 0;
        repeat (50) @(posedge clk);
        if (tick16) begin errors = errors + 1; $display("FAIL: tick with divisor 0"); end
        if (errors == 0) $display("BAUD_GEN: PASS"); else $display("BAUD_GEN: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
