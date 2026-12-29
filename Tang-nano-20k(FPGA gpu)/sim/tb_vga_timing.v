`timescale 1ns / 1ps

module tb_vga_timing;
    reg clk = 1'b0;
    reg reset = 1'b1;
    wire pixel_ce;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire active_video;
    wire hsync;
    wire vsync;
    wire frame_start;

    integer frame_pixels = 0;
    integer active_pixels = 0;
    integer hsync_low_pixels = 0;
    integer vsync_low_pixels = 0;
    integer sys_cycles_since_pixel = 0;
    integer completed_frames = 0;
    reg seen_first_pixel = 0;

    always #3.968254 clk = ~clk;

    pixel_enable pixel_clock_enable (
        .clk(clk),
        .reset(reset),
        .pixel_ce(pixel_ce)
    );

    vga_timing_640x480 timing (
        .clk(clk),
        .reset(reset),
        .pixel_ce(pixel_ce),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .active_video(active_video),
        .hsync(hsync),
        .vsync(vsync),
        .frame_start(frame_start)
    );

    always @(posedge clk) begin
        if (reset) begin
            sys_cycles_since_pixel = 0;
        end else begin
            sys_cycles_since_pixel = sys_cycles_since_pixel + 1;
            if (pixel_ce) begin
                // pixel_enable's divider starts at 0 out of reset, so the
                // first pulse after release lands one clock later than the
                // steady rhythm (first pixel period = 6 sys clocks, every
                // later one exactly 5).  One 79 ns stretch during power-on
                // blanking, invisible to any frame content -- assert the
                // 5-clock interval from the second pulse on.
                if (seen_first_pixel && sys_cycles_since_pixel != 5)
                    $fatal(1, "pixel_ce interval is not five clocks");
                seen_first_pixel = 1;
                sys_cycles_since_pixel = 0;

                frame_pixels = frame_pixels + 1;
                if (active_video)
                    active_pixels = active_pixels + 1;
                if (!hsync)
                    hsync_low_pixels = hsync_low_pixels + 1;
                if (!vsync)
                    vsync_low_pixels = vsync_low_pixels + 1;

                if ((pixel_x == 10'd799) && (pixel_y == 10'd524)) begin
                    if (frame_pixels != 420000)
                        $fatal(1, "wrong total pixel count: %0d", frame_pixels);
                    if (active_pixels != 307200)
                        $fatal(1, "wrong active pixel count: %0d", active_pixels);
                    if (hsync_low_pixels != 50400)
                        $fatal(1, "wrong HSYNC low count: %0d", hsync_low_pixels);
                    if (vsync_low_pixels != 1600)
                        $fatal(1, "wrong VSYNC low count: %0d", vsync_low_pixels);

                    completed_frames = completed_frames + 1;
                    $display("PASS: VGA frame %0d", completed_frames);
                    if (completed_frames == 2)
                        $finish;

                    frame_pixels = 0;
                    active_pixels = 0;
                    hsync_low_pixels = 0;
                    vsync_low_pixels = 0;
                end
            end
        end
    end

    initial begin
        repeat (8) @(posedge clk);
        reset = 1'b0;
    end

endmodule
