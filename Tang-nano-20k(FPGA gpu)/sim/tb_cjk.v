// tb_cjk.v -- RTL testbench for the CJK path (FONT_LOAD 0x0F + CJK_CHAR 0x0E).
//
// Pushes a raw command byte stream through the real packer + gfx_command_fifo
// + blit_engine, against a 5-cycle SDRAM stub that ALSO returns read data
// from a cold start. The optional real card blob or a synthetic grid supplies
// the glyph at GB2312 D6D0. No font words are preloaded into SDRAM.
//   1. FONT_LOAD bytes 01..10 landed at font byte offset 0 (0x200000).
//   2. Every CJK pixel at (100+c,100+r) equals 0xFC where the glyph bit is
//      set, and stays 0xAA (untouched) where clear -> transparency proven.
`timescale 1ns/1ps
module tb_cjk;

    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4 clk126 = ~clk126;
    always #8 clk63  = ~clk63;

    reg        push = 1'b0;
    reg [7:0]  push_data = 8'd0;

    wire        e_req, e_wr;
    wire [22:0] e_addr;
    wire [31:0] e_din32;
    wire [3:0]  e_dqm;
    wire        e_ack;
    reg         e_ready = 1'b0;
    reg  [31:0] e_rdata_r = 32'd0;
    wire [31:0] e_rdata = e_rdata_r;
    wire        draw_page = 1'b0;

    // ---- 8 MB / 4 fake SDRAM ----
    reg [31:0] fb [0:2097151];
    reg  [22:0] rd_addr_r;
    reg  [2:0]  busy_cnt = 3'd0;
    reg  [1:0]  rd_lat = 2'd0;
    wire        sdram_idle = (busy_cnt == 3'd0);
    assign      e_ack = e_req && sdram_idle;
    integer     wr_ops = 0;

    always @(posedge clk63) begin
        if (rst) begin
            busy_cnt <= 3'd0; rd_lat <= 2'd0; e_ready <= 1'b0;
        end else begin
            if (e_ack) begin
                busy_cnt <= 3'd5;
                if (e_wr) begin
                    rd_lat <= 2'd0;
                    // DQM active-low: a low lane writes.
                    if (!e_dqm[0]) fb[e_addr[22:2]][7:0]   <= e_din32[7:0];
                    if (!e_dqm[1]) fb[e_addr[22:2]][15:8]  <= e_din32[15:8];
                    if (!e_dqm[2]) fb[e_addr[22:2]][23:16] <= e_din32[23:16];
                    if (!e_dqm[3]) fb[e_addr[22:2]][31:24] <= e_din32[31:24];
                    wr_ops <= wr_ops + 1;
                end else begin
                    rd_lat <= 2'd3;
                    rd_addr_r <= e_addr;
                end
            end
            if (busy_cnt != 3'd0) busy_cnt <= busy_cnt - 3'd1;
            if (rd_lat != 2'd0) begin
                rd_lat  <= rd_lat - 2'd1;
                e_ready <= (rd_lat == 2'd1);
                if (rd_lat == 2'd1) e_rdata_r <= fb[rd_addr_r[22:2]];
            end else begin
                e_ready <= 1'b0;
            end
        end
    end

    // ---- DUTs ----
    wire        cmd_start, cmd_word_v, cmd_end, cmd_hold;
    wire [7:0]  cmd_op;
    wire [23:0] cmd_hdr;
    wire [39:0] cmd_word;
    wire        engine_busy, engine_err, err_clr_pulse;
    wire        fifo_error, cmd_done, flush_ack;
    wire [7:0]  free_lo;
    wire        free_hi;
    wire [2:0]  byte_phase;
    wire [23:0] last_tag;
    wire [15:0] retire_count;

    gfx_command_fifo u_fifo (
        .clk_126(clk126), .rst_126(rst),
        .push(push), .push_data(push_data),
        .flush_req(1'b0), .clr_err(1'b0),
        .free_lo(free_lo), .free_hi(free_hi), .byte_phase(byte_phase),
        .flush_ack(flush_ack), .fifo_error(fifo_error), .cmd_done(cmd_done),
        .last_tag(last_tag), .retire_count(retire_count),
        .clk_63(clk63), .rst_63(rst),
        .cmd_start(cmd_start), .cmd_op(cmd_op), .cmd_hdr(cmd_hdr),
        .cmd_word_v(cmd_word_v), .cmd_word(cmd_word), .cmd_end(cmd_end),
        .cmd_hold(cmd_hold), .engine_busy(engine_busy),
        .engine_err(engine_err), .err_clr_pulse(err_clr_pulse)
    );

    blit_engine u_eng (
        .clk_63(clk63), .rst_63(rst),
        .cmd_start(cmd_start), .cmd_op(cmd_op), .cmd_hdr(cmd_hdr),
        .cmd_word_v(cmd_word_v), .cmd_word(cmd_word), .cmd_end(cmd_end),
        .cmd_hold(cmd_hold), .engine_busy(engine_busy),
        .engine_err(engine_err), .err_clr(err_clr_pulse),
        .e_req(e_req), .e_wr(e_wr), .e_addr(e_addr), .e_din32(e_din32),
        .e_dqm(e_dqm), .e_ack(e_ack), .e_ready(e_ready), .e_rdata(e_rdata),
        .draw_page(draw_page)
    );

    // '中' 16x16 bitmap, 32 bytes, row-major big-endian (bit15 = leftmost).
    reg [7:0] G [0:31];
    initial begin
        G[0]=8'h01; G[1]=8'h00; G[2]=8'h01; G[3]=8'h00;
        G[4]=8'h01; G[5]=8'h00; G[6]=8'h01; G[7]=8'h00;
        G[8]=8'h3F; G[9]=8'hF8; G[10]=8'h21; G[11]=8'h08;
        G[12]=8'h21; G[13]=8'h08; G[14]=8'h21; G[15]=8'h08;
        G[16]=8'h21; G[17]=8'h08; G[18]=8'h21; G[19]=8'h08;
        G[20]=8'h3F; G[21]=8'hF8; G[22]=8'h21; G[23]=8'h08;
        G[24]=8'h01; G[25]=8'h00; G[26]=8'h01; G[27]=8'h00;
        G[28]=8'h01; G[29]=8'h00; G[30]=8'h01; G[31]=8'h00;
    end

    localparam integer IDX = 5029;
    wire [7:0] status;
    wire [22:0] addr;
    wire [31:0] word_out;
    wire [2:0] view;
    wire req;
    integer writes=0, cycles=0, i, fd;
    wire ack = req && cycles%5==0;
    unified_media loader(.sys(clk126),.clk(clk63),.reset(rst),.rst(rst),
        .command(8'd0),.argument(8'd0),.cw(1'b0),.aw(1'b0),
        .fb_ready(1'b1),.commit(1'b0),.sample_tick(1'b0),.status(status),
        .view(view),.req(req),.ack(ack),.addr(addr),.word_out(word_out));
    reg [87:0] filename="HZK16   FNT";
    initial begin
        for (i=0;i<2097152;i=i+1) fb[i]=32'hAAAAAAAA;
        #1;
        loader.card_reader.size=282752;
        loader.card_reader.font_file=1;
        for(i=0;i<11;i=i+1) loader.card_reader.disk[1024+i]=filename[87-i*8 -: 8];
        fd=$fopen("assets/cjk/hzk16_gb2312.bin","rb");
        if(fd) begin
            if($fread(loader.card_reader.font,fd,0,282752)!=282752) $fatal(1,"font size");
            $fclose(fd);
        end else begin
            for(i=0;i<282752;i=i+1) loader.card_reader.font[i]=i+(i>>9);
            for(i=0;i<32;i=i+1) loader.card_reader.font[IDX*32+i]=G[i];
        end
    end
    always @(posedge clk63) begin
        cycles<=cycles+1;
        if(cycles>1500000 || status[2] || view) $fatal(1,"font boot %h",status);
        if(ack) begin
            if(addr!==23'h200000+writes*4 || writes>=70688) $fatal(1,"font address %h",addr);
            for(integer lane=0;lane<4;lane=lane+1)
                if(word_out[lane*8 +: 8]!==loader.card_reader.font[4*writes+lane])
                    $fatal(1,"font word %d",writes);
            fb[addr[22:2]]<=word_out;
            writes<=writes+1;
        end
    end

    // ---- command byte stream ----
    reg [7:0] script [0:63];
    integer   slen;
    initial begin
        slen = 0;
        // FONT_LOAD 0x0F len=4, dst_off=0, 4 words = bytes 01..10
        script[0]=8'h0F; script[1]=8'h04; script[2]=8'h00; script[3]=8'h00; script[4]=8'h00;
        script[5]=8'h01; script[6]=8'h02; script[7]=8'h03; script[8]=8'h04; script[9]=8'h00;
        script[10]=8'h05; script[11]=8'h06; script[12]=8'h07; script[13]=8'h08; script[14]=8'h00;
        script[15]=8'h09; script[16]=8'h0A; script[17]=8'h0B; script[18]=8'h0C; script[19]=8'h00;
        script[20]=8'h0D; script[21]=8'h0E; script[22]=8'h0F; script[23]=8'h10; script[24]=8'h00;
        // CJK_CHAR 0x0E len=1, x=100 y=100, idx=5029(0x13A5), color=0xFC
        script[25]=8'h0E; script[26]=8'h01; script[27]=8'h64; script[28]=8'h00; script[29]=8'h64;
        script[30]=8'h00; script[31]=IDX[7:0]; script[32]=IDX[15:8]; script[33]=8'hFC; script[34]=8'h00;
        slen = 35;
    end

    integer j;
    reg pushed = 1'b0;
    initial begin
        repeat (10) @(posedge clk63);
        rst = 1'b0;
        wait(status[3]);
        if(status!==8'h48 || writes!=70688) $fatal(1,"font completion %h %d",status,writes);
        repeat (10) @(posedge clk126);
        for (j = 0; j < slen; j = j + 1) begin
            @(negedge clk126); push = 1'b1; push_data = script[j];
            @(negedge clk126); push = 1'b0;
            @(negedge clk126);
        end
        $display("[%0t] pushed %0d bytes", $time, slen);
        pushed = 1'b1;
    end

    // ---- checks ----
    integer errs;
    task check_font_load;
        integer k, widx, lane; reg [7:0] v;
        begin
            for (k = 0; k < 16; k = k + 1) begin
                widx = (32'h200000 + k) >> 2; lane = k & 3;
                v = fb[widx] >> (8*lane);
                if (v !== (8'h01 + k)) begin
                    $display("FONT_LOAD MISMATCH byte %0d = %02x want %02x", k, v, 8'h01+k);
                    errs = errs + 1;
                end
            end
            $display("FONT_LOAD check done");
        end
    endtask

    task check_cjk;
        integer r, c, widx, lane, nset;
        reg [15:0] row16; reg [7:0] v; reg want;
        begin
            nset = 0;
            for (r = 0; r < 16; r = r + 1) begin
                row16 = {G[2*r], G[2*r+1]};
                for (c = 0; c < 16; c = c + 1) begin
                    widx = ((100 + r) * 640 + 100 + c) >> 2;
                    lane = (100 + c) & 3;
                    v = fb[widx] >> (8*lane);
                    want = row16[15 - c];
                    if (want) nset = nset + 1;
                    if (want && (v !== 8'hFC)) begin
                        $display("CJK pixel (%0d,%0d) set but fb=%02x", 100+c, 100+r, v);
                        errs = errs + 1;
                    end
                    if (!want && (v !== 8'hAA)) begin
                        $display("CJK pixel (%0d,%0d) clear but fb=%02x (opaque!)", 100+c, 100+r, v);
                        errs = errs + 1;
                    end
                end
            end
            $display("CJK check: %0d set pixels verified (transparent bg)", nset);
        end
    endtask

    task dump_cjk;
        integer r, c, widx, lane; reg [7:0] v;
        begin
            for (r = 0; r < 16; r = r + 1) begin
                $write("  ");
                for (c = 0; c < 16; c = c + 1) begin
                    widx = ((100+r)*640+100+c)>>2; lane=(100+c)&3;
                    v = fb[widx]>>(8*lane);
                    $write("%c", v==8'hFC ? "#" : (v==8'hAA ? "." : "?"));
                end
                $write("\n");
            end
        end
    endtask

    integer t; reg prev_done = 1'b1; reg armed = 1'b0;
    initial begin
        errs = 0;
        wait (status[3]);
        for (t = 0; t < 20000; t = t + 1) begin
            @(posedge clk63);
            if (pushed && !armed && u_fifo.wr_ptr == 9'd7) armed = 1'b1;
            if (armed && cmd_done && !prev_done) begin
                $display("[%0t] CMD_DONE ops=%0d retired=%0d fifo_err=%b eng_err=%b",
                         $time, wr_ops, retire_count, fifo_error, engine_err);
                check_font_load;
                check_cjk;
                dump_cjk;
                if (errs == 0 && !engine_err && !fifo_error)
                    $display("TB RESULT: PASS");
                else
                    $display("TB RESULT: FAIL (%0d errors)", errs);
                $finish;
            end
            prev_done = cmd_done;
            if (fifo_error || engine_err) begin
                $display("[%0t] ERROR LATCHED fifo=%b eng=%b", $time, fifo_error, engine_err);
            end
            if ((t % 4000) == 3999) begin
                $display("t=%0d cstate=%0d exec_op=%02x eng state=%0d mode=%0d busy=%b cj_row=%0d cj_w=%0d rd_ph=%b",
                    t, u_fifo.cstate, u_fifo.exec_op, u_eng.state, u_eng.mode,
                    u_eng.run_busy, u_eng.cj_row, u_eng.cj_w, u_eng.rd_ph);
            end
        end
        $display("TB RESULT: WEDGE");
        dump_cjk;
        $finish;
    end

endmodule
