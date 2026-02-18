`timescale 1ns / 1ps
// fixed_mult.v — Q4.28 fixed-point multiply using DSP48E1
// Product of two Q4.28 values: (a * b) >> 28 → Q4.28 result
// Latency: 3 clock cycles (registered A/B inputs + M reg + P reg)

module fixed_mult (
    input  wire        clk,
    input  wire        ce,
    input  wire signed [31:0] a,
    input  wire signed [31:0] b,
    output wire signed [31:0] p
);

    // Full 64-bit product
    reg signed [63:0] product_r1;
    reg signed [63:0] product_r2;

    // Pipeline stage 1: register inputs and multiply
    always @(posedge clk) begin
        if (ce)
            product_r1 <= a * b;
    end

    // Pipeline stage 2: register product
    always @(posedge clk) begin
        if (ce)
            product_r2 <= product_r1;
    end

    // Extract Q4.28 result: shift right by 28, take lower 32 bits
    // Bits [59:28] of the 64-bit product give us the Q4.28 result
    assign p = product_r2[59:28];

endmodule
