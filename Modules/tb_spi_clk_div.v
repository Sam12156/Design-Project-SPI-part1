`timescale 1ns / 1ps


module tb_spi_clk_div;

    localparam CLK_PERIOD = 20;   // 50 MHz

    reg        sys_clk   = 1'b0;
    reg        sys_rst_n = 1'b0;
    reg  [7:0] clk_div   = 8'd2;
    reg        en        = 1'b0;
    wire       fall_en;
    wire       rise_en;

    integer errors = 0;
    integer cyc    = 0;

    spi_clk_div dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .clk_div   (clk_div),
        .en        (en),
        .fall_en   (fall_en),
        .rise_en   (rise_en)
    );

    always #(CLK_PERIOD/2) sys_clk = ~sys_clk;
    always @(posedge sys_clk) cyc <= cyc + 1;

    // Pulses must never overlap
    always @(negedge sys_clk) begin
        if (fall_en && rise_en) begin
            $display("[%0t] ERROR: fall_en and rise_en asserted together", $time);
            errors = errors + 1;
        end
    end

    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                $display("[%0t] ERROR: %0s", $time, msg);
                errors = errors + 1;
            end
        end
    endtask

    // Enable the divider and check npulses pulses for alternation
    task run_pulse_test(input [7:0] div, input integer npulses);
        integer i, timeout, last_cyc;
        reg     expect_fall;
        begin
            @(negedge sys_clk);
            clk_div = div;
            en      = 1'b1;
            expect_fall = 1'b1;
            last_cyc    = -1;
            for (i = 0; i < npulses; i = i + 1) begin
                timeout = 0;
                @(negedge sys_clk);
                while (!(fall_en || rise_en) && timeout < 1000) begin
                    @(negedge sys_clk);
                    timeout = timeout + 1;
                end
                check(timeout < 1000, "timeout waiting for pulse");
                if (expect_fall)
                    check(fall_en && !rise_en, "expected fall_en pulse");
                else
                    check(rise_en && !fall_en, "expected rise_en pulse");
                if (last_cyc >= 0) begin
                    if ((cyc - last_cyc) != (div + 1)) begin
                        $display("[%0t] ERROR: pulse spacing %0d, expected %0d",
                                 $time, cyc - last_cyc, div + 1);
                        errors = errors + 1;
                    end
                end
                last_cyc    = cyc;
                expect_fall = ~expect_fall;
            end
            $display("[%0t] clk_div=%0d: %0d alternating pulses checked, spacing %0d cycles",
                     $time, div, npulses, div + 1);
        end
    endtask

    integer k;

    initial begin
        $display("==== tb_spi_clk_div ====");

        // Test 1: reset
        $display("Test 1: reset");
        sys_rst_n = 1'b0;
        en        = 1'b1;   // even with en high, reset must hold outputs low
        repeat (5) begin
            @(negedge sys_clk);
            check(!fall_en && !rise_en, "pulse asserted during reset");
        end
        en = 1'b0;
        @(negedge sys_clk);
        sys_rst_n = 1'b1;
        repeat (5) begin
            @(negedge sys_clk);
            check(!fall_en && !rise_en, "pulse asserted after reset (en=0)");
        end
        check(dut.cnt == 8'd0 && dut.phase == 1'b0, "counter/phase not zero after reset");

        // Test 2: clk_div = 2 
        $display("Test 2: clk_div = 2");
        run_pulse_test(8'd2, 12);

        // Test 3: disable 
        $display("Test 3: en 1 -> 0");
        @(negedge sys_clk);         // mid-count
        en = 1'b0;
        #1;
        check(!fall_en && !rise_en, "pulse visible while en = 0");
        @(posedge sys_clk); #1;
        check(dut.cnt == 8'd0, "counter not cleared after en = 0");
        check(dut.phase == 1'b0, "phase not cleared after en = 0");
        for (k = 0; k < 20; k = k + 1) begin
            @(negedge sys_clk);
            check(!fall_en && !rise_en, "pulse asserted while en = 0");
            check(dut.cnt == 8'd0, "counter not held at 0 while en = 0");
        end

        //  Test 4: clk_div = 0 
        $display("Test 4: clk_div = 0");
        run_pulse_test(8'd0, 12);
        @(negedge sys_clk);
        en = 1'b0;

        repeat (5) @(negedge sys_clk);
        if (errors == 0) $display("==== tb_spi_clk_div PASSED ====");
        else             $display("==== tb_spi_clk_div FAILED: %0d error(s) ====", errors);
        $finish;
    end

endmodule
