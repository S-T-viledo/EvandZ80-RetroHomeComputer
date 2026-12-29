// tb_fill.v -- Stage 16 directed test: FILL with arbitrary (non-4-aligned)
// x and w.  Drives the real gfx_command_fifo + blit_engine + SDRAM stub,
// clears the page, then fills rectangles whose edges fall in the middle of
// 32-bit words and checks every affected/untouched byte.
`timescale 1ns/1ps
module tb_fill;
    reg clk126 = 1'b0, clk63 = 1'b0, rst = 1'b1;
    always #4 clk126 = ~clk126;
    always #8 clk63  = ~clk63;

    reg push = 1'b0; reg [7:0] push_data = 8'd0; reg clr_err_tb = 1'b0;
    wire e_req, e_wr; wire [22:0] e_addr; wire [31:0] e_din32; wire [3:0] e_dqm;
    wire e_ack; reg e_ready = 1'b0; wire [31:0] e_rdata; wire draw_page = 1'b0;
    reg [31:0] mem [0:2097151];

    reg [2:0] busy_cnt = 3'd0; wire sdram_idle = (busy_cnt==0);
    assign e_ack = e_req && sdram_idle;
    always @(posedge clk63) begin
        if (rst) begin busy_cnt<=0; e_ready<=0; end
        else begin
            if (e_ack) begin
                busy_cnt <= 3'd5;
                if (e_wr) begin
                    if (!e_dqm[0]) mem[e_addr[22:2]][7:0]   <= e_din32[7:0];
                    if (!e_dqm[1]) mem[e_addr[22:2]][15:8]  <= e_din32[15:8];
                    if (!e_dqm[2]) mem[e_addr[22:2]][23:16] <= e_din32[23:16];
                    if (!e_dqm[3]) mem[e_addr[22:2]][31:24] <= e_din32[31:24];
                end
            end
            if (busy_cnt!=0) busy_cnt <= busy_cnt-1;
            e_ready <= 1'b0;
        end
    end

    wire cmd_start, cmd_word_v, cmd_end, cmd_hold;
    wire [7:0] cmd_op; wire [23:0] cmd_hdr; wire [39:0] cmd_word;
    wire engine_busy, engine_err, err_clr_pulse;
    wire fifo_error, cmd_done, flush_ack;
    wire [7:0] free_lo; wire free_hi; wire [2:0] byte_phase;
    wire [23:0] last_tag; wire [15:0] retire_count;

    gfx_command_fifo u_fifo (
        .clk_126(clk126), .rst_126(rst), .push(push), .push_data(push_data),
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

    task push_byte(input [7:0] b); begin
        @(negedge clk126); push=1; push_data=b; @(negedge clk126); push=0;
    end endtask
    task push_clear(input [7:0] c); begin
        push_byte(8'h03); push_byte(8'h00); push_byte(c); push_byte(8'h00); push_byte(8'h00);
    end endtask
    task push_fill(input [15:0] x, input [15:0] y, input [15:0] w, input [15:0] h, input [7:0] c);
        begin
            push_byte(8'h04); push_byte(8'h02);
            push_byte(x[7:0]); push_byte(x[15:8]); push_byte(y[7:0]);
            push_byte(y[15:8]); push_byte(w[7:0]); push_byte(w[15:8]);
            push_byte(h[7:0]); push_byte(h[15:8]); push_byte(c);
            push_byte(8'h00); push_byte(8'h00); push_byte(8'h00); push_byte(8'h00);
        end
    endtask
    task wait_idle(input [15:0] target);
        integer g; begin g=0;
            while (((retire_count!=target)||!cmd_done||engine_busy)&&(g<2000000)) begin
                @(posedge clk126); g=g+1; end
            if (g>=2000000) begin $display("FAIL timeout ret=%0d tgt=%0d",retire_count,target); $finish; end
        end
    endtask

    function [7:0] getb(input integer p); begin
        getb = mem[p>>2][(p%4)*8 +: 8];
    end endfunction

    integer errors=0; integer y,x; reg [7:0] v;
    task chk(input integer px, input integer py, input [7:0] exp);
        begin
            v = getb(py*640+px);
            if (v !== exp) begin
                $display("FAIL pixel (%0d,%0d)=%02x exp %02x", px,py,v,exp);
                errors=errors+1;
            end
        end
    endtask

    initial begin
        repeat(20) @(posedge clk126); rst=0; repeat(20) @(posedge clk126);

        push_clear(8'h10); wait_idle(16'd1);

        // unaligned rect x=3,w=7 -> spans words 0..2 with partial edges
        push_fill(16'd3,16'd5,16'd7,16'd4,8'hE0); wait_idle(16'd2);
        for (y=5;y<9;y=y+1) for (x=3;x<10;x=x+1) chk(x,y,8'hE0);
        chk(2,5,8'h10); chk(10,5,8'h10); chk(3,4,8'h10); chk(3,9,8'h10);

        // right-edge unaligned: x=635,w=5 -> 635..639
        push_fill(16'd635,16'd100,16'd5,16'd3,8'hE0); wait_idle(16'd3);
        for (y=100;y<103;y=y+1) for (x=635;x<640;x=x+1) chk(x,y,8'hE0);
        chk(634,100,8'h10);

        // single pixel
        push_fill(16'd0,16'd200,16'd1,16'd1,8'hFF); wait_idle(16'd4);
        chk(0,200,8'hFF); chk(1,200,8'h10);

        // rejection: x+w=642 > 640 -> sticky error, no draw
        push_fill(16'd638,16'd10,16'd4,16'd4,8'hE0); wait_idle(16'd5);
        repeat(20) @(posedge clk126);
        if (fifo_error !== 1'b1) begin $display("FAIL: out-of-bounds fill not rejected"); errors=errors+1; end

        if (errors==0) $display("TB RESULT: PASS");
        else $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin #50000000; $display("TB RESULT: FAIL (timeout)"); $finish; end
endmodule

