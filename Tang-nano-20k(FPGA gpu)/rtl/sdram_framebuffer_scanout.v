`timescale 1ns / 1ps

// Stage 8 ??SDRAM framebuffer scanout for 640x480x8bpp RGB332.
//
// The framebuffer lives in the co-packaged SDRAM at byte address 0x000000,
// 640 bytes per row, 480 rows (307,200 bytes; bank 0).  640 is a multiple of
// 4, so every row starts word-aligned ??a row is exactly 160 consecutive
// 32-bit words and no row ever straddles a word boundary.
//
// Two clock domains:
//   clk_63  ??SDRAM arbiter, line-fill engine, pattern writer (63 MHz)
//   clk_126 ??display-side line-buffer read port (63 MHz write / 126 MHz
//             read on the same BSRAM; Gowin pseudo-dual-port blocks accept
//             independent port clocks)
//
// ---- CDC architecture (the heart of this stage) ------------------------
//
// 1. Line pacing: the 126 MHz side toggles `line_pace` once per ACTIVE
//    display line (pixel_ce && pixel_x==0 && pixel_y<480 ??exactly 480
//    toggles per frame).  A pulse would be invisible to a 63 MHz sampler
//    (7.9 ns wide vs. a 15.9 ns sampling period), so this is deliberately
//    a LEVEL toggle, 2FF-synchronized and edge-detected on the 63 MHz side.
// 2. Ping-pong: two 640-byte line buffers.  The buffer filled at tick k
//    displays at active line k+1 (mod 480); line 0 shows the buffer filled
//    at the last tick (k=479) of the previous frame.  Display selection is
//    ~pixel_y[0] ??pure display-domain combinatorics, no CDC at all; the
//    fill side targets buffer tick_cnt[0] and the algebra closes:
//    a buffer is written only during the line BEFORE the one that reads it
//    (fill ??8 us, line period 31.75 us), never while it is being read.
// 3. Row alignment: the fill side counts synchronized ticks 0..479 and
//    self-wraps; the 126 MHz side emits exactly 480 per frame, so the
//    counters stay in lockstep without a second crossing.  Losing one
//    tick (2FF metastability, years-level MTBF) shifts the pattern one
//    row for one frame ??cosmetically invisible and self-limiting.
// 4. SDC: g126/g63 are declared asynchronous clock groups (see
//    tang_nano_20k_gpu.sdc), which covers the 2FF paths AND the BSRAM
//    port clocks.  The BSRAM cell handoff is safe by the half-line
//    separation in (2), not by STA.
//
// ---- SDRAM arbitration --------------------------------------------------
//
// One shared client of sdram_ctrl, four requesters (Stage 11 added the
// blit_engine), fixed priority at op boundaries:
//   1. auto-refresh   ??950-tick timer (15.08 us), latched, inserted first
//   2. line fill      ??hard display deadline
//   3. blit engine    ??host draw commands (fills/lines/blits, 32-bit ops)
//   4. pattern writer ??background content source (init only)
// Command gating follows the hardware-proven Stage 7 sequencer idiom:
// commands are combinational, qualified by idle (~busy) and ~refresh_req;
// addr/din hold stable for one cycle after the accept edge (deferred
// advance); reads wait for the data_ready pulse and latch dout32.
// Exactly one of {refresh, rd, wr} can be asserted per idle cycle.
//
// ---- Stage 9 test content -----------------------------------------------
//
// The framebuffer content is generated on-chip (the Z80 write port is
// Stage 10).  Two static pages, painted once at init (~150 ms), then the
// writer idles:
//   page A (SDRAM 0x000000): solid red top half / solid white bottom half
//   page B (SDRAM 0x080000): solid blue top half / solid green bottom half
// The host flips pages through port 45h (page_req; the fill side applies it
// at a frame boundary ??see the page block below).  Solid half-fields make
// the flip unambiguous and any tear glaring (a displaced boundary inside a
// solid region).  fb_ready rises when BOTH pages are painted; the host bus
// refuses graphics-mode requests until then.
//
// Stage 10 moved host content into the command FIFO (separate module in
// z80_gpu_top); Stage 11 wires the blit_engine through the eng_* ports
// below ??the arbiter/fill/display skeleton survived that unchanged, as
// designed.

module sdram_framebuffer_scanout #(
    // 1 = blit engine paints the SAME page that is displayed (single buffer:
    // incremental drawing is visible immediately; used by standalone demos
    // whose producer never issues a page flip).  0 = classic double buffer
    // (engine paints the hidden page; host flips via page_req).
    parameter DRAW_SAME_PAGE = 1'b0,
    parameter MEDIA = 0,
    parameter RGB565 = 0,
    parameter SCROLL = 0
) (
    // ---- 63 MHz domain: SDRAM client side ----
    input  wire        clk_63,
    input  wire        rst_63,
    input wire graphics, scroll_write,
    input wire [23:0] scroll_data,
    // sdram_ctrl user interface (this module is the host of two clients:
    // the internal fill/pattern engines and the Stage 11 blit_engine)
    output wire        rd,
    output wire        wr,
    output wire        wr32,         // Stage 11: engine 32-bit write strobe
    output wire [31:0] din32,        // Stage 11: engine write data
    output wire [3:0]  dqm32,        // Stage 11: engine lane mask (active low)
    output wire        refresh,
    output wire [22:0] addr,
    output wire [7:0]  din,
    input  wire        busy,
    input  wire        data_ready,
    input  wire [31:0] dout32,
    // init complete (63 MHz domain ??synchronize before crossing)
    output wire        fb_ready,

    // ---- Stage 11: blit_engine client (63 MHz domain, arbitrated below
    // the line fill, above the pattern writer) ----
    input  wire        eng_req,
    input  wire        eng_wr,       // 1 = write, 0 = read
    input  wire [22:0] eng_addr,
    input  wire [31:0] eng_din32,
    input  wire [3:0]  eng_dqm,
    output wire        eng_ack,      // op accepted this cycle
    output wire        eng_ready,    // read data pulse (data_ready pass-through)
    output wire [31:0] eng_dout32,   // read data (dout32 pass-through)
    output wire        draw_page,    // hidden page bit (engine paints this)

    // ---- 126 MHz domain: display side ----
    input  wire        clk_126,
    input  wire        rst_126,
    input  wire        pixel_ce,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input wire [2:0] media_view, // enable, 0 = picture, 1..3 = 2x movie (63 MHz)
    output wire        frame_commit,
    output wire [1:0]  media_check, // checked at least one frame, sticky mismatch
    input wire         media_write, media_still,
    input  wire        page_req,     // host page request (45h, 126 MHz domain)
    input wire [22:0] media_addr,
    input wire [31:0] media_data,
    input wire gfx16,
    output wire read8,
    output wire [15:0] gfx_rgb565,
    output wire [7:0]  gfx_rgb332
);

    // ==================================================================
    // Line-buffer storage: two 640-byte ping-pong buffers as 1024x16
    // halfword arrays (640 bytes = 320 halfwords).  One write port (63 MHz,
    // fill engine), one read port (126 MHz, display).  Gowin synthesis maps
    // this shape to pseudo-dual-port BSRAM 18K (16K used per block).
    // ==================================================================
    reg [15:0] lbuf0 [0:1023];
    reg [15:0] lbuf1 [0:1023];

    // ==================================================================
    // 126 MHz: line pace toggle + display read port
    // ==================================================================
    reg line_pace;
    always @(posedge clk_126) begin
        if (rst_126)
            line_pace <= 1'b0;
        else if (pixel_ce && (pixel_x == 10'd0) && (pixel_y < 10'd480))
            line_pace <= ~line_pace;
    end

    // Continuous re-read: the BSRAM latches rd_hw_addr on every clk_126, so
    // during each 5-cycle pixel window the output reflects the window's own
    // pixel_x (registered address, 1-cycle latency, still inside the
    // window).  Selecting the byte with the SAME-cycle pixel_x[0] keeps
    // address and byte-lane consistent.  During blanking pixel_x reaches
    // 799 -> halfword index 399, still inside the 1024-deep arrays.
    reg [8:0] rd_hw_addr;
    always @(posedge clk_126) begin
        if (rst_126) rd_hw_addr <= 9'd0;
        else         rd_hw_addr <= pixel_x[9:1];
    end

    reg [15:0] q0, q1;
    always @(posedge clk_126) begin
        q0 <= lbuf0[rd_hw_addr];
        q1 <= lbuf1[rd_hw_addr];
    end

    // Display buffer for active line y is the one filled at tick y-1:
    // ~pixel_y[0] (see the algebra in the header).
    wire [15:0] disp_hw = ~pixel_y[0] ? q1 : q0;
    assign gfx_rgb332 = pixel_x[0] ? disp_hw[15:8] : disp_hw[7:0];

    // ==================================================================
    // 63 MHz: 2FF sync of line_pace + tick edge detect
    // ==================================================================
    reg [1:0] pace_sync;
    always @(posedge clk_63) begin
        if (rst_63) pace_sync <= 2'b00;
        else        pace_sync <= {pace_sync[0], line_pace};
    end
    wire tick_edge = pace_sync[1] ^ pace_sync[0];

    // ==================================================================
    // 63 MHz: refresh scheduler (highest priority, latched request)
    // ==================================================================
    localparam [9:0] RF_RELOAD = 10'd950;      // 950/63MHz = 15.08 us
    reg  [9:0] rf_cnt;
    reg        refresh_req;
    wire       idle = ~busy;

    always @(posedge clk_63) begin
        if (rst_63) begin
            rf_cnt      <= RF_RELOAD;
            refresh_req <= 1'b0;
        end else begin
            if (rf_cnt != 10'd0)
                rf_cnt <= rf_cnt - 10'd1;
            else
                refresh_req <= 1'b1;   // latched until issued

            // Inserted at the next op boundary of whichever engine is
            // running ??or on its own when both are idle.  Reload ONLY
            // here: this is the single driver of refresh_req/rf_cnt.
            if (idle && refresh_req) begin
                refresh_req <= 1'b0;
                rf_cnt      <= RF_RELOAD;
            end
        end
    end

    assign refresh = idle && refresh_req;

    // ==================================================================
    // 63 MHz: fill engine
    // ==================================================================
    localparam [1:0] F_IDLE = 2'd0;
    localparam [1:0] F_READ = 2'd1;
    localparam [1:0] F_WAIT = 2'd2;
    localparam [1:0] F_LATCH= 2'd3;   // two cycles, phase bit f_ph

    reg [1:0]  f_state;
    reg [8:0]  tick_cnt;              // 0..479, self-wrapping
    reg [8:0]  f_row;                 // SDRAM row being filled
    reg [2:0] view;
    // Static full-width photos have four distinct bytes per read. Sample
    // half a system cycle later, at the next rising edge of the inverted
    // SDRAM clock, before the burst-1 output is released. Keep the original
    // capture and latency for engine reads, games and doubled video.
    // 001 is the dedicated RGB565 still. 000 uses host-selected pages.
    wire photo16 = RGB565 && view == 3'b001;
    wire wide = photo16 || (RGB565 && gfx16 && view == 0);
    reg [31:0] line16 [0:1023];
    reg [31:0] pair16;
    reg [8:0] pair_index;
    always @(posedge clk_126) pair16 <= line16[{~pixel_y[0],rd_hw_addr}];
    assign gfx_rgb565 = pixel_x[0] ? pair16[31:16] : pair16[15:0];
    reg [31:0] photo_dq;
    reg photo_pending;
    wire photo = MEDIA && view == 3'b100;
    always @(negedge clk_63) photo_dq <= dout32;
    always @(posedge clk_63)
        photo_pending <= !rst_63 && (photo || wide) && f_state==F_WAIT && data_ready;
    assign frame_commit = tick_edge && tick_cnt == 9'd479;
    always @(posedge clk_63)
        if (rst_63) view <= 0;
        else if (frame_commit) view <= MEDIA ? media_view : 3'b0;

    reg        f_buf;                 // line buffer being filled
    wire beat16 = wide && photo_pending;
    always @(posedge clk_63)
        if (beat16) line16[{f_buf,pair_index}] <= photo_dq;
    reg [19:0] f_addr;                // byte address, increments by 4
    reg [8:0]  f_half;                // halfword write index (even)
    reg [8:0]  f_wa;                  // halfword index captured at accept
    reg [7:0]  f_words_left;          // words remaining in the line
    reg [31:0] f_lat;                 // latched 32-bit read
    reg        f_ph;                  // halfword write phase
    reg        f_adv;                 // deferred advance pending

    // Row (tick+1) mod 480 is filled at tick; it displays at line tick+1.
    wire [8:0] next_row = (tick_cnt == 9'd479) ? 9'd0 : (tick_cnt + 9'd1);
    // row*640 = (row<<9) + (row<<7); bank bits [22:21] stay 0.
    // Rotate 32-bit groups at line RAM write time. A page flip selects
    // its own origin, including the row-zero prefetch on the commit edge.
    reg page_fill;
    reg [1:0] page_sync;
    reg [1:0] graphics_sync;
    reg [16:0] origin0, origin1;
    wire [7:0] sx = scroll_data[23:16];
    wire [8:0] sy = {scroll_data[0],scroll_data[15:8]};
    wire [7:0] first_word = sx == 0 ? 0 : 8'd160 - sx;
    always @(posedge clk_63) begin
        graphics_sync <= rst_63 ? 0 : {graphics_sync[0],graphics};
        if (rst_63 || !graphics_sync[1]) begin
            origin0 <= 0;
            origin1 <= 0;
        end else if (scroll_write && sx < 160 && sy < 480 && ~|scroll_data[7:1]) begin
            if (page_fill) origin0 <= {first_word,sy};
            else origin1 <= {first_word,sy};
        end
    end
    wire next_page = tick_cnt == 479 ? page_sync[1] : page_fill;
    wire [16:0] origin = next_page ? origin1 : origin0;
    wire scroll_on = SCROLL && !(RGB565 && gfx16) &&
        !(MEDIA && (tick_cnt == 479 ? |media_view : |view));
    wire [9:0] shifted = {1'b0,next_row} + origin[8:0];
    wire [8:0] wrapped = shifted >= 480 ? shifted - 10'd480 : shifted[8:0];
    wire [8:0] source_row = scroll_on ? wrapped :
        MEDIA && view[2] && |view[1:0] ? {1'b0,next_row[8:1]} : next_row;
    wire [19:0] next_row_base = {source_row, 9'b0} + {source_row, 7'b0};

    wire f_active = (f_state != F_IDLE);
    // Command issue: only from F_READ, never during refresh insertion.
    wire f_cmd_rd = (f_state == F_READ) && idle && ~refresh_req;

    // Stage 11: engine client arbitration.  Static priority refresh >
    // line fill > engine > pattern writer: the engine issues only when the
    // fill FSM is idle, and the pattern writer additionally yields to the
    // engine.  Only one SDRAM op is ever in flight, so the read data pulse
    // and dout32 pass straight through to whichever master owns it.
    wire e_cmd = eng_req && idle && ~refresh_req && !f_active;
    // Compare completed media writes against what actually reaches the
    // line buffers. Movie rows are read twice, so check both passes.
    function [31:0] fold_word(input [31:0] h,input [31:0] d);
        fold_word = {h[30:0],1'b0} ^ (h[31] ? 32'h04c11db7 : 32'd0) ^ d;
    endfunction
    generate if (MEDIA) begin : check_media
        reg [31:0] expected [0:3];
        reg [31:0] writing,even_rows,odd_rows;
        reg checked,mismatch;
        // Tap the media master directly, before the framebuffer adapter mux.
        wire [22:0] check_addr = RGB565 ? media_addr : eng_addr;
        wire [31:0] check_word = RGB565 ? media_data : eng_din32;
        wire last_picture = check_addr == 23'h34affc || check_addr == 23'h695ffc;
        wire last_movie = check_addr[17:0] == 18'd153596;
        wire [31:0] next_write = fold_word(writing,check_word);
        assign media_check = {checked,mismatch};
        always @(posedge clk_63) begin
            if (rst_63) begin
                checked <= 0;
                mismatch <= 0;
                writing <= 0;
                even_rows <= 0;
                odd_rows <= 0;
            end else begin
                if (media_write && e_cmd) begin
                    if (!view[2]) begin
                        checked <= 0;
                        mismatch <= 0;
                    end
                    if (check_addr==23'h300000 || check_addr==23'h600000 || (!media_still && check_addr[17:0]==0)) begin
                        writing <= check_word;
                    end else writing <= next_write;
                    if (media_still && last_picture) begin
                        expected[0] <= next_write;
                    end else if (!media_still && last_movie)
                        expected[check_addr[19:18]] <= next_write;
                end
                if (frame_commit) begin
                    even_rows <= 0;
                    odd_rows <= 0;
                    if (view[2] || photo16) begin
                        checked <= 1;
                        if (even_rows != expected[photo16 ? 2'd0 : view[1:0]] ||
                            (!photo && !photo16 && odd_rows != expected[view[1:0]]))
                            mismatch <= 1;
                    end
                end else if (photo16 && beat16) begin
                    even_rows <= fold_word(even_rows,photo_dq);
                end else if (view[2] && f_state==F_LATCH && !f_ph) begin
                    if (photo || !f_row[0]) even_rows <= fold_word(even_rows,f_lat);
                    else odd_rows <= fold_word(odd_rows,f_lat);
                end
            end
        end
    end else begin
        assign media_check = 2'b00;
    end endgenerate

    assign eng_ack    = e_cmd;
    assign eng_ready  = data_ready;
    assign eng_dout32 = dout32;

    assign read8 = wide && f_cmd_rd;
    assign rd = f_cmd_rd || (e_cmd && !eng_wr);

    always @(posedge clk_63) begin
        if (rst_63) begin
            f_state      <= F_IDLE;
            tick_cnt     <= 9'd0;
            f_row        <= 9'd0;
            f_buf        <= 1'b0;
            f_addr       <= 20'd0;
            f_half       <= 9'd0;
            f_wa         <= 9'd0;
            f_words_left <= 8'd0;
            f_lat        <= 32'd0;
            f_ph         <= 1'b0;
            f_adv        <= 1'b0;
        end else begin
            // Tick bookkeeping runs regardless of fill state.  A tick that
            // arrives mid-burst still advances the counter; its fill is
            // skipped (timing makes this a never-event, and the same row
            // is refilled next frame).
            if (tick_edge) begin
                tick_cnt <= (tick_cnt == 9'd479) ? 9'd0 : tick_cnt + 9'd1;
                if (f_state == F_IDLE) begin
                    f_row        <= next_row;
                    f_buf        <= tick_cnt[0];
                    f_addr       <= next_row_base;   // first word = row base
                    pair_index   <= 0;
                    f_half       <= scroll_on ? {origin[16:9],1'b0} : 9'd0;
                    f_words_left <= 8'd160;
                    f_state      <= F_READ;
                end
            end

            // Deferred advance: addr must hold one cycle past the accept
            // edge (sdram_ctrl latches the column there).
            if (f_adv) begin
                f_adv        <= 1'b0;
                f_addr       <= f_addr + (wide ? 20'd16 : 20'd4);
                f_half       <= f_half == 318 ? 9'd0 : f_half + 9'd2;
                f_words_left <= f_words_left - 8'd1;
            end

            case (f_state)
                F_WAIT: begin
                    if (wide) begin
                        if (beat16) begin
                            pair_index <= pair_index + 1'b1;
                            if (&pair_index[2:0])
                                f_state <= pair_index==319 ? F_IDLE : F_READ;
                        end
                    end else if (photo ? photo_pending : data_ready) begin
                        f_lat   <= photo ? photo_dq : dout32;
                        f_ph    <= 1'b0;
                        f_state <= F_LATCH;
                    end
                end

                F_LATCH: begin
                    if (!f_ph) begin
                        // Low halfword, at the index captured at accept
                        // time (f_half has already advanced).
                        if (f_buf) lbuf1[f_wa] <= f_lat[15:0];
                        else       lbuf0[f_wa] <= f_lat[15:0];
                        f_ph <= 1'b1;
                    end else begin
                        if (f_buf) lbuf1[f_wa + 9'd1] <= f_lat[31:16];
                        else       lbuf0[f_wa + 9'd1] <= f_lat[31:16];
                        f_ph    <= 1'b0;
                        f_state <= (f_words_left != 8'd0) ? F_READ : F_IDLE;
                    end
                end

                default: ;  // F_READ / F_IDLE handled above
            endcase

            // Command acceptance bookkeeping (Stage 7 sequencer idiom).
            if (f_cmd_rd) begin
                f_adv   <= 1'b1;
                f_wa    <= f_half;
                f_state <= F_WAIT;
            end
        end
    end

    // Stage 11: the engine always paints the HIDDEN page ??draw_page is
    // simply the inverse of the page the fill side is reading.  (page_fill
    // is declared here, ahead of use, so Icarus can elaborate this assign.)
    assign draw_page = DRAW_SAME_PAGE ? page_fill : ~page_fill;

    // ==================================================================
    // 63 MHz: display page (Stage 9).  page_req (host, 126 MHz domain)
    // 2FF-syncs here; the fill side applies it at the last tick of each
    // frame (tick 479 edge).  Row 0's fill launches on that same edge but
    // its first SDRAM read only issues on the NEXT cycle (commands are
    // combinational on idle), so row 0 is already fetched from the new
    // page.  The display side reads only the line buffers and follows the
    // fill ??the flip is whole-frame atomic, no first-line tear.  The top
    // level back-synchronizes page_fill (through ~draw_page) so 45h reads
    // report the APPLIED page ??see z80_gpu_top.v.
    // ==================================================================
    always @(posedge clk_63) begin
        if (rst_63) begin
            page_sync <= 2'b00;
            page_fill <= 1'b0;
        end else begin
            page_sync <= {page_sync[0], page_req};
            if (tick_edge && (tick_cnt == 9'd479))
                page_fill <= page_sync[1];
        end
    end

    // ==================================================================
    // 63 MHz: pattern writer (two static pages, painted once at init)
    // ==================================================================
    localparam [1:0] P_BOOT   = 2'd0;   // wait for controller init
    localparam [1:0] P_INIT   = 2'd1;   // paint page A (red/white), one time
    localparam [1:0] P_INIT_B = 2'd2;   // paint page B (blue/green), one time
    localparam [1:0] P_DONE   = 2'd3;   // both pages painted; writer idle

    reg [1:0]  p_state;
    reg        p_init_done;
    reg [8:0]  p_row;                 // current target row
    reg [9:0]  p_x;                   // byte offset within the row
    reg [19:0] p_addr;
    reg        p_adv;                 // deferred advance pending
    reg        p_page;                // page the pattern writer paints

    wire p_active = (p_state == P_INIT) || (p_state == P_INIT_B);
    wire p_cmd_wr = p_active && idle && ~refresh_req && !f_active && !eng_req;

    assign wr   = p_cmd_wr;
    assign wr32 = e_cmd && eng_wr;
    assign din32 = eng_din32;
    assign dqm32 = eng_dqm;
    // Page bit (Stage 9): the fill reads the active display page; the
    // pattern writer targets its own page during init.  Page A = byte 0,
    // page B = 0x080000 (addr[19]).  Page-relative offsets stay under 2^19
    // (307200 bytes per page), so f_addr/p_addr bit 19 is always zero.
    //
    // One-cycle selection hold: sdram_ctrl latches the column address (and
    // off/addr[1:0]) at T_RCD, one cycle AFTER the accept edge.  Each master
    // holds its own address registers for that cycle (f_adv / p_adv / the
    // engine's e_hold), but the live request signals drop as soon as the
    // controller goes busy -- without the hold the mux would fall through to
    // the pattern writer's frozen address and every non-pattern op would
    // read/write the wrong column (invisible while all Stage 8/9 content
    // was row-solid, glaring with Stage 11 sprite data).
    reg sel_fill, sel_eng;
    always @(posedge clk_63) begin
        if (rst_63) begin
            sel_fill <= 1'b0;
            sel_eng  <= 1'b0;
        end else begin
            sel_fill <= f_cmd_rd;
            sel_eng  <= e_cmd;
        end
    end

    // f_addr is in legacy pixel units. Eight RGB565 pairs advance 16 pixels.
    wire [22:0] display_addr = wide ? {1'b1,photo16,photo16 ? 1'b0 : page_fill,f_addr[18:0],1'b0} :
        MEDIA && view[2] ?
        {3'b011, (|view[1:0] ? view[1:0] : {1'b0,f_addr[18]}), f_addr[17:0]} :
        {3'b000, page_fill, f_addr[18:0]};
    assign addr = (f_cmd_rd || sel_fill) ? display_addr
                : (e_cmd    || sel_eng)  ? eng_addr
                                         : {3'b000, p_page,     p_addr[18:0]};

    // Content: static solid halves, instantly distinguishable so a page
    // flip is unambiguous ??page A: red top / white bottom; page B: blue
    // top / green bottom.  Row >= 240 = bit8 set (256..479) or the
    // 0xF-prefixed rows (240..255).  Solid fields also make any tear
    // glaring (a displaced boundary line inside a solid region).
    wire        p_bottom = p_row[8] | (p_row[7:4] == 4'hF);
    wire [7:0]  p_color  = p_page ? (p_bottom ? 8'h1C : 8'h03)
                                  : (p_bottom ? 8'hFF : 8'hE0);
    assign din = p_color;

    assign fb_ready = p_init_done;

    always @(posedge clk_63) begin
        if (rst_63) begin
            p_state     <= P_BOOT;
            p_init_done <= 1'b0;
            p_row       <= 9'd0;
            p_x         <= 10'd0;
            p_addr      <= 20'd0;
            p_adv       <= 1'b0;
            p_page      <= 1'b0;
        end else begin
            // Deferred advance for byte writes.  The LAST byte of a row is
            // detected here (p_x==639 at its advance), which is exactly
            // one cycle after its write was accepted.
            if (p_adv) begin
                p_adv <= 1'b0;
                if (p_x == 10'd639) begin
                    p_x <= 10'd0;
                    if (p_row == 9'd479) begin
                        p_row  <= 9'd0;
                        p_addr <= 20'd0;
                        if (p_state == P_INIT) begin
                            p_page  <= 1'b1;      // page A done -> page B
                            p_state <= P_INIT_B;
                        end else begin
                            p_init_done <= 1'b1;  // page B done -> idle
                            p_state     <= P_DONE;
                        end
                    end else begin
                        p_row  <= p_row + 9'd1;
                        // (p_row+1)*640 = ((p_row+1)<<9) + ((p_row+1)<<7)
                        p_addr <= ({p_row, 9'b0} + {p_row, 7'b0})
                                + 20'd640;
                    end
                end else begin
                    p_x    <= p_x + 10'd1;
                    p_addr <= p_addr + 20'd1;
                end
            end

            case (p_state)
                P_BOOT: begin
                    if (idle) begin         // controller configured
                        p_state <= P_INIT;
                        p_row   <= 9'd0;
                        p_x     <= 10'd0;
                        p_addr  <= 20'd0;
                    end
                end

                default: ;  // P_INIT / P_INIT_B: writes issue combinationally;
                            // P_DONE: writer permanently idle
            endcase

            if (p_cmd_wr)
                p_adv <= 1'b1;
        end
    end

endmodule


