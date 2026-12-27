`timescale 1ns/1ps
module dot_n_tb #(parameter LANES = 4, parameter ACC_W = 24);
    localparam PIPE = 2 + $clog2(LANES);
    reg                 clk = 0, reset = 1, enable = 0;
    reg  [8*LANES-1:0]  A = 0, B = 0;
    wire [ACC_W-1:0]    Y;

    dot_n #(.LANES(LANES), .ACC_W(ACC_W)) dut
        (.clk(clk), .reset(reset), .enable(enable), .A(A), .B(B), .Y(Y));
    always #2 clk = ~clk;

    function [ACC_W-1:0] dot(input [8*LANES-1:0] a, input [8*LANES-1:0] b);
        integer n;
        begin
            dot = 0;
            for (n = 0; n < LANES; n = n + 1) dot = dot + a[8*n +: 8] * b[8*n +: 8];
        end
    endfunction

    // latency-aware golden model
    reg [ACC_W-1:0] exp_acc = 0, mp [0:PIPE-1];
    reg             vp [0:PIPE-1];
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

    integer errors = 0, checks = 0, i, j;
    integer seed = 32'h1234ABCD;
    reg [8*LANES-1:0] ra, rb;

    task step(input r, input e, input [8*LANES-1:0] a, input [8*LANES-1:0] b);
        begin
            @(negedge clk); reset = r; enable = e; A = a; B = b;
            @(posedge clk); #1; checks = checks + 1;
            if (Y !== exp_acc) begin
                errors = errors + 1;
                if (errors < 10) $display("FAIL t=%0t Y=%0d expected=%0d", $time, Y, exp_acc);
            end
        end
    endtask

    task flush; repeat (PIPE + 2) step(0, 0, 0, 0); endtask

    task expect_y(input [ACC_W-1:0] v);
        begin
            flush; checks = checks + 1;
            if (Y !== v) begin errors = errors + 1; $display("FAIL Y=%0d want=%0d", Y, v); end
        end
    endtask

    initial begin
        step(1,0,0,0); step(1,1,{LANES{8'hFF}},{LANES{8'hFF}}); expect_y(0);

        // each lane alone: catches swapped or unconnected lanes
        for (i = 0; i < LANES; i = i + 1) begin
            step(1,0,0,0);
            ra = 0; rb = 0; ra[8*i +: 8] = 9; rb[8*i +: 8] = 11;
            step(0,1,ra,rb); expect_y(99);
        end

        // full-scale back-to-back (wraps modulo 2^ACC_W if too large)
        step(1,0,0,0);
        for (i = 0; i < 64; i = i + 1) step(0,1,{LANES{8'hFF}},{LANES{8'hFF}});
        flush;

        // reset with data in flight
        step(0,1,{LANES{8'd100}},{LANES{8'd100}});
        step(0,1,{LANES{8'd100}},{LANES{8'd100}});
        step(1,1,{LANES{8'd100}},{LANES{8'd100}}); expect_y(0);

        // random data, enable and reset
        for (i = 0; i < 3000; i = i + 1) begin
            for (j = 0; j < LANES; j = j + 1) begin
                ra[8*j +: 8] = $random(seed); rb[8*j +: 8] = $random(seed);
            end
            step(($random(seed) & 31) == 0, ($random(seed) & 3) != 0, ra, rb);
        end
        flush;

        $display("LANES=%0d latency_edges=%0d checks=%0d errors=%0d", LANES, PIPE, checks, errors);
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED");
        $finish;
    end
endmodule