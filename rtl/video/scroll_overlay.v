// scroll_overlay.v — Demoscene horizontal scrolltext overlay
// Classic 8×8 bitmap font rendered at 2× scale (16×16 per character)
// Scroll band at bottom of active area (y = 692..707)
// Background: darken fractal behind text for contrast
// Text: bright white (0xFF, 0xFF, 0xFF)
// Purely combinational overlay — no added pipeline latency

module scroll_overlay (
    input  wire        clk_pixel,
    input  wire        rst,
    input  wire [10:0] pixel_x,
    input  wire  [9:0] pixel_y,
    input  wire        frame_start,
    input  wire  [7:0] vid_r,
    input  wire  [7:0] vid_g,
    input  wire  [7:0] vid_b,
    output reg   [7:0] out_r,
    output reg   [7:0] out_g,
    output reg   [7:0] out_b
);

    // ================================================================
    // Scroll text — ASCII 32-95 supported (space through underscore)
    // ================================================================
    // "HER 10" BY ESTRAYK ^ PARADOX  ***  CODE: _SICK^0XDEADBEEF  ***  ZYBO Z7-20 FPGA  ***  GREETZ TO ALL SCENERS  ***
    localparam MSG_LEN = 109;
    reg [6:0] scroll_msg [0:MSG_LEN-1];

    initial begin
        //  "HER 10" BY ESTRAYK ^ PARADOX  ***  CODE: _SICK^0XDEADBEEF  ***  ZYBO Z7-20 FPGA  ***  GREETZ TO ALL SCENERS  ***
        scroll_msg[  0] = 7'h22; // "
        scroll_msg[  1] = 7'h48; // H
        scroll_msg[  2] = 7'h45; // E
        scroll_msg[  3] = 7'h52; // R
        scroll_msg[  4] = 7'h20; // (space)
        scroll_msg[  5] = 7'h31; // 1
        scroll_msg[  6] = 7'h30; // 0
        scroll_msg[  7] = 7'h22; // "
        scroll_msg[  8] = 7'h20; // (space)
        scroll_msg[  9] = 7'h42; // B
        scroll_msg[ 10] = 7'h59; // Y
        scroll_msg[ 11] = 7'h20; // (space)
        scroll_msg[ 12] = 7'h45; // E
        scroll_msg[ 13] = 7'h53; // S
        scroll_msg[ 14] = 7'h54; // T
        scroll_msg[ 15] = 7'h52; // R
        scroll_msg[ 16] = 7'h41; // A
        scroll_msg[ 17] = 7'h59; // Y
        scroll_msg[ 18] = 7'h4B; // K
        scroll_msg[ 19] = 7'h20; // (space)
        scroll_msg[ 20] = 7'h5E; // ^
        scroll_msg[ 21] = 7'h20; // (space)
        scroll_msg[ 22] = 7'h50; // P
        scroll_msg[ 23] = 7'h41; // A
        scroll_msg[ 24] = 7'h52; // R
        scroll_msg[ 25] = 7'h41; // A
        scroll_msg[ 26] = 7'h44; // D
        scroll_msg[ 27] = 7'h4F; // O
        scroll_msg[ 28] = 7'h58; // X
        scroll_msg[ 29] = 7'h20; // (space)
        scroll_msg[ 30] = 7'h20; // (space)
        scroll_msg[ 31] = 7'h2A; // *
        scroll_msg[ 32] = 7'h2A; // *
        scroll_msg[ 33] = 7'h2A; // *
        scroll_msg[ 34] = 7'h20; // (space)
        scroll_msg[ 35] = 7'h20; // (space)
        scroll_msg[ 36] = 7'h43; // C
        scroll_msg[ 37] = 7'h4F; // O
        scroll_msg[ 38] = 7'h44; // D
        scroll_msg[ 39] = 7'h45; // E
        scroll_msg[ 40] = 7'h3A; // :
        scroll_msg[ 41] = 7'h20; // (space)
        scroll_msg[ 42] = 7'h5F; // _
        scroll_msg[ 43] = 7'h53; // S
        scroll_msg[ 44] = 7'h49; // I
        scroll_msg[ 45] = 7'h43; // C
        scroll_msg[ 46] = 7'h4B; // K
        scroll_msg[ 47] = 7'h5E; // ^
        scroll_msg[ 48] = 7'h30; // 0
        scroll_msg[ 49] = 7'h58; // X
        scroll_msg[ 50] = 7'h44; // D
        scroll_msg[ 51] = 7'h45; // E
        scroll_msg[ 52] = 7'h41; // A
        scroll_msg[ 53] = 7'h44; // D
        scroll_msg[ 54] = 7'h42; // B
        scroll_msg[ 55] = 7'h45; // E
        scroll_msg[ 56] = 7'h45; // E
        scroll_msg[ 57] = 7'h46; // F
        scroll_msg[ 58] = 7'h20; // (space)
        scroll_msg[ 59] = 7'h20; // (space)
        scroll_msg[ 60] = 7'h2A; // *
        scroll_msg[ 61] = 7'h2A; // *
        scroll_msg[ 62] = 7'h2A; // *
        scroll_msg[ 63] = 7'h20; // (space)
        scroll_msg[ 64] = 7'h20; // (space)
        scroll_msg[ 65] = 7'h5A; // Z
        scroll_msg[ 66] = 7'h59; // Y
        scroll_msg[ 67] = 7'h42; // B
        scroll_msg[ 68] = 7'h4F; // O
        scroll_msg[ 69] = 7'h20; // (space)
        scroll_msg[ 70] = 7'h5A; // Z
        scroll_msg[ 71] = 7'h37; // 7
        scroll_msg[ 72] = 7'h2D; // -
        scroll_msg[ 73] = 7'h32; // 2
        scroll_msg[ 74] = 7'h30; // 0
        scroll_msg[ 75] = 7'h20; // (space)
        scroll_msg[ 76] = 7'h46; // F
        scroll_msg[ 77] = 7'h50; // P
        scroll_msg[ 78] = 7'h47; // G
        scroll_msg[ 79] = 7'h41; // A
        scroll_msg[ 80] = 7'h20; // (space)
        scroll_msg[ 81] = 7'h20; // (space)
        scroll_msg[ 82] = 7'h2A; // *
        scroll_msg[ 83] = 7'h2A; // *
        scroll_msg[ 84] = 7'h2A; // *
        scroll_msg[ 85] = 7'h20; // (space)
        scroll_msg[ 86] = 7'h20; // (space)
        scroll_msg[ 87] = 7'h47; // G
        scroll_msg[ 88] = 7'h52; // R
        scroll_msg[ 89] = 7'h45; // E
        scroll_msg[ 90] = 7'h45; // E
        scroll_msg[ 91] = 7'h54; // T
        scroll_msg[ 92] = 7'h5A; // Z
        scroll_msg[ 93] = 7'h20; // (space)
        scroll_msg[ 94] = 7'h54; // T
        scroll_msg[ 95] = 7'h4F; // O
        scroll_msg[ 96] = 7'h20; // (space)
        scroll_msg[ 97] = 7'h41; // A
        scroll_msg[ 98] = 7'h4C; // L
        scroll_msg[ 99] = 7'h4C; // L
        scroll_msg[100] = 7'h20; // (space)
        scroll_msg[101] = 7'h53; // S
        scroll_msg[102] = 7'h43; // C
        scroll_msg[103] = 7'h45; // E
        scroll_msg[104] = 7'h4E; // N
        scroll_msg[105] = 7'h45; // E
        scroll_msg[106] = 7'h52; // R
        scroll_msg[107] = 7'h53; // S
        scroll_msg[108] = 7'h20; // (space)
    end

    // ================================================================
    // 8×8 bitmap font ROM — ASCII 32 ('space') through 95 ('_')
    // 64 characters × 8 rows = 512 entries, each 8 bits wide
    // Row 0 is top, bit 7 is leftmost pixel
    // ================================================================
    reg [7:0] font_rom [0:511];

    initial begin : font_init
        integer c;
        // Clear all
        for (c = 0; c < 512; c = c + 1)
            font_rom[c] = 8'h00;

        // Space (32)
        // all zeros — already cleared

        // ! (33)
        font_rom[8 +0]=8'h18; font_rom[8 +1]=8'h18; font_rom[8 +2]=8'h18;
        font_rom[8 +3]=8'h18; font_rom[8 +4]=8'h18; font_rom[8 +5]=8'h00;
        font_rom[8 +6]=8'h18; font_rom[8 +7]=8'h00;

        // " (34)
        font_rom[16+0]=8'h6C; font_rom[16+1]=8'h6C; font_rom[16+2]=8'h24;
        font_rom[16+3]=8'h00; font_rom[16+4]=8'h00; font_rom[16+5]=8'h00;
        font_rom[16+6]=8'h00; font_rom[16+7]=8'h00;

        // # (35)
        font_rom[24+0]=8'h24; font_rom[24+1]=8'h7E; font_rom[24+2]=8'h24;
        font_rom[24+3]=8'h24; font_rom[24+4]=8'h7E; font_rom[24+5]=8'h24;
        font_rom[24+6]=8'h00; font_rom[24+7]=8'h00;

        // $ (36)
        font_rom[32+0]=8'h08; font_rom[32+1]=8'h3E; font_rom[32+2]=8'h48;
        font_rom[32+3]=8'h3C; font_rom[32+4]=8'h12; font_rom[32+5]=8'h7C;
        font_rom[32+6]=8'h10; font_rom[32+7]=8'h00;

        // % (37)
        font_rom[40+0]=8'h62; font_rom[40+1]=8'h64; font_rom[40+2]=8'h08;
        font_rom[40+3]=8'h10; font_rom[40+4]=8'h26; font_rom[40+5]=8'h46;
        font_rom[40+6]=8'h00; font_rom[40+7]=8'h00;

        // & (38)
        font_rom[48+0]=8'h30; font_rom[48+1]=8'h48; font_rom[48+2]=8'h30;
        font_rom[48+3]=8'h56; font_rom[48+4]=8'h48; font_rom[48+5]=8'h34;
        font_rom[48+6]=8'h00; font_rom[48+7]=8'h00;

        // ' (39)
        font_rom[56+0]=8'h18; font_rom[56+1]=8'h18; font_rom[56+2]=8'h08;
        font_rom[56+3]=8'h00; font_rom[56+4]=8'h00; font_rom[56+5]=8'h00;
        font_rom[56+6]=8'h00; font_rom[56+7]=8'h00;

        // ( (40)
        font_rom[64+0]=8'h0C; font_rom[64+1]=8'h18; font_rom[64+2]=8'h30;
        font_rom[64+3]=8'h30; font_rom[64+4]=8'h30; font_rom[64+5]=8'h18;
        font_rom[64+6]=8'h0C; font_rom[64+7]=8'h00;

        // ) (41)
        font_rom[72+0]=8'h30; font_rom[72+1]=8'h18; font_rom[72+2]=8'h0C;
        font_rom[72+3]=8'h0C; font_rom[72+4]=8'h0C; font_rom[72+5]=8'h18;
        font_rom[72+6]=8'h30; font_rom[72+7]=8'h00;

        // * (42)
        font_rom[80+0]=8'h00; font_rom[80+1]=8'h24; font_rom[80+2]=8'h18;
        font_rom[80+3]=8'h7E; font_rom[80+4]=8'h18; font_rom[80+5]=8'h24;
        font_rom[80+6]=8'h00; font_rom[80+7]=8'h00;

        // + (43)
        font_rom[88+0]=8'h00; font_rom[88+1]=8'h18; font_rom[88+2]=8'h18;
        font_rom[88+3]=8'h7E; font_rom[88+4]=8'h18; font_rom[88+5]=8'h18;
        font_rom[88+6]=8'h00; font_rom[88+7]=8'h00;

        // , (44)
        font_rom[96+0]=8'h00; font_rom[96+1]=8'h00; font_rom[96+2]=8'h00;
        font_rom[96+3]=8'h00; font_rom[96+4]=8'h00; font_rom[96+5]=8'h18;
        font_rom[96+6]=8'h18; font_rom[96+7]=8'h08;

        // - (45)
        font_rom[104+0]=8'h00; font_rom[104+1]=8'h00; font_rom[104+2]=8'h00;
        font_rom[104+3]=8'h7E; font_rom[104+4]=8'h00; font_rom[104+5]=8'h00;
        font_rom[104+6]=8'h00; font_rom[104+7]=8'h00;

        // . (46)
        font_rom[112+0]=8'h00; font_rom[112+1]=8'h00; font_rom[112+2]=8'h00;
        font_rom[112+3]=8'h00; font_rom[112+4]=8'h00; font_rom[112+5]=8'h18;
        font_rom[112+6]=8'h18; font_rom[112+7]=8'h00;

        // / (47)
        font_rom[120+0]=8'h02; font_rom[120+1]=8'h04; font_rom[120+2]=8'h08;
        font_rom[120+3]=8'h10; font_rom[120+4]=8'h20; font_rom[120+5]=8'h40;
        font_rom[120+6]=8'h00; font_rom[120+7]=8'h00;

        // 0 (48)
        font_rom[128+0]=8'h3C; font_rom[128+1]=8'h46; font_rom[128+2]=8'h4A;
        font_rom[128+3]=8'h52; font_rom[128+4]=8'h62; font_rom[128+5]=8'h3C;
        font_rom[128+6]=8'h00; font_rom[128+7]=8'h00;

        // 1 (49)
        font_rom[136+0]=8'h18; font_rom[136+1]=8'h38; font_rom[136+2]=8'h18;
        font_rom[136+3]=8'h18; font_rom[136+4]=8'h18; font_rom[136+5]=8'h7E;
        font_rom[136+6]=8'h00; font_rom[136+7]=8'h00;

        // 2 (50)
        font_rom[144+0]=8'h3C; font_rom[144+1]=8'h42; font_rom[144+2]=8'h04;
        font_rom[144+3]=8'h18; font_rom[144+4]=8'h20; font_rom[144+5]=8'h7E;
        font_rom[144+6]=8'h00; font_rom[144+7]=8'h00;

        // 3 (51)
        font_rom[152+0]=8'h3C; font_rom[152+1]=8'h42; font_rom[152+2]=8'h0C;
        font_rom[152+3]=8'h02; font_rom[152+4]=8'h42; font_rom[152+5]=8'h3C;
        font_rom[152+6]=8'h00; font_rom[152+7]=8'h00;

        // 4 (52)
        font_rom[160+0]=8'h0C; font_rom[160+1]=8'h14; font_rom[160+2]=8'h24;
        font_rom[160+3]=8'h44; font_rom[160+4]=8'h7E; font_rom[160+5]=8'h04;
        font_rom[160+6]=8'h00; font_rom[160+7]=8'h00;

        // 5 (53)
        font_rom[168+0]=8'h7E; font_rom[168+1]=8'h40; font_rom[168+2]=8'h7C;
        font_rom[168+3]=8'h02; font_rom[168+4]=8'h42; font_rom[168+5]=8'h3C;
        font_rom[168+6]=8'h00; font_rom[168+7]=8'h00;

        // 6 (54)
        font_rom[176+0]=8'h1C; font_rom[176+1]=8'h20; font_rom[176+2]=8'h7C;
        font_rom[176+3]=8'h42; font_rom[176+4]=8'h42; font_rom[176+5]=8'h3C;
        font_rom[176+6]=8'h00; font_rom[176+7]=8'h00;

        // 7 (55)
        font_rom[184+0]=8'h7E; font_rom[184+1]=8'h02; font_rom[184+2]=8'h04;
        font_rom[184+3]=8'h08; font_rom[184+4]=8'h10; font_rom[184+5]=8'h10;
        font_rom[184+6]=8'h00; font_rom[184+7]=8'h00;

        // 8 (56)
        font_rom[192+0]=8'h3C; font_rom[192+1]=8'h42; font_rom[192+2]=8'h3C;
        font_rom[192+3]=8'h42; font_rom[192+4]=8'h42; font_rom[192+5]=8'h3C;
        font_rom[192+6]=8'h00; font_rom[192+7]=8'h00;

        // 9 (57)
        font_rom[200+0]=8'h3C; font_rom[200+1]=8'h42; font_rom[200+2]=8'h42;
        font_rom[200+3]=8'h3E; font_rom[200+4]=8'h04; font_rom[200+5]=8'h38;
        font_rom[200+6]=8'h00; font_rom[200+7]=8'h00;

        // : (58)
        font_rom[208+0]=8'h00; font_rom[208+1]=8'h18; font_rom[208+2]=8'h18;
        font_rom[208+3]=8'h00; font_rom[208+4]=8'h18; font_rom[208+5]=8'h18;
        font_rom[208+6]=8'h00; font_rom[208+7]=8'h00;

        // ; (59)
        font_rom[216+0]=8'h00; font_rom[216+1]=8'h18; font_rom[216+2]=8'h18;
        font_rom[216+3]=8'h00; font_rom[216+4]=8'h18; font_rom[216+5]=8'h18;
        font_rom[216+6]=8'h08; font_rom[216+7]=8'h00;

        // < (60)
        font_rom[224+0]=8'h06; font_rom[224+1]=8'h18; font_rom[224+2]=8'h60;
        font_rom[224+3]=8'h60; font_rom[224+4]=8'h18; font_rom[224+5]=8'h06;
        font_rom[224+6]=8'h00; font_rom[224+7]=8'h00;

        // = (61)
        font_rom[232+0]=8'h00; font_rom[232+1]=8'h00; font_rom[232+2]=8'h7E;
        font_rom[232+3]=8'h00; font_rom[232+4]=8'h7E; font_rom[232+5]=8'h00;
        font_rom[232+6]=8'h00; font_rom[232+7]=8'h00;

        // > (62)
        font_rom[240+0]=8'h60; font_rom[240+1]=8'h18; font_rom[240+2]=8'h06;
        font_rom[240+3]=8'h06; font_rom[240+4]=8'h18; font_rom[240+5]=8'h60;
        font_rom[240+6]=8'h00; font_rom[240+7]=8'h00;

        // ? (63)
        font_rom[248+0]=8'h3C; font_rom[248+1]=8'h42; font_rom[248+2]=8'h04;
        font_rom[248+3]=8'h08; font_rom[248+4]=8'h00; font_rom[248+5]=8'h08;
        font_rom[248+6]=8'h00; font_rom[248+7]=8'h00;

        // @ (64)
        font_rom[256+0]=8'h3C; font_rom[256+1]=8'h42; font_rom[256+2]=8'h5E;
        font_rom[256+3]=8'h56; font_rom[256+4]=8'h5E; font_rom[256+5]=8'h40;
        font_rom[256+6]=8'h3C; font_rom[256+7]=8'h00;

        // A (65)
        font_rom[264+0]=8'h18; font_rom[264+1]=8'h24; font_rom[264+2]=8'h42;
        font_rom[264+3]=8'h7E; font_rom[264+4]=8'h42; font_rom[264+5]=8'h42;
        font_rom[264+6]=8'h00; font_rom[264+7]=8'h00;

        // B (66)
        font_rom[272+0]=8'h7C; font_rom[272+1]=8'h42; font_rom[272+2]=8'h7C;
        font_rom[272+3]=8'h42; font_rom[272+4]=8'h42; font_rom[272+5]=8'h7C;
        font_rom[272+6]=8'h00; font_rom[272+7]=8'h00;

        // C (67)
        font_rom[280+0]=8'h3C; font_rom[280+1]=8'h42; font_rom[280+2]=8'h40;
        font_rom[280+3]=8'h40; font_rom[280+4]=8'h42; font_rom[280+5]=8'h3C;
        font_rom[280+6]=8'h00; font_rom[280+7]=8'h00;

        // D (68)
        font_rom[288+0]=8'h78; font_rom[288+1]=8'h44; font_rom[288+2]=8'h42;
        font_rom[288+3]=8'h42; font_rom[288+4]=8'h44; font_rom[288+5]=8'h78;
        font_rom[288+6]=8'h00; font_rom[288+7]=8'h00;

        // E (69)
        font_rom[296+0]=8'h7E; font_rom[296+1]=8'h40; font_rom[296+2]=8'h7C;
        font_rom[296+3]=8'h40; font_rom[296+4]=8'h40; font_rom[296+5]=8'h7E;
        font_rom[296+6]=8'h00; font_rom[296+7]=8'h00;

        // F (70)
        font_rom[304+0]=8'h7E; font_rom[304+1]=8'h40; font_rom[304+2]=8'h7C;
        font_rom[304+3]=8'h40; font_rom[304+4]=8'h40; font_rom[304+5]=8'h40;
        font_rom[304+6]=8'h00; font_rom[304+7]=8'h00;

        // G (71)
        font_rom[312+0]=8'h3C; font_rom[312+1]=8'h42; font_rom[312+2]=8'h40;
        font_rom[312+3]=8'h4E; font_rom[312+4]=8'h42; font_rom[312+5]=8'h3C;
        font_rom[312+6]=8'h00; font_rom[312+7]=8'h00;

        // H (72)
        font_rom[320+0]=8'h42; font_rom[320+1]=8'h42; font_rom[320+2]=8'h7E;
        font_rom[320+3]=8'h42; font_rom[320+4]=8'h42; font_rom[320+5]=8'h42;
        font_rom[320+6]=8'h00; font_rom[320+7]=8'h00;

        // I (73)
        font_rom[328+0]=8'h7E; font_rom[328+1]=8'h18; font_rom[328+2]=8'h18;
        font_rom[328+3]=8'h18; font_rom[328+4]=8'h18; font_rom[328+5]=8'h7E;
        font_rom[328+6]=8'h00; font_rom[328+7]=8'h00;

        // J (74)
        font_rom[336+0]=8'h1E; font_rom[336+1]=8'h06; font_rom[336+2]=8'h06;
        font_rom[336+3]=8'h06; font_rom[336+4]=8'h46; font_rom[336+5]=8'h3C;
        font_rom[336+6]=8'h00; font_rom[336+7]=8'h00;

        // K (75)
        font_rom[344+0]=8'h44; font_rom[344+1]=8'h48; font_rom[344+2]=8'h70;
        font_rom[344+3]=8'h48; font_rom[344+4]=8'h44; font_rom[344+5]=8'h42;
        font_rom[344+6]=8'h00; font_rom[344+7]=8'h00;

        // L (76)
        font_rom[352+0]=8'h40; font_rom[352+1]=8'h40; font_rom[352+2]=8'h40;
        font_rom[352+3]=8'h40; font_rom[352+4]=8'h40; font_rom[352+5]=8'h7E;
        font_rom[352+6]=8'h00; font_rom[352+7]=8'h00;

        // M (77)
        font_rom[360+0]=8'h42; font_rom[360+1]=8'h66; font_rom[360+2]=8'h5A;
        font_rom[360+3]=8'h42; font_rom[360+4]=8'h42; font_rom[360+5]=8'h42;
        font_rom[360+6]=8'h00; font_rom[360+7]=8'h00;

        // N (78)
        font_rom[368+0]=8'h42; font_rom[368+1]=8'h62; font_rom[368+2]=8'h52;
        font_rom[368+3]=8'h4A; font_rom[368+4]=8'h46; font_rom[368+5]=8'h42;
        font_rom[368+6]=8'h00; font_rom[368+7]=8'h00;

        // O (79)
        font_rom[376+0]=8'h3C; font_rom[376+1]=8'h42; font_rom[376+2]=8'h42;
        font_rom[376+3]=8'h42; font_rom[376+4]=8'h42; font_rom[376+5]=8'h3C;
        font_rom[376+6]=8'h00; font_rom[376+7]=8'h00;

        // P (80)
        font_rom[384+0]=8'h7C; font_rom[384+1]=8'h42; font_rom[384+2]=8'h42;
        font_rom[384+3]=8'h7C; font_rom[384+4]=8'h40; font_rom[384+5]=8'h40;
        font_rom[384+6]=8'h00; font_rom[384+7]=8'h00;

        // Q (81)
        font_rom[392+0]=8'h3C; font_rom[392+1]=8'h42; font_rom[392+2]=8'h42;
        font_rom[392+3]=8'h4A; font_rom[392+4]=8'h44; font_rom[392+5]=8'h3A;
        font_rom[392+6]=8'h00; font_rom[392+7]=8'h00;

        // R (82)
        font_rom[400+0]=8'h7C; font_rom[400+1]=8'h42; font_rom[400+2]=8'h42;
        font_rom[400+3]=8'h7C; font_rom[400+4]=8'h48; font_rom[400+5]=8'h44;
        font_rom[400+6]=8'h00; font_rom[400+7]=8'h00;

        // S (83)
        font_rom[408+0]=8'h3C; font_rom[408+1]=8'h40; font_rom[408+2]=8'h3C;
        font_rom[408+3]=8'h02; font_rom[408+4]=8'h42; font_rom[408+5]=8'h3C;
        font_rom[408+6]=8'h00; font_rom[408+7]=8'h00;

        // T (84)
        font_rom[416+0]=8'h7E; font_rom[416+1]=8'h18; font_rom[416+2]=8'h18;
        font_rom[416+3]=8'h18; font_rom[416+4]=8'h18; font_rom[416+5]=8'h18;
        font_rom[416+6]=8'h00; font_rom[416+7]=8'h00;

        // U (85)
        font_rom[424+0]=8'h42; font_rom[424+1]=8'h42; font_rom[424+2]=8'h42;
        font_rom[424+3]=8'h42; font_rom[424+4]=8'h42; font_rom[424+5]=8'h3C;
        font_rom[424+6]=8'h00; font_rom[424+7]=8'h00;

        // V (86)
        font_rom[432+0]=8'h42; font_rom[432+1]=8'h42; font_rom[432+2]=8'h42;
        font_rom[432+3]=8'h24; font_rom[432+4]=8'h24; font_rom[432+5]=8'h18;
        font_rom[432+6]=8'h00; font_rom[432+7]=8'h00;

        // W (87)
        font_rom[440+0]=8'h42; font_rom[440+1]=8'h42; font_rom[440+2]=8'h42;
        font_rom[440+3]=8'h5A; font_rom[440+4]=8'h66; font_rom[440+5]=8'h42;
        font_rom[440+6]=8'h00; font_rom[440+7]=8'h00;

        // X (88)
        font_rom[448+0]=8'h42; font_rom[448+1]=8'h24; font_rom[448+2]=8'h18;
        font_rom[448+3]=8'h18; font_rom[448+4]=8'h24; font_rom[448+5]=8'h42;
        font_rom[448+6]=8'h00; font_rom[448+7]=8'h00;

        // Y (89)
        font_rom[456+0]=8'h42; font_rom[456+1]=8'h24; font_rom[456+2]=8'h18;
        font_rom[456+3]=8'h18; font_rom[456+4]=8'h18; font_rom[456+5]=8'h18;
        font_rom[456+6]=8'h00; font_rom[456+7]=8'h00;

        // Z (90)
        font_rom[464+0]=8'h7E; font_rom[464+1]=8'h04; font_rom[464+2]=8'h08;
        font_rom[464+3]=8'h10; font_rom[464+4]=8'h20; font_rom[464+5]=8'h7E;
        font_rom[464+6]=8'h00; font_rom[464+7]=8'h00;

        // [ (91)
        font_rom[472+0]=8'h3C; font_rom[472+1]=8'h30; font_rom[472+2]=8'h30;
        font_rom[472+3]=8'h30; font_rom[472+4]=8'h30; font_rom[472+5]=8'h3C;
        font_rom[472+6]=8'h00; font_rom[472+7]=8'h00;

        // \ (92)
        font_rom[480+0]=8'h40; font_rom[480+1]=8'h20; font_rom[480+2]=8'h10;
        font_rom[480+3]=8'h08; font_rom[480+4]=8'h04; font_rom[480+5]=8'h02;
        font_rom[480+6]=8'h00; font_rom[480+7]=8'h00;

        // ] (93)
        font_rom[488+0]=8'h3C; font_rom[488+1]=8'h0C; font_rom[488+2]=8'h0C;
        font_rom[488+3]=8'h0C; font_rom[488+4]=8'h0C; font_rom[488+5]=8'h3C;
        font_rom[488+6]=8'h00; font_rom[488+7]=8'h00;

        // ^ (94)
        font_rom[496+0]=8'h10; font_rom[496+1]=8'h28; font_rom[496+2]=8'h44;
        font_rom[496+3]=8'h00; font_rom[496+4]=8'h00; font_rom[496+5]=8'h00;
        font_rom[496+6]=8'h00; font_rom[496+7]=8'h00;

        // _ (95)
        font_rom[504+0]=8'h00; font_rom[504+1]=8'h00; font_rom[504+2]=8'h00;
        font_rom[504+3]=8'h00; font_rom[504+4]=8'h00; font_rom[504+5]=8'h00;
        font_rom[504+6]=8'h7E; font_rom[504+7]=8'h00;
    end

    // ================================================================
    // Scroll position counter — advances 2 pixels per frame
    // Total scroll width: MSG_LEN * 16 pixels (at 2× scale)
    // ================================================================
    localparam SCROLL_WIDTH = MSG_LEN * 16;  // 109 * 16 = 1744 pixels

    reg [11:0] scroll_x;  // 0 .. SCROLL_WIDTH-1

    always @(posedge clk_pixel) begin
        if (rst) begin
            scroll_x <= 12'd0;
        end else if (frame_start) begin
            if (scroll_x + 12'd2 >= SCROLL_WIDTH)
                scroll_x <= scroll_x + 12'd2 - SCROLL_WIDTH;
            else
                scroll_x <= scroll_x + 12'd2;
        end
    end

    // ================================================================
    // Scroll band: y = 692..707 (16 pixels tall, 2× scale of 8-pixel font)
    // ================================================================
    localparam BAND_Y_START = 10'd692;
    localparam BAND_Y_END   = 10'd707;

    wire in_band = (pixel_y >= BAND_Y_START) && (pixel_y <= BAND_Y_END);

    // Font row (0-7): top 3 bits of (pixel_y - BAND_Y_START) / 2
    wire [3:0] band_row = pixel_y - BAND_Y_START;  // 0..15
    wire [2:0] font_row = band_row[3:1];            // divide by 2 for 2× scale

    // Scroll-adjusted x position in the message
    wire [11:0] msg_x = pixel_x[10:0] + scroll_x;
    // Wrap around message width
    wire [11:0] msg_x_wrapped = (msg_x >= SCROLL_WIDTH) ? (msg_x - SCROLL_WIDTH) : msg_x;

    // Character index and column within character (2× scale: 16 pixels per char)
    wire [6:0] char_idx = msg_x_wrapped[11:4];      // divide by 16
    wire [2:0] font_col = msg_x_wrapped[3:1];        // bits [3:1] = column in 8-pixel glyph (2× scale)

    // Safe character index (wrap around message)
    wire [6:0] safe_char_idx = (char_idx >= MSG_LEN) ? 7'd0 : char_idx;

    // Look up character from message
    wire [6:0] ascii = scroll_msg[safe_char_idx];

    // Font ROM address: (ascii - 32) * 8 + font_row
    wire [8:0] font_addr = (ascii - 7'd32) * 8 + {6'd0, font_row};
    wire [7:0] font_byte = font_rom[font_addr];

    // Pixel bit: MSB is leftmost (bit 7 = column 0)
    wire font_pixel = font_byte[3'd7 - font_col];

    // ================================================================
    // Pipeline register: break the long combinational path
    // Register font_pixel, in_band, and input RGB — adds 1 cycle latency
    // (top.v must add matching delay to hsync/vsync/active)
    // ================================================================
    reg        font_pixel_r;
    reg        in_band_r;
    reg  [7:0] vid_r_r, vid_g_r, vid_b_r;

    always @(posedge clk_pixel) begin
        font_pixel_r <= font_pixel;
        in_band_r    <= in_band;
        vid_r_r      <= vid_r;
        vid_g_r      <= vid_g;
        vid_b_r      <= vid_b;
    end

    // ================================================================
    // Output mux: overlay text on darkened fractal background (registered)
    // ================================================================
    always @(posedge clk_pixel) begin
        if (in_band_r) begin
            if (font_pixel_r) begin
                // Text pixel: bright white
                out_r <= 8'hFF;
                out_g <= 8'hFF;
                out_b <= 8'hFF;
            end else begin
                // Background: darken fractal (RGB >> 1)
                out_r <= vid_r_r >> 1;
                out_g <= vid_g_r >> 1;
                out_b <= vid_b_r >> 1;
            end
        end else begin
            // Outside band: pass through
            out_r <= vid_r_r;
            out_g <= vid_g_r;
            out_b <= vid_b_r;
        end
    end

endmodule
