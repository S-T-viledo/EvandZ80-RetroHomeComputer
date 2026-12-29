// 48h/49h latch/data protocol. Bank 0 retains the original PSG.
// 49h F8/F9 select bank 0/1. Bank 1 adds four independent tone voices.
// Linear attenuation, period zero silences a tone. 126 MHz / 563.
module mini_psg(
    input wire clk, rst, iw, dw,
    input wire [7:0] ai, ad,
    output reg [7:0] echo,
    input wire signed [15:0] pcm,
    output reg signed [15:0] mix
);
    reg signed [15:0] pair01, pair23, synth;
    reg bank;
    reg [2:0] latch;
    wire select_bank=dw && ad[7:1]==7'h7c;
    wire write_data=(iw || dw) && !select_bank;
    wire select_reg = iw && ai[7];
    wire [3:0] index = {bank,select_reg ? ai[6:4] : latch};
    wire [7:0] data_in = iw ? ai : ad;
    // Extension on data writes following a tone volume latch. The old
    // 0..15 volume data and all period/noise writes keep their meaning.
    wire shape_write = dw && index[0] && index!=7 && ad[7:5]==3'b101;
    reg [9:0] divider;
    reg [2:0] noise;
    reg [15:0] lfsr;
    reg [6:0] count;
    wire tick = divider == 562;
    wire [2:0] edge_tone;
    wire signed [15:0] voice [0:7];
    reg signed [15:0] pair45,pair67,extra;
    reg signed [16:0] combined;
    reg signed [15:0] pcm_q;
    wire [3:0] ext_on;
    reg extended;
    wire polarity = lfsr[0];
    always @(posedge clk) begin
        if (rst) begin
            divider <= 0;
            bank<=0; extended<=0;
            pair45<=0; pair67<=0; extra<=0; combined<=0; pcm_q<=0;
            noise <= 0;
            latch <= 0;
            echo <= 0;
            count <= 0;
            lfsr <= 16'h8000;
            pair01 <= 0;
            pair23 <= 0;
            synth <= 0;
            mix <= 0;
        end else begin
            divider <= tick ? 0 : divider + 1'b1;
            if (select_reg) latch <= index[2:0];
            if (select_bank) bank<=ad[0];
            if (iw || dw) echo <= data_in;
            if (write_data && index == 6) begin
                noise <= data_in[2:0];
                count <= 0;
                lfsr <= 16'h8000;
            end else if (tick) begin
                if (noise[1:0] == 3 ? edge_tone[2] : count == 0) begin
                    count <= (7'd32 << noise[1:0]) - 1'b1;
                    lfsr <= {lfsr[0] ^ (noise[2] && lfsr[3]),lfsr[15:1]};
                end else count <= count - 1'b1;
            end
            // Preserve legacy gain until an extended voice is audible.
            pair01 <= voice[0] + voice[1];
            pair23 <= voice[2] + voice[3];
            synth <= pair01 + pair23;
            pair45<=voice[4]+voice[5];
            pair67<=voice[6]+voice[7];
            extra<=pair45+pair67;
            combined<=synth+extra;
            extended<=|ext_on;
            pcm_q<=pcm;
            mix <= (pcm_q >>> 1) + (extended || extra!=0 ? $signed(combined[16:1]) : synth);
        end
    end
    genvar i;
    generate for (i=0;i<8;i=i+1) begin : channel
        reg [3:0] attenuation;
        wire positive, enabled;
        always @(posedge clk)
            if (rst) attenuation <= 15;
            else if (write_data && !shape_write && index == 2*i+1) attenuation <= data_in[3:0];
        wire [15:0] level = {4'b0,~attenuation,8'b0};
        if (i>=4) assign ext_on[i-4]=enabled && attenuation!=15;
        if (i!=3) begin : tone
            reg [9:0] period, remaining;
            reg phase;
            reg [4:0] shape;
            reg [10:0] fraction;
            reg [2:0] step;
            reg [3:0] pos;
            reg signed [9:0] ramp;
            // Eight equal slices per half-period. Spread subtraction
            // over idle system clocks, without changing the PSG divider.
            wire [11:0] delta={1'b0,fraction}-{2'b0,period};
            wire signed [4:0] slope=$signed({pos,1'b0})-5'sd15;
            wire signed [4:0] gain={1'b0,~attenuation};
            always @(posedge clk) begin
                if(rst) shape<=0;
                else if(shape_write && index==2*i+1) shape<=ad[4:0];
                if(rst || !enabled) begin fraction<=0; step<=0; pos<=0; end
                else if(tick) begin
                    if(remaining==0) begin fraction<=0; step<=0; end
                    else fraction<=fraction+11'd8;
                end else if(!delta[11] && step!=7) begin
                    fraction<=delta[10:0]; step<=step+1'b1;
                end else pos<={~phase,step};
                ramp<=slope*gain;
            end
            assign enabled = period != 0;
            assign positive = shape==0 ? phase : pos<shape[3:0];
            assign voice[i] = !enabled ? 16'd0 : shape[4] ?
                              {{2{ramp[9]}},ramp,4'b0} : positive ? level : -level;
            if(i<3) assign edge_tone[i] = phase && remaining == 0 && enabled;
            always @(posedge clk) begin
                if (rst) begin
                    period <= 0;
                    remaining <= 0;
                    phase <= 0;
                end else begin
                    if (write_data && index == 2*i) begin
                        if (select_reg) period[3:0] <= data_in[3:0];
                        else period[9:4] <= data_in[5:0];
                    end
                    if (tick && enabled) begin
                        if (remaining == 0) begin
                            remaining <= period - 1'b1;
                            phase <= ~phase;
                        end else remaining <= remaining - 1'b1;
                    end
                end
            end
        end else begin : noise_output
            assign voice[i] = positive ? level : -level;
            assign positive = polarity;
            assign enabled = 1;
        end
    end endgenerate
endmodule
