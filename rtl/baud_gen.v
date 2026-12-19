// Step 4: baud generator. Makes a 1-clock pulse (tick16) every <divisor> clocks.
// tick16 runs at 16x the baud rate:  divisor = f_clk / (16 * baud)
module baud_gen (
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] divisor,   // DLM:DLL. 0 = stopped
    output reg         tick16
);
    reg [15:0] cnt;
    always @(posedge clk) begin
        if (rst) begin
            cnt    <= 16'd0;
            tick16 <= 1'b0;
        end else begin
            tick16 <= 1'b0;
            if (divisor == 16'd0)
                cnt <= 16'd0;
            else if (cnt >= divisor - 16'd1) begin
                cnt    <= 16'd0;
                tick16 <= 1'b1;
            end else
                cnt <= cnt + 16'd1;
        end
    end
endmodule
