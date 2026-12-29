`timescale 1ns / 1ps

// 80 columns x 30 rows, 8x16 pixels per character, backed by 32-bit text RAM.
// Stage 17 adds a blinking hardware text cursor (2-pixel underline in the
// foreground colour) and passes the VRAM scroll engine ports through.
module text_mode_renderer (
    input  wire        clk,
    input  wire        reset,
    input  wire        host_write_en,
    input  wire [11:0] host_write_addr,
    input  wire [31:0] host_write_data,
    input  wire        frame_start,
    // hardware text cursor
    input  wire [6:0]  cursor_col,
    input  wire [4:0]  cursor_row,
    input  wire        cursor_en,
    // scroll engine (VRAM)
    input  wire        scroll_req,
    input  wire [31:0] scroll_cell,
    output wire        scroll_busy,
    input  wire [9:0] pixel_x,
    input  wire [9:0] pixel_y,
    input  wire       active_video,
    output wire [7:0] rgb332,
    output wire       vram_ready
);

    wire [6:0] cell_col;
    wire [4:0] cell_row;
    wire [11:0] cell_address;
    wire [11:0] video_read_address;
    wire [31:0] cell_data;
    wire [7:0] font_row;
    reg [7:0] rgb332_reg;

    assign cell_col = pixel_x[9:3];
    assign cell_row = pixel_y[8:4];
    assign cell_address = {1'b0, cell_row, 6'b000000} +
                          {3'b000, cell_row, 4'b0000} +
                          {5'b00000, cell_col};
    assign video_read_address = active_video ? cell_address : 12'd0;

    text_vram vram (
        .clk             (clk),
        .reset           (reset),
        .host_write_en   (host_write_en),
        .host_write_addr (host_write_addr),
        .host_write_data (host_write_data),
        .scroll_req      (scroll_req),
        .scroll_cell     (scroll_cell),
        .scroll_busy     (scroll_busy),
        .video_read_addr (video_read_address),
        .video_read_data (cell_data),
        .init_done       (vram_ready)
    );

    font_rom_8x16 font (
        .clk       (clk),
        .pixel_ce  (1'b1),
        .char_code (cell_data[7:0]),
        .bold      (cell_data[24]),
        .glyph_y   (pixel_y[3:0]),
        .font_row  (font_row)
    );

    // ---- blinking cursor: toggle every 30 frames (~0.5 s at 60 Hz) ----
    reg [4:0] blink_cnt;
    reg       blink_on;
    always @(posedge clk) begin
        if (reset) begin
            blink_cnt <= 5'd0;
            blink_on  <= 1'b1;
        end else if (frame_start) begin
            if (blink_cnt == 5'd29) begin
                blink_cnt <= 5'd0;
                blink_on  <= ~blink_on;
            end else begin
                blink_cnt <= blink_cnt + 5'd1;
            end
        end
    end

    wire cur_here  = cursor_en & blink_on & vram_ready & active_video &
                     (cell_col == cursor_col) & (cell_row == cursor_row);
    wire underline = (pixel_y[3:0] >= 4'd14);   // bottom 2 scanlines

    always @(posedge clk) begin
        if (reset)
            rgb332_reg <= 8'h00;
        else
            rgb332_reg <= (!active_video || !vram_ready) ? 8'h00 :
                          (cur_here && underline) ? cell_data[15:8] :
                          font_row[3'd7 - pixel_x[2:0]] ?
                          cell_data[15:8] : cell_data[23:16];
    end

    assign rgb332 = rgb332_reg;

endmodule
