// One 4 KiB PCM block, through real SD SPI/CRC and FAT32 lookup.
`timescale 1ns/1ps
module tb_unified_spi;
    reg sys=0,clk=0,rst=1,cw=0,aw=0;
    always #4 sys=~sys;
    always #8 clk=~clk;
    wire cs,sck,mosi,miso;
    wire [7:0] status;
    wire [15:0] pcm;
    reg [7:0] argument;
    integer i,cycles=0,n=0,fast=0;
    always @(posedge sys) fast<=fast+1;
    sd_card_file_model #(.IMGFILE("tmp/unified/spi.img"),.IMGBYTES(9216)) card(
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso));
    unified_media dut(.sys(sys),.clk(clk),.reset(rst),.rst(rst),
        .command(8'h12),.argument(argument),.cw(cw),.aw(aw),
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso),
        .status(status),.fb_ready(1'b1),.ack(1'b0),.commit(cycles%1000==0),
        .sample_tick(fast%160==0),.pcm(pcm));
    always @(posedge clk) begin
        cycles<=cycles+1;
        if(cycles>2500000 || status[2]) $fatal(1,"SPI state %d status %h",dut.state,status);
    end
    always @(posedge clk) if(dut.tick && dut.playing) begin
        #100;
        if(pcm!=={card.img[5121+n*2],card.img[5120+n*2]}) $fatal(1,"sample %d got %h",n,pcm);
        n=n+1;
    end
    initial begin
        #1;
        card.img[12]=2;card.img[13]=8;card.img[14]=1;card.img[16]=1;
        card.img[36]=1;card.img[44]=2;
        for(i=0;i<4;i=i+1) card.img[524+i]=255;
        for(i=0;i<11;i=i+1) card.img[1024+i]=65+i;
        card.img[1050]=3;card.img[1053]=16;
        for(i=5120;i<9216;i=i+1) card.img[i]=i*13+(i>>9);
        repeat(10) @(negedge clk);rst=0;
        wait(status[3]);
        for(i=0;i<11;i=i+1) begin
            @(negedge sys);aw=1;argument=65+i;
            @(negedge sys);aw=0;
        end
        @(negedge sys);cw=1;
        @(negedge sys);cw=0;
        wait(status[0]);wait(!status[0]);
        if(n!=2048 || status!==8) $fatal(1,"PCM count %d status %h",n,status);
        $display("PASS SD SPI, FAT32 and 2048 PCM samples");$finish;
    end
endmodule
