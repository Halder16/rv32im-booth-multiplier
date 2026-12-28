`timescale 1ns/1ps
`include "./dma_regs.v"

module tb_dma_regs;
    reg         clk = 0;
    reg         rst_n;
    reg         we;
    reg  [4:0]  addr;
    reg  [31:0] wdata;
    wire [31:0] rdata;

    wire [31:0] src, dst, len;
    wire        start;
    wire        src_inc, dst_inc;

    reg busy, done;

    localparam SRC_A=5'h00, DST_A=5'h04, LEN_A=5'h08, CTRL_A=5'h0C, STAT_A=5'h10;

    dma_regs dma_regs_dut (
        .clk(clk), .rst_n(rst_n),
        .we(we), .addr(addr), .wdata(wdata), .rdata(rdata),
        .src(src), .dst(dst), .len(len), .start(start),
        .src_inc(src_inc), .dst_inc(dst_inc),
        .busy(busy), .done(done)
    );

    localparam CLK_PERIOD = 20;
    always #(CLK_PERIOD/2) clk = ~clk;

    integer errors = 0;

    // write one word: drive on negedge, captured at the posedge in between
    task write_reg(input [4:0] a, input [31:0] d);
    begin
        @(negedge clk);
        we = 1; addr = a; wdata = d;
        @(negedge clk);
        we = 0;
    end
    endtask

    // read one word: rdata is combinational, so just set addr and sample
    task read_check(input [4:0] a, input [31:0] exp);
    begin
        @(negedge clk);
        we = 0; addr = a;
        #1;
        if (rdata !== exp) begin
            $display("FAIL: read addr 0x%02h = 0x%08h, expected 0x%08h", a, rdata, exp);
            errors = errors + 1;
        end else
            $display("PASS: read addr 0x%02h = 0x%08h", a, rdata);
    end
    endtask

    task check_start(input exp, input [127:0] msg);
    begin
        if (start !== exp) begin
            $display("FAIL: start=%b, expected %b (%0s)", start, exp, msg);
            errors = errors + 1;
        end else
            $display("PASS: start=%b (%0s)", start, msg);
    end
    endtask

    // write a value to CTRL, and check start and the two inc bits during the write
    task check_ctrl(input [31:0] value, input exp_src_inc, input exp_dst_inc);
    begin
        @(negedge clk);
        we = 1; addr = CTRL_A; wdata = value;
        #1;
        if (start !== 1 || src_inc !== exp_src_inc || dst_inc !== exp_dst_inc) begin
            $display("FAIL: CTRL=%0d: start=%b src_inc=%b dst_inc=%b, expected 1 %b %b",
                     value, start, src_inc, dst_inc, exp_src_inc, exp_dst_inc);
            errors = errors + 1;
        end else
            $display("PASS: CTRL=%0d: start=%b src_inc=%b dst_inc=%b", value, start, src_inc, dst_inc);
        @(negedge clk);
        we = 0;
    end
    endtask

    initial begin
        $dumpfile("dma_regs_test.vcd");
        $dumpvars(0, tb_dma_regs);

        // init + reset
        we = 0; addr = 0; wdata = 0; busy = 0; done = 0;
        rst_n = 0;
        repeat (3) @(negedge clk);
        rst_n = 1;

        // 1. reset values
        read_check(SRC_A, 32'h0);
        read_check(DST_A, 32'h0);
        read_check(LEN_A, 32'h0);

        // 2. write/read back each reg
        write_reg(SRC_A, 32'hDEAD_BEEF);
        write_reg(DST_A, 32'h0000_0100);
        write_reg(LEN_A, 32'h0000_0008);
        read_check(SRC_A, 32'hDEAD_BEEF);
        read_check(DST_A, 32'h0000_0100);
        read_check(LEN_A, 32'h0000_0008);   // also proves no cross-talk

        // 3. CTRL write with bit0=1 -> start pulses for exactly one cycle
        @(negedge clk);
        we = 1; addr = CTRL_A; wdata = 32'h1;
        #1 check_start(1, "write CTRL bit0=1");
        @(negedge clk);
        we = 0;
        #1 check_start(0, "one cycle later");
        @(negedge clk);
        #1 check_start(0, "two cycles later");

        // 4. CTRL write with bit0=0 -> no start
        @(negedge clk);
        we = 1; addr = CTRL_A; wdata = 32'h0;
        #1 check_start(0, "write CTRL bit0=0");
        @(negedge clk);
        we = 0;

        // 4b. CTRL bits 1 and 2 -> src_inc and dst_inc (inverted)
        check_ctrl(32'd1, 1, 1);   // normal copy
        check_ctrl(32'd3, 0, 1);   // source fixed
        check_ctrl(32'd5, 1, 0);   // destination fixed
        check_ctrl(32'd7, 0, 0);   // both fixed

        // 5. CTRL reads back 0 (start not stored)
        read_check(CTRL_A, 32'h0);

        // 6. STATUS reflects busy/done inputs
        busy = 1; done = 0; read_check(STAT_A, 32'h1);
        busy = 0; done = 1; read_check(STAT_A, 32'h2);
        busy = 1; done = 1; read_check(STAT_A, 32'h3);

        // 7. writes to STATUS are ignored
        busy = 0; done = 0;
        write_reg(STAT_A, 32'hFFFF_FFFF);
        read_check(STAT_A, 32'h0);
        read_check(SRC_A, 32'hDEAD_BEEF);   // others untouched

        // 8. reset clears regs again
        @(negedge clk); rst_n = 0;
        @(negedge clk); rst_n = 1;
        read_check(SRC_A, 32'h0);
        read_check(DST_A, 32'h0);
        read_check(LEN_A, 32'h0);

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule