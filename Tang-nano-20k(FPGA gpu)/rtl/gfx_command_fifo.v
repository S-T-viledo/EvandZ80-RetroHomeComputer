`timescale 1ns / 1ps

// Stage 10 command FIFO: Z80 byte stream -> 512x40 ring -> parse FSM.
//
// Transport contract (mirrors z80-os/common/hw.inc, the probe model in
// tests/probe_gcmds.py, and apps/src/gcmds.asm -- all four must agree):
//
//   A command is one 40-bit word: {opcode[7:0], len_words[7:0],
//   payload[23:0]}.  len_words counts ADDITIONAL 5-byte words that follow,
//   so a len-0 command is exactly 5 port writes and every command is a
//   whole number of ring words.  The Z80 streams bytes through 46h; the
//   packer groups every 5 bytes into one ring word.  Word alignment makes
//   the "variable-length command crossing the ring boundary" case
//   structural: the ring is a logically continuous byte stream, the
//   consumer never inspects byte lanes, and a command can never straddle
//   a word boundary.
//
//   Ring capacity 512 words, usable 511: the packer refuses to commit a
//   full word once 511 words are stored, so occupancy can never wrap the
//   9-bit pointer arithmetic.  free = 512 - occupied is then exact in
//   [1..512] and overflow is unreachable for a protocol-obeying driver;
//   the ovf latch exists to catch driver bugs, not to be hit.
//
//   Opcodes (Stage 10 test set): 00 NOP (len must be 0), 01 TAG (len 0,
//   payload latched to the readback registers), 02 BULK (skip len words).
//   Anything else, or NOP/TAG with len != 0, latches the sticky parse
//   error and skips len words exactly like the probe model.
//
//   47h bit0 flush: the driver must push nothing between flush and
//   flush_ack.  Both sides then reset their own pointer to 0, which is
//   consistent because the only writer is quiescent during the handshake.
//   Flush resets ring + packer phase + parse state; the diagnostic
//   counters (last_tag, retire_count) survive by design.
//
//   47h bit1 clr_err: clears the sticky error in both domains.
//
// Cross-domain discipline: wr/rd pointers cross as 9-bit gray codes
// through 2FF synchronizers; occupancy computed against the *synchronized*
// opposite pointer is always conservative.  last_tag / retire_count /
// cmd_done / flush_ack / byte_phase / err_parse cross as quasi-static
// levels (the driver reads them only when CMD_DONE is set and nothing is
// in flight), so plain 2FF per bit is coherent.  The 126M/63M pair is
// declared asynchronous in the production SDC (see
// constraints/tang_nano_20k_gpu.sdc, shared with the scanout CDC).
//
// R5 invariant: this module owns no external pins; wait_assert/int_assert
// stay hard-driven low in the top level.
//
// Stage 11: draw opcodes 03-08 (CLEAR/FILL/LINE/BLIT/BLIT_T/STREAM) are
// dispatched verbatim to blit_engine through the cmd_* ports below ??the
// consumer forwards the header (cmd_start + opcode + 3 payload bytes) and
// then the payload words one at a time (cmd_word_v).  STREAM pacing uses
// cmd_hold (the engine accepts one word per SDRAM op); engine_busy gates
// the C_IDLE fetch (plus a one-cycle exec_cool for the launch latency) and
// folds into cmd_done, so "wait until drained" covers engine execution.
// engine_err (sticky, engine domain) merges into FIFO_ERROR bit2; the 47h
// bit1 edge reaches the engine as err_clr_pulse.  cmd_end pulses only for
// the last STREAM word ??the engine's completion marker (a len-0 STREAM
// retires without dispatching, so there is nothing to race).
//
// Stage 12: opcodes 09 CHAR / 0A TEXT join the same dispatch group.  TEXT
// payload words (5 chars each) are paced by cmd_hold exactly like STREAM;
// CHAR and TEXT get NO cmd_end (STREAM-only) ??the engine retires a
// zero-count TEXT at launch and finishes longer runs from its own glyph
// counter, never from end_seen.

module gfx_command_fifo (
    // 126 MHz host/packer side
    input  wire        clk_126,
    input  wire        rst_126,
    input  wire        push,          // one byte (46h write strobe)
    input  wire [7:0]  push_data,
    input  wire        flush_req,     // 47h bit0 strobe
    input  wire        clr_err,       // 47h bit1 strobe
    output wire [7:0]  free_lo,       // free words [7:0]
    output wire        free_hi,       // free words >= 256
    output wire [2:0]  byte_phase,    // packer byte phase 0-4
    output wire        flush_ack,
    output wire        fifo_error,    // sticky, merged both domains
    output wire        cmd_done,
    output wire [23:0] last_tag,      // last retired TAG payload (synced)
    output wire [15:0] retire_count,  // commands retired (synced)
    // 63 MHz consumer side
    input  wire        clk_63,
    input  wire        rst_63,
    // Stage 11: draw-command dispatch to blit_engine (63 MHz side)
    output reg         cmd_start,     // 1-cycle strobe: opcode + header bytes
    output reg  [7:0]  cmd_op,
    output reg  [23:0] cmd_hdr,       // header payload = param bytes 0..2
    output reg         cmd_word_v,    // 1-cycle strobe: one payload word
    output wire [39:0] cmd_word,      // word[39:32] = earliest byte pushed
    output reg         cmd_end,       // 1-cycle strobe: last STREAM word
    input  wire        cmd_hold,      // engine backpressure (STREAM pacing)
    input  wire        engine_busy,   // gates the next-header fetch
    input  wire        engine_err,    // sticky, engine domain
    output wire        err_clr_pulse  // 47h bit1 edge, forwarded to engine
);

    localparam [7:0] OP_NOP  = 8'h00;
    localparam [7:0] OP_TAG  = 8'h01;
    localparam [7:0] OP_BULK = 8'h02;

    // Stage 11 draw opcodes (dispatched to blit_engine, which owns their
    // parameter formats and geometry validation)
    localparam [7:0] OP_CLEAR  = 8'h03;
    localparam [7:0] OP_FILL   = 8'h04;
    localparam [7:0] OP_LINE   = 8'h05;
    localparam [7:0] OP_BLIT   = 8'h06;
    localparam [7:0] OP_BLIT_T = 8'h07;
    localparam [7:0] OP_STREAM = 8'h08;
    localparam [7:0] OP_CHAR   = 8'h09;
    localparam [7:0] OP_TEXT   = 8'h0a;
    localparam [7:0] OP_CJK    = 8'h0e;   // CJK 16x16 glyph from SDRAM font
    localparam [7:0] OP_FONT   = 8'h0f;   // FONT_LOAD: STREAM into font region
    localparam [7:0] OP_CJKT   = 8'h10;   // CJK_TEXT: run of 16x16 glyphs
    localparam [7:0] OP_COPYFB = 8'h0b;
    localparam [7:0] OP_AFILL  = 8'h0c;
    localparam [7:0] OP_RECT   = 8'h0d;
    localparam [7:0] OP_SPRITE = 8'h12;
    localparam [7:0] OP_SCROLL = 8'h13;
    localparam [7:0] OP_RAY    = 8'h20;
    localparam [7:0] OP_RAY2   = 8'h21;
    localparam [7:0] OP_RAY3D  = 8'h22;
    localparam [7:0] OP_RAYH   = 8'h23;
    localparam [7:0] OP_RAYCLR = 8'h24;
    localparam [7:0] OP_VOXSET = 8'h25;
    localparam [7:0] OP_VOX    = 8'h26;
    localparam [7:0] OP_TRI    = 8'h27;
    localparam [7:0] OP_MESH   = 8'h2b;
    localparam [7:0] OP_TILE0  = 8'h2c, OP_TILE1 = 8'h2d;
    localparam [7:0] OP_TEXTRI = 8'h28, OP_TEXEL = 8'h29, OP_MIRROR = 8'h2a;

    localparam [2:0] C_IDLE   = 3'd0;
    localparam [2:0] C_FETCH  = 3'd1;   // BRAM read in flight (registered out)
    localparam [2:0] C_DECODE = 3'd2;
    localparam [2:0] C_SKIP   = 3'd3;
    localparam [2:0] C_EXEC_F = 3'd4;   // Stage 11: wait for ring word
    localparam [2:0] C_EXEC_S = 3'd5;   // Stage 11: forward word to engine

    function [8:0] bin2gray(input [8:0] b);
        bin2gray = b ^ (b >> 1);
    endfunction

    function [8:0] gray2bin(input [8:0] g);
        reg [8:0] b;
        begin
            b[8] = g[8];
            b[7] = g[7] ^ b[8];
            b[6] = g[6] ^ b[7];
            b[5] = g[5] ^ b[6];
            b[4] = g[4] ^ b[5];
            b[3] = g[3] ^ b[4];
            b[2] = g[2] ^ b[3];
            b[1] = g[1] ^ b[2];
            b[0] = g[0] ^ b[1];
            gray2bin = b;
        end
    endfunction

    // ------------------------------------------------------------------
    // Ring memory: true dual-port, write 126 MHz / read 63 MHz.
    // Gowin synthesis infers SDPB from this template (checked in the
    // synthesis report: +2 BSRAM blocks for 512x40).
    // ------------------------------------------------------------------
    reg [39:0] ring_mem [0:511];
    reg [39:0] ring_rdata;

    // ------------------------------------------------------------------
    // Packer side (126 MHz): 5 bytes -> 40-bit word -> ring
    // ------------------------------------------------------------------
    reg [31:0] pack_acc;
    reg [2:0]  pack_phase;      // 0-4
    reg [8:0]  wr_ptr;
    reg        ovf_err;

    // rd pointer as seen from the packer domain (2FF on the gray code).
    // The gray->binary conversion is REGISTERED (one extra 126 MHz stage):
    // the unregistered 8-XOR chain + 9-bit subtract + ">=511" compare + the
    // large free_hi/free_lo fanout (host read mux, wr_stall, packer) missed the
    // 7.94 ns period once the 2D/3D engine grew (Stage 15 timing closure:
    // ~-1.9 ns).  Occupancy is computed from a one-cycle-older rd pointer,
    // which only ever *over*-estimates usage (rd lags upward), so wr_stall
    // stays conservative and the 511-word packer gate keeps free in
    // [1..512]; host free reads are quasi-static polls and tolerate the
    // extra cycle.
    reg  [8:0] rd_gray_meta126, rd_gray_s126;
    reg  [8:0] rd_bin_126;
    always @(posedge clk_126) begin
        if (rst_126) rd_bin_126 <= 9'd0;
        else         rd_bin_126 <= gray2bin(rd_gray_s126);
    end
    wire [8:0] occupied_126  = wr_ptr - rd_bin_126;
    wire       wr_stall      = (occupied_126 >= 9'd511);
    wire       pack_full     = push && (pack_phase == 3'd4);
    wire       ring_we       = pack_full && !wr_stall && !flush_req;

    always @(posedge clk_126) begin
        if (rst_126) begin
            pack_acc   <= 32'd0;
            pack_phase <= 3'd0;
            wr_ptr     <= 9'd0;
            ovf_err    <= 1'b0;
        end else begin
            if (flush_req) begin
                // Driver pushes nothing between flush_req and flush_ack,
                // so no push/flush collision is possible on this bus.
                pack_acc   <= 32'd0;
                pack_phase <= 3'd0;
                wr_ptr     <= 9'd0;
            end else if (push) begin
                pack_acc <= {pack_acc[23:0], push_data};
                if (pack_phase == 3'd4) begin
                    pack_phase <= 3'd0;
                    if (wr_stall)
                        ovf_err <= 1'b1;    // word dropped, bytes consumed
                    else
                        wr_ptr <= wr_ptr + 9'd1;    // commit: advance
                end else begin
                    pack_phase <= pack_phase + 3'd1;
                end
            end
            if (clr_err)
                ovf_err <= 1'b0;
        end
    end

    always @(posedge clk_126) begin
        if (ring_we)
            ring_mem[wr_ptr] <= {pack_acc, push_data};
    end

    // pack_phase crosses as a quasi-static level (read only when quiet)
    reg [2:0] phase_meta, phase_s;
    always @(posedge clk_126) begin
        if (rst_126) begin
            phase_meta <= 3'd0;
            phase_s    <= 3'd0;
        end else begin
            phase_meta <= pack_phase;
            phase_s    <= phase_meta;
        end
    end
    assign byte_phase = phase_s;

    // free words, exact in [1..512] thanks to the 511-word packer gate
    wire [9:0] free_10 = 10'd512 - {1'b0, occupied_126};
    assign free_lo = free_10[7:0];
    // free can be 512 (empty ring, right after a flush) = bit9, so
    // "free >= 256" is bit8 OR bit9, not bit8 alone.
    assign free_hi = free_10[9] | free_10[8];

    // ------------------------------------------------------------------
    // wr pointer -> consumer domain (gray, 2FF)
    // ------------------------------------------------------------------
    reg [8:0] wr_gray_meta63, wr_gray_s63;
    wire [8:0] wr_gray_126 = bin2gray(wr_ptr);
    always @(posedge clk_63) begin
        if (rst_63) begin
            wr_gray_meta63 <= 9'd0;
            wr_gray_s63    <= 9'd0;
        end else begin
            wr_gray_meta63 <= wr_gray_126;
            wr_gray_s63    <= wr_gray_meta63;
        end
    end

    // ------------------------------------------------------------------
    // Flush strobe -> 63M: 2FF sync + edge detect, ack toggle back.
    // The read-side reset itself lives in the FSM block below (one driver
    // per register); this block only owns the toggles.
    // (Registers declared here, before first use, so plain-Verilog
    // simulators can elaborate the forward references.)
    // ------------------------------------------------------------------
    reg       fl_tog;
    reg [1:0] fl_tog_s;
    reg       ack_tog;
    reg [1:0] ack_tog_s;
    reg       flush_ack_r;
    reg       clr_err_s;
    reg       clr_err_d;
    wire      clr_err_sync_edge = clr_err_s & ~clr_err_d;

    wire flush_edge = fl_tog_s[0] ^ fl_tog_s[1];

    always @(posedge clk_63) begin
        if (rst_63) begin
            fl_tog_s <= 2'b00;
            ack_tog  <= 1'b0;
        end else begin
            fl_tog_s <= {fl_tog_s[0], fl_tog};
            if (flush_edge)
                ack_tog <= ~ack_tog;
        end
    end

    // ------------------------------------------------------------------
    // Consumer side (63 MHz): word parse FSM
    // ------------------------------------------------------------------
    reg [8:0]  rd_ptr;
    reg [2:0]  cstate;
    reg [2:0]  settle_cnt;      // fetch freeze after flush (wr_gray settle)
    reg [7:0]  skip_left;
    reg [7:0]  exec_left;       // Stage 11: payload words left to forward
    reg [7:0]  exec_op;         // Stage 11: opcode of the command in flight
    reg        exec_cool;       // Stage 11: 1-cycle gap after a draw retire
    reg        launch_pending;  // delivered to the engine, not yet launched
    reg [23:0] last_tag_r;
    reg [15:0] retired_r;
    reg        err_parse;
    reg        ring_re;

    wire [8:0] rd_gray_63 = bin2gray(rd_ptr);
    wire       empty_63   = (wr_gray_s63 == rd_gray_63);

    always @(posedge clk_63) begin
        if (rst_63) begin
            ring_re    <= 1'b0;
            cmd_start  <= 1'b0;
            cmd_word_v <= 1'b0;
            cmd_end    <= 1'b0;
            exec_left  <= 8'd0;
            exec_op    <= 8'd0;
            exec_cool  <= 1'b0;
            launch_pending <= 1'b0;
            cstate     <= C_IDLE;
            settle_cnt <= 3'd0;
            skip_left  <= 8'd0;
            rd_ptr     <= 9'd0;
            last_tag_r <= 24'd0;
            retired_r  <= 16'd0;
            err_parse  <= 1'b0;
        end else begin
            ring_re    <= 1'b0;
            cmd_start  <= 1'b0;
            cmd_word_v <= 1'b0;
            cmd_end    <= 1'b0;
            if (flush_edge) begin
                // Reset the read side and FREEZE fetches for 8 cycles:
                // wr_gray_s63 still carries the pre-flush value (2FF lag)
                // and empty_63 is momentarily wrong.  Fetching during that
                // window would parse stale ring slot 0 as a command.
                rd_ptr     <= 9'd0;
                cstate     <= C_IDLE;
                skip_left  <= 8'd0;
                settle_cnt <= 3'd7;
            end else begin
                // launch_pending clear: once the engine shows busy the
                // engine_busy term itself holds idle_empty_63 low until
                // the command completes, so the flag's job is done.
                // (Placed before the case so a same-edge dispatch-set
                // wins; busy=1 with a dispatch can't co-occur anyway --
                // the fetch gate blocks while busy.)
                if (engine_busy)
                    launch_pending <= 1'b0;
                if (settle_cnt != 3'd0)
                    settle_cnt <= settle_cnt - 3'd1;
                case (cstate)
                    C_IDLE: begin
                        // exec_cool: one-cycle gap after retiring a draw
                        // command.  engine_busy rises one cycle after the
                        // last forwarded word (pdone latency inside the
                        // engine); without the gap the next header would be
                        // fetched in that window and its cmd_start dropped.
                        exec_cool <= 1'b0;
                        if (!empty_63 && settle_cnt == 3'd0 &&
                            !engine_busy && !exec_cool) begin
                            ring_re <= 1'b1;
                            cstate  <= C_FETCH;
                        end
                    end

                    C_FETCH: begin
                        // ring_rdata captures ring_mem[rd_ptr] at the end
                        // of this cycle (registered BRAM read); parse it
                        // in C_DECODE, one cycle later.
                        cstate <= C_DECODE;
                    end

                    C_DECODE: begin
                        rd_ptr <= rd_ptr + 9'd1;    // header word consumed
                        case (ring_rdata[39:32])
                            OP_NOP: begin
                                if (ring_rdata[31:24] == 8'd0) begin
                                    retired_r <= retired_r + 16'd1;
                                    cstate    <= C_IDLE;
                                end else begin
                                    // skip_left counts the words still to
                                    // eat BESIDES the header: the probe
                                    // model pops the header on skip entry,
                                    // so hardware (header consumed in
                                    // C_DECODE) pops ln-1 more.  Keeps the
                                    // retirement counts identical.
                                    skip_left <= ring_rdata[31:24] - 8'd1;
                                    err_parse <= 1'b1;
                                    cstate    <= C_SKIP;
                                end
                            end
                            OP_TAG: begin
                                if (ring_rdata[31:24] == 8'd0) begin
                                    last_tag_r <= ring_rdata[23:0];
                                    retired_r  <= retired_r + 16'd1;
                                    cstate     <= C_IDLE;
                                end else begin
                                    skip_left <= ring_rdata[31:24] - 8'd1;
                                    err_parse <= 1'b1;
                                    cstate    <= C_SKIP;
                                end
                            end
                            OP_BULK: begin
                                skip_left <= ring_rdata[31:24];
                                cstate    <= C_SKIP;
                            end
                            OP_CLEAR: begin
                                // len-0 by contract: the color rides in the
                                // header payload; the engine self-completes.
                                cmd_start <= 1'b1;
                                cmd_op    <= ring_rdata[39:32];
                                cmd_hdr   <= ring_rdata[23:0];
                                exec_cool <= 1'b1;
                                launch_pending <= 1'b1;
                                retired_r <= retired_r + 16'd1;
                                cstate    <= C_IDLE;
                            end
                            OP_VOXSET, OP_RAYCLR, OP_SCROLL, OP_TEXEL: begin
                                // RAY_CLEAR is a zero-length command.  It
                                // still dispatches once so the engine can
                                // reset its per-column depth RAM.
                                if (ring_rdata[31:24] == 8'd0) begin
                                    cmd_start <= 1'b1;
                                    cmd_op    <= ring_rdata[39:32];
                                    cmd_hdr   <= ring_rdata[23:0];
                                    exec_cool <= 1'b1;
                                    launch_pending <= 1'b1;
                                    retired_r <= retired_r + 16'd1;
                                    cstate    <= C_IDLE;
                                end else begin
                                    skip_left <= (ring_rdata[39:32] != OP_RAYCLR) ?
                                                 ring_rdata[31:24] : ring_rdata[31:24] - 8'd1;
                                    err_parse <= 1'b1;
                                    cstate    <= C_SKIP;
                                end
                            end
                            OP_FILL, OP_LINE, OP_BLIT, OP_BLIT_T, OP_SPRITE, OP_TRI, OP_TEXTRI, OP_MIRROR, OP_MESH,
                            OP_TILE0, OP_TILE1,
                            OP_CHAR, OP_TEXT, OP_CJK, OP_CJKT, OP_RAY, OP_RAY2, OP_RAY3D, OP_RAYH, OP_COPYFB, OP_AFILL, OP_RECT, OP_VOX: begin
                                exec_cool <= 1'b1;
                                if ((ring_rdata[39:32] == OP_VOX || ring_rdata[39:32] == OP_SPRITE ||
                                     ring_rdata[39:32] == OP_TRI || ring_rdata[39:32] == OP_TEXTRI ||
                                     ring_rdata[39:32] == OP_MIRROR || ring_rdata[39:32] == OP_MESH ||
                                     ring_rdata[39:32] == OP_TILE0 || ring_rdata[39:32] == OP_TILE1)
                                    && ring_rdata[31:24] != 8'd2) begin
                                    skip_left <= ring_rdata[31:24];
                                    err_parse <= 1'b1;
                                    cstate    <= C_SKIP;
                                end else if (ring_rdata[31:24] == 8'd0) begin
                                    // Malformed len: the parameter block can
                                    // never complete, so the engine would sit
                                    // in param collection until the next
                                    // cmd_start.  Retire the stub, engine
                                    // never sees it.
                                    retired_r <= retired_r + 16'd1;
                                    cstate    <= C_IDLE;
                                end else begin
                                    cmd_start <= 1'b1;
                                    cmd_op    <= ring_rdata[39:32];
                                    cmd_hdr   <= ring_rdata[23:0];
                                    exec_op   <= ring_rdata[39:32];
                                    exec_left <= ring_rdata[31:24];
                                    launch_pending <= 1'b1;
                                    cstate    <= C_EXEC_F;
                                end
                            end
                            OP_STREAM, OP_FONT: begin
                                exec_cool <= 1'b1;
                                if (ring_rdata[31:24] == 8'd0) begin
                                    // No-op upload: retire without dispatching
                                    // (nothing to race with cmd_end).
                                    retired_r <= retired_r + 16'd1;
                                    cstate    <= C_IDLE;
                                end else begin
                                    cmd_start <= 1'b1;
                                    cmd_op    <= ring_rdata[39:32];
                                    cmd_hdr   <= ring_rdata[23:0];
                                    exec_op   <= ring_rdata[39:32];
                                    exec_left <= ring_rdata[31:24];
                                    launch_pending <= 1'b1;
                                    cstate    <= C_EXEC_F;
                                end
                            end
                            default: begin
                                // unknown opcode.  ln==0 (a corrupted TAG)
                                // would underflow the -1: retire the bare
                                // header instead -- the sticky error makes
                                // the driver bail either way.
                                skip_left <= (ring_rdata[31:24] == 8'd0) ?
                                             8'd0 : ring_rdata[31:24] - 8'd1;
                                err_parse <= 1'b1;
                                cstate    <= C_SKIP;
                            end
                        endcase
                    end

                    C_SKIP: begin
                        if (skip_left == 8'd0) begin
                            retired_r <= retired_r + 16'd1;
                            cstate    <= C_IDLE;
                        end else if (!empty_63) begin
                            rd_ptr <= rd_ptr + 9'd1;
                            if (skip_left == 8'd1) begin
                                skip_left <= 8'd0;
                                retired_r <= retired_r + 16'd1;
                                cstate    <= C_IDLE;
                            end else begin
                                skip_left <= skip_left - 8'd1;
                            end
                        end
                    end

                    // Stage 11: forward payload words to the engine, one per
                    // SDRAM op pace.  cmd_hold is sampled in C_EXEC_F one
                    // cycle before the word goes out in C_EXEC_S.  The
                    // engine's cmd_hold covers BOTH the busy window and the
                    // accept cycle itself (cmd_word_v high, engine still
                    // showing S_READY but leaving at this edge) ??without
                    // the accept-cycle term this C_EXEC_F fires on the very
                    // cycle the engine consumes the previous word, and the
                    // next strobe lands on an engine already in S_FONT
                    // (TEXT >= 2 batches wedged; RTL-sim finding, Stage 12).
                    C_EXEC_F: if (!empty_63 && !cmd_hold) begin
                        ring_re <= 1'b1;
                        cstate  <= C_EXEC_S;
                    end

                    C_EXEC_S: begin
                        rd_ptr     <= rd_ptr + 9'd1;
                        cmd_word_v <= 1'b1;
                        exec_left  <= exec_left - 8'd1;
                        if (exec_left == 8'd1) begin
                            if (exec_op == OP_STREAM || exec_op == OP_FONT)
                                cmd_end <= 1'b1;    // engine completion marker
                            exec_cool <= 1'b1;
                            launch_pending <= 1'b1;
                            retired_r <= retired_r + 16'd1;
                            cstate    <= C_IDLE;
                        end else begin
                            cstate <= C_EXEC_F;
                        end
                    end

                    default: cstate <= C_IDLE;
                endcase
            end

            if (clr_err_sync_edge)
                err_parse <= 1'b0;
        end
    end

    always @(posedge clk_63) begin
        if (ring_re)
            ring_rdata <= ring_mem[rd_ptr];
    end

    // Stage 11: payload words forward verbatim to blit_engine (the engine
    // unpacks the byte lanes; word[39:32] is the earliest byte pushed).
    assign cmd_word = ring_rdata;

    // ------------------------------------------------------------------
    // rd pointer -> packer domain (gray, 2FF); occupancy there gates
    // ------------------------------------------------------------------
    always @(posedge clk_126) begin
        if (rst_126) begin
            rd_gray_meta126 <= 9'd0;
            rd_gray_s126    <= 9'd0;
        end else begin
            // rd_gray_63 is combinational in the 63M domain; crossing the
            // gray code (one bit flips per increment) through 2FF is the
            // standard async-FIFO structure -- never sample the binary
            // counter across domains.
            rd_gray_meta126 <= rd_gray_63;
            rd_gray_s126    <= rd_gray_meta126;
        end
    end

    // ------------------------------------------------------------------
    // Flush handshake: strobe 126M -> toggle -> 63M resets rd side ->
    // ack toggle -> 126M raises flush_ack until the next flush_req.
    // ------------------------------------------------------------------
    // (see the 63M sync block above for the register declarations)
    always @(posedge clk_126) begin
        if (rst_126) begin
            fl_tog <= 1'b0;
        end else begin
            if (flush_req)
                fl_tog <= ~fl_tog;
        end
    end

    // (the 63M side of this handshake -- 2FF sync, edge detect, ack toggle,
    // and the read-side reset it triggers -- lives directly above the
    // consumer FSM; a second always block here would double-drive
    // settle_cnt / rd_ptr / cstate / skip_left / ring_re.)

    always @(posedge clk_126) begin
        if (rst_126) begin
            ack_tog_s   <= 2'b00;
            flush_ack_r <= 1'b0;
        end else begin
            ack_tog_s <= {ack_tog_s[0], ack_tog};
            if (flush_req)
                flush_ack_r <= 1'b0;    // new request: drop the stale ack
            else if (ack_tog_s[0] != ack_tog_s[1])
                flush_ack_r <= 1'b1;    // 63M side finished: raise until next
        end
    end
    assign flush_ack = flush_ack_r;

    // clr_err strobe -> 63M (sticky parse error lives there)
    always @(posedge clk_63) begin
        if (rst_63) begin
            clr_err_s <= 1'b0;
            clr_err_d <= 1'b0;
        end else begin
            clr_err_s <= clr_err;
            clr_err_d <= clr_err_s;
        end
    end
    // clr_err_sync_edge declared with the 63M sync block above.

    // Stage 11: the 47h bit1 edge doubles as the engine's sticky-error
    // clear; engine_err crosses back into the packer domain as a
    // quasi-static level and merges into FIFO_ERROR bit2.
    assign err_clr_pulse = clr_err_sync_edge;

    reg  err_e_meta, err_e_s;
    always @(posedge clk_126) begin
        if (rst_126) begin
            err_e_meta <= 1'b0;
            err_e_s    <= 1'b0;
        end else begin
            err_e_meta <= engine_err;
            err_e_s    <= err_e_meta;
        end
    end

    // ------------------------------------------------------------------
    // Status / readback crossing (63M -> 126M, quasi-static levels)
    // ------------------------------------------------------------------
    // Stage 11: drained also requires the engine to be idle ??cmd_done
    // therefore covers command execution, not just ring drain.
    // launch_pending extends this over the delivery gap: between the
    // FIFO's last-payload-word retire and the engine's run_busy rise
    // (the param collector finishes several cycles after the last
    // forwarded word) the FSM sits in C_IDLE with an empty ring and
    // engine_busy still low.  Without the flag idle_empty_63 ??hence
    // cmd_done ??pulsed TRUE inside that window, so a WAIT_IDLE poll
    // could flip the page while the last draw of the frame was still
    // unlaunched; it then rendered into the now-visible page (board
    // symptom: Mario whole-screen flicker with fragmentary sprite
    // ghosts at varying offsets each boot).
    wire       idle_empty_63 = (cstate == C_IDLE) && empty_63 &&
                               !engine_busy && !launch_pending;
    reg  [1:0] done_s;
    reg        errp_meta, errp_s;
    reg [23:0] tag_meta, tag_s;
    reg [15:0] ret_meta, ret_s;

    always @(posedge clk_126) begin
        if (rst_126) begin
            done_s    <= 2'b00;
            errp_meta <= 1'b0;
            errp_s    <= 1'b0;
            tag_meta  <= 24'd0;
            tag_s     <= 24'd0;
            ret_meta  <= 16'd0;
            ret_s     <= 16'd0;
        end else begin
            done_s    <= {done_s[0], idle_empty_63};
            errp_meta <= err_parse;
            errp_s    <= errp_meta;
            tag_meta  <= last_tag_r;
            tag_s     <= tag_meta;
            ret_meta  <= retired_r;
            ret_s     <= ret_meta;
        end
    end

    assign cmd_done      = done_s[1] && (pack_phase == 3'd0);
    assign fifo_error    = ovf_err || errp_s || err_e_s;
    assign last_tag      = tag_s;
    assign retire_count  = ret_s;

endmodule


