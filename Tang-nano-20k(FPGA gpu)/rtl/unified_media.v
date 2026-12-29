// Read-only FAT32 player. 10h picture, 11h interleaved movie, 12h PCM, 13h RGB565,
// 1fh stop. A movie block is 76800 RGB332 pixels + 3200 LE samples + 256 pad bytes.
module unified_media(
    input wire sys, reset, clk, rst,
    input wire [7:0] command, argument,
    input wire cw, aw, fb_ready,
    input wire sector_pop,
    output wire [7:0] sector_data,
    output wire [7:0] status, pointer,
    output wire spi_clk, spi_cs, spi_mosi,
    input wire spi_miso, sample_tick, commit,
    output reg signed [15:0] pcm,
    output reg [2:0] view,
    output wire req, output wire still, input wire ack,
    output wire [22:0] addr, output wire [31:0] word_out
);
    reg [87:0] args, filename;
    reg [3:0] nargs;
    reg [1:0] mode;
    reg raw_sector;
    // 16h: four little-endian LBA bytes. Snapshot a verified sector into
    // dual-clock RAM. The host consumes it only after BUSY has cleared.
    reg [7:0] snapshot [0:511];
    reg [9:0] cursor;
    reg [7:0] sector_q;
    reg ready_meta, raw_ready, complete_sector;
    always @(posedge sys) begin
        ready_meta <= complete_sector;
        raw_ready <= ready_meta;
        sector_q <= snapshot[cursor[8:0]];
        if (reset || cw) cursor <= 0;
        else if (sector_pop && raw_ready && !cursor[9]) cursor <= cursor + 1'b1;
    end
    assign sector_data = raw_ready && raw_sector && !cursor[9] && !status[0] ? sector_q : 8'd0;
    reg start_toggle, stop_toggle, sample_toggle, invalid;
    reg [2:0] starts, stops, ticks;
    wire start = starts[2] ^ starts[1];
    wire stop = stops[2] ^ stops[1];
    wire tick = ticks[2] ^ ticks[1];
    reg [7:0] meta, synced;
    reg [3:0] state;
    localparam IDLE=0, OPEN=1, FIND=2, NEXT=3, READ=4, FETCH=5,
        BYTE_IN=6, WRITE=7, ADVANCE=8, SWAP=9, DISPLAY=10, ENDING=11,
        DRAIN=12, HELD=13, CHECK_SIZE=14;
    reg failed, late, playing;
    // Before exposing the card to host commands, try the optional raw
    // GB2312 grid. A missing font must not poison normal media playback.
    reg boot_font, font_loaded;
    wire card, sd_busy, done, error;
    assign status = synced | {5'b0,invalid,2'b0};
    assign pointer = {4'b0,nargs};
    // Bundled data stays fixed until the operation returns to idle.
    always @(posedge sys) begin
        if (reset) begin
            start_toggle <= 0;
            stop_toggle <= 0;
            sample_toggle <= 0;
            nargs <= 0;
            invalid <= 0;
            meta <= 0;
            synced <= 0;
            mode <= 0;
            raw_sector <= 0;
        end else begin
            meta <= {1'b0,font_loaded,late,|view,card && !boot_font,failed,playing,state!=IDLE};
            synced <= meta;
            if (sample_tick) sample_toggle <= ~sample_toggle;
            if (aw && nargs < 11) begin
                args <= {argument,args[87:8]};
                nargs <= nargs + 1'b1;
            end
            if (cw) begin
                nargs <= 0;
                invalid <= 0;
                if (command == 8'h1f) stop_toggle <= ~stop_toggle;
                else if (command == 8'h16 && nargs == 4 && !synced[0] && synced[3]) begin
                    filename <= args;
                    mode <= 0;
                    raw_sector <= 1;
                    start_toggle <= ~start_toggle;
                end
                else if (command >= 8'h10 && command <= 8'h13 &&
                         nargs == 11 && !synced[0] && synced[3]) begin
                    filename <= args;
                    raw_sector <= 0;
                    mode <= command[1:0];
                    start_toggle <= ~start_toggle;
                end else if (command != 0) invalid <= 1;
            end
        end
    end
    always @(posedge clk) begin
        starts <= rst ? 0 : {starts[1:0],start_toggle};
        stops <= rst ? 0 : {stops[1:0],stop_toggle};
        ticks <= rst ? 0 : {ticks[1:0],sample_toggle};
    end

    wire lookup = state == OPEN || state == FIND;
    wire found, bad, contiguous, fat_req;
    wire [31:0] base, size, fat_lba;
    wire [8:0] fat_addr;
    wire [7:0] data_in;
    reg [31:0] lba;
    reg [22:0] sectors;
    reg [10:0] block_left;
    reg [8:0] offset;
    always @(posedge clk)
        if (state == BYTE_IN && raw_sector) snapshot[offset] <= data_in;
    fat32_lookup #(.RAW_MODE(1),.STRICT_RUN(1)) directory(
        .clk(clk), .rst(rst || !lookup), .card_ready(card), .open(state==OPEN), .name(boot_font ? "TNF   61KZH" : filename),
        .found(found), .error(bad), .file_lba(base), .file_size(size),
        .contiguous(contiguous), .bd_req(fat_req), .bd_lba(fat_lba),
        .bd_busy(sd_busy), .bd_done(done), .bd_error(error),
        .bd_raddr(fat_addr), .bd_rdata(data_in));
    unified_card card_reader(
        .movie_start(state==NEXT && mode==1 && block_left==163),
        .abort((stop && !boot_font) || state==DRAIN),
        .clk(clk), .rst(rst), .req(lookup ? fat_req : state==NEXT),
        .req_lba(lookup ? fat_lba : lba), .busy(sd_busy), .done(done),
        .error(error), .raddr(lookup ? fat_addr : offset), .rdata(data_in),
        .sd_cs(spi_cs), .sd_clk(spi_clk), .sd_mosi(spi_mosi),
        .sd_miso(spi_miso), .card_ready(card));

    wire wide_photo = mode == 3;
    wire picture = mode == 0 || wide_photo;
    assign still = picture;
    wire movie = mode == 1;
    wire [10:0] block_size = wide_photo ? 1200 : picture ? 600 : movie ? 163 : 8;
    reg bank; // PCM ping-pong, independent of the display ring
    reg [1:0] video_page; // 1..3, each 256 KiB

    reg [17:0] pixel_word;
    reg [31:0] packed_word;
    reg [11:0] write_sample, read_sample;
    reg [7:0] low_byte;
    reg [15:0] samples [0:8191];
    reg [15:0] audio_q;
    wire audio_byte = !picture && (!movie || block_left <= 13);
    assign req = state == WRITE;
    assign addr = boot_font ? {3'b010,pixel_word,2'b00}
                      : movie ? {3'b011,video_page,pixel_word[15:0],2'b00}
                        : {(wide_photo ? 3'b110 : 3'b011),pixel_word,2'b00};
    assign word_out = packed_word;
    always @(posedge clk) begin
        if (state == BYTE_IN && audio_byte && offset[0])
            samples[{bank,write_sample}] <= {data_in,low_byte};
        audio_q <= samples[{~bank,read_sample}];
    end
    // Return a complete sample after each I2S tick. The next I2S latch
    // is 2624 system clocks later, long after the sample has settled.
    reg signed [15:0] sample_out;
    reg [15:0] sample_delay;
    always @(posedge sys) begin
        sample_delay <= reset ? 16'd0 : {sample_delay[14:0],sample_tick};
        if (reset) pcm <= 0;
        else if (sample_delay[15]) pcm <= sample_out;
    end
    reg [3:0] drain_delay;
    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            complete_sector <= 0;
            boot_font <= 1;
            font_loaded <= 0;
            failed <= 0;
            late <= 0;
            view <= 0;
            playing <= 0;
            sample_out <= 0;
            bank <= 0;
            read_sample <= 0;
        end else begin
            if (tick) begin
                sample_out <= playing ? audio_q : 16'd0;
                if (playing) begin
                    read_sample <= read_sample + 1'b1;
                    if (read_sample == (movie ? 3199 : 2047)) playing <= 0;
                end else if (read_sample != 0 && state != ENDING && state != DRAIN)
                    late <= 1;
            end
            case (state)
                IDLE: if (boot_font) begin
                    if (card) state <= OPEN;
                end else if (start) begin
                    complete_sector <= 0;
                    failed <= 0;
                    late <= 0;
                    bank <= 0;
                    video_page <= 1;
                    if (raw_sector) begin
                        lba <= filename[87:56];
                        state <= NEXT;
                    end else state <= OPEN;
                end
                OPEN: state <= FIND;
                FIND: if (boot_font) begin
                    if (bad || (found && (!contiguous || size != 282752))) begin
                        boot_font <= 0;
                        state <= IDLE;
                    end else if (found) begin
                        lba <= base;
                        block_left <= 553;
                        pixel_word <= 0;
                        state <= CHECK_SIZE;
                    end
                end else if (bad || (found && (!contiguous || |size[8:0] ||
                          (picture && size != (wide_photo ? 614400 : 307200))))) begin
                    failed <= 1;
                    state <= DRAIN;
                end else if (found) begin
                    lba <= base;
                    sectors <= size[31:9];
                    state <= CHECK_SIZE;
                end
                CHECK_SIZE: if (boot_font) begin
                    if (fb_ready) state <= NEXT;
                end else if (sectors < block_size) begin
                    failed <= 1;
                    state <= DRAIN;
                end else if (fb_ready) begin
                    block_left <= block_size;
                    pixel_word <= 0;
                    write_sample <= 0;
                    state <= NEXT;
                end
                NEXT: state <= READ;
                READ: if (done) begin
                    if (error && boot_font) begin
                        boot_font <= 0;
                        state <= IDLE;
                    end else if (error) begin
                        failed <= 1;
                        state <= DRAIN;
                    end else begin
                        offset <= 0;
                        state <= FETCH;
                    end
                end
                FETCH: state <= BYTE_IN; // registered sector RAM
                BYTE_IN: if (raw_sector) begin
                    offset <= offset + 1'b1;
                    if (&offset) begin
                        complete_sector <= 1;
                        state <= IDLE;
                    end else state <= FETCH;
                end else if (audio_byte) begin
                    low_byte <= data_in;
                    if (offset[0]) write_sample <= write_sample + 1'b1;
                    state <= ADVANCE;
                end else begin
                    packed_word <= movie ? {data_in,data_in,packed_word[31:16]} : {data_in,packed_word[31:8]};
                    state <= (movie ? offset[0] : &offset[1:0]) ? WRITE : ADVANCE;
                end
                WRITE: if (ack) state <= ADVANCE;
                ADVANCE: begin
                    if (!audio_byte && (movie ? offset[0] : &offset[1:0]))
                        pixel_word <= pixel_word + 1'b1;
                    offset <= offset + 1'b1;
                    // 552 sectors plus 128 bytes. Never copy cluster slack.
                    if (boot_font && block_left == 1 && offset == 127) begin
                        font_loaded <= 1;
                        boot_font <= 0;
                        state <= IDLE;
                    end else if (&offset) begin
                        lba <= lba + 1'b1;
                        sectors <= sectors - 1'b1;
                        block_left <= block_left - 1'b1;
                        state <= block_left == 1 ? SWAP : NEXT;
                    end else state <= FETCH;
                end
                SWAP: if (!playing) begin
                    if (picture) view <= wide_photo ? 3'b001 : 3'b100;
                    if (movie) begin
                        view <= {1'b1,video_page};
                        video_page <= video_page == 3 ? 1 : video_page + 1'b1;
                    end
                    bank <= ~bank;
                    playing <= !picture;
                    read_sample <= 0;
                    state <= DISPLAY;
                end
                // The third page lets decoding start before the next vblank.
                // 3200 I2S samples span nearly four display frames.
                DISPLAY: if (!picture || commit)
                    state <= picture ? HELD : sectors == 0 ? ENDING : CHECK_SIZE;
                HELD: state <= HELD;
                ENDING: if (!playing) state <= DRAIN;
                DRAIN: begin
                    playing <= 0;
                    read_sample <= 0;
                    view <= 0;
                    if (drain_delay != 0) drain_delay <= drain_delay - 1'b1;
                    else if (!sd_busy && commit) state <= IDLE;
                end
                default: state <= DRAIN;
            endcase
            if (state != DRAIN) drain_delay <= 15;
            if (stop && !boot_font) begin
                complete_sector <= 0;
                view <= 0;
                playing <= 0;
                sample_out <= 0;
                state <= DRAIN;
            end
        end
    end
endmodule
