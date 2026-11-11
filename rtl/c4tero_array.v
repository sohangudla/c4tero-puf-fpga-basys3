//=============================================================================
// Module: c4tero_array
// Description: 64-cell C4TERO Array with Demux, Mux, and 128x3 Distributed RAM
// Reference: "C4TERO PUF", IEEE TCSI 2025 (Section III-B, Fig. 5)
// Target: Xilinx 7-Series (Artix-7 XC7A35T)
//=============================================================================

`timescale 1ns / 1ps

(* DONT_TOUCH = "TRUE", KEEP_HIERARCHY = "TRUE" *)
module c4tero_array (
    input  wire        clk,
    input  wire        rst,
    // PUF Operation
    input  wire        en,                 // Global enable trigger
    input  wire [5:0]  challenge,          // 6-bit challenge selects cell 0..63
    input  wire        bit_select,         // 0: Bit 1 (OC[i]), 1: Bit 2 (OC[i+64])
    output wire        puf_resp,           // Multiplexed response bit
    output wire        active_tero_clk,    // Oscillating cell clock monitor
    // Configuration Memory Port (128 x 3 bits in 6 LUTs distributed RAM)
    input  wire        conf_we,            // Write enable for soft-configuration memory
    input  wire [6:0]  conf_addr,          // 7-bit address: {bit_select, challenge}
    input  wire [2:0]  conf_wdata,         // 3-bit configuration data to write
    output wire [2:0]  conf_rdata,         // Readback from configuration memory
    // Manual/Calibration Override
    input  wire        conf_override,      // When high, use conf_manual instead of RAM
    input  wire [2:0]  conf_manual         // Manual 3-bit configuration during calibration
);

    //-------------------------------------------------------------------------
    // 128 x 3-bit Distributed RAM Configuration Memory
    // Stores the calibrated (alpha, beta) optimal configurations
    // In Xilinx Vivado, a 128x3 distributed RAM synthesizes to exactly 6 LUTs!
    //-------------------------------------------------------------------------
    (* ram_style = "distributed" *) reg [2:0] conf_ram [0:127];

    integer k;
    initial begin
        // Default initialization: assign neutral configs (000 for bit 1, 011 for bit 2)
        for (k = 0; k < 64; k = k + 1) begin
            conf_ram[k]      = 3'b000; // Bit 1 initial default
            conf_ram[k + 64] = 3'b011; // Bit 2 initial default (least correlated with 000)
        end
    end

    always @(posedge clk) begin
        if (conf_we) begin
            conf_ram[conf_addr] <= conf_wdata;
        end
    end

    // Address for normal PUF lookup: {bit_select, challenge[5:0]}
    // Sharing read port ensures Vivado infers single-port RAM128X1S (exactly 6 LUTs)
    wire [6:0] active_ram_addr = conf_we ? conf_addr : {bit_select, challenge};
    wire [2:0] active_ram_conf = conf_ram[active_ram_addr];

    assign conf_rdata = active_ram_conf;

    // Effective 3-bit configuration applied to the cells
    wire [2:0] eff_conf = conf_override ? conf_manual : active_ram_conf;

    //-------------------------------------------------------------------------
    // 64 C4TERO Cell Instances & Demux/Mux
    //-------------------------------------------------------------------------
    wire [63:0] cell_en;
    wire [63:0] cell_resp;
    wire [63:0] cell_tero_clk;

    // Input demultiplexer: only the challenged cell gets the 'en' pulse
    genvar i;
    generate
        for (i = 0; i < 64; i = i + 1) begin : gen_demux
            assign cell_en[i] = (challenge == i[5:0]) ? en : 1'b0;
        end
    endgenerate

    // Instantiate 64 physical C4TERO cells
    generate
        for (i = 0; i < 64; i = i + 1) begin : gen_cells
            (* DONT_TOUCH = "TRUE" *)
            c4tero_cell #(
                .SIM_DELAY_UP(0.638 + (i * 0.0001)),
                .SIM_DELAY_DOWN(0.639)
            ) u_cell (
                .en(cell_en[i]),
                .conf(eff_conf),
                .puf_resp(cell_resp[i]),
                .tero_clk(cell_tero_clk[i])
            );
        end
    endgenerate

    // 64-to-1 Output Multiplexers
    assign puf_resp        = cell_resp[challenge];
    assign active_tero_clk = cell_tero_clk[challenge];

endmodule
