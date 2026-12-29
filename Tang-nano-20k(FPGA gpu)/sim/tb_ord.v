`timescale 1ns/1ps
module tb_ord;
    reg clk=0,rst=1; always #8 clk=~clk;
    reg cs=0,cwv=0,ce=0; reg [7:0] co=0; reg [23:0] ch=0; reg [39:0] cw=0;
    wire hold,busy,err; wire clr; assign clr=1'b0;
    wire er,ew,ea; wire [22:0] eaddr; wire [31:0] edin; wire [3:0] edqm;
    reg [31:0] rdata; reg erdy; reg [2:0] rbusy; wire idle; assign idle=(rbusy==0);
    assign ea=er&&idle;
    reg [7:0] mem[0:1048575];
    always @(posedge clk) begin
        if(idle&&er) begin
            if(ew) begin
                if(!edqm[0]) mem[eaddr]<=edin[7:0];
                if(!edqm[1]) mem[eaddr+1]<=edin[15:8];
                if(!edqm[2]) mem[eaddr+2]<=edin[23:16];
                if(!edqm[3]) mem[eaddr+3]<=edin[31:24];
            end
            rbusy<=3;
        end else if(rbusy!=0) rbusy<=rbusy-1;
    end
    blit_engine #(.FB_W(320),.FB_H(240)) eng(.clk_63(clk),.rst_63(rst),.cmd_start(cs),.cmd_op(co),.cmd_hdr(ch),
        .cmd_word_v(cwv),.cmd_word(cw),.cmd_end(ce),.cmd_hold(hold),.engine_busy(busy),.engine_err(err),.err_clr(clr),
        .e_req(er),.e_wr(ew),.e_addr(eaddr),.e_din32(edin),.e_dqm(edqm),.e_ack(ea),.e_ready(erdy),.e_rdata(rdata),.draw_page(1'b1));
    task p1(input [39:0] w); begin @(negedge clk); cwv=1; cw=w; @(negedge clk); cwv=0; end endtask
    integer i;
    initial begin
        rdata=0;erdy=0;rbusy=0;
        repeat(5)@(posedge clk); rst=0; repeat(3)@(posedge clk);
        @(negedge clk); cs=1; co=8'h23; ch={8'd5,8'd50,8'd100}; @(negedge clk); cs=0;
        // pb: gw=5, t0,b0,c0=50,100,11 ; t1,b1,c1=50,100,22 ; t2,b2,c2=50,100,33 ; t3,b3,c3=50,100,44
        // word1 pb3..pb7 = c0,t1,b1,c1,t2 = 11,50,100,22,50
        p1({8'd11,8'd50,8'd100,8'd22,8'd50});
        // word2 pb8..pb12 = b2,c2,t3,b3,c3 = 100,33,50,100,44
        p1({8'd100,8'd33,8'd50,8'd100,8'd44});
        i=0; while(busy&&i<200000) begin @(posedge clk); i=i+1; end
        $display("gw=5 columns 20..23 (x=5*4..): bytes = %02x %02x %02x %02x",
            mem[23'h80000+60*320+20],mem[23'h80000+60*320+21],mem[23'h80000+60*320+22],mem[23'h80000+60*320+23]);
        $display("expect 11 22 33 44");
        $finish;
    end
initial begin #1000000; $display("TIMEOUT"); $finish; end
endmodule
