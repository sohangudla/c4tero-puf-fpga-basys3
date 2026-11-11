//=============================================================================
// Module: puf_controller
// Description: PUF Measurement Orchestrator, Timers, and Command Engine
// Reference: "C4TERO PUF", IEEE TCSI 2025 & Implementation Plan (Steps 6, 10, 11)
// Clock: 100 MHz (Basys-3 Onboard Oscillator)
//=============================================================================

`timescale 1ns / 1ps

module puf_controller (
    input  wire        clk,
    input  wire        rst,

    // UART Interface
    input  wire        rx_dv,
    input  wire [7:0]  rx_byte,
    output reg         tx_start,
    output reg  [7:0]  tx_byte,
    input  wire        tx_done,
    input  wire        tx_active,

    // C4TERO Array Control
    output reg         puf_en,
    output reg  [5:0]  challenge,
    output reg         bit_select,
    input  wire        puf_resp,
    output reg         conf_override,
    output reg  [2:0]  conf_manual,

    // Configuration RAM write port
    output reg         conf_we,
    output reg  [6:0]  conf_addr,
    output reg  [2:0]  conf_wdata,

    // TMV11 Interface
    output reg         tmv_start,
    output reg         tmv_sample_valid,
    output reg         tmv_sample_bit,
    input  wire        tmv_voted_bit,
    input  wire        tmv_done,

    // Status & 7-Segment live outputs
    output reg  [7:0]  toggle_count_out, // 0..100 count for live display demo
    output reg         busy
);

    // Timer Constants @ 100 MHz
    localparam COUNT_6MS   = 20'd600_000;  // 6.0 ms nominal waiting time
    localparam COUNT_01MS  = 20'd10_000;   // 0.1 ms short waiting time
    localparam COUNT_1US   = 20'd100;      // 1.0 us discharge time

    // FSM States
    localparam S_IDLE            = 4'd0;
    localparam S_DISCHARGE       = 4'd1;
    localparam S_ASSERT_EN       = 4'd2;
    localparam S_WAIT_SETTLE     = 4'd3;
    localparam S_SAMPLE_BIT      = 4'd4;
    localparam S_TX_RESULT       = 4'd5;
    localparam S_TOGGLE_LOOP     = 4'd6;
    localparam S_TMV_LOOP        = 4'd7;
    localparam S_CONF_WRITE_ADDR = 4'd8;
    localparam S_CONF_WRITE_DATA = 4'd9;

    reg [3:0]  state;
    reg [19:0] timer;
    reg [19:0] active_wait_target;
    reg        mode_short_wait;    // 0: 6ms, 1: 0.1ms

    reg [8:0]  loop_counter;       // For 100x toggle test or 500x sweep
    reg [8:0]  loop_target;
    reg [7:0]  accum_ones;

    reg [2:0]  cmd_mode;           // 0: single, 1: toggle100, 2: tmv11, 3: sweep500
    reg        sampled_bit_reg;
    reg [6:0]  pending_conf_addr;

    always @(posedge clk) begin
        if (rst) begin
            state              <= S_IDLE;
            timer              <= 20'd0;
            active_wait_target <= COUNT_6MS;
            mode_short_wait    <= 1'b0;
            puf_en             <= 1'b0;
            challenge          <= 6'd0;
            bit_select         <= 1'b0;
            conf_override      <= 1'b0;
            conf_manual        <= 3'd0;
            conf_we            <= 1'b0;
            conf_addr          <= 7'd0;
            conf_wdata         <= 3'd0;
            tmv_start          <= 1'b0;
            tmv_sample_valid   <= 1'b0;
            tmv_sample_bit     <= 1'b0;
            toggle_count_out   <= 8'd0;
            busy               <= 1'b0;
            tx_start           <= 1'b0;
            tx_byte            <= 8'd0;
            loop_counter       <= 9'd0;
            loop_target        <= 9'd0;
            accum_ones         <= 8'd0;
            cmd_mode           <= 3'd0;
            sampled_bit_reg    <= 1'b0;
            pending_conf_addr  <= 7'd0;
        end else begin
            // Default strobe resets
            tx_start         <= 1'b0;
            conf_we          <= 1'b0;
            tmv_start        <= 1'b0;
            tmv_sample_valid <= 1'b0;

            case (state)
                S_IDLE: begin
                    busy   <= 1'b0;
                    puf_en <= 1'b0;
                    timer  <= 20'd0;

                    if (rx_dv) begin
                        busy <= 1'b1;
                        // Protocol decode
                        if (rx_byte[7:6] == 2'b00) begin
                            // 0x00 .. 0x3F: Read Bit 1 of cell (challenge = rx_byte[5:0])
                            challenge          <= rx_byte[5:0];
                            bit_select         <= 1'b0;
                            cmd_mode           <= 3'd0; // Single read
                            active_wait_target <= mode_short_wait ? COUNT_01MS : COUNT_6MS;
                            state              <= S_DISCHARGE;
                        end else if (rx_byte[7:6] == 2'b01) begin
                            // 0x40 .. 0x7F: Read Bit 2 of cell (challenge = rx_byte[5:0])
                            challenge          <= rx_byte[5:0];
                            bit_select         <= 1'b1;
                            cmd_mode           <= 3'd0; // Single read
                            active_wait_target <= mode_short_wait ? COUNT_01MS : COUNT_6MS;
                            state              <= S_DISCHARGE;
                        end else if (rx_byte == 8'h80) begin
                            // 0x80: Enter Configuration RAM write mode
                            state <= S_CONF_WRITE_ADDR;
                        end else if (rx_byte == 8'h90) begin
                            // 0x90: Run 100x Toggle test (Step 6) on currently selected cell/conf
                            cmd_mode     <= 3'd1;
                            loop_counter <= 9'd0;
                            loop_target  <= 9'd100;
                            accum_ones   <= 8'd0;
                            active_wait_target <= mode_short_wait ? COUNT_01MS : COUNT_6MS;
                            state        <= S_DISCHARGE;
                        end else if (rx_byte == 8'hA0) begin
                            // 0xA0: Run TMV11 (Temporal Majority Voting)
                            cmd_mode     <= 3'd2;
                            loop_counter <= 9'd0;
                            loop_target  <= 9'd11;
                            tmv_start    <= 1'b1;
                            active_wait_target <= mode_short_wait ? COUNT_01MS : COUNT_6MS;
                            state        <= S_DISCHARGE;
                        end else if (rx_byte == 8'hB0) begin
                            // 0xB0: Toggle waiting time mode (6ms vs 0.1ms)
                            mode_short_wait <= ~mode_short_wait;
                            tx_byte  <= {7'd0, ~mode_short_wait};
                            tx_start <= 1'b1;
                            busy     <= 1'b0;
                        end else if (rx_byte[7:4] == 4'hC) begin
                            // 0xCn: Set manual config override (n = Conf[2:0])
                            conf_override <= 1'b1;
                            conf_manual   <= rx_byte[2:0];
                            tx_byte       <= 8'hAA; // ACK
                            tx_start      <= 1'b1;
                            busy          <= 1'b0;
                        end else if (rx_byte == 8'hDF) begin
                            // 0xDF: Clear manual config override
                            conf_override <= 1'b0;
                            tx_byte       <= 8'hAA;
                            tx_start      <= 1'b1;
                            busy          <= 1'b0;
                        end
                    end
                end

                // Configuration RAM Write Sub-states
                S_CONF_WRITE_ADDR: begin
                    if (rx_dv) begin
                        pending_conf_addr <= rx_byte[6:0];
                        state             <= S_CONF_WRITE_DATA;
                    end
                end

                S_CONF_WRITE_DATA: begin
                    if (rx_dv) begin
                        conf_we    <= 1'b1;
                        conf_addr  <= pending_conf_addr;
                        conf_wdata <= rx_byte[2:0];
                        tx_byte    <= 8'h55; // ACK write success
                        tx_start   <= 1'b1;
                        state      <= S_IDLE;
                    end
                end

                //-------------------------------------------------------------
                // Transient Race & Measurement Steps
                //-------------------------------------------------------------
                S_DISCHARGE: begin
                    // Discharge line for 1 us with en=0 to remove capacitive memory
                    puf_en <= 1'b0;
                    if (timer < COUNT_1US) begin
                        timer <= timer + 1'b1;
                    end else begin
                        timer  <= 20'd0;
                        state  <= S_ASSERT_EN;
                    end
                end

                S_ASSERT_EN: begin
                    // Assert enable to start transient TERO race
                    puf_en <= 1'b1;
                    timer  <= 20'd0;
                    state  <= S_WAIT_SETTLE;
                end

                S_WAIT_SETTLE: begin
                    // Wait for the specified settling duration (6 ms or 0.1 ms)
                    if (timer < active_wait_target) begin
                        timer <= timer + 1'b1;
                    end else begin
                        state <= S_SAMPLE_BIT;
                    end
                end

                S_SAMPLE_BIT: begin
                    // Sample the isolated PUF response bit
                    sampled_bit_reg <= puf_resp;
                    puf_en          <= 1'b0; // Turn off TERO immediately

                    if (cmd_mode == 3'd0) begin
                        // Single read mode -> send byte over UART
                        state <= S_TX_RESULT;
                    end else if (cmd_mode == 3'd1) begin
                        // Toggle 100 test mode
                        state <= S_TOGGLE_LOOP;
                    end else if (cmd_mode == 3'd2) begin
                        // TMV11 mode
                        state <= S_TMV_LOOP;
                    end
                end

                S_TX_RESULT: begin
                    if (!tx_active && !tx_start) begin
                        tx_byte  <= {7'd0, sampled_bit_reg};
                        tx_start <= 1'b1;
                        state    <= S_IDLE;
                    end
                end

                S_TOGGLE_LOOP: begin
                    if (sampled_bit_reg)
                        accum_ones <= accum_ones + 1'b1;

                    loop_counter <= loop_counter + 1'b1;
                    if (loop_counter + 1'b1 < loop_target) begin
                        state <= S_DISCHARGE;
                    end else begin
                        // Finished 100 toggle evaluations!
                        toggle_count_out <= accum_ones + (sampled_bit_reg ? 8'd1 : 8'd0);
                        tx_byte          <= accum_ones + (sampled_bit_reg ? 8'd1 : 8'd0);
                        tx_start         <= 1'b1;
                        state            <= S_IDLE;
                    end
                end

                S_TMV_LOOP: begin
                    tmv_sample_valid <= 1'b1;
                    tmv_sample_bit   <= sampled_bit_reg;
                    loop_counter     <= loop_counter + 1'b1;

                    if (loop_counter + 1'b1 < loop_target) begin
                        state <= S_DISCHARGE;
                    end else begin
                        // All 11 samples collected, wait 1 cycle for tmv_done
                        if (tmv_done) begin
                            tx_byte  <= {7'd0, tmv_voted_bit};
                            tx_start <= 1'b1;
                            state    <= S_IDLE;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
