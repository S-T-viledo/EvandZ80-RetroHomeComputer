// Reuse the registered block model from tb_unified_media.
`timescale 1ns/1ps
module tb_sector;
    reg sys=0,clk=0,rst=1,cw=0,aw=0,pop=0;
    reg [7:0] command,argument;
    always #4 sys=~sys;
    always #8 clk=~clk;
    wire [7:0] status,data;
    wire req;
    unified_media dut(.sys(sys),.clk(clk),.reset(rst),.rst(rst),
        .command(command),.argument(argument),.cw(cw),.aw(aw),
        .sector_pop(pop),.sector_data(data),.status(status),.req(req),
        .fb_ready(1'b1),.commit(1'b1),.sample_tick(1'b0),.ack(1'b0));
    always @(posedge clk) if(req) $fatal(1,"Sector read wrote SDRAM");
    task send(input [7:0] c);
        begin
            @(negedge sys); command=c; cw=1;
            @(negedge sys); cw=0;
            repeat(12) @(negedge sys);
        end
    endtask
    task read_block(input [31:0] lba);
        integer i;
        reg [7:0] expect_byte;
        begin
            for(i=0;i<4;i=i+1) begin
                @(negedge sys); argument=lba>>(8*i); aw=1;
                @(negedge sys); aw=0;
            end
            send(8'h16);
            if(!status[0]) $fatal(1,"Missing busy");
            wait(!status[0]);
            if(status[2] || dut.card_reader.sector!==lba) $fatal(1,"LBA or status");
            for(i=0;i<512;i=i+1) begin
                repeat(12) @(negedge sys);
                expect_byte=(lba-10)*7+i;
                if(data!==expect_byte) $fatal(1,"byte %0d = %h expected %h",i,data,expect_byte);
                pop=1; @(negedge sys); pop=0;
            end
            repeat(8) @(negedge sys);
            if(data!==0) $fatal(1,"Past sector end");
        end
    endtask
    initial begin
        repeat(10) @(negedge clk); rst=0;
        wait(status[3] && !status[0]);
        send(8'h16);
        if(!status[2]) $fatal(1,"Missing arguments");
        read_block(32'h12345678);
        read_block(32'h0000000a);
        $display("SECTOR PASS"); $finish;
    end
    initial begin #2000000; $fatal(1,"timeout"); end
endmodule
