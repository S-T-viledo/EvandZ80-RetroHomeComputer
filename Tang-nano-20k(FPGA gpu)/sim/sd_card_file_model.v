`timescale 1ns / 1ps
// SPI microSD 卡模型：CMD17 返回来自镜像文件 IMGFILE 的 512 字节。
// 用于 offline 验证 sd_spi+sd_block_dev+fat32_lookup 的真实 SPI 交互。
module sd_card_file_model #(
    parameter integer TOKDELAY = 8,
    parameter         IMGFILE  = "tmp/fat32.img",
    parameter integer IMGBYTES = 3227648
) (
    input  wire spi_cs,
    input  wire spi_clk,
    input  wire spi_mosi,
    output wire spi_miso
);
    reg [7:0] img [0:IMGBYTES-1];
    integer fd, nn;
    initial begin
        fd = $fopen(IMGFILE, "rb");
        if (fd == 0) $display("sd_card_file_model: cannot open %s", IMGFILE);
        else begin nn = $fread(img, fd); $fclose(fd); end
    end

    reg [5:0]  cidx = 0;
    reg [31:0] carg = 0;
    reg [7:0]  cmd_b [0:5];
    integer    bc = 0;
    reg [2:0]  bitn = 0;
    reg [7:0]  sh = 0;
    integer    pos = -1;
    reg        miso_r = 1;
    assign spi_miso = miso_r;

    function [15:0] crc_step;
        input [15:0] c; input [7:0] d; integer b; reg [15:0] cc;
        begin cc = c ^ {d,8'h00}; for (b=0;b<8;b=b+1) cc = cc[15]?((cc<<1)^16'h1021):(cc<<1); crc_step = cc; end
    endfunction
    function [15:0] crc_of; input [31:0] base; integer i; reg [15:0] c;
        begin c=16'h0000; for(i=0;i<512;i=i+1) c=crc_step(c, img[base+i]); crc_of=c; end
    endfunction

    function [7:0] resp_byte;
        input [5:0] idx; input integer p; reg [31:0] base;
        integer q, q2, blk, qq;
        begin
            case (idx)
                6'd0:  resp_byte = (p==0)?8'h01:8'hFF;
                6'd8:  resp_byte = (p==0)?8'h01:(p==1)?8'h00:(p==2)?8'h00:(p==3)?8'h01:(p==4)?8'hAA:8'hFF;
                6'd58: resp_byte = (p==0)?8'h00:(p==1)?8'hC0:(p==2)?8'hFF:(p==3)?8'h80:(p==4)?8'h00:8'hFF;
                6'd17: begin
                    base = carg << 9;
                    if (p==0) resp_byte=8'h00;
                    else if (p<=TOKDELAY) resp_byte=8'hFF;
                    else if (p==TOKDELAY+1) resp_byte=8'hFE;
                    else if (p>=TOKDELAY+2 && p<TOKDELAY+514) resp_byte=img[base+(p-TOKDELAY-2)];
                    else if (p==TOKDELAY+514) resp_byte=crc_of(base)>>8;
                    else if (p==TOKDELAY+515) resp_byte=crc_of(base)&8'hFF;
                    else resp_byte=8'h00;
                end
                6'd12: resp_byte = (p==0 || p>=3) ? 8'hFF : 8'h00;
                6'd18: begin
                    // CMD18 连续多块：R1 后先 TOKDELAY 个 FF，再无限流式输出块
                    // （token + 512B + 2B CRC）；支持 CMD12 结束。
                    if (p==0) resp_byte=8'h00;
                    else begin
                        q = p - 1;
                        if (q < TOKDELAY) resp_byte = 8'hFF;
                        else begin
                            q2 = q - TOKDELAY;
                            blk = q2 / 515;
                            qq  = q2 % 515;
                            if (qq == 0) resp_byte = 8'hFE;
                            else if (qq <= 512) resp_byte = img[(carg<<9) + blk*512 + (qq-1)];
                            else if(qq==513) resp_byte = crc_of((carg+blk)<<9)>>8;
                            else resp_byte = crc_of((carg+blk)<<9);
                        end
                    end
                end
                default: resp_byte = (p==0)?8'h00:8'hFF;
            endcase
        end
    endfunction

    reg [7:0] rbyte;
    always @(negedge spi_clk or posedge spi_cs) begin
        if (spi_cs) begin bc<=0; bitn<=0; pos<=-1; miso_r<=1; cidx<=0; end
        else begin
            if (pos<0) miso_r<=1'b1;
            else begin rbyte=resp_byte(cidx,pos); miso_r<=rbyte[7-bitn]; end
        end
    end
    always @(posedge spi_clk) begin
        if (!spi_cs) begin
            sh <= {sh[6:0], spi_mosi};
            bitn <= bitn+1;
            if (bitn==3'd7) begin
                if (pos<0) begin
                    cmd_b[bc] <= {sh[6:0], spi_mosi};
                    if (bc==5) begin cidx<=cmd_b[0][5:0]; carg<={cmd_b[1],cmd_b[2],cmd_b[3],cmd_b[4]}; pos<=0; end
                    else bc<=bc+1;
                end else if(cidx==18 && {sh[6:0],spi_mosi}==8'h4c) begin
                    cmd_b[0]<=8'h4c;bc<=1;pos<=-1;
                end else pos<=pos+1;
                bitn<=0;
            end
        end
    end
endmodule
