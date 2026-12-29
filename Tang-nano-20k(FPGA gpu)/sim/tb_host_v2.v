`timescale 1ns / 1ps

// v2 端口映射 testbench：音频/SD 寄存器、响应 FIFO、光标命令拦截。
module tb_host_v2;

    reg clk = 1'b0;
    reg reset = 1'b1;
    reg [7:0] host_data_in = 8'h00;
    reg [3:0] host_addr = 4'h0;
    reg host_cs_n = 1'b1;
    reg host_rd_n = 1'b1;
    reg host_wr_n = 1'b1;
    reg vram_init_done = 1'b1;
    reg fb_ready = 1'b1;
    reg mode_active = 1'b0;
    reg page_active = 1'b0;
    reg vblank = 1'b0;
    reg scroll_busy = 1'b0;

    reg cmd_cmd_done = 1'b0;
    reg [23:0] cmd_last_tag = 24'h000000;
    reg [15:0] cmd_retired = 16'h0000;

    wire [7:0] host_read_data;
    wire host_read_oe;

    wire cmd_push;
    wire [7:0] cmd_data;
    wire cmd_flush, cmd_clrerr;
    wire mode_req, page_req;
    wire [31:0] scroll_cell;
    wire [6:0] cur_col;
    wire [4:0] cur_row;
    wire vram_write_en;
    wire [11:0] vram_write_addr;
    wire [31:0] vram_write_data;

    wire curs_wr_x_lo, curs_wr_x_hi, curs_wr_y_lo, curs_wr_y_hi;
    wire curs_wr_ctl, curs_wr_data, curs_wr_ptr;
    wire [7:0] curs_data;

    wire [7:0] audio_index, audio_data;
    wire audio_index_wr, audio_data_wr;
    wire [7:0] sd_cmd, sd_arg, sd_data_out;
    wire sd_cmd_wr, sd_arg_wr, sd_data_wr, sd_data_rd;
    wire [7:0] resp_data, resp_level;

    reg [7:0] audio_status = 8'hA5;
    reg [7:0] audio_echo   = 8'h5A;
    reg [7:0] sd_status    = 8'h0B;
    reg [7:0] sd_arg_ptr   = 8'h03;
    reg [7:0] sd_data_in   = 8'hC7;
    reg [7:0] sd_result    = 8'h20;

    integer errors = 0;
    integer push_count = 0;
    integer img_writes = 0;
    reg [7:0] got_xlo, got_xhi, got_ylo, got_yhi, got_ctl;
    reg [7:0] got_img0, got_img1;

    host_bus_interface dut (
        .clk(clk), .reset(reset),
        .host_data_in(host_data_in), .host_addr(host_addr),
        .host_cs_n(host_cs_n), .host_rd_n(host_rd_n), .host_wr_n(host_wr_n),
        .vram_init_done(vram_init_done), .fb_ready(fb_ready),
        .mode_active(mode_active), .mode_req(mode_req),
        .page_active(page_active), .page_req(page_req),
        .cmd_push(cmd_push), .cmd_data(cmd_data),
        .cmd_flush(cmd_flush), .cmd_clrerr(cmd_clrerr),
        .cmd_free_lo(8'hFF), .cmd_free_hi(1'b1), .cmd_phase(3'b000),
        .cmd_flush_ack(1'b1), .cmd_fifo_error(1'b0),
        .cmd_cmd_done(cmd_cmd_done), .cmd_last_tag(cmd_last_tag),
        .cmd_retired(cmd_retired),
        .vblank(vblank), .scroll_busy(scroll_busy), .scroll_cell(scroll_cell),
        .scroll_req(), .cur_col(cur_col), .cur_row(cur_row),
        .vram_write_en(vram_write_en), .vram_write_addr(vram_write_addr),
        .vram_write_data(vram_write_data),
        .curs_wr_x_lo(curs_wr_x_lo), .curs_wr_x_hi(curs_wr_x_hi),
        .curs_wr_y_lo(curs_wr_y_lo), .curs_wr_y_hi(curs_wr_y_hi),
        .curs_wr_ctl(curs_wr_ctl), .curs_wr_data(curs_wr_data),
        .curs_wr_ptr(curs_wr_ptr), .curs_data(curs_data),
        .curs_ptr_lo(8'h00), .curs_ptr_hi_en(8'h00),
        .audio_index(audio_index), .audio_index_wr(audio_index_wr),
        .audio_data(audio_data), .audio_data_wr(audio_data_wr),
        .audio_status(audio_status), .audio_echo(audio_echo),
        .sd_cmd(sd_cmd), .sd_cmd_wr(sd_cmd_wr),
        .sd_arg(sd_arg), .sd_arg_wr(sd_arg_wr),
        .sd_data_out(sd_data_out), .sd_data_wr(sd_data_wr),
        .sd_status(sd_status), .sd_arg_ptr(sd_arg_ptr),
        .sd_data_in(sd_data_in), .sd_result(sd_result),
        .sd_data_rd(sd_data_rd),
        .resp_data(resp_data), .resp_level(resp_level),
        .host_read_data(host_read_data), .host_read_oe(host_read_oe)
    );

    always #4 clk = ~clk;   // 125 MHz

    always @(posedge clk) begin
        if (cmd_push) push_count <= push_count + 1;
        if (curs_wr_x_lo) got_xlo <= curs_data;
        if (curs_wr_x_hi) got_xhi <= curs_data;
        if (curs_wr_y_lo) got_ylo <= curs_data;
        if (curs_wr_y_hi) got_yhi <= curs_data;
        if (curs_wr_ctl)  got_ctl <= curs_data;
        if (curs_wr_data) begin
            if (img_writes == 0) got_img0 <= curs_data;
            if (img_writes == 1) got_img1 <= curs_data;
            img_writes <= img_writes + 1;
        end
    end

    task host_write(input [3:0] a, input [7:0] d);
        begin
            @(negedge clk);
            host_addr = a; host_data_in = d;
            host_cs_n = 1'b0; host_wr_n = 1'b0; host_rd_n = 1'b1;
            repeat (5) @(posedge clk);
            @(negedge clk);
            host_cs_n = 1'b1; host_wr_n = 1'b1;
            repeat (3) @(posedge clk);
        end
    endtask

    task host_read(input [3:0] a, output [7:0] d);
        begin
            @(negedge clk);
            host_addr = a;
            host_cs_n = 1'b0; host_rd_n = 1'b0; host_wr_n = 1'b1;
            #20;
            d = host_read_data;              // 访问期间组合数据
            repeat (3) @(posedge clk);
            @(negedge clk);
            host_cs_n = 1'b1; host_rd_n = 1'b1;
            repeat (4) @(posedge clk);        // 释放后 read_done 弹出
        end
    endtask

    task check(input [7:0] got, input [7:0] exp, input [127:0] name);
        begin
            if (got !== exp) begin
                $display("FAIL %0s: got %02x exp %02x", name, got, exp);
                errors = errors + 1;
            end else
                $display("ok   %0s = %02x", name, got);
        end
    endtask

    reg [7:0] rd;

    initial begin
        repeat (5) @(posedge clk);
        reset = 1'b0;
        repeat (5) @(posedge clk);

        // ---- 音频 / SD 寄存器写 ----
        host_write(4'h8, 8'h55);
        check(audio_index, 8'h55, "audio_index");
        host_write(4'h9, 8'hAA);
        check(audio_data, 8'hAA, "audio_data");
        host_write(4'hA, 8'h02);
        check(sd_cmd, 8'h02, "sd_cmd");
        host_write(4'hB, 8'h10);
        check(sd_arg, 8'h10, "sd_arg");
        host_write(4'hC, 8'h77);
        check(sd_data_out, 8'h77, "sd_data_out");

        // ---- 音频 / SD 状态读 ----
        host_read(4'h8, rd); check(rd, 8'hA5, "audio_status");
        host_read(4'h9, rd); check(rd, 8'h5A, "audio_echo");
        host_read(4'hA, rd); check(rd, 8'h0B, "sd_status");
        host_read(4'hB, rd); check(rd, 8'h03, "sd_arg_ptr");
        host_read(4'hC, rd); check(rd, 8'hC7, "sd_data_in");
        host_read(4'hD, rd); check(rd, 8'h20, "sd_result");

        // ---- 响应 FIFO ----
        @(negedge clk);
        cmd_last_tag = 24'hA1B2C3;
        cmd_retired  = 16'h1234;
        cmd_cmd_done = 1'b1;
        repeat (3) @(posedge clk);
        cmd_cmd_done = 1'b0;
        repeat (3) @(posedge clk);
        host_read(4'hF, rd); check(rd, 8'd5, "resp_level_5");
        host_read(4'hE, rd); check(rd, 8'hC3, "resp0 tag_lo");
        host_read(4'hE, rd); check(rd, 8'hB2, "resp1 tag_mid");
        host_read(4'hE, rd); check(rd, 8'hA1, "resp2 tag_hi");
        host_read(4'hE, rd); check(rd, 8'h34, "resp3 ret_lo");
        host_read(4'hE, rd); check(rd, 8'h12, "resp4 ret_hi");
        host_read(4'hF, rd); check(rd, 8'd0, "resp_level_0");

        // ---- CURSOR_POS：x=0x134(308), y=0x012(18), en=1 ----
        push_count = 0;
        host_write(4'h6, 8'h11);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h34);   // x low
        host_write(4'h6, 8'h12);   // y low
        host_write(4'h6, 8'h09);   // {4'b0,en=1,y8=0,x9:8=01}
        repeat (10) @(posedge clk);
        check(got_xlo, 8'h34, "cur_pos xlo");
        check(got_xhi, 8'h01, "cur_pos xhi");
        check(got_ylo, 8'h12, "cur_pos ylo");
        check(got_yhi, 8'h00, "cur_pos yhi");
        check(got_ctl, 8'h01, "cur_pos en");
        if (push_count !== 0) begin
            $display("FAIL cursor pos leaked %0d bytes into FIFO", push_count);
            errors = errors + 1;
        end

        // ---- 光标图像上传：4Fh 复位指针 + 4Eh 逐字节写 ----
        img_writes = 0;
        push_count = 0;
        host_write(4'hF, 8'h00);   // 复位上传指针
        host_write(4'hE, 8'h01);
        host_write(4'hE, 8'h02);
        host_write(4'hE, 8'h03);
        host_write(4'hE, 8'h04);
        host_write(4'hE, 8'h05);
        host_write(4'hE, 8'h06);
        host_write(4'hE, 8'h07);
        host_write(4'hE, 8'h08);
        repeat (10) @(posedge clk);
        if (img_writes !== 8) begin
            $display("FAIL cursor image writes = %0d (exp 8)", img_writes);
            errors = errors + 1;
        end else
            $display("ok   cursor image 8 bytes via 4Eh");
        check(got_img0, 8'h01, "img0");
        check(got_img1, 8'h02, "img1");
        if (push_count !== 0) begin
            $display("FAIL cursor image writes leaked %0d bytes into FIFO", push_count);
            errors = errors + 1;
        end

        // ---- 普通命令仍然进 FIFO ----
        push_count = 0;
        host_write(4'h6, 8'h01);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        host_write(4'h6, 8'h00);
        repeat (4) @(posedge clk);
        if (push_count !== 5) begin
            $display("FAIL normal cmd push_count = %0d (exp 5)", push_count);
            errors = errors + 1;
        end else
            $display("ok   normal TAG command pushes 5 bytes");

        // 11h is only CURSOR_POS in a header, never in VOX parameters.
        push_count = 0;
        host_write(4'h6, 8'h26);
        host_write(4'h6, 8'h02);
        repeat (3) host_write(4'h6, 8'h00);
        repeat (2) begin
            host_write(4'h6, 8'h11);
            repeat (4) host_write(4'h6, 8'h00);
        end
        host_write(4'h6, 8'h11);
        repeat (4) host_write(4'h6, 8'h00);
        repeat (10) @(posedge clk);
        check(push_count, 15, "VOX push count");
        check(got_ctl, 0, "cursor after VOX");

        if (errors == 0)
            $display("PASS: host v2 port map + cursor command intercept + response FIFO");
        else
            $display("FAILED with %0d errors", errors);
        $finish;
    end

    initial begin
        #200000;
        $display("TIMEOUT");
        $finish;
    end

endmodule
