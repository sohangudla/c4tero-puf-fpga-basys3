//=============================================================================
// Module: tmv11
// Description: Temporal Majority Voting on 11 readings (TMV11)
// Reference: "C4TERO PUF", IEEE TCSI 2025 (Section III-B / IV)
// Resource Cost: ~6 LUTs, 10 FFs
//=============================================================================

`timescale 1ns / 1ps

module tmv11 (
    input  wire clk,
    input  wire rst,
    input  wire start,          // Start a new 11-reading voting cycle
    input  wire sample_valid,   // Pulse indicating a new sample bit is valid
    input  wire sample_bit,     // Raw PUF bit sampled from current evaluation
    output reg  voted_bit,      // Filtered majority response bit (1 if >= 6 ones)
    output reg  done            // High when 11 samples have been collected and voted
);

    reg [3:0] sample_count;     // Counts 0 to 11
    reg [3:0] ones_count;       // Counts 1s (0 to 11)

    always @(posedge clk) begin
        if (rst || start) begin
            sample_count <= 4'd0;
            ones_count   <= 4'd0;
            voted_bit    <= 1'b0;
            done         <= 1'b0;
        end else if (!done && sample_valid) begin
            if (sample_count == 4'd10) begin
                // 11th sample arriving (indices 0..10)
                if ((ones_count + sample_bit) >= 4'd6)
                    voted_bit <= 1'b1;
                else
                    voted_bit <= 1'b0;
                done <= 1'b1;
                sample_count <= 4'd11;
            end else begin
                sample_count <= sample_count + 1'b1;
                if (sample_bit)
                    ones_count <= ones_count + 1'b1;
            end
        end
    end

endmodule
