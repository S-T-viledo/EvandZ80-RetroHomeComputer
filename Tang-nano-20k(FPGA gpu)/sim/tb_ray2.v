// tb_ray2.v -- Stage 22: 320x240 2x2 RAY2 columns.
`timescale 1ns/1ps
module tb_ray2;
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
    task prayclr; begin pb(8'h24);pb(8'h00);pb(8'h00);pb(8'h00);pb(8'h00); end endtask
    task pray2(input [8:0] col,input [7:0] top,input [7:0] bot,input [7:0] c,input [7:0] dep);
        begin pb(8'h21);pb(8'h01);pb(col[7:0]);pb({7'd0,col[8]});pb(top);pb(bot);pb(c);pb(dep);pb(0);pb(0); end endtask
    task waitidle(input [15:0] t); integer g; begin g=0;
        while(((ret!=t)||!cdone||ebusy)&&(g<2000000)) begin @(posedge clk126); g=g+1; end
        if(g>=2000000) begin $display("FAIL timeout ret=%0d tgt=%0d",ret,t); $finish; end end endtask
    function [7:0] gb(input integer p); begin gb=mem[p>>2][(p%4)*8 +: 8]; end endfunction
    integer errors=0; integer x,y; reg [7:0] v;
    task chk(input integer px,input integer py,input [7:0] e); begin
        v=gb(py*640+px); if(v!==e) begin $display("FAIL (%0d,%0d)=%02x exp %02x",px,py,v,e); errors=errors+1; end end endtask
    initial begin
        repeat(20) @(posedge clk126); rst=0; repeat(20) @(posedge clk126);
        pclear(8'h10); waitidle(1);
        prayclr; waitidle(2);
        // col=10, top=10, bot=20 -> x 20..21, y 20..41, 2x2 blocks
        pray2(9'd10,8'd10,8'd20,8'hE0,8'd100); waitidle(3);
        for(y=20;y<42;y=y+1) for(x=20;x<22;x=x+1) chk(x,y,8'hE0);
        chk(22,20,8'h10); chk(19,20,8'h10); chk(20,19,8'h10); chk(20,42,8'h10);
        // farther on same col -> rejected
        pray2(9'd10,8'd10,8'd20,8'hFF,8'd200); waitidle(4);
        chk(20,20,8'hE0);
        // nearer -> overwrite
        pray2(9'd10,8'd10,8'd20,8'hFF,8'd50); waitidle(5);
        chk(20,20,8'hFF); chk(21,41,8'hFF);
        // boundary column 319 -> x 638..639
        pray2(9'd319,8'd0,8'd5,8'hFC,8'd10); waitidle(6);
        chk(638,0,8'hFC); chk(639,0,8'hFC); chk(639,11,8'hFC); chk(637,0,8'h10);
        if(errors==0) $display("TB RESULT: PASS (RAY2 2x2, depth rej/overwrite, col319)");
        else $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin #80000000; $display("TB RESULT: FAIL (timeout)"); $finish; end
endmodule
