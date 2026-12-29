`timescale 1ns / 1ps

// Generate one clock-enable pulse for every five 126 MHz system clocks.
// The resulting pixel cadence is exactly 25.2 MHz.
module pixel_enable (
    input  wire clk,
    input  wire reset,
    output reg  pixel_ce
);

    reg [2:0] divide_count;

    always @(posedge clk) begin
        if (reset) begin
            divide_count <= 3'd0;
            pixel_ce     <= 1'b0;
        end else if (divide_count == 3'd4) begin
            divide_count <= 3'd0;
            pixel_ce     <= 1'b1;
        end else begin
            divide_count <= divide_count + 3'd1;
            pixel_ce     <= 1'b0;
        end
    end

endmodule
