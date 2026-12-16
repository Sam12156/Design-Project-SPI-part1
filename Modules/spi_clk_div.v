`timescale 1ns / 1ps


module spi_clk_div (
    input  wire       sys_clk,
    input  wire       sys_rst_n,   // active-low synchronous reset
    input  wire [7:0] clk_div,
    input  wire       en,
    output wire       fall_en,
    output wire       rise_en
);

    reg [7:0] cnt;
    reg       phase;
    reg       fall_en_r;
    reg       rise_en_r;

    wire wrap = (cnt >= clk_div);

    always @(posedge sys_clk) begin
        if (!sys_rst_n || !en) begin
            cnt       <= 8'd0;
            phase     <= 1'b0;
            fall_en_r <= 1'b0;
            rise_en_r <= 1'b0;
        end else if (wrap) begin
            cnt       <= 8'd0;
            phase     <= ~phase;
            fall_en_r <= ~phase;   
            rise_en_r <=  phase;  
        end else begin
            cnt       <= cnt + 8'd1;
            fall_en_r <= 1'b0;
            rise_en_r <= 1'b0;
        end
    end


    assign fall_en = fall_en_r & en;
    assign rise_en = rise_en_r & en;

endmodule
