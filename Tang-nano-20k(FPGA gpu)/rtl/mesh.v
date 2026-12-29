// FIFO 2b. One object at a time. Cache 256 vertices and 256 faces,
// then reuse the existing triangle writer. Signed Q2.6 matrix, integer
// translation, focal length 256. Reject triangles crossing the viewport.
module mesh(
    input wire clk,reset,start,tri_done,
    input wire [103:0] args,
    output wire busy,fire,
    output wire [59:0] coords,
    output reg [23:0] depths,
    output wire [7:0] color
);
    localparam IDLE=0,VERT=1,ROW=2,MUL=3,SUM=4,STORE=5,
        PREP=6,SCALE=7,DIV=8,SCREEN=9,SAVE=10,FACE=11,
        PICK=12,READ=13,LATCH=14,LAUNCH=15,WAIT_TRI=16,NEXT=17;
    reg [4:0] state;
    reg [31:0] model[0:511];
    reg [28:0] projected[0:255];
    reg [31:0] item;
    reg [28:0] point;
    reg reciprocal;
    reg [7:0] vi,fi,vc,fc,idx;
    reg [71:0] matrix;
    reg [23:0] coeff;
    reg [1:0] axis;
    reg signed [15:0] p,q,r;
    reg signed [17:0] sum;
    reg signed [12:0] tx,ty,tz,x,y,z,shift;
    reg [12:0] mag;
    reg neg,vertical,invalid;
    reg [20:0] numer;
    reg [12:0] rem;
    reg [4:0] count;
    reg [9:0] sx,sy;
    reg [59:0] xyz;
    reg [23:0] indices;
    wire [7:0] subop=args[7:0];
    wire upload=start && subop<2;
    wire [8:0] addr=upload ? {subop[0],args[15:8]} :
                    (state<=STORE ? {1'b0,vi} : {1'b1,fi});
    always @(posedge clk) begin
        if(upload) model[addr]<=args[47:16];
        item<=model[addr];
        if(state==SAVE) projected[vi]<={|numer[20:8] ? 8'hff : numer[7:0],invalid,sx,sy};
        point<=projected[idx];
    end
    wire [13:0] diff={rem,numer[20]}-{1'b0,z[12:0]};
    wire [9:0] center=vertical ? 10'd240 : 10'd320;
    wire signed [12:0] component=vertical ? y : x;
    assign busy=state!=IDLE;
    assign fire=state==LAUNCH && !invalid;
    assign coords=xyz;
    assign color=args[95:88]!=0 ? args[95:88] : item[31:24];
    always @(posedge clk) begin
        if(reset) begin state<=IDLE; matrix<=72'h400000004000000040; end
        else case(state)
            IDLE: if(start) begin
                if(subop==2) matrix<=args[79:8];
                if(subop==3 && args[15:8]!=0 && args[31:24]!=0) begin
                    vi<=args[103:96]; vc<=args[15:8];
                    fi<=args[23:16]; fc<=args[31:24];
                    tx<=args[44:32]; ty<=args[60:48]; tz<=args[76:64];
                    state<=VERT;
                end
            end
            VERT: begin axis<=0; state<=ROW; end
            ROW: begin
                case(axis)
                    0: begin coeff<=matrix[23:0]; shift<=tx; end
                    1: begin coeff<=matrix[47:24]; shift<=ty; end
                    default: begin coeff<=matrix[71:48]; shift<=tz; end
                endcase
                state<=MUL;
            end
            MUL: begin
                p<=$signed(coeff[7:0])*$signed(item[7:0]);
                q<=$signed(coeff[15:8])*$signed(item[15:8]);
                r<=$signed(coeff[23:16])*$signed(item[23:16]);
                state<=SUM;
            end
            SUM: begin sum<=p+q+r; state<=STORE; end
            STORE: begin
                case(axis)
                    0: x<=shift+(sum>>>6);
                    1: y<=shift+(sum>>>6);
                    2: z<=shift+(sum>>>6);
                endcase
                axis<=axis+1'b1;
                vertical<=0; invalid<=0; reciprocal<=0;
                state<=axis==2 ? PREP : ROW;
            end
            PREP: begin
                neg<=component[12];
                mag<=component[12] ? -component : component;
                if(z<16) begin invalid<=1; state<=SAVE; end
                else state<=SCALE;
            end
            SCALE: begin
                numer<=(!vertical && args[80]) ? ({mag,8'b0}-{mag,6'b0}) : {mag,8'b0};
                rem<=0; count<=21; state<=DIV;
            end
            DIV: begin
                rem<=diff[13] ? {rem[11:0],numer[20]} : diff[12:0];
                numer<={numer[19:0],!diff[13]};
                count<=count-1'b1;
                if(count==1) state<=reciprocal ? SAVE : SCREEN;
            end
            SCREEN: begin
                if(numer>center) invalid<=1;
                if(vertical) sy<=neg ? center-numer[9:0] : center+numer[9:0];
                else sx<=neg ? center-numer[9:0] : center+numer[9:0];
                vertical<=1;
                if(vertical && args[81]) begin
                    numer<=21'd16320; rem<=0; count<=21;
                    reciprocal<=1; state<=DIV;
                end else state<=vertical ? SAVE : PREP;
            end
            SAVE: begin
                vi<=vi+1'b1; vc<=vc-1'b1;
                state<=vc==1 ? FACE : VERT;
            end
            FACE: begin invalid<=0; axis<=0; state<=PICK; end
            PICK: begin
                idx<=item[7:0]; indices<=item[31:8]; state<=READ;
            end
            READ: state<=LATCH;
            LATCH: begin
                xyz<={xyz[39:0],point[19:0]};
                depths<={depths[15:0],point[28:21]};
                invalid<=invalid || point[20] || (idx-args[103:96])>=args[15:8];
                idx<=indices[7:0]; indices<=indices>>8;
                axis<=axis+1'b1;
                state<=axis==2 ? LAUNCH : READ;
            end
            LAUNCH: state<=invalid ? NEXT : WAIT_TRI;
            WAIT_TRI: if(tri_done) state<=NEXT;
            NEXT: begin
                fi<=fi+1'b1; fc<=fc-1'b1;
                state<=fc==1 ? IDLE : FACE;
            end
            default: state<=IDLE;
        endcase
    end
endmodule
