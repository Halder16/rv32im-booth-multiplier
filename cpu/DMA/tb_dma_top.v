`timescale 1ns/1ps
`include "./dma_top.v"

module tb_dma_top;
    reg clk=0; 
    reg rst_n;

    //for dma_regs
    reg we;
    reg [4:0] addr;
    reg [31:0] wdata;
    wire [31:0] rdata;

    //for dma_engine

    wire [31:0] m_addr; 
    wire m_req, m_we; 
    wire [31:0] m_wdata; 
    reg [31:0] m_rdata;
    reg mem_busywait;


    //instantiate,
    dma_top dma_top_dut(
        .clk(clk), .rst_n(rst_n), .we(we),
        .addr(addr), .wdata(wdata), .rdata(rdata),
        .m_addr(m_addr), .m_req(m_req), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(m_rdata),
        .mem_busywait(mem_busywait)
    );

    localparam CLK_PERIOD = 20;
    always #(CLK_PERIOD/2) clk = ~clk;


    reg [31:0] fake_mem [255:0];
    reg [31:0] fake_mem2 [255:0];
    integer i;
    initial begin
        for(i=0;i<256;i=i+1) begin
            fake_mem[i] = $random;
            fake_mem2[i] = fake_mem[i];
        end
    end

    localparam T_IDLE = 2'd0, T_BUSY = 2'd1, T_FINISH = 2'd2, T_GAP = 2'd3;
    reg [1:0] T_STATE;

    localparam SRC_A=5'h00, DST_A=5'h04, LEN_A=5'h08, CTRL_A=5'h0C, STAT_A=5'h10;


    task write_reg(input [4:0] a, input [31:0] d);
        begin
            @(negedge clk);
            we = 1; addr = a; wdata = d;
            @(negedge clk);
            we = 0;
        end
    endtask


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


    task check_tc(input [31:0] SRC, input [31:0] DST, input [31:0] LEN, input [31:0] CTRL);
        reg si;
        reg di;
        integer k;
        integer j;
        reg [31:0] temp;
        begin
            write_reg(SRC_A, SRC);
            write_reg(DST_A,  DST);
            write_reg(LEN_A,  LEN); 

            write_reg(CTRL_A, CTRL);

            addr = STAT_A;
            wait(rdata[1] == 1); 

            temp = DST + (LEN*4);

            //mem check?
            si = ~CTRL[1];
            di = ~CTRL[2];
            if(si && di) begin
                for(k=0;k<LEN;k=k+1) begin
                    check_mem_1word(SRC+(k*4), DST+(k*4));
                end

                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
            end else if(!si && di) begin
                for(k=0;k<LEN;k=k+1) begin
                    check_mem_1word(SRC, DST+(k*4));
                end

                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
                    
            end else if(si && !di) begin
                check_mem_1word(SRC+((LEN-1)*4), DST);

                temp = DST+4;
                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp);
            end else begin
                check_mem_1word(SRC, DST);

                temp = DST+4;
                //checking if unusual activity at dst + l*4
                if(fake_mem[temp[9:2]] !== fake_mem2[temp[9:2]])
                    $display("TC failed. fake_mem and fake_mem2 mismatch at %b.",temp); 
            end
            
            @(negedge clk); //just in case?
                
            //copy mem
            for(j=0;j<256;j=j+1) begin
                fake_mem2[j] = fake_mem[j];
            end

            @(negedge clk);
            @(negedge clk);
            @(negedge clk);
            @(negedge clk);
            @(negedge clk);
            if(!rdata[1])
                $display("TC failed actually, so the 2 or 3 above dont count.");

        end
    endtask



    //testing testing,
    initial begin
        //some stuff?
        we = 0;
        mem_busywait = 0;
        rst_n = 0;
        @(negedge clk);
        @(negedge clk);
        rst_n = 1;

        check_tc(32'h20, 32'h200, 32'd4,  32'd1);   // 1. normal copy
        check_tc(32'h10, 32'h300, 32'd16, 32'd1);   // 2. longer copy
        check_tc(32'h40, 32'h240, 32'd0,  32'd1);   // 3. len 0, prints nothing
        check_tc(32'h40, 32'h140, 32'd4,  32'd3);   // 4. src fixed
        check_tc(32'h40, 32'h160, 32'd4,  32'd5);   // 5. dst fixed
        check_tc(32'h44, 32'h1C0, 32'd4,  32'd7);   // 6. both fixed

        //
        $finish;
    end



    //mem fsm,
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