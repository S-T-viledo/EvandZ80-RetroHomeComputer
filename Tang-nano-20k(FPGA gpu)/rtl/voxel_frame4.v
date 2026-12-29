`timescale 1ns / 1ps
// Four adjacent rays traverse the voxel grid in parallel. Keep all six
// direction bits previously discarded before marching. No depth samples.
// A shared texture unit feeds a pair FIFO while the blitter drains SDRAM.
module voxel_frame (
    input wire clk, reset, we, start, take,
    input wire [10:0] addr,
    input wire [2:0] material,
    input wire [11:0] px, py,
    input wire [6:0] pz,
    input wire signed [7:0] fx, fy, fz, rx, ry, ux, uy, uz,
    output wire valid,
    output wire [15:0] colors
);
    localparam IDLE=0, PREP=1, DIR=2, LAUNCH=3, MARCH=4, SHADE=5;
    reg [2:0] state;
    reg [6:0] group_x;
    reg [7:0] row;
    reg [1:0] lane;
    // 320x240, focal length 256, same FOV and centre ray as 160x120.
    reg signed [17:0] lx, ly, lz, ax, ay, az;
    wire signed [17:0] right_x = rx, right_y = ry;
    wire signed [17:0] up_x = ux, up_y = uy, up_z = uz;
    wire [3:0] finished;
    wire [75:0] hits [0:3];
    reg signed [17:0] dz;
    genvar i;
    generate for (i=0; i<4; i=i+1) begin : rays
        localparam signed [17:0] OFFSET = i;
        reg signed [17:0] dx, dy;
        always @(posedge clk) if (state == DIR) begin
            dx <= ax + right_x * OFFSET;
            dy <= ay + right_y * OFFSET;
        end
        voxel_lane ray(.clk(clk), .we(we), .addr(addr), .material(material),
            .launch(state == LAUNCH), .march(state == MARCH),
            .px(px), .py(py), .pz(pz), .dx(dx), .dy(dy), .dz(dz),
            .done(finished[i]), .hit(hits[i]));
    end endgenerate

    // 512 pairs absorb scanout stalls. Reserve four slots before shading.
    // rd points to the next RAM read; valid describes the output register.
    reg [15:0] fifo [0:511];
    reg [9:0] wr, rd;
    wire [9:0] used = wr - rd;
    reg [15:0] pair_out;
    reg have_pair;
    assign valid = have_pair;
    assign colors = pair_out;
    // One fragment per clock. The UV pipeline drains before another group
    // can finish initialization, so the four-slot reservation still holds.
    reg [75:0] sample_hit;
    wire [16:0] normal = sample_hit[68:52];
    wire [2:0] u, v;
    voxel_uv calc_u(clk, sample_hit[51:26], normal, sample_hit[70], u);
    voxel_uv calc_v(clk, sample_hit[25:0], normal, sample_hit[69], v);
    reg [5:0] shade_valid, odd;
    reg [4:0] surface [1:5];
    reg [7:0] sky;
    reg [7:0] sky_pipe [0:5];
    integer stage;
    always @(posedge clk) begin
        sample_hit <= hits[lane];
        sky_pipe[0] <= sky;
        for (stage=1; stage<=5; stage=stage+1) sky_pipe[stage] <= sky_pipe[stage-1];
        surface[1] <= sample_hit[75:71];
        for (stage=2; stage<=5; stage=stage+1) surface[stage] <= surface[stage-1];
    end
    reg [7:0] left;

    // Eight texels per side, RGB332. Use world coordinates so the patterns
    // remain attached to the blocks when yaw/pitch changes.
    function [7:0] texel;
        input [2:0] mat, s, t;
        input [1:0] side;
        reg [2:0] grain;
        reg [7:0] c;
        begin
            grain = (s ^ {t[0],t[2:1]}) + (s & t);
            case (mat)
                1: c = grain == 0 ? 8'h9c : grain < 4 ? 8'h78 : 8'h54;
                2: c = (t == 0 || s == 0) ? 8'h69 : grain < 3 ? 8'hb6 : 8'h92;
                3: c = (s == 1 || s == 6 || grain == 0) ? 8'h68 : 8'had;
                4: c = grain < 2 ? 8'h78 : grain < 5 ? 8'h34 : 8'h2c;
                5: c = (t[1:0] == 0 || s == {t[2],2'b00}) ? 8'hda : 8'hc8;
                6: c = (s == t || s + {1'b0,t} == 7) ? 8'hff : 8'h1f;
                default: c = grain < 2 ? 8'hfe : 8'hf5;
            endcase
            // Shade each channel independently; no borrow between channels.
            if (side == 1 && mat != 6) c[7:5] = c[7:5] - (c[7:5] != 0);
            if (side != 2 && mat != 6) c[4:2] = c[4:2] - (c[4:2] != 0);
            texel = c;
        end
    endfunction

    wire [1:0] side = surface[5][1:0];
    wire [7:0] shaded = surface[5][4:2] == 0 ? sky_pipe[5] :
        texel(surface[5][4:2],u,side == 2 ? v : ~v,side);
    always @(posedge clk) begin
        if (reset || start) begin
            rd <= 0; wr <= 0; have_pair <= 0; shade_valid <= 0;
        end else begin
            if (!have_pair || take) begin
                have_pair <= rd != wr;
                if (rd != wr) rd <= rd + 1'b1;
            end
            shade_valid <= {shade_valid[4:0],state == SHADE};
            odd <= {odd[4:0],lane[0]};
            if (shade_valid[5] && !odd[5]) left <= shaded;
            if (shade_valid[5] && odd[5]) wr <= wr + 1'b1;
        end
    end
    always @(posedge clk) begin
        if (shade_valid[5] && odd[5]) fifo[wr[8:0]] <= {shaded,left};
        if (!have_pair || take) pair_out <= fifo[rd[8:0]];
    end

    always @(posedge clk) begin
        if (reset) state <= IDLE;
        else if (start) begin
            group_x <= 0;
            row <= 0;
            lx <= fx * 18'sd256 - right_x * 18'sd160 + up_x * 18'sd120;
            ly <= fy * 18'sd256 - right_y * 18'sd160 + up_y * 18'sd120;
            lz <= fz * 18'sd256 + up_z * 18'sd120;
            state <= PREP;
        end else case (state)
            PREP: begin
                ax <= lx; ay <= ly; az <= lz;
                state <= DIR;
            end
            DIR: begin
                dz <= az;
                state <= LAUNCH;
            end
            LAUNCH: begin
                sky <= dz < -18'sd32 ? 8'h6f : dz < 18'sd3040 ? 8'hbb : dz < 18'sd7008 ? 8'h77 : 8'h4f;
                state <= MARCH;
            end
            MARCH: if (&finished && used <= 508) begin
                lane <= 0;
                state <= SHADE;
            end
            SHADE: if (lane != 3) lane <= lane + 1'b1;
            else begin
                if (group_x == 79) begin
                    group_x <= 0;
                    row <= row + 1'b1;
                    lx <= lx - up_x; ly <= ly - up_y; lz <= lz - up_z;
                    state <= row == 239 ? IDLE : PREP;
                end else begin
                    group_x <= group_x + 1'b1;
                    ax <= ax + (right_x <<< 2); ay <= ay + (right_y <<< 2);
                    state <= DIR;
                end
            end
            default: state <= IDLE;
        endcase
    end
endmodule

module voxel_lane (
    input wire clk, we, launch, march,
    input wire [10:0] addr,
    input wire [2:0] material,
    input wire [11:0] px, py,
    input wire [6:0] pz,
    input wire signed [17:0] dx, dy, dz,
    output reg done,
    output reg [75:0] hit
);
    // Compare times to the next planes without division. For example
    // xy = Tx*abs(dy) - Ty*abs(dx); xy < 0 means X is reached before Y.
    // Tx,y,z are in 1/256 blocks. The residuals stay within one cell's
    // travel on either axis, even when the ray has crossed many cells.
    localparam INIT=0, CHOOSE=1, MOVE=2, FETCH=3, TEST=4;
    reg [2:0] state;
    reg [4:0] x,y;
    reg [3:0] z;
    reg [16:0] ax,ay,az;
    reg [8:0] tx,ty,tz;
    reg [3:0] count;
    reg signed [25:0] xy,xz,yz;
    reg mx,my,mz;
    wire sx = dx[17], sy = dy[17], sz = dz[17];
    wire [25:0] ix = {1'b0,ax,8'b0};
    wire [25:0] iy = {1'b0,ay,8'b0};
    wire [25:0] iz = {1'b0,az,8'b0};
    wire outside_map = x[4] || y[4] || z[3];
    reg [2:0] cells [0:2047];
    reg [2:0] block;
    always @(posedge clk) begin
        if (we) cells[addr] <= material;
        if (state == FETCH) block <= cells[{z[2:0],y[3:0],x[3:0]}];
    end

    // One small multiplier per lane, reused over six products. Register
    // operands and output separately so no multiply feeds a subtract directly.
    reg [8:0] dist_in;
    reg [16:0] speed_in;
    reg [25:0] product, first;
    always @(posedge clk) product <= dist_in * speed_in;

    always @(posedge clk) begin
        if (launch) begin
            x <= {1'b0,px[11:8]}; y <= {1'b0,py[11:8]}; z <= {1'b0,pz[6:4]};
            ax <= sx ? -dx : dx;
            ay <= sy ? -dy : dy;
            az <= sz ? -dz : dz;
            tx <= sx ? {1'b0,px[7:0]} : 9'd256 - px[7:0];
            ty <= sy ? {1'b0,py[7:0]} : 9'd256 - py[7:0];
            tz <= sz ? {1'b0,pz[3:0],4'd0} : 9'd256 - {pz[3:0],4'd0};
            state <= INIT; count <= 0; done <= 0;
        end else if (march && !done) case (state)
            INIT: begin
                count <= count + 1'b1;
                case (count)
                    0: begin dist_in <= tx; speed_in <= ay; end
                    1: begin dist_in <= ty; speed_in <= ax; end
                    2: begin dist_in <= tx; speed_in <= az; first <= product; end
                    3: begin dist_in <= tz; speed_in <= ax; xy <= first-product; end
                    4: begin dist_in <= ty; speed_in <= az; first <= product; end
                    5: begin dist_in <= tz; speed_in <= ay; xz <= first-product; end
                    6: first <= product;
                    7: begin yz <= first-product; state <= CHOOSE; end
                endcase
            end
            CHOOSE: begin
                // Cross coincident planes together; parallel axes never move.
                mx <= ax != 0 && xy <= 0 && xz <= 0;
                my <= ay != 0 && xy >= 0 && yz <= 0;
                mz <= az != 0 && xz >= 0 && yz >= 0;
                state <= MOVE;
            end
            MOVE: begin
                if (mx) x <= sx ? x-1'b1 : x+1'b1;
                if (my) y <= sy ? y-1'b1 : y+1'b1;
                if (mz) z <= sz ? z-1'b1 : z+1'b1;
                // Before advancing the residuals they encode the remaining
                // distances to the two tangent planes, scaled by normal speed.
                if (mz) hit[72:0] <= {2'd2,sx,sy,az,xz,yz};
                else if (mx) hit[72:0] <= {2'd1,sy,sz,ax,xy,xz};
                else hit[72:0] <= {2'd0,sx,sz,ay,xy,yz};
                if (mx) begin xy <= xy + iy; xz <= xz + iz; end
                if (my) yz <= yz + iz;
                state <= FETCH;
            end
            FETCH: begin
                if (my) xy <= xy - ix;
                if (mz) begin xz <= xz - ix; yz <= yz - iy; end
                state <= TEST;
            end
            TEST: begin
                if (outside_map || !(mx || my || mz) || block != 0) begin
                    hit[75:73] <= outside_map || !(mx || my || mz) ? 3'd0 : block;
                    done <= 1;
                end else state <= CHOOSE;
            end
            default: state <= INIT;
        endcase
    end
endmodule

// Exact texel at a plane crossing. |residual| / speed is distance to the
// tangent axis's next plane in 1/256 blocks. Zero means a tied crossing:
// the new cell begins here, so the remaining distance is one whole cell.
// Three pipelined compare/subtract stages compute floor(8 * local), clamped
// to texel 7 on the upper edge. No reciprocal table or coordinate rounding.
module voxel_uv (
    input wire clk,
    input wire signed [25:0] residual,
    input wire [16:0] speed,
    input wire negative,
    output reg [2:0] coord
);
    reg [25:0] remaining, local_pos, rem1, rem2;
    reg [16:0] n1,n2,n3,n4;
    reg neg, high;
    reg [1:0] prefix;
    wire [25:0] half = {2'b0,n2,7'd0};
    wire [25:0] quarter = {3'b0,n3,6'd0};
    wire [25:0] eighth = {4'b0,n4,5'd0};
    always @(posedge clk) begin
        remaining <= residual == 0 ? {1'b0,speed,8'd0} :
                     residual[25] ? -residual : residual;
        n1 <= speed; neg <= negative;
        local_pos <= neg ? remaining : {1'b0,n1,8'd0} - remaining;
        n2 <= n1;
        high <= local_pos >= half;
        rem1 <= local_pos >= half ? local_pos-half : local_pos;
        n3 <= n2;
        prefix <= {high,rem1 >= quarter};
        rem2 <= rem1 >= quarter ? rem1-quarter : rem1;
        n4 <= n3;
        coord <= {prefix,rem2 >= eighth};
    end
endmodule