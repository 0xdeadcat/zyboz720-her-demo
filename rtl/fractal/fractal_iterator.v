`timescale 1ns / 1ps
// fractal_iterator.v — Single-pixel Mandelbrot/Julia iterator
// Q4.28 fixed-point, 3 multiplies per iteration cycle
// Escape radius: |z|^2 > 4.0

module fractal_iterator (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire        mode,         // 0=Mandelbrot, 1=Julia
    input  wire [10:0] pixel_x,
    input  wire  [9:0] pixel_y,
    input  wire signed [31:0] center_re,
    input  wire signed [31:0] center_im,
    input  wire signed [31:0] zoom,       // pixel step size in Q4.28
    input  wire signed [31:0] julia_cr,
    input  wire signed [31:0] julia_ci,
    input  wire  [7:0] max_iter,
    output reg         done,
    output reg   [7:0] iter_count
);

    // Q4.28 constants
    localparam signed [31:0] FOUR_Q428 = 32'h4_0000000; // 4.0 in Q4.28
    // Screen center offsets: 1280/2 = 640, 720/2 = 360
    localparam [10:0] HALF_W = 11'd640;
    localparam  [9:0] HALF_H = 10'd360;

    // State machine
    localparam S_IDLE    = 3'd0;
    localparam S_COORD   = 3'd1;  // Pipeline coordinate multiply
    localparam S_SETUP   = 3'd2;
    localparam S_MULT1   = 3'd3;  // Compute z_re^2, z_im^2, z_re*z_im
    localparam S_MULT2   = 3'd4;  // Wait for multiply pipeline
    localparam S_MULT3   = 3'd5;  // Wait for multiply pipeline
    localparam S_UPDATE  = 3'd6;  // Update z, check escape
    localparam S_DONE    = 3'd7;

    reg [2:0] state;

    // Iterator state
    reg signed [31:0] z_re, z_im;
    reg signed [31:0] c_re, c_im;
    reg [7:0] iter;

    // Multiplier interface
    reg         mult_ce;
    reg  signed [31:0] mult_a, mult_b;
    wire signed [31:0] mult_p;

    // We time-share one multiplier across 3 products
    // Using a small state counter within the multiply phase
    reg signed [31:0] zr_sq, zi_sq, zr_zi;

    // Pipeline counters for multiply latency (3 cycles)
    reg [2:0] mult_wait;

    // Multiplier instance
    fixed_mult u_mult (
        .clk(clk),
        .ce(mult_ce),
        .a(mult_a),
        .b(mult_b),
        .p(mult_p)
    );

    // Coordinate computation — pipelined for DSP48 timing
    wire signed [11:0] px_offset = {1'b0, pixel_x} - {1'b0, HALF_W};
    wire signed [10:0] py_offset = {1'b0, pixel_y} - {1'b0, HALF_H};

    // Register multiply inputs to use DSP48 input registers (AREG/BREG)
    reg signed [11:0] px_offset_r;
    reg signed [10:0] py_offset_r;
    reg signed [31:0] zoom_r;

    // Registered coordinate multiply results (uses DSP48 PREG)
    reg signed [31:0] dx_r, dy_r;

    always @(posedge clk) begin
        // Stage 1: register inputs (maps to DSP48 AREG/BREG)
        px_offset_r <= px_offset;
        py_offset_r <= py_offset;
        zoom_r      <= zoom;
        // Stage 2: multiply + register output (maps to DSP48 MREG+PREG)
        dx_r <= (px_offset_r * zoom_r);
        dy_r <= (py_offset_r * zoom_r);
    end

    // Escape check — overflow-safe
    // Squares are always non-negative in exact math. If sign bit is set,
    // the value overflowed Q4.28 signed range (>= 8.0) → definitely escaped.
    // Use 33-bit unsigned addition for sum to catch 4.0+4.0=8.0 overflow.
    wire zr_ovf = zr_sq[31];
    wire zi_ovf = zi_sq[31];
    wire [32:0] mag_sq = {1'b0, zr_sq} + {1'b0, zi_sq};
    wire escaped = zr_ovf || zi_ovf || (mag_sq >= {1'b0, FOUR_Q428});

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            done <= 1'b0;
            iter_count <= 8'd0;
            mult_ce <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    // done stays high (sticky) until next start
                    if (start) begin
                        done <= 1'b0;
                        state <= S_COORD;
                        iter <= 8'd0;
                        mult_ce <= 1'b1;
                    end
                end

                // Wait for pipelined coordinate multiply (2 cycles in DSP48)
                S_COORD: begin
                    state <= S_SETUP;
                end

                // Coordinate setup using pipelined dx_r/dy_r
                S_SETUP: begin
                    if (mode == 1'b0) begin
                        // Mandelbrot: c = pixel coordinate, z starts at 0
                        c_re <= center_re + dx_r;
                        c_im <= center_im - dy_r;
                        z_re <= 32'd0;
                        z_im <= 32'd0;
                    end else begin
                        // Julia: z = pixel coordinate, c = julia parameter
                        z_re <= center_re + dx_r;
                        z_im <= center_im - dy_r;
                        c_re <= julia_cr;
                        c_im <= julia_ci;
                    end

                    zr_sq <= 32'd0;
                    zi_sq <= 32'd0;
                    mult_wait <= 3'd0;
                    state <= S_MULT1;
                end

                // Iteration multiply sequence (fixed_mult = 2-stage pipe):
                // Input NBA at edge T → mult_p valid at start of T+3
                //
                // Edge T   (S_MULT1):    present z_re*z_re inputs
                // Edge T+1 (wait=0):     present z_im*z_im inputs
                // Edge T+2 (wait=1):     present z_re*z_im inputs
                // Edge T+3 (wait=2):     capture zr_sq (z_re^2 result ready)
                // Edge T+4 (wait=3):     capture zi_sq (z_im^2 result ready)
                // Edge T+5 (S_MULT3):    capture zr_zi (z_re*z_im result ready)
                // Edge T+6 (S_UPDATE):   compute new z from captured products

                S_MULT1: begin
                    mult_a <= z_re;
                    mult_b <= z_re;
                    mult_wait <= 3'd0;
                    state <= S_MULT2;
                end

                S_MULT2: begin
                    mult_wait <= mult_wait + 1'b1;
                    if (mult_wait == 3'd0) begin
                        // Present z_im * z_im
                        mult_a <= z_im;
                        mult_b <= z_im;
                    end
                    if (mult_wait == 3'd1) begin
                        // Present z_re * z_im (no capture yet — result not ready)
                        mult_a <= z_re;
                        mult_b <= z_im;
                    end
                    if (mult_wait == 3'd2) begin
                        // z_re^2 result now valid on mult_p
                        zr_sq <= mult_p;
                    end
                    if (mult_wait == 3'd3) begin
                        // z_im^2 result now valid on mult_p
                        zi_sq <= mult_p;
                        state <= S_MULT3;
                    end
                end

                S_MULT3: begin
                    // z_re * z_im result now valid on mult_p
                    zr_zi <= mult_p;
                    state <= S_UPDATE;
                end

                S_UPDATE: begin
                    // z_new_re = z_re^2 - z_im^2 + c_re
                    // z_new_im = 2 * z_re * z_im + c_im
                    z_re <= zr_sq - zi_sq + c_re;
                    z_im <= (zr_zi <<< 1) + c_im;  // 2*zr_zi via shift

                    iter <= iter + 1'b1;

                    if (escaped || (iter >= max_iter)) begin
                        state <= S_DONE;
                        iter_count <= escaped ? iter : 8'd0;
                        done <= 1'b1;
                        mult_ce <= 1'b0;
                    end else begin
                        state <= S_MULT1;
                    end
                end

                S_DONE: begin
                    // done stays high (sticky) — cleared by next start
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
