// ============================================================
// 4-lane dot-product engine:  Y <= Y + sum(Ai*Bi), i = 0..3
//   Lane i uses A[8*i+7:8*i], B[8*i+7:8*i]
//   Stages 1-2: four mult8_pipe   Stage 3: adder tree
//   Stage 4: accumulate
// A,B sampled at edge k -> Y updated at edge k+3.  4 MACs/clock.
// Compile together with mac.v
// ============================================================
`timescale 1ns/1ps

module dot4 #(parameter ACC_W = 24) (
    input              clk, reset, enable,
    input  [31:0]      A, B,
    output [ACC_W-1:0] Y
);
    wire [15:0] P [0:3];
    wire [3:0]  pv;
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : LANE
            mult8_pipe u_mul (.clk(clk), .reset(reset), .in_valid(enable),
                              .A(A[8*i +: 8]), .B(B[8*i +: 8]),
                              .P(P[i]), .out_valid(pv[i]));
        end
    endgenerate

    // 4 -> 2 by carry-save, then one carry-propagate adder (18 bits: max 260100)
    wire [17:0] s0, k0, s1, k1, total;
    csa3 #(.W(18)) u0 (.a({2'b0, P[0]}), .b({2'b0, P[1]}), .c({2'b0, P[2]}),
                       .s(s0), .cy(k0));
    csa3 #(.W(18)) u1 (.a(s0), .b(k0), .c({2'b0, P[3]}), .s(s1), .cy(k1));
    sklansky_add #(.W(18)) u_cpa (.a(s1), .b(k1), .s(total));

    // stage 3 register (lanes share enable, so pv[0] represents all four)
    reg [17:0] T;
    reg        tv;
    always @(posedge clk) begin
        T  <= total;
        tv <= reset ? 1'b0 : pv[0];
    end

    accum #(.IN_W(18), .ACC_W(ACC_W)) u_acc
        (.clk(clk), .reset(reset), .in_valid(tv), .d(T), .q(Y));
endmodule