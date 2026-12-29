// Model a DQ bus which settles 2 ns AFTER the old rising-edge sample,
// and releases 2 ns after the following falling edge. Check every byte.
`timescale 1ns/1ps
module tb_unified_photo;
    reg clk=0,sys=0,rst=1;
    always #8 clk=~clk;
    always #4 sys=~sys;
    reg [9:0] x=0,y=479;
    reg [2:0] phase=0;
    wire ce=phase==4;
    wire [7:0] rgb;
    wire [22:0] addr;
    wire rd;
    reg [31:0] dq;
    reg ready=0,busy=0;
    integer count=0;
    wire [1:0] check;
    reg [31:0] reference=0;
    integer i;
    reg started=0;
    function [7:0] pixel(input integer n);
        pixel=(n*73)^(n>>8);
    endfunction
    sdram_framebuffer_scanout #(.MEDIA(1)) dut(
        .clk_63(clk),.rst_63(rst),.clk_126(sys),.rst_126(rst),
        .pixel_ce(ce),.pixel_x(x),.pixel_y(y),.page_req(1'b0),
        .media_check(check),.media_write(1'b0),.media_still(1'b1),
        .media_view(3'b100),.eng_req(1'b0),.eng_wr(1'b0),
        .rd(rd),.addr(addr),.busy(busy),.data_ready(ready),.dout32(dq),.gfx_rgb332(rgb));
    always @(posedge sys) if(!rst) begin
        phase<=ce ? 0 : phase+1'b1;
        if(ce) begin
            if(started && x<640) begin
                if(rgb!==pixel(y*640+x)) $fatal(1,"x=%d y=%d rgb=%h",x,y,rgb);
                count=count+1;
            end
            if(x==799 && started && y==479) begin
                if(count!=480*640 || check!==2'b10) $fatal(1,"check=%b",check);
                $display("PASS photo scanout, %d pixels with delayed DQ",count);
                $finish;
            end
            x<=x==799 ? 0 : x+1'b1;
            if(x==799) started<=1;
            if(x==799) y<=y==479 ? 0 : y+1'b1;
        end
    end
    integer base;
    always @(posedge clk) if(rd) begin
        busy<=1;
        base=addr-23'h300000;
        repeat(3) @(posedge clk);
        ready<=1;
        @(posedge clk);
        ready<=0;
        busy<=0;
        #2 dq={pixel(base+3),pixel(base+2),pixel(base+1),pixel(base)};
        #8 dq=32'bx;
    end
    initial begin
        force dut.p_state=3;
        repeat(10) @(negedge clk);
        for(i=0;i<307200;i=i+4)
            reference=dut.fold_word(reference,{pixel(i+3),pixel(i+2),pixel(i+1),pixel(i)});
        dut.check_media.expected[0]=reference;
        rst=0;
        dut.tick_cnt=479;
        #20000000;$fatal(1,"timeout");
    end
endmodule
