`timescale 1ns / 1ps

// 640x480 at 60 Hz using a 25.2 MHz pixel cadence.
// Horizontal: 640 active, 24 front porch, 96 sync, 40 back porch = 800.
// Vertical:   480 active, 10 front porch,  2 sync, 33 back porch = 525.
//
// The porches deviate from the VESA 16/48 split by a deliberate 8-pixel
// calibration, found after the Stage 13 acceptance: the monitor's fixed
// sampling window starts ~8 px BEFORE a VESA-standard active area, which
// showed as a black left column one character wide plus the rightmost
// column clipped past the edge (edit.ZE frame: left border in, right
// border gone), in BOTH text and graphics mode.  The signal itself was
// verified standard and pixel-aligned -- these constants, hsync/RGB
// captured on the same register edge in z80_gpu_top, text cell_col =
// pixel_x[9:3] and the tb_gcurs bit-exact frame oracle all rule out an
// FPGA-side shift, and no mechanism can lag two independent pipelines by
// the same 8 px.  Shifting sync 8 px later (back porch 48 -> 40, front
// porch 16 -> 24) lands the monitor's window exactly on the active area;
// sync width and totals are unchanged, so tb_vga_timing's count checks
// still hold.  If a future monitor wants the textbook split, restore
// 656/752 here.
module vga_timing_640x480 (
    input  wire       clk,
    input  wire       reset,
    input  wire       pixel_ce,
    output reg  [9:0] pixel_x,
    output reg  [9:0] pixel_y,
    output wire       active_video,
    output wire       hsync,
    output wire       vsync,
    output wire       frame_start
);

    localparam [9:0] H_ACTIVE     = 10'd640;
    localparam [9:0] H_SYNC_START = 10'd664;
    localparam [9:0] H_SYNC_END   = 10'd760;
    localparam [9:0] H_TOTAL      = 10'd800;

    localparam [9:0] V_ACTIVE     = 10'd480;
    localparam [9:0] V_SYNC_START = 10'd490;
    localparam [9:0] V_SYNC_END   = 10'd492;
    localparam [9:0] V_TOTAL      = 10'd525;

    always @(posedge clk) begin
        if (reset) begin
            pixel_x <= 10'd0;
            pixel_y <= 10'd0;
        end else if (pixel_ce) begin
            if (pixel_x == H_TOTAL - 10'd1) begin
                pixel_x <= 10'd0;
                if (pixel_y == V_TOTAL - 10'd1)
                    pixel_y <= 10'd0;
                else
                    pixel_y <= pixel_y + 10'd1;
            end else begin
                pixel_x <= pixel_x + 10'd1;
            end
        end
    end

    assign active_video = (pixel_x < H_ACTIVE) && (pixel_y < V_ACTIVE);
    assign hsync = ~((pixel_x >= H_SYNC_START) && (pixel_x < H_SYNC_END));
    assign vsync = ~((pixel_y >= V_SYNC_START) && (pixel_y < V_SYNC_END));
    assign frame_start = pixel_ce && (pixel_x == 10'd0) && (pixel_y == 10'd0);

endmodule
