// ============================================================
// mac_cs.v  (low-power revision): 3-stage MAC, 70 flip-flops
//   Stage 1: partial products + CSA tree -> S1, C1
//   Stage 2: 16-bit Sklansky CPA         -> P
//   Stage 3: 20-bit accumulate           -> Y
// A,B sampled at edge k -> Y updated at edge k+2.  1 MAC/clock.
// Removed for power: input regs, carry-save accumulator pair,
// separate output register.
// ============================================================
`timescale 1ns/1ps

// 3:2 carry-save compressor (carry already shifted left by 1)
module csa3 #(parameter W = 16) (
    input  [W-1:0] a, b, c,
    output [W-1:0] s, cy
);
    wire [W-1:0] m = (a & b) | (a & c) | (b & c);
    assign s  = a ^ b ^ c;
    assign cy = {m[W-2:0], 1'b0};
endmodule

// Sklansky parallel-prefix adder
module sklansky_add #(parameter W = 16) (
    input  [W-1:0] a, b,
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
            for (bi = 0; bi < W; bi = bi + 1) begin : BITS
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

// Partial-product generator: 8 rows of 16 bits, packed
module pp_gen8 (
    input  [7:0]   a, b,
    output [127:0] rows
);
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : ROW
            assign rows[16*i +: 16] = b[i] ? ({8'b0, a} << i) : 16'b0;
        end
    endgenerate
endmodule

// 8 -> 2 carry-save reduction
module csa_tree8 (
    input  [127:0] r,
    output [15:0]  s, c
);
    wire [15:0] s0, k0, s1, k1, s2, k2, s3, k3, s4, k4;
    csa3 u0 (.a(r[15:0]),  .b(r[31:16]), .c(r[47:32]),   .s(s0), .cy(k0));
    csa3 u1 (.a(r[63:48]), .b(r[79:64]), .c(r[95:80]),   .s(s1), .cy(k1));
    csa3 u2 (.a(s0),       .b(k0),       .c(s1),         .s(s2), .cy(k2));
    csa3 u3 (.a(k1),       .b(r[111:96]),.c(r[127:112]), .s(s3), .cy(k3));
    csa3 u4 (.a(s2),       .b(k2),       .c(s3),         .s(s4), .cy(k4));
    csa3 u5 (.a(s4),       .b(k4),       .c(k3),         .s(s),  .cy(c));
endmodule

// 2-stage pipelined multiplier with valid bit
module mult8_pipe (
    input             clk, reset, in_valid,
    input      [7:0]  A, B,
    output reg [15:0] P,
    output reg        out_valid
);
    // operand isolation
    wire       en = in_valid && !reset;
    wire [7:0] a_iso = en ? A : 8'b0;
    wire [7:0] b_iso = en ? B : 8'b0;

    wire [127:0] rows;
    wire [15:0]  s, c, prod;
    pp_gen8   u_pp   (.a(a_iso), .b(b_iso), .rows(rows));
    csa_tree8 u_tree (.r(rows), .s(s), .c(c));

    // stage 1 register
    reg [15:0] S1, C1;
    reg        v1;
    always @(posedge clk) begin
        S1 <= s;
        C1 <= c;
        v1 <= reset ? 1'b0 : in_valid;
    end

    sklansky_add #(.W(16)) u_cpa (.a(S1), .b(C1), .s(prod));

    // stage 2 register
    always @(posedge clk) begin
        P         <= prod;
        out_valid <= reset ? 1'b0 : v1;
    end
endmodule

// Accumulator
module accum #(parameter IN_W = 16, parameter ACC_W = 20) (
    input                  clk, reset, in_valid,
    input      [IN_W-1:0]  d,
    output reg [ACC_W-1:0] q
);
    wire [ACC_W-1:0] sum;
    sklansky_add #(.W(ACC_W)) u_add
        (.a(q), .b({{(ACC_W-IN_W){1'b0}}, d}), .s(sum));
    always @(posedge clk) begin
        if (reset)         q <= {ACC_W{1'b0}};
        else if (in_valid) q <= sum;
    end
endmodule

// Single-lane MAC
module mac8 (
    input         clk, reset, enable,
    input  [7:0]  A, B,
    output [19:0] Y
);
    wire [15:0] P;
    wire        pv;
    mult8_pipe u_mul (.clk(clk), .reset(reset), .in_valid(enable),
                      .A(A), .B(B), .P(P), .out_valid(pv));
    accum #(.IN_W(16), .ACC_W(20)) u_acc
        (.clk(clk), .reset(reset), .in_valid(pv), .d(P), .q(Y));
endmodule