`timescale 1ns / 1ps


module tb_spi_cs_ctrl;

    localparam CLK_PERIOD = 20;   // 50 MHz

    reg  sys_clk     = 1'b0;
    reg  sys_rst_n   = 1'b0;
    reg  assert_cs   = 1'b0;
    reg  deassert_cs = 1'b0;
    wire cs_n;

    integer errors = 0;

    spi_cs_ctrl dut (
        .sys_clk     (sys_clk),
        .sys_rst_n   (sys_rst_n),
        .assert_cs   (assert_cs),
        .deassert_cs (deassert_cs),
        .cs_n        (cs_n)
    );

    always #(CLK_PERIOD/2) sys_clk = ~sys_clk;

    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                $display("[%0t] ERROR: %0s", $time, msg);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $display("==== tb_spi_cs_ctrl ====");

        // Test 1: reset 
        $display("Test 1: reset");
        sys_rst_n = 1'b0;
        repeat (5) @(negedge sys_clk);
        sys_rst_n = 1'b1;
        @(negedge sys_clk);
        check(cs_n == 1'b1, "cs_n != 1 after reset");

        // Test 2: assert 
        $display("Test 2: assert_cs");
        @(negedge sys_clk);
        assert_cs = 1'b1;
        #1 check(cs_n == 1'b1, "cs_n changed before the clock edge");
        @(negedge sys_clk);
        assert_cs = 1'b0;
        check(cs_n == 1'b0, "cs_n not low the cycle after assert_cs");
        repeat (8) begin
            @(negedge sys_clk);
            check(cs_n == 1'b0, "cs_n did not hold low");
        end

        // Test 3: deassert 
        $display("Test 3: deassert_cs");
        deassert_cs = 1'b1;
        @(negedge sys_clk);
        deassert_cs = 1'b0;
        check(cs_n == 1'b1, "cs_n not high the cycle after deassert_cs");
        repeat (8) begin
            @(negedge sys_clk);
            check(cs_n == 1'b1, "cs_n did not hold high");
        end

        repeat (5) @(negedge sys_clk);
        if (errors == 0) $display("==== tb_spi_cs_ctrl PASSED ====");
        else             $display("==== tb_spi_cs_ctrl FAILED: %0d error(s) ====", errors);
        $finish;
    end

endmodule
