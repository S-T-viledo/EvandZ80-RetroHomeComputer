// Use the registered block model from tb_unified_media and Gowin stubs.
// Exercise the actual host path, scanout arbitration and PSG together.
`timescale 1ns/1ps
module tb_unified_top;
    reg sys=0, clk=0, reset=1;
    always #4 sys=~sys;
    always #8 clk=~clk;
    reg [7:0] data;
    reg [3:0] port;
    reg wr_n=1;
    wire [7:0] bus = wr_n ? 8'bz : data;
    z80_gpu_unified_top dut(.reset_button(reset),.host_reset_n(1'b1),
        .host_addr(port),.host_data(bus),.host_cs_n(wr_n),.host_wr_n(wr_n),
        .host_rd_n(1'b1),.clk_27m(sys),.spi_miso(1'b1));
    sdram_model #(.TRCD_C(1)) model(.DQ(dut.IO_sdram_dq),.A(dut.O_sdram_addr),
        .BA(dut.O_sdram_ba),.nCS(dut.O_sdram_cs_n),.nRAS(dut.O_sdram_ras_n),
        .nCAS(dut.O_sdram_cas_n),.nWE(dut.O_sdram_wen_n),.DQM(dut.O_sdram_dqm),
        .clk(~clk));
    task send(input [3:0] p,input [7:0] value);
        begin
            @(negedge sys); port=p; data=value; wr_n=0;
            repeat(8) @(negedge sys);
            wr_n=1;
            repeat(8) @(negedge sys);
        end
    endtask
    task fill(input [7:0] op,x,w,c,a);
        begin
            send(6,op);send(6,2);
            send(6,x);send(6,0);send(6,0);send(6,0);
            send(6,w);send(6,0);send(6,1);send(6,0);
            send(6,c);send(6,a);send(6,0);send(6,0);send(6,0);
            repeat(2100) @(negedge clk);
            if(dut.eng_busy || dut.eng_err) $fatal(1,"draw command %h busy=%b err=%b state=%d scan=%d",op,dut.eng_busy,dut.eng_err,dut.engine.state,dut.scanout.f_state);
        end
    endtask
    reg held=0, pos=0, neg=0;
    reg [22:0] saved;
    integer writes=0,k;
    always @(posedge clk) begin
        if(held && dut.ram_addr!==saved) $fatal(1,"T_RCD address changed");
        held<=dut.accepted && dut.media_req;
        if(dut.accepted && dut.media_req) begin
            saved<=dut.ram_addr;
            if(dut.eng_ack || !dut.ram_wr32 || dut.ram_dqm32!==0 ||
               dut.ram_addr!==23'h340000+4*writes) $fatal(1,"SDRAM arbitration");
            writes=writes+1;
        end
        if(dut.mix===16'd1792) pos<=1;
        if(dut.mix===-16'sd1792) neg<=1;
    end
    initial begin
        force dut.clk_sys=sys;
        force dut.clk_63=clk;
        force dut.reset=reset;
        force dut.rst_63=reset;
        force dut.scanout.p_state=3;
        force dut.scanout.p_init_done=1;
        repeat(12) @(negedge clk);reset=0;
        wait(dut.vram_ready && dut.fb_ready && dut.status[3]);
        // Pulse the frame boundary without waiting for a full VGA frame.
        send(10,8'h14);
        if (dut.gfx16!==0 || dut.media.invalid) $fatal(1,"early switch");
        force dut.commit=1;
        @(negedge clk); @(negedge clk); release dut.commit;
        if (dut.gfx16!==1) $fatal(1,"565 enable");
        wait(!dut.ram_busy);
        fill(4,0,8,255,0);
        fill(12,1,6,0,128);
        if(model.mem['h140000]!==32'h6fff_ffff || model.mem['h140001]!==32'h6fff_6fff ||
           model.mem['h140002]!==32'h6fff_6fff || model.mem['h140003]!==32'hffff_6fff)
            $fatal(1,"565 blend %h %h %h %h",model.mem['h140000],model.mem['h140001],
                   model.mem['h140002],model.mem['h140003]);
        send(10,8'h15);
        force dut.commit=1;
        @(negedge clk); @(negedge clk); release dut.commit;
        if (dut.gfx16!==0 || dut.media.invalid) $fatal(1,"565 disable");
        fill(4,0,8,255,0);
        fill(12,1,6,0,128);
        if(model.mem['h20000]!==32'h7f7f_7fff || model.mem['h20001]!==32'hff7f_7f7f)
            $fatal(1,"332 blend %h %h",model.mem['h20000],model.mem['h20001]);
        send(8,8'h82);send(9,0);send(8,8'h98);
        for(k=0;k<11;k=k+1) send(11,65+k);
        if(dut.pointer!==11) $fatal(1,"argument pulse");
        send(10,17);
        wait(writes>=128);
        if(!pos || !neg || dut.cw || dut.aw || dut.iw || dut.dw) $fatal(1,"PSG or stuck strobes");
        send(8,8'h8c);send(9,8'h1a);
        send(8,8'ha3);send(9,8'h15);
        send(8,8'hcd);send(9,8'h11);
        send(8,8'he5);send(8,8'h9a);send(8,8'hbb);send(8,8'hdb);send(8,8'hfe);
        repeat(32) @(negedge clk);
        if(dut.sound.voice[0]===0 || dut.sound.voice[1]===0 ||
           dut.sound.voice[2]===0 || dut.sound.voice[3]===0 ||
           dut.mix !== dut.sound.voice[0]+dut.sound.voice[1]+dut.sound.voice[2]+dut.sound.voice[3])
            $fatal(1,"four-voice mix");
        send(10,31);
        send(8,8'hbf);send(8,8'hdf);send(8,8'hff);
        send(8,8'h9f);
        repeat(32) @(negedge clk);
        if(dut.mix!==0 || dut.media_req || dut.view) $fatal(1,"stop");
        $display("PASS 332/565 masked alpha fill, host to media, SDRAM hold, PSG, STOP");$finish;
    end
    initial begin #3000000; $fatal(1,"timeout %h",dut.status); end
endmodule
