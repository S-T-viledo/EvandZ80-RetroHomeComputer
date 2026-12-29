// Sparse FAT32 model for the 5604-frame, 467687424-byte concert.
`timescale 1ns/1ps
module tb_unified_large;
    reg clk=0,rst=1,open=0;
    always #8 clk=~clk;
    localparam SIZE=467687424, LAST=2+(SIZE+4095)/4096;
    wire req,found,error,contiguous;
    wire [31:0] lba,base,size;
    wire [8:0] offset;
    reg done=0,busy=0;
    reg [31:0] sector;
    reg [7:0] data;
    reg [7:0] boot[0:511],root[0:511];
    integer i,reads=0,bad=0;
    wire [31:0] entry=(sector-1)*128+offset[8:2];
    wire [31:0] link=(bad==1 && entry==10) ? 12 :
                     (bad==2 && entry==10) || entry==LAST ? 32'h0fffffff : entry+1;
    always @(posedge clk) begin
        busy<=req;
        done<=busy;
        if(req) begin sector<=lba; reads<=reads+1; end
        if(sector==0) data<=boot[offset];
        else if(sector==1025) data<=root[offset];
        else data<=link>>(offset[1:0]*8);
    end
    fat32_lookup #(.RAW_MODE(1),.STRICT_RUN(1)) dut(
        .clk(clk),.rst(rst),.open(open),.name(" VA   EIVOM"),.card_ready(1'b1),
        .found(found),.error(error),.contiguous(contiguous),.file_lba(base),.file_size(size),
        .bd_req(req),.bd_lba(lba),.bd_busy(busy),.bd_done(done),.bd_error(1'b0),
        .bd_raddr(offset),.bd_rdata(data));
    reg [87:0] filename=" VA   EIVOM";
    initial begin
        for(i=0;i<512;i=i+1) begin boot[i]=0;root[i]=0;end
        boot[12]=2;boot[13]=8;boot[14]=1;boot[16]=1;boot[37]=4;boot[44]=2;
        for(i=0;i<11;i=i+1) root[i]=filename>>(8*i);
        root[26]=3;
        for(i=0;i<4;i=i+1) root[28+i]=SIZE>>(8*i);
        for(bad=0;bad<3;bad=bad+1) begin
            rst=1;repeat(4) @(negedge clk);
            rst=0;open=1;@(negedge clk);open=0;
            wait(found || error);
            if(!bad && (!found || !contiguous || base!=1033 || size!=SIZE || reads>900 ||
                        dut.covered!=913456)) $fatal(1,"run %d %d %d %d",size,base,reads,dut.covered);
            if(bad && !error) $fatal(1,"accepted invalid chain");
        end
        $display("PASS 114182 clusters, fragmented and truncated chains");$finish;
    end
    initial begin #40000000; $fatal(1,"large FAT timeout");end
endmodule
