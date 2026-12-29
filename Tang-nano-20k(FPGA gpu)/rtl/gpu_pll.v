`timescale 1ns / 1ps

// 27 MHz board oscillator -> 126 MHz system clock + 63 MHz SDRAM clock.
//
// The divider values implement 27 MHz * 14 / 3 = 126 MHz.  A future
// video stage will generate a 25.2 MHz pixel enable once every five system
// clock cycles instead of creating a fabric-divided clock.
//
// CLKOUTD divides CLKOUT by DYN_SDIV_SEL: 126 / 2 = 63 MHz drives the
// embedded SDRAM controller (inside the controller's <=66.7 MHz timing
// window; the die itself is rated 166.7 MHz).
module gpu_pll (
    input  wire clk_27m,
    output wire clk_sys,
    output wire clk_63,
    output wire locked
);

`ifdef SIMULATION
    reg clk_sys_sim = 1'b0;
    reg clk_63_sim  = 1'b0;
    reg locked_sim  = 1'b0;

    // 126 MHz: 7.936508 ns period.
    always #3.968254 clk_sys_sim = ~clk_sys_sim;
    // 63 MHz: 15.873016 ns period.
    always #7.936508 clk_63_sim = ~clk_63_sim;

    initial begin
        #200;
        locked_sim = 1'b1;
    end

    assign clk_sys = clk_sys_sim;
    assign clk_63  = clk_63_sim;
    assign locked  = locked_sim;
`else
    wire clkoutp_unused;
    wire clkoutd3_unused;
    wire gnd = 1'b0;

    rPLL pll_inst (
        .CLKOUT   (clk_sys),
        .LOCK     (locked),
        .CLKOUTP  (clkoutp_unused),
        .CLKOUTD  (clk_63),
        .CLKOUTD3 (clkoutd3_unused),
        .RESET    (gnd),
        .RESET_P  (gnd),
        .CLKIN    (clk_27m),
        .CLKFB    (gnd),
        .FBDSEL   (6'b000000),
        .IDSEL    (6'b000000),
        .ODSEL    (6'b000000),
        .PSDA     (4'b0000),
        .DUTYDA   (4'b0000),
        .FDLY     (4'b0000)
    );

    defparam pll_inst.FCLKIN = "27";
    defparam pll_inst.DYN_IDIV_SEL = "false";
    defparam pll_inst.IDIV_SEL = 2;
    defparam pll_inst.DYN_FBDIV_SEL = "false";
    defparam pll_inst.FBDIV_SEL = 13;
    defparam pll_inst.DYN_ODIV_SEL = "false";
    defparam pll_inst.ODIV_SEL = 8;
    defparam pll_inst.PSDA_SEL = "0000";
    defparam pll_inst.DYN_DA_EN = "false";
    defparam pll_inst.DUTYDA_SEL = "1000";
    defparam pll_inst.CLKOUT_FT_DIR = 1'b1;
    defparam pll_inst.CLKOUTP_FT_DIR = 1'b1;
    defparam pll_inst.CLKOUT_DLY_STEP = 0;
    defparam pll_inst.CLKOUTP_DLY_STEP = 0;
    defparam pll_inst.CLKFB_SEL = "internal";
    defparam pll_inst.CLKOUT_BYPASS = "false";
    defparam pll_inst.CLKOUTP_BYPASS = "false";
    defparam pll_inst.CLKOUTD_BYPASS = "false";
    // CLKOUTD = CLKOUT / 2 = 63 MHz for the SDRAM controller.
    defparam pll_inst.DYN_SDIV_SEL = 2;
    defparam pll_inst.CLKOUTD_SRC = "CLKOUT";
    defparam pll_inst.CLKOUTD3_SRC = "CLKOUT";
    defparam pll_inst.DEVICE = "GW2AR-18C";
`endif

endmodule
