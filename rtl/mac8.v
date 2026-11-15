`timescale 1ns/1ps
// ============================================================
// 8-bit unsigned MAC:  Y <= Y + A*B   (20-bit accumulator)
// 2-stage pipeline, 37 flip-flops
//   Stage 1: partial products -> 4-level CSA tree (8 rows -> 2)
//            -> 16-bit Sklansky adder -> product register P
//   Stage 2: 20-bit Sklansky accumulate, gated by pipelined enable
// Latency  : A,B sampled at edge k -> Y updated at edge k+1
// Throughput: 1 MAC per clock
// reset (sync, active high) clears Y and the in-flight product.
// ============================================================

// 3:2 carry-save compressor (carry is already weighted: shifted left by 1)
module csa3 #(parameter W = 16) (
    input  [W-1:0] a, b, c,
    output [W-1:0] s,
    output [W-1:0] cy
);
    wire [W-1:0] m = (a & b) | (a & c) | (b & c);
    assign s  = a ^ b ^ c;
    assign cy = {m[W-2:0], 1'b0};
endmodule

// Parallel-prefix (Sklansky) adder, no carry-in / carry-out
module sklansky_add #(parameter W = 16) (
    input  [W-1:0] a,
    input  [W-1:0] b,
    output [W-1:0] s
);
    localparam L = $clog2(W);
    wire [W-1:0] p [0:L];
    wire [W-1:0] g [0:L];
    assign p[0] = a ^ b;
    assign g[0] = a & b;
    genvar lv, bi;
    generate
        for (lv = 0; lv < L; lv = lv + 1) begin : LEVEL
            for (bi = 0; bi < W; bi = bi + 1) begin : BIT
                if ((bi % (2 ** (lv + 1))) >= (2 ** lv)) begin : UPPER
                    localparam integer LOW = bi - (bi % (2 ** lv)) - 1;
                    assign g[lv+1][bi] = g[lv][bi] | (p[lv][bi] & g[lv][LOW]);
                    assign p[lv+1][bi] = p[lv][bi] & p[lv][LOW];
                end else begin : LOWER
                    assign g[lv+1][bi] = g[lv][bi];
                    assign p[lv+1][bi] = p[lv][bi];
                end
            end
        end
    endgenerate
    assign s[0] = p[0][0];
    generate
        for (bi = 1; bi < W; bi = bi + 1) begin : SUMBIT
            assign s[bi] = p[0][bi] ^ g[L][bi-1];
        end
    endgenerate
endmodule

module mac8 (
    input         clk,
    input         reset,
    input         enable,
    input  [7:0]  A,
    input  [7:0]  B,
    output [19:0] Y
);
    // ---------------- Stage 1 ----------------
    // Operand isolation: suppress multiplier switching when disabled/reset
    wire [7:0] A_iso = (enable && !reset) ? A : 8'b0;
    wire [15:0] a16 = {8'b0, A_iso};
    wire [15:0] r0 = B[0] ? a16        : 16'b0;
    wire [15:0] r1 = B[1] ? (a16 << 1) : 16'b0;
    wire [15:0] r2 = B[2] ? (a16 << 2) : 16'b0;
    wire [15:0] r3 = B[3] ? (a16 << 3) : 16'b0;
    wire [15:0] r4 = B[4] ? (a16 << 4) : 16'b0;
    wire [15:0] r5 = B[5] ? (a16 << 5) : 16'b0;
    wire [15:0] r6 = B[6] ? (a16 << 6) : 16'b0;
    wire [15:0] r7 = B[7] ? (a16 << 7) : 16'b0;

    // 8 -> 6 -> 4 -> 3 -> 2 rows (modular 16-bit is exact: product < 2^16)
    wire [15:0] s0, k0, s1, k1, s2, k2, s3, k3, s4, k4, s5, k5;
    csa3 u0 (.a(r0), .b(r1), .c(r2), .s(s0), .cy(k0));
    csa3 u1 (.a(r3), .b(r4), .c(r5), .s(s1), .cy(k1));
    csa3 u2 (.a(s0), .b(k0), .c(s1), .s(s2), .cy(k2));
    csa3 u3 (.a(k1), .b(r6), .c(r7), .s(s3), .cy(k3));
    csa3 u4 (.a(s2), .b(k2), .c(s3), .s(s4), .cy(k4));
    csa3 u5 (.a(s4), .b(k4), .c(k3), .s(s5), .cy(k5));

    wire [15:0] prod;
    sklansky_add #(.W(16)) u_cpa (.a(s5), .b(k5), .s(prod));

    reg [15:0] P;
    reg        v1;
    always @(posedge clk) begin
        P  <= prod;                       // data register: no reset needed
        v1 <= reset ? 1'b0 : enable;      // valid bit carries the enable
    end

    // ---------------- Stage 2 ----------------
    reg  [19:0] acc;
    wire [19:0] sum;
    sklansky_add #(.W(20)) u_acc (.a(acc), .b({4'b0, P}), .s(sum));

    always @(posedge clk) begin
        if (reset)   acc <= 20'b0;
        else if (v1) acc <= sum;
    end

    assign Y = acc;
endmodule