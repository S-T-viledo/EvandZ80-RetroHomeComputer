`timescale 1ns / 1ps

// Stage 13 — hardware sprite cursor for the graphics frame.
//
// 32x32 pixels, 8bpp RGB332, one byte per pixel, color key 0x00 = trans-
// parent (never displayed, so the underlying frame shows through).  The
// 1 KiB image lives in its own BSRAM (1024x8, one write port fed by the
// host data port, one read port fed by the display scanout — same 126 MHz
// clock on both sides, no CDC at all).
//
// ---- Host interface -----------------------------------------------------
//
// The host bus only decodes four address bits, and every read slot 48h..4Ch
// is already taken (tag/retired readback), so the cursor registers are the
// WRITE halves of 48h..4Fh (the read mux is a separate path and keeps its
// own map; 4Dh/4Eh reads return cursor state):
//
//   48h CURSOR_X_LO   X[7:0]
//   49h CURSOR_X_HI   X[9:8] in bits 1:0 (bits 7:2 must be 0 -> error flag)
//   4Ah CURSOR_Y_LO   Y[7:0]
//   4Bh CURSOR_Y_HI   Y[8]   in bit 0     (bits 7:1 must be 0 -> error flag)
//   4Dh CURSOR_CTL    bit0 = enable request (bits 7:1 must be 0)
//   4Eh CURSOR_DATA   image byte written at the auto-increment pointer
//   4Fh CURSOR_PTR    any write resets the pointer to 0
//
// Reads: 4Dh = pointer[7:0], 4Eh = {4'b0, enable_active, pointer[9:8]}.
//
// A 1024-byte image upload is therefore: write PTR, then 1024 DATA bytes;
// the pointer readback wrapping back to 0 doubles as an upload-completeness
// check.  Image layout: row-major, byte address = y*32 + x, byte 0 = image
// top-left.
//
// ---- Frame-atomic position/enable ---------------------------------------
//
// Position and enable are written as request registers and latched to the
// active set at frame_start — the same discipline as mode/page (Stage 8/9)
// — so a cursor move is whole-frame atomic: no line ever shows the cursor
// at two positions.  Image RAM updates take effect immediately; apps are
// expected to upload before enabling, and a mid-display rewrite tears at
// most one frame (rare, self-limiting, acceptable — documented contract).
//
// ---- Display pipeline ----------------------------------------------------
//
// Inserted between the scanout's line-buffer output (gfx_in) and the DAC
// register in z80_gpu_top.  Addressing follows the line-buffer idiom: a
// register captures the cursor-relative address every clk_126, the RAM
// output register adds one more cycle, and in_win travels the same two-
// cycle delay; gfx_in gets one register stage of its own (gfx_pipe) so the
// final overlay mux combines register outputs only -- one 8-bit NOR plus a
// 2:1 mux between the DAC register and three fabric FFs.  The cursor
// pixel's data is stable from the third cycle of its 5-cycle pixel window
// (gfx_pipe from the fourth); the DAC register samples at the next
// pixel_ce.  The overlay sits on the graphics path only: in text mode the
// graphics pipeline is muxed out entirely, so a left-enabled cursor cannot
// pollute the text screen.

module hw_cursor (
    // ---- host side (126 MHz system domain) ----
    input  wire        clk,
    input  wire        reset,
    input  wire        wr_x_lo,       // one-cycle strobes from host_bus_interface
    input  wire        wr_x_hi,
    input  wire        wr_y_lo,
    input  wire        wr_y_hi,
    input  wire        wr_ctl,
    input  wire        wr_data,
    input  wire        wr_ptr,
    input  wire [7:0]  data_in,       // host data (data_sync)
    output wire [7:0]  ptr_lo,        // readback: pointer[7:0]
    output wire [7:0]  ptr_hi_en,     // readback: {4'b0, enable_active, ptr[9:8]}
    // ---- display side ----
    input  wire        frame_start,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input  wire [7:0]  gfx_in,        // scanout output (line-buffer mux result)
    output wire        overlay,
    output wire [7:0]  gfx_out        // cursor-overlaid frame
);

    // ==================================================================
    // Image RAM + upload pointer.  Initialized to all-zero = all-
    // transparent, so a cursor that was never uploaded draws nothing even
    // if enabled (Gowin BSRAM honors the initial block as power-up init).
    // Write port and read port are separate always blocks so synthesis
    // infers a simple dual-port BSRAM.
    // ==================================================================
    reg [7:0] cur_ram [0:1023];
    integer   i;
    initial begin
        for (i = 0; i < 1024; i = i + 1)
            cur_ram[i] = 8'h00;
    end

    reg  [9:0] ptr;

    always @(posedge clk) begin
        if (!reset && wr_data)
            cur_ram[ptr] <= data_in;      // ptr is read pre-advance: correct
    end

    // ==================================================================
    // Host request registers -> frame-latched actives
    // ==================================================================
    reg  [9:0] x_req;
    reg  [8:0] y_req;
    reg        en_req;
    reg  [9:0] x_act;
    reg  [8:0] y_act;
    reg        en_act;

    always @(posedge clk) begin
        if (reset) begin
            ptr    <= 10'd0;
            x_req  <= 10'd0;
            y_req  <= 9'd0;
            en_req <= 1'b0;
            x_act  <= 10'd0;
            y_act  <= 9'd0;
            en_act <= 1'b0;
        end else begin
            if (frame_start) begin
                x_act  <= x_req;
                y_act  <= y_req;
                en_act <= en_req;
            end
            if (wr_x_lo) x_req[7:0] <= data_in;
            if (wr_x_hi) x_req[9:8] <= data_in[1:0];
            if (wr_y_lo) y_req[7:0] <= data_in;
            if (wr_y_hi) y_req[8]   <= data_in[0];
            if (wr_ctl)  en_req     <= data_in[0];
            if (wr_ptr)
                ptr <= 10'd0;
            else if (wr_data)
                ptr <= ptr + 10'd1;       // free-running 10-bit wrap
        end
    end

    // ==================================================================
    // Display overlay.  Window test with wrap arithmetic: dx/dy compare
    // correctly as long as the window (32) is far below half the counter
    // range (1024), which also covers x_act near 639 (no special case).
    // Off-screen positions simply never match -> cursor invisible.
    // ==================================================================
    wire [9:0] dx = pixel_x - x_act;
    wire [9:0] dy = pixel_y - {1'b0, y_act};
    wire       in_win = en_act && (dx < 10'd32) && (dy < 10'd32);

    reg  [9:0] ram_addr;
    always @(posedge clk)
        ram_addr <= in_win ? {dy[4:0], dx[4:0]} : 10'd0;

    reg  [7:0] q;
    always @(posedge clk)
        q <= cur_ram[ram_addr];

    // Color key 0x00 = transparent.  The DAC sampling path must contain NO
    // real combinational depth: pixel_x -> subtract -> compare -> overlay
    // mux -> vga_* measured -0.92 ns at 126 MHz (Stage 13 first build), and
    // even with win_pipe pipelining, the leftover mux on top of the scanout's
    // own lane mux still left lbuf DO -> vga_* at -0.15 ns (Stage 13 second
    // build, place_option 1).  Final arrangement: gfx_in gets ONE register
    // stage here (gfx_pipe), aligned with q and win_pipe[1] -- all three
    // hold the SAME pixel for the last two cycles of its 5-cycle window
    // (q/win_pipe[1] from the third cycle, gfx_pipe from the fourth), so the
    // DAC register samples register outputs through a single mux.  The
    // scanout's lbuf DO -> lane mux chain now terminates at gfx_pipe (a
    // plain fabric FF) instead of the IOB, dropping the cursor mux from
    // that path.  1-cycle slack at the DAC remains and is register-to-
    // register short.
    reg [7:0] gfx_pipe;
    always @(posedge clk)
        gfx_pipe <= gfx_in;

    reg  [1:0] win_pipe;
    always @(posedge clk)
        win_pipe <= {win_pipe[0], in_win};

    assign overlay = win_pipe[1] && (q != 8'h00);
    assign gfx_out = overlay ? q : gfx_pipe;

    // ==================================================================
    // Host readback
    // ==================================================================
    assign ptr_lo    = ptr[7:0];
    assign ptr_hi_en = {4'b0000, en_act, ptr[9:8]};

endmodule
