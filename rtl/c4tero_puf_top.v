//=============================================================================
// Module: c4tero_puf_top
// Description: Top level for the Digilent Basys-3 (Artix-7 XC7A35T-1CPG236C).
//   * 64-cell C4TERO array with Conf memory     (base paper)
//   * measurement unit, UART protocol, TMV11    (base paper test procedure)
//   * XADC monitor + calibration engine         (novelty: on-chip,
//     key-consistent recalibration triggered by temperature/voltage drift)
//
// Board controls
//   btnC  reset                btnU  100x toggle test (7-seg shows count)
//   btnL  on-chip enrollment   btnR  recalibrate now     btnD  auto mode on/off
//   sw[5:0] cell, sw[6] bit, sw[9:7] Conf, sw[10] = 1: toggle test uses these
//   sw[15:14] display: 00 toggle count (C), 01 die temperature degC (t),
//                      10 entries fixed by last recalibration (r), 11 engine progress (P)
//   LEDs: 0 last bit, 1 forced Conf, 2 host busy, 3 engine busy, 4 auto mode,
//         5 drift, 6 XADC valid, 7 0.1 ms mode, 13:8 engine progress, 14 en, 15 heartbeat
//=============================================================================

`timescale 1ns / 1ps

module c4tero_puf_top #(
    // Real-hardware defaults. Testbenches override these to run faster.
    parameter integer CLKS_PER_BIT = 868,        // 115200 baud @ 100 MHz
    parameter integer GAP_CYC      = 100,        // 1 us
    parameter integer LONG_CYC     = 600000,     // 6 ms
    parameter integer SHORT_CYC    = 10000,      // 0.1 ms
    parameter integer CAL_N        = 500,
    parameter integer RECAL_N      = 64,
    parameter integer CONFIRM_N    = 15,
    parameter integer XADC_PERIOD  = 1000000,    // 10 ms
    parameter integer DEBOUNCE_CYC = 1000000,    // 10 ms
    parameter integer CHIP_SEED    = 1,          // behavioural model only
    parameter real    MODEL_TCOL_K = 2.0e5,      // behavioural model only
    parameter         XADC_SIM_FILE = "xadc_stim.txt"
)(
    input  wire        clk,
    input  wire        btnC,
    input  wire        btnU,
    input  wire        btnL,
    input  wire        btnR,
    input  wire        btnD,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,
    output wire [3:0]  an,
    input  wire        RsRx,
    output wire        RsTx
);

    //-------------------------------------------------------------------------
    // reset and buttons
    //-------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg rst_m = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg rst   = 1'b1;
    always @(posedge clk) begin
        rst_m <= btnC;
        rst   <= rst_m;
    end

    wire p_toggle, p_enroll, p_recal, p_auto;
    debounce #(.STABLE_CYC(DEBOUNCE_CYC)) u_db_u (.clk(clk), .rst(rst), .btn(btnU), .pressed(p_toggle));
    debounce #(.STABLE_CYC(DEBOUNCE_CYC)) u_db_l (.clk(clk), .rst(rst), .btn(btnL), .pressed(p_enroll));
    debounce #(.STABLE_CYC(DEBOUNCE_CYC)) u_db_r (.clk(clk), .rst(rst), .btn(btnR), .pressed(p_recal));
    debounce #(.STABLE_CYC(DEBOUNCE_CYC)) u_db_d (.clk(clk), .rst(rst), .btn(btnD), .pressed(p_auto));

    (* ASYNC_REG = "TRUE" *) reg [15:0] sw_m = 16'd0;
    (* ASYNC_REG = "TRUE" *) reg [15:0] sw_s = 16'd0;
    always @(posedge clk) begin
        sw_m <= sw;
        sw_s <= sw_m;
    end

    reg [26:0] hb;
    always @(posedge clk) hb <= rst ? 27'd0 : hb + 1'b1;

    //-------------------------------------------------------------------------
    // UART
    //-------------------------------------------------------------------------
    wire       rx_dv;
    wire [7:0] rx_byte;
    wire       tx_start, tx_active, tx_done;
    wire [7:0] tx_byte;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart_rx (
        .clk(clk), .rst(rst), .rx_serial(RsRx), .rx_dv(rx_dv), .rx_byte(rx_byte));
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart_tx (
        .clk(clk), .rst(rst), .tx_start(tx_start), .tx_data(tx_byte),
        .tx_active(tx_active), .tx_serial(RsTx), .tx_done(tx_done));

    //-------------------------------------------------------------------------
    // array + measurement unit
    //-------------------------------------------------------------------------
    wire        arr_en, arr_bitsel, arr_override, arr_resp;
    wire [5:0]  arr_chal;
    wire [2:0]  arr_conf, eff_conf;
    wire [3:0]  ram_rdata;

    // request bundle (owner = engine while it is busy, otherwise host)
    wire        m_start, m_use_ram, m_short;
    wire [6:0]  m_addr, idle_addr;
    wire [2:0]  m_conf;
    wire [15:0] m_n;
    wire        ram_we;
    wire [3:0]  ram_wdata;

    wire        m_busy, m_done, smp_valid, smp_bit;
    wire [15:0] m_ones;

    c4tero_array #(.CHIP_SEED(CHIP_SEED), .MODEL_TCOL_K(MODEL_TCOL_K)) u_array (
        .clk(clk),
        .en(arr_en), .challenge(arr_chal), .bit_select(arr_bitsel), .puf_resp(arr_resp),
        .conf_we(ram_we), .conf_waddr(idle_addr), .conf_wdata(ram_wdata), .conf_rdata(ram_rdata),
        .conf_override(arr_override), .conf_manual(arr_conf), .eff_conf(eff_conf));

    puf_meas #(.GAP_CYC(GAP_CYC), .LONG_CYC(LONG_CYC), .SHORT_CYC(SHORT_CYC)) u_meas (
        .clk(clk), .rst(rst),
        .start(m_start), .addr(m_addr), .use_ram(m_use_ram), .conf(m_conf),
        .wait_short(m_short), .nreads(m_n), .idle_addr(idle_addr),
        .busy(m_busy), .done(m_done), .ones(m_ones), .smp_valid(smp_valid), .smp_bit(smp_bit),
        .arr_en(arr_en), .arr_challenge(arr_chal), .arr_bit_select(arr_bitsel),
        .arr_override(arr_override), .arr_conf(arr_conf), .arr_resp(arr_resp));

    //-------------------------------------------------------------------------
    // TMV11
    //-------------------------------------------------------------------------
    wire tmv_start, tmv_voted, tmv_done;
    tmv11 u_tmv11 (
        .clk(clk), .rst(rst), .start(tmv_start),
        .sample_valid(smp_valid), .sample_bit(smp_bit),
        .voted_bit(tmv_voted), .done(tmv_done));

    //-------------------------------------------------------------------------
    // XADC monitor (novelty)
    //-------------------------------------------------------------------------
    wire [11:0] temp_code, vccint_code, vccaux_code;
    wire        xadc_valid;
    xadc_monitor #(.PERIOD_CYC(XADC_PERIOD), .SIM_FILE(XADC_SIM_FILE)) u_xadc (
        .clk(clk), .rst(rst), .temp_code(temp_code), .vccint_code(vccint_code),
        .vccaux_code(vccaux_code), .valid(xadc_valid));

    //-------------------------------------------------------------------------
    // host controller
    //-------------------------------------------------------------------------
    wire        c_m_start, c_m_use_ram, c_m_short, c_ram_we;
    wire [6:0]  c_m_addr, c_ram_addr;
    wire [2:0]  c_m_conf;
    wire [15:0] c_m_n;
    wire [3:0]  c_ram_wdata;
    wire        eng_enroll, eng_recal, auto_en, host_idle, ctrl_busy;
    wire [11:0] thr_temp, thr_vccint;
    wire [7:0]  toggle_count;
    wire        last_bit, wait_short_mode, override_en;
    wire [2:0]  override_conf;

    wire        eng_busy, eng_done, eng_last_recal, ref_valid, drift;
    wire [7:0]  st_unstable, st_fixed, st_failed, st_events;
    wire [11:0] temp_ref, vccint_ref;
    wire [6:0]  progress;

    puf_controller u_ctrl (
        .clk(clk), .rst(rst),
        .rx_dv(rx_dv), .rx_byte(rx_byte), .tx_start(tx_start), .tx_byte(tx_byte), .tx_active(tx_active),
        .btn_toggle(p_toggle), .btn_recal(p_recal), .btn_enroll(p_enroll), .btn_auto(p_auto),
        .manual_en(sw_s[10]), .manual_addr({sw_s[6], sw_s[5:0]}), .manual_conf(sw_s[9:7]),
        .m_start(c_m_start), .m_addr(c_m_addr), .m_use_ram(c_m_use_ram), .m_conf(c_m_conf),
        .m_short(c_m_short), .m_n(c_m_n), .m_busy(m_busy), .m_done(m_done), .m_ones(m_ones),
        .ram_addr(c_ram_addr), .ram_we(c_ram_we), .ram_wdata(c_ram_wdata), .ram_rdata(ram_rdata),
        .tmv_start(tmv_start), .tmv_voted(tmv_voted), .tmv_done(tmv_done),
        .eng_enroll(eng_enroll), .eng_recal(eng_recal), .auto_en(auto_en),
        .thr_temp(thr_temp), .thr_vccint(thr_vccint), .host_idle(host_idle),
        .eng_busy(eng_busy), .eng_done(eng_done),
        .st_unstable(st_unstable), .st_fixed(st_fixed), .st_failed(st_failed), .st_events(st_events),
        .temp_ref(temp_ref), .ref_valid(ref_valid), .drift(drift),
        .temp_code(temp_code), .vccint_code(vccint_code), .vccaux_code(vccaux_code),
        .toggle_count(toggle_count), .last_bit(last_bit), .wait_short_mode(wait_short_mode),
        .override_en(override_en), .override_conf(override_conf), .busy(ctrl_busy));

    //-------------------------------------------------------------------------
    // calibration engine (novelty)
    //-------------------------------------------------------------------------
    wire        e_m_start, e_m_short, e_ram_we;
    wire [6:0]  e_m_addr, e_ram_addr;
    wire [2:0]  e_m_conf;
    wire [15:0] e_m_n;
    wire [3:0]  e_ram_wdata;

    calib_engine #(.CAL_N(CAL_N), .RECAL_N(RECAL_N), .CONFIRM_N(CONFIRM_N)) u_engine (
        .clk(clk), .rst(rst),
        .start_enroll(eng_enroll), .start_recal(eng_recal), .auto_en(auto_en), .host_idle(host_idle),
        .thr_temp(thr_temp), .thr_vccint(thr_vccint),
        .xadc_valid(xadc_valid), .temp_code(temp_code), .vccint_code(vccint_code),
        .busy(eng_busy), .done(eng_done), .last_was_recal(eng_last_recal),
        .st_unstable(st_unstable), .st_fixed(st_fixed), .st_failed(st_failed), .st_events(st_events),
        .temp_ref(temp_ref), .vccint_ref(vccint_ref), .ref_valid(ref_valid), .progress(progress),
        .drift(drift),
        .m_start(e_m_start), .m_addr(e_m_addr), .m_conf(e_m_conf), .m_short(e_m_short), .m_n(e_m_n),
        .m_busy(m_busy), .m_done(m_done), .m_ones(m_ones),
        .ram_addr(e_ram_addr), .ram_we(e_ram_we), .ram_wdata(e_ram_wdata), .ram_rdata(ram_rdata));

    // owner multiplexer
    assign m_start   = eng_busy ? e_m_start   : c_m_start;
    assign m_addr    = eng_busy ? e_m_addr    : c_m_addr;
    assign m_use_ram = eng_busy ? 1'b0        : c_m_use_ram;
    assign m_conf    = eng_busy ? e_m_conf    : c_m_conf;
    assign m_short   = eng_busy ? e_m_short   : c_m_short;
    assign m_n       = eng_busy ? e_m_n       : c_m_n;
    assign idle_addr = eng_busy ? e_ram_addr  : c_ram_addr;
    assign ram_we    = eng_busy ? e_ram_we    : c_ram_we;
    assign ram_wdata = eng_busy ? e_ram_wdata : c_ram_wdata;

    //-------------------------------------------------------------------------
    // display and LEDs
    //-------------------------------------------------------------------------
    wire [20:0] tmul   = temp_code * 9'd504;                // degC = code*503.975/4096 - 273.15
    wire [9:0]  tdeg   = tmul[20:12];
    wire [9:0]  temp_c = (tdeg > 10'd273) ? (tdeg - 10'd273) : 10'd0;

    reg  [11:0] disp_val;
    reg  [6:0]  disp_letter;
    always @(*) begin
        case (sw_s[15:14])
            2'b00:   begin disp_val = {4'd0, toggle_count}; disp_letter = 7'b1000110; end // C
            2'b01:   begin disp_val = {2'd0, temp_c};       disp_letter = 7'b0000111; end // t
            2'b10:   begin disp_val = {4'd0, st_fixed};     disp_letter = 7'b0101111; end // r
            default: begin disp_val = {5'd0, progress};     disp_letter = 7'b0001100; end // P
        endcase
    end

    seg7_display u_display (
        .clk(clk), .rst(rst), .val(disp_val), .hex_mode(1'b0), .letter(disp_letter),
        .seg(seg), .an(an));

    assign led[0]    = last_bit;
    assign led[1]    = override_en;
    assign led[2]    = ctrl_busy;
    assign led[3]    = eng_busy;
    assign led[4]    = auto_en;
    assign led[5]    = drift;
    assign led[6]    = xadc_valid;
    assign led[7]    = wait_short_mode;
    assign led[13:8] = progress[5:0];
    assign led[14]   = arr_en;
    assign led[15]   = hb[26];

endmodule
