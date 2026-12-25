`timescale 1ns/1ps
// Self-checking testbench.  PIPE = number of register stages between the inputs and the
// accumulator register (2-stage design: PIPE=1, 3-stage design: PIPE=2).
module mac8_tb #(parameter PIPE = 2);
    reg         clk = 0, reset = 1, enable = 0;
    reg  [7:0]  A = 0, B = 0;
    wire [19:0] Y;

    mac8 dut (.clk(clk), .reset(reset), .enable(enable), .A(A), .B(B), .Y(Y));
    always #2 clk = ~clk;                                   // 250 MHz

    // ---------- latency-aware golden model ----------
    reg [19:0] exp_acc = 0;
    reg [19:0] mp [0:PIPE-1];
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
            mp[0] = A * B;
            vp[0] = enable;
        end
    end

    // ---------- independent end-to-end sum (no pipeline model) ----------
    reg [19:0] ind_sum = 0;                                 // sum of enabled products since reset

    integer errors = 0, checks = 0, i, j;

    task check(input [255:0] tag);
        begin
            #1; checks = checks + 1;
            if (Y !== exp_acc) begin
                errors = errors + 1;
                if (errors < 20)
                    $display("FAIL [%0s] t=%0t Y=%0d expected=%0d (A=%0d B=%0d en=%b rst=%b)",
                             tag, $time, Y, exp_acc, A, B, enable, reset);
            end
        end
    endtask

    task step(input r, input e, input [7:0] a, input [7:0] b, input [255:0] tag);
        begin
            @(negedge clk); reset = r; enable = e; A = a; B = b;
            if (r) ind_sum = 0; else if (e) ind_sum = ind_sum + a * b;
            @(posedge clk); check(tag);
        end
    endtask

    task flush; begin repeat (PIPE + 2) step(0, 0, 0, 0, "flush"); end endtask

    task expect_final(input [255:0] tag);
        begin
            flush;
            checks = checks + 1;
            if (Y !== ind_sum) begin
                errors = errors + 1;
                $display("FAIL [%0s] end-to-end: Y=%0d independent sum=%0d", tag, Y, ind_sum);
            end
        end
    endtask

    integer seed = 32'h1234ABCD;
    reg [7:0] edge_v [0:5];

    initial begin
        $dumpfile("mac8_tb.vcd"); $dumpvars(0, mac8_tb);
        edge_v[0]=0; edge_v[1]=1; edge_v[2]=127; edge_v[3]=128; edge_v[4]=254; edge_v[5]=255;

        // (a) reset
        step(1,0,8'd5,8'd7,"reset"); step(1,1,8'd9,8'd9,"reset with enable");
        if (Y !== 20'd0) begin errors = errors + 1; $display("FAIL reset: Y=%0d", Y); end

        // (b) accumulate with enable = 1, back-to-back (one MAC per clock)
        step(0,1,3,4,"acc"); step(0,1,10,10,"acc"); step(0,1,1,1,"acc");
        expect_final("acc 12+100+1");
        if (Y !== 20'd113) begin errors = errors + 1; $display("FAIL: expected 113, got %0d", Y); end

        // (c) hold with enable = 0 (inputs change, Y must not)
        repeat (8) step(0,0,$random(seed),$random(seed),"hold");
        if (Y !== 20'd113) begin errors = errors + 1; $display("FAIL hold: Y=%0d", Y); end

        // (e) boundary cases: A=0, B=0, A=255, B=255
        step(1,0,0,0,"rst");
        step(0,1,0,0,"A=0,B=0");    step(0,1,0,200,"A=0");     step(0,1,200,0,"B=0");
        step(0,1,255,1,"A=255");    step(0,1,1,255,"B=255");   step(0,1,255,255,"255x255");
        step(0,1,255,255,"255x255"); step(0,1,128,128,"128x128");
        expect_final("boundary");

        // (d) all combinations of corner values
        step(1,0,0,0,"rst");
        for (i = 0; i < 6; i = i + 1) for (j = 0; j < 6; j = j + 1)
            step(0,1,edge_v[i],edge_v[j],"corner combos");
        expect_final("corner combos");

        // accumulator range: 400 x (255*255)
        step(1,0,0,0,"rst");
        for (i = 0; i < 400; i = i + 1) step(0,1,8'd255,8'd255,"max-acc");
        expect_final("max-acc");

        // reset while products are in flight must discard them
        step(0,1,100,100,"inflight"); step(0,1,100,100,"inflight");
        step(1,1,100,100,"reset in flight");
        flush;
        if (Y !== 20'd0) begin errors = errors + 1; $display("FAIL: in-flight product survived reset, Y=%0d", Y); end

        // enable toggling every cycle
        step(1,0,0,0,"rst");
        for (i = 0; i < 64; i = i + 1) step(0, i[0], 8'd37 + i, 8'd201 - i, "enable toggle");
        expect_final("enable toggle");

        // (f) 3000 random cases with random enable and occasional reset
        step(1,0,0,0,"rst");
        for (i = 0; i < 3000; i = i + 1)
            step(($random(seed) & 31) == 0, ($random(seed) & 3) != 0, $random(seed), $random(seed), "random");
        flush;

        $display("--------------------------------------------------");
        $display("checks=%0d errors=%0d", checks, errors);
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED");
        $finish;
    end

    initial begin #2000000; $display("TIMEOUT"); $display("TEST FAILED"); $finish; end
endmodule