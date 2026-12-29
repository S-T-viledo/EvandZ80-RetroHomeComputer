// Substitute only the block device. Keep the real FAT walker and both clocks.
`timescale 1ns/1ps
module unified_card(
    input clk,rst,req,movie_start,abort,sd_miso,input [31:0] req_lba,
    input [8:0] raddr,
    output reg busy,done,output reg [7:0] rdata,
    output wire card_ready,error,sd_cs,sd_clk,sd_mosi);
    reg [31:0] sector, size=333824;
    reg [7:0] font [0:614399];
    reg font_file=0;
    reg [7:0] disk[0:1535];
    integer i;
    initial begin
        for(i=0;i<1536;i=i+1) disk[i]=0;
        disk[12]=2; disk[13]=8; disk[14]=1; disk[16]=1;
        disk[36]=1; disk[44]=2;
        // The model supplies the FAT entries from the current test length.
        for(i=0;i<11;i=i+1) disk[1024+i]=65+i;
        disk[1050]=3;
    end
    wire [31:0] entry = raddr[8:2];
    wire [31:0] link = entry >= 2+(disk[13]==16 ? (size+8191)>>13 : (size+4095)>>12) ? 32'h0fffffff : entry+1;
    assign card_ready=!rst;
    assign error=0;
    always @(posedge clk) begin
        busy <= !rst && req;
        done <= !rst && busy;
        if(req) sector <= req_lba;
        if(sector==2 && raddr>=28 && raddr<32)
            rdata <= size >> (8*(raddr-28));
        else if(sector==1) rdata <= link >> (8*raddr[1:0]);
        else if(sector<3) rdata <= disk[sector*512+raddr];
        else if(font_file && sector>=10) rdata <= font[(sector-2-disk[13])*512+raddr];
        else rdata <= (sector-10)*7+raddr;
    end
endmodule

module tb_unified_media;
    reg sys=0, clk=0, rst=1,cw=0,aw=0;
    always #4 sys=~sys;
    always #8 clk=~clk;
    reg [7:0] command,argument;
    wire [7:0] status,pointer;
    wire [2:0] view;
    wire [22:0] addr;
    wire [31:0] word_out;
    wire [15:0] pcm;
    wire req;
    integer cycle=0,fast=0,writes=0,n=0,idx,k;
    always @(posedge sys) fast<=fast+1;
    always @(posedge clk) cycle<=cycle+1;
    wire ack=req && cycle%4==0;
    unified_media dut(.clk(clk),.sys(sys),.reset(rst),.rst(rst),
        .command(command),.argument(argument),.aw(aw),.cw(cw),
        .pointer(pointer),.status(status),.commit(cycle%1000==0),
        .sample_tick(fast%320==0),.pcm(pcm),.fb_ready(1'b1),
        .req(req),.ack(ack),.addr(addr),.word_out(word_out),.view(view));
    function [7:0] value(input integer pos);
        value=pos/512*7+pos%512;
    endfunction
    always @(posedge clk) begin
        if(cycle>5000000) $fatal(1,"timeout state %d status %h",dut.state,status);
        if(ack) begin
            if(command==17) begin
                idx=(writes/38400)*83456+(writes%38400)*2;
                if(addr!==23'h340000+((writes/38400)%3)*262144+(writes%38400)*4 ||
                   word_out!=={value(idx+1),value(idx+1),value(idx),value(idx)}) $fatal(1,"video %d %h %h",writes,addr,word_out);
            end else if(command==16) begin
                idx=writes*4;
                if(addr!==23'h300000+idx || word_out!=={value(idx+3),value(idx+2),value(idx+1),value(idx)})
                    $fatal(1,"picture %d",writes);
            end else $fatal(1,"unexpected write");
            writes=writes+1;
        end
    end
    integer sample_index;
    always @(posedge clk) begin
        if(dut.tick && dut.playing) begin
            sample_index=command==17 ? (n/3200)*83456+76800+(n%3200)*2 : n*2;
            #100;
            if(pcm!=={value(sample_index+1),value(sample_index)}) $fatal(1,"PCM %d %h",n,pcm);
            n=n+1;
        end
    end
    task send(input [7:0] cmd);
        begin
            @(negedge sys);command=cmd;cw=1;
            @(negedge sys);cw=0;
            repeat(16) @(negedge sys);
        end
    endtask
    task play(input [7:0] cmd);
        begin
            n=0;writes=0;
            for(k=0;k<11;k=k+1) begin
                @(negedge sys);aw=1;argument=65+k;
                @(negedge sys);aw=0;
            end
            if(pointer!=11) $fatal;
            send(cmd);
            if(!status[0]) $fatal;
        end
    endtask
    initial begin
        repeat(10) @(negedge clk);rst=0;
        wait(status[3]);
        // A legacy 307200-byte still must be rejected by the wide command.
        dut.card_reader.size=307200;
        play(19);wait(!status[0]);
        if(!status[2] || view || writes) $fatal(1,"short 565 file accepted");
        dut.card_reader.size=333824;
        play(17);wait(!status[0]);
        if(n!=12800 || writes!=153600 || status!==8) $fatal(1,"AV %d %d %h",n,writes,status);
        dut.card_reader.size=4096;
        play(18);wait(!status[0]);
        if(n!=2048 || status!==8) $fatal(1,"audio %d %h",n,status);
        dut.card_reader.size=307200;
        play(16);wait(status[4] || status[2]);
        if(writes!=76800 || status[2]) $fatal(1,"image %d",writes);
        send(31);wait(!status[0]);
        play(17);wait(writes==42);send(31);wait(!status[0]);
        if(view || status!==8) $fatal;
        dut.card_reader.size=512;
        play(17);wait(!status[0]);if(!status[2]) $fatal;
        $display("PASS unified AV, PCM, image, stop, invalid length");$finish;
    end
endmodule
