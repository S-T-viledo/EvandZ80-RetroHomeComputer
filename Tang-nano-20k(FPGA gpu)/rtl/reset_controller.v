`timescale 1ns / 1ps

// Asynchronous assertion, synchronous release in the system clock domain.
module reset_controller #(
    parameter integer RELEASE_CYCLES = 16
) (
    input  wire clk,
    input  wire pll_locked,
    input  wire reset_button,
    output wire reset
);

    reg [RELEASE_CYCLES-1:0] release_shift = {RELEASE_CYCLES{1'b0}};

    always @(posedge clk or negedge pll_locked or posedge reset_button) begin
        if (!pll_locked || reset_button)
            release_shift <= {RELEASE_CYCLES{1'b0}};
        else
            release_shift <= {release_shift[RELEASE_CYCLES-2:0], 1'b1};
    end

    assign reset = ~release_shift[RELEASE_CYCLES-1];

endmodule
