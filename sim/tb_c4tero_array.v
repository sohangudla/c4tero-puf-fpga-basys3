//=============================================================================
// Testbench: tb_c4tero_array (self-checking, behavioural cell model)
//   * Conf memory power-up contents (native: 000 / 011, f = 0)
//   * write / read-back of all 128 entries (4 bits)
//   * Conf override path
//   * demux: only the challenged cell sees en
//   * mux: puf_resp equals the challenged cell's response
//   * per-cell responses differ (the model gives every cell its own mismatch)
//=============================================================================

`timescale 1ns / 1ps

module tb_c4tero_array;

    reg        clk = 1'b0;
    reg        en = 1'b0;
    reg  [5:0] challenge = 6'd0;
    reg        bit_select = 1'b0;
    wire       puf_resp;
    reg        conf_we = 1'b0;
    reg  [6:0] conf_waddr = 7'd0;
    reg  [3:0] conf_wdata = 4'd0;
    wire [3:0] conf_rdata;
    reg        conf_override = 1'b0;
    reg  [2:0] conf_manual = 3'd0;
    wire [2:0] eff_conf;

    always #5 clk = ~clk;

    c4tero_array #(.CHIP_SEED(7), .MODEL_TCOL_K(10.0)) dut (
        .clk(clk), .en(en), .challenge(challenge), .bit_select(bit_select), .puf_resp(puf_resp),
        .conf_we(conf_we), .conf_waddr(conf_waddr), .conf_wdata(conf_wdata), .conf_rdata(conf_rdata),
        .conf_override(conf_override), .conf_manual(conf_manual), .eff_conf(eff_conf));

    integer errors;
    integer k;
    integer ones;
    integer ci;
    reg [63:0] resp_vec;

    task expect(input cond, input [8*80-1:0] msg);
        begin
            if (!cond) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    // demux check: at most the challenged cell may see en
    always @(dut.cell_en)
        if (dut.cell_en & ~(64'd1 << challenge)) begin
            errors = errors + 1;
            $display("FAIL: cell_en %h with challenge %0d", dut.cell_en, challenge);
        end

    initial begin
        errors = 0;
        $display("==== tb_c4tero_array ====");
        #20;
        // power-up contents
        for (k = 0; k < 128; k = k + 1) begin
            {bit_select, challenge} = k[6:0]; #1;
            expect(conf_rdata == ((k < 64) ? 4'h0 : 4'h3), "power-up Conf memory content");
        end
        // write all entries with a pattern, read back
        for (k = 0; k < 128; k = k + 1) begin
            @(negedge clk); conf_we = 1'b1; conf_waddr = k[6:0]; conf_wdata = (k * 5 + 3) & 4'hF;
        end
        @(negedge clk); conf_we = 1'b0;
        for (k = 0; k < 128; k = k + 1) begin
            {bit_select, challenge} = k[6:0]; #1;
            expect(conf_rdata == ((k * 5 + 3) & 4'hF), "Conf memory write/read-back");
            expect(eff_conf == conf_rdata[2:0], "Conf from memory reaches the cells");
        end
        conf_override = 1'b1; conf_manual = 3'd6; #1;
        expect(eff_conf == 3'd6, "Conf override");
        // evaluate every cell with Conf 0; mux must follow the challenged cell
        conf_manual = 3'd0;
        resp_vec = 64'd0;
        for (ci = 0; ci < 64; ci = ci + 1) begin
            challenge = ci; en = 1'b0; #20;
            en = 1'b1; #2000;
            expect(puf_resp == dut.cell_resp[ci], "mux output = challenged cell");
            resp_vec[ci] = puf_resp;
            en = 1'b0; #20;
        end
        ones = 0;
        for (ci = 0; ci < 64; ci = ci + 1) ones = ones + resp_vec[ci];
        $display("     Conf 000 responses over 64 cells: %0d ones (model, seed 7)", ones);
        expect(ones > 10 && ones < 54, "cells give different responses");
        $display("==== %0d error(s) ====", errors);
        if (errors == 0) $display("RESULT: PASS");
        else             $display("RESULT: FAIL");
        $finish;
    end

endmodule
