
`include "./dma_regs.v"
`include "./dma_engine.v"

module dma_top (
    input clk, rst_n,

    //for dma_regs
    input we,
    input [4:0] addr,
    input [31:0] wdata,
    output [31:0] rdata,

    //for dma_engine

    output [31:0] m_addr, 
    output m_req, m_we, 
    output [127:0] m_wdata, 
    input [127:0] m_rdata,
    input mem_busywait
); 

    wire [31:0] src, dst, len;
    wire start, src_inc, dst_inc, busy;
    reg done_sticky;
    //

    wire engine_done;

    //instantiate the two
    dma_regs dma_regs1 (
        .clk(clk), .rst_n(rst_n),
        .we(we), .addr(addr), .wdata(wdata),
        .rdata(rdata),
        .src(src), .dst(dst), .len(len), 
        .start(start),
        .src_inc(src_inc), .dst_inc(dst_inc),
        .busy(busy), .done(done_sticky) 
    );

    dma_engine dma_engine1 (
        .clk(clk), .rst_n(rst_n),
        .src(src), .dst(dst), .len(len),
        .m_addr(m_addr), .m_req(m_req), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(m_rdata),
        .start(start), .mem_busywait(mem_busywait), 
        .src_inc(src_inc), .dst_inc(dst_inc),
        .busy(busy), .done(engine_done)
    );


    //sticky done handling,
    always @(posedge clk) begin
        if(!rst_n)
            done_sticky <= 0;
        else if(start)
            done_sticky <= 0;
        else if(engine_done)
            done_sticky <= 1;
    end

    //
    
endmodule