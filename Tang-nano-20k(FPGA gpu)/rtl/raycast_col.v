`timescale 1ns / 1ps

// Hardware per-column ray caster (Stage 25).
// Q8.8 fixed point.  step = rayDir>>4; perpendicular distance = steps>>4 cells
// exactly (the |rayDir| factor cancels in the dir/plane parametrisation), so no
// cos table is needed.  One projection division gives the wall height.
module raycast_col (
    input  wire               clk,
    input  wire               rst,
    input  wire               start,
    input  wire signed [15:0] px, py,      // Q8.8
    input  wire signed [15:0] dx, dy,      // Q8.8 unit dir
    input  wire signed [15:0] plx, ply,    // Q8.8 plane
    input  wire signed [15:0] camx,        // Q8.8 in [-256,256]
    output reg  [9:0]         maddr,
    input  wire [7:0]         mdata,
    output reg                busy,
    output reg                done,
    output reg                valid,
    output reg  [7:0]         hit_h,
    output reg                side,
    output reg  [15:0]        bottom,
    output reg  [15:0]        lineh,
    output reg  [15:0]        perp_o
);
    localparam [2:0] T_IDLE=0,T_MREQ=1,T_MWAIT=2,T_DIVS=3,T_DIVW=4,T_DONE=5,T_MR2=6;
    reg [2:0] tstate;
    reg side_r;
    reg signed [15:0] stpx, stpy, posx, posy;
    reg [15:0] steps;
    reg [15:0] perp_q, fval;

    wire signed [15:0] prx = plx * camx;
    wire signed [15:0] pry = ply * camx;
    wire signed [15:0] rdx = dx + (prx >>> 8);
    wire signed [15:0] rdy = dy + (pry >>> 8);
    wire [15:0] cxp = posx[15:8];
    wire [15:0] cyp = posy[15:8];

    wire        dv_busy, dv_done; wire [15:0] dv_quot;
    wire [15:0] dv_in = (perp_q == 16'd0) ? 16'd1 : perp_q;
    wire [31:0] dd_in = 32'h0001_1500;   // 70912
    div32_16 u_div (
        .clk(clk), .rst(rst), .start(tstate==T_DIVS),
        .dividend(dd_in), .divisor(dv_in),
        .busy(dv_busy), .done(dv_done), .quot(dv_quot)
    );

    always @(posedge clk) begin
        if (rst) begin
            tstate<=T_IDLE; busy<=0; done<=0; valid<=0; steps<=0; side<=1'b0; perp_o<=16'd0; side_r<=1'b0;
            hit_h<=8'd0; bottom<=16'd0; lineh<=16'd0; maddr<=10'd0;
            stpx<=0; stpy<=0; posx<=0; posy<=0; perp_q<=16'd0; fval<=16'd0;
        end else begin
            done <= 1'b0;
            case (tstate)
                T_IDLE: if (start) begin
                    stpx <= rdx >>> 4;
                    stpy <= rdy >>> 4;
                    posx <= px; posy <= py;
                    steps<= 16'd0; valid<=1'b0; busy<=1'b1;
                    tstate <= T_MREQ;
                end
                T_MREQ: begin maddr <= {cyp[4:0], cxp[4:0]}; tstate<=T_MR2; end
                T_MR2:  tstate<=T_MWAIT;   // registered map read settles
                T_MWAIT: begin
                    if (mdata != 8'd0) begin
                        hit_h  <= mdata;
                        perp_q <= steps << 4;
                        perp_o <= steps << 4;
                        side   <= side_r;
                        tstate <= T_DIVS;
                    end else begin
                        posx <= posx + stpx;
                        posy <= posy + stpy;
                        side_r <= (stpx != 16'sd0) ? 1'b0 : 1'b1;
                        steps<= steps + 16'd1;
                        if (steps >= 16'd639) begin valid<=1'b0; tstate<=T_DONE; end
                        else tstate <= T_MREQ;
                    end
                end
                T_DIVS: tstate <= T_DIVW;   // start asserted this cycle
                T_DIVW: begin
                    if (dv_done) begin
                        fval   <= dv_quot;
                        bottom <= 16'd120 + ((16'd154 * dv_quot) >> 8);
                        lineh  <= {8'd0, hit_h} * dv_quot;
                        valid  <= 1'b1;
                        tstate <= T_DONE;
                    end
                end
                T_DONE: begin busy<=1'b0; done<=1'b1; tstate<=T_IDLE; end
                default: tstate <= T_IDLE;
            endcase
        end
    end
endmodule



