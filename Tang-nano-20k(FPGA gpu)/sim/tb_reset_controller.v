`timescale 1ns / 1ps

module tb_reset_controller;
    reg clk = 1'b0;
    reg pll_locked = 1'b0;
    reg reset_button = 1'b0;
    wire reset;

    always #5 clk = ~clk;

    reset_controller #(
        .RELEASE_CYCLES(4)
    ) dut (
        .clk(clk),
        .pll_locked(pll_locked),
        .reset_button(reset_button),
        .reset(reset)
    );

    initial begin
        if (reset !== 1'b1)
            $fatal(1, "reset must start asserted");

        #12 pll_locked = 1'b1;
        repeat (3) @(posedge clk);
        #1;
        if (reset !== 1'b1)
            $fatal(1, "reset released too early");

        @(posedge clk);
        #1;
        if (reset !== 1'b0)
            $fatal(1, "reset did not release synchronously");

        #3 reset_button = 1'b1;
        #1;
        if (reset !== 1'b1)
            $fatal(1, "button did not assert reset asynchronously");

        #7 reset_button = 1'b0;
        repeat (4) @(posedge clk);
        #1;
        if (reset !== 1'b0)
            $fatal(1, "reset did not release after button event");

        $display("PASS: reset_controller");
        $finish;
    end
endmodule
