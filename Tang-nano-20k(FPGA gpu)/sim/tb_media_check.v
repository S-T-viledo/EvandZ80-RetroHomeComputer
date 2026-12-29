// Exercise the write/read signature checker independently of DQ timing.
`timescale 1ns/1ps
module tb_media_check;
    reg clk=0,rst=1;
    always #8 clk=~clk;
    reg [2:0] view=0;
    wire [1:0] result;
    reg wr=0;
    reg [22:0] addr;
    reg [31:0] word_in;
    reg commit=0;
    reg [1:0] state=0;
    reg [8:0] row;
    reg [31:0] data;
    reg still;
    sdram_framebuffer_scanout #(.MEDIA(1)) dut(
        .clk_63(clk),.rst_63(rst),.clk_126(clk),.rst_126(rst),
        .pixel_ce(1'b0),.pixel_x(10'b0),.pixel_y(10'b0),.page_req(1'b0),
        .media_check(result),.media_write(wr),.media_still(still),
        .media_view(view),.eng_req(wr),.eng_wr(wr),.eng_addr(addr),
        .eng_din32(word_in),.busy(1'b0),.data_ready(1'b0),.dout32(32'd0));
    function [31:0] sample(input integer index);
        sample=index*32'hdbab1247;
    endfunction
    task boundary;
        begin commit=1;@(negedge clk);commit=0;end
    endtask
    integer page,i,j;
    initial begin
        force dut.frame_commit=commit;
        force dut.f_state=state;
        force dut.f_ph=0;
        force dut.f_row=row;
        force dut.f_lat=data;
        force dut.e_cmd=wr;
        repeat(6) @(negedge clk);rst=0;
        for(page=0;page<4;page=page+1) begin
            still=page==0;
            wr=1;
            for(i=0;i<(still ? 76800 : 38400);i=i+1) begin
                addr=23'h300000+page*262144+i*4;
                word_in=sample(i);
                @(negedge clk);
            end
            wr=0;view=4+page;boundary();
            for(j=0;j<2;j=j+1) begin
                state=3;
                for(i=0;i<76800;i=i+1) begin
                    row=i/160;
                    data=sample(still ? i : (i/320)*160+i%160);
                    if(j==1 && i==502) data=data^32'h00008000;
                    @(negedge clk);
                end
                state=0;view=j==1 ? 0 : 4+page;boundary();
                if(result!==(j ? 2'b11 : 2'b10)) $fatal(1,"page %d pass %d result %b",page,j,result);
            end
        end
        $display("PASS photo and three video pages, injected single-bit errors");$finish;
    end
endmodule
