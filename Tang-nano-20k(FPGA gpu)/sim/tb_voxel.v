`timescale 1ns/1ps
// Replay raw 46h bytes and compare all 76800 writes against reference RGB332.
// Run from the FPGA root with +CMDS=... +FRAME=... (binary files).
module tb_voxel;
    reg clk=0, fast=0, reset=1, push=0;
    always #8 clk = ~clk;
    always #4 fast = ~fast;
    reg [7:0] data;
    wire start, wv, finish, hold, busy, err, clear, fault, done, free_hi;
    wire [7:0] op;
    wire [23:0] header;
    wire [39:0] word;
    wire req, wr;
    wire [22:0] addr;
    wire [31:0] pixels;
    wire [3:0] mask;
    wire ack, draw_page;
    // Production scanout and SDRAM command timing (no physical DQ model).
    // Bypass the one-time pattern writer, not refresh or active-line reads.
    wire rd, wr8, wr32, refresh, ram_busy, ready;
    wire [22:0] ram_addr;
    wire [31:0] din32, dout32;
    wire [3:0] dqm;
    wire [7:0] din;
    reg [2:0] div5=0;
    reg [9:0] x=0,y=0;
    reg page_req=0;
    always @(posedge fast) if (!reset) begin
        div5 <= div5==4 ? 0 : div5+1'b1;
        if(div5==4) begin
            x <= x==799 ? 0 : x+1'b1;
            if(x==799) y <= y==524 ? 0 : y+1'b1;
        end
    end
    sdram_framebuffer_scanout scan(
        .clk_63(clk),.rst_63(reset),.clk_126(fast),.rst_126(reset),
        .pixel_ce(div5==4),.pixel_x(x),.pixel_y(y),.page_req(page_req),
        .rd(rd),.wr(wr8),.wr32(wr32),.refresh(refresh),.addr(ram_addr),
        .din(din),.din32(din32),.dqm32(dqm),.busy(ram_busy),.data_ready(ready),.dout32(dout32),
        .eng_req(req),.eng_wr(wr),.eng_addr(addr),.eng_din32(pixels),.eng_dqm(mask),
        .eng_ack(ack),.draw_page(draw_page));
    sdram_ctrl #(.FREQ(63000000)) ram(
        .clk(clk),.resetn(!reset),.clk_sdram(1'b0),.read8(1'b0),.rd(rd),.wr(wr8),.wr32(wr32),
        .refresh(refresh),.addr(ram_addr),.din(din),.din32(din32),.dqm32(dqm),
        .busy(ram_busy),.data_ready(ready),.dout32(dout32));
    gfx_command_fifo fifo(
        .clk_126(fast),.rst_126(reset),.push(push),.push_data(data),
        .flush_req(1'b0),.clr_err(1'b0),.fifo_error(fault),.cmd_done(done),.free_hi(free_hi),
        .clk_63(clk),.rst_63(reset),.cmd_start(start),.cmd_op(op),.cmd_hdr(header),
        .cmd_word_v(wv),.cmd_word(word),.cmd_end(finish),.cmd_hold(hold),
        .engine_busy(busy),.engine_err(err),.err_clr_pulse(clear));
    blit_engine #(.ENABLE_VOXEL(1)) engine(
        .clk_63(clk),.rst_63(reset),.cmd_start(start),.cmd_op(op),.cmd_hdr(header),
        .cmd_word_v(wv),.cmd_word(word),.cmd_end(finish),.cmd_hold(hold),
        .engine_busy(busy),.engine_err(err),.err_clr(clear),.draw_page(draw_page),
        .e_req(req),.e_wr(wr),.e_addr(addr),.e_din32(pixels),.e_dqm(mask),
        .e_ack(ack),.e_ready(1'b0),.e_rdata(32'd0));
    reg [7:0] refpage [0:307199];
    reg [4095:0] filename;
    integer fd, b, n, writes=0, cycles=0, expected, sent=0;
    integer launched=0, blocked=0, rendered=0, boundary=0;
    reg held=0;
    reg [31:0] saved_data;
    reg [22:0] saved_addr;
    always @(posedge clk) begin
        cycles <= cycles+1;
        if (cycles>5000000 || fault || err) $fatal(1,"timeout or error at %d",cycles);
        if (start && op==8'h26) launched <= cycles;
        if (scan.tick_edge && scan.tick_cnt==479 && launched==0) boundary <= cycles;
        if (req && !ack) blocked <= blocked+1;
        if (held && (ram_addr !== saved_addr || din32 !== saved_data || dqm !== 0))
            $fatal(1,"lost T_RCD hold");
        held <= ack;
        if (ack) begin
            saved_addr <= addr; saved_data <= pixels;
            expected = (writes/320)*1280 + (writes%2)*640 + ((writes/2)%160)*4;
            if (!wr || !wr32 || mask !== 0 || addr !== 524288+expected ||
                pixels !== {refpage[expected+3],refpage[expected+2],refpage[expected+1],refpage[expected]})
                $fatal(1,"word %d addr=%h expected=%h rgb=%h expected=%h%h",writes,addr,524288+expected,pixels,refpage[expected+2],refpage[expected]);
            writes <= writes+1;
        end
    end
    initial begin
        if (!$value$plusargs("FRAME=%s",filename)) $fatal(1,"need +FRAME");
        fd=$fopen(filename,"rb"); n=$fread(refpage,fd); $fclose(fd);
        if(n!=307200) $fatal(1,"bad reference page");
        if (!$value$plusargs("CMDS=%s",filename)) $fatal(1,"need +CMDS");
        fd=$fopen(filename,"rb"); if(!fd) $fatal(1,"bad command file");
        force scan.p_state = 2'd3;
        repeat(10) @(negedge clk); reset=0;
        repeat(10) @(negedge fast);
        b=$fgetc(fd);
        while(b>=0) begin
            if (sent==10240) begin
                if (b!=8'h26) $fatal(1,"expected VOX after 2048 cells");
                wait(boundary!=0);
                // Allow 4 ms for Z80 game logic between flip and VOX.
                repeat(252000) @(posedge clk);
            end
            wait(free_hi); @(negedge fast); data=b; push=1;
            sent=sent+1;
            @(negedge fast); push=0; b=$fgetc(fd);
        end
        $fclose(fd);
        repeat(30) @(posedge clk);
        wait(done); repeat(8) @(posedge clk);
        if(writes!=76800) $fatal(1,"write count %d",writes);
        rendered=cycles-launched;
        $display("PASS: %d writes, %d render cycles, %d stalled",writes,rendered,blocked);
        repeat(12000) @(posedge clk); // HUD and flip request margin
        page_req=1;
        wait(draw_page==0);
        $display("flip interval=%d cycles at 63 MHz",cycles-boundary);
        $finish;
    end
endmodule