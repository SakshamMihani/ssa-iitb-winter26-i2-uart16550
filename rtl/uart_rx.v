// Step 6: receiver. Watches "sin", finds the start bit, samples every bit in the middle, rebuilds the byte.
// Outputs data + a 1-clock "valid" pulse at the end of each frame. perr/ferr/brk are valid with it.
//   perr = parity error, ferr = framing error (stop bit was 0), brk = break (whole frame was 0)
module uart_rx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,
    input  wire       sin,
    input  wire [1:0] wls,
    input  wire       pen,
    input  wire       eps,
    input  wire       sp,
    output reg  [7:0] data,
    output reg        valid,
    output reg        perr,
    output reg        ferr,
    output reg        brk
);
    localparam IDLE = 3'd0, START = 3'd1, DATA = 3'd2, PAR = 3'd3, STOP = 3'd4, WAITHI = 3'd5;

    reg [2:0] state;
    reg [3:0] cnt;
    reg [2:0] bidx;
    reg [7:0] rsh;
    reg       allz, perr_r;
    (* ASYNC_REG = "TRUE" *) reg sin_m, sin_s;   // 2-flop synchronizer

    wire [2:0] last    = {1'b0, wls} + 3'd4;
    wire [7:0] aligned = rsh >> (2'd3 - wls);                 // data moved to bit 0 upward
    wire       exp_par = sp ? ~eps : (eps ? ^aligned : ~^aligned);

    always @(posedge clk) begin
        sin_m <= sin;
        sin_s <= sin_m;
        valid <= 1'b0; perr <= 1'b0; ferr <= 1'b0; brk <= 1'b0;
        if (rst) begin
            state <= IDLE; cnt <= 4'd0; bidx <= 3'd0; rsh <= 8'd0; allz <= 1'b0;
            perr_r <= 1'b0; sin_m <= 1'b1; sin_s <= 1'b1; data <= 8'd0;
        end else begin
            case (state)
                IDLE: if (!sin_s) begin state <= START; cnt <= 4'd0; end
                START: if (tick16) begin                      // re-check start bit at its middle
                    if (cnt == 4'd7) begin
                        cnt <= 4'd0;
                        if (!sin_s) begin state <= DATA; bidx <= 3'd0; allz <= 1'b1; perr_r <= 1'b0; end
                        else state <= IDLE;                   // glitch, not a real start bit
                    end else cnt <= cnt + 4'd1;
                end
                DATA: if (tick16) begin
                    if (cnt == 4'd15) begin
                        cnt  <= 4'd0;
                        rsh  <= {sin_s, rsh[7:1]};
                        allz <= allz & ~sin_s;
                        if (bidx == last) state <= pen ? PAR : STOP;
                        else bidx <= bidx + 3'd1;
                    end else cnt <= cnt + 4'd1;
                end
                PAR: if (tick16) begin
                    if (cnt == 4'd15) begin
                        cnt    <= 4'd0;
                        perr_r <= (sin_s != exp_par);
                        allz   <= allz & ~sin_s;
                        state  <= STOP;
                    end else cnt <= cnt + 4'd1;
                end
                STOP: if (tick16) begin
                    if (cnt == 4'd15) begin
                        cnt   <= 4'd0;
                        data  <= aligned;
                        valid <= 1'b1;
                        perr  <= perr_r;
                        ferr  <= ~sin_s;
                        brk   <= allz & ~sin_s;
                        state <= sin_s ? IDLE : WAITHI;
                    end else cnt <= cnt + 4'd1;
                end
                WAITHI: if (sin_s) state <= IDLE;             // wait for line to go high after break/error
                default: state <= IDLE;
            endcase
        end
    end
endmodule
