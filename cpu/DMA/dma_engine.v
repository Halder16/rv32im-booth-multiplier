//FSM + master port,
/*
    edge case: src < dst and (dst - src) / 16 < len
    is not handled here, some higher level orchestration
    may take care of it 
    (not my problem hah, he says, then he was shot 67 times)
*/

module dma_engine (
    input clk, rst_n,

    input [31:0] src, dst, len,

    //master port stuff
    output reg [31:0] m_addr, //this address goes to memory
    output reg m_req, m_we,
    output reg [127:0] m_wdata, //to write
    input [127:0] m_rdata, //data read (as in "red") from mem

    //
    input start, //would be a pulse
    input mem_busywait,

    //ctrl bits
    input src_inc, dst_inc,

    output busy,
    output reg done
);
    //fsm states
    localparam IDLE = 2'b00, READ = 2'b01, WRITE = 2'b10, DONE = 2'b11;
    reg [1:0] STATE;

    reg seen_busy; //for single READ and WRITE states
    // reg [31:0] SRC_A, DST_A;
    // reg [31:0] data_buffer;
    
    reg [31:0] src_cpy;
    reg [31:0] dst_cpy;
    reg [31:0] len_cpy;

    reg src_inc_cpy, dst_inc_cpy;

    assign busy = (STATE != IDLE);

    always @(posedge clk) begin
        if(!rst_n) begin
            //idk reset stuff?
            STATE <= IDLE;
            seen_busy <= 1'b0;
            done <= 0;

            // SRC_A <= 32'b0; 
            // DST_A <= 32'b0;
            // data_buffer <= 32'b0;

            m_req <= 0; m_we <= 0; m_addr <= 0;
            // ...
            src_cpy <= 0; dst_cpy <= 0; len_cpy <= 0;
            src_inc_cpy <= 1; dst_inc_cpy <= 1;

        end else begin
            done <= 0; //is pulse
            case (STATE)
                IDLE: begin
                    if(start) begin

                        if(len == 0)
                            STATE <= DONE;
                        else begin
                            dst_cpy <= dst; src_cpy <= src; len_cpy <= len;

                            src_inc_cpy <= src_inc; dst_inc_cpy <= dst_inc;

                            // read stuff stuff begins here
                            m_req <= 1; m_we <= 0; m_addr <= src; //this is just the request to read

                            STATE <= READ;
                        end
                        
                    end
                end

                READ: begin
                    if(mem_busywait)
                        seen_busy <= 1'b1;
                    else if (seen_busy) begin
                        seen_busy <= 1'b0;
                        m_wdata <= m_rdata; //?

                        //begin write, as read is done already
                        m_we <= 1; m_addr <= dst_cpy;
                        STATE <= WRITE;
                    end
                end

                WRITE: begin
                    if (mem_busywait) seen_busy <= 1;
                    else if (seen_busy) begin
                        //if last word,
                        m_we <= 0; seen_busy <= 0;
                        if(len_cpy == 1) begin
                            m_req <= 0; 
                            STATE <= DONE;
                        end else begin
                            len_cpy <= len_cpy - 1;

                            //inc bits decide!
                            if(src_inc_cpy && dst_inc_cpy) begin
                                src_cpy <= src_cpy + 32'd16;
                                dst_cpy <= dst_cpy + 32'd16;
                                m_addr <= src_cpy + 16;
                            end else if(!src_inc_cpy && dst_inc_cpy) begin //reads same
                                // src_cpy <= src_cpy + 32'd16;
                                dst_cpy <= dst_cpy + 32'd16;
                                m_addr <= src_cpy;
                            end else if(src_inc_cpy && !dst_inc_cpy) begin //writes same
                                src_cpy <= src_cpy + 32'd16;
                                // dst_cpy <= dst_cpy + 32'd16;
                                m_addr <= src_cpy + 16;
                            end else
                                m_addr <= src_cpy;

                            STATE <= READ;
                        end
                    end
                end

                DONE: begin
                    done <= 1;
                    STATE <= IDLE;
                end
            endcase
        end
    end
    
endmodule