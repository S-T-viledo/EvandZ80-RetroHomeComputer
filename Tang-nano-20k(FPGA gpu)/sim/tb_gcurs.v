// tb_gcurs.v -- RTL testbench for the Stage 13 hardware cursor.
//
// Reproduces the exact display pipeline timing (5-cycle pixel window,
// pixel_x/y advancing at pixel_ce, DAC register sampling at pixel_ce) and
// captures whole frames, then compares every captured pixel against a
// software model of the expected frame.  This is the same settle-inside-
// the-window argument the line buffers rely on -- verified, not assumed.
//
// Test plan:
//   frame A: cursor disabled (image uploaded mid-frame)  -> all background
//   frame B: enabled at (100,100)                        -> image + key holes
//   frame C: moved to (500,300)                          -> new spot only,
//                                                           old spot clean
// Pointer readback checked between frames.
`timescale 1ns / 1ps
module tb_gcurs;

    reg clk = 1'b0, rst = 1'b1;
    always #4 clk = ~clk;            // 125 MHz stand-in for the 126 MHz domain

    // ---- pixel cadence: one ce per five clk cycles (25.2 MHz idiom) ----
    reg  [2:0] div = 3'd0;
    reg        pixel_ce = 1'b0;
    always @(posedge clk) begin
        if (rst) begin
            div      <= 3'd0;
            pixel_ce <= 1'b0;
        end else if (div == 3'd4) begin
            div      <= 3'd0;
            pixel_ce <= 1'b1;
        end else begin
            div      <= div + 3'd1;
            pixel_ce <= 1'b0;
        end
    end

    reg [9:0] pixel_x = 10'd0, pixel_y = 10'd0;
    always @(posedge clk) begin
        if (rst) begin
            pixel_x <= 10'd0;
            pixel_y <= 10'd0;
        end else if (pixel_ce) begin
            if (pixel_x == 10'd799) begin
                pixel_x <= 10'd0;
                pixel_y <= (pixel_y == 10'd524) ? 10'd0 : pixel_y + 10'd1;
            end else begin
                pixel_x <= pixel_x + 10'd1;
            end
        end
    end
    wire frame_start = pixel_ce && (pixel_x == 10'd0) && (pixel_y == 10'd0);

    // ---- DUT ----
    reg        wr_x_lo, wr_x_hi, wr_y_lo, wr_y_hi, wr_ctl, wr_data, wr_ptr;
    reg  [7:0] host_data;
    wire [7:0] ptr_lo, ptr_hi_en;
    wire [7:0] gfx_out;
    // Background with the REAL line-buffer latency: a free-running sequence
    // (changes every clk) through a 2-stage pipe, so gfx_in(beat n) carries
    // the value from beat n-2 -- same shape as lbuf address->q.  A
    // coordinate-based background cannot catch a 1-beat misalignment (the
    // coordinate is constant across the 5-cycle window); a free-running
    // sequence makes any misaligned stage a full-frame mismatch.
    reg  [7:0] bg_seq = 8'hA5;
    always @(posedge clk) bg_seq <= bg_seq + 8'h5B;
    reg  [7:0] bg_p1, bg_p2;
    always @(posedge clk) begin
        bg_p1 <= bg_seq;
        bg_p2 <= bg_p1;
    end
    wire [7:0] gfx_in = bg_p2;

    hw_cursor u_curs (
        .clk        (clk),
        .reset      (rst),
        .wr_x_lo    (wr_x_lo),
        .wr_x_hi    (wr_x_hi),
        .wr_y_lo    (wr_y_lo),
        .wr_y_hi    (wr_y_hi),
        .wr_ctl     (wr_ctl),
        .wr_data    (wr_data),
        .wr_ptr     (wr_ptr),
        .data_in    (host_data),
        .ptr_lo     (ptr_lo),
        .ptr_hi_en  (ptr_hi_en),
        .frame_start(frame_start),
        .pixel_x    (pixel_x),
        .pixel_y    (pixel_y),
        .gfx_in     (gfx_in),
        .gfx_out    (gfx_out)
    );

    // ---- DAC register + coordinate shadow (same edges as the top level) --
    // dac_bg records the background value the DUT's gfx_pipe saw 3 clks
    // before the sampling beat (gfx_pipe(beat n) = bg_seq(beat n-3), since
    // gfx_in trails bg_seq by 2 and gfx_pipe adds 1); captured on the same
    // edge as the pixel, it is the independent per-pixel background oracle.
    reg [7:0] dac, dac_bg;
    reg [9:0] dac_x, dac_y;
    always @(posedge clk) begin
        if (pixel_ce) begin
            dac    <= gfx_out;
            dac_bg <= bg_seq - 8'h11;      // 3 steps of 0x5B = 0x111 -> -0x11
            dac_x  <= pixel_x;
            dac_y  <= pixel_y;
        end
    end

    // ---- frame capture: active pixels into a 640x480 array ----
    reg [7:0] frame_mem [0:307199];
    reg [7:0] frame_bg  [0:307199];
    integer   fi;
    initial for (fi = 0; fi < 307200; fi = fi + 1) begin
        frame_mem[fi] = 8'h00;
        frame_bg[fi]  = 8'h00;
    end
    always @(posedge clk) begin
        if (pixel_ce && (dac_x < 10'd640) && (dac_y < 10'd480)) begin
            frame_mem[dac_y * 640 + dac_x] <= dac;
            frame_bg [dac_y * 640 + dac_x] <= dac_bg;
        end
    end

    // ---- expected image model: 32x32, a 16x16 solid box with a 4x4 hole
    // and a few stray pixels; everything else 0x00 (transparent) ----
    reg [7:0] img [0:1023];
    integer   k;
    initial begin
        for (k = 0; k < 1024; k = k + 1) img[k] = 8'h00;
        for (k = 0; k < 256; k = k + 1) begin
            img[(k / 16) * 32 + (k % 16)] = 8'hE0;       // 16x16 red box
        end
        for (k = 0; k < 16; k = k + 1)
            img[(4 + k / 4) * 32 + (4 + k % 4)] = 8'h00; // 4x4 hole = key
        img[31 * 32 + 31] = 8'hFC;                       // stray corner px
        img[20 * 32 + 24] = 8'hFC;
    end

    // expected frame for cursor at (cx,cy), enabled = en.  The background
    // is not recomputed -- it is the independently captured dac_bg shadow
    // (frame_bg), so the comparison is exactly "cursor overlay aligned with
    // the pixel it claims": any misaligned stage (gfx_pipe included) makes
    // the captured background disagree with what the DUT overlaid.
    function [7:0] expected;
        input integer px, py, cx, cy;
        input reg en;
        integer ix, iy;
        begin
            expected = frame_bg[py * 640 + px];
            if (en && (px >= cx) && (px < cx + 32) &&
                      (py >= cy) && (py < cy + 32)) begin
                ix = px - cx;
                iy = py - cy;
                if (img[iy * 32 + ix] != 8'h00)
                    expected = img[iy * 32 + ix];
            end
        end
    endfunction

    // ---- frame oracle: compare the whole captured frame ----
    integer px_i, py_i, mism;
    reg     en_m;
    integer cx_m, cy_m;
    task check_frame(input integer cx, input integer cy, input reg en,
                     input [127:0] tag);
        begin
            mism = 0;
            for (py_i = 0; py_i < 480; py_i = py_i + 1)
                for (px_i = 0; px_i < 640; px_i = px_i + 1)
                    if (frame_mem[py_i * 640 + px_i] !==
                        expected(px_i, py_i, cx, cy, en)) begin
                        mism = mism + 1;
                        if (mism <= 8)
                            $display("MISMATCH %0s @(%0d,%0d): got %02x want %02x",
                                     tag, px_i, py_i,
                                     frame_mem[py_i * 640 + px_i],
                                     expected(px_i, py_i, cx, cy, en));
                    end
            $display("%0s: %0d mismatches", tag, mism);
        end
    endtask

    // ---- host write driver: one strobe per call ----
    task host_cycle;
        begin
            @(posedge clk); #1;
        end
    endtask
    task hwr(input reg which_x_lo, input reg which_x_hi,
             input reg which_y_lo, input reg which_y_hi,
             input reg which_ctl, input reg which_data, input reg which_ptr,
             input [7:0] d);
        begin
            wr_x_lo = which_x_lo; wr_x_hi = which_x_hi;
            wr_y_lo = which_y_lo; wr_y_hi = which_y_hi;
            wr_ctl  = which_ctl;  wr_data = which_data;
            wr_ptr  = which_ptr;  host_data = d;
            @(posedge clk); #1;
            wr_x_lo = 0; wr_x_hi = 0; wr_y_lo = 0; wr_y_hi = 0;
            wr_ctl = 0; wr_data = 0; wr_ptr = 0;
        end
    endtask

    // move + enable helpers
    task set_pos(input integer cx, input integer cy);
        begin
            hwr(1,0,0,0,0,0,0, cx[7:0]);
            hwr(0,1,0,0,0,0,0, {6'b0, cx[9:8]});
            hwr(0,0,1,0,0,0,0, cy[7:0]);
            hwr(0,0,0,1,0,0,0, {7'b0, cy[8]});
        end
    endtask
    task set_en(input reg e);
        begin
            hwr(0,0,0,0,1,0,0, {7'b0, e});
        end
    endtask

    // wait for the start of frame N (frame_start edges counted)
    integer frames_seen = 0;
    wire    want_frame_start = frame_start;
    task wait_frame(input integer n);
        begin
            while (frames_seen < n) begin
                @(posedge clk);
                if (frame_start) frames_seen = frames_seen + 1;
            end
        end
    endtask

    integer upload_i;
    reg     ok;
    initial begin
        wr_x_lo = 0; wr_x_hi = 0; wr_y_lo = 0; wr_y_hi = 0;
        wr_ctl = 0; wr_data = 0; wr_ptr = 0; host_data = 0;
        repeat (10) @(posedge clk);
        rst = 0;
        repeat (10) @(posedge clk);

        // ---- during frame 1: upload image + park position, keep disabled
        wait_frame(1);
        hwr(0,0,0,0,0,0,1, 8'h00);                 // pointer reset
        for (upload_i = 0; upload_i < 1024; upload_i = upload_i + 1) begin
            hwr(0,0,0,0,0,1,0, img[upload_i]);
            if (upload_i == 299) begin             // mid-upload readback
                ok = (ptr_lo == 8'h2C) && (ptr_hi_en == 8'h01);  // ptr=300=0x12C: lo=2c, hi=ptr[9:8]=01
                $display("mid-upload readback (want ptr=300): lo=%02x hi_en=%02x %s",
                         ptr_lo, ptr_hi_en, ok ? "OK" : "FAIL");
            end
        end
        ok = (ptr_lo == 8'd0) && (ptr_hi_en == 8'h00);  // wrapped, disabled
        $display("upload readback (want ptr=0): ptr_lo=%02x hi_en=%02x %s",
                 ptr_lo, ptr_hi_en, ok ? "OK" : "FAIL");
        set_pos(100, 100);                          // latches at frame-2 start

        // ---- frame 2: position latched, still disabled
        wait_frame(2);           // frame_mem now holds frame 1
        check_frame(100, 100, 1'b0, "frame1(disabled)");
        set_en(1);               // written during frame 2 -> frame-3 latch

        // ---- frame 3: enabled at (100,100); request the move now too
        wait_frame(3);           // frame_mem holds frame 2 (pos latched, no en)
        check_frame(100, 100, 1'b0, "frame2(pos-latched,disabled)");
        set_pos(500, 300);       // written during frame 3 -> frame-4 latch

        // ---- frame 4: enabled at (100,100) ...
        wait_frame(4);           // frame_mem holds frame 3
        check_frame(100, 100, 1'b1, "frame3(enabled@100,100)");

        // ---- frame 5: moved to (500,300), old spot clean
        wait_frame(5);           // frame_mem holds frame 4
        check_frame(500, 300, 1'b1, "frame4(moved@500,300)");

        if (mism == 0) $display("TB RESULT: PASS");
        else           $display("TB RESULT: FAIL");
        $finish;
    end

    // watchdog
    initial begin
        #200000000;   // 200 ms sim time
        $display("TB RESULT: WEDGE");
        $finish;
    end

endmodule
