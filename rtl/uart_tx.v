// Step 5: transmitter. Frame = start(0) + 5..8 data bits (LSB first) + optional parity + stop bit(s).
// wls: 00=5 bits, 01=6, 10=7, 11=8      stb: 0=1 stop bit, 1=2 stop bits (1.5 for 5-bit)
// pen: parity enable   eps: even parity select   sp: stick parity   bc: force break (line low)
module uart_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,
    input  wire       start,      // 1-clock pulse: send "data" (ignored if busy)
    input  wire [7:0] data,
    input  wire [1:0] wls,
    input  wire       stb,
    input  wire       pen,
    input  wire       eps,
    input  wire       sp,
    input  wire       bc,
    output wire       sout,
    output wire       busy
);
    localparam IDLE = 3'd0, WAIT = 3'd1, START = 3'd2, DATA = 3'd3, PAR = 3'd4, STOP = 3'd5;

    reg [2:0] state;
    reg [4:0] tcnt;     // counts ticks inside one bit (16 per bit)
    reg [2:0] bidx;     // which data bit is being sent
    reg [7:0] sh;       // shift register
    reg [7:0] dl;       // latched (masked) data, used for parity
    reg       line;

    wire [7:0] mask = (wls == 2'd0) ? 8'h1F : (wls == 2'd1) ? 8'h3F :
                      (wls == 2'd2) ? 8'h7F : 8'hFF;
    wire [2:0] last = {1'b0, wls} + 3'd4;                 // index of last data bit
    wire       pbit = sp ? ~eps : (eps ? ^dl : ~^dl);     // parity bit value
    wire [4:0] stop_last = stb ? ((wls == 2'd0) ? 5'd23 : 5'd31) : 5'd15;

    assign sout = bc ? 1'b0 : line;
    assign busy = (state != IDLE);

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE; line <= 1'b1; tcnt <= 5'd0; bidx <= 3'd0; sh <= 8'd0; dl <= 8'd0;
        end else begin
            case (state)
                IDLE: begin
                    line <= 1'b1;
                    if (start) begin
                        dl    <= data & mask;
                        sh    <= data & mask;
                        state <= WAIT;
                    end
                end
                WAIT: if (tick16) begin           // line the frame up with a tick
                    line <= 1'b0; tcnt <= 5'd0; state <= START;
                end
                START: if (tick16) begin
                    if (tcnt == 5'd15) begin
                        tcnt <= 5'd0; line <= sh[0]; sh <= {1'b0, sh[7:1]};
                        bidx <= 3'd0; state <= DATA;
                    end else tcnt <= tcnt + 5'd1;
                end
                DATA: if (tick16) begin
                    if (tcnt == 5'd15) begin
                        tcnt <= 5'd0;
                        if (bidx == last) begin
                            if (pen) begin line <= pbit; state <= PAR;  end
                            else     begin line <= 1'b1; state <= STOP; end
                        end else begin
                            line <= sh[0]; sh <= {1'b0, sh[7:1]}; bidx <= bidx + 3'd1;
                        end
                    end else tcnt <= tcnt + 5'd1;
                end
                PAR: if (tick16) begin
                    if (tcnt == 5'd15) begin
                        tcnt <= 5'd0; line <= 1'b1; state <= STOP;
                    end else tcnt <= tcnt + 5'd1;
                end
                STOP: if (tick16) begin
                    if (tcnt == stop_last) begin
                        tcnt <= 5'd0; state <= IDLE;
                    end else tcnt <= tcnt + 5'd1;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
