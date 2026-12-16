`timescale 1ns / 1ps


module tb_spi_shift_reg;

    localparam CLK_PERIOD = 20;   // 50 MHz

    reg         sys_clk   = 1'b0;
    reg         sys_rst_n = 1'b0;
    reg         fall_en   = 1'b0;
    reg         rise_en   = 1'b0;
    reg         load      = 1'b0;
    reg  [15:0] tx_data   = 16'h0000;
    reg         miso      = 1'b0;
    reg         latch_rx  = 1'b0;
    wire        mosi;
    wire [15:0] rx_data;

    integer errors = 0;
    integer i;
    reg [15:0] mosi_capture = 16'h0000;

    spi_shift_reg dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .fall_en   (fall_en),
        .rise_en   (rise_en),
        .load      (load),
        .tx_data   (tx_data),
        .miso      (miso),
        .latch_rx  (latch_rx),
        .mosi      (mosi),
        .rx_data   (rx_data)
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

    // drive on negedge, sampled on posedge
    task pulse_load;     begin @(negedge sys_clk) load = 1; @(negedge sys_clk) load = 0; end endtask
    task pulse_latch;    begin @(negedge sys_clk) latch_rx = 1; @(negedge sys_clk) latch_rx = 0; end endtask

    initial begin
        $display("==== tb_spi_shift_reg ====");

        // Test 1: reset 
        $display("Test 1: reset");
        sys_rst_n = 1'b0;
        repeat (5) @(negedge sys_clk);
        sys_rst_n = 1'b1;
        @(negedge sys_clk);
        check(mosi == 1'b0, "mosi != 0 after reset");
        check(rx_data == 16'h0000, "rx_data != 0 after reset");

        // Test 2 & 3: shift 0xA5C3 out, 0xFF00 in 
        $display("Test 2/3: shift out 0xA5C3, shift in 0xFF00");
        tx_data = 16'hA5C3;
        pulse_load;
        check(dut.tx_shreg == 16'hA5C3, "tx_shreg not loaded with 0xA5C3");

        for (i = 0; i < 16; i = i + 1) begin
            // falling edge event
            @(negedge sys_clk);
            fall_en = 1'b1;
            miso    = (i < 8) ? 1'b1 : 1'b0;
            @(negedge sys_clk);
            fall_en = 1'b0;
            @(negedge sys_clk);              // idle cycle
            // rising edge event
            rise_en = 1'b1;
            mosi_capture = {mosi_capture[14:0], mosi};
            if (mosi !== tx_data[15-i]) begin
                $display("[%0t] ERROR: bit %0d mosi=%b expected %b",
                         $time, 15-i, mosi, tx_data[15-i]);
                errors = errors + 1;
            end
            @(negedge sys_clk);
            rise_en = 1'b0;
        end
        $display("[%0t] mosi bits captured = 0x%h", $time, mosi_capture);
        check(mosi_capture == 16'hA5C3, "captured mosi stream != 0xA5C3");

        check(rx_data == 16'h0000, "rx_data changed before latch_rx");
        pulse_latch;
        $display("[%0t] rx_data = 0x%h", $time, rx_data);
        check(rx_data == 16'hFF00, "rx_data != 0xFF00 after latch_rx");

        // rx_data holds between transfers
        repeat (5) @(negedge sys_clk);
        check(rx_data == 16'hFF00, "rx_data did not hold its value");

        repeat (5) @(negedge sys_clk);
        if (errors == 0) $display("==== tb_spi_shift_reg PASSED ====");
        else             $display("==== tb_spi_shift_reg FAILED: %0d error(s) ====", errors);
        $finish;
    end

endmodule
