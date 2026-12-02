//=============================================================================
// Module: puf_meas
// Description: Measurement unit. Runs N evaluations of one cell / Conf and
//              counts the ones. Each evaluation:
//                en = 0 for GAP_CYC        (cell returns to its static state)
//                en = 1 for the waiting time (6 ms nominal / 0.1 ms short)
//                sample the synchronised response, en = 0
// Reference: IEEE TCSI 72(2), 2025, Sec. III-B (waiting times 6 ms / 0.1 ms,
//            500 evaluations per cell and configuration).
//
// The response is asynchronous to clk (it comes from a free-running TERO
// loop), so it passes a 2-FF synchroniser before being used. The path into
// the first FF is declared false in the XDC.
//=============================================================================

`timescale 1ns / 1ps

module puf_meas #(
    parameter integer GAP_CYC   = 100,      // 1 us  @ 100 MHz
    parameter integer LONG_CYC  = 600000,   // 6 ms  @ 100 MHz
    parameter integer SHORT_CYC = 10000     // 0.1 ms @ 100 MHz
)(
    input  wire        clk,
    input  wire        rst,
    // request (sampled when start = 1 and busy = 0)
    input  wire        start,
    input  wire [6:0]  addr,          // {bit_select, cell}
    input  wire        use_ram,       // 1: Conf from Conf memory, 0: conf below
    input  wire [2:0]  conf,
    input  wire        wait_short,
    input  wire [15:0] nreads,        // >= 1
    input  wire [6:0]  idle_addr,     // array address while idle (Conf memory reads)
    output reg         busy,
    output reg         done,          // 1-cycle pulse
    output reg  [15:0] ones,
    output reg         smp_valid,     // 1-cycle pulse per evaluation
    output reg         smp_bit,
    // array side
    output reg         arr_en,
    output wire [5:0]  arr_challenge,
    output wire        arr_bit_select,
    output wire        arr_override,
    output wire [2:0]  arr_conf,
    input  wire        arr_resp
);

    // 2-FF synchroniser for the asynchronous PUF response
    (* ASYNC_REG = "TRUE" *) reg resp_meta = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg resp_sync = 1'b0;
    always @(posedge clk) begin
        resp_meta <= arr_resp;
        resp_sync <= resp_meta;
    end

    localparam S_IDLE = 2'd0, S_GAP = 2'd1, S_EN = 2'd2, S_SAMPLE = 2'd3;
    reg [1:0]  state;
    reg [19:0] timer;
    reg [15:0] cnt;
    reg [6:0]  r_addr;
    reg        r_use_ram;
    reg [2:0]  r_conf;
    reg        r_short;
    reg [15:0] r_n;

    assign arr_challenge  = busy ? r_addr[5:0] : idle_addr[5:0];
    assign arr_bit_select = busy ? r_addr[6]   : idle_addr[6];
    assign arr_override   = busy ? ~r_use_ram  : 1'b0;
    assign arr_conf       = r_conf;

    wire [19:0] wait_cyc = r_short ? SHORT_CYC : LONG_CYC;

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_IDLE;
            busy      <= 1'b0;
            done      <= 1'b0;
            ones      <= 16'd0;
            smp_valid <= 1'b0;
            smp_bit   <= 1'b0;
            arr_en    <= 1'b0;
            timer     <= 20'd0;
            cnt       <= 16'd0;
            r_addr    <= 7'd0;
            r_use_ram <= 1'b1;
            r_conf    <= 3'd0;
            r_short   <= 1'b0;
            r_n       <= 16'd1;
        end else begin
            done      <= 1'b0;
            smp_valid <= 1'b0;
            case (state)
                S_IDLE: begin
                    arr_en <= 1'b0;
                    if (start) begin
                        busy      <= 1'b1;
                        r_addr    <= addr;
                        r_use_ram <= use_ram;
                        r_conf    <= conf;
                        r_short   <= wait_short;
                        r_n       <= (nreads == 16'd0) ? 16'd1 : nreads;
                        cnt       <= 16'd0;
                        ones      <= 16'd0;
                        timer     <= 20'd0;
                        state     <= S_GAP;
                    end
                end
                S_GAP: begin                       // en low between evaluations
                    arr_en <= 1'b0;
                    if (timer >= GAP_CYC - 1) begin
                        timer  <= 20'd0;
                        arr_en <= 1'b1;
                        state  <= S_EN;
                    end else
                        timer <= timer + 1'b1;
                end
                S_EN: begin                        // transient race + waiting time
                    if (timer >= wait_cyc - 1) begin
                        timer <= 20'd0;
                        state <= S_SAMPLE;
                    end else
                        timer <= timer + 1'b1;
                end
                S_SAMPLE: begin
                    arr_en    <= 1'b0;
                    smp_valid <= 1'b1;
                    smp_bit   <= resp_sync;
                    ones      <= ones + resp_sync;
                    cnt       <= cnt + 1'b1;
                    if (cnt + 1'b1 >= r_n) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        state <= S_IDLE;
                    end else
                        state <= S_GAP;
                end
            endcase
        end
    end

endmodule
