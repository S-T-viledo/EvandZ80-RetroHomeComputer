// Corrupt exactly one sector in a three-block stream. The controller must
// stop the stream, restart at LBA 1 and only publish three verified sectors.
`timescale 1ns/1ps
module tb_unified_retry;
    reg clk=0,rst=1,start=0;
    always #8 clk=~clk;
    wire cs,sck,mosi,miso,ok,done,err,ready,dv,token;
    wire [7:0] data;
    integer i,blocks=0,bytes=0,attempts=0,stops=0;
    sd_card_file_model #(.IMGFILE("tmp/unified/spi.img"),.IMGBYTES(9216)) card(
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso));
    wire inject = card.cidx==18 && card.carg==0 && card.pos==530;
    sd_spi #(.DIV_INIT(158),.DIV_DATA(4),.STOP_TRANSMISSION(1)) dut(
        .clk(clk),.reset(rst),.start(start),.lba(32'd0),.sectors(16'd3),
        .wr(1'b0),.wd(8'd0),.block_ok(ok),.done(done),.error(err),.ready(ready),
        .data_valid(dv),.data_out(data),.blk_start(token),
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso^inject));
    always @(posedge sck) if(!cs && card.pos==0 && card.bitn==0 && card.cidx==12) stops=stops+1;
    always @(posedge clk) begin
        if(err) $fatal(1,"unexpected SPI fault");
        if(token) begin attempts=attempts+1;bytes=0;end
        if(dv) begin
            if(attempts!=2 && data!==card.img[blocks*512+bytes]) $fatal(1,"retry address");
            bytes=bytes+1;
        end
        if(ok) begin
            if(attempts==2 || bytes!=512) $fatal(1,"published bad sector");
            blocks=blocks+1;
        end
    end
    initial begin
        #1;
        for(i=0;i<1536;i=i+1) card.img[i]=i+(i>>9);
        repeat(10) @(negedge clk);rst=0;
        wait(ready);
        @(negedge clk);start=1;
        @(negedge clk);start=0;
        wait(done);
        if(blocks!=3 || attempts!=4 || stops!=2) $fatal(1,"%d %d %d",blocks,attempts,stops);
        $display("PASS CMD18 CRC retry, CMD12 and verified sector count");$finish;
    end
    initial begin #16000000; $fatal(1,"retry timeout");end
endmodule
