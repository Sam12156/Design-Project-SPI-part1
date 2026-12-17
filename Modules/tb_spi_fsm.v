`timescale 1ns / 1ps


module tb_spi_fsm;

    localparam CLK_PERIOD = 20;   // 50 MHz
    localparam DIV        = 2;    // emulated clk_div

    localparam [1:0] S_IDLE = 2'd0, S_TRANSFER = 2'd1, S_DONE = 2'd2;

    reg  sys_clk   = 1'b0;
    reg  sys_rst_n = 1'b0;
    reg  spi_en    = 1'b0;
    reg  start     = 1'b0;
    reg  fall_en   = 1'b0;
    reg  rise_en   = 1'b0;
    wire sclk;
    wire clk_div_en;
    wire load;
    wire latch_rx;
    wire assert_cs;
    wire deassert_cs;
    wire busy;
    wire done;

    integer errors = 0;

    spi_fsm dut (
        .sys_clk     (sys_clk),
        .sys_rst_n   (sys_rst_n),
        .spi_en      (spi_en),
        .start       (start),
        .fall_en     (fall_en),
        .rise_en     (rise_en),
        .sclk        (sclk),
        .clk_div_en  (clk_div_en),
        .load        (load),
        .latch_rx    (latch_rx),
        .assert_cs   (assert_cs),
        .deassert_cs (deassert_cs),
        .busy        (busy),
        .done        (done)
    );

    always #(CLK_PERIOD/2) sys_clk = ~sys_clk;

    reg [7:0] tb_cnt   = 8'd0;
    reg       tb_phase = 1'b0;
    always @(posedge sys_clk) begin
        if (!sys_rst_n || !clk_div_en) begin
            tb_cnt   <= 8'd0;
            tb_phase <= 1'b0;
            fall_en  <= 1'b0;
            rise_en  <= 1'b0;
        end else if (tb_cnt >= DIV) begin
            tb_cnt   <= 8'd0;
            tb_phase <= ~tb_phase;
            fall_en  <= ~tb_phase;
            rise_en  <=  tb_phase;
        end else begin
            tb_cnt   <= tb_cnt + 8'd1;
            fall_en  <= 1'b0;
            rise_en  <= 1'b0;
        end
    end

    // Monitors: pulse counts, pulse widths, sclk edges
    integer n_load, n_assert, n_latch, n_deassert, n_done, n_rise, n_sclk_fall, n_sclk_rise;
    reg prev_load, prev_assert, prev_latch, prev_deassert, prev_done, prev_sclk;

    task clear_counts;
        begin
            n_load = 0; n_assert = 0; n_latch = 0; n_deassert = 0; n_done = 0;
            n_rise = 0; n_sclk_fall = 0; n_sclk_rise = 0;
        end
    endtask

    initial begin
        clear_counts;
        prev_load = 0; prev_assert = 0; prev_latch = 0; prev_deassert = 0;
        prev_done = 0; prev_sclk = 1;
    end

    always @(negedge sys_clk) begin
        if (sys_rst_n) begin
            if (load)        n_load     = n_load + 1;
            if (assert_cs)   n_assert   = n_assert + 1;
            if (latch_rx)    n_latch    = n_latch + 1;
            if (deassert_cs) n_deassert = n_deassert + 1;
            if (done)        n_done     = n_done + 1;
            if (rise_en)     n_rise     = n_rise + 1;
            if (prev_sclk && !sclk) n_sclk_fall = n_sclk_fall + 1;
            if (!prev_sclk && sclk) n_sclk_rise = n_sclk_rise + 1;

            if (load && prev_load)          begin $display("[%0t] ERROR: load wider than 1 cycle", $time);        errors = errors + 1; end
            if (assert_cs && prev_assert)   begin $display("[%0t] ERROR: assert_cs wider than 1 cycle", $time);   errors = errors + 1; end
            if (latch_rx && prev_latch)     begin $display("[%0t] ERROR: latch_rx wider than 1 cycle", $time);    errors = errors + 1; end
            if (deassert_cs && prev_deassert) begin $display("[%0t] ERROR: deassert_cs wider than 1 cycle", $time); errors = errors + 1; end
            if (done && prev_done)          begin $display("[%0t] ERROR: done wider than 1 cycle", $time);        errors = errors + 1; end
            if (done && !prev_latch)        begin $display("[%0t] ERROR: latch_rx not high the cycle before done", $time); errors = errors + 1; end
            if (!busy && !sclk)             begin $display("[%0t] ERROR: sclk low while not busy", $time);        errors = errors + 1; end
        end
        prev_load = load; prev_assert = assert_cs; prev_latch = latch_rx;
        prev_deassert = deassert_cs; prev_done = done; prev_sclk = sclk;
    end

    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                $display("[%0t] ERROR: %0s", $time, msg);
                errors = errors + 1;
            end
        end
    endtask

    task pulse_start;
        begin
            @(negedge sys_clk) start = 1'b1;
            @(negedge sys_clk) start = 1'b0;
        end
    endtask

    task wait_done;
        integer timeout;
        begin
            timeout = 0;
            while (!done && timeout < 2000) begin
                @(negedge sys_clk);
                timeout = timeout + 1;
            end
            check(timeout < 2000, "timeout waiting for done");
        end
    endtask

    // Checks made while done is high and on the following cycle
    task check_done_phase;
        begin
            check(dut.state == S_DONE, "FSM not in DONE when done = 1");
            check(!latch_rx,    "latch_rx still high in DONE (should precede done)");
            check(deassert_cs,  "deassert_cs not high in DONE");
            check(busy,         "busy not high in DONE");
            check(sclk == 1'b1, "sclk not 1 in DONE");
            check(!clk_div_en,  "clk_div_en not low in DONE");
            check(dut.bit_cnt == 5'd16, "bit counter != 16 in DONE");
            @(negedge sys_clk);
            check(dut.state == S_IDLE, "FSM not back in IDLE after DONE");
            check(!busy,  "busy still high after DONE");
            check(!done,  "done wider than one cycle");
            check(sclk == 1'b1, "sclk not 1 in IDLE");
        end
    endtask

    initial begin
        $display("==== tb_spi_fsm ====");

        // Test 1: reset
        $display("Test 1: reset");
        sys_rst_n = 1'b0;
        repeat (5) @(negedge sys_clk);
        sys_rst_n = 1'b1;
        @(negedge sys_clk);
        check(sclk == 1'b1, "sclk != 1 after reset");
        check(busy == 1'b0, "busy != 0 after reset");
        check(done == 1'b0, "done != 0 after reset");
        check(dut.state == S_IDLE, "FSM not in IDLE after reset");

        // Test 2 & 3: one full transfer 
        $display("Test 2/3: full transfer");
        clear_counts;
        spi_en = 1'b1;
        @(negedge sys_clk) start = 1'b1;
        @(negedge sys_clk) start = 1'b0;
        // first cycle of TRANSFER
        check(dut.state == S_TRANSFER, "FSM not in TRANSFER after start");
        check(busy,       "busy not asserted in TRANSFER");
        check(load,       "load not high in first TRANSFER cycle");
        check(assert_cs,  "assert_cs not high in first TRANSFER cycle");
        check(clk_div_en, "clk_div_en not high in TRANSFER");
        @(negedge sys_clk);
        check(!load && !assert_cs, "load/assert_cs wider than one cycle");
        wait_done;
        check_done_phase;
        // counts checked one cycle after done so the monitor has sampled the last edge
        $display("[%0t] done: sclk falls=%0d rises=%0d rise_en=%0d", $time, n_sclk_fall, n_sclk_rise, n_rise);
        check(n_sclk_fall == 16, "sclk did not fall 16 times");
        check(n_sclk_rise == 16, "sclk did not rise 16 times");
        check(n_rise == 16,      "rise_en count != 16");
        check(n_load == 1 && n_assert == 1, "load/assert_cs count != 1");
        check(n_latch == 1 && n_deassert == 1 && n_done == 1, "latch_rx/deassert_cs/done count != 1");

        // Test 4: start while busy
        $display("Test 4: start while busy is ignored");
        repeat (5) @(negedge sys_clk);
        clear_counts;
        pulse_start;
        repeat (20) @(negedge sys_clk);
        check(busy, "busy not high mid-transfer");
        start = 1'b1;                       // request while busy
        @(negedge sys_clk) start = 1'b0;
        repeat (10) @(negedge sys_clk);
        start = 1'b1;                       // another request while busy
        @(negedge sys_clk) start = 1'b0;
        wait_done;
        check_done_phase;
        check(n_sclk_rise == 16, "ongoing transfer disturbed by start");
        repeat (60) begin
            @(negedge sys_clk);
            check(!busy, "a second transfer started (request was queued)");
        end
        check(n_load == 1 && n_done == 1, "more than one transfer occurred");


        repeat (5) @(negedge sys_clk);
        if (errors == 0) $display("==== tb_spi_fsm PASSED ====");
        else             $display("==== tb_spi_fsm FAILED: %0d error(s) ====", errors);
        $finish;
    end

endmodule
