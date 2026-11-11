//=============================================================================
// Module: c4tero_puf_top
// Description: Top-Level Module for Digilent Basys-3 FPGA
// Reference: "C4TERO PUF", IEEE TCSI 2025 & Implementation Plan
// Target: Xilinx Artix-7 XC7A35T-1CPG236C
//=============================================================================

`timescale 1ns / 1ps

(* DONT_TOUCH = "TRUE" *)
module c4tero_puf_top (
    input  wire        clk,        // 100 MHz onboard clock (W5)
    input  wire        btnC,       // Reset button (U18)
    input  wire        btnU,       // Manual evaluate trigger (T18)
    input  wire [15:0] sw,         // 16 onboard slide switches (V17..R2)
    output wire [15:0] led,        // 16 onboard LEDs (U16..L1)
    output wire [6:0]  seg,        // 7-segment cathodes (W7..U7)
    output wire [3:0]  an,         // 7-segment anodes (W4..U2)
    input  wire        RsRx,       // USB-UART RX (B18)
    output wire        RsTx        // USB-UART TX (A18)
);

    wire rst = btnC;

    // Heartbeat counter
    reg [26:0] hb_counter;
    always @(posedge clk) begin
        if (rst)
            hb_counter <= 27'd0;
        else
            hb_counter <= hb_counter + 1'b1;
    end
    wire heartbeat = hb_counter[26];

    // UART Wires
    wire       uart_rx_dv;
    wire [7:0] uart_rx_byte;
    wire       uart_tx_start;
    wire [7:0] uart_tx_byte;
    wire       uart_tx_active;
    wire       uart_tx_done;

    uart_rx #(
        .CLKS_PER_BIT(868)
    ) u_uart_rx (
        .clk(clk),
        .rst(rst),
        .rx_serial(RsRx),
        .rx_dv(uart_rx_dv),
        .rx_byte(uart_rx_byte)
    );

    uart_tx #(
        .CLKS_PER_BIT(868)
    ) u_uart_tx (
        .clk(clk),
        .rst(rst),
        .tx_start(uart_tx_start),
        .tx_data(uart_tx_byte),
        .tx_active(uart_tx_active),
        .tx_serial(RsTx),
        .tx_done(uart_tx_done)
    );

    // Button edge detector for btnU (manual evaluate)
    reg btnU_d1, btnU_d2;
    always @(posedge clk) begin
        btnU_d1 <= btnU;
        btnU_d2 <= btnU_d1;
    end
    wire manual_trigger = btnU_d1 & ~btnU_d2;

    // Multiplex UART commands with manual button commands
    wire       ctrl_rx_dv   = uart_rx_dv | manual_trigger;
    wire [7:0] ctrl_rx_byte = manual_trigger ? {1'b1, 1'b0, 1'b0, 1'b1, 4'b0000} : uart_rx_byte; // 0x90 toggle test

    // PUF Array & Controller Interconnect
    wire       puf_en;
    wire [5:0] ctrl_challenge;
    wire       ctrl_bit_select;
    wire       puf_resp;
    wire       active_tero_clk;
    wire       ctrl_conf_override;
    wire [2:0] ctrl_conf_manual;

    wire       conf_we;
    wire [6:0] conf_addr;
    wire [2:0] conf_wdata;
    wire [2:0] conf_rdata;

    wire       tmv_start;
    wire       tmv_sample_valid;
    wire       tmv_sample_bit;
    wire       tmv_voted_bit;
    wire       tmv_done;

    wire [7:0] toggle_count;
    wire       ctrl_busy;

    // Arbitrate manual switches vs controller for challenge/config
    wire [5:0] eff_challenge     = sw[10] ? sw[5:0] : ctrl_challenge;
    wire       eff_bit_select    = sw[10] ? sw[6]   : ctrl_bit_select;
    wire       eff_conf_override = sw[10] ? 1'b1    : ctrl_conf_override;
    wire [2:0] eff_conf_manual   = sw[10] ? sw[9:7] : ctrl_conf_manual;

    // Instantiate PUF Controller
    puf_controller u_controller (
        .clk(clk),
        .rst(rst),
        .rx_dv(ctrl_rx_dv),
        .rx_byte(ctrl_rx_byte),
        .tx_start(uart_tx_start),
        .tx_byte(uart_tx_byte),
        .tx_done(uart_tx_done),
        .tx_active(uart_tx_active),
        .puf_en(puf_en),
        .challenge(ctrl_challenge),
        .bit_select(ctrl_bit_select),
        .puf_resp(puf_resp),
        .conf_override(ctrl_conf_override),
        .conf_manual(ctrl_conf_manual),
        .conf_we(conf_we),
        .conf_addr(conf_addr),
        .conf_wdata(conf_wdata),
        .tmv_start(tmv_start),
        .tmv_sample_valid(tmv_sample_valid),
        .tmv_sample_bit(tmv_sample_bit),
        .tmv_voted_bit(tmv_voted_bit),
        .tmv_done(tmv_done),
        .toggle_count_out(toggle_count),
        .busy(ctrl_busy)
    );

    // Instantiate 64-Cell C4TERO Array
    c4tero_array u_array (
        .clk(clk),
        .rst(rst),
        .en(puf_en),
        .challenge(eff_challenge),
        .bit_select(eff_bit_select),
        .puf_resp(puf_resp),
        .active_tero_clk(active_tero_clk),
        .conf_we(conf_we),
        .conf_addr(conf_addr),
        .conf_wdata(conf_wdata),
        .conf_rdata(conf_rdata),
        .conf_override(eff_conf_override),
        .conf_manual(eff_conf_manual)
    );

    // Instantiate TMV11 Module
    tmv11 u_tmv11 (
        .clk(clk),
        .rst(rst),
        .start(tmv_start),
        .sample_valid(tmv_sample_valid),
        .sample_bit(tmv_sample_bit),
        .voted_bit(tmv_voted_bit),
        .done(tmv_done)
    );

    // Instantiate 7-Segment Display
    seg7_display u_display (
        .clk(clk),
        .rst(rst),
        .val(toggle_count),
        .hex_mode(1'b0), // Display decimal 0..100 toggle count
        .seg(seg),
        .an(an)
    );

    // Status LEDs
    assign led[0]     = puf_resp;
    assign led[1]     = tmv_voted_bit;
    assign led[2]     = ctrl_busy;
    assign led[5:3]   = eff_conf_manual;
    assign led[11:6]  = eff_challenge;
    assign led[12]    = eff_bit_select;
    assign led[13]    = eff_conf_override;
    assign led[14]    = puf_en;
    assign led[15]    = heartbeat;

endmodule
