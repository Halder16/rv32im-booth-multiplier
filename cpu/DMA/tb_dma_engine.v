`timescale 1ns/1ps
`include "./dma_engine.v"

module tb_dma_engine;
    reg         clk = 0;
    reg         rst_n;

    wire  [31:0]  m_addr;
    wire m_req, m_we;
    wire  [31:0] m_wdata;
    reg [31:0] m_rdata;

    reg [31:0] src, dst, len;
    reg src_inc, dst_inc;

    wire busy, done;
    reg start, mem_busywait;



    dma_engine dma_engine_dut(
        .clk(clk), .rst_n(rst_n),
        .src(src), .dst(dst), .len(len),
        .m_addr(m_addr), .m_req(m_req), .m_we(m_we), .m_wdata(m_wdata),
        .m_rdata(m_rdata),
        .start(start), .mem_busywait(mem_busywait),
        .src_inc(src_inc), .dst_inc(dst_inc),
        .busy(busy), .done(done)
    );

    //clock gen
    localparam CLK_PERIOD = 20;
    always #(CLK_PERIOD/2) clk = ~clk;


    //the mem can be a wire right? - no, wire is... wire
    reg [31:0] fake_mem [255:0];
    reg [31:0] fake_mem2 [255:0];
    //then fill it
    integer i;
    initial begin
        for(i=0;i<256;i=i+1) begin
            fake_mem[i] = $random;
            fake_mem2[i] = fake_mem[i];
        end
    end

    localparam T_IDLE = 2'd0, T_BUSY = 2'd1, T_FINISH = 2'd2, T_GAP = 2'd3;
    reg [1:0] T_STATE;


    task check_mem_1word(input [31:0] src, input [31:0] dst);
        begin
            //check if same,
            if(fake_mem[dst[9:2]] === fake_mem2[src[9:2]])
                $display("TC PASSED");
            else 
                $display("TC FAILED, fake_mem[src]: %b, fake_mem[dst]: %b", fake_mem2[src[9:2]], fake_mem[dst[9:2]]);
            //display out some stuff.
        end
    endtask

    task check_tc(input [31:0] s, input [31:0] d, input [31:0] l, input si, input di);
        integer k;
        integer j;
        reg [31:0] temp;
        begin
            temp = d + (l*4);
            
            src = s;
            dst = d;
            len = l;
            src_inc = si;
            dst_inc = di;

            m_rdata = 0;

            //wait for a while,
            @(negedge clk);
            @(negedge clk);
            rst_n = 1;
            @(negedge clk);
            //pulse start
            start = 1;
            @(negedge clk);
            start = 0;

            wait(done == 1);
            //test mem, maybe using a task here
            
            if(src_inc && dst_inc) begin
                for(k=0;k<l;k=k+1) begin
                    check_mem_1word(src+(k*4), dst+(k*4));
                end

                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
            end else if(!src_inc && dst_inc) begin
                for(k=0;k<l;k=k+1) begin
                    check_mem_1word(src, dst+(k*4));
                end

                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
                    
            end else if(src_inc && !dst_inc) begin
                check_mem_1word(src+((l-1)*4), dst);

                temp = d+4;
                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
            end else begin
                check_mem_1word(src, dst);

                temp = d+4;
                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp); 
            end
            
            @(negedge clk); //just in case?
                
            //copy mem
            for(j=0;j<256;j=j+1) begin
                fake_mem2[j] = fake_mem[j];
            end
        end
    endtask


    //testing the dut,
    initial begin
        //initial values
        start = 0;
        mem_busywait = 0;
        T_STATE = T_IDLE;
        rst_n = 0;
        
        //       src        dst       len
        check_tc(32'h0,   32'h100, 32'd1, 1'b1, 1'b1);   // 1. basic copy
        check_tc(32'h10,  32'h80,  32'd4, 1'b1, 1'b1);   // 2. the loop
        check_tc(32'h40,  32'h180, 32'd16, 1'b1, 1'b1);  // 3. longer copy
        check_tc(32'h20,  32'h2C0, 32'd0, 1'b1, 1'b1);   // 4. len 0, nothing changes
        check_tc(32'h3FC, 32'h200, 32'd1, 1'b1, 1'b1);   // 5. read the last box
        check_tc(32'hC0,  32'h3F0, 32'd4, 1'b1, 1'b1);   // 6. write up to the last box
        check_tc(32'h244, 32'h240, 32'd4, 1'b1, 1'b1);   // 7. safe overlap
        // check_tc(32'h280, 32'h284, 32'd4);   // 8. unsafe overlap, should FAIL

        check_tc(32'h20, 32'h140, 32'd4, 1'b0, 1'b1);  // src fixed
        check_tc(32'h20, 32'h160, 32'd4, 1'b1, 1'b0);  // dst fixed
        check_tc(32'h20, 32'h1C0, 32'd4, 1'b0, 1'b0);  // both fixed

        //next test?
        $finish;
    end

    //mem fsm
    always begin
        //wait till you see m_req is high
        wait(m_req == 1);

        T_STATE = T_BUSY;
        mem_busywait = 1;

        //wait for a couple clock cycles,
        @(negedge clk);
        @(negedge clk);

        //enter finish?
        T_STATE = T_FINISH;

        if(m_we == 0) begin
            m_rdata = fake_mem[m_addr[9:2]]; //read just happened

            if(!src_inc && m_addr !== src)
                $display("TC failed, m_addr != src when it should be.");


            T_STATE = T_GAP;
        end else begin
            fake_mem[m_addr[9:2]] = m_wdata; //written
            T_STATE = T_GAP;
        end

        mem_busywait = 0;

        @(negedge clk);
        @(negedge clk);
        T_STATE = T_IDLE; //go back to IDLE
    end


    //the watchdog timer, sort of
    initial begin
        //wait for 10,000 cycles
        repeat (10000) @(negedge clk);
        $display("something went wrong, log : T_STATE: %d, m_req: %b, m_we: %b and mem_busywait: %b",T_STATE,m_req,m_we,mem_busywait);
        $finish;
    end

endmodule
