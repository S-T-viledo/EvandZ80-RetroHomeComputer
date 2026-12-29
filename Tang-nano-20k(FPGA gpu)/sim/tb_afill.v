// tb_afill.v -- Stage 19 alpha-blended fill (0x0C).
`timescale 1ns/1ps
module tb_afill;
    reg clk126=0, clk63=0, rst=1;
    always #4 clk126=~clk126;
    always #8 clk63=~clk63;
    reg push=0; reg [7:0] push_data=0; reg clr_err_tb=0;
    wire e_req,e_wr; wire [22:0] e_addr; wire [31:0] e_din32; wire [3:0] e_dqm;
    wire e_ack; reg e_ready=0; wire [31:0] e_rdata; wire draw_page=1'b0;
    reg [31:0] mem [0:2097151];
    reg [2:0] busy=0; wire idle=(busy==0); assign e_ack=e_req&&idle;
    reg [1:0] rdl=0; reg [22:2] rda; reg [31:0] erd=0; assign e_rdata=erd;
    always @(posedge clk63) begin
        if(rst) begin busy<=0; rdl<=0; e_ready<=0; erd<=0; end
        else begin
            if(e_ack) begin busy<=3'd5; rdl<= e_wr?2'd0:2'd3; if(!e_wr) rda<=e_addr[22:2]; end
            if(busy!=0) busy<=busy-1;
            if(rdl!=0) begin rdl<=rdl-1; e_ready<=(rdl==1); if(rdl==1) erd<=mem[rda]; end else e_ready<=0;
            if(e_ack&&e_wr) begin
                if(!e_dqm[0]) mem[e_addr[22:2]][7:0]<=e_din32[7:0];
                if(!e_dqm[1]) mem[e_addr[22:2]][15:8]<=e_din32[15:8];
                if(!e_dqm[2]) mem[e_addr[22:2]][23:16]<=e_din32[23:16];
                if(!e_dqm[3]) mem[e_addr[22:2]][31:24]<=e_din32[31:24];
            end
        end
    end
    wire cs,cwv,ce,chh; wire [7:0] cop; wire [23:0] chdr; wire [39:0] cwd;
    wire ebusy,eerr,ecclr; wire ferr,cdone,fack; wire [7:0] flo; wire fhi; wire [2:0] ph;
    wire [23:0] tag; wire [15:0] ret;
    gfx_command_fifo uf(.clk_126(clk126),.rst_126(rst),.push(push),.push_data(push_data),
        .flush_req(1'b0),.clr_err(clr_err_tb),.free_lo(flo),.free_hi(fhi),.byte_phase(ph),
        .flush_ack(fack),.fifo_error(ferr),.cmd_done(cdone),.last_tag(tag),.retire_count(ret),
        .clk_63(clk63),.rst_63(rst),.cmd_start(cs),.cmd_op(cop),.cmd_hdr(chdr),
        .cmd_word_v(cwv),.cmd_word(cwd),.cmd_end(ce),.cmd_hold(chh),.engine_busy(ebusy),
        .engine_err(eerr),.err_clr_pulse(ecclr));
    blit_engine ue(.clk_63(clk63),.rst_63(rst),.cmd_start(cs),.cmd_op(cop),.cmd_hdr(chdr),
        .cmd_word_v(cwv),.cmd_word(cwd),.cmd_end(ce),.cmd_hold(chh),.engine_busy(ebusy),
        .engine_err(eerr),.err_clr(ecclr),.e_req(e_req),.e_wr(e_wr),.e_addr(e_addr),
        .e_din32(e_din32),.e_dqm(e_dqm),.e_ack(e_ack),.e_ready(e_ready),.e_rdata(e_rdata),
        .draw_page(draw_page));

    task pb(input [7:0] b); begin @(negedge clk126); push=1; push_data=b; @(negedge clk126); push=0; end endtask
    task pclear(input [7:0] c); begin pb(8'h03);pb(8'h00);pb(c);pb(8'h00);pb(8'h00); end endtask
    task pafill(input [15:0] x,input [15:0] y,input [15:0] w,input [15:0] h,input [7:0] c,input [7:0] a);
        begin pb(8'h0C);pb(8'h02);pb(x[7:0]);pb(x[15:8]);pb(y[7:0]);pb(y[15:8]);
              pb(w[7:0]);pb(w[15:8]);pb(h[7:0]);pb(h[15:8]);pb(c);pb(a);pb(0);pb(0);pb(0); end endtask
    task waitidle(input [15:0] t); integer g; begin g=0;
        while(((ret!=t)||!cdone||ebusy)&&(g<2000000)) begin @(posedge clk126); g=g+1; end
        if(g>=2000000) begin $display("FAIL timeout ret=%0d tgt=%0d",ret,t); $finish; end end endtask
    function [7:0] gb(input integer p); begin gb=mem[p>>2][(p%4)*8 +: 8]; end endfunction
    function [7:0] blend(input [7:0] d,input [7:0] c,input [7:0] a);
        integer t;
        begin
            t = d * (256 - a) + c * a;
            blend = t >> 8;
        end
    endfunction
    integer errors=0; integer x,y; reg [7:0] v,exp_;
    task chk(input integer px,input integer py,input [7:0] e); begin
        v=gb(py*640+px); if(v!==e) begin $display("FAIL (%0d,%0d)=%02x exp %02x",px,py,v,e); errors=errors+1; end end endtask

    initial begin
        repeat(20) @(posedge clk126); rst=0; repeat(20) @(posedge clk126);
        pclear(8'h10); waitidle(1);
        // alpha 128 over bg 0x10, color 0xE0, unaligned x=5,w=7
        pafill(16'd5,16'd6,16'd7,16'd4,8'hE0,8'd128); waitidle(2);
        exp_ = blend(8'h10,8'hE0,8'd128);
        for(y=6;y<10;y=y+1) for(x=5;x<12;x=x+1) chk(x,y,exp_);
        chk(4,6,8'h10); chk(12,6,8'h10);
        // alpha 255 -> color (approx)
        pafill(16'd20,16'd20,16'd4,16'd2,8'hE0,8'd255); waitidle(3);
        exp_ = blend(8'h10,8'hE0,8'd255);
        for(y=20;y<22;y=y+1) for(x=20;x<24;x=x+1) chk(x,y,exp_);
        // alpha 0 -> unchanged bg
        pafill(16'd30,16'd30,16'd4,16'd2,8'hE0,8'd0); waitidle(4);
        for(y=30;y<32;y=y+1) for(x=30;x<34;x=x+1) chk(x,y,8'h10);
        if(errors==0) $display("TB RESULT: PASS (alpha 128/255/0, unaligned)");
        else $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin #60000000; $display("TB RESULT: FAIL (timeout)"); $finish; end
endmodule
