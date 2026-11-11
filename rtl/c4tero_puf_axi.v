//=============================================================================
// Module: c4tero_puf_axi
// Description: AXI4-Lite Slave Peripheral for C4TERO PUF
// Reference: "C4TERO PUF", IEEE TCSI 2025 (Section IV, Figure 7)
// Register Map:
//   Offset 0x00 (R/W): [6:0] Address {bit_select, challenge[5:0]}
//   Offset 0x04 (R/W): [0]   Enable (en) pulse
//   Offset 0x08 (RO):  [0]   PUF Response bit (raw)
//   Offset 0x0C (WO):  [9:0] Config RAM Write {addr[6:0], conf[2:0]}
//   Offset 0x10 (RO):  [0]   TMV11 Voted bit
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
    reg [2:0] reg_conf_wdata;

    wire puf_resp_bit;
    wire tmv_voted_bit;
    wire active_clk;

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
            reg_conf_wdata <= 3'd0;
        end else begin
            reg_conf_we <= 1'b0; // Auto-clear strobe

            if (!axi_awready && S_AXI_AWVALID && S_AXI_WVALID) begin
                axi_awready <= 1'b1;
                axi_wready  <= 1'b1;

                case (S_AXI_AWADDR[4:2])
                    3'b000: reg_addr <= S_AXI_WDATA[6:0];  // 0x00
                    3'b001: reg_en   <= S_AXI_WDATA[0];    // 0x04
                    3'b011: begin                          // 0x0C: RAM Write
                        reg_conf_we    <= 1'b1;
                        reg_conf_addr  <= S_AXI_WDATA[9:3];
                        reg_conf_wdata <= S_AXI_WDATA[2:0];
                    end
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
                    3'b010: axi_rdata <= {31'd0, puf_resp_bit};  // 0x08
                    3'b100: axi_rdata <= {31'd0, tmv_voted_bit}; // 0x10
                    default: axi_rdata <= 32'd0;
                endcase
            end else if (S_AXI_RREADY && axi_rvalid) begin
                axi_rvalid <= 1'b0;
            end
        end
    end

    // Instantiate C4TERO Array
    c4tero_array u_array (
        .clk(S_AXI_ACLK),
        .rst(!S_AXI_ARESETN),
        .en(reg_en),
        .challenge(reg_addr[5:0]),
        .bit_select(reg_addr[6]),
        .puf_resp(puf_resp_bit),
        .active_tero_clk(active_clk),
        .conf_we(reg_conf_we),
        .conf_addr(reg_conf_addr),
        .conf_wdata(reg_conf_wdata),
        .conf_rdata(),
        .conf_override(1'b0),
        .conf_manual(3'd0)
    );

    // Instantiate TMV11 Module
    tmv11 u_tmv (
        .clk(S_AXI_ACLK),
        .rst(!S_AXI_ARESETN),
        .start(!reg_en),
        .sample_valid(reg_en),
        .sample_bit(puf_resp_bit),
        .voted_bit(tmv_voted_bit),
        .done()
    );

endmodule
