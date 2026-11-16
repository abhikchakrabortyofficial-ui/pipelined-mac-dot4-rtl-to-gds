
// 8-bit Multiply-Accumulate (MAC) unit
// Synthesizable RTL
`timescale 1ns/1ps
module mac8 (
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire [7:0]  A,
    input  wire [7:0]  B,
    output reg  [19:0] Y
);

    // 8-bit x 8-bit multiplication produces 16 bits
    wire [15:0] product;

    // Combinational multiplication
    assign product = A * B;

    // Synchronous, positive-edge-triggered accumulator
    always @(posedge clk) begin

        if (reset)
            Y <= 20'd0;

        else if (enable)
            Y <= Y + {4'b0000, product};

        // If reset=0 and enable=0, Y retains its previous value.

    end

endmodule
