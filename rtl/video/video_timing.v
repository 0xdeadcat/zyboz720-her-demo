// video_timing.v — 720p60 CEA-861 timing generator
// Total: 1650 × 750, Active: 1280 × 720
// H: sync=40, bp=220, active=1280, fp=110
// V: sync=5, bp=20, active=720, fp=5
// Pixel clock: 74.25 MHz

module video_timing (
    input  wire        clk_pixel,    // 74.25 MHz
    input  wire        rst,
    output reg  [10:0] pixel_x,      // 0-1279 during active
    output reg   [9:0] pixel_y,      // 0-719 during active
    output reg         hsync,
    output reg         vsync,
    output reg         active,       // High during active video
    output reg         frame_start   // Pulse at start of each frame
);

    // 720p timing parameters
    localparam H_SYNC   = 11'd40;
    localparam H_BP     = 11'd220;
    localparam H_ACTIVE = 11'd1280;
    localparam H_FP     = 11'd110;
    localparam H_TOTAL  = 11'd1650;

    localparam V_SYNC   = 10'd5;
    localparam V_BP     = 10'd20;
    localparam V_ACTIVE = 10'd720;
    localparam V_FP     = 10'd5;
    localparam V_TOTAL  = 10'd750;

    // Counters
    reg [10:0] h_count;
    reg  [9:0] v_count;

    // Derived signals
    wire h_active = (h_count >= H_SYNC + H_BP) &&
                    (h_count < H_SYNC + H_BP + H_ACTIVE);
    wire v_active = (v_count >= V_SYNC + V_BP) &&
                    (v_count < V_SYNC + V_BP + V_ACTIVE);

    always @(posedge clk_pixel) begin
        if (rst) begin
            h_count <= 11'd0;
            v_count <= 10'd0;
            hsync <= 1'b0;
            vsync <= 1'b0;
            active <= 1'b0;
            pixel_x <= 11'd0;
            pixel_y <= 10'd0;
            frame_start <= 1'b0;
        end else begin
            frame_start <= 1'b0;

            // Horizontal counter
            if (h_count == H_TOTAL - 1) begin
                h_count <= 11'd0;
                // Vertical counter
                if (v_count == V_TOTAL - 1) begin
                    v_count <= 10'd0;
                    frame_start <= 1'b1;
                end else begin
                    v_count <= v_count + 1'b1;
                end
            end else begin
                h_count <= h_count + 1'b1;
            end

            // Sync signals (active high for 720p)
            hsync <= (h_count < H_SYNC);
            vsync <= (v_count < V_SYNC);

            // Active video region
            active <= h_active && v_active;

            // Pixel coordinates (0-based within active region)
            if (h_active && v_active) begin
                pixel_x <= h_count - (H_SYNC + H_BP);
                pixel_y <= v_count - (V_SYNC + V_BP);
            end else begin
                pixel_x <= 11'd0;
                pixel_y <= 10'd0;
            end
        end
    end

endmodule
