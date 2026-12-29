`timescale 1ns / 1ps
// tb_sdram_read: 行为级 SDRAM 模型驱动真实 sdram_ctrl，写已知 pattern 再读回比对，
// 检验读数据采样时序（含 tRCD 违规场景）。
module tb_sdram_read;
    reg clk = 0;
    reg resetn = 0;

    wire [31:0] DQ;
    wire [10:0] A; wire [1:0] BA;
    wire nCS, nRAS, nCAS, nWE, SDRAM_CLK, CKE;
    wire [3:0] DQM;

    reg         rd = 0, wr = 0, refresh = 0;
    reg  [22:0] addr = 0;
    reg  [7:0]  din = 0;
    reg         wr32 = 0;
    reg  [31:0] din32 = 0;
    reg  [3:0]  dqm32 = 4'b0000;
    wire [7:0]  dout;
    wire [31:0] dout32;
    wire        data_ready, busy;

    sdram_ctrl #(.FREQ(63_000_000)) dut (
        .SDRAM_DQ(DQ), .SDRAM_A(A), .SDRAM_BA(BA), .SDRAM_nCS(nCS),
        .SDRAM_nWE(nWE), .SDRAM_nRAS(nRAS), .SDRAM_nCAS(nCAS),
        .SDRAM_CLK(SDRAM_CLK), .SDRAM_CKE(CKE), .SDRAM_DQM(DQM),
        .clk(clk), .clk_sdram(1'b0), .resetn(resetn),
        .read8(1'b0),.rd(rd), .wr(wr), .refresh(refresh), .addr(addr), .din(din),
        .wr32(wr32), .din32(din32), .dqm32(dqm32),
        .dout(dout), .dout32(dout32), .data_ready(data_ready), .busy(busy));

    sdram_model #(.TRCD_C(1)) model (
        .DQ(DQ), .A(A), .BA(BA), .nCS(nCS), .nRAS(nRAS), .nCAS(nCAS), .nWE(nWE),
        .DQM(DQM), .clk(~clk));

    always #7.9375 clk = ~clk;   // 63 MHz

    // capture like the real scanout flop: latch dout32 on data_ready
    reg [31:0] cap; reg capv;
    always @(posedge clk) begin cap <= dout32; capv <= data_ready; end

    reg dbg = 0;
    always @(posedge clk) if (dbg)
        $display("t=%0t cyc=%0d RAS=%b CAS=%b WE=%b A=%h BA=%b dq_oe=%b dr=%b d32=%h st=%0d dc=%0d",
                 $time, model.cyc, nRAS,nCAS,nWE, A, BA, model.dq_oe, data_ready, dout32, dut.state, dut.cycle);

    integer errors = 0, k;
    reg [31:0] rdval;
    reg [31:0] expected_word;

    integer j;
    initial begin
        dut.cycle = 4'd0;
        for (j = 0; j < 4; j = j + 1) begin
            model.active[j] = 1'b0; model.act_cyc[j] = 4'd0; model.row_bank[j] = 11'd0;
        end
    end

    task do_write(input [22:0] ad, input [31:0] d);
        begin
            @(negedge clk); while (busy) @(negedge clk);
            addr = ad; din32 = d; dqm32 = 4'b0000; wr32 = 1; wr = 0;
            @(negedge clk); wr32 = 0; wr = 0;
            while (!busy) @(negedge clk);
            while (busy) @(negedge clk);
        end
    endtask

    task do_read(input [22:0] ad, output [31:0] v);
        begin
            @(negedge clk); while (busy) @(negedge clk);
            addr = ad; rd = 1;
            @(negedge clk); rd = 0;
            @(negedge clk); while (capv !== 1'b1) @(negedge clk);
            v = cap;
            while (busy) @(negedge clk);
        end
    endtask

    initial begin
        resetn = 0; repeat (4) @(negedge clk); resetn = 1;
        while (busy) @(negedge clk);
        repeat (4) @(negedge clk);

        for (k = 0; k < 8; k = k + 1)
            do_write(k*4, 32'hA5A5_0000 ^ (k*32'h0101_0101) ^ 32'hFFFF_FFFF);
        for (k = 0; k < 8; k = k + 1) begin
            expected_word = 32'hA5A5_0000 ^ (k*32'h0101_0101) ^ 32'hFFFF_FFFF;
            do_read(k*4, rdval);
            if (rdval !== expected_word) begin
                $display("FAIL word %0d: got %08x exp %08x", k, rdval, expected_word);
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("PASS: sdram_ctrl read data correct (8 words)");
        else $display("FAILED %0d", errors);
        $finish;
    end
    initial begin #3_000_000; $display("TIMEOUT busy=%b data_ready=%b state=%0d cyc=%0d", busy, data_ready, dut.state, dut.cycle); $finish; end
endmodule
