// tb_fractal_iterator.v — Testbench for fractal iterator math verification
// Tests known Mandelbrot/Julia points and verifies escape behavior

`timescale 1ns / 1ps

module tb_fractal_iterator;

    reg         clk;
    reg         rst;
    reg         start;
    reg         mode;
    reg  [10:0] pixel_x;
    reg   [9:0] pixel_y;
    reg  signed [31:0] center_re;
    reg  signed [31:0] center_im;
    reg  signed [31:0] zoom;
    reg  signed [31:0] julia_cr;
    reg  signed [31:0] julia_ci;
    reg   [7:0] max_iter;

    wire        done;
    wire  [7:0] iter_count;

    // Q4.28 helper function
    function signed [31:0] float_to_q428;
        input real f;
        begin
            float_to_q428 = $rtoi(f * (1 << 28));
        end
    endfunction

    // DUT
    fractal_iterator uut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .mode(mode),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .center_re(center_re),
        .center_im(center_im),
        .zoom(zoom),
        .julia_cr(julia_cr),
        .julia_ci(julia_ci),
        .max_iter(max_iter),
        .done(done),
        .iter_count(iter_count)
    );

    // Clock generation: 100 MHz
    initial clk = 0;
    always #5 clk = ~clk;

    // Test control
    integer test_num;
    integer errors;

    task run_pixel;
        input [10:0] px;
        input  [9:0] py;
        input  [7:0] expected_min;  // Minimum expected iteration count
        input  [7:0] expected_max;  // Maximum expected iteration count
        input [8*32-1:0] desc;
        begin
            @(posedge clk);
            pixel_x <= px;
            pixel_y <= py;
            start <= 1'b1;
            @(posedge clk);
            start <= 1'b0;

            // Wait for done
            @(posedge done);
            @(posedge clk);

            $display("Test %0d: %0s — pixel(%0d,%0d) → iter=%0d (expected %0d-%0d) %s",
                test_num, desc, px, py, iter_count,
                expected_min, expected_max,
                (iter_count >= expected_min && iter_count <= expected_max) ? "PASS" : "FAIL");

            if (iter_count < expected_min || iter_count > expected_max) begin
                errors = errors + 1;
            end
            test_num = test_num + 1;

            // Small gap between tests
            repeat(5) @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("tb_fractal_iterator.vcd");
        $dumpvars(0, tb_fractal_iterator);

        // Initialize
        rst = 1;
        start = 0;
        mode = 0;
        pixel_x = 0;
        pixel_y = 0;
        center_re = 0;
        center_im = 0;
        zoom = 0;
        julia_cr = 0;
        julia_ci = 0;
        max_iter = 64;
        test_num = 0;
        errors = 0;

        repeat(20) @(posedge clk);
        rst = 0;
        repeat(5) @(posedge clk);

        $display("========================================");
        $display("Fractal Iterator Testbench");
        $display("========================================");

        // ================================================================
        // Test Group 1: Mandelbrot set — known inside points
        // Center at origin, zoom showing -2 to +2 range
        // ================================================================
        $display("\n--- Mandelbrot Mode Tests ---");
        mode = 0;
        center_re = float_to_q428(0.0);   // Center at origin
        center_im = float_to_q428(0.0);
        // zoom = pixel step size. For range -2 to +2 across 1280 pixels:
        // step = 4.0/1280 ≈ 0.003125
        zoom = float_to_q428(0.003125);

        // Pixel (640, 360) = center (0,0) → should be in set (iter = 0 means max_iter reached)
        run_pixel(640, 360, 0, 0, "origin (0,0) - in set");

        // Pixel (320, 360) ≈ (-1, 0) → period-2 cycle, in set
        run_pixel(320, 360, 0, 0, "(-1,0) - in set");

        // ================================================================
        // Test Group 2: Mandelbrot set — known outside points
        // ================================================================
        // Pixel (0, 360) ≈ (-2, 0) → barely in set, high iteration
        // Pixel at far right (1279, 360) ≈ (+2, 0) → escapes quickly
        run_pixel(1279, 360, 1, 10, "(+2,0) - escapes fast");

        // Pixel at top-left corner ≈ (-2, -1.125) → escapes
        run_pixel(0, 0, 1, 20, "(-2,-1.125) - escapes");

        // ================================================================
        // Test Group 3: Julia set mode
        // ================================================================
        $display("\n--- Julia Mode Tests ---");
        mode = 1;
        center_re = float_to_q428(0.0);
        center_im = float_to_q428(0.0);
        zoom = float_to_q428(0.003125);
        julia_cr = float_to_q428(-0.7);
        julia_ci = float_to_q428(0.27015);

        // Center pixel for Julia set with c = -0.7 + 0.27015i
        run_pixel(640, 360, 0, 64, "Julia center z=0");

        // Far corner — should escape
        run_pixel(1279, 0, 1, 30, "Julia far corner");

        // ================================================================
        // Test Group 4: Different zoom levels
        // ================================================================
        $display("\n--- Zoom Level Tests ---");
        mode = 0;
        center_re = float_to_q428(-0.743643);  // Seahorse valley
        center_im = float_to_q428(0.131825);
        zoom = float_to_q428(0.0001);           // Zoomed in
        max_iter = 128;

        run_pixel(640, 360, 10, 128, "Seahorse valley zoomed");

        // ================================================================
        // Results
        // ================================================================
        $display("\n========================================");
        $display("Tests complete: %0d tests, %0d errors", test_num, errors);
        $display("========================================");

        if (errors > 0)
            $display("*** SOME TESTS FAILED ***");
        else
            $display("*** ALL TESTS PASSED ***");

        #100;
        $finish;
    end

    // Timeout watchdog
    initial begin
        #1000000;  // 1 ms simulation time
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
