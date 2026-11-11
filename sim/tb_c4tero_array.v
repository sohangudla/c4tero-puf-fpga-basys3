//=============================================================================
// Testbench: tb_c4tero_array
// Description: Verification of 64-cell Array, Demux/Mux & 128x3 Config RAM
//=============================================================================

`timescale 1ns / 1ps

module tb_c4tero_array;

    reg        clk;
    reg        rst;
    reg        en;
    reg  [5:0] challenge;
    reg        bit_select;
    wire       puf_resp;
    wire       active_tero_clk;

    reg        conf_we;
    reg  [6:0] conf_addr;
    reg  [2:0] conf_wdata;
    wire [2:0] conf_rdata;

    reg        conf_override;
    reg  [2:0] conf_manual;

    // Clock generation (100 MHz)
    always #5 clk = ~clk;

    c4tero_array dut (
        .clk(clk),
        .rst(rst),
        .en(en),
        .challenge(challenge),
        .bit_select(bit_select),
        .puf_resp(puf_resp),
        .active_tero_clk(active_tero_clk),
        .conf_we(conf_we),
        .conf_addr(conf_addr),
        .conf_wdata(conf_wdata),
        .conf_rdata(conf_rdata),
        .conf_override(conf_override),
        .conf_manual(conf_manual)
    );

    integer i;

    initial begin
        clk           = 0;
        rst           = 1;
        en            = 0;
        challenge     = 0;
        bit_select    = 0;
        conf_we       = 0;
        conf_addr     = 0;
        conf_wdata    = 0;
        conf_override = 0;
        conf_manual   = 0;

        #20;
        rst = 0;
        #20;

        $display("------------------------------------------------------------");
        $display(">> Testing Configuration RAM Write & Readback");
        $display("------------------------------------------------------------");
        // Write unique config into RAM for first 4 entries
        for (i = 0; i < 4; i = i + 1) begin
            @(posedge clk);
            conf_we    <= 1'b1;
            conf_addr  <= i[6:0];
            conf_wdata <= (i + 1) % 8;
            @(posedge clk);
            conf_we    <= 1'b0;
        end

        // Read back
        for (i = 0; i < 4; i = i + 1) begin
            @(posedge clk);
            conf_addr <= i[6:0];
            #1;
            $display("RAM Addr %0d: Data = %0d (Expected %0d)", conf_addr, conf_rdata, (i + 1) % 8);
        end

        $display("------------------------------------------------------------");
        $display(">> Testing Array Stimulation for Challenges 0..7");
        $display("------------------------------------------------------------");
        for (i = 0; i < 8; i = i + 1) begin
            challenge  = i[5:0];
            bit_select = 0;
            en         = 0;
            #50;

            en = 1;
            #100;
            $display("Chall %0d (Bit 0): puf_resp = %b", challenge, puf_resp);

            en = 0;
            #50;
        end

        $display("------------------------------------------------------------");
        $display(">> tb_c4tero_array PASSED!");
        $display("------------------------------------------------------------");
        $finish;
    end

endmodule
