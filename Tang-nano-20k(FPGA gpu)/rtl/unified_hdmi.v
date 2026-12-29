module unified_hdmi (
    input  wire        pixel_ce,
    input  wire        clk,        // 126 MHz system clock
    input  wire        reset,      // active high
    input  wire [7:0]  rgb332,
    input  wire [15:0] rgb565,
    input  wire        wide,
    input  wire        de,         // active video
    input  wire        hs,
    input  wire        vs,
    output wire [2:0]  tmds_d,     // {red, green, blue}, each a diff pair
    output wire        tmds_clk
);

    // ---- 25.2 MHz pixel clock = 126 / 5 ----
    wire pclk;
    CLKDIV #(.DIV_MODE("5")) u_div (
        .CLKOUT (pclk),
        .CALIB  (1'b0),
        .HCLKIN (clk),
        .RESETN (~reset)
    );

    // Clocks share the same PLL, exactly five system ticks per pixel.
    // Delay the reader by 2-3 pixels so a slot is stable on both sides
    // of the sampling edge, independent of CLKDIV's startup phase.
    reg [19:0] slots [0:7];
    reg [2:0] wr,rd;
    reg started;
    reg [1:0] sync;
    reg [19:0] pixel;
    // Sample the cursor and both colour buses at the original pixel edge.
    // Select the format one clock later, before entering the slot RAM.
    reg [7:0] sample8;
    reg [15:0] sample16;
    reg [3:0] sample_ctl;
    reg publish;
    always @(posedge clk) begin
        publish <= !reset && pixel_ce;
        sample8 <= rgb332;
        sample16 <= rgb565;
        sample_ctl <= {de,vs,hs,wide};
    end

    always @(posedge clk) begin
        if (reset) begin
            started <= 0;
            wr <= 0;
        end else if (publish) begin
            slots[wr] <= {sample_ctl,sample_ctl[0] ? sample16 : {8'd0,sample8}};
            started <= 1;
            wr <= wr + 1'b1;
        end
    end
    always @(posedge pclk or posedge reset) begin
        if (reset) begin
            sync <= 0;
            rd <= 0;
            pixel <= 0;
        end else begin
            sync <= {sync[0],started};
            if (sync[1]) begin
                pixel <= slots[rd];
                rd <= rd + 1'b1;
            end
        end
    end
    wire [15:0] rgb = pixel[15:0];
    wire [7:0] r8 = pixel[16] ? {rgb[15:11],rgb[15:13]} : {rgb[7:5],rgb[7:5],rgb[7:6]};
    wire [7:0] g8 = pixel[16] ? {rgb[10:5],rgb[10:9]} : {rgb[4:2],rgb[4:2],rgb[4:3]};
    wire [7:0] b8 = pixel[16] ? {rgb[4:0],rgb[4:2]} : {4{rgb[1:0]}};
    wire [9:0] sym_r,sym_g,sym_b;
    unified_tmds enc_r(pclk,pixel[19],2'b00,r8,sym_r);
    unified_tmds enc_g(pclk,pixel[19],2'b00,g8,sym_g);
    unified_tmds enc_b(pclk,pixel[19],pixel[18:17],b8,sym_b);

    // TMDS clock channel: 1111100000 per pixel -> 25.2 MHz square
    wire [9:0] sym_c = 10'b1111100000;

    // ---- 10:1 serialisers ----
    OSER10 oser_clk (
        .Q(tmds_clk), .PCLK(pclk), .FCLK(clk), .RESET(reset),
        .D0(sym_c[0]), .D1(sym_c[1]), .D2(sym_c[2]), .D3(sym_c[3]), .D4(sym_c[4]),
        .D5(sym_c[5]), .D6(sym_c[6]), .D7(sym_c[7]), .D8(sym_c[8]), .D9(sym_c[9]));

    OSER10 oser_b (   // TMDS data0 = Blue
        .Q(tmds_d[0]), .PCLK(pclk), .FCLK(clk), .RESET(reset),
        .D0(sym_b[0]), .D1(sym_b[1]), .D2(sym_b[2]), .D3(sym_b[3]), .D4(sym_b[4]),
        .D5(sym_b[5]), .D6(sym_b[6]), .D7(sym_b[7]), .D8(sym_b[8]), .D9(sym_b[9]));

    OSER10 oser_g (   // TMDS data1 = Green
        .Q(tmds_d[1]), .PCLK(pclk), .FCLK(clk), .RESET(reset),
        .D0(sym_g[0]), .D1(sym_g[1]), .D2(sym_g[2]), .D3(sym_g[3]), .D4(sym_g[4]),
        .D5(sym_g[5]), .D6(sym_g[6]), .D7(sym_g[7]), .D8(sym_g[8]), .D9(sym_g[9]));

    OSER10 oser_r (   // TMDS data2 = Red
        .Q(tmds_d[2]), .PCLK(pclk), .FCLK(clk), .RESET(reset),
        .D0(sym_r[0]), .D1(sym_r[1]), .D2(sym_r[2]), .D3(sym_r[3]), .D4(sym_r[4]),
        .D5(sym_r[5]), .D6(sym_r[6]), .D7(sym_r[7]), .D8(sym_r[8]), .D9(sym_r[9]));

endmodule

// Registered DVI symbol. Bit 8 selects XOR (1) or XNOR (0).
module unified_tmds(input wire clk,de,input wire [1:0] ctrl,
                    input wire [7:0] din,output reg [9:0] dout);
    function [3:0] ones(input [7:0] d);
        integer j;
        begin
            ones=0;
            for(j=0;j<8;j=j+1) ones=ones+d[j];
        end
    endfunction
    wire [3:0] n=ones(din);
    wire use_xor=n<4 || (n==4 && din[0]);
    wire [7:0] q;
    assign q[0]=din[0];
    genvar i;
    generate for(i=1;i<8;i=i+1) begin : encode
        assign q[i]=q[i-1]^din[i]^!use_xor;
    end endgenerate

    reg signed [5:0] disparity;
    wire signed [5:0] balance = $signed({1'b0,ones(q),1'b0}) - 6'sd8;
    wire flip = (disparity==0 || balance==0) ? !use_xor :
                (disparity[5]==balance[5]);
    wire signed [5:0] flags = (flip != use_xor) ? 6'sd0 :
                               flip ? 6'sd2 : -6'sd2;
    always @(posedge clk) begin
        if (!de) begin
            disparity <= 0;
            case (ctrl)
                0: dout <= 10'b1101010100;
                1: dout <= 10'b0010101011;
                2: dout <= 10'b0101010100;
                3: dout <= 10'b1010101011;
            endcase
        end else begin
            dout <= {flip,use_xor,flip ? ~q : q};
            disparity <= disparity + flags + (flip ? -balance : balance);
        end
    end
endmodule
