`timescale 1ns / 1ps

// Combinational Stage 2 diagnostic pattern. In Stage 3 it is used only by the
// power-up sequencer to initialize the writable 80x30 text video RAM.
module text_test_screen (
    input  wire [6:0] cell_col,
    input  wire [4:0] cell_row,
    output reg  [7:0] char_code,
    output reg  [7:0] foreground,
    output reg  [7:0] background,
    output reg        bold
);

    function [7:0] color8;
        input [2:0] index;
        begin
            case (index)
                3'd0: color8 = 8'hff; // white
                3'd1: color8 = 8'he0; // red
                3'd2: color8 = 8'h1c; // green
                3'd3: color8 = 8'hfc; // yellow
                3'd4: color8 = 8'h03; // blue
                3'd5: color8 = 8'he3; // magenta
                3'd6: color8 = 8'h1f; // cyan
                default: color8 = 8'h92; // gray
            endcase
        end
    endfunction

    function [7:0] title_char;
        input [5:0] index;
        begin
            case (index)
                6'd0: title_char = "Z";
                6'd1: title_char = "8";
                6'd2: title_char = "0";
                6'd3: title_char = " ";
                6'd4: title_char = "F";
                6'd5: title_char = "P";
                6'd6: title_char = "G";
                6'd7: title_char = "A";
                6'd8: title_char = " ";
                6'd9: title_char = "G";
                6'd10: title_char = "P";
                6'd11: title_char = "U";
                6'd12: title_char = " ";
                6'd13: title_char = "-";
                6'd14: title_char = " ";
                6'd15: title_char = "8";
                6'd16: title_char = "0";
                6'd17: title_char = "X";
                6'd18: title_char = "3";
                6'd19: title_char = "0";
                6'd20: title_char = " ";
                6'd21: title_char = "T";
                6'd22: title_char = "E";
                6'd23: title_char = "X";
                6'd24: title_char = "T";
                6'd25: title_char = " ";
                6'd26: title_char = "M";
                6'd27: title_char = "O";
                6'd28: title_char = "D";
                6'd29: title_char = "E";
                default: title_char = " ";
            endcase
        end
    endfunction

    function [7:0] ascii_label;
        input [3:0] index;
        input       upper_page;
        begin
            case (index)
                4'd0: ascii_label = "A";
                4'd1: ascii_label = "S";
                4'd2: ascii_label = "C";
                4'd3: ascii_label = "I";
                4'd4: ascii_label = "I";
                4'd5: ascii_label = " ";
                4'd6: ascii_label = upper_page ? "6" : "2";
                4'd7: ascii_label = "0";
                4'd8: ascii_label = "-";
                4'd9: ascii_label = upper_page ? "7" : "5";
                4'd10: ascii_label = "F";
                default: ascii_label = " ";
            endcase
        end
    endfunction

    function [7:0] sample_char;
        input [6:0] col;
        input       background_sample;
        begin
            case (col)
                7'd1: sample_char = background_sample ? "B" : "F";
                7'd2: sample_char = "G";
                7'd3: sample_char = " ";
                7'd4: sample_char = "R";
                7'd5: sample_char = "G";
                7'd6: sample_char = "B";
                7'd7: sample_char = "3";
                7'd8: sample_char = "3";
                7'd9: sample_char = "2";
                default: begin
                    if ((col >= 7'd14) && (col <= 7'd76))
                        sample_char = 8'h21 + (col - 7'd14);
                    else
                        sample_char = " ";
                end
            endcase
        end
    endfunction

    reg [2:0] sample_index;

    always @* begin
        char_code = 8'h20;
        foreground = 8'hff;
        background = 8'h00;
        bold = 1'b0;
        sample_index = 3'd0;

        if ((cell_row == 5'd0) || (cell_row == 5'd2)) begin
            char_code = "=";
            foreground = 8'h1f;
            background = 8'h03;
        end else if (cell_row == 5'd1) begin
            foreground = 8'hff;
            background = 8'h03;
            bold = 1'b1;
            if ((cell_col >= 7'd25) && (cell_col < 7'd55))
                char_code = title_char(cell_col - 7'd25);
        end else if (cell_row == 5'd4) begin
            if ((cell_col >= 7'd2) && (cell_col < 7'd13)) begin
                char_code = ascii_label(cell_col - 7'd2, 1'b0);
                bold = 1'b1;
            end else if (cell_col >= 7'd16)
                char_code = 8'h20 + (cell_col - 7'd16);
            foreground = 8'hfc;
        end else if (cell_row == 5'd6) begin
            if ((cell_col >= 7'd2) && (cell_col < 7'd13)) begin
                char_code = ascii_label(cell_col - 7'd2, 1'b1);
                bold = 1'b1;
            end else if ((cell_col >= 7'd16) && (cell_col < 7'd48))
                char_code = 8'h60 + (cell_col - 7'd16);
            foreground = 8'h1f;
        end else if ((cell_row >= 5'd9) && (cell_row <= 5'd16)) begin
            sample_index = cell_row[2:0] - 3'd1;
            char_code = sample_char(cell_col, 1'b0);
            bold = (cell_col <= 7'd9);
            foreground = color8(sample_index);
            background = 8'h00;
        end else if ((cell_row >= 5'd19) && (cell_row <= 5'd26)) begin
            sample_index = cell_row[2:0] - 3'd3;
            char_code = sample_char(cell_col, 1'b1);
            bold = (cell_col <= 7'd9);
            foreground = (sample_index == 3'd0) ? 8'h00 : 8'hff;
            background = color8(sample_index);
        end else if (cell_row == 5'd28) begin
            foreground = 8'hff;
            background = 8'h49;
            if ((cell_col >= 7'd8) && (cell_col < 7'd72)) begin
                char_code = "#";
                bold = (cell_col >= 7'd40);
            end
        end else if (cell_row == 5'd29) begin
            char_code = "=";
            foreground = 8'he3;
            background = 8'h03;
        end
    end

endmodule
