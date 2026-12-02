//=============================================================================
// Module: seg7_display
// Description: 4-digit multiplexed 7-segment driver for the Basys-3.
//              Shows a 10-bit value (0..999) in decimal, or 12 bits in hex.
//              Digit 3 (leftmost) shows a mode letter given by the caller.
//=============================================================================

`timescale 1ns / 1ps

module seg7_display (
    input  wire        clk,
    input  wire        rst,
    input  wire [11:0] val,        // decimal mode uses val[9:0] (0..999)
    input  wire        hex_mode,
    input  wire [6:0]  letter,     // raw segments for digit 3 (active low)
    output reg  [6:0]  seg,        // cathodes CA..CG, active low
    output reg  [3:0]  an          // anodes, active low
);

    reg [16:0] refresh_counter;
    always @(posedge clk) begin
        if (rst) refresh_counter <= 17'd0;
        else     refresh_counter <= refresh_counter + 1'b1;
    end
    wire [1:0] active_digit = refresh_counter[16:15];

    // double dabble, 10-bit binary -> 3 BCD digits
    reg [3:0] h, t, o;
    integer i;
    always @(*) begin
        h = 4'd0; t = 4'd0; o = 4'd0;
        for (i = 9; i >= 0; i = i - 1) begin
            if (h >= 4'd5) h = h + 4'd3;
            if (t >= 4'd5) t = t + 4'd3;
            if (o >= 4'd5) o = o + 4'd3;
            h = {h[2:0], t[3]};
            t = {t[2:0], o[3]};
            o = {o[2:0], val[i]};
        end
    end

    wire [3:0] d0 = hex_mode ? val[3:0]  : o;
    wire [3:0] d1 = hex_mode ? val[7:4]  : t;
    wire [3:0] d2 = hex_mode ? val[11:8] : h;

    function [6:0] dec7;
        input [3:0] v;
        begin
            case (v)
                4'h0: dec7 = 7'b1000000; 4'h1: dec7 = 7'b1111001;
                4'h2: dec7 = 7'b0100100; 4'h3: dec7 = 7'b0110000;
                4'h4: dec7 = 7'b0011001; 4'h5: dec7 = 7'b0010010;
                4'h6: dec7 = 7'b0000010; 4'h7: dec7 = 7'b1111000;
                4'h8: dec7 = 7'b0000000; 4'h9: dec7 = 7'b0010000;
                4'hA: dec7 = 7'b0001000; 4'hB: dec7 = 7'b0000011;
                4'hC: dec7 = 7'b1000110; 4'hD: dec7 = 7'b0100001;
                4'hE: dec7 = 7'b0000110; default: dec7 = 7'b0001110;
            endcase
        end
    endfunction

    always @(*) begin
        case (active_digit)
            2'b00:   begin an = 4'b1110; seg = dec7(d0); end
            2'b01:   begin an = 4'b1101; seg = dec7(d1); end
            2'b10:   begin an = 4'b1011; seg = dec7(d2); end
            default: begin an = 4'b0111; seg = letter;   end
        endcase
    end

endmodule
