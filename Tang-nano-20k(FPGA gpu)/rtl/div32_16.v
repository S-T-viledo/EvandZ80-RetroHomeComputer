`timescale 1ns / 1ps
// 32-bit / 16-bit sequential restoring divider (16-bit quotient).
module div32_16 (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [31:0] dividend,
    input  wire [15:0] divisor,
    output reg         busy,
    output reg         done,
    output reg  [15:0] quot
);
    reg [31:0] dd, rem, quo;
    reg [5:0]  cnt;
    always @(posedge clk) begin
        if (rst) begin busy<=0; done<=0; quot<=0; dd<=0; rem<=0; quo<=0; cnt<=0; end
        else begin
            done <= 1'b0;
            if (start) begin
                dd<=dividend; rem<=0; quo<=0; cnt<=6'd33; busy<=1'b1;
            end else if (busy) begin
                rem = {rem[30:0], dd[31]};
                dd  = {dd[30:0], 1'b0};
                if (rem >= {16'd0, divisor}) begin
                    rem = rem - {16'd0, divisor};
                    quo = {quo[30:0], 1'b1};
                end else
                    quo = {quo[30:0], 1'b0};
                cnt = cnt - 6'd1;
                if (cnt == 6'd1) begin
                    busy<=1'b0; done<=1'b1; quot<=quo[15:0];
                end
            end
        end
    end
endmodule

