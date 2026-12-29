// tb_text_scroll.v -- Stage 17 text VRAM scroll engine test.
// Fills rows with a known marker, pulses scroll_req, waits scroll_busy to
// clear, then checks that row r became old row r+1 and row 29 is blank.
`timescale 1ns/1ps
module tb_text_scroll;
    reg clk=1'b0, reset=1'b1;
    always #4 clk=~clk;

    reg  host_we=1'b0; reg [11:0] host_addr=0; reg [31:0] host_data=0;
    reg  scroll_req=1'b0; reg [31:0] scroll_cell=0; wire scroll_busy;
    reg  [11:0] vaddr=0; wire [31:0] vdata; wire init_done;

    text_vram dut (
        .clk(clk), .reset(reset),
        .host_write_en(host_we), .host_write_addr(host_addr), .host_write_data(host_data),
        .scroll_req(scroll_req), .scroll_cell(scroll_cell), .scroll_busy(scroll_busy),
        .video_read_addr(vaddr), .video_read_data(vdata), .init_done(init_done)
    );

    task wr(input [11:0] a, input [31:0] d); begin
        @(negedge clk); host_we=1; host_addr=a; host_data=d;
        @(negedge clk); host_we=0;
    end endtask

    integer r,c,errors=0; reg [31:0] expct; reg [7:0] ch;
    initial begin
        repeat(5) @(posedge clk); reset=0;
        wait(init_done===1'b1); repeat(5) @(posedge clk);

        for (r=0;r<30;r=r+1) for (c=0;c<80;c=c+1) begin
            ch = (r*80+c);
            wr(r*80+c, {7'b0,1'b0,8'h10,8'hE0, ch});
        end

        scroll_cell = {7'b0,1'b0,8'h00,8'hFF,8'h20};
        @(negedge clk); scroll_req=1; @(negedge clk); scroll_req=0;
        while (scroll_busy!==1'b0) @(posedge clk);

        for (r=0;r<29;r=r+1) for (c=0;c<80;c=c+1) begin
            ch = ((r+1)*80+c);
            expct = {7'b0,1'b0,8'h10,8'hE0, ch};
            if (dut.memory[r*80+c] !== expct) begin
                $display("FAIL row%0d col%0d got %08x exp %08x", r,c,dut.memory[r*80+c],expct);
                errors=errors+1; r=99; c=999;
            end
        end
        for (c=0;c<80;c=c+1)
            if (dut.memory[29*80+c] !== scroll_cell) begin
                $display("FAIL blank row col%0d got %08x", c, dut.memory[29*80+c]);
                errors=errors+1;
            end

        if (errors==0) $display("TB RESULT: PASS (scroll rows 1..29 -> 0..28, row29 blank)");
        else $display("TB RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin #30000000; $display("TB RESULT: FAIL (timeout)"); $finish; end
endmodule
