`timescale 1ns / 1ps
// i2s_tx bit mapping check by per-bit position (no receiver window ambiguity).
module tb_i2s_data;
    reg clk=0; always #3.968254 clk=~clk;
    reg reset=1;
    reg signed [15:0] sval = 16'sd0;
    wire bclk,lrclk,din,tick;
    i2s_tx dut(.clk(clk),.reset(reset),.sample_l(sval),.sample_r(sval),
               .bclk(bclk),.lrclk(lrclk),.din(din),.sample_tick(tick));
    always @(posedge clk) if (tick) sval <= sval + 16'sd1234;

    reg prev_lr=0; integer p=0;
    reg signed [15:0] exp_l=0, exp_r=0;
    integer err=0, frames=0;
    always @(posedge bclk) begin
        if (lrclk !== prev_lr) begin
            p = 0; prev_lr = lrclk;
            if (lrclk==1'b0) exp_l = dut.sl; else exp_r = dut.sr;
        end else p = p + 1;
        if (p>=1 && p<=16) begin
            if (lrclk==1'b0) begin if (din !== exp_l[16-p]) begin err=err+1; if(err<8)$display("L pos=%0d din=%b exp=%b",p,din,exp_l[16-p]); end end
            else             begin if (din !== exp_r[16-p]) begin err=err+1; if(err<8)$display("R pos=%0d din=%b exp=%b",p,din,exp_r[16-p]); end end
        end
        if (p==31) frames=frames+1;
    end

    initial begin
        reset=1; repeat(20) @(posedge clk); reset=0;
        repeat(4000) @(posedge bclk);
        if (err==0) $display("PASS tb_i2s_data (frames=%0d)",frames);
        else $display("FAIL tb_i2s_data err=%0d",err);
        $finish;
    end
endmodule
