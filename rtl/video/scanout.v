// scanout.v — Reads iteration count framebuffer from DDR3, feeds color_mapper
// Uses AXI HP port for memory reads, line-buffered in BRAM for smooth scanout
// Double-buffered: reads from whichever buffer is NOT being written
//
// Line buffer uses true dual-port BRAM (64-bit wide):
//   Write port (clk_sys): 64-bit, matches AXI HP data width
//   Read port (clk_pixel): 64-bit, byte extracted with small mux
// This avoids the 1280:1 distributed RAM mux that killed timing.

module scanout (
    input  wire        clk_pixel,    // 74.25 MHz pixel clock domain
    input  wire        clk_sys,      // 100 MHz AXI clock domain
    input  wire        rst,

    // Video timing inputs (pixel clock domain)
    input  wire [10:0] pixel_x,
    input  wire  [9:0] pixel_y,
    input  wire        active,
    input  wire        frame_start,

    // Framebuffer configuration (clk_sys domain, quasi-static)
    input  wire [31:0] fb_base,      // Active display framebuffer base
    input  wire  [7:0] palette_offset,
    input  wire  [1:0] palette_sel,

    // RGB output (pixel clock domain)
    output wire  [7:0] r,
    output wire  [7:0] g,
    output wire  [7:0] b,

    // AXI HP read interface (clk_sys domain)
    output reg         m_axi_arvalid,
    input  wire        m_axi_arready,
    output reg  [31:0] m_axi_araddr,
    output reg   [7:0] m_axi_arlen,
    output wire  [2:0] m_axi_arsize,
    output wire  [1:0] m_axi_arburst,

    input  wire        m_axi_rvalid,
    output wire        m_axi_rready,
    input  wire [63:0] m_axi_rdata,
    input  wire        m_axi_rlast
);

    assign m_axi_arsize  = 3'b011;   // 8 bytes per beat
    assign m_axi_arburst = 2'b01;    // INCR burst
    assign m_axi_rready  = 1'b1;     // Always accept read data

    // ====================================================================
    // Line buffer BRAM — true dual-port, 64-bit wide
    // {buf_sel[0], word_addr[7:0]} → 512 entries
    // Two line buffers × 160 words (1280 bytes / 8) = 320 entries used
    // Write port: clk_sys, 64-bit (one AXI beat = one BRAM write)
    // Read port:  clk_pixel, 64-bit (extract byte with 8:1 mux)
    // ====================================================================
    (* ram_style = "block" *) reg [63:0] line_bram [0:511];

    // --- Write port (clk_sys domain) ---
    reg        bram_we;
    reg  [8:0] bram_waddr;
    reg [63:0] bram_wdata;

    always @(posedge clk_sys) begin
        if (bram_we)
            line_bram[bram_waddr] <= bram_wdata;
    end

    // --- Read port (clk_pixel domain) ---
    // CDC for read_buf_sel: single bit, changes once per line
    reg read_buf_sel_sys;
    reg read_buf_sel_px1, read_buf_sel_px;
    always @(posedge clk_pixel) begin
        read_buf_sel_px1 <= read_buf_sel_sys;
        read_buf_sel_px  <= read_buf_sel_px1;
    end

    wire [8:0] bram_raddr = {read_buf_sel_px, pixel_x[10:3]};
    reg [63:0] bram_rdata;

    always @(posedge clk_pixel) begin
        bram_rdata <= line_bram[bram_raddr];
    end

    // Delay byte select to match BRAM 1-cycle read latency
    reg [2:0] byte_sel_d;
    always @(posedge clk_pixel) begin
        byte_sel_d <= pixel_x[2:0];
    end

    // Extract byte from 64-bit word (tiny 8:1 mux, not 1280:1)
    reg [7:0] iter_count;
    always @(*) begin
        case (byte_sel_d)
            3'd0: iter_count = bram_rdata[7:0];
            3'd1: iter_count = bram_rdata[15:8];
            3'd2: iter_count = bram_rdata[23:16];
            3'd3: iter_count = bram_rdata[31:24];
            3'd4: iter_count = bram_rdata[39:32];
            3'd5: iter_count = bram_rdata[47:40];
            3'd6: iter_count = bram_rdata[55:48];
            3'd7: iter_count = bram_rdata[63:56];
        endcase
    end

    // Delay active to match BRAM read pipeline (1 cycle)
    reg active_d;
    always @(posedge clk_pixel) begin
        active_d <= active;
    end

    // ====================================================================
    // CDC for palette config (clk_sys → clk_pixel, quasi-static)
    // ====================================================================
    reg [7:0] pal_offset_px1, pal_offset_px;
    reg [1:0] pal_sel_px1, pal_sel_px;
    always @(posedge clk_pixel) begin
        pal_offset_px1 <= palette_offset;
        pal_offset_px  <= pal_offset_px1;
        pal_sel_px1    <= palette_sel;
        pal_sel_px     <= pal_sel_px1;
    end

    // ====================================================================
    // Color mapper (clk_pixel domain) — palette BRAM, 2-cycle latency
    // ====================================================================
    color_mapper u_color_mapper (
        .clk(clk_pixel),
        .iter_count(active_d ? iter_count : 8'd0),
        .palette_offset(pal_offset_px),
        .palette_sel(pal_sel_px),
        .r(r),
        .g(g),
        .b(b)
    );

    // ====================================================================
    // AXI fetch state machine (clk_sys domain)
    // ====================================================================
    localparam FS_IDLE  = 2'd0;
    localparam FS_FETCH = 2'd1;
    localparam FS_BURST = 2'd2;

    reg [1:0]  fetch_state;
    reg [10:0] fetch_col;
    reg  [9:0] fetch_line;
    reg  [9:0] last_fetched_line;
    reg        write_buf_sel;
    reg [31:0] line_base_addr;
    reg [31:0] fb_base_latched;  // Latched at frame start to prevent mid-scan tearing

    // CDC: pixel_y and frame_start from clk_pixel → clk_sys
    reg [9:0] pixel_y_sync1, pixel_y_sync2;
    reg       frame_start_sync1, frame_start_sync2;

    always @(posedge clk_sys) begin
        pixel_y_sync1 <= pixel_y;
        pixel_y_sync2 <= pixel_y_sync1;
        frame_start_sync1 <= frame_start;
        frame_start_sync2 <= frame_start_sync1;
    end

    always @(posedge clk_sys) begin
        if (rst) begin
            fetch_state <= FS_IDLE;
            m_axi_arvalid <= 1'b0;
            fetch_col <= 11'd0;
            fetch_line <= 10'd0;
            last_fetched_line <= 10'h3FF;
            write_buf_sel <= 1'b0;
            read_buf_sel_sys <= 1'b0;
            bram_we <= 1'b0;
            line_base_addr <= 32'd0;
            fb_base_latched <= 32'd0;
        end else begin
            bram_we <= 1'b0;  // default: no write

            case (fetch_state)
                FS_IDLE: begin
                    if (frame_start_sync2) begin
                        fetch_line <= 10'd0;
                        last_fetched_line <= 10'h3FF;
                        fb_base_latched <= fb_base;  // Latch once per frame
                    end

                    // Start fetching next line when video is approaching it
                    if (pixel_y_sync2 != last_fetched_line &&
                        pixel_y_sync2 < 10'd720) begin
                        fetch_line <= pixel_y_sync2;
                        fetch_col <= 11'd0;
                        write_buf_sel <= ~read_buf_sel_sys;
                        // line * 1280 = line * 1024 + line * 256
                        line_base_addr <= fb_base_latched
                                        + {12'd0, pixel_y_sync2, 10'd0}
                                        + {14'd0, pixel_y_sync2, 8'd0};
                        fetch_state <= FS_FETCH;
                    end
                end

                FS_FETCH: begin
                    // Issue AXI read burst: 20 beats × 8 bytes = 160 bytes per burst
                    // Need 8 bursts for 1280 bytes per line
                    m_axi_arvalid <= 1'b1;
                    m_axi_araddr <= line_base_addr + {21'd0, fetch_col};
                    m_axi_arlen <= 8'd19;  // 20 beats

                    if (m_axi_arready && m_axi_arvalid) begin
                        m_axi_arvalid <= 1'b0;
                        fetch_state <= FS_BURST;
                    end
                end

                FS_BURST: begin
                    if (m_axi_rvalid) begin
                        // Write entire 64-bit AXI beat to BRAM in one cycle
                        bram_we    <= 1'b1;
                        bram_waddr <= {write_buf_sel, fetch_col[10:3]};
                        bram_wdata <= m_axi_rdata;
                        fetch_col  <= fetch_col + 11'd8;

                        if (m_axi_rlast) begin
                            if (fetch_col + 11'd8 >= 11'd1280) begin
                                // Line complete — swap buffers
                                last_fetched_line <= fetch_line;
                                read_buf_sel_sys <= write_buf_sel;
                                fetch_state <= FS_IDLE;
                            end else begin
                                // More bursts needed
                                fetch_state <= FS_FETCH;
                            end
                        end
                    end
                end

                default: fetch_state <= FS_IDLE;
            endcase
        end
    end

endmodule
