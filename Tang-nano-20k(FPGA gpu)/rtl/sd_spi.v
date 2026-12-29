`timescale 1ns / 1ps

// sd_spi —— microSD 卡 SPI 模式只读主机（Tang Nano 20K 板载卡座）
//
// 初始化：CMD0 / CMD8 / CMD55+ACMD41 / CMD58 / CMD16
// 读：CMD17 单块读，start 后按 lba..lba+sectors-1 连续输出 512×sectors 字节。
// SPI 时钟：初始化 ~400 kHz，之后 126/6 = 21 MHz（安全低于多数卡 25MHz 上限）。
// CS = DAT3，MOSI = CMD，MISO = DAT0。
module sd_spi #(
    parameter [8:0] DIV_INIT = 9'd316,
    parameter [8:0] DIV_DATA = 9'd126,    // 126/126 = 1 MHz（10k 上拉下留足上升时间）
    parameter        CHECK_CRC = 1'b1,    // verify the 2 CRC16 bytes after each block
    parameter [3:0]  MAX_RETRY = 4'd3,    // per-sector re-reads on CRC/format error
    // When 0, the 32-bit lba_r auto-increment for multi-sector reads is compiled
    // out.  The media player issues one CMD17 per `start` (sectors==1), so this
    // drops its longest combinational path (lba_r carry chain) with no behaviour
    // change.  Multi-sector users must leave this at 1.
    parameter        MULTI_SECTOR = 1'b1,
    parameter        STOP_TRANSMISSION = 0
) (
    input  wire        clk,
    input  wire        reset,

    input  wire        start,
    input  wire        wr,          // 1 = write one 512B block (CMD24), else read
    input  wire [7:0]  wd,          // write data byte (caller buffer at index wa)
    output reg  [8:0]  wa,          // write byte index into caller buffer
    input  wire [31:0] lba,
    input  wire [15:0] sectors,
    output reg         busy,
    output reg         done,
    // blk_start pulses (1 clk) when a data block's token (0xFE) is seen.  A
    // CRC retry re-sends the whole 512-byte block, so the capture side must
    // reset its write index on this pulse, otherwise the first (bad) attempt
    // fills the buffer and the retried (good) data is dropped.
    output reg         blk_start,
    // ready == state==S_IDLE : CS is high and the core can accept a new
    // `start`.  `done` marks "data complete"; `ready` marks "safe to ask for
    // the next sector".  They are separated so callers never fire `start`
    // inside the inter-sector CS-high gap (which the card ignores / the core
    // cannot sample) -- the root cause pinned down in the 2026-12-19 handover.
    output wire        ready,
    output reg         error,
    output reg  [7:0]  data_out,
    output reg         data_valid,
    output reg         card_ready,
    output wire [4:0]  dbg_state,
    output wire [3:0]  dbg_step,
    output wire [7:0]  dbg_r1,

    output reg         spi_cs,
    output reg         spi_clk,
    output reg         spi_mosi,
    input  wire        spi_miso,
    output reg         block_ok
);

    // ---------------- SPI clock ----------------
    reg [8:0] div_len;
    reg [8:0] ph;
    reg       sclk_r;
    reg       bactive;
    wire [8:0] half = div_len >> 1;
    wire sclk_fall = (ph == half - 9'd1);
    wire sclk_rise = (ph == div_len - 9'd1);

    always @(posedge clk) begin
        if (reset || !bactive) begin
            ph     <= 9'd0;
            sclk_r <= 1'b0;          // 空闲时 SPI 时钟保持低
        end else if (ph == div_len - 9'd1) begin
            ph <= 9'd0; sclk_r <= 1'b1;
        end else begin
            ph <= ph + 9'd1;
            if (ph == half - 9'd1) sclk_r <= 1'b0;
        end
    end
    always @(posedge clk) spi_clk <= sclk_r;

    // ---------------- SPI byte engine ----------------
    reg [7:0] txb, rxb;
    reg [3:0] bitn;
    reg       bwait;
    // At /4, sample MISO on the registered output clock rising edge.
    // The original internal edge precedes the pin transition by one clk.
    reg       capture, byte_end;
    reg       bt_done;
    reg       bt_start;
    reg [7:0] bt_data;

    always @(posedge clk) begin
        if (reset) begin
            capture <= 0;
            byte_end <= 0;
            bactive <= 1'b0; bwait <= 1'b0; bitn <= 4'd0;
            txb <= 8'd0; rxb <= 8'd0; bt_done <= 1'b0;
            spi_mosi <= 1'b1;
        end else begin
            capture <= bactive && sclk_rise;
            byte_end <= bactive && sclk_rise && bitn == 7;
            bt_done <= (DIV_DATA == 4) && byte_end;
            if (DIV_DATA == 4 && capture) rxb <= {rxb[6:0], spi_miso};
            if (bt_start && !bactive) begin
                bactive <= 1'b1;
                bwait   <= 1'b1;
                txb     <= bt_data;
                rxb     <= 8'd0;
                bitn    <= 4'd0;
            end else if (bactive) begin
                if (sclk_fall) begin
                    if (bwait) begin
                        spi_mosi <= txb[7];
                        txb      <= {txb[6:0], 1'b0};
                        bwait    <= 1'b0;
                    end else begin
                        spi_mosi <= txb[7];
                        txb      <= {txb[6:0], 1'b0};
                    end
                end
                if (sclk_rise) begin
                    if (DIV_DATA != 4) rxb <= {rxb[6:0], spi_miso};
                    bitn <= bitn + 4'd1;
                    if (bitn == 4'd7) begin
                        bactive <= 1'b0;
                        if (DIV_DATA != 4) bt_done <= 1'b1;
                    end
                end
            end
        end
    end

    // ---------------- 高层状态 ----------------
    localparam [4:0] S_POWER   = 5'd0,
                     S_INIT    = 5'd1,
                     S_CMD_ST  = 5'd2,
                     S_CMD_BY  = 5'd3,
                     S_RESP    = 5'd4,
                     S_EXTRA   = 5'd5,
                     S_CSHI    = 5'd6,
                     S_READ    = 5'd7,
                     S_TOK     = 5'd8,
                     S_DATA    = 5'd9,
                     S_CRC     = 5'd10,
                     S_DONE    = 5'd11,
                     S_ERR     = 5'd12,
                     S_IDLE    = 5'd13,
                     S_PWRCLK  = 5'd14,
                     S_CSHI2   = 5'd15,
                     S_GAP     = 5'd16,
                     S_WCMD    = 5'd17,
                     S_WTOK    = 5'd18,
                     S_WDATA   = 5'd19,
                     S_WCRC    = 5'd20,
                     S_WRESP   = 5'd21,
                     S_WBUSY   = 5'd22,
                     S_WDONE   = 5'd23;

    localparam [4:0] S_STOP=24, S_STUFF=25, S_STOP_R1=26, S_RELEASE=27;
    reg [4:0]  state;
    reg retry_after_stop;
    reg [15:0] timeout_count;
    reg [3:0]  init_step;
    reg [16:0] pwr_cnt;
    reg [15:0] retry;
    reg [3:0]  cbyte;          // 0..5 command bytes
    reg [5:0]  cmd_idx;
    reg [31:0] cmd_arg;
    reg [7:0]  cmd_crc;
    reg [7:0]  r1;
    reg [2:0]  extra_left;
    reg [7:0]  extra_byte;
    reg [15:0] sec_left;
    reg [31:0] lba_r;
    reg        cmd18;      // 1 = 本次为 CMD18 连续多块读
    wire streaming = STOP_TRANSMISSION && cmd18;
    reg [9:0]  byte_cnt;
    reg [1:0]  crc_cnt;
    reg [7:0]  tok_cnt;
    reg        cshi_wait;
    reg        cmd_started;
    reg        read_cmd;
    reg        sdhc;           // CMD58 CCS：1=SDHC/SDXC（扇区寻址）
    reg [7:0]  ocr0, ocr1, ocr2, ocr3;

    // CRC16 (SD block data CRC, poly 0x1021, init 0x0000)
    reg [15:0] crc16;
    reg [7:0]  crc_msb;
    reg [3:0]  retry_sec;
    reg        wr_pending;
    reg [9:0]  wr_cnt;
    reg [7:0]  wcrc_msb;
    reg [1:0]  wcrc_cnt;

    wire [7:0] cmd_byte_ignore;
    reg [7:0]  cmd_crc_auto;

    function [15:0] crc16_upd;
        input [15:0] c;
        input [7:0]  d;
        integer b;
        reg [15:0] cc;
        begin
            cc = c ^ {d, 8'h00};
            for (b = 0; b < 8; b = b + 1)
                cc = cc[15] ? ((cc << 1) ^ 16'h1021) : (cc << 1);
            crc16_upd = cc;
        end
    endfunction

    function [6:0] crc7;
        input [39:0] d;
        integer i;
        reg [6:0] c;
        begin
            c = 7'd0;
            for (i = 39; i >= 0; i = i - 1)
                c = {c[5:0], 1'b0} ^ ((c[6] ^ d[i]) ? 7'h09 : 7'h00);
            crc7 = c;
        end
    endfunction

    always @* cmd_crc_auto = {crc7({1'b1, cmd_idx, cmd_arg}), 1'b1};

    function [7:0] cmd_byte_n;
        input [3:0] c;
        begin
            case (c)
                4'd0: cmd_byte_n = {2'b01, cmd_idx};
                4'd1: cmd_byte_n = cmd_arg[31:24];
                4'd2: cmd_byte_n = cmd_arg[23:16];
                4'd3: cmd_byte_n = cmd_arg[15:8];
                4'd4: cmd_byte_n = cmd_arg[7:0];
                default: cmd_byte_n = cmd_crc;
            endcase
        end
    endfunction

    task start_byte(input [7:0] d);
        begin
            bt_data <= d;
            bt_start <= 1'b1;
        end
    endtask

    // CMD12 is issued with CS still asserted, including before a CRC retry.
    task end_stream(input again);
        begin
            retry_after_stop <= again;
            state <= S_STOP;
        end
    endtask

    // 发起一条命令：设置 cmd_* 后进入 S_CMD_ST
    always @(posedge clk) begin
        if (reset) begin
            block_ok <= 0;
            retry_after_stop <= 0;
            timeout_count <= 0;
            state      <= S_POWER;
            init_step  <= 4'd0;
            pwr_cnt    <= 17'd0;
            retry      <= 16'd0;
            div_len    <= DIV_INIT;
            busy       <= 1'b0;
            done       <= 1'b0;
            error      <= 1'b0;
            card_ready <= 1'b0;
            data_out   <= 8'd0;
            data_valid <= 1'b0;
            spi_cs     <= 1'b1;
            bt_start   <= 1'b0;
            bt_data    <= 8'hFF;
            cbyte      <= 4'd0;
            cmd_idx    <= 6'd0;
            cmd_arg    <= 32'd0;
            cmd_crc    <= 8'h01;
            r1         <= 8'hFF;
            extra_left <= 3'd0;
            extra_byte <= 8'd0;
            sec_left   <= 16'd0;
            lba_r      <= 32'd0;
            byte_cnt   <= 10'd0;
            crc_cnt    <= 2'd0;
            tok_cnt    <= 8'd0;
            cshi_wait  <= 1'b0;
            cmd_started<= 1'b0;
            read_cmd   <= 1'b0;
            sdhc       <= 1'b0;
            ocr0 <= 0; ocr1 <= 0; ocr2 <= 0; ocr3 <= 0;
            crc16 <= 16'h0000; crc_msb <= 8'h00; retry_sec <= 4'd0;
            blk_start <= 1'b0;
            wr_pending <= 1'b0; wr_cnt <= 10'd0; wcrc_msb <= 8'h00; wcrc_cnt <= 2'd0; wa <= 9'd0;
        end else begin
            block_ok <= 0;
            done       <= 1'b0;
            data_valid <= 1'b0;
            bt_start   <= 1'b0;
            blk_start  <= 1'b0;

            case (state)
                S_POWER: begin
                    spi_cs <= 1'b1;
                    if (pwr_cnt == 17'd126000) begin
                        tok_cnt <= 8'd0;
                        start_byte(8'hFF);
                        state <= S_PWRCLK;
                    end else pwr_cnt <= pwr_cnt + 17'd1;
                end

                S_PWRCLK: begin
                    spi_cs <= 1'b1;
                    if (bt_done) begin
                        if (tok_cnt == 8'd19) begin
                            state     <= S_INIT;
                            init_step <= 4'd0;
                        end else begin
                            tok_cnt <= tok_cnt + 8'd1;
                            start_byte(8'hFF);
                        end
                    end
                end

                S_INIT: begin
                    read_cmd <= 1'b0;
                    case (init_step)
                        4'd0: begin
                            spi_cs <= 1'b0;
                            cmd_idx <= 6'd0; cmd_arg <= 32'd0; cmd_crc <= 8'h95;
                            cbyte <= 4'd0; state <= S_CMD_ST; init_step <= 4'd1;
                        end
                        4'd1: begin
                            cmd_idx <= 6'd8; cmd_arg <= 32'h0000_01AA; cmd_crc <= 8'h87;
                            cbyte <= 4'd0; extra_left <= 3'd4; state <= S_CMD_ST; init_step <= 4'd2;
                        end
                        4'd2: begin
                            cmd_idx <= 6'd55; cmd_arg <= 32'd0; cmd_crc <= 8'h01;
                            cbyte <= 4'd0; extra_left <= 3'd0; state <= S_CMD_ST; init_step <= 4'd3;
                        end
                        4'd3: begin
                            cmd_idx <= 6'd41; cmd_arg <= 32'h40FF_8000; cmd_crc <= 8'h01;
                            cbyte <= 4'd0; extra_left <= 3'd0; state <= S_CMD_ST; init_step <= 4'd4;
                        end
                        4'd4: begin
                            if (r1 == 8'h00) begin
                                init_step <= 4'd5;
                            end else if (retry < 16'd6000) begin
                                // ACMD41 still busy: keep polling (a slow card can
                                // take hundreds of ms; the old 250 limit was too
                                // short and made init fail intermittently).
                                retry <= retry + 16'd1;
                                init_step <= 4'd2;
                            end else begin
                                // Still not ready after the long poll: restart the
                                // whole init from CMD0 instead of latching a
                                // terminal S_ERR (self-healing; card may have been
                                // left in a bad state, or needs a fresh CMD0).
                                retry     <= 16'd0;
                                init_step <= 4'd0;
                                spi_cs    <= 1'b1;
                            end
                        end
                        4'd5: begin
                            cmd_idx <= 6'd58; cmd_arg <= 32'd0; cmd_crc <= 8'h01;
                            cbyte <= 4'd0; extra_left <= 3'd4; state <= S_CMD_ST; init_step <= 4'd6;
                        end
                        4'd6: begin
                            cmd_idx <= 6'd16; cmd_arg <= 32'd512; cmd_crc <= 8'h15;
                            cbyte <= 4'd0; extra_left <= 3'd0; state <= S_CMD_ST; init_step <= 4'd7;
                        end
                        4'd7: begin
                            div_len <= DIV_DATA; init_step <= 4'd8;
                        end
                        4'd8: begin
                            spi_cs <= 1'b1;      // 空闲时 CS 高
                            card_ready <= 1'b1;
                            state <= S_IDLE;
                        end
                        default: state <= S_IDLE;
                    endcase
                end

                S_CMD_ST: begin
                    spi_cs <= 1'b0;
                    cmd_crc <= cmd_crc_auto;
                    start_byte(cmd_byte_n(4'd0));
                    state <= S_CMD_BY;
                end

                S_CMD_BY: begin
                    if (bt_done) begin
                        if (cbyte == 4'd5) begin
                            start_byte(8'hFF);   // 读 R1
                            timeout_count <= 0;
                            state <= STOP_TRANSMISSION && cmd_idx==12 ? S_STUFF : S_RESP;
                        end else begin
                            cbyte <= cbyte + 4'd1;
                            start_byte(cmd_byte_n(cbyte + 4'd1));
                        end
                    end
                end

                S_STOP: begin
                    cmd_idx <= 6'd12;
                    cmd_arg <= 0;
                    cbyte <= 0;
                    state <= S_CMD_ST;
                end
                S_STUFF: if (bt_done) begin
                    start_byte(8'hff);
                    state <= S_STOP_R1;
                end
                S_STOP_R1: if (bt_done) begin
                    timeout_count <= timeout_count + 1'b1;
                    if (&timeout_count || (!rxb[7] && rxb != 0)) state <= S_ERR;
                    else begin
                        start_byte(8'hff);
                        if (rxb == 0) state <= S_RELEASE;
                    end
                end
                S_RELEASE: if (bt_done) begin
                    timeout_count <= timeout_count + 1'b1;
                    if (&timeout_count) state <= S_ERR;
                    else if (rxb != 8'hff) start_byte(8'hff);
                    else begin
                        spi_cs <= 1;
                        cshi_wait <= 0;
                        tok_cnt <= 0;
                        state <= retry_after_stop ? S_GAP : S_CSHI2;
                    end
                end

                S_RESP: begin
                    if (bt_done) begin
                        if (rxb == 8'hFF) begin
                            start_byte(8'hFF);
                        end else begin
                            r1 <= rxb;
                            if (extra_left != 3'd0) begin
                                start_byte(8'hFF);
                                extra_byte <= 8'd0;
                                state <= S_EXTRA;
                            end else if (wr_pending) begin
                                if (rxb == 8'h00) begin
                                    start_byte(8'hFE);   // data start token
                                    wa      <= 9'd0;
                                    wr_cnt  <= 10'd0;
                                    crc16   <= 16'h0000;
                                    state   <= S_WTOK;
                                end else begin
                                    busy <= 1'b0; error <= 1'b1; spi_cs <= 1'b1; state <= S_ERR;
                                end
                            end else if (read_cmd) begin
                                if (rxb == 8'h00) begin
                                    start_byte(8'hFF);   // 等数据 token
                                    state <= S_TOK;
                                end else begin
                                    // R1 error (e.g. bad LBA): abort instead of hanging in S_TOK
                                    busy <= 1'b0; error <= 1'b1; spi_cs <= 1'b1; state <= S_ERR;
                                end
                            end else begin
                                spi_cs <= 1'b1;
                                state  <= S_CSHI;
                            end
                        end
                    end
                end

                S_EXTRA: begin
                    if (bt_done) begin
                    if (extra_left == 3'd4) begin
                        ocr0 <= rxb;
                        if (cmd_idx == 6'd58) sdhc <= rxb[6];  // CCS
                    end
                    else if (extra_left == 3'd3) ocr1 <= rxb;
                        else if (extra_left == 3'd2) ocr2 <= rxb;
                        else if (extra_left == 3'd1) ocr3 <= rxb;
                        if (extra_left == 3'd1) begin
                            extra_left <= 3'd0;
                            spi_cs <= 1'b1;
                            state  <= S_CSHI;
                        end else begin
                            extra_left <= extra_left - 3'd1;
                            start_byte(8'hFF);
                        end
                    end
                end

                S_CSHI: begin
                    if (!cshi_wait) begin
                        cshi_wait <= 1'b1;
                        tok_cnt   <= 8'd0;
                        start_byte(8'hFF);
                    end else if (bt_done) begin
                        if (tok_cnt == 8'd0) begin
                            tok_cnt <= 8'd1;
                            start_byte(8'hFF);
                        end else begin
                            tok_cnt   <= 8'd0;
                            cshi_wait <= 1'b0;
                            state     <= S_INIT;
                        end
                    end
                end

                S_IDLE: begin
                    if (start) begin
                        lba_r     <= lba;
                        sec_left  <= (sectors == 16'd0) ? 16'd1 : sectors;
                        cmd18     <= MULTI_SECTOR && (sectors > 16'd1);
                        busy      <= 1'b1;
                        error     <= 1'b0;
                        retry_sec <= 4'd0;
                        wr_pending <= wr;
                        state     <= wr ? S_WCMD : S_READ;
                    end
                end

                S_WCMD: begin
                    read_cmd   <= 1'b0;
                    spi_cs     <= 1'b0;
                    cmd_idx    <= 6'd24;
                    cmd_arg    <= lba_r;   // block (LBA) addressing: correct for SDHC/SDXC (all >=4GB)
                    cmd_crc    <= 8'h55;
                    cbyte      <= 4'd0;
                    extra_left <= 3'd0;
                    state      <= S_CMD_ST;
                end

                S_READ: begin
                    read_cmd   <= 1'b1;
                    spi_cs     <= 1'b0;
                    cmd_idx    <= cmd18 ? 6'd18 : 6'd17;
                    cmd_arg    <= lba_r;   // block (LBA) addressing: correct for SDHC/SDXC (all >=4GB)
                    cmd_crc    <= 8'h55;
                    cbyte      <= 4'd0;
                    extra_left <= 3'd0;
                    state      <= S_CMD_ST;
                end

                S_TOK: begin
                    if (bt_done && streaming && &timeout_count) state <= S_ERR;
                    else if (bt_done) begin
                        timeout_count <= timeout_count + 1'b1;
                        if (rxb == 8'hFE) begin
                            byte_cnt <= 10'd0;
                            crc16    <= 16'h0000;
                            timeout_count <= 0;
                            blk_start <= 1'b1;
                            state    <= S_DATA;
                        end
                        start_byte(8'hFF);
                    end
                end

                S_DATA: begin
                    if (bt_done) begin
                        data_out   <= rxb;
                        data_valid <= 1'b1;
                        crc16      <= crc16_upd(crc16, rxb);
                        if (byte_cnt == 10'd511) begin
                            crc_cnt <= 2'd0;
                            state   <= S_CRC;
                        end else
                            byte_cnt <= byte_cnt + 10'd1;
                        start_byte(8'hFF);
                    end
                end

                S_CRC: begin
                    if (bt_done) begin
                        if (crc_cnt == 2'd0) begin
                            crc_msb <= rxb;               // first CRC byte = MSB
                            crc_cnt <= 2'd1;
                            start_byte(8'hFF);
                        end else begin
                            // second CRC byte = LSB; compare {msb,lsb} to our CRC16
                            if (CHECK_CRC && ({crc_msb, rxb} !== crc16)) begin
                                if (retry_sec < MAX_RETRY) begin
                                    // re-read the SAME sector after a CS-high gap
                                    retry_sec <= retry_sec + 4'd1;
                                    spi_cs    <= 1'b1;
                                    tok_cnt   <= 8'd0;
                                    cshi_wait <= 1'b0;
                                    if (streaming) begin
                                        spi_cs <= 0;
                                        end_stream(1'b1);
                                    end else state <= S_GAP;
                                end else begin
                                    busy      <= 1'b0;
                                    error     <= 1'b1;
                                    retry_sec <= 4'd0;
                                    spi_cs    <= 1'b1;
                                    state     <= S_ERR;
                                end
                            end else begin
                                block_ok <= 1;
                                retry_sec <= 4'd0;
                                if (sec_left > 16'd1) begin
                                    sec_left  <= sec_left - 16'd1;
                                    lba_r     <= lba_r + (MULTI_SECTOR ? 32'd1 : 32'd0);
                                    tok_cnt   <= 8'd0;
                                    cshi_wait <= 1'b0;
                                    // CMD18：CS 保持低，直接等下一块 token（不再发命令）
                                    if (cmd18) begin start_byte(8'hFF); state <= S_TOK; end
                                    else begin spi_cs <= 1'b1; state <= S_GAP; end
                                end else if (streaming) begin
                                    end_stream(1'b0);
                                end else begin
                                    // 不在这里给 done：先走 CS 高间隔，间隔结束再 done，
                                    // 否则播放器会在间隔内发 start 而被丢掉
                                    spi_cs    <= 1'b1;
                                    tok_cnt   <= 8'd0;
                                    cshi_wait <= 1'b0;
                                    state     <= S_CSHI2;
                                end
                            end
                        end
                    end
                end

                S_GAP: begin
                    // CS-high gap (2 dummy bytes = 16 clocks) between blocks of a
                    // multi-sector read or before a CRC retry, then next CMD17.
                    spi_cs <= 1'b1;
                    if (!cshi_wait) begin
                        cshi_wait <= 1'b1;
                        tok_cnt   <= 8'd0;
                        start_byte(8'hFF);
                    end else if (bt_done) begin
                        if (tok_cnt == 8'd1) begin
                            tok_cnt   <= 8'd0;
                            cshi_wait <= 1'b0;
                            state     <= S_READ;
                        end else begin
                            tok_cnt <= tok_cnt + 8'd1;
                            start_byte(8'hFF);
                        end
                    end
                end

                S_CSHI2: begin
                    // 读完一扇区后的 CS 高电平间隔（2 个空字节 = 16 时钟）
                    spi_cs <= 1'b1;
                    if (!cshi_wait) begin
                        cshi_wait <= 1'b1;
                        tok_cnt   <= 8'd0;
                        start_byte(8'hFF);
                    end else if (bt_done) begin
                        if (tok_cnt == 8'd1) begin
                            tok_cnt   <= 8'd0;
                            cshi_wait <= 1'b0;
                            busy      <= 1'b0;
                            done      <= 1'b1;   // 间隔结束才报完成
                            state     <= S_IDLE;
                        end else begin
                            tok_cnt <= tok_cnt + 8'd1;
                            start_byte(8'hFF);
                        end
                    end
                end

                S_DONE: begin
                    spi_cs <= 1'b1;
                    state  <= S_IDLE;
                end

                // ---------------- CMD24 write block ----------------
                S_WTOK: begin
                    // 0xFE data-start token already being sent; then send data[0]
                    if (bt_done) begin
                        start_byte(wd);
                        crc16  <= crc16_upd(crc16, wd);
                        wa     <= 9'd1;
                        wr_cnt <= 10'd1;
                        state  <= S_WDATA;
                    end
                end

                S_WDATA: begin
                    if (bt_done) begin
                        if (wr_cnt == 10'd512) begin
                            // all 512 data bytes sent; send CRC16 (MSB then LSB)
                            wcrc_msb <= crc16[7:0];
                            wcrc_cnt <= 2'd0;
                            start_byte(crc16[15:8]);
                            state    <= S_WCRC;
                        end else begin
                            start_byte(wd);
                            crc16  <= crc16_upd(crc16, wd);
                            wa     <= wa + 9'd1;
                            wr_cnt <= wr_cnt + 10'd1;
                        end
                    end
                end

                S_WCRC: begin
                    if (bt_done) begin
                        if (wcrc_cnt == 2'd0) begin
                            wcrc_cnt <= 2'd1;
                            start_byte(wcrc_msb);      // CRC low byte
                        end else begin
                            state <= S_WRESP;
                            start_byte(8'hFF);         // clock in data response
                        end
                    end
                end

                S_WRESP: begin
                    if (bt_done) begin
                        if (rxb == 8'hFF) begin
                            // skip leading FF latency bytes until the data response token
                            start_byte(8'hFF);
                        end else if (rxb[3:0] == 4'b0101) begin
                            state <= S_WBUSY;
                            start_byte(8'hFF);
                        end else begin
                            busy <= 1'b0; error <= 1'b1; spi_cs <= 1'b1; state <= S_ERR;
                        end
                    end
                end

                S_WBUSY: begin
                    // card holds MISO low while programming; wait for 0xFF
                    if (bt_done) begin
                        if (rxb == 8'hFF) begin
                            spi_cs    <= 1'b1;
                            tok_cnt   <= 8'd0;
                            cshi_wait <= 1'b0;
                            state     <= S_WDONE;
                        end else
                            start_byte(8'hFF);
                    end
                end

                S_WDONE: begin
                    spi_cs <= 1'b1;
                    if (!cshi_wait) begin
                        cshi_wait <= 1'b1; tok_cnt <= 8'd0; start_byte(8'hFF);
                    end else if (bt_done) begin
                        if (tok_cnt == 8'd1) begin
                            tok_cnt <= 8'd0; cshi_wait <= 1'b0;
                            busy <= 1'b0; done <= 1'b1; state <= S_IDLE;
                        end else begin tok_cnt <= tok_cnt + 8'd1; start_byte(8'hFF); end
                    end
                end

                S_ERR: begin
                    spi_cs <= 1;
                    if (STOP_TRANSMISSION && card_ready) state <= S_IDLE;
                    busy  <= 1'b0;
                    error <= 1'b1;
                end

                default: state <= S_POWER;
            endcase
        end
    end

    assign dbg_state = state;
    assign dbg_step  = init_step;
    assign dbg_r1    = r1;

    // ready is purely combinational off the FSM state: high in S_IDLE only.
    assign ready = (state == S_IDLE);

endmodule
