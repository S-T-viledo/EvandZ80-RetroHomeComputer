// Registered sector interface. CMD17 for filesystem, stills and standalone
// PCM. One CMD18 per movie frame. Only publish sectors after CRC validation.
module unified_card(
    input wire clk,rst,req,movie_start,abort,
    input wire [31:0] req_lba,
    input wire [8:0] raddr,
    output reg [7:0] rdata,
    output wire busy,
    output reg done,error,
    output wire sd_cs,sd_clk,sd_mosi,card_ready,
    input wire sd_miso
);
    wire ready,fault,valid,token,verified,complete;
    wire [7:0] data;
    reg [7:0] mem [0:2047];
    reg [8:0] offset;
    reg [7:0] produced,consumed,total;
    reg [1:0] page;
    reg active,pending,closed,failed;
    wire start = req && !active && !abort && ready;
    assign busy = active || !ready;

    sd_spi #(.DIV_INIT(158),.DIV_DATA(4),.STOP_TRANSMISSION(1)) spi(
        .clk(clk),.reset(rst),.start(start),.lba(req_lba),
        .sectors(movie_start ? 16'd163 : 16'd1),.wr(1'b0),.wd(8'd0),
        .ready(ready),.done(complete),.error(fault),.card_ready(card_ready),
        .data_out(data),.data_valid(valid),.blk_start(token),.block_ok(verified),
        .spi_cs(sd_cs),.spi_clk(sd_clk),.spi_mosi(sd_mosi),.spi_miso(sd_miso));

    always @(posedge clk) begin
        rdata <= mem[{page,raddr}];
        if (valid) mem[{produced[1:0],offset}] <= data;
    end
    always @(posedge clk) begin
        if (rst || abort) begin
            active <= 0;
            done <= 0;
            error <= 0;
            pending <= 0;
            produced <= 0;
            consumed <= 0;
            page <= 0;
            offset <= 0;
            failed <= 0;
            closed <= 0;
        end else begin
            done <= 0;
            if (token) offset <= 0;
            else if (valid) offset <= offset+1'b1;
            if (start) begin
                active <= 1;
                pending <= 1;
                failed <= 0;
                error <= 0;
                closed <= 0;
                total <= movie_start ? 163 : 1;
                produced <= 0;
                consumed <= 0;
            end else if (active) begin
                if (req) pending <= 1;
                if (verified) produced <= produced + 1'b1;
                if (complete) closed <= 1;
                // Keep the current consumer page intact through its last byte.
                // Report a stalled consumer rather than displaying corrupt data.
                if (fault || (token && produced-consumed >= 3)) failed <= 1;
                if (pending && (failed || fault)) begin
                    error <= 1;
                    pending <= 0;
                    done <= 1;
                    active <= 0;
                end else if (pending && produced != consumed &&
                             (consumed+1'b1 != total || closed)) begin
                    page <= consumed[1:0];
                    consumed <= consumed+1'b1;
                    done <= 1;
                    pending <= 0;
                    if (consumed+1'b1 == total) active <= 0;
                end
            end
        end
    end
endmodule
