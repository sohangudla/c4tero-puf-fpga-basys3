//=============================================================================
// Module: debounce
// Description: Synchroniser + debouncer for a push button. Outputs a single
//              clock pulse on the press (rising edge of the stable level).
//=============================================================================

`timescale 1ns / 1ps

module debounce #(
    parameter integer STABLE_CYC = 1000000     // 10 ms @ 100 MHz
)(
    input  wire clk,
    input  wire rst,
    input  wire btn,
    output reg  pressed
);

    (* ASYNC_REG = "TRUE" *) reg s1 = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg s2 = 1'b0;
    reg        level;
    reg [23:0] cnt;

    always @(posedge clk) begin
        s1 <= btn;
        s2 <= s1;
        if (rst) begin
            level   <= 1'b0;
            cnt     <= 24'd0;
            pressed <= 1'b0;
        end else begin
            pressed <= 1'b0;
            if (s2 == level)
                cnt <= 24'd0;
            else if (cnt >= STABLE_CYC - 1) begin
                cnt     <= 24'd0;
                level   <= s2;
                pressed <= s2;
            end else
                cnt <= cnt + 1'b1;
        end
    end

endmodule
