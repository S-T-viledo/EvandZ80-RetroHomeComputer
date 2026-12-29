`timescale 1ns/1ps
module tb_ray1;
    reg clk=0, rst=1; always #4 clk=~clk;
    reg start=0; wire busy,done,valid,side;
    wire [7:0] hh; wire [15:0] bot,lh,perp; wire [9:0] maddr; reg [7:0] mdata;
    reg signed [15:0] px,py,dx,dy,plx,ply,camx;
    reg [7:0] rmap [0:1023]; integer mi,mj;
    initial begin
        for(mj=0;mj<32;mj=mj+1) for(mi=0;mi<32;mi=mi+1) begin
            if(mi==0||mj==0||mi==31||mj==31) rmap[mj*32+mi]=2;
            else if(mi>=8&&mi<12) rmap[mj*32+mi]=0;
            else if(mj>=15&&mj<19&&mi>=4&&mi<28) rmap[mj*32+mi]=0;
            else rmap[mj*32+mi]=1+((mi*7+mj*13)%4);
        end
    end
    always @(posedge clk) mdata<=rmap[maddr];
    raycast_col dut(.clk(clk),.rst(rst),.start(start),
        .px(px),.py(py),.dx(dx),.dy(dy),.plx(plx),.ply(ply),.camx(camx),
        .maddr(maddr),.mdata(mdata),.busy(busy),.done(done),.valid(valid),
        .hit_h(hh),.side(side),.bottom(bot),.lineh(lh),.perp_o(perp));
    integer k;
    task one(input signed [15:0] cc); begin
        camx=cc; @(negedge clk); start=1; @(negedge clk); start=0;
        k=0; while(!done && k<200000) begin @(posedge clk); k=k+1; end
        $display("camx=%0d valid=%b hit_h=%0d side=%b bottom=%0d lineh=%0d perp=%0d cyc=%0d",
                 cc, valid, hh, side, bot, lh, perp, k);
    end endtask
    initial begin
        px=16'sd2560; py=16'sd512; dx=16'sd0; dy=16'sd256; plx=-16'sd169; ply=16'sd0;
        repeat(5) @(posedge clk); rst=0; repeat(5) @(posedge clk);
        one(16'sd0);
        one(16'sd256);
        one(-16'sd256);
        one(16'sd128);
        $finish;
    end
endmodule
