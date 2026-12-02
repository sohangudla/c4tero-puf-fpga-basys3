//=============================================================================
// Module: c4tero_cell
// Description: Configurable Cascaded Carry Chains TERO PUF cell
// Reference: F. Spagnolo et al., "C4TERO: Configurable Cascaded Carry Chains
//            for High Reliability TERO PUFs on FPGAs", IEEE TCSI 72(2), 2025.
//            Fig. 2 (cell structure), Table II (configurations).
// Target: Xilinx 7-Series (Artix-7 XC7A35T on Digilent Basys-3)
//
// Notes
//  * LUT INIT values were derived from Table II and checked row by row against
//    it (all 16 rows match). The paper's Fig. 2 VHDL sketch for CCdown0
//    (X"8C8C8C8C20DF20DF") does NOT match Table II, so it is not used here.
//  * Placement of the four CARRY4s and their LUTs is fixed by
//    constrs/c4tero_floorplan.tcl (manual floorplan / hard macro).
//  * Nothing but the two loops and the readout XOR is connected to the loop
//    nets: the old tero_clk debug output loaded L1 only and was removed.
//  * Simulation: the hardware branch is a zero-delay combinational loop and
//    cannot be simulated functionally. Define C4TERO_BEHAV_SIM to use the
//    statistical behavioural model below (RTL simulation), or simulate the
//    post-route timing netlist (scripts/run_timesim_cell.tcl).
//=============================================================================

`timescale 1ns / 1ps

(* KEEP_HIERARCHY = "TRUE" *)
module c4tero_cell #(
    // Behavioural-model parameters (ignored by synthesis)
    parameter integer CELL_ID      = 0,
    parameter integer CHIP_SEED    = 1,
    parameter integer MISMATCH_FS  = 20000,   // sigma of static branch mismatch (fs)
    parameter integer TEMPCO_FS    = 300,     // sigma of mismatch drift (fs per degC)
    parameter integer NOISE_FS     = 1000,    // sigma of per-evaluation noise (fs)
    parameter real    TCOL_K       = 2.0e5    // time-to-collapse (ns) = TCOL_K / |dT in ps|
)(
    input  wire       clk,         // launches en from one flip-flop per branch
    input  wire       en,          // starts the transient race (from the array demux)
    input  wire [2:0] conf,        // runtime configuration Conf[2:0]
    output wire       puf_resp     // response: last XOR of CCdown1 (outside the loop)
);

`ifndef C4TERO_BEHAV_SIM
    //=========================================================================
    // HARDWARE: explicit 7-series primitives (Fig. 2)
    //=========================================================================
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *) wire loop_L1;  // up branch out  -> CCdown0 CYINIT
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *) wire loop_L2;  // down branch out -> CCup0 CYINIT

    wire       en_up, en_down, en_q_up, en_q_down;
    wire [3:0] co_up0, o_up0, co_up1, o_up1;
    wire [3:0] co_down0, o_down0, co_down1, o_down1;
    wire       s1_up, d1_up, s3_up, s5_up, d5_up, s7_up;
    wire       s1_down, d1_down, s3_down, s5_down, d5_down, s7_down;

    // en is re-timed by one flip-flop per branch, placed in that branch's own
    // CCx0 slice (constrs/c4tero_floorplan.tcl). Both branches therefore get
    // their start event from mirrored FF -> LUT paths instead of one shared net
    // whose two loads sit at different distances (measured skew ~190 ps).
    (* DONT_TOUCH = "TRUE" *) FDRE #(.INIT(1'b0)) en_ff_up_inst   (.Q(en_q_up),   .C(clk), .CE(1'b1), .R(1'b0), .D(en));
    (* DONT_TOUCH = "TRUE" *) FDRE #(.INIT(1'b0)) en_ff_down_inst (.Q(en_q_down), .C(clk), .CE(1'b1), .R(1'b0), .D(en));

    // "pass" LUTs of Fig. 2: carry S inputs can only be driven by the LUT in the
    // same slice position, so en reaches S0 through an A6LUT buffer in both
    // branches. Instantiating them keeps the two branches identical.
    (* DONT_TOUCH = "TRUE" *) LUT1 #(.INIT(2'b10)) lut0_up_inst   (.O(en_up),   .I0(en_q_up));
    (* DONT_TOUCH = "TRUE" *) LUT1 #(.INIT(2'b10)) lut0_down_inst (.O(en_down), .I0(en_q_down));

    //------------------------------- UP branch -------------------------------
    // Each odd-position LUT of Fig. 2 is one LUT6 site used as LUT6_2 (A6 = 1):
    //   *_s (B6LUT, O6) = S selector, *_d (B5LUT, O5) = D (O0 pass or not).
    // They are written as two LUT5 primitives (upper / lower 32 bits of the
    // LUT6_2 INIT) so the floorplan can pin each half to its BEL.
    // Inputs: I0..I2 = Conf, I3 = O0 of the same CARRY4, I4 = 0.
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h8C8C8C8C)) lut1_up_s (   // O6 half: S
        .O(s1_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_up0[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'hAC53AC53)) lut1_up_d (   // O5 half: D
        .O(d1_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_up0[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT3 #(.INIT(8'h5C)) lut3_up_inst (
        .O(s3_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h63636363)) lut5_up_s (   // O6 half: S
        .O(s5_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_up1[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h53AC53AC)) lut5_up_d (   // O5 half: D
        .O(d5_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_up1[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT3 #(.INIT(8'h93)) lut7_up_inst (
        .O(s7_up), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]));

    // S = {S3, 1, S1, en}, DI = {O2, 1, D1, 1}   (MX2 permanently propagates)
    (* DONT_TOUCH = "TRUE" *) CARRY4 CC_up0_inst (
        .CO(co_up0), .O(o_up0), .CI(1'b0), .CYINIT(loop_L2),
        .DI({o_up0[2], 1'b1, d1_up, 1'b1}), .S({s3_up, 1'b1, s1_up, en_up}));
    // S = {S7, 1, S5, 1}, DI = {O6, 1, D5, 1}    (MX4, MX6 permanently propagate)
    (* DONT_TOUCH = "TRUE" *) CARRY4 CC_up1_inst (
        .CO(co_up1), .O(o_up1), .CI(co_up0[3]), .CYINIT(1'b0),
        .DI({o_up1[2], 1'b1, d5_up, 1'b1}), .S({s7_up, 1'b1, s5_up, 1'b1}));
    assign loop_L1 = co_up1[3];

    //------------------------------ DOWN branch ------------------------------
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h8A8A8A8A)) lut1_down_s (   // O6 half: S
        .O(s1_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_down0[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'hAA55AA55)) lut1_down_d (   // O5 half: D
        .O(d1_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_down0[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT3 #(.INIT(8'h5A)) lut3_down_inst (
        .O(s3_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h65656565)) lut5_down_s (   // O6 half: S
        .O(s5_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_down1[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT5 #(.INIT(32'h55AA55AA)) lut5_down_d (   // O5 half: D
        .O(d5_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]), .I3(o_down1[0]), .I4(1'b0));
    (* DONT_TOUCH = "TRUE" *) LUT3 #(.INIT(8'h95)) lut7_down_inst (
        .O(s7_down), .I0(conf[0]), .I1(conf[1]), .I2(conf[2]));

    (* DONT_TOUCH = "TRUE" *) CARRY4 CC_down0_inst (
        .CO(co_down0), .O(o_down0), .CI(1'b0), .CYINIT(loop_L1),
        .DI({o_down0[2], 1'b1, d1_down, 1'b1}), .S({s3_down, 1'b1, s1_down, en_down}));
    (* DONT_TOUCH = "TRUE" *) CARRY4 CC_down1_inst (
        .CO(co_down1), .O(o_down1), .CI(co_down0[3]), .CYINIT(1'b0),
        .DI({o_down1[2], 1'b1, d5_down, 1'b1}), .S({s7_down, 1'b1, s5_down, 1'b1}));
    assign loop_L2 = co_down1[3];

    // Readout: last XOR gate of CCdown1 (O[3]); never part of the loop (Sec. III-A)
    assign puf_resp = o_down1[3];

`else
    //=========================================================================
    // BEHAVIOURAL MODEL (simulation only, define C4TERO_BEHAV_SIM)
    // Implements the stochastic model of Sec. III-A, eqs. (1)-(4):
    //   dT = static mismatch(cell, conf) + tempco(cell, conf) * (T - 25 C) + noise
    //   response = (1 + sign(dT)) / 2, settled after a time-to-collapse that
    //   grows as |dT| shrinks; reading before collapse returns a random bit.
    // Mismatch values are drawn per cell and per configuration from CHIP_SEED,
    // so different seeds behave like different chips. These are model numbers,
    // not measurements.
    //=========================================================================
    real    mm   [0:7];
    real    tc   [0:7];
    integer seed, nseed, k;
    real    dt, tcol, temp_c;
    reg     r = 1'b0;
    reg     fin;

    initial begin
        // hash chip and cell into the seed and discard the first draws:
        // nearby seeds give correlated first outputs in the Verilog generator
        seed  = (CHIP_SEED * 32'h9E3779B1) ^ (CELL_ID * 32'h85EBCA77) ^ 32'h27D4EB2F;
        for (k = 0; k < 32; k = k + 1) nseed = $random(seed);
        for (k = 0; k < 8; k = k + 1) begin
            mm[k] = $dist_normal(seed, 0, MISMATCH_FS) / 1000.0;   // ps
            tc[k] = $dist_normal(seed, 0, TEMPCO_FS)   / 1000.0;   // ps per degC
        end
        nseed = seed ^ 32'h5A5A1234;
    end

    always @(posedge en) begin : evaluate
`ifdef C4TERO_TEMP_SRC
        temp_c = `C4TERO_TEMP_SRC;
`else
        temp_c = 25.0;
`endif
        dt   = mm[conf] + tc[conf] * (temp_c - 25.0) + $dist_normal(nseed, 0, NOISE_FS) / 1000.0;
        fin  = (dt > 0.0);
        tcol = (dt > 0.0) ? (TCOL_K / dt) : ((dt < 0.0) ? (TCOL_K / -dt) : 1.0e12);
        if (tcol > 1.0e12) tcol = 1.0e12;
        r    = $random(nseed);          // still oscillating: readout is noise
        fork : waitcol
            begin #(tcol);     disable waitcol; end
            begin @(negedge en); disable waitcol; end
        join
        if (en) r = fin;                // collapsed to the stable state
    end

    assign puf_resp = r;
`endif

endmodule
