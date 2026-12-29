// FAT32 -> media writer -> physical SDRAM pins -> line buffers -> 307200 pixels.
`timescale 1ns/1ps
module tb_rgb565;
    reg clk=0, sys=0, rst=1, cw=0, aw=0, run=0;
    always #8 clk=~clk;
    always #4 sys=~sys;
    reg [9:0] x=0,y=479;
    reg [2:0] phase=0;
    wire ce=phase==4 && run;
    wire [15:0] rgb;
    wire [22:0] addr,dst;
    wire [31:0] din32,dout32,DQ,word_out;
    wire [10:0] A;
    wire [1:0] BA,check;
    wire [3:0] DQM,dqm32;
    wire [7:0] status;
    wire [2:0] view;
    wire nCS,nWE,nRAS,nCAS,rd,wr,wr32,refresh,busy,data_ready,read8,req,ack,commit,still;
    reg [7:0] arg;
    reg [87:0] name83="PHOTO   565";
    unified_media player(.sys(sys),.clk(clk),.reset(rst),.rst(rst),
        .command(8'h13),.argument(arg),.cw(cw),.aw(aw),.status(status),
        .fb_ready(1'b1),.commit(commit),.sample_tick(1'b0),.view(view),
        .req(req),.ack(ack),.addr(dst),.word_out(word_out),.still(still));
    sdram_framebuffer_scanout #(.MEDIA(1),.RGB565(1)) scan(
        .clk_63(clk),.rst_63(rst),.clk_126(sys),.rst_126(rst),
        .pixel_ce(ce),.pixel_x(x),.pixel_y(y),.page_req(1'b0),.gfx16(1'b0),
        .media_addr(dst),.media_data(word_out),
        .media_check(check),.media_write(req),.media_still(still),
        .media_view(view),.frame_commit(commit),.eng_req(req),.eng_wr(1'b1),
        .eng_addr(dst),.eng_din32(word_out),.eng_dqm(4'b0),.eng_ack(ack),
        .rd(rd),.read8(read8),.wr(wr),.wr32(wr32),.refresh(refresh),
        .din32(din32),.dqm32(dqm32),.addr(addr),.busy(busy),
        .data_ready(data_ready),.dout32(dout32),.gfx_rgb565(rgb));
    sdram_ctrl #(.FREQ(63000000)) ram(
        .SDRAM_DQ(DQ),.SDRAM_A(A),.SDRAM_BA(BA),.SDRAM_nCS(nCS),
        .SDRAM_nWE(nWE),.SDRAM_nRAS(nRAS),.SDRAM_nCAS(nCAS),.SDRAM_DQM(DQM),
        .clk(clk),.clk_sdram(1'b0),.resetn(!rst),.read8(read8),.rd(rd),.wr(wr),
        .refresh(refresh),.addr(addr),.din(8'd0),.wr32(wr32),.din32(din32),
        .dqm32(dqm32),.dout32(dout32),.data_ready(data_ready),.busy(busy));
    sdram_model #(.TRCD_C(1)) model(.DQ(DQ),.A(A),.BA(BA),.nCS(nCS),
        .nRAS(nRAS),.nCAS(nCAS),.nWE(nWE),.DQM(DQM),.clk(~clk));
    // Check pins independently of the controller's internal state. Each
    // group must contain eight equally spaced BL1 commands, AP only on #8.
    integer pin_cycle=0, last_read=-100, reads=0;
    always @(negedge clk) begin
        pin_cycle=pin_cycle+1;
        if (!rst && model.is_rd) begin
            if (pin_cycle-last_read<2 || (reads%8!=0 && pin_cycle-last_read!=2))
                $fatal(1,"column spacing at word %d",reads);
            if (A[10] !== (reads%8==7) || A[7:0] !== reads[7:0])
                $fatal(1,"column/AP mismatch word %d A=%h",reads,A);
            last_read=pin_cycle;
            reads=reads+1;
        end
    end
    integer i,fd,pos,writes=0,pixels=0,clocks=0,worst=0;
    reg started=0;
    reg [1023:0] file_name;
    initial begin
        force scan.p_state=3;
        #1;
        player.card_reader.size=614400;
        player.card_reader.disk[13]=16;
        player.card_reader.font_file=1;
        for(i=0;i<11;i=i+1) player.card_reader.disk[1024+i]=name83[87-8*i -: 8];
        if($value$plusargs("PHOTO=%s",file_name)) begin
            fd=$fopen(file_name,"rb");
            if(!fd || $fread(player.card_reader.font,fd)!=614400) $fatal(1,"picture size");
            $fclose(fd);
        end else for(i=0;i<614400;i=i+1)
            // Complement each adjacent 32-bit pair of pixels, with a
            // row-dependent phase so stale rows cannot pass either.
            player.card_reader.font[i]=(i[2] ? 8'hff : 8'h00) ^ (i/1280) ^ (i[1] ? 8'hf8 : 0);
        repeat(10) @(negedge clk); rst=0;
        wait(status[3] && !busy);
        for(i=0;i<11;i=i+1) begin
            @(negedge sys);aw=1;arg=name83[87-8*i -: 8];
            @(negedge sys);aw=0;
        end
        @(negedge sys);cw=1;
        @(negedge sys);cw=0;
        wait(status[4]);
        if(writes!=153600 || view!==1) $fatal(1,"write count %d",writes);
        @(negedge clk);scan.tick_cnt=479;run=1;
    end
    always @(posedge clk) begin
        if(status[2]) $fatal(1,"media failed");
        if(ack) begin
            if(dst!==23'h600000+4*writes) $fatal(1,"address %h",dst);
            writes=writes+1;
        end
        if(scan.f_active) begin
            clocks=clocks+1;
            if(clocks>worst) worst=clocks;
            if(clocks>=2000) $fatal(1,"deadline");
        end else clocks=0;
    end
    always @(posedge sys) if(run) begin
        phase<=ce ? 0 : phase+1'b1;
        if(ce) begin
            if(started && x<640) begin
                pos=2*(y*640+x);
                if(rgb!=={player.card_reader.font[pos+1],player.card_reader.font[pos]})
                    $fatal(1,"pixel x=%d y=%d got %h",x,y,rgb);
                pixels=pixels+1;
            end
            // At x=799 of the last line the next frame's row zero is prefetched.
            if(x==799 && started && y==479) begin
                if(pixels!=307200 || reads!=153600+320 || check!==2'b10) $fatal(1,"check %b",check);
                $display("PASS RGB565 pixels=%d worst line=%d/2000",pixels,worst);
                $finish;
            end
            x<=x==799 ? 0 : x+1'b1;
            if(x==799) begin started<=1; y<=y==479 ? 0 : y+1'b1; end
        end
    end
    initial begin #60000000; $fatal(1,"timeout %h %d",status,writes); end
endmodule
