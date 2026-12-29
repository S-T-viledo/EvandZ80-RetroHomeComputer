`timescale 1ns / 1ps

// Flush handshake across TWO asynchronous clocks (126 MHz and 63 MHz with
// arbitrary phase), driving flush_req the way media_player_engine does
// (held high for 5 cycles) vs a single-cycle strobe.
module tb_flush_cdc;

    reg clk126 = 0;
    reg clk63  = 0;
    reg rst = 1;

    reg        flush_req = 0;
    wire       flush_ack;
    wire [7:0] free_lo;
    wire       free_hi;
    wire [2:0] byte_phase;
    wire       fifo_error;
    wire       cmd_done;
    wire [23:0] last_tag;
    wire [15:0] retire_count;

    wire cmd_start, cmd_word_v, cmd_end;
    wire [7:0] cmd_op;
    wire [23:0] cmd_hdr;
    wire [39:0] cmd_word;
    wire err_clr_pulse;

    gfx_command_fifo dut (
        .clk_126(clk126), .rst_126(rst),
        .push(1'b0), .push_data(8'h00),
        .flush_req(flush_req), .clr_err(1'b0),
        .free_lo(free_lo), .free_hi(free_hi), .byte_phase(byte_phase),
        .flush_ack(flush_ack), .fifo_error(fifo_error), .cmd_done(cmd_done),
        .last_tag(last_tag), .retire_count(retire_count),
        .clk_63(clk63), .rst_63(rst),
        .cmd_start(cmd_start), .cmd_op(cmd_op), .cmd_hdr(cmd_hdr),
        .cmd_word_v(cmd_word_v), .cmd_word(cmd_word), .cmd_end(cmd_end),
        .cmd_hold(1'b0), .engine_busy(1'b0), .engine_err(1'b0),
        .err_clr_pulse(err_clr_pulse)
    );

    always #4.0 clk126 = ~clk126;   // 125 MHz
    always #7.9375 clk63 = ~clk63;  // 63 MHz, unrelated phase

    // Drive flush on the 126 domain, hold for `width` cycles, then wait up
    // to 200 126-cycles for flush_ack.
    task do_flush(input integer width, output reg ok);
        integer i;
        begin
            @(negedge clk126);
            flush_req = 0; @(negedge clk126);
            for (i = 0; i < width; i = i + 1) begin
                flush_req = 1; @(negedge clk126);
            end
            flush_req = 0;
            ok = 0;
            for (i = 0; i < 200; i = i + 1) begin
                @(negedge clk126);
                if (flush_ack) ok = 1;
            end
            $display("width=%0d -> ack_seen=%0d (ack=%b)", width, ok, flush_ack);
        end
    endtask

    reg o1, o2, o3, o4;
    initial begin
        rst = 1; repeat (10) @(posedge clk126); rst = 0; repeat (10) @(posedge clk126);
        do_flush(1, o1);
        do_flush(2, o2);
        do_flush(5, o3);
        do_flush(4, o4);
        $display("SUMMARY w1=%b w2=%b w5=%b w4=%b", o1, o2, o3, o4);
        if (o1 && o2 && o3 && o4) $display("RESULT: all widths acked (flush OK)");
        else                      $display("RESULT: FAIL - some width never acked");
        $finish;
    end
    initial begin #2_000_000; $display("TIMEOUT"); $finish; end
endmodule
