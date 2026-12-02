//=============================================================================
// Testbench: tb_puf_top  (self-checking, behavioural cell model)
// Exercises the full Basys-3 top through its UART protocol:
//   1  ping                                  6  XADC readout
//   2  Conf memory write / read-back         7  on-chip enrollment, checked against
//   3  single evaluations                       an independent model of Fig. 6
//   4  0x91 bulk measurement                 8  key read (single and TMV11)
//   5  forced Conf                           9  temperature step -> XADC-triggered
//                                               recalibration -> key preserved
// Times are scaled (6 ms -> 4 us, 0.1 ms -> 0.2 us) and the cell model's
// time-to-collapse is scaled with them. Compile with -d C4TERO_BEHAV_SIM
// -d C4TERO_TEMP_SRC=tb_puf_top.env_temp (see scripts/run_sim.tcl).
//=============================================================================

`timescale 1ns / 1ps

module tb_puf_top;

    localparam integer CPB       = 8;
    localparam integer BIT_NS    = CPB * 10;
    localparam integer CAL_N     = 40;
    localparam real    RAMP_NS     = 130.0e6;   // ramp start, must match sim/xadc_stim.txt
    localparam real    RAMP_STEP   = 3.0e6;     // one 5 degC step every 3 ms
    localparam real    RAMP_END_NS = 154.0e6;
    localparam real    HOT_C       = 70.0;

    real env_temp = 25.0;                      // read by every cell model

    reg         clk = 1'b0;
    reg         btnC = 1'b1, btnU = 1'b0, btnL = 1'b0, btnR = 1'b0, btnD = 1'b0;
    reg  [15:0] sw = 16'h0000;
    wire [15:0] led;
    wire [6:0]  seg;
    wire [3:0]  an;
    reg         RsRx = 1'b1;
    wire        RsTx;

    always #5 clk = ~clk;

    c4tero_puf_top #(
        .CLKS_PER_BIT(CPB), .GAP_CYC(4), .LONG_CYC(400), .SHORT_CYC(20),
        .CAL_N(CAL_N), .RECAL_N(32), .CONFIRM_N(15),
        .XADC_PERIOD(2000), .DEBOUNCE_CYC(4), .CHIP_SEED(3),
        .MODEL_TCOL_K(150.0),                 // time-to-collapse scaled with the waits
        .XADC_SIM_FILE("xadc_stim.txt")
    ) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .btnL(btnL), .btnR(btnR), .btnD(btnD),
        .sw(sw), .led(led), .seg(seg), .an(an), .RsRx(RsRx), .RsTx(RsTx));

    //-------------------------------------------------------------------------
    // UART host
    //-------------------------------------------------------------------------
    integer errors = 0;

    task send_byte(input [7:0] b);
        integer k;
        begin
            RsRx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin RsRx = b[k]; #(BIT_NS); end
            RsRx = 1'b1; #(BIT_NS * 2);
        end
    endtask

    // always-on UART monitor: every byte the DUT sends goes into a FIFO
    reg [7:0] rxq [0:255];
    integer   rxq_wr = 0, rxq_rd = 0;
    reg [7:0] mon_b;
    integer   mk;
    always begin
        @(negedge RsTx);
        #(BIT_NS + BIT_NS / 2);
        for (mk = 0; mk < 8; mk = mk + 1) begin mon_b[mk] = RsTx; #(BIT_NS); end
        rxq[rxq_wr % 256] = mon_b;
        rxq_wr = rxq_wr + 1;
    end

    // take one byte from the FIFO, waiting up to timeout_ns
    task recv_byte(output [7:0] b, input real timeout_ns);
        real t_end;
        begin
            t_end = $realtime + timeout_ns;
            while (rxq_rd == rxq_wr && $realtime < t_end) #(BIT_NS);
            if (rxq_rd == rxq_wr) begin
                $display("ERROR %0t: UART receive timeout", $time);
                errors = errors + 1;
                b = 8'hXX;
            end else begin
                b = rxq[rxq_rd % 256];
                rxq_rd = rxq_rd + 1;
            end
        end
    endtask

    reg [7:0] r, r2, r3;
    reg [127:0] key_a, key_b, key_c, key_d;

    task check(input cond, input [8*96-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s", msg);
            end else
                $display("pass: %0s", msg);
        end
    endtask

    task read_key(input tmv, output [127:0] key);
        integer k;
        reg [7:0] b;
        begin
            send_byte(tmv ? 8'hE1 : 8'hE0);
            for (k = 0; k < 16; k = k + 1) begin
                recv_byte(b, 20.0e6);
                key[k*8 +: 8] = b;
            end
        end
    endtask

    function integer hd(input [127:0] a, input [127:0] b);
        integer k;
        begin
            hd = 0;
            for (k = 0; k < 128; k = k + 1) hd = hd + (a[k] ^ b[k]);
        end
    endfunction

    function integer pop(input [127:0] a);
        integer k;
        begin
            pop = 0;
            for (k = 0; k < 128; k = k + 1) pop = pop + a[k];
        end
    endfunction

    //-------------------------------------------------------------------------
    // independent reference of the paper's Fig. 6, checked at every cell
    //-------------------------------------------------------------------------
    function [2:0] g_ref(input [2:0] c, input integer k);   // ascending beta order
        reg [2:0] t [0:55];
        begin
            {t[0],t[1],t[2],t[3],t[4],t[5],t[6]}        = {3'd3,3'd1,3'd2,3'd4,3'd6,3'd7,3'd5};
            {t[7],t[8],t[9],t[10],t[11],t[12],t[13]}    = {3'd2,3'd0,3'd3,3'd4,3'd5,3'd6,3'd7};
            {t[14],t[15],t[16],t[17],t[18],t[19],t[20]} = {3'd1,3'd0,3'd3,3'd4,3'd5,3'd6,3'd7};
            {t[21],t[22],t[23],t[24],t[25],t[26],t[27]} = {3'd0,3'd5,3'd1,3'd2,3'd4,3'd6,3'd7};
            {t[28],t[29],t[30],t[31],t[32],t[33],t[34]} = {3'd5,3'd0,3'd1,3'd2,3'd3,3'd6,3'd7};
            {t[35],t[36],t[37],t[38],t[39],t[40],t[41]} = {3'd3,3'd4,3'd7,3'd1,3'd2,3'd0,3'd6};
            {t[42],t[43],t[44],t[45],t[46],t[47],t[48]} = {3'd7,3'd0,3'd1,3'd2,3'd3,3'd4,3'd5};
            {t[49],t[50],t[51],t[52],t[53],t[54],t[55]} = {3'd6,3'd5,3'd0,3'd1,3'd2,3'd3,3'd4};
            g_ref = t[c * 7 + k];
        end
    endfunction

    integer f_dump, sel_err = 0, cells_checked = 0, stable1 = 0, stable2 = 0;
    integer a [0:7];
    integer jj, e1, e2, amin;

    always @(posedge clk) begin
        if (dut.u_engine.state == 5'd8 && !dut.u_meas.busy) begin  // E_WR1: OC(i), OC(i+64) final
            for (jj = 0; jj < 8; jj = jj + 1) a[jj] = dut.u_engine.alpha[jj];
            // Fig. 6a: first Conf with alpha = 0, else the first minimum
            e1 = 0;
            for (jj = 7; jj >= 0; jj = jj - 1) if (a[jj] <= a[e1]) e1 = jj;
            for (jj = 7; jj >= 0; jj = jj - 1) if (a[jj] == 0) e1 = jj;
            // Fig. 6b: ascending-beta order G, first alpha = 0, else the first minimum
            e2 = g_ref(e1, 0);
            for (jj = 6; jj >= 0; jj = jj - 1) if (a[g_ref(e1, jj)] <= a[e2]) e2 = g_ref(e1, jj);
            for (jj = 6; jj >= 0; jj = jj - 1) if (a[g_ref(e1, jj)] == 0) e2 = g_ref(e1, jj);
            if (e1 != dut.u_engine.oc1 || e2 != dut.u_engine.oc2) begin
                sel_err = sel_err + 1;
                $display("FAIL cell %0d: engine OC=(%0d,%0d) reference=(%0d,%0d)",
                         dut.u_engine.cidx, dut.u_engine.oc1, dut.u_engine.oc2, e1, e2);
            end
            if (a[e1] == 0) stable1 = stable1 + 1;
            if (a[e2] == 0) stable2 = stable2 + 1;
            cells_checked = cells_checked + 1;
            $fwrite(f_dump, "%0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d\n", dut.u_engine.cidx,
                    a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7],
                    dut.u_engine.oc1, dut.u_engine.oc2);
        end
    end

    //-------------------------------------------------------------------------
    // test sequence
    //-------------------------------------------------------------------------
    integer k, n1, hd_noise, hd_drift, hd_after, hd_tmv;
    integer tot_unstable = 0, tot_fixed = 0, tot_failed = 0;

    // cell-model temperature follows the XADC stimulus ramp
    initial begin
        #(RAMP_NS);
        repeat (9) begin
            env_temp = env_temp + 5.0;
            $display("     t=%0t: die temperature %0.0f degC", $time, env_temp);
            #(RAMP_STEP);
        end
    end
    always @(posedge clk)
        if (dut.u_engine.done && dut.u_engine.last_was_recal) begin
            tot_unstable = tot_unstable + dut.u_engine.st_unstable;
            tot_fixed    = tot_fixed    + dut.u_engine.st_fixed;
            tot_failed   = tot_failed   + dut.u_engine.st_failed;
            $display("     t=%0t: recalibration #%0d at %0.0f degC: unstable=%0d fixed=%0d failed=%0d",
                     $time, dut.u_engine.st_events, env_temp,
                     dut.u_engine.st_unstable, dut.u_engine.st_fixed, dut.u_engine.st_failed);
        end
    reg [15:0] cnt16;

    initial begin
        f_dump = $fopen("enroll_dump.txt", "w");
        $fwrite(f_dump, "# cell alpha0..alpha7 oc1 oc2   (CAL_N=%0d)\n", CAL_N);
        $display("==== tb_puf_top: C4TERO system test ====");
        #200 btnC = 1'b0;
        #2000;

        // 1 ping
        send_byte(8'hFF); recv_byte(r, 1.0e6);
        check(r == 8'hC4, "ping returns 0xC4");

        // 2 Conf memory
        send_byte(8'h81); send_byte(8'd5);  recv_byte(r, 1.0e6);
        check(r == 8'h00, "power-up entry 5 = Conf 000 (native bit 1)");
        send_byte(8'h81); send_byte(8'd69); recv_byte(r, 1.0e6);
        check(r == 8'h03, "power-up entry 69 = Conf 011 (native bit 2)");
        send_byte(8'h80); send_byte(8'd17); send_byte(8'h0D); recv_byte(r, 1.0e6);
        check(r == 8'h55, "write entry 17 acknowledged");
        send_byte(8'h81); send_byte(8'd17); recv_byte(r, 1.0e6);
        check(r == 8'h0D, "entry 17 reads back f=1, Conf=5");
        send_byte(8'h81); send_byte(8'd16); recv_byte(r, 1.0e6);
        check(r == 8'h00, "neighbour entry 16 untouched");
        send_byte(8'h80); send_byte(8'd17); send_byte(8'h00); recv_byte(r, 1.0e6);

        // 3 single evaluations
        send_byte(8'h05); recv_byte(r, 1.0e6);
        check(r == 8'h00 || r == 8'h01, "single evaluation returns a bit");

        // 4 bulk measurement: 50 evaluations of cell 9, Conf 2, 6 ms
        send_byte(8'h91); send_byte(8'd9); send_byte(8'd2); send_byte(8'd0); send_byte(8'd50);
        recv_byte(r, 2.0e6); recv_byte(r2, 1.0e6);
        cnt16 = {r, r2};
        check(cnt16 <= 50, "0x91 count within 0..N");

        // 5 forced Conf
        send_byte(8'hC6); recv_byte(r, 1.0e6);
        check(r == 8'hAA, "force Conf 6 acknowledged");
        send_byte(8'hDF); recv_byte(r, 1.0e6);
        check(r == 8'hAA, "release forced Conf");

        // 6 XADC (stimulus file: 25 degC, 1.00 V, 1.80 V)
        #(50000);
        send_byte(8'hF0);
        recv_byte(r, 1.0e6); recv_byte(r2, 1.0e6);
        $display("     XADC temp code = %0d (expected ~2423 for 25 degC)", {r[3:0], r2});
        check(({r[3:0], r2} > 2400) && ({r[3:0], r2} < 2450), "XADC temperature ~25 degC");
        recv_byte(r, 1.0e6); recv_byte(r2, 1.0e6);
        $display("     XADC VCCINT code = %0d (expected ~1365 for 1.00 V)", {r[3:0], r2});
        check(({r[3:0], r2} > 1350) && ({r[3:0], r2} < 1380), "XADC VCCINT ~1.00 V");
        recv_byte(r, 1.0e6); recv_byte(r2, 1.0e6);

        // native key, read twice
        read_key(0, key_a);
        read_key(0, key_b);
        $display("     native key: ones = %0d/128, HD between two reads = %0d", pop(key_a), hd(key_a, key_b));

        // 7 on-chip enrollment
        $display("     enrollment running (CAL_N=%0d) ...", CAL_N);
        send_byte(8'hF2); recv_byte(r, 200.0e6);
        check(r == 8'h5A, "enrollment finished");
        check(cells_checked == 64, "all 64 cells calibrated");
        check(sel_err == 0, "engine OC choices = independent Fig. 6 reference (all cells)");
        $display("     stable OC(i): %0d/64, stable OC(i+64): %0d/64", stable1, stable2);
        send_byte(8'h81); send_byte(8'd0); recv_byte(r, 1.0e6);
        check(r[3] == 1'b0, "f = 0 after enrollment");

        // 8 calibrated key
        read_key(1, key_a);
        read_key(1, key_b);
        read_key(0, key_c);
        hd_tmv   = hd(key_a, key_b);
        hd_noise = hd(key_a, key_c);
        $display("     calibrated key: ones = %0d/128; HD(TMV,TMV) = %0d, HD(TMV,single) = %0d",
                 pop(key_a), hd_tmv, hd_noise);
        check(hd_tmv <= 2, "calibrated TMV11 key repeats (HD <= 2)");
        send_byte(8'hA1); send_byte(8'd70); recv_byte(r, 1.0e6);
        check(r[0] == key_a[70], "0xA1 TMV bit equals key bit 70");

        // 9a baseline: the same 25 -> 70 degC drift with NO recalibration
        //    (cell model only; the XADC still reads 25 degC, auto mode off)
        env_temp = HOT_C;
        read_key(1, key_c);
        hd_drift = hd(key_a, key_c);
        $display("     HD(key @25 degC, key @%0.0f degC) with NO recalibration = %0d / 128", HOT_C, hd_drift);
        check(dut.u_engine.busy == 1'b0 && dut.u_engine.drift == 1'b0, "no drift seen by the XADC yet, engine idle");
        env_temp = 25.0;
        read_key(1, key_b);
        check(hd(key_a, key_b) <= 2, "back at 25 degC the enrolled key returns");

        // 9b novelty: same drift as a 5 degC-step ramp (sim/xadc_stim.txt), threshold
        //    4 degC (33 codes), automatic XADC-triggered recalibration
        send_byte(8'hF4); send_byte(8'h00); send_byte(8'd33); recv_byte(r, 1.0e6);
        check(r == 8'h55, "drift threshold set to 33 codes (~4 degC)");
        send_byte(8'hF5); send_byte(8'd1); recv_byte(r, 1.0e6);
        check(r == 8'h55, "auto recalibration enabled");
        if ($realtime < RAMP_END_NS + 2.0e6) #(RAMP_END_NS + 2.0e6 - $realtime);
        wait (dut.u_engine.busy == 1'b0);
        $display("     ramp finished: %0d recalibrations, unstable=%0d fixed=%0d failed=%0d (totals)",
                 dut.u_engine.st_events, tot_unstable, tot_fixed, tot_failed);
        check(dut.u_engine.st_events >= 8'd5, "XADC drift triggered recalibration at the ramp steps");
        read_key(1, key_d);
        hd_after = hd(key_a, key_d);
        $display("     HD(key @25 degC, key @%0.0f degC) WITH on-chip recalibration = %0d / 128", HOT_C, hd_after);
        check(hd_after < hd_drift, "recalibration reduces key errors under drift");

        n1 = 0;
        for (k = 0; k < 128; k = k + 1) begin
            send_byte(8'h81); send_byte(k[7:0]); recv_byte(r, 1.0e6);
            if (r[3]) n1 = n1 + 1;
        end
        $display("     entries carrying f=1: %0d (total re-configurations %0d)", n1, tot_fixed);
        check(n1 <= tot_fixed, "f only set on re-configured entries");

        send_byte(8'hF6);
        for (k = 0; k < 8; k = k + 1) begin
            recv_byte(r, 1.0e6);
            if (k == 1) check(r == dut.u_engine.st_events, "status byte 1 = number of recalibrations");
        end

        $fclose(f_dump);
        $display("==== tb_puf_top finished: %0d error(s) ====", errors + sel_err);
        if (errors + sel_err == 0) $display("RESULT: PASS");
        else                       $display("RESULT: FAIL");
        #(3.0e6);                  // keep the final key / error count visible in the waveform for 3 ms
        $finish;
    end

    initial begin
        #(400.0e6);
        $display("ERROR: global timeout");
        $display("RESULT: FAIL");
        $finish;
    end

endmodule
