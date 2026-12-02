//=============================================================================
// Module: puf_controller
// Description: UART command decoder for the C4TERO PUF (protocol v2).
//              All array access goes through puf_meas; the calibration engine
//              owns the array while it is busy (see c4tero_puf_top).
//
// Protocol (115200 8N1). A = 7-bit entry address {bit_select, cell}.
//   0x00-0x7F       single evaluation of entry cmd[6:0], raw bit (no f)  -> 1 byte
//   0x80 A D        write Conf memory entry A <= D[3:0] = {f, Conf}       -> 0x55
//   0x81 A          read Conf memory entry A                              -> {0000, f, Conf}
//   0x90            100-evaluation toggle test (switch/last address)      -> count
//   0x91 A B Nh Nl  N evaluations of cell A[5:0], Conf B[2:0],
//                   wait A[6] (1 = 0.1 ms, 0 = 6 ms)                       -> ones (2 bytes, MSB first)
//   0xA1 A          TMV11 key bit of entry A (majority of 11 at 6 ms) ^ f -> 1 byte
//   0xB0            toggle single-read waiting time (6 ms / 0.1 ms)       -> new mode
//   0xC0-0xC7       force Conf = cmd[2:0] for single reads                 -> 0xAA
//   0xDF            stop forcing Conf                                     -> 0xAA
//   0xE0            128-bit key, one evaluation per bit, f applied        -> 16 bytes
//   0xE1            128-bit key, TMV11 per bit, f applied                 -> 16 bytes
//   0xF0            XADC codes: temp, VCCINT, VCCAUX (2 bytes each)       -> 6 bytes
//   0xF2            on-chip enrollment (Fig. 6), ~26 min at N = 500       -> 0x5A when done
//   0xF3            key-consistent recalibration now                      -> unstable, fixed, failed
//   0xF4 H L        temperature drift threshold (XADC codes)              -> 0x55
//   0xF5 X          automatic recalibration on drift: X[0]                -> 0x55
//   0xF6            status (8 bytes, see sw/uart_interface.py)
//   0xF7 H L        VCCINT drift threshold (XADC codes)                   -> 0x55
//   0xFF            ping                                                  -> 0xC4
//   other           -> 0xEE
// Key bit k (k = 0..127) is entry k: cell k mod 64, bit_select k / 64;
// byte k/8, bit k mod 8 (LSB first).
//=============================================================================

`timescale 1ns / 1ps

module puf_controller (
    input  wire        clk,
    input  wire        rst,
    // UART
    input  wire        rx_dv,
    input  wire [7:0]  rx_byte,
    output reg         tx_start,
    output reg  [7:0]  tx_byte,
    input  wire        tx_active,
    // board controls (single-cycle pulses / levels)
    input  wire        btn_toggle,
    input  wire        btn_recal,
    input  wire        btn_enroll,
    input  wire        btn_auto,
    input  wire        manual_en,       // switch: use manual address/Conf for the toggle test
    input  wire [6:0]  manual_addr,
    input  wire [2:0]  manual_conf,
    // measurement unit / Conf memory
    output reg         m_start,
    output reg  [6:0]  m_addr,
    output reg         m_use_ram,
    output reg  [2:0]  m_conf,
    output reg         m_short,
    output reg  [15:0] m_n,
    input  wire        m_busy,
    input  wire        m_done,
    input  wire [15:0] m_ones,
    output reg  [6:0]  ram_addr,
    output reg         ram_we,
    output reg  [3:0]  ram_wdata,
    input  wire [3:0]  ram_rdata,
    // TMV11
    output reg         tmv_start,
    input  wire        tmv_voted,
    input  wire        tmv_done,
    // calibration engine
    output reg         eng_enroll,
    output reg         eng_recal,
    output reg         auto_en,
    output reg  [11:0] thr_temp,
    output reg  [11:0] thr_vccint,
    output wire        host_idle,
    input  wire        eng_busy,
    input  wire        eng_done,
    input  wire [7:0]  st_unstable,
    input  wire [7:0]  st_fixed,
    input  wire [7:0]  st_failed,
    input  wire [7:0]  st_events,
    input  wire [11:0] temp_ref,
    input  wire        ref_valid,
    input  wire        drift,
    input  wire [11:0] temp_code,
    input  wire [11:0] vccint_code,
    input  wire [11:0] vccaux_code,
    // status
    output reg  [7:0]  toggle_count,
    output reg         last_bit,
    output reg         wait_short_mode,
    output reg         override_en,
    output reg  [2:0]  override_conf,
    output wire        busy
);

    localparam [4:0]
        S_IDLE = 5'd0,  S_ARG  = 5'd1,  S_EXEC = 5'd2,
        X_MEAS = 5'd3,  X_MEAS_W = 5'd4,
        X_RD   = 5'd5,  X_RD2  = 5'd6,
        X_TMV  = 5'd7,  X_TMV_W = 5'd8,
        K_ADDR = 5'd9,  K_F    = 5'd10, K_W = 5'd11,
        X_ENG_W = 5'd12,
        S_SEND = 5'd13, S_SEND_W1 = 5'd14, S_SEND_W2 = 5'd15;

    // what to do when a measurement finishes
    localparam [1:0] R_BIT = 2'd0, R_COUNT8 = 2'd1, R_COUNT16 = 2'd2;

    reg [4:0]  state;
    reg [7:0]  cmd;
    reg [7:0]  arg [0:3];
    reg [2:0]  nargs, argi;
    reg        silent;               // command came from a button: no UART reply
    reg [1:0]  mres;
    reg [6:0]  last_addr;
    reg        key_tmv;
    reg [6:0]  kidx;
    reg        kf;
    reg [7:0]  buf_ [0:15];
    reg [4:0]  tx_len, tx_idx;
    integer    q;

    assign host_idle = (state == S_IDLE);
    assign busy      = (state != S_IDLE);

    // number of argument bytes for each command
    function [2:0] args_of;
        input [7:0] c;
        begin
            case (c)
                8'h80: args_of = 3'd2;
                8'h81, 8'hA1, 8'hF5: args_of = 3'd1;
                8'h91: args_of = 3'd4;
                8'hF4, 8'hF7: args_of = 3'd2;
                default: args_of = 3'd0;
            endcase
        end
    endfunction

    task send1;
        input [7:0] b;
        begin
            buf_[0] <= b;
            tx_len  <= 5'd1;
            tx_idx  <= 5'd0;
            state   <= silent ? S_IDLE : S_SEND;
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            state           <= S_IDLE;
            cmd             <= 8'd0;
            nargs           <= 3'd0;
            argi            <= 3'd0;
            silent          <= 1'b0;
            mres            <= R_BIT;
            last_addr       <= 7'd0;
            key_tmv         <= 1'b0;
            kidx            <= 7'd0;
            kf              <= 1'b0;
            tx_len          <= 5'd0;
            tx_idx          <= 5'd0;
            tx_start        <= 1'b0;
            tx_byte         <= 8'd0;
            m_start         <= 1'b0;
            m_addr          <= 7'd0;
            m_use_ram       <= 1'b1;
            m_conf          <= 3'd0;
            m_short         <= 1'b0;
            m_n             <= 16'd1;
            ram_addr        <= 7'd0;
            ram_we          <= 1'b0;
            ram_wdata       <= 4'd0;
            tmv_start       <= 1'b0;
            eng_enroll      <= 1'b0;
            eng_recal       <= 1'b0;
            auto_en         <= 1'b0;
            thr_temp        <= 12'd81;     // ~10 degC
            thr_vccint      <= 12'd41;     // ~30 mV
            toggle_count    <= 8'd0;
            last_bit        <= 1'b0;
            wait_short_mode <= 1'b0;
            override_en     <= 1'b0;
            override_conf   <= 3'd0;
            for (q = 0; q < 4; q = q + 1)  arg[q]  <= 8'd0;
            for (q = 0; q < 16; q = q + 1) buf_[q] <= 8'd0;
        end else begin
            tx_start   <= 1'b0;
            m_start    <= 1'b0;
            ram_we     <= 1'b0;
            tmv_start  <= 1'b0;
            eng_enroll <= 1'b0;
            eng_recal  <= 1'b0;

            case (state)
            //-----------------------------------------------------------------
            S_IDLE: begin
                if (rx_dv) begin
                    cmd    <= rx_byte;
                    silent <= 1'b0;
                    nargs  <= args_of(rx_byte);
                    argi   <= 3'd0;
                    state  <= (args_of(rx_byte) != 3'd0) ? S_ARG : S_EXEC;
                end else if (btn_toggle) begin
                    cmd <= 8'h90; silent <= 1'b1; state <= S_EXEC;
                end else if (btn_recal) begin
                    cmd <= 8'hF3; silent <= 1'b1; state <= S_EXEC;
                end else if (btn_enroll) begin
                    cmd <= 8'hF2; silent <= 1'b1; state <= S_EXEC;
                end else if (btn_auto) begin
                    auto_en <= ~auto_en;
                end
            end
            S_ARG: if (rx_dv) begin
                arg[argi] <= rx_byte;
                argi      <= argi + 1'b1;
                if (argi + 1'b1 == nargs) state <= S_EXEC;
            end

            //-----------------------------------------------------------------
            // wait until the engine and the measurement unit are free
            //-----------------------------------------------------------------
            S_EXEC: if (!eng_busy && !m_busy) begin
                if (cmd[7] == 1'b0) begin                       // single evaluation
                    last_addr <= cmd[6:0];
                    m_addr    <= cmd[6:0];
                    m_use_ram <= ~override_en;
                    m_conf    <= override_conf;
                    m_short   <= wait_short_mode;
                    m_n       <= 16'd1;
                    mres      <= R_BIT;
                    m_start   <= 1'b1;
                    state     <= X_MEAS_W;
                end else case (cmd)
                    8'h80: begin
                        ram_addr  <= arg[0][6:0];
                        ram_wdata <= arg[1][3:0];
                        ram_we    <= 1'b1;
                        send1(8'h55);
                    end
                    8'h81: begin
                        ram_addr <= arg[0][6:0];
                        state    <= X_RD;
                    end
                    8'h90: begin
                        m_addr    <= manual_en ? manual_addr : last_addr;
                        m_use_ram <= manual_en ? 1'b0 : ~override_en;
                        m_conf    <= manual_en ? manual_conf : override_conf;
                        m_short   <= wait_short_mode;
                        m_n       <= 16'd100;
                        mres      <= R_COUNT8;
                        m_start   <= 1'b1;
                        state     <= X_MEAS_W;
                    end
                    8'h91: begin
                        m_addr    <= {1'b0, arg[0][5:0]};
                        m_use_ram <= 1'b0;
                        m_conf    <= arg[1][2:0];
                        m_short   <= arg[0][6];
                        m_n       <= {arg[2], arg[3]};
                        mres      <= R_COUNT16;
                        m_start   <= 1'b1;
                        state     <= X_MEAS_W;
                    end
                    8'hA1: begin
                        ram_addr <= arg[0][6:0];
                        state    <= X_TMV;
                    end
                    8'hB0: begin
                        wait_short_mode <= ~wait_short_mode;
                        send1({7'd0, ~wait_short_mode});
                    end
                    8'hC0, 8'hC1, 8'hC2, 8'hC3, 8'hC4, 8'hC5, 8'hC6, 8'hC7: begin
                        override_en   <= 1'b1;
                        override_conf <= cmd[2:0];
                        send1(8'hAA);
                    end
                    8'hDF: begin
                        override_en <= 1'b0;
                        send1(8'hAA);
                    end
                    8'hE0, 8'hE1: begin
                        key_tmv <= cmd[0];
                        kidx    <= 7'd0;
                        for (q = 0; q < 16; q = q + 1) buf_[q] <= 8'd0;
                        state   <= K_ADDR;
                    end
                    8'hF0: begin
                        buf_[0] <= {4'd0, temp_code[11:8]};   buf_[1] <= temp_code[7:0];
                        buf_[2] <= {4'd0, vccint_code[11:8]}; buf_[3] <= vccint_code[7:0];
                        buf_[4] <= {4'd0, vccaux_code[11:8]}; buf_[5] <= vccaux_code[7:0];
                        tx_len  <= 5'd6;
                        tx_idx  <= 5'd0;
                        state   <= S_SEND;
                    end
                    8'hF2: begin
                        eng_enroll <= 1'b1;
                        state      <= X_ENG_W;
                    end
                    8'hF3: begin
                        eng_recal <= 1'b1;
                        state     <= X_ENG_W;
                    end
                    8'hF4: begin
                        thr_temp <= {arg[0][3:0], arg[1]};
                        send1(8'h55);
                    end
                    8'hF5: begin
                        auto_en <= arg[0][0];
                        send1(8'h55);
                    end
                    8'hF6: begin
                        buf_[0] <= {5'd0, ref_valid, eng_busy, auto_en};
                        buf_[1] <= st_events;
                        buf_[2] <= st_unstable;
                        buf_[3] <= st_fixed;
                        buf_[4] <= st_failed;
                        buf_[5] <= {4'd0, temp_ref[11:8]};
                        buf_[6] <= temp_ref[7:0];
                        buf_[7] <= {7'd0, drift};
                        tx_len  <= 5'd8;
                        tx_idx  <= 5'd0;
                        state   <= S_SEND;
                    end
                    8'hF7: begin
                        thr_vccint <= {arg[0][3:0], arg[1]};
                        send1(8'h55);
                    end
                    8'hFF: send1(8'hC4);
                    default: send1(8'hEE);
                endcase
            end

            //-----------------------------------------------------------------
            X_MEAS_W: if (m_done) begin
                case (mres)
                    R_BIT: begin
                        last_bit <= m_ones[0];
                        send1({7'd0, m_ones[0]});
                    end
                    R_COUNT8: begin
                        toggle_count <= m_ones[7:0];
                        send1(m_ones[7:0]);
                    end
                    default: begin
                        buf_[0] <= m_ones[15:8];
                        buf_[1] <= m_ones[7:0];
                        tx_len  <= 5'd2;
                        tx_idx  <= 5'd0;
                        state   <= silent ? S_IDLE : S_SEND;
                    end
                endcase
            end

            X_RD:  state <= X_RD2;                   // RAM address settles
            X_RD2: send1({4'd0, ram_rdata});

            X_TMV: begin                             // f is valid now
                kf        <= ram_rdata[3];
                m_addr    <= ram_addr;
                m_use_ram <= 1'b1;
                m_short   <= 1'b0;
                m_n       <= 16'd11;
                tmv_start <= 1'b1;
                m_start   <= 1'b1;
                state     <= X_TMV_W;
            end
            X_TMV_W: if (tmv_done && !m_busy && !m_start) begin
                last_bit <= tmv_voted ^ kf;
                send1({7'd0, tmv_voted ^ kf});
            end

            //-------------------------- 128-bit key --------------------------
            K_ADDR: begin
                ram_addr <= kidx;
                state    <= K_F;
            end
            K_F: begin
                kf        <= ram_rdata[3];
                m_addr    <= kidx;
                m_use_ram <= 1'b1;
                m_short   <= 1'b0;                   // nominal 6 ms
                m_n       <= key_tmv ? 16'd11 : 16'd1;
                tmv_start <= key_tmv;
                m_start   <= 1'b1;
                state     <= K_W;
            end
            K_W: if ((key_tmv ? tmv_done : m_done) && !m_start && !m_busy) begin
                buf_[kidx[6:3]][kidx[2:0]] <= (key_tmv ? tmv_voted : m_ones[0]) ^ kf;
                if (kidx == 7'd127) begin
                    tx_len <= 5'd16;
                    tx_idx <= 5'd0;
                    state  <= S_SEND;
                end else begin
                    kidx  <= kidx + 1'b1;
                    state <= K_ADDR;
                end
            end

            //---------------------- calibration engine -----------------------
            X_ENG_W: if (eng_done) begin
                if (cmd == 8'hF2)
                    send1(8'h5A);
                else begin
                    buf_[0] <= st_unstable;
                    buf_[1] <= st_fixed;
                    buf_[2] <= st_failed;
                    tx_len  <= 5'd3;
                    tx_idx  <= 5'd0;
                    state   <= silent ? S_IDLE : S_SEND;
                end
            end

            //--------------------------- UART send ---------------------------
            S_SEND: begin
                if (tx_idx == tx_len)
                    state <= S_IDLE;
                else if (!tx_active) begin
                    tx_byte  <= buf_[tx_idx];
                    tx_start <= 1'b1;
                    tx_idx   <= tx_idx + 1'b1;
                    state    <= S_SEND_W1;
                end
            end
            S_SEND_W1: if (tx_active)  state <= S_SEND_W2;
            S_SEND_W2: if (!tx_active) state <= S_SEND;

            default: state <= S_IDLE;
            endcase
        end
    end

endmodule
