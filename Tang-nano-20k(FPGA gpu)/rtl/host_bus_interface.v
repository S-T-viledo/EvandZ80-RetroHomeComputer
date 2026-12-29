`timescale 1ns / 1ps

// Asynchronous 8-bit host bus front end for the Z80 GPU.
// A3:A0 select registers inside the 40h-4Fh window; active-low CS/WR are
// synchronized before a write is accepted. The host must keep address/data
// stable around WR.
//
// Register map:
//   40h-43h  text-mode command/status/data ports (unchanged since Stage 3B)
//   44h      mode register (Stage 8).  Write: bit0 = graphics mode request
//            (1 = 640x480x8 SDRAM framebuffer, 0 = text).  Bits 7:1 must be
//            zero or the write sets the error flag.  A graphics request is
//            refused (error flag) until the framebuffer reports fb_ready.
//            Read: {5'b0, mode_pending, mode_active} ??mode_pending means a
//            request is latched but not yet applied (applied at frame_start
//            by the top level, so a mode switch is always frame-atomic).
//   45h      display page register (Stage 9).  Write: bit0 = requested page
//            (0 = page A at SDRAM 0x000000, 1 = page B at 0x080000).  Bits
//            7:1 must be zero or the write sets the error flag.  Read:
//            {6'b0, page_pending, page_active} ??active is the page the
//            scanout's fill side has APPLIED (2FF-synced by the top
//            level), so poll-pass implies the flip is real; pending is
//            the request-vs-applied difference.
//   46h      command FIFO byte push (Stage 10).  Write: one stream byte;
//            the FIFO packer groups every 5 bytes into a 40-bit word.  Read:
//            free ring words [7:0] (free = 512 - words stored; the packer
//            gates at 511 stored words so free never reads 0; 512 = empty).
//            Raw transport: no gating, no error flag -- space discipline is
//            the driver's job (see 47h bit4), overflow latches FIFO_ERROR
//            inside the FIFO.
//   47h      command FIFO control/status.  Write: bit0 = flush request
//            (realigns ring + packer; push nothing until FLUSH_ACK), bit1 =
//            clear sticky FIFO_ERROR; bits 7:2 ignored.  Read:
//            {phase[2:0], free_hi, flush_ack, fifo_error, cmd_done,
//            vblank} = bit0 VBLANK, bit1 CMD_DONE (ring empty && parse
//            idle), bit2 FIFO_ERROR (sticky), bit3 FLUSH_ACK, bit4 free
//            words >= 256, bits7:5 packer byte phase 0-4.
// ---- v2 外设窗口 (48h-4Fh) ------------------------------------------
//   48h  W AUDIO_INDEX      R AUDIO_STATUS   (SN76489 寄存器选择/状态)
//   49h  W AUDIO_DATA       R AUDIO_ECHO
//   4Ah  W SD_CMD           R SD_STATUS      (busy/drq/err/present)
//   4Bh  W SD_ARG           R SD_ARG_PTR
//   4Ch  W SD_DATA          R SD_DATA        (512 字节扇区流)
//   4Dh  R SD_RESULT
//   4Eh  R GPU_RESP_DATA    (顺序弹出 tag[23:0]+retired[15:0])
//   4Fh  R GPU_RESP_LEVEL   (剩余响应字节数)
//
// 光标不再占用 48h-4Fh：改为命令 FIFO 的 0x11 CURSOR_POS / 0x12
// CURSOR_LOAD。host_bus_interface 在 46h 字节流的 5 字节字边界上本地
// 拦截这两条命令（不进入 63 MHz FIFO，组字对齐不变），并驱动 hw_cursor
// 原有的 strobe 接口。tag/retired 改为 CMD_DONE 上升沿压入响应 FIFO。
module host_bus_interface (
    input  wire        clk,
    input  wire        reset,
    input  wire [7:0]  host_data_in,
    input  wire [3:0]  host_addr,
    input  wire        host_cs_n,
    input  wire        host_rd_n,
    input  wire        host_wr_n,

    input  wire        vram_init_done,
    input  wire        fb_ready,       // graphics framebuffer init complete
    input  wire        mode_active,    // current display mode (top level)
    output reg         mode_req,       // requested display mode
    input  wire        page_active,    // scanout-applied display page (top)
    output reg         page_req,       // requested display page

    // Stage 10 command FIFO ports (semantics: gfx_command_fifo.v and
    // z80-os/common/hw.inc must stay in agreement with this map)
    output reg         cmd_push,       // 1-cycle strobe: push cmd_data
    output reg  [7:0]  cmd_data,
    output reg         cmd_flush,      // 1-cycle strobe (47h bit0)
    output reg         cmd_clrerr,     // 16-cycle level (47h bit1; see clrerr_hold)
    input  wire [7:0]  cmd_free_lo,    // free ring words [7:0]
    input  wire        cmd_free_hi,    // free ring words >= 256
    input  wire [2:0]  cmd_phase,      // packer byte phase 0-4
    input  wire        cmd_flush_ack,
    input  wire        cmd_fifo_error,
    input  wire        cmd_cmd_done,
    input  wire [23:0] cmd_last_tag,
    input  wire [15:0] cmd_retired,
    input  wire        vblank,         // ~active_video, same clock domain
    input  wire        scroll_busy,    // text_vram scroll engine busy
    output wire [31:0] scroll_cell,    // blank cell for the scrolled-in row
    output reg         scroll_req,     // 1-cycle scroll request (vblank gated)
    output wire [6:0]  cur_col,        // text cursor column (to renderer)
    output wire [4:0]  cur_row,        // text cursor row
    output reg         vram_write_en,
    output reg  [11:0] vram_write_addr,
    output reg  [31:0] vram_write_data,

    // Stage 13 hardware cursor (semantics: hw_cursor.v and
    // z80-os/common/hw.inc must stay in agreement with this map)
    output reg         curs_wr_x_lo,   // one-cycle strobes into hw_cursor
    output reg         curs_wr_x_hi,
    output reg         curs_wr_y_lo,
    output reg         curs_wr_y_hi,
    output reg         curs_wr_ctl,
    output reg         curs_wr_data,
    output reg         curs_wr_ptr,
    output reg  [7:0]  curs_data,      // 光标数据（命令驱动）
    input  wire [7:0]  curs_ptr_lo,    // readback from hw_cursor
    input  wire [7:0]  curs_ptr_hi_en,

    // ---- v2 外设窗口 (48h-4Dh) ----
    output reg  [7:0]  audio_index,
    output reg         audio_index_wr,
    output reg  [7:0]  audio_data,
    output reg         audio_data_wr,
    input  wire [7:0]  audio_status,
    input  wire [7:0]  audio_echo,

    output reg  [7:0]  sd_cmd,
    output reg         sd_cmd_wr,
    output reg  [7:0]  sd_arg,
    output reg         sd_arg_wr,
    output reg  [7:0]  sd_data_out,
    output reg         sd_data_wr,
    input  wire [7:0]  sd_status,
    input  wire [7:0]  sd_arg_ptr,
    input  wire [7:0]  sd_data_in,
    input  wire [7:0]  sd_result,
    output wire        sd_data_rd,     // 读 4Ch 后的一周期弹出脉冲

    // ---- v2 GPU 响应 FIFO (4Eh/4Fh) ----
    output wire [7:0]  resp_data,
    output wire [7:0]  resp_level,

    output reg  [7:0]  host_read_data,
    output wire        host_read_oe
);

    localparam [7:0] CMD_NONE         = 8'h00;
    localparam [7:0] CMD_CLEAR        = 8'h01;
    localparam [7:0] CMD_SET_CURSOR   = 8'h02;
    localparam [7:0] CMD_SET_FG       = 8'h03;
    localparam [7:0] CMD_SET_BG       = 8'h04;
    localparam [7:0] CMD_SET_ATTR     = 8'h05;
    localparam [7:0] CMD_WRITE_CHAR   = 8'h06;
    localparam [7:0] CMD_WRITE_STRING = 8'h07;
    localparam [7:0] CMD_SCROLL       = 8'h08;   // Stage 17: scroll text up 1 row

    // v2 光标定位命令 opcode（走 46h 字节流，本地拦截，不进入 63 MHz FIFO）
    localparam [7:0] CUR_OP_POS       = 8'h11;

    // ---- 46h 字节流拦截状态 ----
    reg [2:0]  grp_phase;      // 距 5 字节字边界的字节数（0..4）
    reg [7:0]  payload_left;   // Only a header may carry a local cursor opcode.
    reg        header_word;
    reg        loc_on;         // 正在本地吞掉一条 CURSOR_POS
    reg [15:0] loc_rem;        // 还需吞掉的字节数
    reg [7:0]  loc_p0, loc_p1, loc_p2;
    reg        pos_run;
    reg        pos_start;
    reg [2:0]  pos_step;
    wire [9:0] pos_x  = {loc_p2[1:0], loc_p0};
    wire [8:0] pos_y  = {loc_p2[2], loc_p1};
    wire       pos_en = loc_p2[3];

    // ---- 响应快照：最近一条 {tag[23:0], retired[15:0]}（4Eh 顺序读 5 字节）----
    reg [39:0] rf_word;
    reg        rf_valid;
    reg [2:0]  rf_byte;        // 当前字节 0..4
    reg        cmd_done_d;
    reg        read_active_d;
    reg  resp_ovf;

    reg [1:0] cs_sync;
    reg [1:0] rd_sync;
    reg [1:0] wr_sync;
    reg [7:0] data_meta;
    reg [7:0] data_sync;
    reg [3:0] addr_meta;
    reg [3:0] addr_sync;
    reg       write_active_d;
    reg       write_active_d2;
    reg       write_strobe_d;   // 写译码打一拍，切断 总线同步->文本 CLEAR 长路径

    reg [7:0] current_command;
    reg       parameter_index;
    reg [7:0] string_remaining;
    reg [6:0] pending_column;

    reg [6:0] cursor_column;
    reg [4:0] cursor_row;
    reg [7:0] foreground;
    reg [7:0] background;
    reg [7:0] attributes;

    reg        clear_active;
    reg [11:0] clear_address;
    reg [31:0] clear_cell;
    reg        error_flag;
    reg        scroll_pending;

    // CLRERR stretch counter (stage G14b).  The 47h decode yields a single
    // clk_sys cycle, but gfx_command_fifo crosses clr_err into the 63M
    // domain through a 2FF whose samples land on every second clk_sys
    // edge -- a 1-cycle pulse is missed half the time.  GBLIT2's
    // clear-on-set round trip failed 3/3 on hardware exactly this way
    // (marker 7 'C'; FLUSH is unaffected because the packer consumes it
    // in this same domain).  Hold the level 16 cycles so the 2FF always
    // catches it; the fifo's edge detector still emits exactly one
    // err_clr_pulse per write, and the ovf_err clear is idempotent.
    reg [4:0]  clrerr_hold;

    wire write_active;
    wire write_strobe;
    wire busy;
    wire ready;
    wire command_pending;
    wire [11:0] cursor_address;
    wire [31:0] current_cell;

    assign write_active = !cs_sync[1] && !wr_sync[1] && rd_sync[1];
    // Address, data, and strobes pass through independent synchronizers. Wait
    // for two consecutive active samples before accepting the transaction so
    // the synchronized payload is not captured during translator/bus skew.
    assign write_strobe = write_active && write_active_d && !write_active_d2;

    wire       rf_empty = ~rf_valid;
    wire       cmd_done_rise = cmd_cmd_done & ~cmd_done_d;
    wire       read_active = !cs_sync[1] && !rd_sync[1] && wr_sync[1];
    wire       read_done   = read_active_d && !read_active;
    wire [7:0] rf_level_bytes = rf_valid ? (8'd5 - {5'b0, rf_byte}) : 8'd0;
    reg [7:0] resp_data_r;
    always @* begin
        case (rf_byte)
            3'd0:    resp_data_r = rf_word[7:0];
            3'd1:    resp_data_r = rf_word[15:8];
            3'd2:    resp_data_r = rf_word[23:16];
            3'd3:    resp_data_r = rf_word[31:24];
            default: resp_data_r = rf_word[39:32];
        endcase
    end
    assign resp_data = resp_data_r;
    assign resp_level = rf_level_bytes;
    wire img_we_now  = write_strobe_d && (addr_sync == 4'b1110);
    wire img_ptr_now = write_strobe_d && (addr_sync == 4'b1111);
    wire sd_data_pop = read_done && (addr_sync == 4'b1100);
    wire resp_pop    = read_done && (addr_sync == 4'b1110);
    assign sd_data_rd = sd_data_pop;
    assign busy = !vram_init_done || clear_active;
    assign ready = vram_init_done && !clear_active;
    assign command_pending = (current_command != CMD_NONE);
    assign cursor_address = {1'b0, cursor_row, 6'b000000} +
                            {3'b000, cursor_row, 4'b0000} +
                            {5'b00000, cursor_column};
    assign scroll_cell = {7'b0000000, attributes[0], background, foreground, 8'h20};
    assign cur_col = cursor_column;
    assign cur_row = cursor_row;
    assign current_cell = {
        attributes[7:1], attributes[0], background, foreground, data_sync
    };

    // Read enable follows the raw bus strobes so the STM32 can perform a
    // conventional asynchronous read. All returned registers are stable in
    // the system-clock domain.
    assign host_read_oe = !host_cs_n && !host_rd_n && host_wr_n;

    always @* begin
        case (host_addr)
            4'b0000: host_read_data = {
                1'b1, (error_flag | resp_ovf), 3'b000, command_pending, busy, ready
            };
            4'b0001: host_read_data = current_command;
            4'b0010: host_read_data = {1'b0, cursor_column};
            4'b0011: host_read_data = {3'b000, cursor_row};
            4'b0100: host_read_data = {5'b00000, (mode_req != mode_active),
                                       mode_active};
            4'b0101: host_read_data = {6'b000000, (page_req != page_active),
                                       page_active};
            4'b0110: host_read_data = cmd_free_lo;
            4'b0111: host_read_data = {cmd_phase, cmd_free_hi, cmd_flush_ack,
                                       cmd_fifo_error, cmd_cmd_done, vblank};
            4'b1000: host_read_data = audio_status;
            4'b1001: host_read_data = audio_echo;
            4'b1010: host_read_data = sd_status;
            4'b1011: host_read_data = sd_arg_ptr;
            4'b1100: host_read_data = sd_data_in;
            4'b1101: host_read_data = sd_result;
            4'b1110: host_read_data = resp_data;
            4'b1111: host_read_data = resp_level;
            default: host_read_data = 8'h00;
        endcase
    end

    // Synchronize the asynchronous write transaction and its payload.
    always @(posedge clk) begin
        if (reset) begin
            cs_sync        <= 2'b11;
            rd_sync        <= 2'b11;
            wr_sync        <= 2'b11;
            data_meta      <= 8'h00;
            data_sync      <= 8'h00;
            addr_meta      <= 4'b0000;
            addr_sync      <= 4'b0000;
            write_active_d <= 1'b0;
            write_active_d2 <= 1'b0;
            write_strobe_d <= 1'b0;
            read_active_d  <= 1'b0;
        end else begin
            cs_sync   <= {cs_sync[0], host_cs_n};
            rd_sync   <= {rd_sync[0], host_rd_n};
            wr_sync   <= {wr_sync[0], host_wr_n};
            data_meta <= host_data_in;
            // Data is consumed only on write_strobe_d. A clock enable keeps
            // the synchronizer in FFs, not a shift RAM on the decode path.
            if (write_active) data_sync <= data_meta;
            addr_meta <= host_addr;
            addr_sync <= addr_meta;
            write_active_d <= write_active;
            write_active_d2 <= write_active_d;
            write_strobe_d  <= write_strobe;
            read_active_d  <= read_active;
        end
    end

    // Advance the cursor after a character write. The first implementation
    // wraps at the bottom instead of scrolling.
    task advance_cursor;
        begin
            if (cursor_column == 7'd79) begin
                cursor_column <= 7'd0;
                if (cursor_row == 5'd29)
                    cursor_row <= 5'd0;
                else
                    cursor_row <= cursor_row + 5'd1;
            end else begin
                cursor_column <= cursor_column + 7'd1;
            end
        end
    endtask

    always @(posedge clk) begin
        if (reset) begin
            vram_write_en    <= 1'b0;
            vram_write_addr  <= 12'd0;
            vram_write_data  <= 32'd0;
            current_command  <= CMD_NONE;
            parameter_index  <= 1'b0;
            string_remaining <= 8'd0;
            pending_column   <= 7'd0;
            mode_req         <= 1'b0;
            page_req         <= 1'b0;
            cmd_push         <= 1'b0;
            cmd_data         <= 8'h00;
            cmd_flush        <= 1'b0;
            cmd_clrerr       <= 1'b0;
            scroll_req       <= 1'b0;
            scroll_pending   <= 1'b0;
            cursor_column    <= 7'd0;
            cursor_row       <= 5'd0;
            foreground       <= 8'hff;
            background       <= 8'h00;
            attributes       <= 8'h00;
            clear_active     <= 1'b0;
            clear_address    <= 12'd0;
            clear_cell       <= 32'd0;
            error_flag       <= 1'b0;
            clrerr_hold      <= 5'd0;
            grp_phase        <= 3'd0;
            payload_left     <= 8'd0;
            header_word      <= 1'b0;
            loc_on           <= 1'b0;
            loc_rem          <= 16'd0;
            loc_p0           <= 8'd0;
            loc_p1           <= 8'd0;
            loc_p2           <= 8'd0;
            pos_start        <= 1'b0;
            audio_index      <= 8'd0;
            audio_index_wr   <= 1'b0;
            audio_data       <= 8'd0;
            audio_data_wr    <= 1'b0;
            sd_cmd           <= 8'd0;
            sd_cmd_wr        <= 1'b0;
            sd_arg           <= 8'd0;
            sd_arg_wr        <= 1'b0;
            sd_data_out      <= 8'd0;
            sd_data_wr       <= 1'b0;
        end else begin
            audio_index_wr <= 1'b0;
            audio_data_wr  <= 1'b0;
            sd_cmd_wr      <= 1'b0;
            sd_arg_wr      <= 1'b0;
            sd_data_wr     <= 1'b0;
            vram_write_en <= 1'b0;
            cmd_push      <= 1'b0;
            cmd_flush     <= 1'b0;
            scroll_req    <= 1'b0;
            if (scroll_pending && vblank) begin
                scroll_req     <= 1'b1;     // start scroll inside vblank
                scroll_pending <= 1'b0;
            end
            if (clrerr_hold != 5'd0) begin
                clrerr_hold <= clrerr_hold - 5'd1;
                cmd_clrerr  <= 1'b1;
            end else begin
                cmd_clrerr <= 1'b0;
            end
            pos_start   <= 1'b0;
            if (clear_active) begin
                vram_write_en   <= 1'b1;
                vram_write_addr <= clear_address;
                vram_write_data <= clear_cell;

                if (clear_address == 12'd2399) begin
                    clear_active  <= 1'b0;
                    clear_address <= 12'd0;
                end else begin
                    clear_address <= clear_address + 12'd1;
                end
            end else if (write_strobe_d) begin
                if (!vram_init_done) begin
                    error_flag <= 1'b1;
                end else begin
                    case (addr_sync[3:0])
                        4'b0100: begin
                            // Mode register (Stage 8).  Graphics requests
                            // are refused until the framebuffer is ready;
                            // returning to text is always allowed.
                            if (data_sync[7:1] != 7'd0)
                                error_flag <= 1'b1;
                            else if (data_sync[0]) begin
                                if (fb_ready)
                                    mode_req <= 1'b1;
                                else
                                    error_flag <= 1'b1;
                            end else begin
                                mode_req <= 1'b0;
                            end
                        end

                        4'b0101: begin
                            // Display page register (Stage 9).  No ready
                            // gating: flipping before the pages are painted
                            // only shows uninitialized SDRAM while in
                            // graphics mode, and the mode register already
                            // gates that path.
                            if (data_sync[7:1] != 7'd0)
                                error_flag <= 1'b1;
                            else
                                page_req <= data_sync[0];
                        end

                        4'b0110: begin
                            // 46h 字节压入。仅拦截 0x11 CURSOR_POS（1 个 5 字节字）；
                            // 其余字节原样进 FIFO。光标图像改用 4Eh/4Fh 端口上传。
                            if (!loc_on) begin
                                if (grp_phase == 3'd0 && payload_left == 0 &&
                                    data_sync == CUR_OP_POS) begin
                                    loc_on  <= 1'b1;
                                    loc_rem <= 16'd4;    // 头部剩余 4 字节
                                end else begin
                                    cmd_push  <= 1'b1;
                                    cmd_data  <= data_sync;
                                    // Camera and stream payload words can start
                                    // with 11h too. Never strip them from 46h.
                                    if (grp_phase == 0) begin
                                        header_word <= payload_left == 0;
                                        if (payload_left != 0) payload_left <= payload_left - 1'b1;
                                    end else if (grp_phase == 1 && header_word)
                                        payload_left <= data_sync;
                                    grp_phase <= (grp_phase == 3'd4) ?
                                                 3'd0 : grp_phase + 3'd1;
                                end
                            end else begin
                                // CURSOR_POS 头：rem 4=len, 3=p0, 2=p1, 1=p2
                                case (loc_rem)
                                    16'd3: loc_p0 <= data_sync;
                                    16'd2: loc_p1 <= data_sync;
                                    16'd1: loc_p2 <= data_sync;
                                    default: ;            // len（必须 0）
                                endcase
                                if (loc_rem == 16'd1) begin
                                    loc_on    <= 1'b0;
                                    pos_start <= 1'b1;
                                end else begin
                                    loc_rem <= loc_rem - 16'd1;
                                end
                            end
                        end

                        4'b0111: begin
                            // Command FIFO control: bit0 flush request,
                            // bit1 clear sticky error.  Bits 7:2 ignored
                            // (no error flag on this port by design).
                            // bit1 arms the 16-cycle clrerr_hold stretch
                            // instead of a 1-cycle pulse (see clrerr_hold).
                            cmd_flush <= data_sync[0];
                            if (data_sync[0]) begin
                                grp_phase <= 3'd0;
                                payload_left <= 8'd0;
                                header_word <= 1'b0;
                                loc_on    <= 1'b0;
                            end
                            if (data_sync[1])
                                clrerr_hold <= 5'd16;
                        end

                        4'b0000: begin
                            parameter_index  <= 1'b0;
                            string_remaining <= 8'd0;
                            case (data_sync)
                                CMD_NONE: begin
                                    current_command <= CMD_NONE;
                                    error_flag <= 1'b0;
                                end
                                CMD_CLEAR: begin
                                    current_command <= CMD_NONE;
                                    clear_active  <= 1'b1;
                                    clear_address <= 12'd0;
                                    clear_cell <= {
                                        attributes,
                                        background,
                                        foreground,
                                        8'h20
                                    };
                                    cursor_column <= 7'd0;
                                    cursor_row <= 5'd0;
                                end
                                CMD_SET_CURSOR,
                                CMD_SET_FG,
                                CMD_SET_BG,
                                CMD_SET_ATTR,
                                CMD_WRITE_CHAR,
                                CMD_WRITE_STRING:
                                    current_command <= data_sync;
                                CMD_SCROLL: begin
                                    current_command <= CMD_NONE;
                                    scroll_pending  <= 1'b1;
                                end
                                default: begin
                                    current_command <= CMD_NONE;
                                    error_flag <= 1'b1;
                                end
                            endcase
                        end

                        4'b0001: begin
                            case (current_command)
                                CMD_SET_CURSOR: begin
                                    if (!parameter_index) begin
                                        pending_column <=
                                            (data_sync > 8'd79) ? 7'd79 : data_sync[6:0];
                                        parameter_index <= 1'b1;
                                    end else begin
                                        cursor_column <= pending_column;
                                        cursor_row <=
                                            (data_sync > 8'd29) ? 5'd29 : data_sync[4:0];
                                        current_command <= CMD_NONE;
                                        parameter_index <= 1'b0;
                                    end
                                end
                                CMD_SET_FG: begin
                                    foreground <= data_sync;
                                    current_command <= CMD_NONE;
                                end
                                CMD_SET_BG: begin
                                    background <= data_sync;
                                    current_command <= CMD_NONE;
                                end
                                CMD_SET_ATTR: begin
                                    attributes <= data_sync;
                                    current_command <= CMD_NONE;
                                end
                                CMD_WRITE_CHAR: begin
                                    vram_write_en   <= 1'b1;
                                    vram_write_addr <= cursor_address;
                                    vram_write_data <= current_cell;
                                    advance_cursor;
                                    current_command <= CMD_NONE;
                                end
                                CMD_WRITE_STRING: begin
                                    if (!parameter_index) begin
                                        string_remaining <= data_sync;
                                        parameter_index <= (data_sync != 8'd0);
                                        if (data_sync == 8'd0)
                                            current_command <= CMD_NONE;
                                    end else begin
                                        vram_write_en   <= 1'b1;
                                        vram_write_addr <= cursor_address;
                                        vram_write_data <= current_cell;
                                        advance_cursor;
                                        string_remaining <= string_remaining - 8'd1;
                                        if (string_remaining == 8'd1) begin
                                            current_command <= CMD_NONE;
                                            parameter_index <= 1'b0;
                                        end
                                    end
                                end
                                default: error_flag <= 1'b1;
                            endcase
                        end

                        // Port 2 is a fast character stream using the current
                        // cursor, colors, and attributes.
                        4'b0010: begin
                            vram_write_en   <= 1'b1;
                            vram_write_addr <= cursor_address;
                            vram_write_data <= current_cell;
                            advance_cursor;
                        end

                        // v2 外设窗口写入 (48h-4Ch)
                        4'b1000: begin
                            audio_index    <= data_sync;
                            audio_index_wr <= 1'b1;
                        end
                        4'b1001: begin
                            audio_data    <= data_sync;
                            audio_data_wr <= 1'b1;
                        end
                        4'b1010: begin
                            sd_cmd    <= data_sync;
                            sd_cmd_wr <= 1'b1;
                        end
                        4'b1011: begin
                            sd_arg    <= data_sync;
                            sd_arg_wr <= 1'b1;
                        end
                        4'b1100: begin
                            sd_data_out <= data_sync;
                            sd_data_wr  <= 1'b1;
                        end
                        4'b1101, 4'b1110, 4'b1111: ;
                        // 4Dh-4Fh 只读，写忽略（不置错误位）

                        default: error_flag <= 1'b1;
                    endcase
                end
            end
        end
    end
    // ------------------------------------------------------------------
    // v2: 光标命令 -> hw_cursor strobe
    //   CURSOR_POS：5 个周期依次写 X/Y/CTL（hw_cursor 各自锁存）
    //   CURSOR_LOAD：每个 5 字节字的前 4 字节写图像 RAM
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            curs_wr_x_lo <= 1'b0;
            curs_wr_x_hi <= 1'b0;
            curs_wr_y_lo <= 1'b0;
            curs_wr_y_hi <= 1'b0;
            curs_wr_ctl  <= 1'b0;
            curs_wr_data <= 1'b0;
            curs_wr_ptr  <= 1'b0;
            curs_data    <= 8'd0;
        end else begin
            curs_wr_x_lo <= 1'b0;
            curs_wr_x_hi <= 1'b0;
            curs_wr_y_lo <= 1'b0;
            curs_wr_y_hi <= 1'b0;
            curs_wr_ctl  <= 1'b0;
            curs_wr_data <= 1'b0;
            curs_wr_ptr  <= img_ptr_now;

            if (pos_start) begin
                pos_run  <= 1'b1;
                pos_step <= 3'd0;
            end else if (pos_run) begin
                case (pos_step)
                    3'd0: begin
                        curs_wr_x_lo <= 1'b1;
                        curs_data    <= pos_x[7:0];
                    end
                    3'd1: begin
                        curs_wr_x_hi <= 1'b1;
                        curs_data    <= {6'b0, pos_x[9:8]};
                    end
                    3'd2: begin
                        curs_wr_y_lo <= 1'b1;
                        curs_data    <= pos_y[7:0];
                    end
                    3'd3: begin
                        curs_wr_y_hi <= 1'b1;
                        curs_data    <= {7'b0, pos_y[8]};
                    end
                    default: begin
                        curs_wr_ctl <= 1'b1;
                        curs_data   <= {7'b0, pos_en};
                        pos_run     <= 1'b0;
                    end
                endcase
                pos_step <= pos_step + 3'd1;
            end else if (img_we_now) begin
                curs_wr_data <= 1'b1;
                curs_data    <= data_sync;
            end
        end
    end

    // ------------------------------------------------------------------
    // v2: 响应快照 —— CMD_DONE 上升沿锁存 {tag[23:0],retired[15:0]}，
    //     4Eh 每读一次弹出 1 字节；4Fh 返回剩余字节数（0/5..1）。
    //     与旧 tag/retired 语义一致：仅保留最近一条（连续 CMD_DONE 覆盖）。
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            rf_word    <= 40'd0;
            rf_valid   <= 1'b0;
            rf_byte    <= 3'd0;
            cmd_done_d <= 1'b0;
            resp_ovf   <= 1'b0;
        end else begin
            cmd_done_d <= cmd_cmd_done;
            if (cmd_done_rise) begin
                rf_word  <= {cmd_retired, cmd_last_tag};
                rf_valid <= 1'b1;
                rf_byte  <= 3'd0;
            end
            if (resp_pop) begin
                if (rf_byte == 3'd4) begin
                    rf_byte  <= 3'd0;
                    rf_valid <= 1'b0;
                end else begin
                    rf_byte <= rf_byte + 3'd1;
                end
            end
        end
    end

endmodule


