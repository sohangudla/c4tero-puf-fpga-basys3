//=============================================================================
// Module: xadc_monitor
// Description: On-chip die temperature and supply monitor (novelty, Phase 2).
//              Runs the 7-series XADC in continuous-sequence mode over the
//              internal sensors (temperature, VCCINT, VCCAUX) and reads the
//              status registers through the DRP port every PERIOD_CYC cycles.
// Conversions (UG480):
//   T [degC]  = code * 503.975 / 4096 - 273.15     (code = 12-bit result)
//   V [V]     = code * 3.0 / 4096                  (VCCINT, VCCAUX)
// No external pins are used: VP/VN of the Basys-3 are left unconnected.
//=============================================================================

`timescale 1ns / 1ps

module xadc_monitor #(
    parameter integer PERIOD_CYC = 1000000,        // 10 ms @ 100 MHz
    parameter         SIM_FILE   = "xadc_stim.txt" // used by the simulation model only
)(
    input  wire        clk,                        // 100 MHz DCLK
    input  wire        rst,
    output reg  [11:0] temp_code,
    output reg  [11:0] vccint_code,
    output reg  [11:0] vccaux_code,
    output reg         valid                       // high once all three were read
);

    reg  [6:0]  daddr;
    reg         den;
    wire [15:0] dout;
    wire        drdy;
    wire        eos;

    XADC #(
        .INIT_40(16'h0000),   // no averaging (first conversion is valid at once)
        .INIT_41(16'h2FFE),   // continuous sequence mode, alarms off, OT on, calibration on
        .INIT_42(16'h0400),   // ADCCLK = DCLK / 4 = 25 MHz
        .INIT_43(16'h0000), .INIT_44(16'h0000), .INIT_45(16'h0000),
        .INIT_46(16'h0000), .INIT_47(16'h0000),
        .INIT_48(16'h0701),   // sequence: calibration, temperature, VCCINT, VCCAUX
        .INIT_49(16'h0000),
        .INIT_4A(16'h0000),   // no averaging
        .INIT_4B(16'h0000), .INIT_4C(16'h0000), .INIT_4D(16'h0000),
        .INIT_4E(16'h0000), .INIT_4F(16'h0000),
        .INIT_50(16'hB5ED), .INIT_51(16'h57E4), .INIT_52(16'hA147), .INIT_53(16'hCA33),
        .INIT_54(16'hA93A), .INIT_55(16'h52C6), .INIT_56(16'h9555), .INIT_57(16'hAE4E),
        .INIT_58(16'h5999), .INIT_5C(16'h5111),
        .SIM_DEVICE("7SERIES"),
        .SIM_MONITOR_FILE(SIM_FILE)
    ) u_xadc (
        .DCLK(clk), .RESET(rst),
        .DADDR(daddr), .DEN(den), .DWE(1'b0), .DI(16'h0000), .DO(dout), .DRDY(drdy),
        .CONVST(1'b0), .CONVSTCLK(1'b0),
        .VAUXN(16'h0000), .VAUXP(16'h0000), .VN(1'b0), .VP(1'b0),
        .EOS(eos), .EOC(), .BUSY(), .CHANNEL(), .ALM(), .OT(), .JTAGBUSY(),
        .JTAGLOCKED(), .JTAGMODIFIED(), .MUXADDR()
    );

    // read status registers 0x00 (temp), 0x01 (VCCINT), 0x02 (VCCAUX)
    localparam S_WAIT = 2'd0, S_REQ = 2'd1, S_RDY = 2'd2;
    reg [1:0]  state;
    reg [1:0]  idx;
    reg [23:0] timer;
    reg        seen_eos;

    always @(posedge clk) begin
        if (rst) begin
            state       <= S_WAIT;
            idx         <= 2'd0;
            timer       <= 24'd0;
            daddr       <= 7'd0;
            den         <= 1'b0;
            seen_eos    <= 1'b0;
            valid       <= 1'b0;
            temp_code   <= 12'd0;
            vccint_code <= 12'd0;
            vccaux_code <= 12'd0;
        end else begin
            den <= 1'b0;
            if (eos) seen_eos <= 1'b1;
            case (state)
                S_WAIT: begin
                    if (timer >= PERIOD_CYC - 1) begin
                        timer <= 24'd0;
                        if (seen_eos) begin       // at least one full sequence done
                            idx   <= 2'd0;
                            state <= S_REQ;
                        end
                    end else
                        timer <= timer + 1'b1;
                end
                S_REQ: begin
                    daddr <= {5'd0, idx};
                    den   <= 1'b1;
                    state <= S_RDY;
                end
                S_RDY: begin
                    if (drdy) begin
                        case (idx)
                            2'd0: temp_code   <= dout[15:4];
                            2'd1: vccint_code <= dout[15:4];
                            default: vccaux_code <= dout[15:4];
                        endcase
                        if (idx == 2'd2) begin
                            valid <= 1'b1;
                            state <= S_WAIT;
                        end else begin
                            idx   <= idx + 1'b1;
                            state <= S_REQ;
                        end
                    end
                end
                default: state <= S_WAIT;
            endcase
        end
    end

endmodule
