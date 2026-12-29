// Verify physical row reads, per-page origin and every line RAM halfword.
`timescale 1ns/1ps
module tb_scroll;
    reg clk=0,sys=0,rst=1,page=0,we=0,gfx=1;
    reg [23:0] data;
    reg [31:0] q;
    reg [2:0] delay_r=0;
    wire [22:0] addr;
    wire rd;
    always #4 sys=~sys;
    always #8 clk=~clk;
    sdram_framebuffer_scanout #(.SCROLL(1)) dut(
        .clk_63(clk),.clk_126(sys),.rst_63(rst),.rst_126(rst),
        .graphics(gfx),.scroll_write(we),.scroll_data(data),.page_req(page),
        .pixel_ce(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),
        .eng_req(1'b0),.media_view(3'b0),.gfx16(1'b0),
        .rd(rd),.addr(addr),.busy(|delay_r),.data_ready(delay_r==1),.dout32(q));
    integer words,base;
    always @(posedge clk) begin
        if(rd) begin
            if(addr !== base+words*4) $fatal(1,"row %h expected %h",addr,base+words*4);
            q <= {words[14:0],1'b1,words[14:0],1'b0};
            words=words+1;
            delay_r<=6;
        end else if(delay_r) delay_r<=delay_r-1;
    end
    task origin(input [7:0] x,input [8:0] y);
        begin
            @(negedge clk); data={x,y[7:0],7'b0,y[8]}; we=1;
            @(negedge clk); we=0;
        end
    endtask
    task line(input integer row,input integer p,input integer x,input integer y);
        integer i,t;
        reg [15:0] actual;
        begin
            @(negedge clk);
            dut.tick_cnt=row==0 ? 479 : row-1;
            base=p*524288+((row+y)%480)*640;
            words=0;
            force dut.tick_edge=1;
            @(negedge clk); release dut.tick_edge;
            t=0;
            while(dut.f_state!=0 && t<2000) begin @(negedge clk); t=t+1; end
            if(words!=160 || t>=2000) $fatal(1,"words=%d cycles=%d",words,t);
            for(i=0;i<320;i=i+1) begin
                actual=dut.f_buf ? dut.lbuf1[i] : dut.lbuf0[i];
                if(actual !== (i+2*x)%320) $fatal(1,"index=%d got %d",i,actual);
            end
        end
    endtask
    initial begin
        repeat(6) @(negedge clk); rst=0;
        repeat(6) @(negedge clk); dut.p_state=3;
        origin(159,479);
        line(1,0,0,0);
        page=1; repeat(4) @(negedge clk);
        line(0,1,159,479);
        line(1,1,159,479);
        line(479,1,159,479);
        origin(37,91);
        origin(160,0);
        origin(0,480);
        line(24,1,159,479);
        page=0; repeat(4) @(negedge clk);
        line(0,0,37,91);
        line(389,0,37,91);
        gfx=0; repeat(5) @(negedge clk);
        line(0,0,0,0);
        $display("SCROLL PASS"); $finish;
    end
endmodule
