// Replay Z80 FIFO bytes against the existing six-cycle memory stub.
`timescale 1ns/1ps
module tb_pixel #(parameter BALL=0);
    tb_gblit2 #(.REPLAY(1)) dut();
    reg [7:0] data [0:8191];
    reg [7:0] pixels [0:307199];
    integer busy = 0, commands = 0;
    always @(posedge dut.clk63)
        if (dut.engine_busy) busy <= busy + 1;

    task replay(input string name);
        integer f,n,i,j,last,start_busy,diffs;
        begin
            f = $fopen({name,".bin"},"rb");
            if (!f) $fatal(1,"Missing commands");
            n = $fread(data,f);
            $fclose(f);
            f = $fopen({name,".rgb"},"rb");
            if (!f || $fread(pixels,f) != 307200) $fatal(1,"Bad reference");
            $fclose(f);
            start_busy = busy;
            i = 0;
            while (i < n) begin
                while (!dut.free_hi) @(negedge dut.clk126);
                last = i + 5 + 5*data[i+1];
                if (last > n) $fatal(1,"Short packet");
                for (j=i;j<last;j=j+1) dut.push_byte(data[j]);
                commands = commands + 1;
                i = last;
            end
            dut.wait_drain(commands);
            if (dut.engine_err || dut.fifo_error || dut.retire_count != commands)
                $fatal(1,"Command failure");
            diffs = 0;
            for (i=0;i<307200;i=i+1)
                if (dut.mem[i/4][(i%4)*8+:8] !== pixels[i]) begin
                    if (diffs < 3) $display("Mismatch x=%d y=%d",i%640,i/640);
                    diffs = diffs+1;
                end
            $display("%s bytes=%0d busy=%0d diff=%0d",name,n,busy-start_busy,diffs);
            if (diffs) $fatal(1,"Frame mismatch");
        end
    endtask

    initial begin
        repeat (10) @(negedge dut.clk63);
        dut.rst = 0;
        repeat (10) @(posedge dut.clk126);
        if (BALL==3) begin
            replay("impl/sky/ztest");
            replay("impl/sky/jet");
            $display("DEPTH RTL PASS");
        end else if (BALL==2) begin
            replay("impl/sky/keyed");
            replay("impl/sky/jet");
            replay("impl/sky/solar");
            $display("SKY RTL PASS");
        end else if (BALL) begin
            replay("impl/ball/edges");
            replay("impl/ball/quad");
            replay("impl/ball/ball");
            replay("impl/ball/steady");
            $display("BALL RTL PASS");
        end else begin
            replay("impl/desk/desk");
            replay("impl/desk/clip");
            $display("PIXEL RTL PASS");
        end
        $finish;
    end
endmodule
