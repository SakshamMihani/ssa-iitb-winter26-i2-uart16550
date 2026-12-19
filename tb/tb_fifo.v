`timescale 1ns/1ps
module tb_fifo;
    reg clk = 0, rst = 1, clr = 0, wr_en = 0, rd_en = 0;
    reg [7:0] din = 0;
    wire [7:0] dout; wire full, empty, overflow; wire [4:0] count;
    integer errors = 0, i;
    uart_fifo dut (.clk(clk), .rst(rst), .clr(clr), .wr_en(wr_en), .rd_en(rd_en), .din(din),
                   .dout(dout), .full(full), .empty(empty), .count(count), .overflow(overflow));
    always #5 clk = ~clk;

    task push(input [7:0] v); begin din = v; wr_en = 1; @(posedge clk); #1 wr_en = 0; end endtask
    task pop_check(input [7:0] v);
        begin
            if (dout !== v) begin errors = errors + 1; $display("FAIL: popped %h expected %h", dout, v); end
            rd_en = 1; @(posedge clk); #1 rd_en = 0;
        end
    endtask

    initial begin
        repeat (3) @(posedge clk); #1 rst = 0;
        if (!empty || full || count != 0) begin errors = errors + 1; $display("FAIL: not empty after reset"); end

        for (i = 0; i < 16; i = i + 1) push(8'h10 + i);
        if (!full || count != 16) begin errors = errors + 1; $display("FAIL: not full after 16 writes (count=%0d)", count); end

        wr_en = 1; din = 8'hEE; @(posedge clk); #1;                     // 17th write must be refused
        if (!overflow) begin errors = errors + 1; $display("FAIL: no overflow pulse"); end
        wr_en = 0; @(posedge clk); #1;
        if (count != 16) begin errors = errors + 1; $display("FAIL: count changed on overflow"); end

        for (i = 0; i < 16; i = i + 1) pop_check(8'h10 + i);              // original 16 bytes, in order
        if (!empty || count != 0) begin errors = errors + 1; $display("FAIL: not empty after 16 reads"); end

        rd_en = 1; @(posedge clk); #1 rd_en = 0;                           // read when empty: ignored
        if (count != 0) begin errors = errors + 1; $display("FAIL: underflow changed count"); end

        push(8'hA1); push(8'hA2); push(8'hA3);                             // flush
        clr = 1; @(posedge clk); #1 clr = 0;
        if (!empty) begin errors = errors + 1; $display("FAIL: clr did not empty FIFO"); end

        if (errors == 0) $display("FIFO: PASS"); else $display("FIFO: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
