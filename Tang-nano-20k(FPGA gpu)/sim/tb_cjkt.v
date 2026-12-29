// tb_cjkt.v -- CJK_TEXT (0x10) test: streamed run of 16x16 glyphs.
// Preloads '中' at grid index 1234 and an all-zero (blank) slot at 1236, then
// issues CJK_TEXT [1234,1236,1234] at (100,200) color 0xFC.  Expects:
//   glyph0 @x=100 -> '中' pixels 0xFC, rest 0xAA
//   glyph1 @x=116 -> fully blank (slot 1236 all zero -> no writes, stays 0xAA)
//   glyph2 @x=132 -> '中' again
//   x>=148 untouched
// This proves streaming order, 16px advance, and per-index font routing.
`timescale 1ns/1ps
module tb_cjkt;
    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4 clk126 = ~clk126;
    always #8 clk63  = ~clk63;

    reg push = 1'b0; reg [7:0] push_data = 8'd0;
    wire e_req, e_wr; wire [22:0] e_addr; wire [31:0] e_din32; wire [3:0] e_dqm;
    wire e_ack; reg e_ready = 1'b0; reg [31:0] e_rdata_r = 32'd0; wire [31:0] e_rdata = e_rdata_r;
    wire draw_page = 1'b0;

    reg [31:0] fb [0:2097151];
    reg [22:0] rd_addr_r; reg [2:0] busy_cnt = 3'd0; reg [1:0] rd_lat = 2'd0;
    wire sdram_idle = (busy_cnt == 3'd0);
    assign e_ack = e_req && sdram_idle;
    integer wr_ops = 0;

    always @(posedge clk63) begin
        if (rst) begin busy_cnt <= 0; rd_lat <= 0; e_ready <= 0; end
        else begin
            if (e_ack) begin
                busy_cnt <= 5;
                if (e_wr) begin
                    rd_lat <= 0;
                    if (!e_dqm[0]) fb[e_addr[22:2]][7:0]   <= e_din32[7:0];
                    if (!e_dqm[1]) fb[e_addr[22:2]][15:8]  <= e_din32[15:8];
                    if (!e_dqm[2]) fb[e_addr[22:2]][23:16] <= e_din32[23:16];
                    if (!e_dqm[3]) fb[e_addr[22:2]][31:24] <= e_din32[31:24];
                    wr_ops <= wr_ops + 1;
                end else begin rd_lat <= 3; rd_addr_r <= e_addr; end
            end
            if (busy_cnt != 0) busy_cnt <= busy_cnt - 1;
            if (rd_lat != 0) begin
                rd_lat <= rd_lat - 1; e_ready <= (rd_lat == 1);
                if (rd_lat == 1) e_rdata_r <= fb[rd_addr_r[22:2]];
            end else e_ready <= 0;
        end
    end

    wire cmd_start, cmd_word_v, cmd_end, cmd_hold;
    wire [7:0] cmd_op; wire [23:0] cmd_hdr; wire [39:0] cmd_word;
    wire engine_busy, engine_err, err_clr_pulse, fifo_error, cmd_done, flush_ack;
    wire [7:0] free_lo; wire free_hi; wire [2:0] byte_phase; wire [23:0] last_tag; wire [15:0] retire_count;

    gfx_command_fifo u_fifo (
        .clk_126(clk126), .rst_126(rst), .push(push), .push_data(push_data),
        .flush_req(1'b0), .clr_err(1'b0), .free_lo(free_lo), .free_hi(free_hi),
        .byte_phase(byte_phase), .flush_ack(flush_ack), .fifo_error(fifo_error),
        .cmd_done(cmd_done), .last_tag(last_tag), .retire_count(retire_count),
        .clk_63(clk63), .rst_63(rst), .cmd_start(cmd_start), .cmd_op(cmd_op),
        .cmd_hdr(cmd_hdr), .cmd_word_v(cmd_word_v), .cmd_word(cmd_word),
        .cmd_end(cmd_end), .cmd_hold(cmd_hold), .engine_busy(engine_busy),
        .engine_err(engine_err), .err_clr_pulse(err_clr_pulse));

    blit_engine u_eng (
        .clk_63(clk63), .rst_63(rst), .cmd_start(cmd_start), .cmd_op(cmd_op),
        .cmd_hdr(cmd_hdr), .cmd_word_v(cmd_word_v), .cmd_word(cmd_word),
        .cmd_end(cmd_end), .cmd_hold(cmd_hold), .engine_busy(engine_busy),
        .engine_err(engine_err), .err_clr(err_clr_pulse), .e_req(e_req), .e_wr(e_wr),
        .e_addr(e_addr), .e_din32(e_din32), .e_dqm(e_dqm), .e_ack(e_ack),
        .e_ready(e_ready), .e_rdata(e_rdata), .draw_page(draw_page));

    reg [7:0] G [0:31];
    initial begin
        G[0]=8'h01;G[1]=8'h00;G[2]=8'h01;G[3]=8'h00;G[4]=8'h01;G[5]=8'h00;G[6]=8'h01;G[7]=8'h00;
        G[8]=8'h3F;G[9]=8'hF8;G[10]=8'h21;G[11]=8'h08;G[12]=8'h21;G[13]=8'h08;G[14]=8'h21;G[15]=8'h08;
        G[16]=8'h21;G[17]=8'h08;G[18]=8'h21;G[19]=8'h08;G[20]=8'h3F;G[21]=8'hF8;G[22]=8'h21;G[23]=8'h08;
        G[24]=8'h01;G[25]=8'h00;G[26]=8'h01;G[27]=8'h00;G[28]=8'h01;G[29]=8'h00;G[30]=8'h01;G[31]=8'h00;
    end
    localparam integer FBW = 32'h200000 >> 2;
    integer i, p;
    initial begin
        for (i = 0; i < 2097152; i = i + 1) fb[i] = 32'hAAAAAAAA;
        for (p = 0; p < 8; p = p + 1) fb[FBW + 1234*8 + p] = {G[4*p+3],G[4*p+2],G[4*p+1],G[4*p]};
        for (p = 0; p < 8; p = p + 1) fb[FBW + 1236*8 + p] = 32'h00000000;   // blank
    end

    // CJK_TEXT 0x10 len=3: x=100 y=200 color=FC count=3 idx=[1234,1236,1234]
    reg [7:0] script [0:64]; integer slen;
    initial begin
        script[0]=8'h10; script[1]=8'h03; script[2]=8'h64; script[3]=8'h00; script[4]=8'hC8;
        script[5]=8'h00; script[6]=8'hFC; script[7]=8'h03; script[8]=8'hD2; script[9]=8'h04;
        script[10]=8'hD4; script[11]=8'h04; script[12]=8'h00; script[13]=8'h00; script[14]=8'h00;
        script[15]=8'hD2; script[16]=8'h04; script[17]=8'h00; script[18]=8'h00; script[19]=8'h00;
        slen = 20;
    end
    integer j; reg pushed = 1'b0;
    initial begin
        repeat (10) @(posedge clk63); rst = 1'b0; repeat (10) @(posedge clk126);
        for (j = 0; j < slen; j = j + 1) begin
            @(negedge clk126); push=1; push_data=script[j];
            @(negedge clk126); push=0; @(negedge clk126);
        end
        pushed = 1'b1; $display("[%0t] pushed %0d bytes", $time, slen);
    end

    integer errs;
    task check_glyph(input integer x0, input integer is_zhong);
        integer r, c, widx, lane, nset; reg [15:0] row16; reg [7:0] v; reg want;
        begin
            nset = 0;
            for (r = 0; r < 16; r = r + 1) begin
                row16 = {G[2*r], G[2*r+1]};
                for (c = 0; c < 16; c = c + 1) begin
                    widx = ((200 + r) * 640 + x0 + c) >> 2; lane = (x0 + c) & 3;
                    v = fb[widx] >> (8*lane);
                    want = is_zhong ? row16[15-c] : 1'b0;
                    if (want) nset = nset + 1;
                    if (want && v !== 8'hFC) begin $display("x%d set px %0d,%0d=%02x",x0,c,r,v); errs=errs+1; end
                    if (!want && v !== 8'hAA) begin $display("x%d clear px %0d,%0d=%02x (drew!)",x0,c,r,v); errs=errs+1; end
                end
            end
            $display("glyph x=%0d %s set=%0d", x0, is_zhong?"中":"blank", nset);
        end
    endtask

    integer t; reg prev_done = 1'b1; reg armed = 1'b0;
    initial begin
        errs = 0; wait (rst == 1'b0);
        for (t = 0; t < 20000; t = t + 1) begin
            @(posedge clk63);
            if (pushed && !armed && u_fifo.wr_ptr == 9'd4) armed = 1'b1;
            if (armed && cmd_done && !prev_done) begin
                $display("[%0t] CMD_DONE ops=%0d retired=%0d fifo_err=%b eng_err=%b", $time, wr_ops, retire_count, fifo_error, engine_err);
                check_glyph(100, 1'b1);
                check_glyph(116, 1'b0);
                check_glyph(132, 1'b1);
                if (errs == 0 && !engine_err && !fifo_error) $display("TB RESULT: PASS");
                else $display("TB RESULT: FAIL (%0d errors)", errs);
                $finish;
            end
            prev_done = cmd_done;
            if (fifo_error || engine_err) $display("[%0t] ERROR fifo=%b eng=%b", $time, fifo_error, engine_err);
        end
        $display("TB RESULT: WEDGE");
        $finish;
    end
endmodule
