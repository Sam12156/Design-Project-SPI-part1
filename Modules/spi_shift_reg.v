`timescale 1ns / 1ps

module spi_shift_reg (
    input  wire        sys_clk,
    input  wire        sys_rst_n,   // active-low synchronous reset
    input  wire        fall_en,
    input  wire        rise_en,
    input  wire        load,
    input  wire [15:0] tx_data,
    input  wire        miso,
    input  wire        latch_rx,
    output reg         mosi,
    output reg  [15:0] rx_data
);

    reg [15:0] tx_shreg;
    reg [15:0] rx_shreg;

    // Transmit 
    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            tx_shreg <= 16'h0000;
            mosi     <= 1'b0;
        end else if (load) begin
            tx_shreg <= tx_data;          
        end else if (fall_en) begin
            mosi     <= tx_shreg[15];
            tx_shreg <= {tx_shreg[14:0], 1'b0};
        end
    end

    // Receive
    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            rx_shreg <= 16'h0000;
        end else if (rise_en) begin
            rx_shreg <= {rx_shreg[14:0], miso};
        end
    end

    // Receive latch
    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            rx_data <= 16'h0000;
        end else if (latch_rx) begin
            rx_data <= rx_shreg;
        end
    end

endmodule
