// tb_ray.v -- Stage 15 directed test for the 3D RAY_COLUMN / RAY_CLEAR path
// after ray_depth was moved from a 160x8 register array (160:1 mux, missed
// 63 MHz) to a registered-read BSRAM with an S_RAYCHK compare stage.
//
// Checks, through the REAL gfx_command_fifo + blit_engine + SDRAM stub:
//   1. RAY_CLEAR then a depth-100 column paints its 4x4 span;
//   2. a farther span (depth 200) on the same column is rejected (pixels
//      unchanged, depth not overwritten);
//   3. a nearer span (depth 50) wins and overwrites the column;
//   4. bottom < top (geometry) latches engine_err -> fifo_error, and a
//      47h-style CLRERR pulse clears it;
//   5. depth 0 is rejected (ray_bad) and latches engine_err.
`timescale 1ns/1ps
module tb_ray;

    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4  clk126 = ~clk126;
    always #8  clk63  = ~clk63;

    // host push side
    reg        push = 1'b0;
    reg [7:0]  push_data = 8'd0;
    reg        clr_err_tb = 1'b0;

    // engine -> stub arbiter
    wire        e_req, e_wr;
    wire [22:0] e_addr;
    wire [31:0] e_din32;
    wire [3:0]  e_dqm;
    wire        e_ack;
    reg         e_ready = 1'b0;
    wire [31:0] e_rdata;
    wire        draw_page = 1'b0;

    reg [31:0] mem [0:2097151];

    reg  [2:0] busy_cnt = 3'd0;
    wire       sdram_idle = (busy_cnt == 3'd0);
    assign     e_ack = e_req && sdram_idle;
    reg  [1:0] rd_lat = 2'd0;
    reg [22:2] rd_addr_r;
    reg [31:0] e_rdata_r = 32'd0;
    assign     e_rdata = e_rdata_r;
    integer    wr_ops = 0;
    always @(posedge clk63) begin
        if (rst) begin
            busy_cnt <= 3'd0; rd_lat <= 2'd0; e_ready <= 1'b0; e_rdata_r <= 32'd0;
        end else begin
            if (e_ack) begin
                busy_cnt <= 3'd5;
                rd_lat   <= e_wr ? 2'd0 : 2'd3;
                if (!e_wr) rd_addr_r <= e_addr[22:2];
            end
            if (busy_cnt != 3'd0) busy_cnt <= busy_cnt - 3'd1;
            if (rd_lat != 2'd0) begin
                rd_lat <= rd_lat - 2'd1;
                e_ready <= (rd_lat == 2'd1);
                if (rd_lat == 2'd1) e_rdata_r <= mem[rd_addr_r];
            end else e_ready <= 1'b0;
            if (!rst && e_ack && e_wr) begin
                if (!e_dqm[0]) mem[e_addr[22:2]][7:0]   <= e_din32[7:0];
                if (!e_dqm[1]) mem[e_addr[22:2]][15:8]  <= e_din32[15:8];
                if (!e_dqm[2]) mem[e_addr[22:2]][23:16] <= e_din32[23:16];
                if (!e_dqm[3]) mem[e_addr[22:2]][31:24] <= e_din32[31:24];
                wr_ops <= wr_ops + 1;
            end
        end
    end

    wire cmd_start, cmd_word_v, cmd_end, cmd_hold;
    wire [7:0]  cmd_op;
    wire [23:0] cmd_hdr;
    wire [39:0] cmd_word;
    wire engine_busy, engine_err, err_clr_pulse;
    wire fifo_error, cmd_done, flush_ack;
    wire [7:0] free_lo; wire free_hi; wire [2:0] byte_phase;
    wire [23:0] last_tag; wire [15:0] retire_count;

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
        .e_req(e_req), .e_wr(e_wr), .e_addr(e_addr), .e_din32(e_din32),
        .e_dqm(e_dqm), .e_ack(e_ack), .e_ready(e_ready), .e_rdata(e_rdata),
        .draw_page(draw_page)
    );

    task push_byte(input [7:0] b);
        begin
            @(negedge clk126); push = 1'b1; push_data = b;
            @(negedge clk126); push = 1'b0;
        end
    endtask

    task push_rayclr;
        begin
            push_byte(8'h24); push_byte(8'h00); push_byte(8'h00);
            push_byte(8'h00); push_byte(8'h00);
        end
    endtask

    task push_ray(input [7:0] col, top, bot, colour, depth, flags);
        begin
            push_byte(8'h20); push_byte(8'h01);   // op, len=1
            push_byte(col);  push_byte(top);  push_byte(bot);
            push_byte(colour); push_byte(depth); push_byte(flags);
            push_byte(8'h00); push_byte(8'h00);
        end
    endtask

    task wait_idle(input [15:0] target);
        integer g;
        begin
            g = 0;
            while (((retire_count != target) || !cmd_done || engine_busy) && (g < 200000)) begin
                @(posedge clk126); g = g + 1;
            end
            if (g >= 200000) begin
                $display("FAIL: timeout waiting retire=%0d (cmd_done=%b busy=%b ret=%0d)",
                         target, cmd_done, engine_busy, retire_count);
                $display("TB RESULT: FAIL (timeout)"); $finish;
            end
        end
    endtask

    // count 32-bit words equal to `v` in column x over rows 0..479
    task count_col(output integer c, input integer x, input [31:0] v);
        integer y;
        begin
            c = 0;
            for (y = 0; y < 480; y = y + 1)
                if (mem[(y * 640 + x) >> 2] === v) c = c + 1;
        end
    endtask

    integer errors = 0;
    integer c_e0, c_ff, c_e0b;

    initial begin
        repeat (20) @(posedge clk126);
        rst = 1'b0;
        repeat (20) @(posedge clk126);

        // 1) clear depth, draw depth-100 column 10 (x=40) top 10 bottom 20
        push_rayclr; wait_idle(16'd1);
        push_ray(8'd10, 8'd10, 8'd20, 8'hE0, 8'd100, 8'd0); wait_idle(16'd2);
        count_col(c_e0, 40, 32'hE0E0E0E0);
        if (c_e0 < 40) begin
            $display("FAIL: near span not painted (E0 words=%0d)", c_e0);
            errors = errors + 1;
        end

        // 2) farther span on same column -> rejected, pixels unchanged
        push_ray(8'd10, 8'd10, 8'd20, 8'hFF, 8'd200, 8'd0); wait_idle(16'd3);
        count_col(c_e0b, 40, 32'hE0E0E0E0);
        count_col(c_ff, 40, 32'hFFFFFFFF);
        if ((c_e0b != c_e0) || (c_ff != 0)) begin
            $display("FAIL: farther span not rejected (E0=%0d->%0d FF=%0d)",
                     c_e0, c_e0b, c_ff);
            errors = errors + 1;
        end

        // 3) nearer span wins and overwrites the column
        push_ray(8'd10, 8'd10, 8'd20, 8'hFF, 8'd50, 8'd0); wait_idle(16'd4);
        count_col(c_ff, 40, 32'hFFFFFFFF);
        if (c_ff < 40) begin
            $display("FAIL: nearer span did not overwrite (FF words=%0d)", c_ff);
            errors = errors + 1;
        end

        // 4) bad geometry (bottom < top) latches the sticky error, then clear
        push_ray(8'd30, 8'd50, 8'd10, 8'hF0, 8'd20, 8'd0); wait_idle(16'd5);
        repeat (20) @(posedge clk126);
        if (fifo_error !== 1'b1) begin
            $display("FAIL: bad geometry did not set fifo_error"); errors = errors + 1;
        end
        // CLRERR pulse (>=2 clk63)
        @(negedge clk126); clr_err_tb = 1'b1;
        repeat (20) @(posedge clk63);
        @(negedge clk126); clr_err_tb = 1'b0;
        repeat (20) @(posedge clk63);
        if (fifo_error !== 1'b0) begin
            $display("FAIL: CLRERR did not clear fifo_error"); errors = errors + 1;
        end

        // 5) depth 0 rejected -> error
        push_ray(8'd40, 8'd10, 8'd20, 8'hF0, 8'd0, 8'd0); wait_idle(16'd6);
        repeat (20) @(posedge clk126);
        if (fifo_error !== 1'b1) begin
            $display("FAIL: depth 0 did not set fifo_error"); errors = errors + 1;
        end

        if (errors == 0)
            $display("TB RESULT: PASS");
        else
            $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end

    initial begin
        #50000000;
        $display("TB RESULT: FAIL (global timeout)"); $finish;
    end
endmodule
