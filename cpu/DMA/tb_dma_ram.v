`timescale 1ns/1ps
`include "dma_top.v"
`include "arbiter.v"
`include "../data_memory_module/data_memory.v"

// DMA -> arbiter -> real RAM. The testbench plays the part of the cache.
module tb_dma_ram;
    reg clk = 0, rst_n = 0;
    always #2 clk = ~clk;

    // CPU side of the DMA
    reg we = 0;
    reg [4:0] addr = 0;
    reg [31:0] wdata = 0;
    wire [31:0] rdata;

    // DMA to arbiter
    wire m_req, m_we, m_busywait;
    wire [31:0] m_addr;
    wire [127:0] m_wdata;

    // pretend cache to arbiter
    reg c_read = 0;
    reg [27:0] c_addr = 0;
    wire c_busywait;

    // arbiter to RAM
    wire r_read, r_write, r_busywait;
    wire [27:0] r_addr;
    wire [127:0] r_wdata, r_rdata;

    dma_top dma(.clk(clk), .rst_n(rst_n),
        .we(we), .addr(addr), .wdata(wdata), .rdata(rdata),
        .m_addr(m_addr), .m_req(m_req), .m_we(m_we), .m_wdata(m_wdata),
        .m_rdata(r_rdata), .mem_busywait(m_busywait));

    arbiter arb(.clk(clk), .rst_n(rst_n),
        .c_read(c_read), .c_write(1'b0), .c_addr(c_addr), .c_wdata(128'b0), .c_busywait(c_busywait),
        .m_req(m_req), .m_we(m_we), .m_addr(m_addr), .m_wdata(m_wdata), .m_busywait(m_busywait),
        .r_read(r_read), .r_write(r_write), .r_addr(r_addr), .r_wdata(r_wdata), .r_busywait(r_busywait));

    data_memory ram(clk, ~rst_n, r_read, r_write, r_addr, r_wdata, r_rdata, r_busywait);

    reg [7:0] expected [0:1023];    // what the first 1024 bytes of RAM should be
    integer i, k, b, wrong, waited, failed = 0;

    task write_reg(input [4:0] a, input [31:0] d);
        begin
            @(negedge clk); we = 1; addr = a; wdata = d;
            @(negedge clk); we = 0;
        end
    endtask

    task start_copy(input [31:0] s, input [31:0] d, input [31:0] lines, input [31:0] ctrl);
        begin
            // do the same copy on our own array, 16 bytes per line
            for (k = 0; k < lines; k = k + 1)
                for (b = 0; b < 16; b = b + 1)
                    expected[d + (ctrl[2] ? 0 : 16*k) + b] = expected[s + (ctrl[1] ? 0 : 16*k) + b];
            write_reg(5'h00, s);
            write_reg(5'h04, d);
            write_reg(5'h08, lines);
            write_reg(5'h0C, ctrl);
            addr = 5'h10;               // keep reading STATUS from here on
            @(negedge clk);
        end
    endtask

    task check(input integer n);
        begin
            wait (rdata[1] == 1);
            wrong = 0;
            for (i = 0; i < 1024; i = i + 1)
                if (ram.MEM_ARRAY[i] !== expected[i]) wrong = wrong + 1;
            if (wrong == 0) $display("TC %0d PASSED", n);
            else begin
                $display("TC %0d FAILED, %0d wrong bytes", n, wrong);
                failed = failed + 1;
            end
        end
    endtask

    // the pretend cache reads one line, and must get the right data without waiting too long
    task cache_read(input [27:0] line);
        begin
            @(negedge clk); c_read = 1; c_addr = line; waited = 0;
            @(negedge clk);
            while (c_busywait) begin @(negedge clk); waited = waited + 1; end
            for (b = 0; b < 16; b = b + 1)
                if (r_rdata[8*b +: 8] !== expected[16*line + b]) failed = failed + 1;
            if (waited > 400) begin
                $display("the cache waited %0d cycles, the DMA is hogging the RAM", waited);
                failed = failed + 1;
            end
            c_read = 0;
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        for (i = 0; i < 1024; i = i + 1) begin
            expected[i] = $random;
            ram.MEM_ARRAY[i] = expected[i];
        end

        start_copy(32'h20,  32'h200, 1, 1); check(1);   // one line
        start_copy(32'h40,  32'h240, 4, 1); check(2);   // four lines
        start_copy(32'h40,  32'h340, 0, 1); check(3);   // LEN 0 changes nothing
        start_copy(32'h50,  32'h300, 3, 3); check(4);   // src fixed
        start_copy(32'h60,  32'h360, 3, 5); check(5);   // dst fixed
        start_copy(32'h70,  32'h380, 3, 7); check(6);   // both fixed

        start_copy(32'h100, 32'h280, 6, 1);             // the cache wants the RAM too
        repeat (4) cache_read(28'h1);
        check(7);

        start_copy(32'h120, 32'h3C0, 2, 1);             // the cache asks non-stop, the DMA must still get its turns
        repeat (8) cache_read(28'h2);
        if (rdata[1] !== 1) begin
            $display("the DMA didn't finish, the cache is hogging the RAM");
            failed = failed + 1;
        end
        check(8);

        if (failed == 0) $display("ALL TESTS PASSED");
        else $display("%0d PROBLEMS FOUND", failed);
        $finish;
    end

    initial begin
        #200000;
        $display("something got stuck: arbiter STATE=%b m_req=%b r_busywait=%b", arb.STATE, m_req, r_busywait);
        $finish;
    end
endmodule
