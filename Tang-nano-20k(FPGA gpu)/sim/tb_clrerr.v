// tb_clrerr.v -- Stage G14b regression: the 47h bit1 CLRERR write path,
// end to end through the real host_bus_interface decode.
//
// History: cmd_clrerr used to be a single clk_sys (126M) cycle.  The fifo
// crosses it into the 63M domain through a 2FF whose samples land on every
// second clk_sys edge, so exactly half of all CLRERR writes were lost
// entirely -- invisible to every earlier app (they only strobe CLRERR while
// the error flag is already clean) and to tb_gblit2 (its TB strobe was
// 4 clk63 wide).  GBLIT2's clear-on-set round trip failed 3/3 on hardware
// (serial 'C').  The fix stretches the decoded bit1 to a 16-cycle level in
// host_bus_interface (clrerr_hold); the 2FF always catches a level, and the
// fifo's edge detector still emits exactly one err_clr_pulse per write.
//
// This tb drives real host write cycles (cs/wr/addr/data) into HBI, sets
// both 63M sticky sources (fifo err_parse via an unknown-op word; a
// behavioral engine_err stub cleared by err_clr_pulse), and checks:
//   1. unknown-op word sets fifo_error and retires exactly one stub
//   2. engine_err merges into fifo_error (status-domain sync)
//   3. ONE real 47h bit1 write stretches cmd_clrerr to exactly 16
//      clk126 cycles and clears both sticky sources
//   4. a bit1=0 write (FLUSH only) never raises cmd_clrerr
//   5. a second error -> clear round trip still works after a flush
`timescale 1ns/1ps
module tb_clrerr;

    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4  clk126 = ~clk126;    // 125 MHz
    always #8  clk63  = ~clk63;     // 62.5 MHz

    integer errors = 0;

    task check(input cond, input [8*48-1:0] name);
        begin
            if (cond === 1'b1)
                $display("PASS: %0s", name);
            else begin
                $display("FAIL: %0s", name);
                errors = errors + 1;
            end
        end
    endtask

    // ---- host bus side (Z80-style write cycles into HBI) ----
    reg        host_cs_n = 1'b1;
    reg        host_rd_n = 1'b1;
    reg        host_wr_n = 1'b1;
    reg  [3:0] host_addr = 4'h0;
    reg  [7:0] host_data = 8'h00;

    task host_write(input [3:0] a, input [7:0] d);
        begin
            @(negedge clk126);
            host_addr   = a;
            host_data   = d;
            host_cs_n   = 1'b0;
            host_wr_n   = 1'b0;
            host_rd_n   = 1'b1;
            repeat (8) @(posedge clk126);   // sync chain + edge detect
            host_cs_n   = 1'b1;
            host_wr_n   = 1'b1;
            repeat (4) @(posedge clk126);   // gap: next write re-edges
        end
    endtask

    // ---- DUT wires (declared before the stub that reads err_clr) ----
    wire        cmd_push;
    wire [7:0]  cmd_data;
    wire        cmd_flush, cmd_clrerr;
    wire [7:0]  free_lo;
    wire        free_hi, flush_ack, fifo_error, cmd_done;
    wire [2:0]  byte_phase;
    wire [23:0] last_tag;
    wire [15:0] retire_count;
    wire        cmd_start, cmd_word_v, cmd_end;
    wire [7:0]  cmd_op;
    wire [23:0] cmd_hdr;
    wire [39:0] cmd_word;
    wire        err_clr;

    // ---- behavioral engine error stub (mirrors blit_engine: sticky, set
    // by the TB, cleared by err_clr_pulse) ----
    reg eng_err = 1'b0;
    reg eng_err_set = 1'b0;
    always @(posedge clk63) begin
        if (rst)               eng_err <= 1'b0;
        else if (eng_err_set)  eng_err <= 1'b1;
        else if (err_clr)      eng_err <= 1'b0;
    end

    task set_engine_err;
        begin
            @(negedge clk63);
            eng_err_set <= 1'b1;
            @(negedge clk63);
            eng_err_set <= 1'b0;
        end
    endtask

    host_bus_interface u_hbi (
        .clk            (clk126),
        .reset          (rst),
        .host_data_in   (host_data),
        .host_addr      (host_addr),
        .host_cs_n      (host_cs_n),
        .host_rd_n      (host_rd_n),
        .host_wr_n      (host_wr_n),
        .vram_init_done (1'b1),
        .fb_ready       (1'b1),
        .mode_active    (1'b0),
        .mode_req       (),
        .page_active    (1'b0),
        .page_req       (),
        .cmd_push       (cmd_push),
        .cmd_data       (cmd_data),
        .cmd_flush      (cmd_flush),
        .cmd_clrerr     (cmd_clrerr),
        .cmd_free_lo    (free_lo),
        .cmd_free_hi    (free_hi),
        .cmd_phase      (byte_phase),
        .cmd_flush_ack  (flush_ack),
        .cmd_fifo_error (fifo_error),
        .cmd_cmd_done   (cmd_done),
        .cmd_last_tag   (last_tag),
        .cmd_retired    (retire_count),
        .vblank         (1'b0),
        .scroll_busy    (1'b0),
        .vram_write_en  (),
        .vram_write_addr(),
        .vram_write_data(),
        .curs_wr_x_lo   (),
        .curs_wr_x_hi   (),
        .curs_wr_y_lo   (),
        .curs_wr_y_hi   (),
        .curs_wr_ctl    (),
        .curs_wr_data   (),
        .curs_wr_ptr    (),
        .curs_data      (),
        .curs_ptr_lo    (8'h00),
        .curs_ptr_hi_en (8'h00),
        .host_read_data (),
        .host_read_oe   ()
    );

    gfx_command_fifo u_fifo (
        .clk_126       (clk126),
        .rst_126       (rst),
        .push          (cmd_push),
        .push_data     (cmd_data),
        .flush_req     (cmd_flush),
        .clr_err       (cmd_clrerr),
        .free_lo       (free_lo),
        .free_hi       (free_hi),
        .byte_phase    (byte_phase),
        .flush_ack     (flush_ack),
        .fifo_error    (fifo_error),
        .cmd_done      (cmd_done),
        .last_tag      (last_tag),
        .retire_count  (retire_count),
        .clk_63        (clk63),
        .rst_63        (rst),
        .cmd_start     (cmd_start),
        .cmd_op        (cmd_op),
        .cmd_hdr       (cmd_hdr),
        .cmd_word_v    (cmd_word_v),
        .cmd_word      (cmd_word),
        .cmd_end       (cmd_end),
        .cmd_hold      (1'b0),
        .engine_busy   (1'b0),
        .engine_err    (eng_err),
        .err_clr_pulse (err_clr)
    );

    // wait until fifo_error matches want (negedge sampling, NBA-safe)
    task wait_err(input want, input integer max126);
        integer g;
        begin
            g = 0;
            while ((fifo_error !== want) && (g < max126)) begin
                @(negedge clk126);
                g = g + 1;
            end
        end
    endtask

    // measure the cmd_clrerr level concurrently with the write that arms
    // it: catches the rise from the start, counts high clk126 cycles
    integer w, g;
    task write47_and_measure(input [7:0] d);
        begin
            w = 0;
            fork
                begin
                    @(negedge clk126);
                    host_addr = 4'h7; host_data = d;
                    host_cs_n = 1'b0; host_wr_n = 1'b0; host_rd_n = 1'b1;
                    repeat (8) @(posedge clk126);
                    host_cs_n = 1'b1; host_wr_n = 1'b1;
                    repeat (4) @(posedge clk126);
                end
                begin
                    g = 0;
                    while ((cmd_clrerr !== 1'b1) && (g < 1000)) begin
                        @(negedge clk126); g = g + 1;
                    end
                    while ((cmd_clrerr === 1'b1) && (w < 1000)) begin
                        w = w + 1;
                        @(negedge clk126);
                    end
                end
            join
        end
    endtask

    reg saw_clrerr;
    integer i;
    reg [7:0] rd47;

    task read47;
        begin
            // the read mux is combinational on host_addr (no strobe needed)
            @(negedge clk126);
            host_addr = 4'h7;
            #1;                        // let the mux settle past the delta
            rd47 = u_hbi.host_read_data;
            @(negedge clk126);
        end
    endtask

    initial begin
        repeat (20) @(posedge clk126);
        rst = 1'b0;
        repeat (20) @(posedge clk126);

        // -- 0. faithful replica of gblit2's marker-2 boot handshake:
        //       write FLUSH|CLRERR once, then poll the 47h read mux the
        //       way the app does.  After the bit3/bit4 contract fix:
        //       bit3 = FLUSH_ACK (low until the first flush completes),
        //       bit4 = FREE_HI (1 whenever the empty ring has >=256 free).
        read47;
        check(rd47[4] === 1'b1,   "boot: bit4 (free>=256) reads 1");
        check(rd47[3] === 1'b0,   "boot: bit3 (flush_ack) low before flush");
        check(rd47[2] === 1'b0,   "boot: bit2 fifo_error reads 0");
        host_write(4'h7, 8'h03);          // FLUSH | CLRERR
        i = 0;
        repeat (2500) begin               // ~app poll window
            read47;
            if (rd47[3] === 1'b1) i = i + 1;
        end
        check(i > 0, "post-flush: app-style bit3 (FLUSH_ACK) poll ever sees 1");
        read47;
        check(rd47[3] === 1'b1,   "post-flush: bit3 (flush_ack) settles 1");
        check(rd47[4] === 1'b1,   "post-flush: bit4 (free>=256) settles 1");
        check(rd47[7:5] === 3'b0, "post-flush: packer phase 0");
        check(rd47[2] === 1'b0,   "post-flush: fifo_error still 0");
        check(rd47[1] === 1'b1,   "post-flush: cmd_done 1 (ring empty)");

        // -- 1. unknown-op word (op 0x84, len 0 -> retire in place) sets
        //       the 63M parse-error sticky
        host_write(4'h6, 8'h84);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        wait_err(1'b1, 20000);
        repeat (20) @(posedge clk126);   // retire lands the cycle after err
        check(fifo_error === 1'b1,    "unknown op latches fifo_error");
        check(retire_count === 16'd1, "unknown op retires exactly one stub");
        check(eng_err === 1'b0,       "engine stub clean before test 2");

        // -- 2. engine-side sticky too: both 63M sources now hold
        set_engine_err;
        repeat (50) @(posedge clk126);
        check(fifo_error === 1'b1,    "engine_err merges into fifo_error");

        // -- 3. ONE real 47h bit1 write must clear both (the G14b fix)
        write47_and_measure(8'h02);
        check(w == 16, "cmd_clrerr level is exactly 16 clk126 cycles");
        repeat (200) @(posedge clk63);
        check(fifo_error === 1'b0,    "fifo_error clears after one CLRERR");
        check(eng_err    === 1'b0,    "engine stub cleared by err_clr_pulse");
        check(retire_count === 16'd1, "CLRERR retires nothing extra");

        // -- 4. bit1=0 write (FLUSH only) must not raise cmd_clrerr
        saw_clrerr = 1'b0;
        fork
            host_write(4'h7, 8'h01);
            begin
                for (i = 0; i < 300; i = i + 1) begin
                    @(negedge clk126);
                    if (cmd_clrerr === 1'b1) saw_clrerr = 1'b1;
                end
            end
        join
        check(saw_clrerr === 1'b0,    "flush-only write never raises clrerr");
        wait_err(1'b0, 2000);         // flush_ack path settles error-free

        // -- 5. second error -> clear round trip after a flush
        host_write(4'h6, 8'h84);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        set_engine_err;
        wait_err(1'b1, 20000);
        check(fifo_error === 1'b1,    "second round trip latches again");
        write47_and_measure(8'h02);
        check(w == 16, "second stretch is also 16 cycles");
        repeat (200) @(posedge clk63);
        check(fifo_error === 1'b0,    "second round trip clears");
        check(eng_err    === 1'b0,    "engine stub cleared again");

        if (errors == 0)
            $display("TB RESULT: PASS");
        else
            $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end

    // global timeout guard
    initial begin
        #20000000;
        $display("TB RESULT: FAIL (timeout)");
        $finish;
    end
endmodule
