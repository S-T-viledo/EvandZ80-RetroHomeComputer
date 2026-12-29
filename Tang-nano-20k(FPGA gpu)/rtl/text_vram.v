`timescale 1ns / 1ps

// 80x30 text video RAM.
//
// Cell format: [7:0] char, [15:8] fg RGB332, [23:16] bg RGB332,
//              [24] bold, [31:25] reserved.
//
// Ports: A = host/init write, B = continuously-clocked video read.
// Stage 17 adds a SCROLL engine: on scroll_req it shifts rows 1..29 into
// rows 0..28 and fills row 29 with scroll_cell (space in the current
// colours).  The copy reuses the read port, so the host should issue it
// during vblank (z80_gpu_top gates the request on vblank) and wait for
// scroll_busy to clear.
module text_vram (
    input  wire        clk,
    input  wire        reset,

    input  wire        host_write_en,
    input  wire [11:0] host_write_addr,
    input  wire [31:0] host_write_data,

    // Stage 17 scroll
    input  wire        scroll_req,
    input  wire [31:0] scroll_cell,
    output reg         scroll_busy,

    input  wire [11:0] video_read_addr,
    output reg  [31:0] video_read_data,
    output reg         init_done
);

    localparam [11:0] LAST_CELL = 12'd2399;

    localparam [1:0] S_IDLE = 2'd0;
    localparam [1:0] S_RD   = 2'd1;
    localparam [1:0] S_WR   = 2'd2;
    localparam [1:0] S_CLR  = 2'd3;

    reg [31:0] memory [0:2399];
    reg [11:0] init_addr;
    reg [6:0]  init_col;
    reg [4:0]  init_row;

    wire [7:0] init_char;
    wire [7:0] init_foreground;
    wire [7:0] init_background;
    wire       init_bold;
    wire [31:0] init_cell;

    text_test_screen initial_screen (
        .cell_col   (init_col),
        .cell_row   (init_row),
        .char_code  (init_char),
        .foreground (init_foreground),
        .background (init_background),
        .bold        (init_bold)
    );

    assign init_cell = {
        7'b0000000, init_bold, init_background, init_foreground, init_char
    };

    // ---- scroll engine state ----
    reg [1:0]  sst;
    reg [11:0] sad;
    // read address: during the scroll read phase fetch row+1 (sad+80)
    wire [11:0] raddr = (sst == S_RD) ? (sad + 12'd80) : video_read_addr;

    always @(posedge clk) begin
        if (!reset) begin
            if (!init_done) begin
                memory[init_addr] <= init_cell;
            end else if (scroll_busy) begin
                if (sst == S_WR)
                    memory[sad] <= video_read_data;      // copy row+1 down
                else if (sst == S_CLR)
                    memory[sad] <= scroll_cell;           // blank last row
            end else if (host_write_en && (host_write_addr <= LAST_CELL)) begin
                memory[host_write_addr] <= host_write_data;
            end
            video_read_data <= memory[raddr];
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            sst         <= S_IDLE;
            sad         <= 12'd0;
            scroll_busy <= 1'b0;
        end else begin
            case (sst)
                S_IDLE: if (scroll_req && init_done) begin
                    sst         <= S_RD;
                    sad         <= 12'd0;
                    scroll_busy <= 1'b1;
                end
                S_RD: sst <= S_WR;
                S_WR: begin
                    if (sad == 12'd2319) begin
                        sad <= 12'd2320;
                        sst <= S_CLR;
                    end else begin
                        sad <= sad + 12'd1;
                        sst <= S_RD;
                    end
                end
                S_CLR: begin
                    if (sad == 12'd2399) begin
                        scroll_busy <= 1'b0;
                        sst         <= S_IDLE;
                    end else begin
                        sad <= sad + 12'd1;
                    end
                end
            endcase
        end
    end

    // ---- init / diagnostics screen (unchanged) ----
    always @(posedge clk) begin
        if (reset) begin
            init_addr <= 12'd0;
            init_col  <= 7'd0;
            init_row  <= 5'd0;
            init_done <= 1'b0;
        end else if (!init_done) begin
            if (init_addr == LAST_CELL) begin
                init_done <= 1'b1;
            end else begin
                init_addr <= init_addr + 12'd1;
                if (init_col == 7'd79) begin
                    init_col <= 7'd0;
                    init_row <= init_row + 5'd1;
                end else begin
                    init_col <= init_col + 7'd1;
                end
            end
        end
    end

endmodule
