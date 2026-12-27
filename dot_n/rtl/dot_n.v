// ============================================================
// Parameterized dot-product engine (compile with mac.v)
//   Y <= Y + sum(A[i]*B[i]),  i = 0 .. LANES-1, unsigned 8-bit
//   Lane i uses A[8*i+7:8*i] and B[8*i+7:8*i]
//   Stages: 2 (multiplier) + clog2(LANES) (adder tree) + 1 (accumulate)
//   A,B sampled at edge k -> Y updated at edge k+2+clog2(LANES)
//   Throughput: LANES MACs per clock
//   Requires LANES >= 1 and ACC_W >= 16+clog2(LANES)
// ============================================================
`timescale 1ns/1ps

module dot_n #(
    parameter LANES = 4,
    parameter ACC_W = 24
) (
    input                  clk, reset, enable,
    input  [8*LANES-1:0]   A, B,
    output [ACC_W-1:0]     Y
);
    localparam LV     = $clog2(LANES);   // adder-tree levels
    localparam SW     = 16 + LV;         // tree sum width
    localparam LEAVES = 1 << LV;

    // heap-numbered tree: node 1 is the root, leaves start at LEAVES
    wire [SW-1:0]     node [1:2*LEAVES-1];
    wire [LANES-1:0]  pv;
    wire [LV:0]       valid;             // valid bit per tree level

    genvar i, l, n;
    generate
        for (i = 0; i < LEAVES; i = i + 1) begin : LEAF
            if (i < LANES) begin : LANE
                wire [15:0] P;
                mult8_pipe u_mul (.clk(clk), .reset(reset), .in_valid(enable),
                                  .A(A[8*i +: 8]), .B(B[8*i +: 8]),
                                  .P(P), .out_valid(pv[i]));
                assign node[LEAVES+i] = P;
            end else begin : PAD
                assign node[LEAVES+i] = {SW{1'b0}};
            end
        end

        assign valid[0] = pv[0];         // all lanes share enable

        for (l = 1; l <= LV; l = l + 1) begin : LEVEL
            reg v;
            always @(posedge clk) v <= reset ? 1'b0 : valid[l-1];
            assign valid[l] = v;

            for (n = (LEAVES >> l); n < (LEAVES >> (l-1)); n = n + 1) begin : ADD
                wire [SW-1:0] s;
                reg  [SW-1:0] r;
                sklansky_add #(.W(SW)) u_add (.a(node[2*n]), .b(node[2*n+1]), .s(s));
                always @(posedge clk) r <= s;
                assign node[n] = r;
            end
        end
    endgenerate

    accum #(.IN_W(SW), .ACC_W(ACC_W)) u_acc
        (.clk(clk), .reset(reset), .in_valid(valid[LV]), .d(node[1]), .q(Y));
endmodule