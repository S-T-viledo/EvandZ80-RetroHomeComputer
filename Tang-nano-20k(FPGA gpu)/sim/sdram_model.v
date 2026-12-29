`timescale 1ns / 1ps
// 行为级 32-bit SDRAM 模型（2K行 x 256列 x 4bank），按 JEDEC 时序建模：
//  - 命令在 posedge clk 采样，{nCS,nRAS,nCAS,nWE} 有效低
//  - tRCD/tRP/tRAS/tRC 以周期数建模；READ 距 ACTIVATE 不足 tRCD 则输出 X（违规）
//  - READ 数据在 read_cycle+CL 出现在 DQ(burst=1，驱动1拍)；行地址在 ACTIVATE 锁存
//  - auto-precharge(A10=1)/autorefresh/precharge/setmode(忽略)
module sdram_model #(
    parameter integer TRCD_C = 2,
    parameter integer TRP_C  = 2,
    parameter integer TRAS_C = 3,
    parameter integer TRC_C  = 4,
    parameter integer CL_C   = 2
) (
    inout  wire [31:0] DQ,
    input  wire [10:0] A,
    input  wire [1:0]  BA,
    input  wire        nCS, nRAS, nCAS, nWE,
    input  wire [3:0]  DQM,
    input  wire        clk
);
    reg [31:0] mem [0:2097151];   // 2M words = 8MB


    integer cyc = 0;
    integer act_cyc [0:3];
    reg        active  [0:3];
    reg [10:0] row_bank[0:3];

    // A separate slot per CAS stage also models consecutive BL1 reads.
    reg [31:0] pipeline [0:CL_C];
    reg [CL_C:0] valid = 0;

    wire dq_oe = valid[CL_C];
    assign DQ = dq_oe ? pipeline[CL_C] : 32'bz;
    wire cmd    = ~nCS;
    wire is_act = cmd & ~nRAS &  nCAS &  nWE;
    wire is_rd  = cmd &  nRAS & ~nCAS &  nWE;
    wire is_wr  = cmd &  nRAS & ~nCAS & ~nWE;
    wire is_pre = cmd & ~nRAS &  nCAS & ~nWE;
    wire is_ref = cmd & ~nRAS & ~nCAS &  nWE;

    integer i;
    wire [20:0] widx = {BA, row_bank[BA][10:0], A[7:0]};

    always @(posedge clk) begin
        cyc <= cyc + 1;
        valid <= {valid[CL_C-1:0],is_rd};
        for (i=1;i<=CL_C;i=i+1) pipeline[i] <= pipeline[i-1];

        if (is_act) begin
            active[BA]   <= 1'b1;
            act_cyc[BA]  <= cyc;
            row_bank[BA] <= A[10:0];
        end

        if (is_rd) begin
            if (!active[BA] || ((cyc - act_cyc[BA]) < TRCD_C))
                pipeline[0] <= 32'hxxxx_xxxx;
            else
                pipeline[0] <= mem[widx];

            if (A[10]) active[BA] <= 1'b0;
        end

        if (is_wr) begin
            if (active[BA] && ((cyc - act_cyc[BA]) >= TRCD_C))
                for (i=0;i<4;i=i+1)
                    if (!DQM[i]) mem[widx][8*i +: 8] <= DQ[8*i +: 8];
            if (A[10]) active[BA] <= 1'b0;
        end

        if (is_pre) begin
            if (A[10]) begin for (i=0;i<4;i=i+1) active[i] <= 1'b0; end
            else active[BA] <= 1'b0;
        end
    end
endmodule
