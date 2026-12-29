`timescale 1ns / 1ps
// fat32_lookup: 读路径。给定 8.3 文件名（name[7:0]=char0 … name[87:80]=char10），
// 通过块设备读取并解析：
//   MBR(LBA0) -> 分区起始 part_start
//   VBR(part_start) -> BPB: spc / reserved / nfats / fatsz32 / root_cluster
//   data_start = part_start + reserved + nfats*fatsz32   (绝对卡 LBA)
//   root 目录首簇 -> 扫描 32B 目录项，8.3 名匹配
//   命中项 -> first_cluster / size -> file_lba = data_start + (first_cluster-2)*spc
//   读 file_lba -> 校验 'MVF1' 头 -> data_off/data_len/w/h
// 说明：v1 假设 root 目录在首簇、文件在盘上连续（媒体大文件通常如此）。
module fat32_lookup #(
    parameter RAW_MODE = 0,      // 1=arbitrary raw file: skip MVF1 check; data_off=0, data_len=file_size
    parameter SKIP_CHAIN = 0,    // 1=FAT 流式播放用：只定位首簇/首扇区，不预走整条簇链
    parameter STRICT_RUN = 0,   // verify chain length and reject fragmentation early
    parameter MATCH_EXT = 0      // 1=只按扩展名(name[10:8])匹配，忽略 8.3 基本名
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        open,
    input  wire [87:0] name,
    output reg         busy,
    output reg         found,
    output reg         error,
    output reg  [31:0] file_lba,     // 绝对起始扇区（含 MVF1 头）
    output reg  [31:0] data_off,
    output reg  [31:0] data_len,
    output reg  [15:0] width,
    output reg  [15:0] height,
    output reg  [31:0] file_size,
    // 视频专用头字段（MVF1 offset 5 / 10 / reserved@20）
    output reg  [7:0]  fmt,
    output reg  [7:0]  fps,
    output reg  [31:0] frame_count,
    // 音频段（MVF1 offset 24..31 = audio_off/audio_len；32=audio_fmt,33=sr）
    output reg  [31:0] audio_off,
    output reg  [31:0] audio_len,
    output reg  [7:0]  audio_fmt,
    output reg  [7:0]  audio_sr,
    output reg  [31:0] dbg_part_start,
    output reg  [31:0] dbg_data_start,
    output reg  [31:0] dbg_first_clus,
    output reg  [15:0] run_sectors,      // 簇链实际扇区数 = clusters*spc
    output reg         contiguous,       // 文件在盘上是否连续（播放器顺读需要）
    output wire [31:0] out_fat_lba,      // FAT 表起始（绝对 LBA）
    output wire [31:0] out_data_lba,     // 数据区起始（绝对 LBA）
    output wire [7:0]  out_spc,          // 每簇扇区数
    output wire [31:0] out_first_clus,   // 首簇号
    output wire [5:0]  dbg_st,
    output reg  [31:0] dbg_magic,   // 最近一次文件头前4字节（诊断）
    output wire [7:0]  dbg_dsec,
    output wire [4:0]  dbg_ei,
    output wire [5:0]  dbg_fail_st,
    output wire [31:0] dbg_fail_lba,
    output wire [31:0] dbg_dir_lba,
    output reg  [31:0] dbg_dir0,      // first 4 bytes of the root-dir sector actually read

    // block device
    output reg         bd_req,
    output reg  [31:0] bd_lba,
    input  wire        bd_busy,
    input  wire        bd_done,
    input  wire        bd_error,
    output reg  [8:0]  bd_raddr,
    input  wire [7:0]  bd_rdata,
    input  wire        card_ready
);
    localparam [31:0] MVF_MAGIC = 32'h3146564D;  // bytes 4D 56 46 31 ('M''V''F''1') little-endian

    function [7:0] uc; input [7:0] b;
        begin uc = ((b >= 8'h61) && (b <= 8'h7A)) ? (b - 8'h20) : b; end
    endfunction

    // ---- captured BPB ----
    reg [7:0]  b_spc;
    reg [15:0] b_res;
    reg [7:0]  b_nfa;
    reg [31:0] b_fsz;
    reg [31:0] b_root;          // root cluster
    reg [31:0] part_start;
    reg [31:0] data_start;
    reg [31:0] dir_lba;
    reg [31:0] root_cluster;
    reg [31:0] fat_start;
    reg [31:0] prod1, prod2, calc_base;

    // ---- cluster-chain walk ----
    reg [31:0] cur_clus;
    reg [15:0] nclus;
    reg [23:0] covered; // sectors, independent of the legacy 16-bit debug count
    wire [23:0] needed = {1'b0,file_size[31:9]} + (|file_size[8:0]);
    reg        contig;

    // ---- fetch engine ----
    reg [31:0] fbase; reg [3:0] fn; reg [3:0] fk; reg [31:0] facc;
    reg [1:0]    fph;   reg [7:0] fret;  reg [31:0] T;
    wire [4:0]  fsh  = {fk, 3'b000};               // fk*8
    wire [31:0] fnew = facc | ({24'b0, bd_rdata} << fsh);
    wire [27:0] fatval  = T[27:0];

    // ---- directory scan ----
    reg [4:0]  e_i;      // entry index in sector (0..15)
    reg [7:0]  dsec;     // root-dir sector index within the first root cluster
    reg [3:0]  nk;       // name byte index 0..10
    reg        neq;      // name matches so far
    reg [7:0]  ch0;      // entry char0 (for 0x00 end marker)
    reg [31:0] entry_base;

    // ---- states ----
    localparam integer
        L_IDLE=0, L_RDMBR=1, L_WMBR=2, L_FSIG=3, L_CKSIG=4, L_GETPART=5,
        L_RDVBR=6, L_WVBR=7, L_FSPC=8, L_FRES=9, L_FNFA=10, L_FFSZ=11, L_FROOT=12,
        L_CALC=13, L_RDDIR=14, L_WDIR=15, L_SCAN=16, L_SCANB=17, L_SCANEND=18, L_SCANB_W=40, L_SCANB_CMP=41,
        L_FCLU_LO=19, L_FCLU_HI=20, L_FSIZE=21, L_RDFILE=22, L_WFILE=23,
        L_FMAGIC=24, L_FDOFF=25, L_FDLEN=26, L_FW=27, L_FH=28, L_DONE=29, L_FETCH=30,
        L_FAIL=31, L_CHAIN0=32, L_CHAIN=33, L_CHAINW=34, L_CHAINP=35, L_DSEC=36, L_CALC2=37,
        L_PTYPE=38, L_FFPS=42, L_FFMT=43, L_FCNT=44, L_ATTR=45,
        L_FAOFF=46, L_FALEN=47, L_FAFMT=48;
    reg [5:0] st;
    assign dbg_st = st;
    reg [5:0] last_st;
    reg [5:0] fail_st;
    reg [31:0] fail_lba_1;
    assign dbg_fail_st = fail_st;
    assign dbg_fail_lba = fail_lba_1;
    assign dbg_dir_lba = dir_lba;
    assign dbg_dsec = dsec;
    assign dbg_ei = e_i;
    assign out_fat_lba    = fat_start;
    assign out_data_lba   = data_start;
    assign out_spc        = b_spc;
    assign out_first_clus = dbg_first_clus;

    // start a fetch: sets engine then jumps to L_FETCH; returns to `ret`
    task go_fetch(input [31:0] base, input [3:0] n, input [5:0] ret);
        begin
            fbase <= base; fn <= n; fk <= 4'd0; facc <= 32'd0; fph <= 1'b0;
            fret  <= {2'b0, ret}; st <= L_FETCH;
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            st <= L_IDLE; busy <= 0; found <= 0; error <= 0; bd_req <= 0; bd_lba <= 0;
            bd_raddr <= 0; file_lba <= 0; data_off <= 0; data_len <= 0;
            width <= 0; height <= 0; file_size <= 0; fk <= 0; fph <= 0;
            fmt <= 0; fps <= 0; frame_count <= 0;
            audio_off <= 0; audio_len <= 0; audio_fmt <= 0; audio_sr <= 0;
            dbg_part_start <= 0; dbg_data_start <= 0; dbg_first_clus <= 0;
            dbg_dir0 <= 32'd0;
            run_sectors <= 0; contiguous <= 0; cur_clus <= 0; nclus <= 0;
            contig <= 0; fat_start <= 0; dsec <= 0; dbg_magic <= 0;
        end else begin
            bd_req <= 1'b0;
            last_st <= st;
            case (st)
                L_IDLE: if (open && card_ready) begin
                    busy <= 1'b1; found <= 1'b0; error <= 1'b0;
                    bd_lba <= 32'd0; bd_req <= 1'b1; st <= L_RDMBR;
                end
                L_RDMBR: st <= L_WMBR;
                L_WMBR: if (bd_done) begin
                    if (bd_error) st <= L_FAIL;
                    else go_fetch(32'd510, 4'd2, L_CKSIG);
                end
                L_CKSIG: begin
                    // 有 55AA：先看分区类型字节(offset 450)。若不是 FAT 类型(PART_TYPE)，
                    // 判定为 superfloppy（无 MBR，VBR 就在 LBA0），part_start=0。
                    if (T[15:0] == 16'hAA55) go_fetch(32'd450, 4'd1, L_PTYPE);
                    else begin part_start <= 32'd0; st <= L_RDVBR; end
                end
                L_PTYPE: begin
                    if (T[7:0] == 8'h0B || T[7:0] == 8'h0C || T[7:0] == 8'h0E ||
                        T[7:0] == 8'h06 || T[7:0] == 8'h04 || T[7:0] == 8'h01) begin
                        go_fetch(32'd454, 4'd4, L_GETPART);
                    end else begin
                        part_start <= 32'd0; dbg_part_start <= 32'd0; st <= L_RDVBR;
                    end
                end
                L_GETPART: begin part_start <= T; dbg_part_start <= T; st <= L_RDVBR; end
                L_RDVBR: begin bd_lba <= part_start; bd_req <= 1'b1; st <= L_WVBR; end
                L_WVBR: if (bd_done) begin
                    if (bd_error) st <= L_FAIL;
                    else go_fetch(32'd11, 4'd2, L_FSPC);      // bytes/sector (assume 512)
                end
                L_FSPC: go_fetch(32'd13, 4'd1, L_FRES);        // spc
                L_FRES: begin b_spc <= T[7:0]; go_fetch(32'd14, 4'd2, L_FNFA); end
                L_FNFA: begin b_res <= T[15:0]; go_fetch(32'd16, 4'd1, L_FFSZ); end
                L_FFSZ: begin b_nfa <= T[7:0]; go_fetch(32'd36, 4'd4, L_FROOT); end
                L_FROOT: begin b_fsz <= T; go_fetch(32'd44, 4'd4, L_CALC); end
                // split the 32x32 multiplies over two cycles (shorten the 126 MHz path)
                L_CALC: begin
                    prod1 <= {24'b0,b_nfa} * b_fsz;
                    prod2 <= (T - 32'd2) * {24'b0,b_spc};
                    calc_base <= part_start + {16'b0,b_res};
                    root_cluster <= T;
                    st <= L_CALC2;
                end
                L_CALC2: begin
                    data_start     <= calc_base + prod1;
                    dir_lba        <= calc_base + prod1 + prod2;
                    fat_start      <= calc_base;
                    dbg_data_start <= calc_base + prod1;
                    st <= L_RDDIR;
                end
                L_RDDIR: begin bd_lba <= dir_lba; bd_req <= 1'b1; st <= L_WDIR; end
                L_WDIR: if (bd_done) begin
                    if (bd_error) st <= L_FAIL;
                    else begin dsec <= 8'd0; e_i <= 5'd0; st <= L_SCAN; end
                end
                // scan the whole first root cluster (spc sectors of 16 entries)
                L_SCAN: begin
                    if (e_i == 5'd16) begin
                        if (dsec + 8'd1 >= b_spc) st <= L_FAIL;      // whole first cluster scanned
                        else begin
                            dsec   <= dsec + 8'd1;
                            bd_lba <= dir_lba + {24'b0, dsec} + 32'd1;
                            bd_req <= 1'b1;
                            st     <= L_DSEC;
                        end
                    end else begin nk <= 4'd0; neq <= 1'b1; bd_raddr <= {e_i[4:0],5'b0}; st <= L_SCANB_W; end
                end
                L_SCANB_W: begin st <= L_SCANB_CMP; end
                L_SCANB_CMP: begin
                    if (nk == 4'd0) begin
                        ch0 <= bd_rdata;
                        if (bd_rdata == 8'hE5) neq <= 1'b0;   // 已删除项，跳过
                    end
                    if (e_i == 5'd0 && nk < 4'd4) dbg_dir0 <= {dbg_dir0[23:0], bd_rdata};
                    // 大小写不敏感比较（a-z -> A-Z），兼容某些工具写入的小写 8.3 名
                    if (MATCH_EXT) begin
                        if ((nk >= 4'd8) && (uc(bd_rdata) !== name[{nk,3'b000} +: 8])) neq <= 1'b0;
                    end else begin
                        if (uc(bd_rdata) !== name[{nk,3'b000} +: 8]) neq <= 1'b0;
                    end
                    if (nk == 4'd10) st <= L_SCANEND;
                    else begin nk <= nk + 4'd1; bd_raddr <= {e_i[4:0],5'b0} + {7'b0, nk} + 9'd1; st <= L_SCANB_W; end
                end
                L_SCANEND: begin
                    if (ch0 == 8'h00) st <= L_FAIL;         // end of directory
                    else if (!neq) begin e_i <= e_i + 5'd1; st <= L_SCAN; end
                    else begin
                        entry_base <= {e_i[4:0],5'b0};
                        go_fetch({e_i[4:0],5'b0} + 32'd11, 4'd1, L_ATTR);  // 先看属性
                    end
                end
                L_ATTR: begin
                    // 跳过 LFN(0x0F) / 目录(0x10) / 卷标(0x08)
                    if ((T[7:0] == 8'h0F) || T[4] || T[3]) begin
                        e_i <= e_i + 5'd1; st <= L_SCAN;
                    end else begin
                        go_fetch(entry_base + 32'd20, 4'd2, L_FCLU_LO);
                    end
                end
                L_DSEC: if (bd_done) begin
                    if (bd_error) st <= L_FAIL;
                    else begin e_i <= 5'd0; st <= L_SCAN; end
                end
                L_FCLU_LO: begin dbg_first_clus[31:16] <= T[15:0]; go_fetch(entry_base + 32'd26, 4'd2, L_FCLU_HI); end
                L_FCLU_HI: begin dbg_first_clus[15:0] <= T[15:0]; go_fetch(entry_base + 32'd28, 4'd4, L_FSIZE); end
                L_FSIZE: begin
                    file_size <= T;
                    // 直接用 BPB 字段重算数据区起点，避免依赖 data_start 寄存器（上板曾出现只算到卷内偏移）
                    file_lba  <= (part_start + {16'b0, b_res} + ({24'b0, b_nfa} * b_fsz))
                               + ((dbg_first_clus - 32'd2) * {24'b0, b_spc});
                    if (SKIP_CHAIN) begin
                        run_sectors <= 16'd0;
                        contiguous  <= 1'b1;
                        st          <= L_RDFILE;
                    end else begin
                        st <= L_CHAIN0;
                    end
                end
                // ---- walk the FAT cluster chain: count clusters & check contiguity ----
                L_CHAIN0: begin
                    cur_clus <= dbg_first_clus;
                    covered <= {16'b0,b_spc};
                    nclus    <= 16'd1;
                    contig   <= 1'b1;
                    st       <= L_CHAIN;
                end
                L_CHAIN: begin
                    bd_lba <= fat_start + {7'b0, cur_clus[31:7]};   // FAT sector holding this entry
                    bd_req <= 1'b1;
                    st     <= L_CHAINW;
                end
                L_CHAINW: if (bd_done) begin
                    if (bd_error) st <= L_FAIL;
                    else go_fetch({23'b0, cur_clus[6:0], 2'b00}, 4'd4, L_CHAINP);  // entry at (c&127)*4
                end
                L_CHAINP: begin
                    if (STRICT_RUN && (cur_clus < 2 || b_spc == 0 ||
                        (fatval >= 28'hFFFFFF8 ? covered < needed :
                         covered >= needed || {4'b0,fatval} != cur_clus + 1'b1))) begin
                        st <= L_FAIL;
                    end else if (fatval >= 28'hFFFFFF8 || fatval == 28'h0) begin
                        // end of chain (EOC / free)
                        run_sectors <= nclus * {8'b0, b_spc};
                        contiguous  <= contig;
                        st          <= L_RDFILE;
                    end else begin
                        // For a valid BPB each cluster has the same nonzero
                        // sector count. Compare cluster numbers directly.
                        if ({4'b0,fatval} !== cur_clus + 32'd1) contig <= 1'b0;
                        cur_clus <= {4'b0, fatval};
                        nclus    <= nclus + 16'd1;
                        covered <= covered + b_spc;
                        // 128 FAT entries share one registered sector buffer.
                        if (STRICT_RUN && fatval[27:7] == cur_clus[27:7])
                            go_fetch({23'b0,fatval[6:0],2'b00},4'd4,L_CHAINP);
                        else st <= L_CHAIN;
                    end
                end
                L_RDFILE: begin bd_lba <= file_lba; bd_req <= 1'b1; st <= L_WFILE; end
                L_WFILE: if (bd_done) begin
                    if (bd_error) st <= L_FAIL; else go_fetch(32'd0, 4'd4, L_FMAGIC);
                end
                L_FMAGIC: begin
                    dbg_magic <= T;
                    if (RAW_MODE) begin
                        // 裸文件（如字体）：不校验 MVF1；文件起点即数据，长度=目录项文件大小
                        data_off <= 32'd0; data_len <= file_size; st <= L_DONE;
                    end else if (T !== MVF_MAGIC) begin
                        // 名字/扩展名匹配但内容不是 MVF1（如旧的已删除项/非媒体文件）：
                        // 跳过该目录项，继续扫描后面的候选，直到找到真正 MVF1。
                        e_i <= e_i + 5'd1; st <= L_SCAN;
                    end else
                        go_fetch(32'd12, 4'd4, L_FDOFF);
                end
                L_FDOFF: begin data_off <= T; go_fetch(32'd16, 4'd4, L_FDLEN); end
                L_FDLEN: begin data_len <= T; go_fetch(32'd10, 4'd1, L_FFPS); end
                L_FFPS: begin fps <= T[7:0]; go_fetch(32'd5, 4'd1, L_FFMT); end
                L_FFMT: begin fmt <= T[7:0]; go_fetch(32'd20, 4'd4, L_FCNT); end
                L_FCNT: begin frame_count <= T; go_fetch(32'd24, 4'd4, L_FAOFF); end
                L_FAOFF: begin audio_off <= T; go_fetch(32'd28, 4'd4, L_FALEN); end
                L_FALEN: begin audio_len <= T; go_fetch(32'd32, 4'd1, L_FAFMT); end
                L_FAFMT: begin audio_fmt <= T[7:0]; audio_sr <= T[15:8]; go_fetch(32'd6, 4'd2, L_FW); end
                L_FW: begin width <= T[15:0]; go_fetch(32'd8, 4'd2, L_FH); end
                L_FH: begin height <= T[15:0]; st <= L_DONE; end
                L_DONE: begin busy <= 1'b0; found <= 1'b1; st <= L_IDLE; end
                L_FAIL: begin busy <= 1'b0; error <= 1'b1; found <= 1'b0; fail_st <= last_st; fail_lba_1 <= bd_lba; st <= L_IDLE; end
                L_FETCH: begin
                    case (fph)
                        2'd0: begin bd_raddr <= fbase + {28'b0,fk}; fph <= 2'd1; end
                        2'd1: begin fph <= 2'd2; end
                        default: begin
                            fph <= 2'd0;
                            if (fk == fn - 4'd1) begin T <= fnew; fk <= 4'd0; st <= fret[5:0]; end
                            else begin facc <= fnew; fk <= fk + 4'd1; end
                        end
                    endcase
                end
                default: st <= L_IDLE;
            endcase
        end
    end
endmodule
