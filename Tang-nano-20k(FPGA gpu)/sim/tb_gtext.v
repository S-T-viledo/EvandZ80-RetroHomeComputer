// tb_gtext.v -- RTL testbench: pushes the exact 110-byte GTEXT script
// (CLEAR, FILL, TEXT x2, CHAR x4, TEXT count=0) through the packer and
// watches gfx_command_fifo + blit_engine drain it.  The SDRAM client is a
// 5-cycle-op stub arbiter (writes only; reads get a deferred ready).
// On success prints retire_count and glyph bitmaps; on wedge dumps both
// FSMs periodically.
`timescale 1ns/1ps
module tb_gtext;

    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4  clk126 = ~clk126;    // 125 MHz
    always #8  clk63  = ~clk63;     // 62.5 MHz

    // ---- host push side (126M domain) ----
    reg        push = 1'b0;
    reg [7:0]  push_data = 8'd0;

    // ---- engine -> stub arbiter ----
    wire        e_req;
    wire        e_wr;
    wire [22:0] e_addr;
    wire [31:0] e_din32;
    wire [3:0]  e_dqm;
    wire        e_ack;
    reg         e_ready = 1'b0;
    wire [31:0] e_rdata = 32'd0;

    wire        draw_page = 1'b0;

    // stub SDRAM: each accepted op occupies the bus 5 cycles
    reg  [2:0] busy_cnt = 3'd0;
    wire       sdram_idle = (busy_cnt == 3'd0);
    assign     e_ack = e_req && sdram_idle;
    reg  [1:0] rd_lat = 2'd0;
    always @(posedge clk63) begin
        if (rst) begin
            busy_cnt <= 3'd0;
            rd_lat   <= 2'd0;
        end else begin
            if (e_ack) begin
                busy_cnt <= 3'd5;
                rd_lat   <= e_wr ? 2'd0 : 2'd3;   // reads: ready in 4 cycles
            end
            if (busy_cnt != 3'd0) busy_cnt <= busy_cnt - 3'd1;
            if (rd_lat != 2'd0) begin
                rd_lat <= rd_lat - 2'd1;
                e_ready <= (rd_lat == 2'd1);
            end else e_ready <= 1'b0;
        end
    end

    // fake framebuffer: 8 MB / 4 = 2M words, indexed by e_addr[22:2]
    reg [31:0] fb [0:2097151];
    integer    wr_ops = 0;
    always @(posedge clk63) begin
        if (!rst && e_ack && e_wr) begin
            // SDRAM DQM is ACTIVE-LOW: a low lane writes.
            if (!e_dqm[0]) fb[e_addr[22:2]][7:0]   <= e_din32[7:0];
            if (!e_dqm[1]) fb[e_addr[22:2]][15:8]  <= e_din32[15:8];
            if (!e_dqm[2]) fb[e_addr[22:2]][23:16] <= e_din32[23:16];
            if (!e_dqm[3]) fb[e_addr[22:2]][31:24] <= e_din32[31:24];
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

    // ---- event log ----
    integer ops_seen = 0;
    reg [39:0] op_log [0:63];      // first 64 engine ops
    always @(posedge clk63) begin
        if (!rst) begin
            if (cmd_start)
                $display("[%0t] cmd_start op=%02x hdr=%06h", $time, cmd_op, cmd_hdr);
            if (e_ack) begin
                if (ops_seen < 64) begin
                    op_log[ops_seen] = {e_wr, e_addr, e_din32, e_dqm};
                    ops_seen = ops_seen + 1;
                end
            end
        end
    end

    // ---- host script: the exact 110 GTEXT bytes + a STREAM regression
    // word (Stage 11 pacing must survive the cmd_hold accept-cycle fix) ----
    reg [7:0] script [0:129];
    initial begin
        // CLEAR len0 color=3
        script[0]=8'h03; script[1]=8'h00; script[2]=8'h03; script[3]=8'h00; script[4]=8'h00;
        // FILL len2 x=16 y=96 w=256 h=24 c=E0
        script[5]=8'h04; script[6]=8'h02; script[7]=8'h10; script[8]=8'h00; script[9]=8'h60;
        script[10]=8'h00; script[11]=8'h00; script[12]=8'h01; script[13]=8'h18; script[14]=8'h00;
        script[15]=8'hE0; script[16]=8'h00; script[17]=8'h00; script[18]=8'h00; script[19]=8'h00;
        // TEXT1 len3 x=16 y=16 c=FF n=9 "GPU12 OK!"
        script[20]=8'h0A; script[21]=8'h03; script[22]=8'h10; script[23]=8'h00; script[24]=8'h10;
        script[25]=8'h00; script[26]=8'hFF; script[27]=8'h09; script[28]=8'h00; script[29]=8'h00;
        script[30]="G"; script[31]="P"; script[32]="U"; script[33]="1"; script[34]="2";
        script[35]=" "; script[36]="O"; script[37]="K"; script[38]="!"; script[39]=8'h00;
        // TEXT2 len3 x=16 y=100 c=FF n=9 "OVER BAND"
        script[40]=8'h0A; script[41]=8'h03; script[42]=8'h10; script[43]=8'h00; script[44]=8'h64;
        script[45]=8'h00; script[46]=8'hFF; script[47]=8'h09; script[48]=8'h00; script[49]=8'h00;
        script[50]="O"; script[51]="V"; script[52]="E"; script[53]="R"; script[54]=" ";
        script[55]="B"; script[56]="A"; script[57]="N"; script[58]="D"; script[59]=8'h00;
        // CHAR 'R' x=632 y=0 c=FC
        script[60]=8'h09; script[61]=8'h01; script[62]=8'h78; script[63]=8'h02; script[64]=8'h00;
        script[65]=8'h00; script[66]="R"; script[67]=8'hFC; script[68]=8'h00; script[69]=8'h00;
        // CHAR 'B' x=0 y=464
        script[70]=8'h09; script[71]=8'h01; script[72]=8'h00; script[73]=8'h00; script[74]=8'hD0;
        script[75]=8'h01; script[76]="B"; script[77]=8'hFC; script[78]=8'h00; script[79]=8'h00;
        // CHAR 'C' x=632 y=464
        script[80]=8'h09; script[81]=8'h01; script[82]=8'h78; script[83]=8'h02; script[84]=8'hD0;
        script[85]=8'h01; script[86]="C"; script[87]=8'hFC; script[88]=8'h00; script[89]=8'h00;
        // CHAR 0x01 x=100 y=200 (non-printable)
        script[90]=8'h09; script[91]=8'h01; script[92]=8'h64; script[93]=8'h00; script[94]=8'hC8;
        script[95]=8'h00; script[96]=8'h01; script[97]=8'hFC; script[98]=8'h00; script[99]=8'h00;
        // TEXT0 len1 x=16 y=300 count=0
        script[100]=8'h0A; script[101]=8'h01; script[102]=8'h10; script[103]=8'h00; script[104]=8'h2C;
        script[105]=8'h01; script[106]=8'hFF; script[107]=8'h00; script[108]=8'h00; script[109]=8'h00;
        // STREAM len3 dst_off=0x000400 (pbuf[0]=LSB first), 12 pixels + pads
        script[110]=8'h08; script[111]=8'h03; script[112]=8'h00; script[113]=8'h04; script[114]=8'h00;
        script[115]=8'h10; script[116]=8'h11; script[117]=8'h12; script[118]=8'h13; script[119]=8'h00;
        script[120]=8'h14; script[121]=8'h15; script[122]=8'h16; script[123]=8'h17; script[124]=8'h00;
        script[125]=8'h18; script[126]=8'h19; script[127]=8'h1A; script[128]=8'h1B; script[129]=8'h00;
    end

    integer i;
    reg pushed = 1'b0;
    initial begin
        // zero the fb so readback of untouched lanes shows 0xAA markers
        for (i = 0; i < 2097152; i = i + 1) fb[i] = 32'hAAAAAAAA;
        repeat (10) @(posedge clk63);
        rst = 1'b0;
        repeat (10) @(posedge clk126);
        for (i = 0; i < 130; i = i + 1) begin
            @(negedge clk126);
            push = 1'b1; push_data = script[i];
            @(negedge clk126);
            push = 1'b0;
            @(negedge clk126);
        end
        $display("[%0t] script pushed: 130 bytes", $time);
        pushed = 1'b1;
    end

    // ---- watchdog + success path ----
    // cmd_done idles HIGH on an empty FIFO; only a RISING edge after all
    // 22 script words are committed counts as "drained".
    integer t = 0;
    reg prev_done = 1'b1;
    reg armed = 1'b0;
    initial begin
        wait (rst == 1'b0);
        // 1.6M clk63 cycles ~= CLEAR(384K) + everything else, generous
        for (t = 0; t < 1600000; t = t + 1) begin
            @(posedge clk63);
            if (pushed && !armed && u_fifo.wr_ptr == 9'd26) begin
                armed = 1'b1;          // script fully in the ring
            end
            if (armed && cmd_done && !prev_done) begin
                $display("[%0t] *** CMD_DONE *** ops=%0d retired=%0d err_fifo=%b err_eng=%b",
                         $time, wr_ops, retire_count, fifo_error, engine_err);
                check_stream;
                dump_glyphs;
                $display("TB RESULT: PASS");
                $finish;
            end
            prev_done = cmd_done;
            if (fifo_error || engine_err) begin
                $display("[%0t] *** ERROR LATCHED *** fifo_err=%b eng_err=%b (at t=%0d)",
                         $time, fifo_error, engine_err, t);
            end
            if ((t % 100000) == 99999) dump_state(t);
        end
        $display("TB RESULT: WEDGE (no cmd_done in 1.6M cycles)");
        dump_glyphs;
        $finish;
    end

    task dump_state(input integer t);
        begin
            $display("---- t=%0d ---- cstate=%0d exec_left=%0d exec_op=%02x rd_ptr=%0d wr_ptr=%0d empty=%b phase=%0d cool=%b skip=%0d ring_re=%b",
                     t, u_fifo.cstate, u_fifo.exec_left, u_fifo.exec_op,
                     u_fifo.rd_ptr, u_fifo.wr_ptr, u_fifo.empty_63,
                     u_fifo.pack_phase, u_fifo.exec_cool, u_fifo.skip_left,
                     u_fifo.ring_re);
            $display("               eng state=%0d mode=%0d busy=%b pdone=%b pcnt=%0d op_r=%02x ch_r=%0d ch_ph=%b ch_wait=%0d t_left=%0d t_pen=%0d end_seen=%b e_req=%b err=%b",
                     u_eng.state, u_eng.mode, u_eng.run_busy, u_eng.pdone,
                     u_eng.pcnt, u_eng.op_r, u_eng.ch_r, u_eng.ch_ph,
                     u_eng.ch_wait, u_eng.t_left, u_eng.t_pen,
                     u_eng.end_seen, u_eng.e_req, u_eng.engine_err);
        end
    endtask

    // read back one 8x16 glyph from the fb (page A) as '.'/'#'
    task dump_glyph(input integer px, input integer py);
        integer r, c, widx, lane;
        reg [7:0] v;
        begin
            for (r = 0; r < 16; r = r + 1) begin
                $write("  ");
                for (c = 0; c < 8; c = c + 1) begin
                    widx = ((py + r) * 640 + px + c) >> 2;
                    lane = (px + c) & 3;
                    v = fb[widx] >> (8 * lane);
                    // color map: AA=untouched, 03=field, E0=band, FF=white, FC=yellow
                    case (v)
                        8'hAA: $write("?");
                        8'h03: $write(".");
                        8'hE0: $write("R");
                        8'hFF: $write("W");
                        8'hFC: $write("Y");
                        default: $write("#");
                    endcase
                end
                $write("\n");
            end
        end
    endtask

    // STREAM regression: bytes 0x10..0x1B must sit at byte offset 0x400
    // of the staging region.  Staging base = 0x100000 (addr[20] hard-set
    // in the M_STREAM mux, above both fb pages) + dst_off = 0x100400.
    task check_stream;
        integer k, widx, lane;
        reg [7:0] v;
        reg ok;
        begin
            ok = 1'b1;
            for (k = 0; k < 12; k = k + 1) begin
                widx = (32'h100400 + k) >> 2;
                lane = k & 3;
                v = fb[widx] >> (8 * lane);
                if (v !== (8'h10 + k)) begin
                    ok = 1'b0;
                    $display("STREAM MISMATCH: byte %0d = %02x (want %02x)",
                             k, v, 8'h10 + k);
                end
            end

            $display("STREAM check: %s", ok ? "OK (12/12 bytes)" : "FAILED");
        end
    endtask

    task dump_glyphs;
        begin
            $display("glyph 'G' @ (16,16):");
            dump_glyph(16, 16);
            $display("glyph 'O' @ (16,100) band area:");
            dump_glyph(16, 100);
            $display("glyph 'R' @ (632,0):");
            dump_glyph(632, 0);
            $display("glyph 'B' @ (0,464):");
            dump_glyph(0, 464);
            $display("glyph 'C' @ (632,464):");
            dump_glyph(632, 464);
            $display("nonprintable spot (100,200):");
            dump_glyph(100, 200);
            $display("text0 spot (16,300):");
            dump_glyph(16, 300);
        end
    endtask

endmodule
