`timescale 1ns / 1ps

// 简单 I2S 发射器（Philips I2S，16-bit 数据放在 32-bit 槽内左对齐）。
// clk=126 MHz；BCLK = 126/41 = 3.0732 MHz；帧 64 BCLK → fs = 48.018 kHz。
// 数据在 BCLK 下降沿更新，接收端（MAX98357A）在上升沿采样。
module i2s_tx (
    input  wire               clk,
    input  wire               reset,
    input  wire signed [15:0] sample_l,
    input  wire signed [15:0] sample_r,
    output wire               bclk,
    output wire               lrclk,
    output wire               din,
    output wire               sample_tick   // 每帧一次（fs）
);

    // ---- BCLK：41 个 clk 一个周期，在 cnt=20/40 翻转 ----
    reg [5:0] cnt;
    reg       bclk_r;
    always @(posedge clk) begin
        if (reset) begin
            cnt    <= 6'd0;
            bclk_r <= 1'b0;
        end else if (cnt == 6'd40) begin
            cnt    <= 6'd0;
            bclk_r <= ~bclk_r;
        end else begin
            cnt <= cnt + 6'd1;
            if (cnt == 6'd20)
                bclk_r <= ~bclk_r;
        end
    end

    reg bclk_d;
    always @(posedge clk)
        bclk_d <= bclk_r;
    wire bclk_fall = bclk_d & ~bclk_r;

    // ---- 位计数 0..63，bit_cnt[5] 即 LRCLK ----
    reg [5:0] bit_cnt;
    reg       din_r;
    reg       tick_r;
    reg signed [15:0] sl, sr;

    wire        right   = bit_cnt[5];
    wire [4:0]  idx     = bit_cnt[4:0];
    wire signed [15:0] cur = right ? sr : sl;
    // I2S：LRCLK 变化后第 1 个 BCLK 为空，之后 16 位 MSB-first。
    // 注意 din_r 在 bclk_fall 用“旧的 bit_cnt”装载，故这里按 idx 的上一拍换算，
    // 使实际串行流 MSB 落在 LRCLK 边沿后第 2 个 BCLK（标准 Philips I2S）。
    wire din_bit = (idx == 5'd31) ? 1'b0 :
                   (idx == 5'd0)  ? cur[15] :
                   (idx <= 5'd15) ? cur[5'd15 - idx] : 1'b0;

    always @(posedge clk) begin
        if (reset) begin
            bit_cnt <= 6'd0;
            din_r   <= 1'b0;
            tick_r  <= 1'b0;
            sl      <= 16'sd0;
            sr      <= 16'sd0;
        end else if (bclk_fall) begin
            din_r   <= din_bit;
            tick_r  <= (bit_cnt == 6'd63);
            if (bit_cnt == 6'd63) begin
                bit_cnt <= 6'd0;
                sl      <= sample_l;   // 下一帧采用新样本
                sr      <= sample_r;
            end else begin
                bit_cnt <= bit_cnt + 6'd1;
            end
        end else begin
            tick_r <= 1'b0;
        end
    end

    assign bclk        = bclk_r;
    assign lrclk       = bit_cnt[5];
    assign din         = din_r;
    assign sample_tick = tick_r;

endmodule
