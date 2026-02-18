// color_mapper.v — Palette LUT: iter_count + offset → RGB24
// 4 built-in palettes stored in block RAM
// Output = palette[sel][(iter_count + offset) & 0xFF]

module color_mapper (
    input  wire        clk,
    input  wire  [7:0] iter_count,
    input  wire  [7:0] palette_offset,
    input  wire  [1:0] palette_sel,
    output reg   [7:0] r,
    output reg   [7:0] g,
    output reg   [7:0] b
);

    // Palette ROM — 4 palettes × 256 entries × 24 bits
    // Stored as single BRAM, addressed by {palette_sel, index}
    reg [23:0] palette_rom [0:1023];  // 4 * 256 = 1024 entries

    wire [7:0] index = iter_count + palette_offset;
    wire [9:0] addr = {palette_sel, index};

    reg [23:0] color;

    // Read palette with 1-cycle latency
    always @(posedge clk) begin
        color <= palette_rom[addr];
        r <= color[23:16];
        g <= color[15:8];
        b <= color[7:0];
    end

    // Initialize palettes — full 8-bit gamma-aware, vivid and saturated
    integer i;
    integer phase, t;
    initial begin
        // Palette 0: Inferno (black → dark red → orange → yellow → white)
        for (i = 0; i < 256; i = i + 1) begin
            if (i == 0)
                palette_rom[i] = 24'h000000;
            else if (i < 64) begin
                // black → dark red
                t = i * 255 / 63;
                palette_rom[i] = {t[7:0], 8'h00, 8'h00};
            end else if (i < 128) begin
                // dark red → hot orange
                t = (i - 64) * 255 / 63;
                palette_rom[i] = {8'hFF, t[7:0], 8'h00};
            end else if (i < 192) begin
                // hot orange → bright yellow-white
                t = (i - 128) * 255 / 63;
                palette_rom[i] = {8'hFF, 8'hFF, t[7:0]};
            end else
                palette_rom[i] = 24'hFFFFFF;
        end

        // Palette 1: Neon Ocean (black → deep blue → electric cyan → seafoam → white)
        for (i = 0; i < 256; i = i + 1) begin
            if (i == 0)
                palette_rom[256 + i] = 24'h000000;
            else if (i < 64) begin
                // black → deep blue
                t = i * 255 / 63;
                palette_rom[256 + i] = {8'h00, 8'h00, t[7:0]};
            end else if (i < 128) begin
                // deep blue → electric cyan
                t = (i - 64) * 255 / 63;
                palette_rom[256 + i] = {8'h00, t[7:0], 8'hFF};
            end else if (i < 192) begin
                // electric cyan → seafoam/white
                t = (i - 128) * 255 / 63;
                palette_rom[256 + i] = {t[7:0], 8'hFF, 8'hFF};
            end else
                palette_rom[256 + i] = 24'hFFFFFF;
        end

        // Palette 2: Rainbow (proper 6-segment HSV, full 0xFF dominant channels)
        for (i = 0; i < 256; i = i + 1) begin
            if (i == 0)
                palette_rom[512 + i] = 24'h000000;
            else begin
                // Map i=1..255 across 6 HSV segments (each ~42.5 indices)
                phase = ((i - 1) * 6) / 255;    // 0..5
                t = ((i - 1) * 6 * 255 / 255) - (phase * 255);  // ramp 0..254 within segment
                if (t > 255) t = 255;
                case (phase)
                    0: palette_rom[512 + i] = {8'hFF, t[7:0], 8'h00};               // red → yellow
                    1: palette_rom[512 + i] = {8'hFF - t[7:0], 8'hFF, 8'h00};       // yellow → green
                    2: palette_rom[512 + i] = {8'h00, 8'hFF, t[7:0]};               // green → cyan
                    3: palette_rom[512 + i] = {8'h00, 8'hFF - t[7:0], 8'hFF};       // cyan → blue
                    4: palette_rom[512 + i] = {t[7:0], 8'h00, 8'hFF};               // blue → magenta
                    default: palette_rom[512 + i] = {8'hFF, 8'h00, 8'hFF - t[7:0]}; // magenta → red
                endcase
            end
        end

        // Palette 3: Synthwave (black → deep purple → hot pink → electric blue → cyan)
        for (i = 0; i < 256; i = i + 1) begin
            if (i == 0)
                palette_rom[768 + i] = 24'h000000;
            else if (i < 64) begin
                // black → deep purple
                t = i * 255 / 63;
                palette_rom[768 + i] = {t[7:0] >> 1, 8'h00, t[7:0]};
            end else if (i < 128) begin
                // deep purple → hot pink
                t = (i - 64) * 255 / 63;
                palette_rom[768 + i] = {8'h80 + (t[7:0] >> 1), t[7:0] >> 2, 8'hFF - (t[7:0] >> 2)};
            end else if (i < 192) begin
                // hot pink → electric blue
                t = (i - 128) * 255 / 63;
                palette_rom[768 + i] = {8'hFF - t[7:0], 8'h40 + (t[7:0] >> 1), 8'hC0 + (t[7:0] >> 2)};
            end else begin
                // electric blue → cyan/white
                t = (i - 192) * 255 / 63;
                palette_rom[768 + i] = {t[7:0] >> 1, 8'hC0 + (t[7:0] >> 2), 8'hFF};
            end
        end
    end

endmodule
