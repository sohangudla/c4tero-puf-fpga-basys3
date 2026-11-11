//=============================================================================
// Module: seg7_display
// Description: Compact 4-digit 7-Segment Multiplexed Display Driver for Basys-3
// Optimized: Uses lightweight Double-Dabble BCD converter instead of dividers
//=============================================================================

`timescale 1ns / 1ps

module seg7_display (
    input  wire       clk,       // 100 MHz clock
    input  wire       rst,
    input  wire [7:0] val,       // 8-bit value (0..100 toggle count)
    input  wire       hex_mode,  // 0: Decimal display, 1: Hexadecimal display
    output reg  [6:0] seg,       // Segment cathodes (active low: CA..CG)
    output reg  [3:0] an         // Digit anodes (active low: AN3..AN0)
);

    // Refresh rate divider (~1 kHz refresh across 4 digits)
    reg [16:0] refresh_counter;
    always @(posedge clk) begin
        if (rst)
            refresh_counter <= 17'd0;
        else
            refresh_counter <= refresh_counter + 1'b1;
    end

    wire [1:0] active_digit = refresh_counter[16:15];

    // Compact Double-Dabble algorithm for binary (0..100) to BCD (hundreds, tens, ones)
    reg [3:0] bcd_hundreds;
    reg [3:0] bcd_tens;
    reg [3:0] bcd_ones;
    integer i;

    always @(*) begin
        bcd_hundreds = 4'd0;
        bcd_tens     = 4'd0;
        bcd_ones     = 4'd0;
        for (i = 7; i >= 0; i = i - 1) begin
            if (bcd_hundreds >= 4'd5) bcd_hundreds = bcd_hundreds + 4'd3;
            if (bcd_tens     >= 4'd5) bcd_tens     = bcd_tens + 4'd3;
            if (bcd_ones     >= 4'd5) bcd_ones     = bcd_ones + 4'd3;
            bcd_hundreds = {bcd_hundreds[2:0], bcd_tens[3]};
            bcd_tens     = {bcd_tens[2:0],     bcd_ones[3]};
            bcd_ones     = {bcd_ones[2:0],     val[i]};
        end
    end

    wire [3:0] d0 = hex_mode ? val[3:0] : bcd_ones;
    wire [3:0] d1 = hex_mode ? val[7:4] : bcd_tens;
    wire [3:0] d2 = hex_mode ? 4'd0     : bcd_hundreds;
    wire [3:0] d3 = 4'd0;

    reg [3:0] current_digit_val;

    always @(*) begin
        case (active_digit)
            2'b00: begin
                an = 4'b1110; // Digit 0 (rightmost)
                current_digit_val = d0;
            end
            2'b01: begin
                an = 4'b1101; // Digit 1
                current_digit_val = d1;
            end
            2'b10: begin
                an = 4'b1011; // Digit 2
                current_digit_val = d2;
            end
            2'b11: begin
                an = 4'b0111; // Digit 3 (leftmost)
                current_digit_val = d3;
            end
            default: begin
                an = 4'b1111;
                current_digit_val = 4'd0;
            end
        endcase
    end

    // 7-segment active-low cathode decoder
    always @(*) begin
        case (current_digit_val)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0000100;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            4'hF: seg = 7'b0001110;
            default: seg = 7'b1111111;
        endcase
    end

endmodule
