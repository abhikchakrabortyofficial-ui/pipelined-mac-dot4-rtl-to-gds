`timescale 1ns/1ps
module dot4_tb #(parameter PIPE = 3);
    reg         clk = 0, reset = 1, enable = 0;
    reg  [31:0] A = 0, B = 0;
    wire [23:0] Y;

    dot4 dut (.clk(clk), .reset(reset), .enable(enable), .A(A), .B(B), .Y(Y));
    always #2 clk = ~clk;

    function [23:0] dot(input [31:0] a, input [31:0] b);
        integer n;
        begin
            dot = 0;
            for (n = 0; n < 4; n = n + 1) dot = dot + a[8*n +: 8] * b[8*n +: 8];
        end
    endfunction

    // latency-aware golden model
    reg [23:0] exp_acc = 0, mp [0:PIPE-1];
    reg        vp [0:PIPE-1];
    integer k;
    initial for (k = 0; k < PIPE; k = k + 1) begin mp[k] = 0; vp[k] = 0; end
    always @(posedge clk) begin
        if (reset) begin
            exp_acc = 0;
            for (k = 0; k < PIPE; k = k + 1) begin mp[k] = 0; vp[k] = 0; end
        end else begin
            if (vp[PIPE-1]) exp_acc = exp_acc + mp[PIPE-1];
            for (k = PIPE-1; k > 0; k = k - 1) begin mp[k] = mp[k-1]; vp[k] = vp[k-1]; end
            mp[0] = dot(A, B);
            vp[0] = enable;
        end
    end

    integer errors = 0, checks = 0, i;
    integer seed = 32'h1234ABCD;

    task step(input r, input e, input [31:0] a, input [31:0] b);
        begin
            @(negedge clk); reset = r; enable = e; A = a; B = b;
            @(posedge clk); #1; checks = checks + 1;
            if (Y !== exp_acc) begin
                errors = errors + 1;
                if (errors < 20) $display("FAIL t=%0t Y=%0d expected=%0d", $time, Y, exp_acc);
            end
        end
    endtask

    task flush; repeat (PIPE + 2) step(0, 0, 0, 0); endtask

    task expect_y(input [23:0] v);
        begin
            flush; checks = checks + 1;
            if (Y !== v) begin errors = errors + 1; $display("FAIL Y=%0d want=%0d", Y, v); end
        end
    endtask

    initial begin
        $dumpfile("dot4_tb.vcd");
        $dumpvars(0, dot4_tb);
        step(1,0,0,0); step(1,1,32'hFFFFFFFF,32'hFFFFFFFF); expect_y(0);

        // known vector: 1*5 + 2*6 + 3*7 + 4*8 = 70
        step(0,1,32'h04030201,32'h08070605); expect_y(70);
        // each lane alone: catches swapped or unconnected lanes
        for (i = 0; i < 4; i = i + 1) begin
            step(1,0,0,0);
            step(0,1,32'd9 << (8*i), 32'd11 << (8*i)); expect_y(99);
        end

        // 64 full-scale vectors, the most that fit in 24 bits
        step(1,0,0,0);
        for (i = 0; i < 64; i = i + 1) step(0,1,32'hFFFFFFFF,32'hFFFFFFFF);
        expect_y(24'd16646400);

        // reset with data in flight
        step(0,1,32'h64646464,32'h64646464); step(0,1,32'h64646464,32'h64646464);
        step(1,1,32'h64646464,32'h64646464); expect_y(0);

        // random data, enable and reset
        for (i = 0; i < 3000; i = i + 1)
            step(($random(seed) & 31) == 0, ($random(seed) & 3) != 0, $random(seed), $random(seed));
        flush;

        $display("checks=%0d errors=%0d", checks, errors);
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED");
        $finish;
    end
endmodule