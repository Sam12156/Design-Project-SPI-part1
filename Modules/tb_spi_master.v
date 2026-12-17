`timescale 1ns / 1ps


module tb_spi_master;

    localparam CLK_PERIOD = 20;   // 50 MHz

    reg         sys_clk   = 1'b0;
    reg         sys_rst_n = 1'b0;
    reg         spi_en    = 1'b0;
    reg  [7:0]  clk_div   = 8'd2;
    reg         start     = 1'b0;
    reg  [15:0] tx_data   = 16'h0000;
    reg         miso      = 1'b0;
    wire        cs_n;
    wire        sclk;
    wire        mosi;
    wire [15:0] rx_data;
    wire        busy;
    wire        done;

    integer errors = 0;

    spi_master dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .spi_en    (spi_en),
        .clk_div   (clk_div),
        .start     (start),
        .tx_data   (tx_data),
        .miso      (miso),
        .cs_n      (cs_n),
        .sclk      (sclk),
        .mosi      (mosi),
        .rx_data   (rx_data),
        .busy      (busy),
        .done      (done)
    );

    always #(CLK_PERIOD/2) sys_clk = ~sys_clk;

    // Behavioral SPI Mode 3 slave
    reg  [15:0] slave_tx_frame;   // frame the slave will send on miso
    reg  [15:0] slave_tx_sh;
    reg  [15:0] slave_rx;         // bits received on mosi
    integer     slave_rises;
    integer     slave_falls;
    integer     n_transfers;      // number of cs_n assertions
    reg  [15:0] exp_mosi;         // expected mosi frame for per-bit check

    time t_cs_fall, t_first_sclk_fall, t_last_sclk_rise, t_cs_rise;

    always @(negedge cs_n) begin
        if (sys_rst_n) begin
            slave_tx_sh  = slave_tx_frame;
            slave_rx     = 16'h0000;
            slave_rises  = 0;
            slave_falls  = 0;
            t_cs_fall    = $time;
            n_transfers  = n_transfers + 1;
        end
    end

    // Slave shifts miso out on SCLK falling edge 
    always @(negedge sclk) begin
        if (sys_rst_n && cs_n === 1'b0) begin
            if (slave_falls == 0) t_first_sclk_fall = $time;
            miso        <= slave_tx_sh[15];
            slave_tx_sh <= {slave_tx_sh[14:0], 1'b0};
            slave_falls  = slave_falls + 1;
        end
    end

    // Slave samples mosi on SCLK rising edge
    always @(posedge sclk) begin
        if (sys_rst_n && cs_n === 1'b0) begin
            if (mosi !== exp_mosi[15 - slave_rises]) begin
                $display("[%0t] ERROR: rising edge %0d mosi=%b expected %b",
                         $time, slave_rises + 1, mosi, exp_mosi[15 - slave_rises]);
                errors = errors + 1;
            end
            slave_rx         = {slave_rx[14:0], mosi};
            slave_rises      = slave_rises + 1;
            t_last_sclk_rise = $time;
        end
    end

    always @(posedge cs_n) begin
        if (sys_rst_n) begin
            t_cs_rise = $time;
            if (slave_rises != 16) begin
                $display("[%0t] ERROR: cs_n deasserted after %0d SCLK rising edges (expected 16)",
                         $time, slave_rises);
                errors = errors + 1;
            end
        end
    end

    // sclk must idle high whenever cs_n is high
    always @(negedge sys_clk) begin
        if (sys_rst_n && cs_n && !sclk) begin
            $display("[%0t] ERROR: sclk low while cs_n high", $time);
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

    task pulse_start;
        begin
            @(negedge sys_clk) start = 1'b1;
            @(negedge sys_clk) start = 1'b0;
        end
    endtask

    reg [15:0] rx_at_done;   // rx_data sampled while done is high

    task wait_done;
        integer timeout;
        begin
            timeout = 0;
            while (!done && timeout < 5000) begin
                @(negedge sys_clk);
                timeout = timeout + 1;
            end
            check(timeout < 5000, "timeout waiting for done");
            rx_at_done = rx_data; // rx_data must already be valid while done is high
            @(negedge sys_clk);
        end
    endtask

    // Full transfer 
    task do_transfer(input [15:0] tx, input [15:0] slave_frame);
        begin
            tx_data        = tx;
            exp_mosi       = tx;
            slave_tx_frame = slave_frame;
            pulse_start;
            wait_done;
            @(negedge sys_clk);   // allow cs_n to rise
            check(t_cs_fall < t_first_sclk_fall, "cs_n did not assert before first SCLK fall");
            check(t_cs_rise > t_last_sclk_rise,  "cs_n did not deassert after 16th SCLK rise");
            check(slave_rises == 16 && slave_falls == 16, "SCLK edge count != 16");
            check(slave_rx == tx, "slave did not receive tx_data on mosi");
            check(rx_data == slave_frame, "rx_data does not match slave frame");
            check(rx_at_done == slave_frame, "rx_data not valid while done was high");
            check(!busy && cs_n && sclk, "bus not idle after transfer");
            $display("[%0t] transfer: mosi->slave=0x%h (exp 0x%h), rx_data=0x%h (exp 0x%h)",
                     $time, slave_rx, tx, rx_data, slave_frame);
        end
    endtask

    integer k;

    initial begin
        n_transfers       = 0;
        slave_tx_frame    = 16'h0000;
        slave_tx_sh       = 16'h0000;
        slave_rx          = 16'h0000;
        slave_rises       = 0;
        slave_falls       = 0;
        exp_mosi          = 16'h0000;
        t_cs_fall         = 0;
        t_first_sclk_fall = 0;
        t_last_sclk_rise  = 0;
        t_cs_rise         = 0;

        $display("==== tb_spi_master ====");

        // Test 1: reset 
        $display("Test 1: reset");
        sys_rst_n = 1'b0;
        repeat (5) @(negedge sys_clk);
        sys_rst_n = 1'b1;
        @(negedge sys_clk);
        check(cs_n == 1'b1, "cs_n != 1 after reset");
        check(sclk == 1'b1, "sclk != 1 after reset");
        check(busy == 1'b0, "busy != 0 after reset");
        check(mosi == 1'b0, "mosi != 0 after reset");

        // Test 2 & 3: 0xA5C3 out, 0x1940 in 
        $display("Test 2/3: tx 0xA5C3, slave returns 0x1940");
        clk_div = 8'd2;
        spi_en  = 1'b1;
        do_transfer(16'hA5C3, 16'h1940);
        $display("        ADC result = (rx_data >> 5) & 0xFF = 0x%h (%0d)",
                 (rx_data >> 5) & 8'hFF, (rx_data >> 5) & 8'hFF);
        check(((rx_data >> 5) & 8'hFF) == 8'hCA, "ADC field != 0xCA");

        // Test 4: start while busy 
        $display("Test 4: start while busy is ignored");
        repeat (5) @(negedge sys_clk);
        k = n_transfers;
        tx_data        = 16'h3C5A;
        exp_mosi       = 16'h3C5A;
        slave_tx_frame = 16'hBEEF;
        pulse_start;
        repeat (30) @(negedge sys_clk);
        check(busy, "busy not high mid-transfer");
        tx_data = 16'hFFFF;              // must not affect ongoing transfer (already loaded)
        start = 1'b1;
        @(negedge sys_clk) start = 1'b0;
        wait_done;
        @(negedge sys_clk);
        check(slave_rx == 16'h3C5A, "ongoing transfer corrupted by start while busy");
        check(rx_data == 16'hBEEF,  "rx_data wrong after start-while-busy test");
        repeat (100) begin
            @(negedge sys_clk);
            check(!busy && cs_n, "second transfer began (request was queued)");
        end
        check(n_transfers == k + 1, "more than one transfer occurred");

        //  Test 5: back-to-back transfers 
        $display("Test 5: back-to-back transfers with idle gap");
        do_transfer(16'h1234, 16'h0F0F);
        for (k = 0; k < 8; k = k + 1) begin
            @(negedge sys_clk);
            check(sclk == 1'b1 && cs_n == 1'b1, "sclk/cs_n not idle between transfers");
        end
        do_transfer(16'hFEDC, 16'hA0A0);

        // Test 6: spi_en = 0 
        $display("Test 6: spi_en = 0 blocks start");
        k = n_transfers;
        spi_en = 1'b0;
        repeat (3) @(negedge sys_clk);
        pulse_start;
        repeat (100) begin
            @(negedge sys_clk);
            check(!busy,        "busy asserted with spi_en = 0");
            check(cs_n == 1'b1, "cs_n asserted with spi_en = 0");
            check(sclk == 1'b1, "sclk toggled with spi_en = 0");
        end
        check(n_transfers == k, "transfer started with spi_en = 0");

        repeat (5) @(negedge sys_clk);
        if (errors == 0) $display("==== tb_spi_master PASSED ====");
        else             $display("==== tb_spi_master FAILED: %0d error(s) ====", errors);
        $finish;
    end

endmodule
