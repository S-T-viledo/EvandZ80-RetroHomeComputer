`timescale 1ns / 1ps

module z80_gpu_unified_top #(
    parameter HOST_RESET_ENABLE = 1'b1
) (
    input  wire       clk_27m,
    input  wire       reset_button,
    inout  wire [7:0] host_data,
    input  wire [3:0] host_addr,
    input  wire       host_cs_n,
    input  wire       host_rd_n,
    input  wire       host_wr_n,
    input  wire       host_reset_n,
    output wire       wait_assert,
    output wire       int_assert,
    // embedded co-packaged SDRAM — "magic" names, auto-bound by Gowin TD
    inout  wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0]  O_sdram_ba,
    output wire        O_sdram_cs_n,
    output wire        O_sdram_wen_n,
    output wire        O_sdram_ras_n,
    output wire        O_sdram_cas_n,
    output wire        O_sdram_clk,
    output wire        O_sdram_cke,
    output wire [3:0]  O_sdram_dqm,
    // onboard HDMI (TMDS differential pairs)
    output wire [2:0]  tmds_d,
    output wire        spi_clk, spi_cs, spi_mosi,
    input  wire        spi_miso,
    output wire        i2s_bclk, i2s_lrclk, i2s_din, pa_sd_en,
    output wire        tmds_clk
);

    // ------------------------------------------------------------------
    // Clocks and resets
    // ------------------------------------------------------------------
    wire clk_sys;      // 126 MHz
    wire clk_63;       // 63 MHz
    wire pll_locked;
    wire reset;
    wire reset_request;
    wire rst_63;
    wire pixel_ce;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire active_video;
    wire hsync;
    wire vsync;
    wire frame_start;
    wire [7:0] rgb332;
    wire       vram_ready;
    wire       vram_write_en;
    wire [11:0] vram_write_addr;
    wire [31:0] vram_write_data;
    wire [6:0]  hbi_cur_col;
    wire [4:0]  hbi_cur_row;
    wire        scroll_req, scroll_busy;
    wire [31:0] scroll_cell;
    wire [7:0] host_read_data;
    wire       host_read_oe;
    wire       mode_req;
    reg        mode_active;
    wire       page_req;
    reg        page_active;
    wire       fb_ready_63;
    wire       fb_ready;
    wire [7:0] gfx_rgb332;
    wire       cmd_push;
    wire [7:0] cmd_data;
    wire       curs_wr_x_lo;
    wire       curs_wr_x_hi;
    wire       curs_wr_y_lo;
    wire       curs_wr_y_hi;
    wire       curs_wr_ctl;
    wire       curs_wr_data;
    wire       curs_wr_ptr;
    wire [7:0] curs_data;
    wire [7:0] curs_ptr_lo;
    wire [7:0] curs_ptr_hi_en;
    wire       cmd_flush;
    wire       cmd_clrerr;
    wire [7:0] cmd_free_lo;
    wire       cmd_free_hi;
    wire [2:0] cmd_phase;
    wire       cmd_flush_ack;
    wire       cmd_fifo_error;
    wire       cmd_cmd_done;
    wire [23:0] cmd_last_tag;
    wire [15:0] cmd_retired;
    wire       vblank;
    wire        eng_start, eng_word_v, eng_end;
    wire [7:0]  eng_op;
    wire [23:0] eng_hdr;
    wire [39:0] eng_word;
    wire        eng_hold, eng_busy, eng_err, eng_clr;
    wire        eng_req, eng_wr, eng_ack, eng_ready, draw_page_w;
    wire raw_req, raw_wr, raw_ack, raw_ready, read8, overlay;
    wire [22:0] raw_addr;
    wire [31:0] raw_din32, raw_dout32;
    wire [3:0] raw_dqm;
    wire [15:0] gfx_rgb565;
    wire [22:0] eng_addr;
    wire [31:0] eng_din32, eng_dout32;
    wire [3:0]  eng_dqm;

    assign vblank = ~active_video;

    assign reset_request = reset_button |
                           (HOST_RESET_ENABLE && !host_reset_n);
    assign host_data = host_read_oe ? host_read_data : 8'bz;

    assign wait_assert = 1'b0;
    assign int_assert  = 1'b0;

    gpu_pll pll (
        .clk_27m (clk_27m),
        .clk_sys (clk_sys),
        .clk_63  (clk_63),
        .locked  (pll_locked)
    );

    reset_controller reset_ctl (
        .clk          (clk_sys),
        .pll_locked   (pll_locked),
        .reset_button (reset_request),
        .reset        (reset)
    );

    reset_controller #(.RELEASE_CYCLES(16)) reset_ctl_63 (
        .clk          (clk_63),
        .pll_locked   (pll_locked),
        .reset_button (reset_request),
        .reset        (rst_63)
    );

    pixel_enable pixel_clock_enable (
        .clk      (clk_sys),
        .reset    (reset),
        .pixel_ce (pixel_ce)
    );

    vga_timing_640x480 timing (
        .clk          (clk_sys),
        .reset        (reset),
        .pixel_ce     (pixel_ce),
        .pixel_x      (pixel_x),
        .pixel_y      (pixel_y),
        .active_video (active_video),
        .hsync        (hsync),
        .vsync        (vsync),
        .frame_start  (frame_start)
    );

    // ------------------------------------------------------------------
    // SDRAM domain
    // ------------------------------------------------------------------
    ODDR u_oddr_sdram_clk (
        .Q0  (O_sdram_clk),
        .Q1  (),
        .D0  (1'b0),
        .D1  (1'b1),
        .TX  (1'b0),
        .CLK (clk_63)
    );

    wire        ram_rd, ram_wr, ram_refresh, ram_busy, ram_ready;
    wire [22:0] ram_addr;
    wire [7:0]  ram_din;
    wire [31:0] ram_dout32;
    wire        ram_wr32;
    wire [31:0] ram_din32;
    wire [3:0]  ram_dqm32;
    // The write column is issued one cycle after acceptance (T_RCD=1).
    // Sample its lane mask with the request rather than at the I/O cell.
    reg [3:0] column_mask;
    always @(posedge clk_63) column_mask <= ram_dqm32;

    sdram_ctrl #(
        .FREQ (63_000_000)
    ) u_sdram (
        .SDRAM_DQ   (IO_sdram_dq),
        .SDRAM_A    (O_sdram_addr),
        .SDRAM_BA   (O_sdram_ba),
        .SDRAM_nCS  (O_sdram_cs_n),
        .SDRAM_nWE  (O_sdram_wen_n),
        .SDRAM_nRAS (O_sdram_ras_n),
        .SDRAM_nCAS (O_sdram_cas_n),
        .SDRAM_CLK  (),
        .SDRAM_CKE  (O_sdram_cke),
        .SDRAM_DQM  (O_sdram_dqm),
        .clk        (clk_63),
        .clk_sdram  (1'b0),
        .resetn     (~rst_63),
        .rd         (ram_rd), .read8(read8),
        .wr         (ram_wr),
        .refresh    (ram_refresh),
        .addr       (ram_addr),
        .din        (ram_din),
        .wr32       (ram_wr32),
        .din32      (ram_din32),
        .dqm32      (column_mask),
        .dout       (),
        .dout32     (ram_dout32),
        .data_ready (ram_ready),
        .busy       (ram_busy)
    );

    wire [7:0] ai, ad, echo, command, argument, status, pointer;
    wire iw, dw, cw, aw, sample_tick, commit, media_req, accepted;
    wire [2:0] view;
    wire still;
    wire [1:0] media_check;
    reg [1:0] check_meta,check_sys;
    always @(posedge clk_sys) begin
        check_meta <= media_check;
        check_sys <= check_meta;
    end
    wire [22:0] media_addr;
    wire [31:0] media_word;
    wire signed [15:0] pcm, mix;
    // 4Ah 14h/15h choose the host framebuffer format independently of TF.
    wire format_cmd = command[7:1] == 7'h0a;
    reg want16, gfx16, applied16, meta16, show16;
    reg [1:0] format_sync;
    always @(posedge clk_sys)
        if (reset) want16 <= 0;
        else if (cw && format_cmd) want16 <= !command[0];
    always @(posedge clk_63) begin
        format_sync <= rst_63 ? 0 : {format_sync[0],want16};
        if (rst_63) begin
            gfx16 <= 0;
            applied16 <= 0;
        end else if (commit) begin
            gfx16 <= format_sync[1];
            applied16 <= view == 1 || (view == 0 && format_sync[1]);
        end
    end
    always @(posedge clk_sys) begin
        meta16 <= applied16;
        if (reset) show16 <= 0;
        else if (pixel_y == 480) show16 <= meta16;
    end

    fb565_bridge bridge(
        .clk(clk_63),.rst(rst_63),.wide(gfx16),
        .req(raw_req),.wr(raw_wr),.addr(raw_addr),.data(raw_din32),.mask(raw_dqm),
        .ack(raw_ack),.ready(raw_ready),.result(raw_dout32),
        .bus_req(eng_req),.bus_wr(eng_wr),.bus_addr(eng_addr),.bus_data(eng_din32),
        .bus_mask(eng_dqm),.bus_ack(eng_ack),.bus_ready(eng_ready),.bus_result(eng_dout32));
    wire sector_pop;
    wire [7:0] sector_data;
    unified_media media(
        .sector_pop(sector_pop), .sector_data(sector_data),
        .sys(clk_sys), .reset(reset), .clk(clk_63), .rst(rst_63),
        .command(command), .cw(cw && !format_cmd), .argument(argument), .aw(aw),
        .status(status), .pointer(pointer), .fb_ready(fb_ready_63),
        .spi_clk(spi_clk), .spi_cs(spi_cs), .spi_mosi(spi_mosi), .spi_miso(spi_miso),
        .sample_tick(sample_tick), .pcm(pcm), .view(view), .commit(commit),
        .still(still), .req(media_req), .ack(accepted && media_req), .addr(media_addr), .word_out(media_word));
    mini_psg sound(.clk(clk_sys), .rst(reset), .iw(iw), .dw(dw), .ai(ai),
        .ad(ad), .echo(echo), .pcm(pcm), .mix(mix));
    i2s_tx tx(.clk(clk_sys), .reset(reset), .sample_l(mix), .sample_r(mix),
        .sample_tick(sample_tick), .bclk(i2s_bclk), .lrclk(i2s_lrclk), .din(i2s_din));
    assign pa_sd_en = !reset;

    // Hold the selected address through SDRAM T_RCD, even if the other
    // master requests a transfer on the next clock.
    reg hold_engine, hold_media;
    always @(posedge clk_63) hold_engine <= !rst_63 && eng_ack;
    always @(posedge clk_63) hold_media <= !rst_63 && accepted && media_req;
    wire use_media = hold_media || (media_req && !hold_engine);
    assign eng_ack = accepted && !use_media;
    reg visible, visible_meta, applied;
    always @(posedge clk_63)
        if (rst_63) applied <= 0;
        else if (commit) applied <= |view;
    always @(posedge clk_sys) begin
        visible_meta <= applied;
        if (reset) visible <= 0;
        else if (pixel_y == 480) visible <= visible_meta;
    end
    sdram_framebuffer_scanout #(.MEDIA(1),.RGB565(1),.SCROLL(1)) scanout (
        .scroll_write(eng_start && eng_op == 8'h13),
        .scroll_data(eng_hdr), .graphics(mode_active),
        .media_addr(media_addr), .media_data(media_word),
        .gfx16(gfx16), .read8(read8), .gfx_rgb565(gfx_rgb565),
        .media_write(media_req && (media_addr[22] || media_addr[20])), .media_still(still), .media_check(media_check),
        .media_view(view), .frame_commit(commit),
        .clk_63     (clk_63),
        .rst_63     (rst_63),
        .rd         (ram_rd),
        .wr         (ram_wr),
        .wr32       (ram_wr32),
        .din32      (ram_din32),
        .dqm32      (ram_dqm32),
        .refresh    (ram_refresh),
        .addr       (ram_addr),
        .din        (ram_din),
        .busy       (ram_busy),
        .data_ready (ram_ready),
        .dout32     (ram_dout32),
        .eng_req    (media_req || eng_req),
        .eng_wr     (use_media || eng_wr),
        .eng_addr   (use_media ? media_addr : eng_addr),
        .eng_din32  (use_media ? media_word : eng_din32),
        .eng_dqm    (use_media ? 4'b0 : eng_dqm),
        .eng_ack    (accepted),
        .eng_ready  (eng_ready),
        .eng_dout32 (eng_dout32),
        .draw_page  (draw_page_w),
        .fb_ready   (fb_ready_63),
        .clk_126    (clk_sys),
        .rst_126    (reset),
        .pixel_ce   (pixel_ce),
        .pixel_x    (pixel_x),
        .pixel_y    (pixel_y),
        .page_req   (page_req),
        .gfx_rgb332 (gfx_rgb332)
    );

    reg fb_ready_meta, fb_ready_sync;
    always @(posedge clk_sys) begin
        if (reset) begin
            fb_ready_meta <= 1'b0;
            fb_ready_sync <= 1'b0;
        end else begin
            fb_ready_meta <= fb_ready_63;
            fb_ready_sync <= fb_ready_meta;
        end
    end
    assign fb_ready = fb_ready_sync;

    always @(posedge clk_sys) begin
        if (reset) begin
            mode_active <= 1'b0;
        end else if (frame_start) begin
            mode_active <= mode_req;
        end
    end

    reg page_fill_meta;
    always @(posedge clk_sys) begin
        if (reset) begin
            page_fill_meta <= 1'b0;
            page_active    <= 1'b0;
        end else begin
            page_fill_meta <= ~draw_page_w;
            page_active    <= page_fill_meta;
        end
    end

    blit_engine #(.ENABLE_VOXEL(1)) engine (
        .clk_63      (clk_63),
        .rst_63      (rst_63),
        .cmd_start   (eng_start),
        .cmd_op      (eng_op),
        .cmd_hdr     (eng_hdr),
        .cmd_word_v  (eng_word_v),
        .cmd_word    (eng_word),
        .cmd_end     (eng_end),
        .cmd_hold    (eng_hold),
        .engine_busy (eng_busy),
        .engine_err  (eng_err),
        .err_clr     (eng_clr),
        .e_req       (raw_req),
        .e_wr        (raw_wr),
        .e_addr      (raw_addr),
        .e_din32     (raw_din32),
        .e_dqm       (raw_dqm),
        .e_ack       (raw_ack),
        .e_ready     (raw_ready),
        .e_rdata     (raw_dout32),
        .draw_page   (draw_page_w)
    );

    gfx_command_fifo cmd_fifo (
        .clk_126      (clk_sys),
        .rst_126      (reset),
        .push         (cmd_push),
        .push_data    (cmd_data),
        .flush_req    (cmd_flush),
        .clr_err      (cmd_clrerr),
        .free_lo      (cmd_free_lo),
        .free_hi      (cmd_free_hi),
        .byte_phase   (cmd_phase),
        .flush_ack    (cmd_flush_ack),
        .fifo_error   (cmd_fifo_error),
        .cmd_done     (cmd_cmd_done),
        .last_tag     (cmd_last_tag),
        .retire_count (cmd_retired),
        .clk_63       (clk_63),
        .rst_63       (rst_63),
        .cmd_start     (eng_start),
        .cmd_op        (eng_op),
        .cmd_hdr       (eng_hdr),
        .cmd_word_v    (eng_word_v),
        .cmd_word      (eng_word),
        .cmd_end       (eng_end),
        .cmd_hold      (eng_hold),
        .engine_busy   (eng_busy),
        .engine_err    (eng_err),
        .err_clr_pulse (eng_clr)
    );

    host_bus_interface host_interface (
        .clk             (clk_sys),
        .reset           (reset),
        .host_data_in    (host_data),
        .host_addr       (host_addr),
        .host_cs_n       (host_cs_n),
        .host_rd_n       (host_rd_n),
        .host_wr_n       (host_wr_n),
        .vram_init_done  (vram_ready),
        .fb_ready        (fb_ready),
        .mode_active     (mode_active),
        .mode_req        (mode_req),
        .page_active     (page_active),
        .page_req        (page_req),
        .cmd_push        (cmd_push),
        .cmd_data        (cmd_data),
        .cmd_flush       (cmd_flush),
        .cmd_clrerr      (cmd_clrerr),
        .cmd_free_lo     (cmd_free_lo),
        .cmd_free_hi     (cmd_free_hi),
        .cmd_phase       (cmd_phase),
        .cmd_flush_ack   (cmd_flush_ack),
        .cmd_fifo_error  (cmd_fifo_error),
        .cmd_cmd_done    (cmd_cmd_done),
        .cmd_last_tag    (cmd_last_tag),
        .cmd_retired     (cmd_retired),
        .vblank          (vblank),
        .scroll_busy     (scroll_busy),
        .scroll_cell     (scroll_cell),
        .scroll_req      (scroll_req),
        .cur_col         (hbi_cur_col),
        .cur_row         (hbi_cur_row),
        .vram_write_en   (vram_write_en),
        .vram_write_addr (vram_write_addr),
        .vram_write_data (vram_write_data),
        .curs_wr_x_lo    (curs_wr_x_lo),
        .curs_wr_x_hi    (curs_wr_x_hi),
        .curs_wr_y_lo    (curs_wr_y_lo),
        .curs_wr_y_hi    (curs_wr_y_hi),
        .curs_wr_ctl     (curs_wr_ctl),
        .curs_wr_data    (curs_wr_data),
        .curs_wr_ptr     (curs_wr_ptr),
        .curs_data       (curs_data),
        .curs_ptr_lo     (curs_ptr_lo),
        .curs_ptr_hi_en  (curs_ptr_hi_en),
        .audio_index(ai), .audio_index_wr(iw), .audio_data(ad), .audio_data_wr(dw),
        .audio_status({7'b0,!reset}), .audio_echo(echo),
        .sd_cmd(command), .sd_cmd_wr(cw), .sd_arg(argument), .sd_arg_wr(aw),
        .sd_status({show16,status[6:0]}), .sd_arg_ptr(pointer), .sd_data_in(sector_data), .sd_data_rd(sector_pop),
        .sd_result({check_sys,status[5:0]}),
        .host_read_data  (host_read_data),
        .host_read_oe    (host_read_oe)
    );

    text_mode_renderer text_renderer (
        .clk          (clk_sys),
        .reset        (reset),
        .host_write_en   (vram_write_en),
        .host_write_addr (vram_write_addr),
        .host_write_data (vram_write_data),
        .frame_start  (frame_start),
        .cursor_col   (hbi_cur_col),
        .cursor_row   (hbi_cur_row),
        .cursor_en    (1'b1),
        .scroll_req   (scroll_req),
        .scroll_cell  (scroll_cell),
        .scroll_busy  (scroll_busy),
        .pixel_x      (pixel_x),
        .pixel_y      (pixel_y),
        .active_video (active_video),
        .rgb332       (rgb332),
        .vram_ready   (vram_ready)
    );

    wire [7:0] gfx_curs;
    hw_cursor cursor (
        .clk         (clk_sys),
        .reset       (reset),
        .wr_x_lo     (curs_wr_x_lo),
        .wr_x_hi     (curs_wr_x_hi),
        .wr_y_lo     (curs_wr_y_lo),
        .wr_y_hi     (curs_wr_y_hi),
        .wr_ctl      (curs_wr_ctl),
        .wr_data     (curs_wr_data),
        .wr_ptr      (curs_wr_ptr),
        .data_in     (curs_data),
        .ptr_lo      (curs_ptr_lo),
        .ptr_hi_en   (curs_ptr_hi_en),
        .frame_start (frame_start),
        .pixel_x     (pixel_x),
        .pixel_y     (pixel_y),
        .gfx_in      (gfx_rgb332),
        .overlay(overlay), .gfx_out     (gfx_curs)
    );

    wire [7:0] rgb332_muxed = visible ? gfx_rgb332 : mode_active ? gfx_curs : rgb332;

    // ------------------------------------------------------------------
    unified_hdmi hdmi (
        .pixel_ce (pixel_ce),
        .clk      (clk_sys),
        .reset    (reset),
        .rgb332   (rgb332_muxed), .rgb565(gfx_rgb565),
        .wide(show16 && (visible || (mode_active && !overlay))),
        .de       (active_video),
        .hs       (hsync),
        .vs       (vsync),
        .tmds_d   (tmds_d),
        .tmds_clk (tmds_clk)
    );

endmodule

// Only legacy framebuffer accesses are widened. Latch both halves before
// issuing the first one so a page flip cannot split a logical word.
module fb565_bridge(
    input wire clk,rst,wide,req,wr,
    input wire [22:0] addr, input wire [31:0] data, input wire [3:0] mask,
    output wire ack,ready, output wire [31:0] result,
    output wire bus_req,bus_wr, output wire [22:0] bus_addr,
    output wire [31:0] bus_data, output wire [3:0] bus_mask,
    input wire bus_ack,bus_ready, input wire [31:0] bus_result);
    function [15:0] expand(input [7:0] c);
        expand = {c[7:5],c[7:6],{2{c[4:2]}},{2{c[1:0]}},c[1]};
    endfunction
    function [7:0] shrink(input [15:0] c);
        shrink = {c[15:13],c[10:8],c[4:3]};
    endfunction
    localparam IDLE=0, FIRST=1, HOLD=2, LOW=3, SECOND=4, LAST=5, HIGH=6, RETURN=7;
    reg [2:0] state;
    reg [17:0] base;
    reg [31:0] pixels, packed_read;
    reg [3:0] lanes;
    reg writing;
    wire split = wide && addr[22:20]==0;
    wire active = state != IDLE;
    wire upper = state == SECOND || state == LAST || state == HIGH;
    wire [15:0] pair = upper ? pixels[31:16] : pixels[15:0];
    wire [1:0] enables = upper ? lanes[3:2] : lanes[1:0];
    assign bus_req = active ? state==FIRST || state==SECOND : req && !split;
    assign bus_addr = active ? {2'b10,base,upper,2'b00} : addr;
    assign bus_data = active ? {expand(pair[15:8]),expand(pair[7:0])} : data;
    assign bus_mask = active ? {{2{enables[1]}},{2{enables[0]}}} : mask;
    assign bus_wr = active ? writing : wr;
    assign ack = bus_ack && (!active || state==SECOND);
    assign ready = active ? state==RETURN : bus_ready;
    assign result = active ? packed_read : bus_result;
    always @(posedge clk) begin
        if (rst) state <= IDLE;
        else case (state)
            IDLE: if (req && split) begin
                base <= addr[19:2];
                pixels <= data;
                lanes <= mask;
                writing <= wr;
                state <= FIRST;
            end
            FIRST: if (bus_ack) state <= writing ? HOLD : LOW;
            HOLD: state <= SECOND;
            LOW: if (bus_ready) begin
                packed_read[15:0] <= {shrink(bus_result[31:16]),shrink(bus_result[15:0])};
                state <= SECOND;
            end
            SECOND: if (bus_ack) state <= writing ? LAST : HIGH;
            HIGH: if (bus_ready) begin
                packed_read[31:16] <= {shrink(bus_result[31:16]),shrink(bus_result[15:0])};
                state <= RETURN;
            end
            default: state <= IDLE;
        endcase
    end
endmodule
