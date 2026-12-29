`timescale 1ns/1ps
module tb_rayh;
    reg clk=0, rst=1; always #8 clk=~clk;
    reg cmd_start=0, cmd_word_v=0, cmd_end=0;
    reg [7:0] cmd_op=0; reg [23:0] cmd_hdr=0; reg [39:0] cmd_word=0;
    wire cmd_hold, busy, err;
    wire clr;
    assign clr = 1'b0;
    wire e_req,e_wr,e_ack; wire [22:0] e_addr; wire [31:0] e_din32; wire [3:0] e_dqm;
    reg [31:0] rdata;
    reg e_ready;
    reg [2:0] rbusy;
    wire idle;
    assign idle = (rbusy==0);
    assign e_ack = e_req && idle;
    reg [7:0] mem[0:1048575];
    always @(posedge clk) begin
        if(idle && e_req) begin
            if(e_wr) begin
                if(!e_dqm[0]) mem[e_addr]  <= e_din32[7:0];
                if(!e_dqm[1]) mem[e_addr+1]<= e_din32[15:8];
                if(!e_dqm[2]) mem[e_addr+2]<= e_din32[23:16];
                if(!e_dqm[3]) mem[e_addr+3]<= e_din32[31:24];
            end
            rbusy<=3;
        end else if(rbusy!=0) rbusy<=rbusy-1;
    end
    blit_engine #(.FB_W(320),.FB_H(240)) eng(
        .clk_63(clk),.rst_63(rst),.cmd_start(cmd_start),.cmd_op(cmd_op),.cmd_hdr(cmd_hdr),
        .cmd_word_v(cmd_word_v),.cmd_word(cmd_word),.cmd_end(cmd_end),.cmd_hold(cmd_hold),
        .engine_busy(busy),.engine_err(err),.err_clr(clr),.e_req(e_req),.e_wr(e_wr),
        .e_addr(e_addr),.e_din32(e_din32),.e_dqm(e_dqm),.e_ack(e_ack),.e_ready(e_ready),
        .e_rdata(rdata),.draw_page(1'b1));
    task push1(input [39:0] w); begin
        @(negedge clk); cmd_word_v=1; cmd_word=w; @(negedge clk); cmd_word_v=0;
    end endtask
    integer i, wr;
    initial begin
        rdata=32'd0; e_ready=0; rbusy=0;
        repeat(5) @(posedge clk); rst=0; repeat(3) @(posedge clk);
        // RAYH: gw=0, cols (t=50,b=100,c=92) x4
        @(negedge clk);
        cmd_start=1; cmd_op=8'h23; cmd_hdr={8'd0,8'd50,8'd100};
        @(negedge clk); cmd_start=0;
        push1({8'd0,8'd50,8'd100,8'd92,8'd50});   // pb3..pb7 = c0,t1,b1,c1,t2
        push1({8'd100,8'd92,8'd50,8'd100,8'd92}); // pb8..pb12 = b2,c2,t3,b3,c3
        // wait for busy to rise then fall
        i=0; while(busy && i<100000) begin @(posedge clk); i=i+1; end
        $display("busy dropped after %0d cycles (never-rose ok)", i);
        // check pixels: page B base=0x80000; but addr here uses draw_page=1 -> {3'b000,1,f_off}
        wr=0; for(i=0;i<256;i=i+1) if(mem[23'h80000+ (50)*320 + i] != 8'h00) wr=wr+1;
        $display("row50 wrote %0d bytes (expect 4: cols0..3=92)", wr);
        $display("mem[50,0..3]=%02x %02x %02x %02x", mem[23'h80000+50*320+0],mem[23'h80000+50*320+1],mem[23'h80000+50*320+2],mem[23'h80000+50*320+3]);
        $display("mem[99,0..3]=%02x %02x %02x %02x (expect 92*4)", mem[23'h80000+99*320+0],mem[23'h80000+99*320+1],mem[23'h80000+99*320+2],mem[23'h80000+99*320+3]);
        $display("mem[100,x] outside span=%02x", mem[23'h80000+100*320+0]);
        $finish;
    end
initial begin #2000000; $display("TIMEOUT busy=%b", busy); $finish; end
endmodule
