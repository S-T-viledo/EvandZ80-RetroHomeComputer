// Every adjacent pair of RGB332 codes, including carries such as green 3->4.
// Decode the registered symbols at the serializer input, check the full
// expanded components, all sync codes and cumulative disparity.
`timescale 1ns/1ps
module tb_hdmi565;
    tb_unified_hdmi #(.WIDE(1)) test();
endmodule
module tb_unified_hdmi #(parameter WIDE=0);
    reg clk=0,rst=0;
    always #4 clk=~clk;
    integer phase=0, sent=0, received=0;
    wire ce=phase==4;
    function [7:0] pattern(input integer k);
        pattern = k[0] ? k[8:1] : k[16:9];
    endfunction
    wire [7:0] rgb=pattern(sent-8);
    unified_hdmi dut(.clk(clk),.reset(rst),.pixel_ce(ce),
        .wide(WIDE!=0),.rgb565(sent[15:0]),.rgb332(rgb),.de(sent>=8 && sent<131080),.vs(sent[1]),.hs(sent[0]));
    always @(posedge clk) if(!rst) begin
        phase<=ce ? 0 : phase+1;
        if(ce) sent<=sent+1;
    end
    function [7:0] decode(input [9:0] sym);
        reg [7:0] q;
        begin
            q=sym[7:0]^{8{sym[9]}};
            decode={q[7:1]^q[6:0]^{7{~sym[8]}},q[0]};
        end
    endfunction
    function integer weight(input [9:0] sym);
        integer k;
        begin
            weight=-10;
            for(k=0;k<10;k=k+1) weight=weight+2*sym[k];
        end
    endfunction
    integer dr=0,dg=0,db=0;
    reg [7:0] v;
    reg [9:0] control[0:3];
    reg valid=0;
    always @(posedge dut.pclk) begin
        valid<=dut.sync[1];
        if(valid) begin
            #1;
            if(received<8 || received>=131080) begin
                if(dut.sym_b!==control[received%4] || dut.sym_g!==control[0] ||
                   dut.sym_r!==control[0]) $fatal(1,"control %d",received);
            end else begin
                v=pattern(received-8);
                if(WIDE) begin
                    if(decode(dut.sym_r)!=={received[15:11],received[15:13]} ||
                       decode(dut.sym_g)!=={received[10:5],received[10:9]} ||
                       decode(dut.sym_b)!=={received[4:0],received[4:2]}) $fatal(1,"RGB565 pixel %d",received);
                end else if(decode(dut.sym_r)!=={v[7:5],v[7:5],v[7:6]} ||
                   decode(dut.sym_g)!=={v[4:2],v[4:2],v[4:3]} ||
                   decode(dut.sym_b)!=={4{v[1:0]}}) $fatal(1,"pixel %d, expected %h",received,v);
                dr=dr+weight(dut.sym_r);
                dg=dg+weight(dut.sym_g);
                db=db+weight(dut.sym_b);
                if(dr>8 || dr< -8 || dg>8 || dg< -8 || db>8 || db< -8)
                    $fatal(1,"unbalanced TMDS %d %d %d",dr,dg,db);
            end
            received=received+1;
            if(received==131084) begin
                $display("PASS HDMI wide=%d, sync and DC balance",WIDE);$finish;
            end
        end
    end
    initial begin
        control[0]=10'b1101010100;control[1]=10'b0010101011;
        control[2]=10'b0101010100;control[3]=10'b1010101011;
        #1 rst=1;repeat(8) @(negedge clk);rst=0;
        #6000000;$fatal(1,"timeout");
    end
endmodule
