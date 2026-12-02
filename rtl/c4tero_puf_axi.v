//=============================================================================
// Module: c4tero_puf_axi
// Description: AXI4-Lite Slave Peripheral for C4TERO PUF
// Reference: "C4TERO PUF", IEEE TCSI 2025 (Section IV, Figure 7)
// Register Map:
//   Offset 0x00 (R/W): [6:0] Address {bit_select, challenge[5:0]}
//   Offset 0x04 (R/W): [0]   Enable (en) pulse
//   Offset 0x08 (RO):  [0]   PUF Response bit (raw)
//   Offset 0x0C (WO):  [10:0] Conf memory write {addr[6:0], f, conf[2:0]}
//   Offset 0x10 (RO):  [1] TMV11 done, [0] TMV11 voted bit
//   Offset 0x14 (WO):  any write starts a new TMV11 vote; each following
//                      en 1 -> 0 transition (one evaluation) adds one sample
// Software must keep en high for the waiting time (6 ms / 0.1 ms) before
// reading 0x08 or clearing en. The response is synchronised (2 FFs).
// Not part of the Basys-3 UART build (scripts/build.tcl); used only by the
// optional MicroBlaze block design.
//=============================================================================

`timescale 1ns / 1ps

module c4tero_puf_axi #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 5
)(
    // AXI4-Lite Clock and Reset
    input  wire                              S_AXI_ACLK,
    input  wire                              S_AXI_ARESETN,

    // AXI4-Lite Write Address Channel
    input  wire [C_S_AXI_ADDR_WIDTH-1 : 0]   S_AXI_AWADDR,
    input  wire [2 : 0]                      S_AXI_AWPROT,
    input  wire                              S_AXI_AWVALID,
    output wire                              S_AXI_AWREADY,

    // AXI4-Lite Write Data Channel
    input  wire [C_S_AXI_DATA_WIDTH-1 : 0]   S_AXI_WDATA,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  wire                              S_AXI_WVALID,
    output wire                              S_AXI_WREADY,

    // AXI4-Lite Write Response Channel
    output wire [1 : 0]                      S_AXI_BRESP,
    output wire                              S_AXI_BVALID,
    input  wire                              S_AXI_BREADY,

    // AXI4-Lite Read Address Channel
    input  wire [C_S_AXI_ADDR_WIDTH-1 : 0]   S_AXI_ARADDR,
    input  wire [2 : 0]                      S_AXI_ARPROT,
    input  wire                              S_AXI_ARVALID,
    output wire                              S_AXI_ARREADY,

    // AXI4-Lite Read Data Channel
    output wire [C_S_AXI_DATA_WIDTH-1 : 0]   S_AXI_RDATA,
    output wire [1 : 0]                      S_AXI_RRESP,
    output wire                              S_AXI_RVALID,
    input  wire                              S_AXI_RREADY
);

    // AXI4-Lite Handshake Registers
    reg                             axi_awready;
    reg                             axi_wready;
    reg [1:0]                       axi_bresp;
    reg                             axi_bvalid;
    reg                             axi_arready;
    reg [C_S_AXI_DATA_WIDTH-1 : 0]  axi_rdata;
    reg [1:0]                       axi_rresp;
    reg                             axi_rvalid;

    assign S_AXI_AWREADY = axi_awready;
    assign S_AXI_WREADY  = axi_wready;
    assign S_AXI_BRESP   = axi_bresp;
    assign S_AXI_BVALID  = axi_bvalid;
    assign S_AXI_ARREADY = axi_arready;
    assign S_AXI_RDATA   = axi_rdata;
    assign S_AXI_RRESP   = axi_rresp;
    assign S_AXI_RVALID  = axi_rvalid;

    // Internal Control Registers
    reg [6:0] reg_addr;        // Offset 0x00: {bit_select, challenge}
    reg       reg_en;          // Offset 0x04: en
    reg       reg_conf_we;     // Strobe for RAM write
    reg [6:0] reg_conf_addr;
    reg [3:0] reg_conf_wdata;
    reg       reg_tmv_start;
    reg       en_d;
    (* ASYNC_REG = "TRUE" *) reg resp_meta, resp_sync;
    wire      tmv_done;

    wire puf_resp_bit;
    wire tmv_voted_bit;

    // Write Channel Logic
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            axi_awready    <= 1'b0;
            axi_wready     <= 1'b0;
            axi_bvalid     <= 1'b0;
            axi_bresp      <= 2'b00;
            reg_addr       <= 7'd0;
            reg_en         <= 1'b0;
            reg_conf_we    <= 1'b0;
            reg_conf_addr  <= 7'd0;
            reg_conf_wdata <= 4'd0;
            reg_tmv_start  <= 1'b0;
        end else begin
            reg_conf_we   <= 1'b0; // Auto-clear strobes
            reg_tmv_start <= 1'b0;

            if (!axi_awready && S_AXI_AWVALID && S_AXI_WVALID) begin
                axi_awready <= 1'b1;
                axi_wready  <= 1'b1;

                case (S_AXI_AWADDR[4:2])
                    3'b000: reg_addr <= S_AXI_WDATA[6:0];  // 0x00
                    3'b001: reg_en   <= S_AXI_WDATA[0];    // 0x04
                    3'b011: begin                          // 0x0C: RAM Write
                        reg_conf_we    <= 1'b1;
                        reg_conf_addr  <= S_AXI_WDATA[10:4];
                        reg_conf_wdata <= S_AXI_WDATA[3:0];
                    end
                    3'b101: reg_tmv_start <= 1'b1;         // 0x14: new TMV11 vote
                endcase
            end else begin
                axi_awready <= 1'b0;
                axi_wready  <= 1'b0;
            end

            if (axi_awready && S_AXI_AWVALID && axi_wready && S_AXI_WVALID && !axi_bvalid) begin
                axi_bvalid <= 1'b1;
                axi_bresp  <= 2'b00; // OKAY
            end else if (S_AXI_BREADY && axi_bvalid) begin
                axi_bvalid <= 1'b0;
            end
        end
    end

    // Read Channel Logic
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            axi_arready <= 1'b0;
            axi_rvalid  <= 1'b0;
            axi_rresp   <= 2'b00;
            axi_rdata   <= 32'd0;
        end else begin
            if (!axi_arready && S_AXI_ARVALID) begin
                axi_arready <= 1'b1;
            end else begin
                axi_arready <= 1'b0;
            end

            if (axi_arready && S_AXI_ARVALID && !axi_rvalid) begin
                axi_rvalid <= 1'b1;
                axi_rresp  <= 2'b00;
                case (S_AXI_ARADDR[4:2])
                    3'b000: axi_rdata <= {25'd0, reg_addr};
                    3'b001: axi_rdata <= {31'd0, reg_en};
                    3'b010: axi_rdata <= {31'd0, resp_sync};               // 0x08
                    3'b100: axi_rdata <= {30'd0, tmv_done, tmv_voted_bit}; // 0x10
                    default: axi_rdata <= 32'd0;
                endcase
            end else if (S_AXI_RREADY && axi_rvalid) begin
                axi_rvalid <= 1'b0;
            end
        end
    end

    // response synchroniser and en edge detector (one TMV sample per evaluation)
    always @(posedge S_AXI_ACLK) begin
        resp_meta <= puf_resp_bit;
        resp_sync <= resp_meta;
        en_d      <= reg_en;
    end

    c4tero_array u_array (
        .clk(S_AXI_ACLK),
        .en(reg_en),
        .challenge(reg_addr[5:0]),
        .bit_select(reg_addr[6]),
        .puf_resp(puf_resp_bit),
        .conf_we(reg_conf_we),
        .conf_waddr(reg_conf_addr),
        .conf_wdata(reg_conf_wdata),
        .conf_rdata(),
        .conf_override(1'b0),
        .conf_manual(3'd0),
        .eff_conf()
    );

    tmv11 u_tmv (
        .clk(S_AXI_ACLK),
        .rst(!S_AXI_ARESETN),
        .start(reg_tmv_start),
        .sample_valid(en_d & ~reg_en),       // en 1 -> 0: end of one evaluation
        .sample_bit(resp_sync),
        .voted_bit(tmv_voted_bit),
        .done(tmv_done)
    );

endmodule
