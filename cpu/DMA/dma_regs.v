/*
    all youre doing here is telling the rest of the 
    DMA is where to copy and write to. youre not
    doing any actual moving from here. 
*/


module dma_regs (
    input clk,
    input rst_n,

    //cpu side slave port,
    input we,
    input [4:0] addr,
    input [31:0] wdata,
    output reg [31:0] rdata,

    //DMA reg's
    output reg [31:0] src,
    output reg [31:0] dst,
    output reg [31:0] len, //how many words to move
    output start,

    output src_inc, dst_inc,

    input busy,
    input done
);
    localparam SRC_A=5'h00, DST_A=5'h04, LEN_A=5'h08, CTRL_A=5'h0C, STAT_A=5'h10;

    assign start = we && (addr == CTRL_A) && wdata[0];

    assign src_inc = ~wdata[1];
    assign dst_inc = ~wdata[2];


    always @(posedge clk) begin
        if (!rst_n) begin
            //reset stuff?
            src <= 0;
            dst <= 0;
            len <= 0;
        end else begin
            //writes
            if (we) case (addr)
                SRC_A: src <= wdata;
                DST_A: dst <= wdata;
                LEN_A: len <= wdata;
            endcase
        end
    end


    //reads
    always @(*) begin
        case (addr)
            SRC_A:  rdata = src;
            DST_A:  rdata = dst;
            LEN_A:  rdata = len;
            CTRL_A: rdata = 32'b0;
            STAT_A: rdata = {30'b0, done, busy};
            default: rdata = 32'b0;
        endcase
    end
endmodule