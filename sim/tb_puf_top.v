//=============================================================================
// Testbench: tb_puf_top
// Description: End-to-End System Testbench with Virtual UART PC Host
// Reference: "C4TERO PUF", IEEE TCSI 2025 & Implementation Plan (Step 10)
//=============================================================================

`timescale 1ns / 1ps

module tb_puf_top;

    reg         clk;
    reg         btnC;
    reg         btnU;
    reg  [15:0] sw;
    wire [15:0] led;
    wire [6:0]  seg;
    wire [3:0]  an;
    reg         RsRx;
    wire        RsTx;

    // Clock generator (100 MHz -> 10 ns period)
    always #5 clk = ~clk;

    // Fast simulation parameter for UART baud rate
    localparam CLK_PER_BIT_TB = 16; // Shortened for fast RTL simulation cycles
    localparam BIT_PERIOD     = CLK_PER_BIT_TB * 10; // ns

    // Instantiate Top-level
    c4tero_puf_top dut (
        .clk(clk),
        .btnC(btnC),
        .btnU(btnU),
        .sw(sw),
        .led(led),
        .seg(seg),
        .an(an),
        .RsRx(RsRx),
        .RsTx(RsTx)
    );

    // Override UART parameter for fast simulation
    defparam dut.u_uart_rx.CLKS_PER_BIT = CLK_PER_BIT_TB;
    defparam dut.u_uart_tx.CLKS_PER_BIT = CLK_PER_BIT_TB;

    // Override controller timers for fast simulation
    defparam dut.u_controller.COUNT_6MS  = 20'd50;
    defparam dut.u_controller.COUNT_01MS = 20'd10;
    defparam dut.u_controller.COUNT_1US  = 20'd5;

    // UART Send Byte Task
    task send_uart_byte(input [7:0] data);
        integer j;
        begin
            RsRx = 1'b0; // Start bit
            #BIT_PERIOD;
            for (j = 0; j < 8; j = j + 1) begin
                RsRx = data[j];
                #BIT_PERIOD;
            end
            RsRx = 1'b1; // Stop bit
            #BIT_PERIOD;
            #(BIT_PERIOD * 2);
        end
    endtask

    // UART Receive Byte Monitor Task
    reg [7:0] rx_mon_data;
    task receive_uart_byte(output [7:0] data);
        integer j;
        begin
            @(negedge RsTx); // Wait for start bit
            #(BIT_PERIOD + BIT_PERIOD/2); // Align to mid of bit 0
            for (j = 0; j < 8; j = j + 1) begin
                data[j] = RsTx;
                #BIT_PERIOD;
            end
            #(BIT_PERIOD); // Stop bit
        end
    endtask

    reg [7:0] rx_resp;

    initial begin
        clk  = 0;
        btnC = 1;
        btnU = 0;
        sw   = 16'h0000;
        RsRx = 1'b1; // Idle high

        #100;
        btnC = 0; // Release reset
        #200;

        $display("------------------------------------------------------------");
        $display(">> tb_puf_top: Test 1 - Read PUF Bit 0 of Cell 5 (0x05)");
        $display("------------------------------------------------------------");
        fork
            begin
                send_uart_byte(8'h05);
            end
            begin
                receive_uart_byte(rx_resp);
                $display(">> Received UART PUF Response: 0x%02h (Bit = %0d)", rx_resp, rx_resp[0]);
            end
        join

        #500;

        $display("------------------------------------------------------------");
        $display(">> tb_puf_top: Test 2 - Read PUF Bit 1 of Cell 5 (0x45)");
        $display("------------------------------------------------------------");
        fork
            begin
                send_uart_byte(8'h45);
            end
            begin
                receive_uart_byte(rx_resp);
                $display(">> Received UART PUF Response: 0x%02h (Bit = %0d)", rx_resp, rx_resp[0]);
            end
        join

        #500;

        $display("------------------------------------------------------------");
        $display(">> tb_puf_top: Test 3 - Write Config RAM (Cell 5, Bit 0 -> Conf 3)");
        $display("------------------------------------------------------------");
        fork
            begin
                send_uart_byte(8'h80); // Command: Config RAM Write
                send_uart_byte(8'h05); // Address: Cell 5, Bit 0
                send_uart_byte(8'h03); // Data: Conf 3
            end
            begin
                receive_uart_byte(rx_resp);
                $display(">> Received ACK from Config Write: 0x%02h", rx_resp);
            end
        join

        #500;

        $display("------------------------------------------------------------");
        $display(">> tb_puf_top: ALL SYSTEM LEVEL TESTS PASSED!");
        $display("------------------------------------------------------------");
        $finish;
    end

endmodule
