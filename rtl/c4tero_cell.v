//=============================================================================
// Module: c4tero_cell
// Description: Configurable Cascaded Carry Chains TERO PUF Cell
// Reference: "C4TERO: Configurable Cascaded Carry Chains for High Reliability
//             TERO PUFs on FPGAs", IEEE TCSI 2025.
// Target: Xilinx 7-Series (Artix-7 XC7A35T on Digilent Basys-3)
//=============================================================================

`timescale 1ns / 1ps

(* KEEP_HIERARCHY = "TRUE" *)
module c4tero_cell #(
    parameter SIM_DELAY_UP   = 0.638, // Nominal slow-corner L1 delay (ns)
    parameter SIM_DELAY_DOWN = 0.639  // Nominal slow-corner L2 delay (ns)
)(
    input  wire       en,          // Global enable signal to start transient race
    input  wire [2:0] conf,        // 3-bit runtime configuration (0 to 7)
    output wire       puf_resp,    // Final PUF response bit (isolated from loop)
    output wire       tero_clk     // Transient oscillation monitor output
);

    //-------------------------------------------------------------------------
    // Internal loop signals (Feedback nets preserved with DONT_TOUCH)
    //-------------------------------------------------------------------------
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *) wire loop_L1; // Up branch output -> Down branch input
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *) wire loop_L2; // Down branch output -> Up branch input

    // Branch Up internal signals
    wire [3:0] co_up0, o_up0;
    wire [3:0] di_up0, s_up0;
    wire [3:0] co_up1, o_up1;
    wire [3:0] di_up1, s_up1;
    wire       s1_up, d1_up;
    wire       s3_up;
    wire       s5_up, d5_up;
    wire       s7_up;

    // Branch Down internal signals
    wire [3:0] co_down0, o_down0;
    wire [3:0] di_down0, s_down0;
    wire [3:0] co_down1, o_down1;
    wire [3:0] di_down1, s_down1;
    wire       s1_down, d1_down;
    wire       s3_down;
    wire       s5_down, d5_down;
    wire       s7_down;

`ifdef SIMULATION_BEHAVIORAL
`define USE_BEHAV_SIM
`endif
`ifdef XILINX_SIMULATOR
`define USE_BEHAV_SIM
`endif

`ifndef USE_BEHAV_SIM
    //=========================================================================
    // HARDWARE IMPLEMENTATION: Explicit Xilinx 7-Series Primitives
    //=========================================================================

    //-------------------------------------------------------------------------
    // UP BRANCH: Soft-Configuration LUTs (Corrected Table II & Fig. 2)
    //-------------------------------------------------------------------------
    // lut1_up: computes S1_up (O6) and D1_up (O5)
    (* DONT_TOUCH = "TRUE" *)
    LUT6_2 #(
        .INIT(64'h8C8C8C8CAC53AC53)
    ) lut1_up_inst (
        .O6(s1_up),
        .O5(d1_up),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2]),
        .I3(o_up0[0]),
        .I4(1'b0),
        .I5(1'b1)
    );

    // lut3_up: computes S3_up (INIT 8'h5C matches Fig. 2 verbatim)
    (* DONT_TOUCH = "TRUE" *)
    LUT3 #(
        .INIT(8'h5C)
    ) lut3_up_inst (
        .O(s3_up),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2])
    );

    // lut5_up: computes S5_up (O6) and D5_up (O5)
    (* DONT_TOUCH = "TRUE" *)
    LUT6_2 #(
        .INIT(64'h6363636353AC53AC)
    ) lut5_up_inst (
        .O6(s5_up),
        .O5(d5_up),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2]),
        .I3(o_up1[0]),
        .I4(1'b0),
        .I5(1'b1)
    );

    // lut7_up: computes S7_up
    (* DONT_TOUCH = "TRUE" *)
    LUT3 #(
        .INIT(8'h93)
    ) lut7_up_inst (
        .O(s7_up),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2])
    );

    // Wiring inputs for CC_up0 and CC_up1
    assign s_up0  = {s3_up, 1'b1, s1_up, en};
    assign di_up0 = {o_up0[2], 1'b1, d1_up, 1'b1};

    assign s_up1  = {s7_up, 1'b1, s5_up, 1'b1};
    assign di_up1 = {o_up1[2], 1'b1, d5_up, 1'b1};

    // First carry chain of up branch (CCup0)
    (* DONT_TOUCH = "TRUE" *)
    CARRY4 CC_up0_inst (
        .CO(co_up0),
        .O(o_up0),
        .CI(1'b0),
        .CYINIT(loop_L2), // Fed by loop L2 from down branch
        .DI(di_up0),
        .S(s_up0)
    );

    // Second carry chain of up branch (CCup1)
    (* DONT_TOUCH = "TRUE" *)
    CARRY4 CC_up1_inst (
        .CO(co_up1),
        .O(o_up1),
        .CI(co_up0[3]),   // Dedicated carry cascade from CCup0
        .CYINIT(1'b0),
        .DI(di_up1),
        .S(s_up1)
    );

    // Loop L1 output from Up branch (MX7 output)
    assign loop_L1 = co_up1[3];

    //-------------------------------------------------------------------------
    // DOWN BRANCH: Soft-Configuration LUTs (Corrected Table II & Fig. 2)
    //-------------------------------------------------------------------------
    // lut1_down: computes S1_down (O6) and D1_down (O5)
    (* DONT_TOUCH = "TRUE" *)
    LUT6_2 #(
        .INIT(64'h8A8A8A8AAA55AA55)
    ) lut1_down_inst (
        .O6(s1_down),
        .O5(d1_down),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2]),
        .I3(o_down0[0]),
        .I4(1'b0),
        .I5(1'b1)
    );

    // lut3_down: computes S3_down
    (* DONT_TOUCH = "TRUE" *)
    LUT3 #(
        .INIT(8'h5A)
    ) lut3_down_inst (
        .O(s3_down),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2])
    );

    // lut5_down: computes S5_down (O6) and D5_down (O5)
    (* DONT_TOUCH = "TRUE" *)
    LUT6_2 #(
        .INIT(64'h6565656555AA55AA)
    ) lut5_down_inst (
        .O6(s5_down),
        .O5(d5_down),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2]),
        .I3(o_down1[0]),
        .I4(1'b0),
        .I5(1'b1)
    );

    // lut7_down: computes S7_down
    (* DONT_TOUCH = "TRUE" *)
    LUT3 #(
        .INIT(8'h95)
    ) lut7_down_inst (
        .O(s7_down),
        .I0(conf[0]),
        .I1(conf[1]),
        .I2(conf[2])
    );

    // Wiring inputs for CC_down0 and CC_down1
    assign s_down0  = {s3_down, 1'b1, s1_down, en};
    assign di_down0 = {o_down0[2], 1'b1, d1_down, 1'b1};

    assign s_down1  = {s7_down, 1'b1, s5_down, 1'b1};
    assign di_down1 = {o_down1[2], 1'b1, d5_down, 1'b1};

    // First carry chain of down branch (CCdown0)
    (* DONT_TOUCH = "TRUE" *)
    CARRY4 CC_down0_inst (
        .CO(co_down0),
        .O(o_down0),
        .CI(1'b0),
        .CYINIT(loop_L1), // Fed by loop L1 from up branch
        .DI(di_down0),
        .S(s_down0)
    );

    // Second carry chain of down branch (CCdown1)
    (* DONT_TOUCH = "TRUE" *)
    CARRY4 CC_down1_inst (
        .CO(co_down1),
        .O(o_down1),
        .CI(co_down0[3]), // Dedicated carry cascade from CCdown0
        .CYINIT(1'b0),
        .DI(di_down1),
        .S(s_down1)
    );

    // Loop L2 output from Down branch (MX7 output)
    assign loop_L2 = co_down1[3];

    // Readout isolated output from last XOR of CCdown1 (O[3])
    // Section III-A: "The PUF response is retrieved using the last XOR gate of
    // the CCdown1 block... thus the capacitive load due to readout circuit
    // does not interfere with the TERO loops."
    assign puf_resp = o_down1[3];
    assign tero_clk = loop_L1;

`else
    //=========================================================================
    // SIMULATION MODEL: Realistic TERO Transient Oscillation & Collapse Model
    // Reference: IEEE TCSI 2025 Section II & III
    //=========================================================================
    reg r_osc = 1'b0;
    reg r_resp = 1'b0;
    integer osc_count = 0;

    always @(posedge en or negedge en) begin
        if (!en) begin
            r_osc     <= 1'b0;
            r_resp    <= 1'b0;
            osc_count <= 0;
        end
    end

    always begin
        if (en) begin
            // Oscillate for a transient burst (e.g. 24 to 48 half-cycles)
            if (osc_count < (24 + conf * 4)) begin
                #(SIM_DELAY_UP) r_osc = ~r_osc;
                osc_count = osc_count + 1;
            end else begin
                // Transient oscillations collapse into stable state
                r_osc = 1'b0;
                r_resp = ((conf == 3'b000 || conf == 3'b011 || conf == 3'b101 || conf == 3'b110) ? 1'b1 : 1'b0);
                @(negedge en);
            end
        end else begin
            r_osc = 1'b0;
            @(posedge en);
        end
    end

    assign loop_L1  = r_osc;
    assign loop_L2  = ~r_osc;
    assign puf_resp = r_resp;
    assign tero_clk = r_osc;

`endif

endmodule
