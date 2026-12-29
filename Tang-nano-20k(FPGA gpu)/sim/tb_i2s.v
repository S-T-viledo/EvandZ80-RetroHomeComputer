`timescale 1ns / 1ps
// 验证 i2s_tx：sample_tick 周期应 ~= 126e6/48018 = 2625 clk；BCLK 半周期 ~20/21 clk。
module tb_i2s;
    reg  clk = 0;
    always #3.968254 clk = ~clk;      // 126 MHz

    reg  reset = 1;
    reg  signed [15:0] sl = 16'sh1234;
    reg  signed [15:0] sr = 16'sh1234;
    wire bclk, lrclk, din, tick;

    i2s_tx dut (
        .clk(clk), .reset(reset),
        .sample_l(sl), .sample_r(sr),
        .bclk(bclk), .lrclk(lrclk), .din(din), .sample_tick(tick)
    );

    integer cyc = 0;
    always @(posedge clk) cyc = cyc + 1;

    reg     tick_d = 0;
    integer last_tick_cyc = -1, dt = 0, ntick = 0;
    always @(posedge clk) begin
        tick_d <= tick;
        if (tick & ~tick_d) begin
            ntick = ntick + 1;
            if (last_tick_cyc >= 0) dt = cyc - last_tick_cyc;
            last_tick_cyc = cyc;
        end
    end

    reg     bd = 0;
    integer last_b = -1, bdt = 0, nb = 0;
    always @(posedge clk) begin
        bd <= bclk;
        if (bclk ^ bd) begin
            nb = nb + 1;
            if (last_b >= 0) bdt = cyc - last_b;
            last_b = cyc;
        end
    end

    integer errors = 0;
    initial begin
        reset = 1;
        #200 reset = 0;
        #2000000;
        if (dt > 0)
            $display("tb_i2s: sample_tick period=%0d clk -> fs=%0.1f Hz; bclk half=%0d clk; ticks=%0d",
                     dt, 126000000.0 / dt, bdt, ntick);
        if (dt < 2600 || dt > 2650) begin
            errors = errors + 1; $display("FAIL: sample period %0d not ~2625", dt);
        end
        if (bdt < 19 || bdt > 22) begin
            errors = errors + 1; $display("FAIL: bclk half %0d not ~20/21", bdt);
        end
        if (din === 1'bx) begin
            errors = errors + 1; $display("FAIL: din is X");
        end
        if (lrclk === 1'bx) begin
            errors = errors + 1; $display("FAIL: lrclk is X");
        end
        if (errors == 0) $display("PASS tb_i2s");
        else $display("FAIL tb_i2s errors=%0d", errors);
        $finish;
    end
endmodule
