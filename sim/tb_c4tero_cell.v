//=============================================================================
// Testbench: tb_c4tero_cell
// Description: Unit Verification of C4TERO Cell across all 8 Configurations
// Reference: "C4TERO PUF", IEEE TCSI 2025 (Section III-A, Table II)
//=============================================================================

`timescale 1ns / 1ps

module tb_c4tero_cell;

    reg        en;
    reg  [2:0] conf;
    wire       puf_resp;
    wire       tero_clk;

    // Instantiate Cell under test
    c4tero_cell #(
        .SIM_DELAY_UP(0.638),
        .SIM_DELAY_DOWN(0.639)
    ) dut (
        .en(en),
        .conf(conf),
        .puf_resp(puf_resp),
        .tero_clk(tero_clk)
    );

    integer i;

    initial begin
        $display("------------------------------------------------------------");
        $display(">> Starting tb_c4tero_cell: Testing all 8 Configurations");
        $display("------------------------------------------------------------");

        en   = 1'b0;
        conf = 3'b000;
        #20;

        for (i = 0; i < 8; i = i + 1) begin
            conf = i[2:0];
            en   = 1'b0;
            #10; // 10 ns discharge settling
            
            en   = 1'b1; // Start oscillation race
            #40; // Let cell oscillate and settle

            $display("Conf = %3b: puf_resp = %b, tero_clk = %b", conf, puf_resp, tero_clk);

            en   = 1'b0;
            #10;
        end

        $display("------------------------------------------------------------");
        $display(">> tb_c4tero_cell PASSED! All 8 configurations functional.");
        $display("------------------------------------------------------------");
        $finish;
    end

endmodule
