// tb_gblit2.v -- Stage G14 RTL testbench: unaligned BLIT/BLIT_T.  Pushes a
// generated command script (CLEAR, FILL bands, STREAM patterns, then the
// s x w matrix: s = dx&3 in 0..3, w in {1,2,3,4,5,6,8,13,16,20}, BLIT and
// BLIT_T, plus screen-edge / rejected / all-key-skip / stacked-overlap
// cases) through the packer and diffs the whole 8 MB memory image against
// a flat-byte-stream reference model (pixel j -> (dx+j%w, dy+j/w) from
// staging[src_off+j]) that shares no datapath logic with the engine.
// Reads are served from the same memory the writes hit, so a BLIT draws
// exactly what a previous command staged.
`timescale 1ns/1ps
module tb_gblit565;
    tb_gblit2 #(.WIDE(1)) test();
endmodule
module tb_gblit2 #(parameter WIDE=0, parameter REPLAY=0);

    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4  clk126 = ~clk126;    // 125 MHz
    always #8  clk63  = ~clk63;     // 62.5 MHz

    // ---- host push side (126M domain) ----
    reg        push = 1'b0;
    reg [7:0]  push_data = 8'd0;
    reg        clr_err_tb = 1'b0;

    // ---- engine -> stub arbiter ----
    wire        e_req;
    wire        e_wr;
    wire [22:0] e_addr;
    wire [31:0] e_din32;
    wire [3:0]  e_dqm;
    wire        e_ack;
    reg         e_ready = 1'b0;
    wire [31:0] e_rdata;

    wire r_req,r_wr,r_ack,r_ready;
    wire [22:0] r_addr;
    wire [31:0] r_data,r_result;
    wire [3:0] r_mask;
    fb565_bridge bridge(.clk(clk63),.rst(rst),.wide(WIDE!=0),
        .req(r_req),.wr(r_wr),.addr(r_addr),.data(r_data),.mask(r_mask),
        .ack(r_ack),.ready(r_ready),.result(r_result),
        .bus_req(e_req),.bus_wr(e_wr),.bus_addr(e_addr),.bus_data(e_din32),
        .bus_mask(e_dqm),.bus_ack(e_ack),.bus_ready(e_ready),.bus_result(e_rdata));
    wire        draw_page = 1'b0;

    // memory: 8 MB / 4 = 2M words; fb page A at [22:2]=0x00000..0x12BFF,
    // page B at 0x20000.., staging (addr[20]=1) at 0x40000..0x7FFFF
    // (declared before the stub, which reads it -- Icarus order rule)
    reg [31:0] mem     [0:2097151];
    reg [31:0] ref_mem [0:2097151];

    // stub SDRAM: each accepted op occupies the bus 5 cycles; reads return
    // the memory word (data registered the same edge the ready pulse is)
    reg  [2:0] busy_cnt = 3'd0;
    wire       sdram_idle = (busy_cnt == 3'd0);
    assign     e_ack = e_req && sdram_idle;
    reg  [1:0] rd_lat = 2'd0;
    reg [22:2] rd_addr_r;
    reg [31:0] e_rdata_r = 32'd0;
    assign     e_rdata = e_rdata_r;
    always @(posedge clk63) begin
        if (rst) begin
            busy_cnt  <= 3'd0;
            rd_lat    <= 2'd0;
            e_ready   <= 1'b0;
            e_rdata_r <= 32'd0;
        end else begin
            if (e_ack) begin
                busy_cnt <= 3'd5;
                rd_lat   <= e_wr ? 2'd0 : 2'd3;   // reads: ready in 4 cycles
                if (!e_wr) rd_addr_r <= e_addr[22:2];
            end
            if (busy_cnt != 3'd0) busy_cnt <= busy_cnt - 3'd1;
            if (rd_lat != 2'd0) begin
                rd_lat  <= rd_lat - 2'd1;
                e_ready <= (rd_lat == 2'd1);
                if (rd_lat == 2'd1) e_rdata_r <= mem[rd_addr_r];
            end else e_ready <= 1'b0;
        end
    end

    integer    wr_ops = 0;
    always @(posedge clk63) begin
        if (!rst && e_ack && e_wr) begin
            // SDRAM DQM is ACTIVE-LOW: a low lane writes.
            if (!e_dqm[0]) mem[e_addr[22:2]][7:0]   <= e_din32[7:0];
            if (!e_dqm[1]) mem[e_addr[22:2]][15:8]  <= e_din32[15:8];
            if (!e_dqm[2]) mem[e_addr[22:2]][23:16] <= e_din32[23:16];
            if (!e_dqm[3]) mem[e_addr[22:2]][31:24] <= e_din32[31:24];
            wr_ops <= wr_ops + 1;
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
        .flush_req(1'b0), .clr_err(clr_err_tb),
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
        .e_req(r_req), .e_wr(r_wr), .e_addr(r_addr), .e_din32(r_data),
        .e_dqm(r_mask), .e_ack(r_ack), .e_ready(r_ready), .e_rdata(r_result),
        .draw_page(draw_page)
    );

    // ---- sprite patterns (staging 0x000..0x5FF, four 384-byte blocks) ----
    reg [7:0]  pat [0:1535];
    reg [31:0] xs;
    integer    k;
    initial begin
        xs = 32'hA53A5A3A;
        for (k = 0; k < 1536; k = k + 1) begin
            xs = xs ^ (xs << 13);
            xs = xs ^ (xs >> 17);
            xs = xs ^ (xs << 5);
            pat[k] = xs[7:0];
            if ((k % 11) == 10) pat[k] = 8'h00;   // ~9% key bytes for BLIT_T
        end
        for (k = 1152; k < 1184; k = k + 1)
            pat[k] = 8'h00;    // all-key block: a BLIT_T over it draws nothing
    end

    // ---- reference model (flat byte stream, no phase logic) ----
    task ref_put(input integer ba, input [7:0] v);
        reg [31:0] w;
        begin
            w = ref_mem[ba >> 2];
            case (ba & 3)
                0: w[7:0]   = v;
                1: w[15:8]  = v;
                2: w[23:16] = v;
                3: w[31:24] = v;
            endcase
            ref_mem[ba >> 2] = w;
        end
    endtask

    function [7:0] ref_get(input integer ba);
        begin
            case (ba & 3)
                0: ref_get = ref_mem[ba >> 2][7:0];
                1: ref_get = ref_mem[ba >> 2][15:8];
                2: ref_get = ref_mem[ba >> 2][23:16];
                3: ref_get = ref_mem[ba >> 2][31:24];
            endcase
        end
    endfunction

    task ref_clear(input [7:0] c);
        integer i;
        begin
            for (i = 0; i < 76800; i = i + 1) ref_mem[i] = {4{c}};
        end
    endtask

    task ref_fill(input integer x, input integer y, input integer w,
                  input integer h, input [7:0] c);
        integer r, xx;
        begin
            for (r = 0; r < h; r = r + 1)
                for (xx = 0; xx < w; xx = xx + 1)
                    ref_put((y + r) * 640 + x + xx, c);
        end
    endtask

    task ref_stream(input integer dst, input integer n);
        integer j;
        begin
            for (j = 0; j < n; j = j + 1)
                ref_put(32'h100000 + dst + j, pat[dst + j]);
        end
    endtask

    task ref_blit(input integer dx, input integer dy, input integer w,
                  input integer h, input integer src, input trans,
                  input [7:0] key);
        integer j;
        reg [7:0] c;
        begin
            for (j = 0; j < w * h; j = j + 1) begin
                c = ref_get(32'h100000 + src + j);
                if (!trans || (c != key))
                    ref_put((dy + j / w) * 640 + dx + (j % w), c);
            end
        end
    endtask

    // ---- host push helpers ----
    task push_byte(input [7:0] b);
        begin
            @(negedge clk126);
            push = 1'b1; push_data = b;
            @(negedge clk126);
            push = 1'b0;
        end
    endtask

    task push_clear(input [7:0] c);
        begin
            push_byte(8'h03); push_byte(8'h00);
            push_byte(c); push_byte(8'h00); push_byte(8'h00);
        end
    endtask

    task push_fill(input integer x, input integer y, input integer w,
                   input integer h, input [7:0] c);
        begin
            push_byte(8'h04); push_byte(8'h02);
            push_byte(x[7:0]); push_byte(x[15:8]);
            push_byte(y[7:0]); push_byte(y[15:8]);
            push_byte(w[7:0]); push_byte(w[15:8]);
            push_byte(h[7:0]); push_byte(h[15:8]);
            push_byte(c); push_byte(8'h00); push_byte(8'h00);
            push_byte(8'h00); push_byte(8'h00);
        end
    endtask

    task push_stream(input integer dst, input integer nwords);
        integer j, b;
        begin
            push_byte(8'h08); push_byte(nwords[7:0]);
            push_byte(dst[7:0]); push_byte(dst[15:8]); push_byte(dst[23:16]);
            for (j = 0; j < nwords * 4; j = j + 1) begin
                push_byte(pat[dst + j]);
                if ((j % 4) == 3) push_byte(8'h00);   // word pad
            end
        end
    endtask

    task push_blit(input integer dx, input integer dy, input integer w,
                   input integer h, input integer src, input trans,
                   input [7:0] key);
        begin
            push_byte(trans ? 8'h07 : 8'h06);
            push_byte(8'h02);
            push_byte(dx[7:0]);  push_byte(dx[15:8]);
            push_byte(dy[7:0]);  push_byte(dy[15:8]);
            push_byte(w[7:0]);   push_byte(w[15:8]);
            push_byte(h[7:0]);   push_byte(h[15:8]);
            push_byte(src[7:0]); push_byte(src[15:8]); push_byte(src[23:16]);
            if (trans) begin
                push_byte(key);
                push_byte(8'h00);              // 12 params -> 10 payload slots
            end else begin
                push_byte(8'h00);              // 11 params -> 2 pads
                push_byte(8'h00);
            end
        end
    endtask

    // ---- drain + compare ----
    task wait_drain(input integer total);
        integer guard, idle_cnt;
        begin
            guard = 0;
            // Sample on negedge: posedge sampling races the engine's
            // run_busy NBA -- the busy rise lands on the same clk63 edge
            // that first shows the synced retire count, so a posedge read
            // gets the stale 0 and the loop exits before the last draw
            // even starts.
            while ((retire_count != total[15:0]) && (guard < 3000000)) begin
                @(negedge clk63);
                guard = guard + 1;
            end
            // Engine idle must HOLD for 8 consecutive samples before we
            // believe it: a fresh launch raises run_busy one clk63 cycle
            // after the retiring forward.
            idle_cnt = 0;
            while ((idle_cnt < 8) && (guard < 3000000)) begin
                @(negedge clk63);
                guard = guard + 1;
                idle_cnt = u_eng.run_busy ? 0 : idle_cnt + 1;
            end
            repeat (200) @(posedge clk63);
            $display("[%0t] DRAIN done: retired=%0d busy=%b eng_row=%0d eng_state=%0d",
                     $time, retire_count, u_eng.run_busy, u_eng.bl_row, u_eng.state);
            if (guard >= 3000000) begin
                $display("[%0t] DRAIN TIMEOUT (retired=%0d want %0d busy=%b)",
                         $time, retire_count, total, u_eng.run_busy);
                $display("  fifo: cstate=%0d rd=%0d wr=%0d empty=%b exec_left=%0d exec_op=%02x cool=%b skip=%0d phase=%0d ring_re=%b",
                         u_fifo.cstate, u_fifo.rd_ptr, u_fifo.wr_ptr,
                         u_fifo.empty_63, u_fifo.exec_left, u_fifo.exec_op,
                         u_fifo.exec_cool, u_fifo.skip_left,
                         u_fifo.pack_phase, u_fifo.ring_re);
                $display("  eng: state=%0d mode=%0d busy=%b pdone=%b pcnt=%0d op_r=%02x rd_ph=%b bl_ph=%b bl_xw=%0d bl_w4=%0d bl_hleft=%0d bl_row=%0d bl_k=%0d rsrc=%05h b0=%05h needb=%b s=%0d w=%0d",
                         u_eng.state, u_eng.mode, u_eng.run_busy, u_eng.pdone,
                         u_eng.pcnt, u_eng.op_r, u_eng.rd_ph, u_eng.bl_ph,
                         u_eng.bl_xw, u_eng.bl_w4, u_eng.bl_hleft,
                         u_eng.bl_row, u_eng.bl_k, u_eng.bl_rsrc,
                         u_eng.bl_b0, u_eng.bl_needb, u_eng.bl_s, u_eng.bl_w);
                $display("TB RESULT: FAIL");
                $finish;
            end
        end
    endtask

    reg fail_flag = 1'b0;

    function [15:0] rgb16(input [7:0] v);
        rgb16 = ((v>>5)*4 + (v>>6))*2048 + (((v>>2)&7)*9)*32 + (v&3)*10 + ((v>>1)&1);
    endfunction
    task full_compare;
        integer i, mism;
        reg [31:0] expected;
        begin
            mism = 0;
            for (i = 0; i < 2097152; i = i + 1) begin
                expected=ref_mem[i];
                if(WIDE && i<76800) expected=32'hAAAAAAAA;
                if(WIDE && i>=1048576 && i<1048576+153600)
                    expected={rgb16(ref_get(2*(i-1048576)+1)),rgb16(ref_get(2*(i-1048576)))};
                if (mem[i] !== expected) begin
                    mism = mism + 1;
                    if (mism <= 400)
                        $display("MISMATCH word %06h (x=%0d y=%0d): dut=%08h ref=%08h",
                                 i, (i % 160) * 4, i / 160, mem[i], expected);
                end
            end
            if (mism == 0) $display("[%0t] COMPARE OK (2M words)", $time);
            else begin
                $display("[%0t] COMPARE FAILED: %0d words differ (eng row=%0d busy=%b)", $time, mism, u_eng.bl_row, u_eng.run_busy);
                fail_flag = 1'b1;
            end
        end
    endtask

    // ---- main ----
    integer wtab [0:9];
    integer idx, si, wi, ti, ww, dx, dy, src;
    reg     tr;
    initial if (!REPLAY) begin
        wtab[0]=1; wtab[1]=2; wtab[2]=3; wtab[3]=4; wtab[4]=5;
        wtab[5]=6; wtab[6]=8; wtab[7]=13; wtab[8]=16; wtab[9]=20;
        for (k = 0; k < 2097152; k = k + 1) begin
            mem[k]     = 32'hAAAAAAAA;
            ref_mem[k] = 32'hAAAAAAAA;
        end
        repeat (10) @(posedge clk63);
        rst = 1'b0;
        repeat (10) @(posedge clk126);

        // ---- wave 0: CLEAR + FILL bands + STREAM the four patterns ----
        push_clear(8'h2B);                              ref_clear(8'h2B);
        push_fill(0, 100, 640, 20, 8'hE0);              ref_fill(0, 100, 640, 20, 8'hE0);
        push_fill(0, 260, 640, 20, 8'h03);              ref_fill(0, 260, 640, 20, 8'h03);
        push_stream(0,    96);                          ref_stream(0,    384);
        push_stream(384,  96);                          ref_stream(384,  384);
        push_stream(768,  96);                          ref_stream(768,  384);
        push_stream(1152, 96);                          ref_stream(1152, 384);
        wait_drain(7);
        if (engine_err !== 1'b0) begin
            $display("W0: unexpected engine_err"); fail_flag = 1'b1;
        end
        full_compare;

        // ---- wave 1: s x w x {opaque, trans} matrix, 80 draws (h=16, key=0) ----
        idx = 0;
        for (si = 0; si < 4; si = si + 1)
            for (wi = 0; wi < 10; wi = wi + 1)
                for (ti = 0; ti < 2; ti = ti + 1) begin
                    ww  = wtab[wi];
                    dx  = 4 + si + 64 * (idx % 9);
                    dy  = 24 + 20 * (idx / 9);
                    tr  = (ti == 1);
                    src = 384 * (idx % 4);
                    push_blit(dx, dy, ww, 16, src, tr, 8'h00);
                    ref_blit(dx, dy, ww, 16, src, ti, 8'h00);
                    idx = idx + 1;
                end
        wait_drain(87);
        if (engine_err !== 1'b0) begin
            $display("W1: unexpected engine_err"); fail_flag = 1'b1;
        end
        full_compare;

        // ---- wave 2: edges, rejection, w=1, stacking, all-key skip ----
        push_blit(637, 300, 3, 4,    0, 0, 8'h00);      // right edge s=1
        ref_blit (637, 300, 3, 4,    0, 0, 8'h00);
        push_blit(624, 320, 8, 2,  384, 1, 8'h00);      // right edge s=0, key
        ref_blit (624, 320, 8, 2,  384, 1, 8'h00);
        push_blit(625, 340, 16, 2, 768, 0, 8'h00);      // 625+16>640: REJECT
        push_blit(201, 360, 1, 8,  768, 1, 8'h00);      // w=1 column
        ref_blit (201, 360, 1, 8,  768, 1, 8'h00);
        push_blit(100, 380, 6, 6, 1152, 1, 8'h00);      // w=6 with zero rows
        ref_blit (100, 380, 6, 6, 1152, 1, 8'h00);
        push_blit(300, 400, 5, 4,    0, 0, 8'h00);      // opaque base
        ref_blit (300, 400, 5, 4,    0, 0, 8'h00);
        push_blit(303, 400, 5, 4,  384, 1, 8'h00);      // overlaid: left lanes
        ref_blit (303, 400, 5, 4,  384, 1, 8'h00);      // must stay masked
        push_blit(400, 420, 4, 8, 1152, 1, 8'h00);      // all-key: no write
        ref_blit (400, 420, 4, 8, 1152, 1, 8'h00);
        wait_drain(95);
        if (engine_err !== 1'b1) begin
            $display("W2: engine_err=%b after the rejected BLIT (want 1)",
                     engine_err);
            fail_flag = 1'b1;
        end
        // NBA strobe, 4 clk63 wide: a blocking 2-clk126 pulse can be
        // swallowed whole if the TB's blocking fall lands in the active
        // region of the same clk63 edge the DUT samples on (scheduler
        // order wins).  The 63M edge detector (s & ~d) fires exactly once
        // no matter how many samples see the level.
        clr_err_tb <= 1'b1;
        repeat (4) @(posedge clk63);
        clr_err_tb <= 1'b0;
        repeat (20) @(posedge clk63);
        if (engine_err !== 1'b0) begin
            $display("W2: engine_err did not clear"); fail_flag = 1'b1;
        end
        full_compare;

        if (fail_flag) $display("TB RESULT: FAIL");
        else           $display("TB RESULT: PASS (retired=%0d wr_ops=%0d)",
                                retire_count, wr_ops);
        $finish;
    end

    // ---- watchdog ----
    initial begin
        #400000000;   // 400 us sim time: CLEAR 384K cycles dominates
        $display("TB RESULT: WEDGE (watchdog)");
        $finish;
    end

endmodule
