`timescale 1ns / 1ps

// Stage 11 ??blit_engine: 2D primitive executor behind the command FIFO.
//
// The command FIFO's consumer (gfx_command_fifo.v) forwards each draw
// command here: cmd_start carries the opcode plus the three header payload
// bytes, then every 40-bit payload word arrives on cmd_word_v/cmd_word
// (word[39:32] is the EARLIEST byte pushed ??packer shift order).  Params
// are little-endian byte streams assembled into pbuf; a command launches
// when its full parameter block has arrived.
//
// Commands (mirrors z80-os/common/hw.inc ??the four-artifact contract):
//   03 CLEAR    len 0, p0 = color.  Fills the whole hidden page.
//   04 FILL     len 2, x,y,w,h u16le + color.  Stage 16: any integer x/w
//               (edge words use a per-lane DQM mask, no RMW); w,h != 0,
//               x+w<=640, y+h<=480.
//   05 LINE     len 2, x0,y0,x1,y1 u16le + color.  Bresenham; <=639/<=479.
//   06 BLIT     len 2, dx,dy,w,h u16le + src_off u24le.  ARBITRARY integer
//               dx and w >= 1 (Stage G14): the sprite is a flat byte
//               stream ??pixel j lands at (dx + j%w, dy + j/w) from
//               staging[src_off + j] (rows packed at w bytes).  Off-sprite
//               lanes of the edge words are DQM-masked; no RMW.  src_off
//               itself stays 4-aligned.
//   07 BLIT_T   len 2, BLIT + key u8.  Lanes whose source byte == key are
//               masked off via DQM (the destination pixel survives); a
//               fully masked word (every lane off-sprite or key) writes
//               nothing.  No RMW anywhere.
//   08 STREAM   len N, dst_off u24le in the header + N payload words of
//               pixel bytes (4 pixels + 1 pad byte per word) written into
//               the staging region.  The first pixel pushed lands at the
//               lowest byte address (the engine byte-swaps each word).
//   09 CHAR     len 1, x,y u16le + char + color.  Draws one 8x16 console
//               glyph (the engine's own font_rom_8x16 instance, 63 MHz
//               domain ??never shared with the 126 MHz text stack).
//   10 TEXT     len = 1 + ceil(count/5), x,y u16le + y_hi + color + count
//               u8 + 2 pad, then count chars streamed 5 per word (zero
//               padded).  char x advances 8 per glyph; x + 8*count <= 640
//               is validated at launch, so a rejected string draws nothing.
//   20 RAY_COLUMN len 1, column/top/bottom/color/depth/flags + 2 pad.  The
//               160x120 low-resolution column is expanded 4x4 into the
//               hidden 640x480 page; nearer depth wins per column.
//   24 RAY_CLEAR  len 0, reset the 160-entry column depth buffer to 255.
//
// Glyph pixels expand through the DQM lane mask: a set font bit writes the
// fg color into its lane, a clear bit masks the lane (the destination
// pixel survives) ??the same no-RMW answer as BLIT_T, so text composites
// over a game scene.  A half-row (4 pixels) with no set bit skips its
// SDRAM op entirely.  Font bit 7 is the leftmost pixel, matching the text
// pipeline's convention.  Non-printable char codes draw nothing.
//
// Alignment: LINE/CHAR/TEXT x stay 4-aligned (x%4==0) so their half-row words
// land on SDRAM word boundaries.  BLIT/BLIT_T take any dx, and (Stage 16) FILL
// takes any x/w, using per-lane DQM masks at the edges ??no RMW.
//
// Addressing: framebuffer ops target the HIDDEN page (draw_page = ~page_fill
// from the scanout) ??the driver never names a page, so it cannot draw into
// the visible one.  Page-relative offsets are 19 bits (<2^19 = 307200).
// Staging region base = 0x100000 (bank 0, rows 1024-2047, addr[20]=1),
// a 1 MB window with 20-bit offsets.  The engine VALIDATES STREAM/BLIT
// offset alignment and offset[23:20] == 0 (violation latches engine_err).
// The bounds dst_off + 4*len <= 0xFFFFF and src_off + w*h <= 0xFFFFF are
// DRIVER obligations (hw.inc): an overrun only wraps inside the staging
// window (bl_src/s_off are 20-bit, addr[20] stays 1) ??garbage staging
// bytes at worst, pages A/B are structurally unreachable.
//
// Every engine write is a 32-bit op with an explicit DQM lane mask
// (0000 = whole word); a "byte write" (LINE) is the same op with one lane
// enabled.  The legacy 8-bit write path of sdram_ctrl is untouched.
//
// Flow control: cmd_hold paces STREAM and TEXT payload words (one word
// per SDRAM op / one batch per glyph run);
// engine_busy rises WITH the last parameter word (pdone) and gates the
// consumer's next-header fetch (plus a one-cycle exec_cool in the FIFO for
// the launch latency), and folds into cmd_done ??so the driver's "wait
// until drained" covers engine execution too.  engine_err latches malformed
// geometry at launch (sticky, cleared by the 47h bit1 edge, merged into
// FIFO_ERROR bit2); a rejected command draws nothing.
//
// Bandwidth: 63 MHz / 5-cycle op = 12.6 M ops/s ceiling; the scanout's line
// fill owns ~40% and refresh ~0.5%, so the engine sees ~7.5 M ops/s:
// ~30 Mpx/s for 32-bit fills, ~7.5 Mpx/s for LINE pixels, ~4 px per 8-16
// cycles for BLIT (1 write per word, 1-2 staging reads ??the second only
// when the word straddles a staging boundary; never for w%4==0 sources at
// dx%4==0, i.e. the aligned tile path keeps its old throughput).

module blit_engine #(
    parameter FB_W = 640,          // framebuffer width  (640 prod / 320 demo)
    parameter FB_H = 480,          // framebuffer height (480 prod / 240 demo)
    parameter ENABLE_VOXEL = 0     // opt in on the 640x480 HDMI host build
) (
    // 63 MHz clock/reset ??engine, FIFO consumer and SDRAM client all live
    // in this single domain (the arbiter qualification is in the scanout)
    input  wire        clk_63,
    input  wire        rst_63,
    // command side (gfx_command_fifo consumer, same 63 MHz domain)
    input  wire        cmd_start,
    input  wire [7:0]  cmd_op,
    input  wire [23:0] cmd_hdr,       // header payload = param bytes 0..2
    input  wire        cmd_word_v,
    input  wire [39:0] cmd_word,      // word[39:32] = earliest byte
    input  wire        cmd_end,       // 1-cycle strobe: last STREAM word
    output wire        cmd_hold,
    output wire        engine_busy,
    output reg         engine_err,
    input  wire        err_clr,       // 47h bit1 edge (from the command FIFO)
    // sdram client (through the scanout's arbiter, same 63 MHz domain)
    output reg         e_req,
    output reg         e_wr,          // 1 = write, 0 = read
    output reg  [22:0] e_addr,
    output reg  [31:0] e_din32,
    output reg  [3:0]  e_dqm,         // active-low lane mask, 0000 = all 4
    input  wire        e_ack,         // arbiter accepted the op this cycle
    input  wire        e_ready,       // read data pulse (data_ready)
    input  wire [31:0] e_rdata,
    // page plumbing
    input  wire        draw_page      // hidden page bit (= ~page_fill)
);

    // opcodes (mirrors hw.inc; 00-02 live in gfx_command_fifo)
    localparam [7:0] OP_CLEAR  = 8'h03;
    localparam [7:0] OP_FILL   = 8'h04;
    localparam [7:0] OP_LINE   = 8'h05;
    localparam [7:0] OP_BLIT   = 8'h06;
    localparam [7:0] OP_BLIT_T = 8'h07;
    localparam [7:0] OP_SPRITE = 8'h12;
    localparam [7:0] OP_SCROLL = 8'h13;
    localparam [7:0] OP_STREAM = 8'h08;
    localparam [7:0] OP_CHAR   = 8'h09;
    localparam [7:0] OP_TEXT   = 8'h0a;
    localparam [7:0] OP_CJK    = 8'h0E;   // CJK 16x16 glyph from SDRAM font
    localparam [7:0] OP_FONT   = 8'h0F;   // FONT_LOAD: STREAM into font region
    localparam [7:0] OP_CJKT   = 8'h10;   // CJK_TEXT: run of 16x16 glyphs
    localparam [7:0] OP_RAY    = 8'h20;
    localparam [7:0] OP_RAYCLR = 8'h24;
    localparam [7:0] OP_VOXSET = 8'h25;
    localparam [7:0] OP_VOX    = 8'h26;
    localparam [7:0] OP_TRI    = 8'h27;
    localparam [7:0] OP_MESH   = 8'h2b;
    localparam [7:0] OP_TILE0  = 8'h2c, OP_TILE1 = 8'h2d;
    localparam [7:0] OP_TEXTRI = 8'h28, OP_TEXEL = 8'h29, OP_MIRROR = 8'h2a;
    localparam [7:0] OP_COPYFB = 8'h0B;   // Stage 18: framebuffer region copy
    localparam [7:0] OP_AFILL  = 8'h0C;   // Stage 19: alpha-blended fill
    localparam [7:0] OP_RECT   = 8'h0D;   // Stage 20: rectangle outline (1px)
    localparam [7:0] OP_RAY2   = 8'h21;   // Stage 22: 320x240 2x2 ray column
    localparam [7:0] OP_RAY3D  = 8'h22;   // Stage 25: hardware raycast frame
    localparam [7:0] OP_RAYH   = 8'h23;   // Half-res 4-column-packed ray group

    // executor modes
    localparam [3:0] M_CLEAR  = 4'd0;
    localparam [3:0] M_FILL   = 4'd1;
    localparam [3:0] M_LINE   = 4'd2;
    localparam [3:0] M_BLIT   = 4'd3;
    localparam [3:0] M_STREAM = 4'd4;
    localparam [3:0] M_CHAR   = 4'd5;
    localparam [3:0] M_TEXT   = 4'd6;
    localparam [3:0] M_RAY    = 4'd7;
    localparam [3:0] M_RAYCLR = 4'd8;
    localparam [3:0] M_AFILL  = 4'd9;
    localparam [3:0] M_RAY2   = 4'd10;
    localparam [3:0] M_RAYH   = 4'd11;   // RAYH: 4 adjacent columns packed/word
    localparam [3:0] M_VOX    = 4'd13;
    localparam [3:0] M_TRI    = 4'd14;
    localparam [3:0] M_CJK    = 4'd12;   // CJK: 16x16 glyph blitted from SDRAM font
                                         // (CJK_CHAR cj_run=0, CJK_TEXT cj_run=1)

    // states
    localparam [3:0] S_IDLE   = 4'd0;   // collecting params (run_busy=0)
    localparam [3:0] S_READY  = 4'd1;   // STREAM/TEXT: accepting next data word
    localparam [3:0] S_ISSUE  = 4'd2;   // e_req asserted, waiting e_ack
    localparam [3:0] S_ADV    = 4'd3;   // apply advance, decide next op
    localparam [3:0] S_RWAIT  = 4'd4;   // BLIT src read in flight
    localparam [3:0] S_RLATCH = 4'd5;   // latch read data, compute lane mask
    localparam [3:0] S_FONT   = 4'd6;   // CHAR/TEXT: glyph row fetch (2-cycle ROM)
    localparam [3:0] S_RAYCHK = 4'd7;   // RAY: registered depth-read settle + compare
    localparam [3:0] S_CPREP  = 4'd8;   // COPYFB: compute clip (pipeline stage 1)
    localparam [3:0] S_CPLOAD = 4'd9;   // COPYFB: load BLIT regs (pipeline stage 2)
    localparam [3:0] S_CPREP2 = 4'd10;  // COPYFB: compute words/row (stage 1b)
    localparam [3:0] S_R3NEXT = 4'd11;  // RAY3D: start next column
    localparam [3:0] S_R3WAIT = 4'd12;  // RAY3D: wait raycast_col
    localparam [3:0] S_RHROW  = 4'd13;  // RAYH: paint one source row of a 4-col group
    localparam [3:0] S_RHPREP = 4'd14;  // RAYH: latch params, compute fb_off next cycle
    localparam [3:0] S_VOX    = 4'd15;  // wait for next pair of 2x2 tiles

    function [4:0] total_bytes(input [7:0] op);
        case (op)
            OP_CLEAR:  total_bytes = 5'd1;
            OP_FILL:   total_bytes = 5'd9;
            OP_LINE:   total_bytes = 5'd9;
            OP_BLIT:   total_bytes = 5'd11;
            OP_BLIT_T: total_bytes = 5'd12;
            OP_SPRITE: total_bytes = 5'd13;
            OP_SCROLL: total_bytes = 5'd3;
            OP_STREAM: total_bytes = 5'd3;
            OP_CHAR:   total_bytes = 5'd6;
            OP_TEXT:   total_bytes = 5'd8;
            OP_CJK:    total_bytes = 5'd7;   // x,y,idx u16le + color u8
            OP_FONT:   total_bytes = 5'd3;   // dst offset in header (STREAM-like)
            OP_CJKT:   total_bytes = 5'd8;   // launch after header+word1
            OP_RAY:    total_bytes = 5'd8;
            OP_RAYCLR: total_bytes = 5'd1;
            OP_VOXSET: total_bytes = 5'd3;
            OP_VOX:    total_bytes = 5'd13;
            OP_TRI, OP_TEXTRI, OP_MIRROR, OP_MESH, OP_TILE0, OP_TILE1: total_bytes = 5'd13;
            OP_TEXEL: total_bytes = 5'd3;
            OP_COPYFB: total_bytes = 5'd13;
            OP_AFILL:  total_bytes = 5'd10;
            OP_RECT:   total_bytes = 5'd9;
            OP_RAY2:   total_bytes = 5'd7;
            OP_RAY3D:  total_bytes = 5'd12;
            OP_RAYH:   total_bytes = 5'd13;
            default:   total_bytes = 5'd0;
        endcase
    endfunction

    function [18:0] rowbase(input [9:0] r);     // r * FB_W, fits 19 bits
        rowbase = r * FB_W;
    endfunction

    function [3:0] lane_dqm(input [1:0] b);     // active-low, one lane
        case (b)
            2'd0:    lane_dqm = 4'b1110;
            2'd1:    lane_dqm = 4'b1101;
            2'd2:    lane_dqm = 4'b1011;
            default: lane_dqm = 4'b0111;
        endcase
    endfunction

    // ------------------------------------------------------------------
    // Decoded parameter fields.  pbuf is the little-endian byte stream:
    // bytes 0..2 from the header payload, then 5 bytes per payload word.
    // ------------------------------------------------------------------
    reg  [7:0] pbuf [0:15];
    reg  [4:0] pcnt;
    reg        pdone;
    reg  [7:0] op_r;

    reg [3:0]  state, mode;
    localparam HAS_VOX = ENABLE_VOXEL && FB_W == 640 && FB_H == 480;
    wire vox_valid;
    wire [15:0] vox_colors;
    reg [15:0] vox_pair;
    wire vox_bad = pbuf[1] >= 8 || pbuf[2] >= 8;
    reg [18:0] vox_base;
    reg vox_row;
    reg [7:0] vox_col;
    generate if (HAS_VOX) begin : voxel_enabled
        voxel_frame vox (
            .clk(clk_63), .reset(rst_63),
            .we(pdone && op_r == OP_VOXSET && !vox_bad),
            .addr({pbuf[1][2:0],pbuf[0]}), .material(pbuf[2][2:0]),
            .start(pdone && op_r == OP_VOX),
            .px({pbuf[1][3:0],pbuf[0]}), .py({pbuf[3][3:0],pbuf[2]}), .pz(pbuf[4][6:0]),
            .fx(pbuf[5]), .fy(pbuf[6]), .fz(pbuf[7]), .rx(pbuf[8]), .ry(pbuf[9]),
            .ux(pbuf[10]), .uy(pbuf[11]), .uz(pbuf[12]),
            .take(state == S_VOX), .valid(vox_valid), .colors(vox_colors)
        );
    end else begin : voxel_disabled
        assign vox_valid = 1'b0;
        assign vox_colors = 16'd0;
    end endgenerate

    wire [15:0] dec_a  = {pbuf[1],  pbuf[0]};             // x / x0 / dx
    wire [15:0] dec_b  = {pbuf[3],  pbuf[2]};             // y / y0 / dy
    wire [15:0] dec_c  = {pbuf[5],  pbuf[4]};             // w / x1 / w
    wire [15:0] dec_d  = {pbuf[7],  pbuf[6]};             // h / y1 / h
    wire [23:0] dec_e  = {pbuf[10], pbuf[9],  pbuf[8]};   // BLIT src_off
    wire [23:0] dec_s  = {pbuf[2],  pbuf[1],  pbuf[0]};   // STREAM dst_off
    wire [15:0] dec_f  = {pbuf[9],  pbuf[8]};             // COPYFB sx
    wire [15:0] dec_g  = {pbuf[11], pbuf[10]};            // COPYFB sy
    wire [7:0]  dec_h  = pbuf[12];                        // COPYFB flags
    wire tri_bad = dec_a>640 || dec_b>480 || dec_c>640 || dec_d>480 ||
                   dec_f>640 || dec_g>480;
    wire tri_valid,tri_done;
    wire [18:0] tri_offset;
    wire [3:0] tri_mask;
    reg [3:0] tri_dqm;
    wire [31:0] tri_pixels;
    reg [31:0] tri_word;
    wire keyed_tile = op_r==OP_TILE0 || op_r==OP_TILE1;
    wire tri_op = op_r==OP_TRI || op_r==OP_TEXTRI || op_r==OP_MIRROR || keyed_tile;
    wire mesh_busy,mesh_fire;
    wire [23:0] mesh_depths;
    wire [31:0] tri_z;
    reg [31:0] z_word;
    reg z_store,z_clear;
    wire [3:0] z_reject;
    reg [31:0] bl_a, bl_b;   // BLIT staging window, also depth read latch
    genvar lane_z;
    generate for(lane_z=0;lane_z<4;lane_z=lane_z+1) begin : z_compare
        assign z_reject[lane_z]=z_word[lane_z*8+:8]<=bl_a[lane_z*8+:8];
    end endgenerate
    wire [59:0] mesh_coords;
    wire [7:0] mesh_color;
    mesh geometry(
        .clk(clk_63),.reset(rst_63),.start(pdone && op_r==OP_MESH),
        .args({dec_h,dec_g,dec_f,dec_d,dec_c,dec_b,dec_a}),
        .tri_done(tri_done),.busy(mesh_busy),.fire(mesh_fire),
        .coords(mesh_coords),.depths(mesh_depths),.color(mesh_color));
    wire [59:0] vertices=mesh_busy ? mesh_coords :
        {dec_a[9:0],dec_b[9:0],dec_c[9:0],dec_d[9:0],dec_f[9:0],dec_g[9:0]};
    triangle raster(
        .clk(clk_63),.reset(rst_63),.start(mesh_fire || (pdone && tri_op && !tri_bad)),
        .textured(op_r==OP_TEXTRI || op_r==OP_MIRROR || keyed_tile),
        .keyed(keyed_tile),.mirror(op_r==OP_MIRROR || op_r==OP_TILE1),
        .color(mesh_busy ? mesh_color : dec_h),
        .tex_we(pdone && op_r==OP_TEXEL),.tex_addr(pbuf[0]),.tex_data(pbuf[1]),
        .pixels(tri_pixels),
        .depths(mesh_depths),.zword(tri_z),
        .x0(vertices[59:50]),.y0(vertices[49:40]),.x1(vertices[39:30]),.y1(vertices[29:20]),
        .x2(vertices[19:10]),.y2(vertices[9:0]),
        .take(state==S_READY && mode==M_TRI),.valid(tri_valid),.done(tri_done),
        .offset(tri_offset),.mask(tri_mask));
    wire [15:0] dxw    = (dec_c > dec_a) ? (dec_c - dec_a) : (dec_a - dec_c);
    wire [15:0] dyw    = (dec_d > dec_b) ? (dec_d - dec_b) : (dec_b - dec_d);
    wire [10:0] ac_sum = {1'b0, dec_a[9:0]} + {1'b0, dec_c[9:0]};
    wire [10:0] bd_sum = {1'b0, dec_b[9:0]} + {1'b0, dec_d[9:0]};

    // Geometry validation at launch.  Rejected commands set engine_err and
    // draw nothing.  x,y,w,h are full 16-bit checks first (a garbage high
    // byte would otherwise truncate away in the 10-bit sums).
    // These operations all have a second payload word. The first eight
    // bytes are stable when it arrives: register the geometry check before
    // launch to keep the carry chains out of the executor's enable paths.
    reg bounds_bad;
    always @(posedge clk_63)
        bounds_bad <= (dec_a > FB_W[15:0])  || (dec_c > FB_W[15:0]) ||
                      (dec_b > FB_H[15:0])  || (dec_d > FB_H[15:0]) ||
                      (dec_c == 16'd0)   || (dec_d == 16'd0)  ||
                      (ac_sum > 11'd640) || (bd_sum > 11'd480);
    wire fill_bad = bounds_bad;   // Stage 16: FILL takes any integer x/w now
    wire line_bad = (dec_a > (FB_W[15:0]-16'd1)) || (dec_b > (FB_H[15:0]-16'd1)) ||
                    (dec_c > 16'd639) || (dec_d > 16'd479);
    // BLIT/BLIT_T (Stage G14): dx and w take any integer ??only the screen
    // bounds and the 4-aligned staging source remain.  dx + w <= 640 still
    // holds, so every sprite row fits on screen.
    // SPRITE accepts byte offsets and preserves the original row pitch
    // when the host intersects the sprite with a viewport.
    wire [9:0] pitch = {pbuf[10][5:4],pbuf[12]};
    wire blit_bad = bounds_bad || ((op_r == OP_SPRITE) ?
        (|dec_e[23:22] || pitch < dec_c[9:0]) :
        (dec_e[23:20] != 4'd0 || dec_e[1:0] != 2'b00));
    // destination words per BLIT row: ceil((s + w)/4), s = dx & 3
    wire [11:0] bl_nw = {2'b00, dec_a[1:0]} + {2'b00, dec_c[9:0]} + 12'd3;

    // CHAR/TEXT launch validation: x 4-aligned with the right word on-screen
    // (x <= 632), glyph bottom on-screen (y <= 464; 16 rows).  TEXT also
    // bounds the whole run: x + 8*count <= 640 (12-bit sum; count is u8, so
    // an absurd count simply rejects the command).
    wire ch_xbad = (dec_a > 16'd632) || (dec_a[1:0] != 2'b00);
    wire ch_ybad = (dec_b > 16'd464);
    wire [11:0] t_span = {2'b00, dec_a[9:0]} + {pbuf[5], 3'b000};
    wire text_bad = ch_xbad || ch_ybad || (t_span > 12'd640);

    // CJK_CHAR launch validation: 16px wide so x must be 4-aligned and
    // x <= 624 (x+16 <= 640); y <= 464 (16 rows); glyph index <= 8835
    // (GB2312 94x94 grid).  idx*32 addresses a 32-byte slot in the SDRAM
    // font at FONT_BASE 0x200000.
    wire cjk_bad = (dec_a[1:0] != 2'b00) || (dec_a > 16'd624) ||
                   (dec_b > 16'd464) || (dec_c > 16'd8835);

    // CJK_TEXT: count glyphs at 16px each; span x + 16*count <= 640.
    wire [12:0] cjkt_span = {3'b000, dec_a[9:0]} + {1'b0, pbuf[5], 4'b0000};
    wire cjkt_bad = (dec_a[1:0] != 2'b00) || (dec_a > 16'd624) ||
                    (dec_b > 16'd464) || (cjkt_span > 13'd640);

    // COPYFB clip: dest and source rectangles both clipped to the screen;
    // resulting w/h = min(w, 640-dx, 640-sx) / min(h, 480-dy, 480-sy).
    // Since dx/dy/sx/sy are unsigned, left clipping is already excluded.
    wire [15:0] cw_dst = (dec_a >= 16'd640) ? 16'd0 :
                         (((16'd640 - dec_a) < dec_c) ? (16'd640 - dec_a) : dec_c);
    wire [15:0] cw_src = (dec_f >= 16'd640) ? 16'd0 :
                         (((16'd640 - dec_f) < dec_c) ? (16'd640 - dec_f) : dec_c);
    wire [15:0] cw_cp  = (cw_dst < cw_src) ? cw_dst : cw_src;
    wire [15:0] ch_dst = (dec_b >= 16'd480) ? 16'd0 :
                         (((16'd480 - dec_b) < dec_d) ? (16'd480 - dec_b) : dec_d);
    wire [15:0] ch_src = (dec_g >= 16'd480) ? 16'd0 :
                         (((16'd480 - dec_g) < dec_d) ? (16'd480 - dec_g) : dec_d);
    wire [15:0] ch_cp  = (ch_dst < ch_src) ? ch_dst : ch_src;
    wire [8:0]  c_nw   = ({1'b0, dec_a[1:0]} + {1'b0, cw_cp[9:0]} + 11'd3) >> 2;

    // executor registers (declared before the wires that reference them,
    // so plain-Verilog simulators can elaborate the forward references)
    reg        run_busy;
    reg        trans;        // BLIT_T transparent mode
    reg [7:0]  op_color;     // CLEAR / FILL / LINE color
    reg [7:0]  af_color;     // Independent of the raycaster colour mux.
    reg [7:0]  op_alpha;     // Stage 19 alpha fill: alpha 0..255
    reg [8:0]  op_inv;       // 256 - alpha
    reg [18:0] fb_off;       // CLEAR / FILL current page offset
    reg [16:0] clr_left;     // CLEAR words remaining
    reg [9:0]  f_x;          // FILL word-base x (= x & ~3)
    reg [9:0]  f_row;        // FILL current row
    reg [8:0]  f_w4, f_xw;   // (RAY) words per row / left in row
    reg [9:0]  f_hleft;      // FILL rows remaining
    reg [8:0]  f_nw, f_k;    // FILL words per row / current word index
    reg [1:0]  f_s;          // FILL dst x phase (= x & 3)
    reg [9:0]  f_w;          // FILL width in pixels
    // Stage 20 RECT outline (drawn as 4 LINE segments)
    reg [9:0]  rect_x, rect_y, rect_w, rect_h;
    reg [1:0]  rect_phase;
    reg        rect_on;
    wire [15:0] rect_x2 = {6'd0, rect_x} + {6'd0, rect_w} - 16'd1;
    wire [15:0] rect_y2 = {6'd0, rect_y} + {6'd0, rect_h} - 16'd1;

    // FILL per-word lane mask (active-low DQM).  Word k covers bytes
    // 4k..4k+3 relative to the word base; lane L is byte 4k+L, i.e. pixel
    // j = 4k + L - s.  Valid iff 0 <= j < w (12-bit wrap rejects negatives).
    wire [11:0] f_j0  = {1'b0, f_k, 2'b00} - {10'd0, f_s};
    wire [3:0]  f_vld = {(f_j0 + 12'd3 < {2'b00, f_w}),
                         (f_j0 + 12'd2 < {2'b00, f_w}),
                         (f_j0 + 12'd1 < {2'b00, f_w}),
                         (f_j0        < {2'b00, f_w})};
    wire [3:0]  f_dqm = ~f_vld;
    reg [15:0] line_x, line_y, line_x1, line_y1;
    reg [15:0] line_dx, line_dy;
    reg        line_sx, line_sy;      // 1 = step +1
    reg signed [16:0] line_err;
    reg [7:0]  ray_depth [0:319];   // 320x8 depth buffer, inferred BSRAM
    reg [8:0]  ray_idx;
    reg [9:0]  ray_x;
    reg [9:0]  ray_y;
    reg [9:0]  ray_h;
    reg [7:0]  ray_depth_in;        // write data
    reg [8:0]  ray_addr;            // BSRAM read + write address
    reg [7:0]  ray_depth_rd;        // registered BSRAM read data
    reg        ray_we;              // BSRAM write enable (one-cycle strobe)
    reg        ray_wait;            // 1 = registered read settling after launch
    reg [7:0]  ray_dep_q;          // depth value for the pending compare
    reg        ray_is2;            // 1 = RAY2 (2x2, 320 cols)
    reg [3:0]  ray2_mask;          // 2-lane DQM mask for RAY2 column
    // ---- RAYH: 4 adjacent columns packed into one 32-bit word ----
    reg [7:0]  rh_t0, rh_t1, rh_t2, rh_t3;
    reg [7:0]  rh_b0, rh_b1, rh_b2, rh_b3;
    reg [7:0]  rh_c0, rh_c1, rh_c2, rh_c3;
    reg [8:0]  rh_y, rh_ymax;
    reg [6:0]  rh_gw;              // group word index 0..(FB_W/4-1)
    wire [9:0] rh_yy = {1'b0, rh_y};
    wire v0 = (rh_yy >= {2'b00, rh_t0}) && (rh_yy <= {2'b00, rh_b0});
    wire v1 = (rh_yy >= {2'b00, rh_t1}) && (rh_yy <= {2'b00, rh_b1});
    wire v2 = (rh_yy >= {2'b00, rh_t2}) && (rh_yy <= {2'b00, rh_b2});
    wire v3 = (rh_yy >= {2'b00, rh_t3}) && (rh_yy <= {2'b00, rh_b3});
    wire [31:0] rh_word = { v3 ? rh_c3 : 8'h00, v2 ? rh_c2 : 8'h00,
                            v1 ? rh_c1 : 8'h00, v0 ? rh_c0 : 8'h00 };
    wire [3:0]  rh_dqm  = {~v3, ~v2, ~v1, ~v0};   // active-low: 0 = write
    // group ymin / ymax computed at launch from pbuf bytes
    wire [7:0]  rh_min2a = (pbuf[1] < pbuf[4]) ? pbuf[1] : pbuf[4];
    wire [7:0]  rh_min2b = (pbuf[7] < pbuf[10]) ? pbuf[7] : pbuf[10];
    wire [7:0]  rh_yminw = (rh_min2a < rh_min2b) ? rh_min2a : rh_min2b;
    wire [7:0]  rh_max2a = (pbuf[2] > pbuf[5]) ? pbuf[2] : pbuf[5];
    wire [7:0]  rh_max2b = (pbuf[8] > pbuf[11]) ? pbuf[8] : pbuf[11];
    wire [7:0]  rh_ymaxw = (rh_max2a > rh_max2b) ? rh_max2a : rh_max2b;
    // ---- RAY3D (hardware raycast) ----
    reg        r3_active;
    reg [8:0]  r3_col;
    reg        r3_start;
    wire        r3_done, r3_valid, r3_side;
    wire [7:0]  r3_hh;
    wire [15:0] r3_bot, r3_lh, r3_perp;
    wire [9:0]  r3_maddr;
    reg  [7:0]  r3_mdata;
    wire signed [15:0] p_px2  = {pbuf[1], pbuf[0]};
    wire signed [15:0] p_py2  = {pbuf[3], pbuf[2]};
    wire signed [15:0] p_dx2  = {pbuf[5], pbuf[4]};
    wire signed [15:0] p_dy2  = {pbuf[7], pbuf[6]};
    wire signed [15:0] p_plx2 = {pbuf[9], pbuf[8]};
    wire signed [15:0] p_ply2 = {pbuf[11], pbuf[10]};
    reg  signed [15:0] camx_r;

    // Voxel height map as a pure combinational function (no BSRAM, so it is
    // always valid on hardware -- an initialised reg array would be inferred
    // as BSRAM with no power-up content and read back all-zero).
    function [7:0] mh(input [4:0] mx, input [4:0] my);
        integer ddx, ddy, rr;
        begin
            ddx = mx - 16; ddy = my - 16; rr = ddx*ddx + ddy*ddy;
            if (mx == 0 || my == 0 || mx == 31 || my == 31) mh = 8'd2;
            else if (rr <= 70)                                mh = 8'd0;   // big courtyard
            else                                              mh = 8'd1 + ((mx*3 + my*5) % 3); // 1..3
        end
    endfunction
    always @(posedge clk_63) r3_mdata <= mh(r3_maddr[4:0], r3_maddr[9:5]);

    wire [15:0] r3_top = (r3_bot > r3_lh) ? (r3_bot - r3_lh) : 16'd0;
    wire [7:0]  r3_topc = (r3_top > 16'd239) ? 8'd239 : r3_top[7:0];
    wire [7:0]  r3_botc = (r3_bot > 16'd239) ? 8'd239 : r3_bot[7:0];
    wire [9:0]  r3_hspan = (r3_botc >= r3_topc) ? ({2'b00, r3_botc} - {2'b00, r3_topc} + 10'd1) : 10'd0;
    // block colour by height (grass / stone / wood / dark stone), shaded by side
    reg [7:0] r3_colr;
    always @* begin
        case (r3_hh)
            8'd1:    r3_colr = r3_side ? 8'h08 : 8'h1C;   // grass green
            8'd2:    r3_colr = r3_side ? 8'h40 : 8'h92;   // stone grey
            8'd3:    r3_colr = r3_side ? 8'h20 : 8'h64;   // wood brown
            default: r3_colr = r3_side ? 8'h00 : 8'h40;   // dark stone
        endcase
    end

    reg [7:0] r3_pt, r3_pb;     // previous column top/bottom for edge detect
    reg       r3_pv;
    wire [7:0] r3_dtop = (r3_topc > r3_pt) ? (r3_topc - r3_pt) : (r3_pt - r3_topc);
    wire [7:0] r3_dbot = (r3_botc > r3_pb) ? (r3_botc - r3_pb) : (r3_pb - r3_botc);
    wire       r3_edge = r3_pv && ((r3_dtop > 8'd1) || (r3_dbot > 8'd1));

    raycast_col u_ray (
        .clk(clk_63), .rst(rst_63), .start(r3_start),
        .px(p_px2), .py(p_py2), .dx(p_dx2), .dy(p_dy2), .plx(p_plx2), .ply(p_ply2),
        .camx(camx_r),
        .maddr(r3_maddr), .mdata(r3_mdata),
        .busy(), .done(r3_done), .valid(r3_valid), .hit_h(r3_hh), .side(r3_side),
        .bottom(r3_bot), .lineh(r3_lh), .perp_o(r3_perp)
    );

    // Bresenham step conditions against the latched error term.
    wire signed [16:0] line_e2  = {line_err[15:0], 1'b0};
    wire signed [16:0] line_dys = $signed({1'b0, line_dy});
    wire signed [16:0] line_dxs = $signed({1'b0, line_dx});
    wire step_x = (line_e2 > -line_dys);
    wire step_y = (line_e2 < line_dxs);

    // LINE pixel offset = row*640 + x, combinational from the live x/y
    // registers (FILL/CLEAR keep fb_off, BLIT keeps bl_dst).
    wire [18:0] line_off = rowbase(line_y[9:0]) + line_x[9:0];
    wire [7:0] ray_col = pbuf[0];
    wire [7:0] ray_top = pbuf[1];
    wire [7:0] ray_bottom = pbuf[2];
    wire ray_bad = (ray_col >= 8'd160) || (ray_top >= 8'd120) ||
                   (ray_bottom >= 8'd120) || (ray_bottom < ray_top) ||
                   (pbuf[4] == 8'd0);
    wire [7:0] ray_h8 = ray_bottom - ray_top + 8'd1;
    // RAY2 (320x240, 2x2 expansion): params pbuf[0..1]=col u16le,
    // pbuf[2]=top, pbuf[3]=bottom, pbuf[4]=color, pbuf[5]=depth, pbuf[6]=flags
    wire [8:0] ray2_col = {pbuf[1], pbuf[0]};
    wire [7:0] ray2_top = pbuf[2];
    wire [7:0] ray2_bot = pbuf[3];
    wire       ray2_bad = (ray2_col >= 9'd320) || (ray2_top >= 8'd240) ||
                          (ray2_bot >= 8'd240) || (ray2_bot < ray2_top) ||
                          (pbuf[5] == 8'd0);
    wire [7:0] ray2_h8  = ray2_bot - ray2_top + 8'd1;

    // ray_depth BSRAM: a registered read port and a registered write port on
    // the same 160x8 array.  The previous register-array form put a 160:1
    // read mux and a 160-way write decode on the pbuf[0] path (~1280 FFs) and
    // missed the 63 MHz period by ~0.97 ns (Stage 15 timing closure).  A
    // RAY_COLUMN now drives ray_addr one cycle ahead and compares in
    // S_RAYCHK; RAY_CLEAR streams 0xFF through the write port.
    always @(posedge clk_63) ray_depth_rd <= ray_depth[ray_addr];
    always @(posedge clk_63) if (ray_we) ray_depth[ray_addr] <= ray_depth_in;

    // Power-up depth = 255 ("empty"); a driver still issues RAY_CLEAR first.
    integer ray_init_i;
    initial begin
        for (ray_init_i = 0; ray_init_i < 320; ray_init_i = ray_init_i + 1)
            ray_depth[ray_init_i] = 8'hff;
    end

    // CHAR/TEXT pixel offset: glyph row ch_y+ch_r (both validated), left
    // word at ch_x, right word at ch_x+4.  Combinational from live regs
    // like line_off, so the e_hold re-evaluation reproduces the op.
    // (CHAR/TEXT registers declared with the executor block above so the
    // references below stay before-declaration for plain simulators.)
    reg [7:0]  ch_code;      // current char code (font ROM address)
    reg [3:0]  ch_r;         // font row 0..15
    reg [7:0]  ch_bits;      // latched font row byte (bit 7 = leftmost)
    reg [9:0]  ch_x;         // current glyph left x (word aligned)
    reg [9:0]  ch_y;         // glyph top y (constant per command)
    reg [1:0]  ch_wait;      // font ROM pipeline wait (2-cycle read)
    reg        ch_ph;        // 0 = left half-row word, 1 = right
    reg [7:0]  t_left;       // TEXT: chars not yet queued
    reg [2:0]  t_pen;        // TEXT: chars pending in t_q (top = next)
    reg [39:0] t_q;          // TEXT: up to 5 queued chars, consumed from [39:32]
    wire [9:0]  ch_roww  = ch_y + {6'b0, ch_r};
    wire [18:0] ch_wbase = rowbase(ch_roww) + {9'b0, ch_x};
    wire [18:0] ch_woff  = ch_wbase + {16'b0, ch_ph, 2'b00};

    // ---- CJK 16x16 glyph path (CJK_CHAR 0x0E) --------------------------
    // The glyph bitmap lives in SDRAM at FONT_BASE 0x200000: 8836-slot
    // 94x94 GB2312 grid, 32 bytes/glyph (16 rows x 2 bytes big-endian,
    // bit15 = leftmost).  A glyph is 8 font words (2 rows each).  For each
    // row the engine writes four 32-bit framebuffer words (4 px each) with
    // a per-4-pixel DQM lane mask, so set bits paint op_color and clear
    // bits leave the destination pixel (transparent background).  x is
    // 4-aligned so the 16 px never straddle a word.
    reg  [9:0]  cj_x;         // glyph left x (constant)
    reg  [9:0]  cj_y;         // glyph top y (constant)
    reg  [15:0] cj_idx;       // GB2312 grid index (font slot = idx*32)
    reg  [3:0]  cj_row;       // current pixel row 0..15
    reg  [1:0]  cj_w;         // current 4-pixel word within the row 0..3
    reg  [31:0] cj_rdata;     // latched font word (rows 2p, 2p+1)
    reg         cj_run;       // 1 = CJK_TEXT run (stream next index), 0 = CJK_CHAR
    wire [2:0]  cj_fw    = cj_row[3:1];                 // font word 0..7
    wire [15:0] cj_row16 = cj_row[0]
        ? {cj_rdata[23:16], cj_rdata[31:24]}            // odd row: bytes 2,3
        : {cj_rdata[7:0],   cj_rdata[15:8]};            // even row: bytes 0,1
    wire [3:0]  cj_nib   = (cj_row16 >> (4'd12 - {cj_w, 2'b00})) & 4'hF;
    wire [3:0]  cj_dqm   = {~cj_nib[0], ~cj_nib[1], ~cj_nib[2], ~cj_nib[3]};
    wire [18:0] cj_woff  = rowbase(cj_y + {6'd0, cj_row}) + {9'd0, cj_x}
                         + {16'd0, cj_w, 2'b00};
    wire [22:0] cj_faddr = 23'h200000 + ({{7{1'b0}}, cj_idx} << 5)
                         + {{18{1'b0}}, cj_fw, 2'b00};

    // SDRAM byte 0 (dout32[7:0]) is the leftmost pixel; ring words carry
    // the first-pushed byte in [39:32], so STREAM words byte-swap while
    // BLIT read/write pairs use the same lane order untouched.
    wire [31:0] word_swap = {cmd_word[15:8], cmd_word[23:16],
                             cmd_word[31:24], cmd_word[39:32]};

    // executor registers (run_busy..line_err declared above, before
    // line_e2/line_dxs/line_dys)
    reg [9:0]  b_dx;         // BLIT dst x (aligned word base, row restart)
    reg [18:0] bl_dst;       // BLIT dst word offset
    reg [19:0] bl_rsrc;      // BLIT staging row start (+= w per row)
    reg [8:0]  bl_k;         // BLIT dst word index within the row
    reg [9:0]  bl_w;         // BLIT source row stride (= w, or 640 for FB)
    reg [9:0]  bl_wv;        // BLIT validation width (dest pixels per row)
    reg        src_is_fb;    // 1 = source is framebuffer (COPYFB)
    reg        src_page;     // COPYFB source page
    reg [9:0]  cp_w, cp_h;   // COPYFB clipped w/h (pipeline stage 1)
    reg [8:0]  cp_nw;        // COPYFB dest words/row
    reg [1:0]  bl_s;         // BLIT dst phase (= dx & 3)
    reg [8:0]  bl_w4, bl_xw;
    reg [9:0]  bl_hleft, bl_row;
    reg [31:0] bl_word;
    reg        bl_ph;        // BLIT read phase: 0 = word A, 1 = word B
    reg [3:0]  bl_mask;
    reg [7:0]  b_key;
    reg        rd_ph;        // BLIT: 1 = reading the src word
    reg [19:0] s_off;        // STREAM write offset
    reg        font_dst;     // 1 = STREAM target is the SDRAM font region
    reg [31:0] s_din32;
    reg        end_seen;     // STREAM cmd_end received
    // (CHAR/TEXT glyph registers ch_code..t_q declared above with the
    // ch_woff wires they feed)

    // ------------------------------------------------------------------
    // BLIT (Stage G14) flat-stream addressing.  Dst word k of row r needs
    // staging bytes row_start + 4k - s .. +3, where row_start = src_off +
    // r*w and s = dx&3.  Those four bytes span staging words m0 = b0>>2
    // and m0+1 whenever b0 is not 4-aligned (always when s != 0, and for
    // every w%4!=0 row whose start is unaligned).  Every row shares the
    // same phase (640%4==0), so the (rsrc, k, s) triple alone determines
    // the word ??the datapath is stateless per destination word.
    // ------------------------------------------------------------------
    wire [19:0] bl_b0   = bl_rsrc + {7'd0, bl_k, 2'b00} - {18'd0, bl_s};
    wire        bl_needb = (bl_b0[1:0] != 2'b00);
    wire [19:0] bl_raddr = {bl_b0[19:2], 2'b00} + {17'd0, bl_ph, 2'b00};
    // rotate the 64-bit window so lane L = source byte b0+L (bl_a at the
    // low end: lane 0 of the window is staging byte 4*m0); the low 32 bits
    // are the assembled destination word
    wire [63:0] bl_win  = {bl_b, bl_a};
    wire [63:0] bl_shifted = bl_win >> {bl_b0[1:0], 3'd0};
    wire [31:0] bl_asm  = bl_shifted[31:0];
    // source pixel index j = 4k - s + L, 12-bit arithmetic: negatives wrap
    // to >= 4093 while w <= 640, so the single unsigned <w compare rejects
    // them; lane L enabled iff j < w (and != key for BLIT_T)
    wire [11:0] bl_j0   = {1'b0, bl_k, 2'b00} - {10'd0, bl_s};
    wire [3:0]  bl_vld  = {(bl_j0 + 12'd3 < {2'b00, bl_wv}),
                           (bl_j0 + 12'd2 < {2'b00, bl_wv}),
                           (bl_j0 + 12'd1 < {2'b00, bl_wv}),
                           (bl_j0        < {2'b00, bl_wv})};
    wire [3:0]  bl_neq  = {(bl_asm[31:24] != b_key), (bl_asm[23:16] != b_key),
                           (bl_asm[15:8]  != b_key), (bl_asm[7:0]   != b_key)};
    wire [3:0]  bl_en   = trans ? (bl_vld & bl_neq) : bl_vld;

    // Stage 19 alpha blend (per byte lane): out = (dst*(256-alpha) +
    // color*alpha) >> 8.  bl_a holds the destination word latched by the
    // read phase; af_color/op_alpha/op_inv are constant for the command.
    wire [15:0] af_ca = af_color * op_alpha;
    wire [16:0] af_t0 = ({9'd0, bl_a[7:0]}  * op_inv) + {1'b0, af_ca};
    wire [16:0] af_t1 = ({9'd0, bl_a[15:8]} * op_inv) + {1'b0, af_ca};
    wire [16:0] af_t2 = ({9'd0, bl_a[23:16]}* op_inv) + {1'b0, af_ca};
    wire [16:0] af_t3 = ({9'd0, bl_a[31:24]}* op_inv) + {1'b0, af_ca};
    wire [31:0] af_blend = {af_t3[15:8], af_t2[15:8],
                            af_t1[15:8], af_t0[15:8]};
    reg  [31:0] af_word;       // registered blend result (write data)

    // Stage 12: private glyph ROM for the 63 MHz domain.  Second instance
    // of the console font (never shared with the 126 MHz text stack ??the
    // plan's "refuse to share the single port" rule).  bold tied low; the
    // bold bank is expected to be constant-swept by synthesis.  pixel_ce
    // tied high: a stable (char_code, glyph_y) reads out 2 cycles later.
    wire [7:0] font_row;
    // Non-printable codes draw nothing: the ROM input is sanitized to the
    // (blank) space glyph so font_index can never under/overflow the array,
    // and the latch forces an all-blank row byte either way.
    wire ch_np = ~(((ch_code >= 8'h20) && (ch_code <= 8'h7E)) ||
                   ((ch_code >= 8'hB0) && (ch_code <= 8'hDF)));
    font_rom_8x16 u_font (
        .clk       (clk_63),
        .pixel_ce  (1'b1),
        .char_code (ch_np ? 8'h20 : ch_code),
        .bold      (1'b0),
        .glyph_y   (ch_r),
        .font_row  (font_row)
    );

    // Backpressure for the FIFO's payload-word pacing.  Two windows must
    // hold: (a) the engine busy anywhere but S_READY, and (b) the accept
    // cycle itself ??cmd_word_v high while the engine still shows S_READY,
    // but committed to leave at this edge.  Without (b) the FIFO's C_EXEC_F
    // (which samples cmd_hold one cycle ahead of the strobe) reads the
    // accept cycle as "parked" and fires the NEXT word, which lands on an
    // engine already in S_FONT ??the word is lost and a TEXT command with
    // >= 2 batches wedges in S_READY forever (found by RTL sim of the
    // GTEXT script; STREAM never hit it because the Z80 writer always
    // trailed the consumer, keeping the ring near-empty).
    assign cmd_hold    = cmd_word_v ||
                         (run_busy && ((mode == M_STREAM) || (mode == M_TEXT) ||
                                       (mode == M_CJK && cj_run))
                                  && (state != S_READY));
    assign engine_busy = run_busy;

    // ------------------------------------------------------------------
    // SDRAM op output mux.  Qualification (idle, no refresh, fill idle)
    // lives in the scanout's arbiter; the engine just sees e_ack.
    //
    // One-cycle output hold after e_ack: sdram_ctrl latches the read column
    // and the write data/lane mask at T_RCD, one cycle AFTER the accept
    // edge (the same deferred-advance contract the fill and pattern writers
    // already follow).  The executor registers are not touched until the
    // cycle after the hold, so re-evaluating the same mux reproduces the
    // accepted op exactly; e_req itself drops with the accept.
    // ------------------------------------------------------------------
    reg e_hold;
    always @(posedge clk_63) begin
        if (rst_63) e_hold <= 1'b0;
        else        e_hold <= (state == S_ISSUE) && e_ack;
    end

    always @* begin
        e_req   = 1'b0;
        e_wr    = 1'b0;
        e_addr  = 23'd0;
        e_din32 = 32'd0;
        e_dqm   = 4'b0000;
        if (state == S_ISSUE || e_hold) begin
            e_req = (state == S_ISSUE);
            if ((mode == M_BLIT && rd_ph) || (mode == M_AFILL && rd_ph) ||
                (mode == M_CJK && rd_ph)) begin
                e_wr   = 1'b0;                      // source / dest / font read
                if (mode == M_BLIT)
                    e_addr = src_is_fb
                           ? {3'b000, src_page, bl_raddr[18:0]}
                           : {2'b00, 1'b1, bl_raddr[19:0]};
                else if (mode == M_CJK)
                    e_addr = cj_faddr;              // SDRAM font read
                else
                    e_addr = {3'b000, draw_page, fb_off};
            end else begin
                e_wr = 1'b1;
                case (mode)
                    M_STREAM: begin
                        e_addr  = font_dst
                                ? (23'h200000 + {3'd0, s_off})
                                : {3'b000, 1'b1, s_off};
                        e_din32 = s_din32;
                        e_dqm   = 4'b0000;
                    end
                    M_BLIT: begin
                        e_addr  = {3'b000, draw_page, bl_dst};
                        e_din32 = bl_word;
                        e_dqm   = bl_mask;  // off-sprite (+key) lanes masked
                    end
                    M_LINE: begin
                        e_addr  = {3'b000, draw_page, line_off};
                        e_din32 = {4{op_color}};
                        e_dqm   = lane_dqm(line_x[1:0]);
                    end
                    M_CHAR, M_TEXT: begin
                        // glyph bit expansion through the lane mask: a set
                        // font bit writes the lane, a clear bit masks it
                        // (active-low DQM).  Bit 7 = leftmost pixel.
                        e_addr  = {3'b000, draw_page, ch_woff};
                        e_din32 = {4{op_color}};
                        e_dqm   = ch_ph ? {~ch_bits[0], ~ch_bits[1],
                                           ~ch_bits[2], ~ch_bits[3]}
                                        : {~ch_bits[4], ~ch_bits[5],
                                           ~ch_bits[6], ~ch_bits[7]};
                    end
                    M_CJK: begin
                        // 16x16 glyph row: four words, each carrying four
                        // pixels selected by the nibble's DQM lane mask.
                        e_addr  = {3'b000, draw_page, cj_woff};
                        e_din32 = {4{op_color}};
                        e_dqm   = cj_dqm;
                    end
                    M_CLEAR: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = {4{op_color}};
                        e_dqm   = 4'b0000;
                    end
                    M_FILL: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = {4{op_color}};
                        e_dqm   = f_dqm;          // edge lanes masked
                    end
                    M_AFILL: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = af_word;        // registered blend result
                        e_dqm   = f_dqm;
                    end
                    M_TRI: begin
                        e_wr = !rd_ph;
                        e_addr = (rd_ph || z_store) ? {4'he,fb_off} : {3'b000, draw_page, fb_off};
                        e_din32 = z_store ? z_word : tri_word;
                        e_dqm = tri_dqm;
                    end
                    M_VOX: begin
                        e_addr = {3'b000, draw_page, fb_off};
                        e_din32 = {{2{vox_pair[15:8]}},{2{vox_pair[7:0]}}};
                    end
                    M_RAY2: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = {4{op_color}};
                        e_dqm   = ray2_mask;      // 2 lanes of the word
                    end
                    M_RAYH: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = rh_word;
                        e_dqm   = rh_dqm;         // per-byte span mask
                    end
                    default: begin
                        e_addr  = {3'b000, draw_page, fb_off};
                        e_din32 = {4{op_color}};
                        e_dqm   = 4'b0000;
                    end
                endcase
            end
        end
    end

    // ------------------------------------------------------------------
    // Main FSM: param collection + launch (S_IDLE), then the executor.
    // ------------------------------------------------------------------
    always @(posedge clk_63) begin
        if (rst_63) begin
            pcnt       <= 5'd0;
            pdone      <= 1'b0;
            op_r       <= 8'd0;
            run_busy   <= 1'b0;
            mode       <= M_CLEAR;
            state      <= S_IDLE;
            trans      <= 1'b0;
            op_color   <= 8'd0;
            fb_off     <= 19'd0;
            clr_left   <= 17'd0;
            f_x        <= 10'd0;
            f_row      <= 10'd0;
            f_w4       <= 9'd0;
            f_xw       <= 9'd0;
            f_hleft    <= 10'd0;
            line_x     <= 16'd0;
            line_y     <= 16'd0;
            line_x1    <= 16'd0;
            line_y1    <= 16'd0;
            line_dx    <= 16'd0;
            line_dy    <= 16'd0;
            line_sx    <= 1'b0;
            line_sy    <= 1'b0;
            line_err   <= 17'sd0;
            b_dx       <= 10'd0;
            bl_dst     <= 19'd0;
            bl_rsrc    <= 20'd0;
            bl_k       <= 9'd0;
            bl_w       <= 10'd0;
            bl_wv      <= 10'd0;
            src_is_fb  <= 1'b0;
            src_page   <= 1'b0;
            rect_on    <= 1'b0;
            rect_phase <= 2'd0;
            cp_w       <= 10'd0;
            cp_h       <= 10'd0;
            cp_nw      <= 9'd0;
            af_word    <= 32'd0;
            bl_s       <= 2'd0;
            bl_w4      <= 9'd0;
            bl_xw      <= 9'd0;
            bl_hleft   <= 10'd0;
            bl_row     <= 10'd0;
            bl_word    <= 32'd0;
            bl_a       <= 32'd0;
            bl_b       <= 32'd0;
            bl_ph      <= 1'b0;
            bl_mask    <= 4'd0;
            b_key      <= 8'd0;
            rd_ph      <= 1'b0;
            z_store<=0; z_clear<=0;
            s_off      <= 20'd0;
            font_dst   <= 1'b0;
            s_din32    <= 32'd0;
            end_seen   <= 1'b0;
            ch_code    <= 8'd0;
            ch_r       <= 4'd0;
            ch_bits    <= 8'd0;
            ch_x       <= 10'd0;
            ch_y       <= 10'd0;
            ch_wait    <= 2'd0;
            ch_ph      <= 1'b0;
            t_left     <= 8'd0;
            t_pen      <= 3'd0;
            t_q        <= 40'd0;
            cj_x       <= 10'd0;
            cj_y       <= 10'd0;
            cj_idx     <= 16'd0;
            cj_row     <= 4'd0;
            cj_w       <= 2'd0;
            cj_rdata   <= 32'd0;
            cj_run     <= 1'b0;
            ray_idx    <= 8'd0;
            ray_x      <= 10'd0;
            ray_y      <= 10'd0;
            ray_h      <= 10'd0;
            ray_depth_in <= 8'd0;
            ray_addr     <= 9'd0;
            ray_we       <= 1'b0;
            ray_wait     <= 1'b0;
            ray_dep_q    <= 8'd0;
            ray_is2      <= 1'b0;
            ray2_mask    <= 4'b0000;
            rh_t0<=8'd0; rh_t1<=8'd0; rh_t2<=8'd0; rh_t3<=8'd0;
            rh_b0<=8'd0; rh_b1<=8'd0; rh_b2<=8'd0; rh_b3<=8'd0;
            rh_c0<=8'd0; rh_c1<=8'd0; rh_c2<=8'd0; rh_c3<=8'd0;
            rh_y<=9'd0; rh_ymax<=9'd0; rh_gw<=7'd0;
            r3_active    <= 1'b0;
            r3_col       <= 9'd0;
            r3_start     <= 1'b0;
            camx_r       <= 16'sd0;
            r3_pt        <= 8'd0;
            r3_pb        <= 8'd0;
            r3_pv        <= 1'b0;
            engine_err <= 1'b0;
        end else begin
            if (err_clr)
                engine_err <= 1'b0;
            if (cmd_end)
                end_seen <= 1'b1;
            ray_we <= 1'b0;     // one-cycle strobe default (RAY write port)

            if (state == S_IDLE) begin
                if (pdone) begin
                    // ---- launch: decode pbuf, validate, init executor ----
                    pdone    <= 1'b0;
                    end_seen <= 1'b0;
                    // rd_ph is BLIT-private ("a staging read is between
                    // issue and latch").  Clear it for every launch; the
                    // OP_BLIT arm below re-asserts it after this in the
                    // same block, so only BLIT ever enters S_ISSUE with
                    // rd_ph high.  Without this, a completed BLIT's S_ADV
                    // retire (which sets rd_ph for the NEXT word uncondi-
                    // tionally -- see the M_BLIT arm) leaked rd_ph=1 into
                    // the following non-BLIT command, whose first WRITE
                    // e_ack then misrouted to S_RWAIT (state <= rd_ph ?
                    // S_RWAIT : S_ADV) -- and writes never produce
                    // e_ready, so the engine wedged forever (found by the
                    // mario replay tb: first HUD TEXT after the world
                    // BLITs, retired frozen at 26).
                    rd_ph    <= 1'b0;
                    z_clear<=0; z_store<=0;
                    case (op_r)
                        OP_TEXEL: run_busy <= 1'b0;
                        OP_MESH: begin
                            mode<=M_TRI; state<=S_READY; run_busy<=1;
                            if(pbuf[0]==4) begin
                                z_clear<=1; z_store<=1; z_word<=0;
                                fb_off<=0; tri_dqm<=0; state<=S_ISSUE;
                            end else if(pbuf[0]>4) engine_err<=1;
                        end
                        OP_TRI, OP_TEXTRI, OP_MIRROR, OP_TILE0, OP_TILE1: begin
                            if(tri_bad) engine_err <= 1'b1;
                            else begin
                                run_busy <= 1;
                                mode <= M_TRI;
                                state <= S_READY;
                            end
                        end
                        OP_CLEAR: begin
                            run_busy <= 1'b1;
                            mode     <= M_CLEAR;
                            op_color <= pbuf[0];
                            clr_left <= (FB_W * FB_H) / 4;  // 32-bit words
                            fb_off   <= 19'd0;
                            state    <= S_ISSUE;
                        end
                        OP_FILL: begin
                            if (fill_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_FILL;
                                op_color <= pbuf[8];
                                f_x      <= {dec_a[9:2], 2'b00};   // word base
                                f_s      <= dec_a[1:0];
                                f_w      <= dec_c[9:0];
                                f_nw     <= ({1'b0, dec_a[1:0]} +
                                             {1'b0, dec_c[9:0]} + 11'd3) >> 2;
                                f_k      <= 9'd0;
                                f_row    <= dec_b[9:0];
                                f_hleft  <= dec_d[9:0];
                                fb_off   <= rowbase(dec_b[9:0]) + {dec_a[9:2], 2'b00};
                                state    <= S_ISSUE;
                            end
                        end
                        OP_LINE: begin
                            if (line_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_LINE;
                                op_color <= pbuf[8];
                                line_x   <= dec_a;
                                line_y   <= dec_b;
                                line_x1  <= dec_c;
                                line_y1  <= dec_d;
                                line_dx  <= dxw;
                                line_dy  <= dyw;
                                line_sx  <= (dec_c >= dec_a);
                                line_sy  <= (dec_d >= dec_b);
                                line_err <= $signed({1'b0, dxw})
                                          - $signed({1'b0, dyw});
                                state    <= S_ISSUE;
                            end
                        end
                        OP_SCROLL: begin
                            // Scanout captures the same command on cmd_start.
                            run_busy <= 1'b0;
                            if (pbuf[0] >= 160 || {pbuf[2][0],pbuf[1]} >= 480 || |pbuf[2][7:1])
                                engine_err <= 1'b1;
                        end
                        OP_BLIT, OP_BLIT_T, OP_SPRITE: begin
                            if (blit_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_BLIT;
                                trans    <= (op_r != OP_BLIT);
                                b_key    <= pbuf[11];
                                b_dx     <= {dec_a[9:2], 2'b00};   // word-aligned
                                bl_row   <= dec_b[9:0];
                                bl_w4    <= {1'b0, bl_nw[9:2]}; // dst words/row
                                bl_xw    <= {1'b0, bl_nw[9:2]};
                                bl_hleft <= dec_d[9:0];
                                bl_dst   <= rowbase(dec_b[9:0])
                                          + {dec_a[9:2], 2'b00};
                                bl_rsrc  <= dec_e[19:0];
                                bl_w     <= op_r == OP_SPRITE ? pitch : dec_c[9:0];
                                bl_wv    <= dec_c[9:0];
                                src_is_fb <= 1'b0;
                                bl_s     <= dec_a[1:0];
                                bl_k     <= 9'd0;
                                bl_ph    <= 1'b0;
                                rd_ph    <= 1'b1;
                                state    <= S_ISSUE;
                            end
                        end
                        OP_STREAM, OP_FONT: begin
                            if ((dec_s[23:20] != 4'd0) || (dec_s[1:0] != 2'b00)) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_STREAM;
                                font_dst <= (op_r == OP_FONT);
                                s_off    <= dec_s[19:0];
                                if (cmd_word_v) begin
                                    // first data word riding the launch
                                    // cycle (defensive; current consumer
                                    // timing delivers it one cycle later)
                                    s_din32 <= word_swap;
                                    state   <= S_ISSUE;
                                end else begin
                                    state <= S_READY;
                                end
                            end
                        end
                        OP_CHAR: begin
                            if (ch_xbad || ch_ybad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_CHAR;
                                op_color <= pbuf[5];
                                ch_code  <= pbuf[4];
                                ch_x     <= dec_a[9:0];
                                ch_y     <= dec_b[9:0];
                                ch_r     <= 4'd0;
                                ch_ph    <= 1'b0;
                                ch_wait  <= 2'd0;
                                state    <= S_FONT;
                            end
                        end
                        OP_TEXT: begin
                            if (text_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_TEXT;
                                op_color <= pbuf[4];
                                ch_x     <= dec_a[9:0];
                                ch_y     <= dec_b[9:0];
                                ch_r     <= 4'd0;
                                ch_ph    <= 1'b0;
                                ch_wait  <= 2'd0;
                                t_left   <= pbuf[5];
                                t_pen    <= 3'd0;
                                t_q      <= 40'd0;
                                if (cmd_word_v) begin
                                    // first char batch riding the launch
                                    // cycle (defensive; mirrors STREAM)
                                    t_q     <= {cmd_word[31:0], 8'h00};
                                    t_pen   <= (pbuf[5] > 8'd5)
                                             ? 3'd4 : (pbuf[5][2:0] - 3'd1);
                                    t_left  <= (pbuf[5] > 8'd5)
                                             ? (pbuf[5] - 8'd5) : 8'd0;
                                    ch_code <= cmd_word[39:32];
                                    state   <= S_FONT;
                                end else if (pbuf[5] == 8'd0) begin
                                    // zero-count TEXT: len=1, so word1 was
                                    // the last word and cmd_end never fires
                                    // for TEXT ??retire at once or S_READY
                                    // would wait forever.
                                    run_busy <= 1'b0;
                                    state    <= S_IDLE;
                                end else begin
                                    state <= S_READY;
                                end
                            end
                        end
                        OP_CJK: begin
                            if (cjk_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_CJK;
                                cj_run   <= 1'b0;      // single glyph
                                op_color <= pbuf[6];
                                cj_x     <= dec_a[9:0];
                                cj_y     <= dec_b[9:0];
                                cj_idx   <= dec_c;
                                cj_row   <= 4'd0;
                                cj_w     <= 2'd0;
                                cj_rdata <= 32'd0;
                                rd_ph    <= 1'b1;      // fetch font word 0 first
                                state    <= S_ISSUE;
                            end
                        end
                        OP_CJKT: begin
                            if (cjkt_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_CJK;
                                cj_run   <= 1'b1;      // glyph run
                                op_color <= pbuf[4];
                                cj_x     <= dec_a[9:0];
                                cj_y     <= dec_b[9:0];
                                if (pbuf[5] == 8'd0) begin
                                    run_busy <= 1'b0;      // count 0: no-op
                                    state    <= S_IDLE;
                                end else begin
                                    cj_idx   <= {pbuf[7], pbuf[6]};  // idx0
                                    cj_row   <= 4'd0;
                                    cj_w     <= 2'd0;
                                    cj_rdata <= 32'd0;
                                    t_left   <= pbuf[5] - 8'd1;      // remaining
                                    rd_ph    <= 1'b1;
                                    state    <= S_ISSUE;
                                end
                            end
                        end
                        OP_RAYCLR: begin
                            run_busy <= 1'b1;
                            mode     <= M_RAYCLR;
                            ray_idx  <= 8'd0;
                            state    <= S_ADV;
                        end
                        OP_RAY: begin
                            if (ray_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                ray_addr <= {1'b0, pbuf[0]};
                                ray_dep_q <= pbuf[4];
                                ray_is2  <= 1'b0;
                                ray_wait <= 1'b1;
                                state    <= S_RAYCHK;
                            end
                        end
                        OP_RAY2: begin
                            if (ray2_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy  <= 1'b1;
                                ray_addr  <= ray2_col;
                                ray_dep_q <= pbuf[5];
                                ray_is2   <= 1'b1;
                                ray_wait  <= 1'b1;
                                state     <= S_RAYCHK;
                            end
                        end
                        OP_VOXSET: begin
                            if (!HAS_VOX || vox_bad) engine_err <= 1'b1;
                            run_busy <= 1'b0;
                        end
                        OP_VOX: begin
                            if (!HAS_VOX || dec_a >= 4096 || dec_b >= 4096 || pbuf[4] >= 128) begin
                                engine_err <= 1'b1;
                                run_busy <= 1'b0;
                            end else begin
                                mode <= M_VOX;
                                vox_base <= 0;
                                vox_col <= 0;
                                state <= S_VOX;
                            end
                        end
                        OP_RAY3D: begin
                            // Hardware raycast frame: pose in 6 x u16 (Q8.8).
                            run_busy <= 1'b1;
                            mode     <= M_RAY2;
                            r3_active<= 1'b1;
                            r3_col   <= 9'd0;
                            r3_start <= 1'b0;
                            state    <= S_R3NEXT;
                        end
                        OP_RAYH: begin
                            // 4 adjacent source columns -> 4 bytes of one 32-bit
                            // word, painted row by row with per-byte DQM.
                            run_busy <= 1'b1;
                            mode     <= M_RAYH;
                            rh_t0 <= pbuf[1]; rh_b0 <= pbuf[2]; rh_c0 <= pbuf[3];
                            rh_t1 <= pbuf[4]; rh_b1 <= pbuf[5]; rh_c1 <= pbuf[6];
                            rh_t2 <= pbuf[7]; rh_b2 <= pbuf[8]; rh_c2 <= pbuf[9];
                            rh_t3 <= pbuf[10]; rh_b3 <= pbuf[11]; rh_c3 <= pbuf[12];
                            rh_gw <= pbuf[0][6:0];
                            rh_y    <= {1'b0, rh_yminw};
                            rh_ymax <= {1'b0, rh_ymaxw};
                            state   <= S_RHPREP;
                        end
                        OP_COPYFB: begin
                            // Framebuffer region copy with clipping.  Reuses the
                            // BLIT datapath; clipping is computed in two
                            // pipelined stages (S_CPREP/S_CPREP2) so the 16-bit
                            // min/add chain does not sit in one 63 MHz cycle.
                            run_busy  <= 1'b1;
                            mode      <= M_BLIT;
                            trans     <= 1'b0;
                            src_is_fb <= 1'b1;
                            src_page  <= dec_h[0] ? ~draw_page : draw_page;
                            b_key     <= 8'h00;
                            state     <= S_CPREP;
                        end
                        OP_AFILL: begin
                            if (fill_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                run_busy <= 1'b1;
                                mode     <= M_AFILL;
                                af_color <= pbuf[8];
                                op_alpha <= pbuf[9];
                                op_inv   <= 9'd256 - {1'b0, pbuf[9]};
                                f_x      <= {dec_a[9:2], 2'b00};
                                f_s      <= dec_a[1:0];
                                f_w      <= dec_c[9:0];
                                f_nw     <= ({1'b0, dec_a[1:0]} +
                                             {1'b0, dec_c[9:0]} + 11'd3) >> 2;
                                f_k      <= 9'd0;
                                f_row    <= dec_b[9:0];
                                f_hleft  <= dec_d[9:0];
                                fb_off   <= rowbase(dec_b[9:0]) + {dec_a[9:2], 2'b00};
                                rd_ph    <= 1'b1;      // dest read first
                                state    <= S_ISSUE;
                            end
                        end
                        OP_RECT: begin
                            if (bounds_bad) begin
                                engine_err <= 1'b1;
                                run_busy   <= 1'b0;
                            end else begin
                                // Draw a 1px outline as four LINE segments.
                                run_busy <= 1'b1;
                                mode     <= M_LINE;
                                op_color <= pbuf[8];
                                rect_x   <= dec_a[9:0];
                                rect_y   <= dec_b[9:0];
                                rect_w   <= dec_c[9:0];
                                rect_h   <= dec_d[9:0];
                                rect_phase <= 2'd0;
                                rect_on    <= 1'b1;
                                line_x   <= dec_a[9:0];
                                line_y   <= dec_b[9:0];
                                line_x1  <= {6'd0, dec_a[9:0]} + {6'd0, dec_c[9:0]} - 16'd1;
                                line_y1  <= dec_b[9:0];
                                line_dx  <= {6'd0, dec_c[9:0]} - 16'd1;
                                line_dy  <= 16'd0;
                                line_sx  <= 1'b1;
                                line_sy  <= 1'b1;
                                line_err <= $signed({7'd0, dec_c[9:0]}) - 17'sd1;
                                state    <= S_ISSUE;
                            end
                        end
                        default: begin
                            engine_err <= 1'b1;     // unreachable via FIFO
                            run_busy   <= 1'b0;
                        end
                    endcase
                end else if (!run_busy) begin
                    // ---- param collection ----
                    if (cmd_start) begin
                        pbuf[0] <= cmd_hdr[23:16];
                        pbuf[1] <= cmd_hdr[15:8];
                        pbuf[2] <= cmd_hdr[7:0];
                        pcnt    <= 5'd3;
                        op_r    <= cmd_op;
                        if (total_bytes(cmd_op) <= 5'd3) begin
                            pdone    <= 1'b1;
                            run_busy <= 1'b1;   // busies the launch gap
                        end
                    end else if (cmd_word_v) begin
                        pbuf[pcnt]        <= cmd_word[39:32];
                        pbuf[pcnt + 5'd1] <= cmd_word[31:24];
                        pbuf[pcnt + 5'd2] <= cmd_word[23:16];
                        pbuf[pcnt + 5'd3] <= cmd_word[15:8];
                        pbuf[pcnt + 5'd4] <= cmd_word[7:0];
                        pcnt <= pcnt + 5'd5;
                        if ((pcnt + 5'd5) >= total_bytes(op_r)) begin
                            pdone    <= 1'b1;
                            run_busy <= 1'b1;
                        end
                    end
                end
            end else begin
                // ---- executor ----
                case (state)
                    S_READY: begin
                        if (mode == M_TRI) begin
                            if (tri_valid) begin
                                fb_off <= tri_offset;
                                tri_dqm <= tri_mask;
                                tri_word <= tri_pixels;
                                z_word<=tri_z;
                                rd_ph<=op_r==OP_MESH && pbuf[10][1];
                                state <= S_ISSUE;
                            end else if (tri_done && !mesh_busy) begin
                                run_busy <= 0;
                                state <= S_IDLE;
                            end
                        end else if (mode == M_STREAM) begin
                            if (cmd_word_v) begin
                                s_din32 <= word_swap;
                                state   <= S_ISSUE;
                            end else if (end_seen) begin
                                run_busy <= 1'b0;
                                end_seen <= 1'b0;
                                state    <= S_IDLE;
                            end
                        end else if (mode == M_CJK) begin
                            if (cmd_word_v) begin
                                // next 16-bit glyph index: bytes [39:32]=lo,
                                // [31:24]=hi (little-endian)
                                cj_idx   <= {cmd_word[31:24], cmd_word[39:32]};
                                cj_row   <= 4'd0;
                                cj_w     <= 2'd0;
                                cj_rdata <= 32'd0;
                                rd_ph    <= 1'b1;
                                t_left   <= t_left - 8'd1;
                                state    <= S_ISSUE;
                            end
                        end else begin              // M_TEXT (M_CHAR never here)
                            if (cmd_word_v) begin
                                // accept a 5-char batch: char 0 starts
                                // drawing now, chars 1..4 queue from the
                                // top of t_q (batch = min(5, t_left) >= 1)
                                t_q     <= {cmd_word[31:0], 8'h00};
                                t_pen   <= (t_left > 8'd5)
                                         ? 3'd4 : (t_left[2:0] - 3'd1);
                                t_left  <= (t_left > 8'd5)
                                         ? (t_left - 8'd5) : 8'd0;
                                ch_code <= cmd_word[39:32];
                                ch_r    <= 4'd0;
                                state   <= S_FONT;
                            end else if (end_seen) begin
                                run_busy <= 1'b0;
                                end_seen <= 1'b0;
                                state    <= S_IDLE;
                            end
                        end
                    end

                    S_FONT: if (ch_wait == 2'd2) begin
                        // font_row is valid now (2-cycle ROM read); latch
                        // the byte and route around blank half-rows.  A
                        // fully blank row jumps to S_ADV with ch_ph=1 so
                        // the row-advance path handles it ??no SDRAM op.
                        ch_wait <= 2'd0;
                        ch_bits <= ch_np ? 8'h00 : font_row;
                        if (ch_np || (font_row[7:4] == 4'd0)) begin
                            ch_ph  <= 1'b1;
                            state  <= (font_row[3:0] == 4'd0) ? S_ADV
                                                              : S_ISSUE;
                        end else begin
                            ch_ph  <= 1'b0;
                            state  <= S_ISSUE;
                        end
                    end else ch_wait <= ch_wait + 2'd1;

                    S_RAYCHK: begin
                        if (ray_wait) begin
                            ray_wait <= 1'b0;      // registered read settling
                        end else if (ray_dep_q > ray_depth_rd) begin
                            // Farther columns rejected; equal depth allowed.
                            run_busy <= 1'b0;
                            state    <= S_IDLE;
                        end else if (ray_is2) begin
                            // RAY2: 2x2 expansion, 320 columns / 240 rows.
                            mode         <= M_RAY2;
                            op_color     <= pbuf[4];
                            ray_depth_in <= ray_dep_q;
                            ray_we       <= 1'b1;
                            f_x          <= {ray2_col, 1'b0};
                            f_row        <= {ray2_top, 1'b0};
                            f_w4         <= 9'd1;
                            f_xw         <= 9'd1;
                            f_hleft      <= {{1'b0, ray2_h8}, 1'b0};
                            fb_off       <= rowbase({ray2_top, 1'b0}) + {ray2_col, 1'b0};
                            ray2_mask    <= ray2_col[0] ? 4'b0011 : 4'b1100;
                            state        <= S_ISSUE;
                        end else begin
                            mode         <= M_RAY;
                            op_color     <= pbuf[3];
                            ray_depth_in <= ray_dep_q;
                            ray_we       <= 1'b1;
                            f_x          <= {pbuf[0], 2'b00};
                            f_row        <= {pbuf[1], 2'b00};
                            f_w4         <= 9'd1;
                            f_xw         <= 9'd1;
                            f_hleft      <= {ray_h8, 2'b00};
                            fb_off       <= rowbase({pbuf[1], 2'b00}) + {pbuf[0], 2'b00};
                            state        <= S_ISSUE;
                        end
                    end

                    S_CPREP: begin
                        cp_w  <= cw_cp[9:0];
                        cp_h  <= ch_cp[9:0];
                        state <= S_CPREP2;
                    end
                    S_CPREP2: begin
                        if ((cp_w == 10'd0) || (cp_h == 10'd0)) begin
                            run_busy <= 1'b0;
                            state    <= S_IDLE;
                        end else begin
                            cp_nw <= ({1'b0, dec_a[1:0]} + {1'b0, cp_w} + 11'd3) >> 2;
                            state <= S_CPLOAD;
                        end
                    end
                    S_CPLOAD: begin
                        b_dx     <= {dec_a[9:2], 2'b00};
                        bl_row   <= dec_b[9:0];
                        bl_w4    <= cp_nw;
                        bl_xw    <= cp_nw;
                        bl_hleft <= cp_h;
                        bl_dst   <= rowbase(dec_b[9:0]) + {dec_a[9:2], 2'b00};
                        bl_rsrc  <= rowbase(dec_g[9:0]) + dec_f[9:0];
                        bl_w     <= 10'd640;      // source row stride
                        bl_wv    <= cp_w;         // dest pixels/row
                        bl_s     <= dec_a[1:0];
                        bl_k     <= 9'd0;
                        bl_ph    <= 1'b0;
                        rd_ph    <= 1'b1;
                        state    <= S_ISSUE;
                    end

                    S_VOX: if (vox_valid) begin
                        // Hold the pair over both writes and the T_RCD cycle.
                        vox_pair <= vox_colors;
                        fb_off <= vox_base;
                        vox_row <= 0;
                        state <= S_ISSUE;
                    end

                    S_R3NEXT: begin
                        r3_start <= 1'b0;
                        if (r3_col >= 9'd320) begin
                            r3_active <= 1'b0;
                            run_busy  <= 1'b0;
                            state     <= S_IDLE;
                        end else begin
                            if (r3_col == 9'd0) r3_pv <= 1'b0;
                            camx_r   <= (({{7{1'b0}}, r3_col, 1'b0} - 16'sd319) * 16'sd205) >>> 8;
                            r3_start <= 1'b1;
                            state    <= S_R3WAIT;
                        end
                    end
                    S_R3WAIT: begin
                        r3_start <= 1'b0;
                        if (r3_done) begin
                            if (!r3_valid) begin
                                r3_col <= r3_col + 9'd1;
                                state  <= S_R3NEXT;
                            end else begin
                                op_color   <= r3_edge ? 8'h00 : r3_colr;  // block edge outline
                                r3_pt      <= r3_topc;
                                r3_pb      <= r3_botc;
                                r3_pv      <= 1'b1;
                                f_x        <= {r3_col, 1'b0};
                                f_row      <= {1'b0, r3_topc, 1'b0};
                                f_hleft    <= {r3_hspan, 1'b0};
                                f_xw       <= 9'd1;
                                f_w4       <= 9'd1;
                                fb_off     <= rowbase({1'b0, r3_topc, 1'b0}) +
                                              {r3_col, 1'b0};
                                ray2_mask  <= r3_col[0] ? 4'b0011 : 4'b1100;
                                state      <= S_ISSUE;
                            end
                        end
                    end

                    S_RHPREP: begin
                        fb_off <= rowbase({1'b0, rh_y}) + {rh_gw, 2'b00};
                        state  <= S_RHROW;
                    end

                    S_RHROW: begin
                        if (rh_dqm == 4'b1111) begin
                            // no column covers this row: skip, no SDRAM op
                            if (rh_y >= rh_ymax) begin
                                run_busy <= 1'b0; state <= S_IDLE;
                            end else begin
                                rh_y   <= rh_y + 9'd1;
                                fb_off <= fb_off + FB_W;
                            end
                        end else
                            state <= S_ISSUE;
                    end

                    S_ISSUE: if (e_ack)
                        state <= rd_ph ? S_RWAIT : S_ADV;

                    S_RWAIT: if (e_ready) begin
                        if (mode == M_TRI) begin
                            bl_a<=e_rdata;
                            state<=S_RLATCH;
                        end else if (mode == M_AFILL) begin
                            bl_a  <= e_rdata;          // dest word for blend
                            state <= S_RLATCH;
                        end else if (mode == M_CJK) begin
                            cj_rdata <= e_rdata;       // font word (2 rows)
                            rd_ph    <= 1'b0;          // rows now ready: write
                            state    <= S_ISSUE;
                        end else if (!bl_ph) begin
                            bl_a <= e_rdata;
                            // word A straddles a staging boundary: fetch
                            // word B (m0+1) before assembling
                            if (bl_needb) begin
                                bl_ph <= 1'b1;
                                state <= S_ISSUE;
                            end else
                                state <= S_RLATCH;
                        end else begin
                            bl_b  <= e_rdata;
                            state <= S_RLATCH;
                        end
                    end

                    S_RLATCH: begin
                        if (mode == M_TRI) begin
                            rd_ph<=0;
                            tri_dqm<=tri_dqm|z_reject;
                            if(&(tri_dqm|z_reject)) state<=S_READY;
                            else begin z_store<=1; state<=S_ISSUE; end
                        end else if (mode == M_AFILL) begin
                            af_word <= af_blend;       // registered blend result
                            rd_ph   <= 1'b0;           // now write blended word
                            state   <= S_ISSUE;
                        end else begin
                            rd_ph   <= 1'b0;
                            bl_word <= bl_asm;
                            bl_mask <= ~bl_en;   // active-low DQM
                            state   <= (trans && (bl_en == 4'b0000))
                                       ? S_ADV      // fully masked: skip
                                       : S_ISSUE;
                        end
                    end

                    S_ADV: begin
                        case (mode)
                            M_CLEAR: begin
                                fb_off   <= fb_off + 19'd4;
                                clr_left <= clr_left - 17'd1;
                                if (clr_left == 17'd1) begin
                                    run_busy <= 1'b0;
                                    state    <= S_IDLE;
                                end else
                                    state <= S_ISSUE;
                            end
                            M_FILL: begin
                                if (f_k + 9'd1 >= f_nw) begin
                                    f_k      <= 9'd0;
                                    f_hleft  <= f_hleft - 10'd1;
                                    if (f_hleft == 10'd1) begin
                                        run_busy <= 1'b0;
                                        state    <= S_IDLE;
                                    end else begin
                                        f_row  <= f_row + 10'd1;
                                        fb_off <= rowbase(f_row + 10'd1) + f_x;
                                        state  <= S_ISSUE;
                                    end
                                end else begin
                                    f_k    <= f_k + 9'd1;
                                    fb_off <= fb_off + 19'd4;
                                    state  <= S_ISSUE;
                                end
                            end
                            M_AFILL: begin
                                if (f_k + 9'd1 >= f_nw) begin
                                    f_k      <= 9'd0;
                                    f_hleft  <= f_hleft - 10'd1;
                                    if (f_hleft == 10'd1) begin
                                        run_busy <= 1'b0;
                                        rd_ph    <= 1'b0;
                                        state    <= S_IDLE;
                                    end else begin
                                        f_row  <= f_row + 10'd1;
                                        fb_off <= rowbase(f_row + 10'd1) + f_x;
                                        rd_ph  <= 1'b1;
                                        state  <= S_ISSUE;
                                    end
                                end else begin
                                    f_k    <= f_k + 9'd1;
                                    fb_off <= fb_off + 19'd4;
                                    rd_ph  <= 1'b1;
                                    state  <= S_ISSUE;
                                end
                            end
                            M_TRI: begin
                                if(z_clear) begin
                                    if(fb_off==19'd307196) begin
                                        z_store<=0; z_clear<=0; run_busy<=0; state<=S_IDLE;
                                    end else begin fb_off<=fb_off+19'd4; state<=S_ISSUE; end
                                end else if(z_store) begin
                                    z_store<=0; state<=S_ISSUE;
                                end else state<=S_READY;
                            end
                            M_VOX: begin
                                if (!vox_row) begin
                                    vox_row <= 1'b1;
                                    fb_off <= fb_off + 19'd640;
                                    state <= S_ISSUE;
                                end else if (vox_base == 19'd306556) begin
                                    run_busy <= 1'b0;
                                    state <= S_IDLE;
                                end else begin
                                    vox_base <= vox_base + (vox_col == 159 ? 19'd644 : 19'd4);
                                    vox_col <= vox_col == 159 ? 0 : vox_col + 1'b1;
                                    state <= S_VOX;
                                end
                            end
                            M_RAY, M_RAY2: begin
                                f_xw <= f_xw - 9'd1;
                                if (f_xw == 9'd1) begin                                    f_hleft <= f_hleft - 10'd1;
                                    if (f_hleft == 10'd1) begin
                                        if (r3_active && (mode == M_RAY2)) begin
                                            r3_col <= r3_col + 9'd1;
                                            state  <= S_R3NEXT;
                                        end else begin
                                            run_busy <= 1'b0;
                                            state    <= S_IDLE;
                                        end
                                    end else begin
                                        f_row  <= f_row + 10'd1;
                                        fb_off <= rowbase(f_row + 10'd1) + f_x;
                                        f_xw   <= f_w4;
                                        state  <= S_ISSUE;
                                    end
                                end else begin
                                    fb_off <= fb_off + 19'd4;
                                    state  <= S_ISSUE;
                                end
                            end
                            M_RAYH: begin
                                if (rh_y >= rh_ymax) begin
                                    run_busy <= 1'b0; state <= S_IDLE;
                                end else begin
                                    rh_y   <= rh_y + 9'd1;
                                    fb_off <= fb_off + FB_W;
                                    state  <= S_RHROW;
                                end
                            end
                            M_LINE: begin
                                if ((line_x == line_x1) && (line_y == line_y1)) begin
                                    if (rect_on) begin
                                        if (rect_phase == 2'd3) begin
                                            rect_on  <= 1'b0;
                                            run_busy <= 1'b0;
                                            state    <= S_IDLE;
                                        end else begin
                                            rect_phase <= rect_phase + 2'd1;
                                            if (rect_phase == 2'd0) begin        // -> right
                                                line_x<=rect_x2; line_y<=rect_y;
                                                line_x1<=rect_x2; line_y1<=rect_y2;
                                                line_dx<=16'd0; line_dy<={6'd0,rect_h}-16'd1;
                                                line_sx<=1'b1; line_sy<=1'b1;
                                                line_err<=17'sd1 - $signed({7'd0,rect_h});
                                            end else if (rect_phase == 2'd1) begin // -> bottom
                                                line_x<=rect_x2; line_y<=rect_y2;
                                                line_x1<=rect_x; line_y1<=rect_y2;
                                                line_dx<={6'd0,rect_w}-16'd1; line_dy<=16'd0;
                                                line_sx<=1'b0; line_sy<=1'b1;
                                                line_err<=$signed({7'd0,rect_w}) - 17'sd1;
                                            end else begin                          // -> left
                                                line_x<=rect_x; line_y<=rect_y2;
                                                line_x1<=rect_x; line_y1<=rect_y;
                                                line_dx<=16'd0; line_dy<={6'd0,rect_h}-16'd1;
                                                line_sx<=1'b1; line_sy<=1'b0;
                                                line_err<=17'sd1 - $signed({7'd0,rect_h});
                                            end
                                            state <= S_ISSUE;
                                        end
                                    end else begin
                                        run_busy <= 1'b0;
                                        state    <= S_IDLE;
                                    end
                                end else begin
                                    // Both err updates must compose; the
                                    // naive two-assignment form loses -dy.
                                    if (step_x && step_y)
                                        line_err <= line_err + line_dxs - line_dys;
                                    else if (step_x)
                                        line_err <= line_err - line_dys;
                                    else if (step_y)
                                        line_err <= line_err + line_dxs;
                                    if (step_x)
                                        line_x <= line_sx ? (line_x + 16'd1)
                                                          : (line_x - 16'd1);
                                    if (step_y)
                                        line_y <= line_sy ? (line_y + 16'd1)
                                                          : (line_y - 16'd1);
                                    state <= S_ISSUE;
                                end
                            end
                            M_BLIT: begin
                                bl_xw <= bl_xw - 9'd1;
                                bl_ph <= 1'b0;
                                // rd_ph rides the CONTINUE branches only:
                                // the retiring lap (hleft exhausted) must
                                // leave it low, or the phase leaks past the
                                // command boundary (see the launch note).
                                if (bl_xw == 9'd1) begin
                                    bl_hleft <= bl_hleft - 10'd1;
                                    if (bl_hleft == 10'd1) begin
                                        run_busy <= 1'b0;
                                        rd_ph    <= 1'b0;
                                        state    <= S_IDLE;
                                    end else begin
                                        rd_ph    <= 1'b1;
                                        bl_row  <= bl_row + 10'd1;
                                        bl_dst  <= rowbase(bl_row + 10'd1) + b_dx;
                                        bl_xw   <= bl_w4;
                                        bl_k    <= 9'd0;
                                        bl_rsrc <= bl_rsrc + {10'd0, bl_w};
                                        state   <= S_ISSUE;
                                    end
                                end else begin
                                    rd_ph  <= 1'b1;
                                    bl_dst <= bl_dst + 19'd4;
                                    bl_k   <= bl_k + 9'd1;
                                    state  <= S_ISSUE;
                                end
                            end
                            M_CHAR, M_TEXT: begin
                                if (ch_ph == 1'b0) begin
                                    // left word done; skip a blank right
                                    // half-row (one extra S_ADV lap, no op)
                                    if (ch_bits[3:0] == 4'd0) begin
                                        ch_ph  <= 1'b1;
                                        state  <= S_ADV;
                                    end else begin
                                        ch_ph  <= 1'b1;
                                        state  <= S_ISSUE;
                                    end
                                end else begin
                                    ch_ph <= 1'b0;
                                    if (ch_r == 4'd15) begin
                                        // glyph complete
                                        if (mode == M_TEXT) begin
                                            ch_x <= ch_x + 10'd8;
                                            if (t_pen != 3'd0) begin
                                                ch_code <= t_q[39:32];
                                                t_q     <= {t_q[31:0], 8'h00};
                                                t_pen   <= t_pen - 3'd1;
                                                ch_r    <= 4'd0;
                                                state   <= S_FONT;
                                            end else if (t_left != 8'd0) begin
                                                state <= S_READY;   // next batch
                                            end else begin
                                                run_busy <= 1'b0;
                                                state    <= S_IDLE;
                                            end
                                        end else begin              // M_CHAR
                                            run_busy <= 1'b0;
                                            state    <= S_IDLE;
                                        end
                                    end else begin
                                        ch_r   <= ch_r + 4'd1;
                                        state  <= S_FONT;
                                    end
                                end
                            end
                            M_CJK: begin
                                // one framebuffer word (4 px) written; advance
                                // the word, then the row, then the glyph.
                                cj_w <= cj_w + 2'd1;
                                if (cj_w == 2'd3) begin
                                    cj_w <= 2'd0;
                                    if (cj_row == 4'd15) begin
                                        // glyph complete
                                        if (cj_run && (t_left != 8'd0)) begin
                                            cj_x  <= cj_x + 10'd16;  // next glyph
                                            rd_ph <= 1'b0;
                                            state <= S_READY;
                                        end else begin
                                            run_busy <= 1'b0;
                                            rd_ph    <= 1'b0;
                                            state    <= S_IDLE;
                                        end
                                    end else begin
                                        cj_row <= cj_row + 4'd1;
                                        if (cj_row[0] == 1'b0) begin
                                            // even -> odd row: same font word
                                            // still holds both rows, keep going
                                            state <= S_ISSUE;
                                        end else begin
                                            // odd -> next even row (new pair):
                                            // fetch the next font word first
                                            rd_ph <= 1'b1;
                                            state <= S_ISSUE;
                                        end
                                    end
                                end else begin
                                    state <= S_ISSUE;
                                end
                            end
                            M_RAYCLR: begin
                                ray_addr     <= ray_idx;
                                ray_depth_in <= 8'hff;
                                ray_we       <= 1'b1;
                                if (ray_idx == 9'd319) begin
                                    run_busy <= 1'b0;
                                    state    <= S_IDLE;
                                end else begin
                                    ray_idx <= ray_idx + 9'd1;
                                    state   <= S_ADV;
                                end
                            end
                            default: begin      // M_STREAM
                                s_off <= s_off + 20'd4;
                                state <= S_READY;
                            end
                        endcase
                    end

                    default: state <= S_IDLE;
                endcase
            end
        end
    end

endmodule


