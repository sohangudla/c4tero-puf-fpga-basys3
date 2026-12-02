//=============================================================================
// Module: c4tero_array
// Description: 64-cell C4TERO array (Fig. 5): input demux, 64-to-1 output mux
//              and the soft-configuration (Conf) memory.
// Reference: IEEE TCSI 72(2), 2025, Sec. III-B and Sec. IV.
//
// Conf memory: 128 entries x 4 bits, explicit RAM128X1S (single-port LUT RAM).
//   entry[2:0] = Conf for that response bit (paper: 128 x 3 bits in 6 LUTs)
//   entry[3]   = flip bit f, used only by the on-chip recalibration (novelty):
//                key bit = response(Conf) XOR f. f = 0 after enrollment.
//   Address    = {bit_select, challenge}: entry i -> OC(i), entry i+64 -> OC(i+64)
// Cost: 2 LUTs per RAM128X1S -> 6 LUTs for the paper's 3 bits, +2 for f.
// Power-up contents: native configuration (Conf 000 for bit 1, 011 for bit 2).
//=============================================================================

`timescale 1ns / 1ps

(* KEEP_HIERARCHY = "TRUE" *)
module c4tero_array #(
    parameter integer CHIP_SEED    = 1,      // behavioural model only
    parameter real    MODEL_TCOL_K = 2.0e5   // behavioural model only
)(
    input  wire        clk,
    // Evaluation
    input  wire        en,                // enable pulse, routed to the selected cell only
    input  wire [5:0]  challenge,         // selects cell 0..63
    input  wire        bit_select,        // 0: entry i (bit 1), 1: entry i+64 (bit 2)
    output wire        puf_resp,          // response of the selected cell (asynchronous)
    // Conf memory port (single-port: write address replaces the read address)
    input  wire        conf_we,
    input  wire [6:0]  conf_waddr,
    input  wire [3:0]  conf_wdata,
    output wire [3:0]  conf_rdata,        // entry at {bit_select, challenge} (or conf_waddr while writing)
    // Manual configuration (calibration / measurement of any Conf)
    input  wire        conf_override,
    input  wire [2:0]  conf_manual,
    output wire [2:0]  eff_conf           // Conf actually applied to the cells
);

    //-------------------------------------------------------------------------
    // Conf memory: 4 x RAM128X1S
    //-------------------------------------------------------------------------
    wire [6:0] ram_addr = conf_we ? conf_waddr : {bit_select, challenge};

    localparam [127:0] INIT_B0 = {64'hFFFF_FFFF_FFFF_FFFF, 64'h0}; // entries 64..127 = 011
    localparam [127:0] INIT_B1 = {64'hFFFF_FFFF_FFFF_FFFF, 64'h0};
    localparam [127:0] INIT_B2 = 128'h0;
    localparam [127:0] INIT_B3 = 128'h0;                           // f = 0

    genvar b;
    generate
        for (b = 0; b < 4; b = b + 1) begin : gen_conf_ram
            (* DONT_TOUCH = "TRUE" *)
            RAM128X1S #(
                .INIT((b == 0) ? INIT_B0 : (b == 1) ? INIT_B1 : (b == 2) ? INIT_B2 : INIT_B3)
            ) conf_ram (
                .O(conf_rdata[b]),
                .A0(ram_addr[0]), .A1(ram_addr[1]), .A2(ram_addr[2]), .A3(ram_addr[3]),
                .A4(ram_addr[4]), .A5(ram_addr[5]), .A6(ram_addr[6]),
                .D(conf_wdata[b]), .WCLK(clk), .WE(conf_we)
            );
        end
    endgenerate

    assign eff_conf = conf_override ? conf_manual : conf_rdata[2:0];

    //-------------------------------------------------------------------------
    // Demux, 64 cells, mux
    //-------------------------------------------------------------------------
    wire [63:0] cell_en;
    wire [63:0] cell_resp;

    genvar i;
    generate
        for (i = 0; i < 64; i = i + 1) begin : gen_cells
            assign cell_en[i] = en & (challenge == i);

            (* DONT_TOUCH = "TRUE" *)
            c4tero_cell #(
                .CELL_ID(i),
                .CHIP_SEED(CHIP_SEED),
                .TCOL_K(MODEL_TCOL_K)
            ) u_cell (
                .clk(clk),
                .en(cell_en[i]),
                .conf(eff_conf),
                .puf_resp(cell_resp[i])
            );
        end
    endgenerate

    assign puf_resp = cell_resp[challenge];

endmodule
