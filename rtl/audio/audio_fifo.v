// audio_fifo.v — Asynchronous FIFO bridging AXI clock (100 MHz) → audio clock (12.5 MHz)
// Stores stereo 16-bit samples (32-bit words: L[15:0], R[31:16])
// Gray-coded pointers for safe clock domain crossing

module audio_fifo (
    // Write side (AXI/system clock domain)
    input  wire        wr_clk,
    input  wire        wr_rst,
    input  wire        wr_en,
    input  wire [31:0] wr_data,      // {right[15:0], left[15:0]}
    output wire        wr_full,
    output wire  [7:0] wr_fill_level,

    // Read side (audio clock domain)
    input  wire        rd_clk,
    input  wire        rd_rst,
    input  wire        rd_en,
    output wire [31:0] rd_data,
    output wire        rd_empty
);

    // FIFO depth: 256 entries (8-bit address)
    localparam DEPTH = 256;
    localparam AWIDTH = 8;

    // Memory
    reg [31:0] mem [0:DEPTH-1];

    // Write pointer (binary and gray)
    reg [AWIDTH:0] wr_ptr_bin, wr_ptr_gray;
    // Read pointer (binary and gray)
    reg [AWIDTH:0] rd_ptr_bin, rd_ptr_gray;

    // Synchronized pointers
    reg [AWIDTH:0] wr_ptr_gray_sync1, wr_ptr_gray_sync2;
    reg [AWIDTH:0] rd_ptr_gray_sync1, rd_ptr_gray_sync2;

    // Binary-to-gray conversion
    function [AWIDTH:0] bin2gray;
        input [AWIDTH:0] bin;
        bin2gray = bin ^ (bin >> 1);
    endfunction

    // Gray-to-binary conversion
    function [AWIDTH:0] gray2bin;
        input [AWIDTH:0] gray;
        integer i;
        begin
            gray2bin[AWIDTH] = gray[AWIDTH];
            for (i = AWIDTH - 1; i >= 0; i = i - 1)
                gray2bin[i] = gray2bin[i+1] ^ gray[i];
        end
    endfunction

    // Write logic
    wire [AWIDTH:0] wr_ptr_next = wr_ptr_bin + 1'b1;
    wire wr_full_internal = (wr_ptr_gray == {~rd_ptr_gray_sync2[AWIDTH:AWIDTH-1],
                                              rd_ptr_gray_sync2[AWIDTH-2:0]});

    assign wr_full = wr_full_internal;

    always @(posedge wr_clk) begin
        if (wr_rst) begin
            wr_ptr_bin <= 0;
            wr_ptr_gray <= 0;
        end else if (wr_en && !wr_full_internal) begin
            mem[wr_ptr_bin[AWIDTH-1:0]] <= wr_data;
            wr_ptr_bin <= wr_ptr_next;
            wr_ptr_gray <= bin2gray(wr_ptr_next);
        end
    end

    // Read logic
    wire [AWIDTH:0] rd_ptr_next = rd_ptr_bin + 1'b1;
    wire rd_empty_internal = (rd_ptr_gray == wr_ptr_gray_sync2);

    assign rd_empty = rd_empty_internal;
    assign rd_data = mem[rd_ptr_bin[AWIDTH-1:0]];

    always @(posedge rd_clk) begin
        if (rd_rst) begin
            rd_ptr_bin <= 0;
            rd_ptr_gray <= 0;
        end else if (rd_en && !rd_empty_internal) begin
            rd_ptr_bin <= rd_ptr_next;
            rd_ptr_gray <= bin2gray(rd_ptr_next);
        end
    end

    // Clock domain crossing: sync write pointer to read domain
    always @(posedge rd_clk) begin
        if (rd_rst) begin
            wr_ptr_gray_sync1 <= 0;
            wr_ptr_gray_sync2 <= 0;
        end else begin
            wr_ptr_gray_sync1 <= wr_ptr_gray;
            wr_ptr_gray_sync2 <= wr_ptr_gray_sync1;
        end
    end

    // Clock domain crossing: sync read pointer to write domain
    always @(posedge wr_clk) begin
        if (wr_rst) begin
            rd_ptr_gray_sync1 <= 0;
            rd_ptr_gray_sync2 <= 0;
        end else begin
            rd_ptr_gray_sync1 <= rd_ptr_gray;
            rd_ptr_gray_sync2 <= rd_ptr_gray_sync1;
        end
    end

    // Fill level (approximate, in write clock domain)
    wire [AWIDTH:0] rd_ptr_bin_approx = gray2bin(rd_ptr_gray_sync2);
    assign wr_fill_level = wr_ptr_bin[AWIDTH-1:0] - rd_ptr_bin_approx[AWIDTH-1:0];

endmodule
