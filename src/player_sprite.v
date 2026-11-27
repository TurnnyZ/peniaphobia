`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: player_sprite
// Description: Synchronous Block RAM sprite ROM (16384 x 13-bit {opaque, RGB[11:0]})
//              initialized from sprites/player_sprites.mem via $readmemh.
//              16 classes x 4 walk frames x 16x16 logical pixels (24x32 on screen):
//              0 = Beggar (Base)      7 = Final Boss (Sia Noo)
//              1 = Thief (Base)       8 = City Mafia
//              2 = Thug (Base)        9 = Phantom Thief (Super)
//              3 = Slum Punk (NPC)   10 = Shoplifter (Super)
//              4 = Scrapper (NPC)    11 = Yakuza Boss (Super)
//              5 = City Cop (NPC)    12 = Corrupt Tycoon (Super)
//              6 = Hustler (Legacy)  13 = Prime Minister (Ending/Postgame)
//              14 = City Gangster (Aggressive NPC)
//////////////////////////////////////////////////////////////////////////////////

module player_sprite #(
    parameter MEM_FILE = "player_sprites.mem"
) (
    input  wire        clk,
    input  wire        en,
    input  wire [3:0]  class_id,
    input  wire [4:0]  sx,          // 0..23
    input  wire [4:0]  sy,          // 0..31
    input  wire        face_left,   // 1 = mirror horizontally
    input  wire [1:0]  walk_frame,  // 0..3 walk cycle
    output wire        opaque,
    output wire [11:0] rgb
);

    wire        valid_sx = (sx < 5'd24);
    wire [3:0]  px       = valid_sx ? (face_left ? (4'd11 - sx[4:1]) : sx[4:1]) : 4'd15;
    wire [3:0]  py       = sy[4:1];
    wire [13:0] rom_addr = {class_id, walk_frame, py, px};

    (* rom_style = "block" *) reg [15:0] sprite_rom [0:16383];
    initial begin
        $readmemh(MEM_FILE, sprite_rom);
    end

    reg [12:0] rom_data = 13'd0;
    always @(posedge clk) begin
        if (en)
            rom_data <= sprite_rom[rom_addr][12:0];
    end

    assign opaque = rom_data[12];
    assign rgb    = rom_data[11:0];

endmodule
