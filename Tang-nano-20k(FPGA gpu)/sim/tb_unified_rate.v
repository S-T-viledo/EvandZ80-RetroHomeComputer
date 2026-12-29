// 320x240 frame budget with real SPI/CRC and conservative periodic SDRAM stalls.
// Sector image starts with a synthetic FAT32 volume and a single movie block.
`timescale 1ns/1ps
module tb_unified_rate;
    reg sys=0,clk=0,rst=1,cw=0,aw=0;
    always #4 sys=~sys;
    always #8 clk=~clk;
    wire cs,sck,mosi,miso,req;
    wire [7:0] status;
    reg [7:0] argument;
    integer i,cycles=0,first=0,writes=0;
    wire accept = req && cycles%2000>=1440 && cycles%8==0;
    sd_card_file_model #(.IMGFILE("tmp/unified/rate.img"),.IMGBYTES(88576)) card(
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso));
    unified_media dut(.sys(sys),.clk(clk),.reset(rst),.rst(rst),
        .command(8'h11),.argument(argument),.cw(cw),.aw(aw),
        .spi_cs(cs),.spi_clk(sck),.spi_mosi(mosi),.spi_miso(miso),
        .status(status),.fb_ready(1'b1),.ack(accept),.req(req),
        .commit(1'b0),.sample_tick(1'b0));
    always @(posedge clk) begin
        cycles<=cycles+1;
        if(cycles>5500000 || status[2]) $fatal(1,"SPI state %d status %h",dut.state,status);
        if(dut.state==3 && !first) first<=cycles;
        if(accept) writes<=writes+1;
    end
    integer bursts=0,stops=0;
    always @(posedge sck) if(!cs && card.pos==0 && card.bitn==0) begin
        if(card.cidx==18) bursts=bursts+1;
        if(card.cidx==12) stops=stops+1;
    end
    initial begin
        #1;
        card.img[12]=2;card.img[13]=8;card.img[14]=1;card.img[16]=1;
        card.img[36]=1;card.img[44]=2;
        for(i=3;i<23;i=i+1) card.img[512+4*i]=i+1;
        for(i=0;i<4;i=i+1) card.img[604+i]=255;
        for(i=0;i<11;i=i+1) card.img[1024+i]=65+i;
        card.img[1050]=3;card.img[1053]=8'h46;card.img[1054]=1;
        repeat(10) @(negedge clk);rst=0;
        wait(status[3]);
        for(i=0;i<11;i=i+1) begin
            @(negedge sys);aw=1;argument=65+i;
            @(negedge sys);aw=0;
        end
        @(negedge sys);cw=1;
        @(negedge sys);cw=0;
        wait(dut.playing);
        if(bursts!=1 || stops!=1) $fatal(1,"burst %d stop %d",bursts,stops);
        if(writes!=38400 || cycles-first>=4198400) $fatal(1,"frame budget exceeded %d",cycles-first);
        $display("PASS 320x240 SPI frame took %d of 4198400 clocks",cycles-first);$finish;
    end
endmodule
