`timescale 1ns / 1ps

module tb_text_mode;
    reg clk = 1'b0;
    reg reset = 1'b0;
    reg pixel_ce = 1'b0;
    reg [9:0] pixel_x = 10'd0;
    reg [9:0] pixel_y = 10'd0;
    reg active_video = 1'b1;
    wire [7:0] rgb332;

    text_mode_renderer dut (
        .clk(clk),
        .reset(reset),
        .host_write_en(1'b0),
        .host_write_addr(12'd0),
        .host_write_data(32'd0),
        .frame_start(1'b0),
        .cursor_col(7'd0),
        .cursor_row(5'd0),
        .cursor_en(1'b0),
        .scroll_req(1'b0),
        .scroll_cell(32'd0),
        .scroll_busy(),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .active_video(active_video),
        .rgb332(rgb332),
        .vram_ready()
    );

    always #4 clk = ~clk;

    task render_pixel;
        input [9:0] x;
        input [9:0] y;
        begin
            pixel_x = x;
            pixel_y = y;
            pixel_ce = 1'b1;
            @(posedge clk);
            #1 pixel_ce = 1'b0;
            // One VRAM read stage, two font stages, and one RGB stage.
            repeat (4) @(posedge clk);
            #1;
        end
    endtask

    initial begin
        reset = 1'b1;
        repeat (2) @(posedge clk);
        reset = 1'b0;
        wait (dut.vram_ready === 1'b1);
        repeat (5) @(posedge clk);

        // Row 4, column 49 contains a normal Terminus 'A'. Scanline 2 is
        // 0x3c, so glyph x=2 is foreground and x=0 is background.
        render_pixel(10'd394, 10'd66);
        if (rgb332 !== 8'hfc) $fatal(1, "A foreground pixel mismatch: %02x", rgb332);

        render_pixel(10'd392, 10'd66);
        if (rgb332 !== 8'h00) $fatal(1, "A background pixel mismatch: %02x", rgb332);

        active_video = 1'b0;
        render_pixel(10'd394, 10'd66);
        if (rgb332 !== 8'h00) $fatal(1, "blanking is not black: %02x", rgb332);

        $display("PASS: 80x30 text mapping and 8x16 font orientation");
        $finish;
    end
endmodule
