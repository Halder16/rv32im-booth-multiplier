/*
    so basically a mux? well not really?
*/

module arbiter (
    input clk, rst_n,

    //cache,
    input c_read, c_write,
    input [27:0] c_addr,
    input [127:0] c_wdata,
    output c_busywait,

    //DMA
    input m_we, m_req,
    input [31:0] m_addr,
    input [127:0] m_wdata,
    output m_busywait,

    //RAM
    input r_busywait, 
    output r_read, r_write,
    output [27:0] r_addr,
    output [127:0] r_wdata  
);
    reg prev_access; //0 if cache, 1 if DMA
    wire c_want, m_want;
    
    assign c_want = c_read || c_write;
    assign m_want = m_req;

    //fsm,
    localparam FREE = 2'd0, CACHE = 2'd1, DMA = 2'd2, DMA_DONE = 2'd3;
    reg [1:0] STATE;

    always @(posedge clk) begin
        if(!rst_n) begin
            STATE <= FREE;
            prev_access <= 1; //if no activity so far, favor cache
        end else begin
            case (STATE)
                FREE : begin
                    if(c_want && m_want) begin //both want it,
                        if(prev_access) begin //last was DMA, so cache next
                            STATE <= CACHE;
                            prev_access <= 0;
                        end else begin //last was cache, so DMA next
                            STATE <= DMA;
                            prev_access <= 1;
                        end
                    end else if(c_want) begin
                        // go to cache,
                        STATE <= CACHE;
                        prev_access <= 0;
                    end else if(m_want) begin
                        // go to DMA,
                        STATE <= DMA;
                        prev_access <= 1;
                    end
                end 

                CACHE : begin
                    //the cache drops its request when it has everything it needs, then go to FREE,
                    if(!c_want) 
                        STATE <= FREE;
                end

                DMA : begin
                    //RAM finished this one access, go to DMA_DONE
                    if(!r_busywait)
                        STATE <= DMA_DONE;
                end

                DMA_DONE : begin
                    //lasts one cycle: m_busywait is 0 here, so the DMA knows its access is done
                    STATE <= FREE;
                end
            endcase
        end
    end

    //the wires: connect the RAM to whoever's turn it is, (read and write are 0 if it's nobody's turn)
    assign r_read  = (STATE == CACHE) ? c_read  : (STATE == DMA) ? !m_we : 1'b0;
    assign r_write = (STATE == CACHE) ? c_write : (STATE == DMA) ? m_we  : 1'b0;
    assign r_addr  = (STATE == CACHE) ? c_addr  : m_addr[31:4]; //RAM wants the line number, so drop the last 4 bits
    assign r_wdata = (STATE == CACHE) ? c_wdata : m_wdata;

    //wait if you asked, and it's not your turn or the RAM isn't finished
    assign c_busywait = c_want && ((STATE != CACHE) || r_busywait);
    assign m_busywait = m_want && (STATE != DMA_DONE);

endmodule