//=============================================================================
// Module: uart_rx
// Description: Standard 8-N-1 UART Receiver with oversampling and deglitch
// Default: 115200 Baud @ 100 MHz Clock (Clocks per bit = 868)
//=============================================================================

`timescale 1ns / 1ps

module uart_rx #(
    parameter CLKS_PER_BIT = 868
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       rx_serial,
    output reg        rx_dv,
    output reg  [7:0] rx_byte
);

    localparam IDLE       = 3'b000;
    localparam START_BIT  = 3'b001;
    localparam DATA_BITS  = 3'b010;
    localparam STOP_BIT   = 3'b011;
    localparam CLEANUP    = 3'b100;

    reg [2:0]  state;
    reg [15:0] clk_count;
    reg [2:0]  bit_index;
    reg [7:0]  rx_byte_reg;

    // 2-stage synchronizer for input
    reg rx_sync_1, rx_sync_2;
    always @(posedge clk) begin
        rx_sync_1 <= rx_serial;
        rx_sync_2 <= rx_sync_1;
    end

    always @(posedge clk) begin
        if (rst) begin
            state       <= IDLE;
            rx_dv       <= 1'b0;
            rx_byte     <= 8'd0;
            clk_count   <= 16'd0;
            bit_index   <= 3'd0;
            rx_byte_reg <= 8'd0;
        end else begin
            case (state)
                IDLE: begin
                    rx_dv     <= 1'b0;
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;

                    if (rx_sync_2 == 1'b0) begin // Falling edge detection
                        state <= START_BIT;
                    end
                end

                START_BIT: begin
                    // Sample at the middle of the start bit
                    if (clk_count == (CLKS_PER_BIT - 1) / 2) begin
                        if (rx_sync_2 == 1'b0) begin
                            clk_count <= 16'd0;
                            state     <= DATA_BITS;
                        end else begin
                            state     <= IDLE; // False alarm glitch
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                DATA_BITS: begin
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        clk_count <= 16'd0;
                        rx_byte_reg[bit_index] <= rx_sync_2;

                        if (bit_index < 3'd7) begin
                            bit_index <= bit_index + 1'b1;
                        end else begin
                            bit_index <= 3'd0;
                            state     <= STOP_BIT;
                        end
                    end
                end

                STOP_BIT: begin
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        rx_dv     <= 1'b1;
                        rx_byte   <= rx_byte_reg;
                        clk_count <= 16'd0;
                        state     <= CLEANUP;
                    end
                end

                CLEANUP: begin
                    rx_dv <= 1'b0;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
