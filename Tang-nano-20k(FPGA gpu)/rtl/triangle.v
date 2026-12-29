// Clockwise triangles in screen space, y down. Pixel centers are
// sampled at (x+.5,y+.5). Top/left inclusive, bottom/right exclusive.
// Output is a held 4-pixel write. All pipeline stages stall together.
module triangle(
    input wire clk, reset, start, take,
    input wire [9:0] x0,y0,x1,y1,x2,y2,
    input wire textured, mirror, tex_we, keyed,
    input wire [7:0] tex_addr, tex_data, color,
    input wire [23:0] depths,
    output reg [31:0] zword,
    output reg [31:0] pixels,
    output reg valid, output wire done,
    output reg [18:0] offset, output reg [3:0] mask
);
    localparam IDLE=0, BOUNDS=1, DELTA=2, MUL=3, SUB=4, LOAD=5, SCAN=6, CHECK=7;
    reg [2:0] state;
    reg [1:0] index;
    reg [9:0] ax,ay,bx,by,cx,cy;
    reg [9:0] left,right,top,bottom,x,y;
    reg [18:0] row,word_addr;
    reg signed [10:0] dx,dy;
    reg signed [11:0] u,v;
    reg signed [22:0] p,q,initial_value;
    reg signed [22:0] base[0:2],e[0:2];
    reg signed [11:0] step_x[0:2],step_y[0:2];
    reg signed [22:0] area,raw_edge;
    reg [2:0] excluded;
    reg [2:0] lanes;
    wire covered = !(e[0][22] || e[1][22] || e[2][22]);
    // Twice the area is at most 614400. Restore the top-left bias
    // before dividing edge functions by area for affine UVs.
    wire advance = !valid || take;
    localparam BITS=8, TAIL=BITS+1;
    reg [TAIL:0] active, inside_pipe, last;
    reg [18:0] addr_pipe[0:TAIL];
    reg [19:0] ru[0:BITS],rv[0:BITS];
    reg [BITS-1:0] tu[0:BITS],tv[0:BITS];
    genvar k;
    generate for(k=0;k<BITS;k=k+1) begin : uv
        wire [21:0] du = {1'b0,ru[k],1'b0} - {2'b0,area[19:0]};
        wire [21:0] dv = {1'b0,rv[k],1'b0} - {2'b0,area[19:0]};
        always @(posedge clk) if(advance) begin
            ru[k+1]<=du[21] ? {ru[k][18:0],1'b0} : du[19:0];
            rv[k+1]<=dv[21] ? {rv[k][18:0],1'b0} : dv[19:0];
            tu[k+1]<={tu[k][BITS-2:0],!du[21]};
            tv[k+1]<={tv[k][BITS-2:0],!dv[21]};
        end
    end endgenerate
    reg [7:0] texture[0:255];
    reg [7:0] sample_q;
    wire [7:0] uv_addr = {tv[BITS][BITS-1 -: 4],tu[BITS][BITS-1 -: 4]} ^ {8{mirror}};
    always @(posedge clk) begin
        if(tex_we) texture[tex_addr]<=tex_data;
        if(advance) sample_q<=texture[uv_addr];
    end
    wire [7:0] ink = textured && sample_q!=0 ? sample_q : color;
    // Interpolate reciprocal depth with the same barycentric weights as UV.
    wire signed [8:0] dz1=$signed({1'b0,depths[15:8]})-$signed({1'b0,depths[23:16]});
    wire signed [8:0] dz2=$signed({1'b0,depths[7:0]})-$signed({1'b0,depths[23:16]});
    reg signed [BITS+9:0] zu,zv;
    wire [BITS+9:0] interpolated={2'b0,depths[23:16],{BITS{1'b0}}}+zu+zv;
    wire paint = inside_pipe[TAIL] && (!keyed || sample_q!=0);
    wire [3:0] bits = {paint,lanes};
    assign done = state==IDLE && !valid && !(|active);
    integer j;
    always @(posedge clk) begin
        if(reset) begin active<=0; valid<=0; end
        else if(advance) begin
            zu<=dz1*$signed({1'b0,tu[BITS]});
            zv<=dz2*$signed({1'b0,tv[BITS]});
            ru[0]<=e[2][19:0]+excluded[2];
            rv[0]<=e[0][19:0]+excluded[0];
            tu[0]<=0; tv[0]<=0;
            active<={active[TAIL-1:0],state==SCAN};
            inside_pipe<={inside_pipe[TAIL-1:0],covered};
            last<={last[TAIL-1:0],x[1:0]==3};
            addr_pipe[0]<=word_addr;
            for(j=1;j<=TAIL;j=j+1) addr_pipe[j]<=addr_pipe[j-1];
            valid<=0;
            if(active[TAIL]) begin
                pixels<={ink,pixels[31:8]};
                zword<={interpolated[BITS+7:BITS],zword[31:8]};
                lanes<={paint,lanes[2:1]};
                if(last[TAIL]) begin
                    valid<=|bits;
                    mask<=~bits;
                    offset<=addr_pipe[TAIL];
                end
            end
        end
    end
    function [9:0] minimum(input [9:0] a,b,c);
        minimum = a<b ? (a<c ? a:c) : (b<c ? b:c);
    endfunction
    function [9:0] maximum(input [9:0] a,b,c);
        maximum = a>b ? (a>c ? a:c) : (b>c ? b:c);
    endfunction
    integer i;
    always @(posedge clk) begin
        if(reset) state<=IDLE;
        else if(advance) case(state)
            IDLE: if(start) begin
                ax<=x0; ay<=y0; bx<=x1; by<=y1; cx<=x2; cy<=y2;
                state<=BOUNDS;
            end
            BOUNDS: begin
                left<=minimum(ax,bx,cx) & 10'h3fc;
                right<=(maximum(ax,bx,cx)+10'd3) & 10'h3fc;
                top<=minimum(ay,by,cy); bottom<=maximum(ay,by,cy);
                index<=0; area<=0; state<=DELTA;
            end
            DELTA: begin
                dx<=$signed({1'b0,bx})-$signed({1'b0,ax});
                dy<=$signed({1'b0,by})-$signed({1'b0,ay});
                u<=$signed({1'b0,left,1'b1})-$signed({1'b0,ax,1'b0});
                v<=$signed({1'b0,top,1'b1})-$signed({1'b0,ay,1'b0});
                ax<=bx; ay<=by; bx<=cx; by<=cy; cx<=ax; cy<=ay;
                state<=MUL;
            end
            MUL: begin
                p<=dx*v; q<=dy*u;
                state<=SUB;
            end
            SUB: begin
                raw_edge<=p-q;
                excluded[index]<=dy>0 || (dy==0 && dx<=0);
                initial_value<=p-q-((dy>0 || (dy==0 && dx<=0)) ? 23'sd1 : 23'sd0);
                state<=LOAD;
            end
            LOAD: begin
                area<=area+raw_edge;
                base[index]<=initial_value;
                e[index]<=initial_value;
                step_x[index]<=-{dy,1'b0};
                step_y[index]<={dx,1'b0};
                index<=index+1'b1;
                row<={top,9'b0}+{top,7'b0}+left;
                word_addr<={top,9'b0}+{top,7'b0}+left;
                x<=left; y<=top;
                if(index!=2) state<=DELTA;
                else state<=CHECK;
            end
            CHECK: state<=(area<=0) ? IDLE : SCAN;
            SCAN: begin
                if(x[1:0]==3) word_addr<=word_addr+19'd4;
                if(x+1'b1==right) begin
                    x<=left; y<=y+1'b1;
                    row<=row+19'd640; word_addr<=row+19'd640;
                    for(i=0;i<3;i=i+1) begin
                        base[i]<=base[i]+step_y[i];
                        e[i]<=base[i]+step_y[i];
                    end
                    if(y+1'b1==bottom) state<=IDLE;
                end else begin
                    x<=x+1'b1;
                    for(i=0;i<3;i=i+1) e[i]<=e[i]+step_x[i];
                end
            end
            default: state<=IDLE;
        endcase
    end
endmodule
