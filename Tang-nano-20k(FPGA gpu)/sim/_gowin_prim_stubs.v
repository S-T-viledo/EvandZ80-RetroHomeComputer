// Minimal Gowin primitive blackboxes for iverilog lint/elaboration only.
// (Do NOT synthesize. Production uses the real Gowin primitives.)
module rPLL(input CLKIN, input CLKFB, input RESET, input RESET_P,
            input [5:0] FBDSEL, IDSEL, ODSEL, input [3:0] PSDA, DUTYDA, FDLY,
            output CLKOUT, CLKOUTP, CLKOUTD, CLKOUTD3, LOCK);
    parameter FCLKIN = "27.0";
    parameter DYN_IDIV_SEL = "false", IDIV_SEL = 0;
    parameter DYN_FBDIV_SEL = "false", FBDIV_SEL = 0;
    parameter DYN_ODIV_SEL = "false", ODIV_SEL = 0;
    parameter PSDA_SEL = "0000", DYN_DA_EN = "false", DUTYDA_SEL = "1000";
    parameter CLKOUT_FT_DIR = 1'b1, CLKOUTP_FT_DIR = 1'b1;
    parameter CLKOUT_DLY_STEP = 0, CLKOUTP_DLY_STEP = 0;
    parameter CLKFB_SEL = "internal";
    parameter CLKOUT_BYPASS = "false", CLKOUTP_BYPASS = "false";
    parameter CLKOUTD_BYPASS = "false", CLKOUTD_SRC = "CLKOUT";
    parameter CLKOUTD3_SRC = "CLKOUT", DYN_SDIV_SEL = 2, DEVICE = "";
endmodule

module ODDR(output Q0, Q1, input D0, D1, TX, CLK);
endmodule

// ---- behavioural stubs for iverilog elaboration only ----
module CLKDIV #(parameter DIV_MODE="2", GSREN="false", ID="") (
    output reg CLKOUT, input CALIB, input HCLKIN, input RESETN);
    reg [7:0] cnt;
    always @(posedge HCLKIN or negedge RESETN) begin
        if (!RESETN) begin cnt<=0; CLKOUT<=0; end
        else begin
            if (DIV_MODE=="2") begin cnt<=cnt+1; CLKOUT<=cnt[0]; end
            else if (DIV_MODE=="4") begin cnt<=cnt+1; CLKOUT<=(cnt[1:0]==2'd1); end
            else if (DIV_MODE=="5") begin cnt<=cnt==4 ? 0 : cnt+1; CLKOUT<=(cnt<2); end
            else begin cnt<=cnt+1; CLKOUT<=cnt[0]; end
        end
    end
endmodule

module OSER10 (output Q, input D0,D1,D2,D3,D4,D5,D6,D7,D8,D9,
               input PCLK, FCLK, RESET);
    assign Q = D0;   // elaboration stub only
endmodule
