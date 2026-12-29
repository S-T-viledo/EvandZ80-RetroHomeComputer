`timescale 1ns/1ps
// All 256 legacy colours, alternating pages, masked updates and readback.
module tb_fb565;
    reg clk=0,rst=1,req=0,wr=0;
    always #8 clk=~clk;
    reg [22:0] addr;
    reg [31:0] data;
    reg [3:0] mask;
    wire ack,ready,breq,bwr;
    wire [31:0] result,bdata;
    wire [22:0] baddr;
    wire [3:0] bmask;
    reg [31:0] mem[0:3];
    reg [2:0] delay_count=0;
    reg [22:0] held;
    reg [31:0] read_word;
    wire accept=breq && !delay_count;
    fb565_bridge dut(.clk(clk),.rst(rst),.wide(1'b1),
        .req(req),.wr(wr),.addr(addr),.data(data),.mask(mask),
        .ack(ack),.ready(ready),.result(result),
        .bus_req(breq),.bus_wr(bwr),.bus_addr(baddr),.bus_data(bdata),
        .bus_mask(bmask),.bus_ack(accept),.bus_ready(delay_count==2),.bus_result(read_word));
    wire [1:0] index={baddr[20],baddr[2]};
    integer j;
    always @(posedge clk) begin
        if(delay_count!=0) delay_count<=delay_count-1;
        if(accept) begin
            if(baddr[22:3]!=={2'b10,addr[19:2]} || baddr[1:0]!==0) $fatal(1,"address");
            delay_count<=5;
            held<=baddr;
        end
        if(delay_count==5) begin
            if(baddr!==held) $fatal(1,"column hold");
            if(bwr) begin
                for(j=0;j<4;j=j+1)
                    if(!bmask[j]) mem[index][j*8 +: 8]<=bdata[j*8 +: 8];
            end else read_word<=mem[index];
        end
    end
    task transfer(input write_op,input [31:0] value,input [3:0] m);
        begin
            @(negedge clk); req=1; wr=write_op; data=value; mask=m;
            @(posedge clk); while(!ack) @(posedge clk);
            @(negedge clk); req=0;
            if(!write_op) begin
                wait(ready);
                #1; if(result!==value) $fatal(1,"read %h expected %h",result,value);
            end
        end
    endtask
    integer k;
    reg [31:0] pattern;
    initial begin
        repeat(4) @(negedge clk); rst=0;
        for(k=0;k<256;k=k+1) begin
            addr={3'b000,k[0],17'h12bff,2'b00};
            pattern={k[7:0],~k[7:0],k[7:0]^8'ha5,k[7:0]^8'h3c};
            transfer(1,pattern,0);
            transfer(0,pattern,0);
            transfer(1,~pattern,k[3:0]);
            for(integer l=0;l<4;l=l+1)
                if(!k[l]) pattern[l*8 +: 8]=~pattern[l*8 +: 8];
            transfer(0,pattern,0);
        end
        $display("PASS RGB565 bridge, pages, all masks and colours"); $finish;
    end
    initial begin #1000000; $fatal(1,"bridge timeout"); end
endmodule
