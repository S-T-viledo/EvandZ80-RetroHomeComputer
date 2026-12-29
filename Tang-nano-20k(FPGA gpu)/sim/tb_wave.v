// Digital register/phase regression. No audio files or playback.
`timescale 1ns/1ps
module tb_wave;
    reg clk=0,rst=1,iw=0,dw=0;
    reg [7:0] ai,ad;
    wire [7:0] echo;
    wire signed [15:0] mix;
    mini_psg dut(clk,rst,iw,dw,ai,ad,echo,16'd0,mix);
    always #4 clk=~clk;
    task wr(input integer sel,input [7:0] value);
        begin
            @(negedge clk); iw=sel; dw=!sel; ai=value; ad=value;
            @(negedge clk); iw=0; dw=0;
        end
    endtask
    integer i,j,n;
    task check(input integer mode,input integer high);
        begin
            wr(0,8'ha0+mode);
            @(posedge dut.channel[0].tone.phase);
            n=0;
            for(i=0;i<32;i=i+1) begin
                repeat(20) @(negedge clk);
                if(mix>0) n=n+1;
                if(mode==16 && $signed(mix)!==((i/2)*2-15)*240)
                    $fatal(1,"ramp mismatch %d %d",i,mix);
                @(posedge dut.tick);
            end
            if(n!==high) $fatal(1,"width mismatch %d %d",mode,n);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        wr(1,8'h80); wr(0,1); wr(1,8'h90);
        check(0,16);
        for(j=1;j<16;j=j+1) check(j,2*j);
        check(16,16);
        wr(1,8'h9f); repeat(12) @(negedge clk);
        if(mix!==0) $fatal(1,"mute");
        // Program both banks, including channel 7 which shares the
        // legacy noise selector but must have its own period and shape.
        for(i=0;i<8;i=i+1) begin
            wr(0,8'hf8+(i>>2));
            wr(1,8'h80+((i&3)<<5)+i);
            if(i!=3) wr(0,1);
            wr(1,8'h90+((i&3)<<5)+i);
            if(i!=3) wr(0,8'ha0);
        end
        repeat(12) @(negedge clk);
        if(dut.channel[7].tone.period!==23 || dut.channel[0].tone.period!==16 ||
           dut.noise!==3) $fatal(1,"bank collision");
        for(i=0;i<8;i=i+1)
            if($signed(dut.voice[i])!==((15-i)*256) && $signed(dut.voice[i])!==-((15-i)*256))
                $fatal(1,"voice %d",i);
        for(j=0;j<100;j=j+1) begin
            @(posedge dut.tick);
            repeat(25) @(negedge clk);
            n=0;
            for(i=0;i<8;i=i+1) n=n+$signed(dut.voice[i]);
            if($signed(mix)!=(n/2)) $fatal(1,"mix %d %d",mix,n);
        end
        $display("WAVE PASS"); $finish;
    end
    initial begin #10000000; $fatal(1,"timeout"); end
endmodule
