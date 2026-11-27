`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: city_map
// Description: Combinational 60x45 tile map (32x32 px/tile = 1920x1440 world).
//              Two zones separated at tile_x=18:
//              - West (x=0..17) : Slum zone (expanded shacks, dirt roads, shower)
//              - Gate (x=18)    : Border wall + toll gate (opens at $20)
//              - East (x=19..59): City zone (roads, hospital, store, mansion,
//                                 company tower, city houses, commercial blocks,
//                                 Yakuza-only Mafia Alley, & Parliament)
//////////////////////////////////////////////////////////////////////////////////

module city_map (
    input  wire [5:0] tile_x,        // 0..59
    input  wire [5:0] tile_y,        // 0..44
    input  wire       city_unlocked, // 1 when $20 city gate toll has been paid
    input  wire       is_yakuza,     // 1 when super_class == Yakuza (enters Mafia Alley)
    output reg  [4:0] tile_type,
    output reg        is_solid
);

    // Tile type encodings (5-bit)
    localparam [4:0] T_WATER        = 5'd0,
                     T_GRASS        = 5'd1,
                     T_SIDEWALK     = 5'd2,
                     T_ROAD_H       = 5'd3,
                     T_ROAD_V       = 5'd4,
                     T_ROAD_X       = 5'd5,
                     T_RAIL         = 5'd6,
                     T_HOUSE_S      = 5'd7,
                     T_MANSION      = 5'd8,
                     T_STORE        = 5'd9,
                     T_HOSPITAL     = 5'd10,
                     T_OFFICE       = 5'd11,
                     T_HOSP_CROSS   = 5'd12,
                     T_SLUM_GND     = 5'd13,
                     T_SHACK        = 5'd14,
                     T_DIRT         = 5'd15,
                     T_WALL         = 5'd16,
                     T_GATE         = 5'd17,
                     T_SHOWER       = 5'd18,
                     T_HOSP_HELI    = 5'd19,
                     T_HOSP_DOOR    = 5'd20,
                     T_STORE_DOOR   = 5'd21,
                     T_MANSION_DOOR = 5'd22,
                     T_OFFICE_DOOR  = 5'd23,
                     T_SHACK_DOOR   = 5'd24,
                     T_HOUSE_DOOR   = 5'd25,
                     T_COMPANY      = 5'd26,
                     T_COMPANY_DOOR = 5'd27,
                     T_MAFIA_WALL   = 5'd28,
                     T_MAFIA_GATE   = 5'd29,
                     T_GEAR_SHOP    = 5'd30,
                     T_GEAR_DOOR    = 5'd31;

    wire is_city_h_road = (tile_y == 6'd3)  || (tile_y == 6'd4)  ||
                          (tile_y == 6'd20) || (tile_y == 6'd21) ||
                          (tile_y == 6'd36) || (tile_y == 6'd37);

    wire is_city_v_road = ((tile_x == 6'd22) || (tile_x == 6'd23) ||
                           (tile_x == 6'd38) || (tile_x == 6'd39) ||
                           (tile_x == 6'd52) || (tile_x == 6'd53)) &&
                          (tile_y >= 6'd3) && (tile_y <= 6'd37);

    always @(*) begin
        tile_type = T_SIDEWALK;
        is_solid  = 1'b0;

        // Out of bounds
        if (tile_x >= 6'd60 || tile_y >= 6'd45) begin
            tile_type = T_RAIL;
            is_solid  = 1'b1;
        end
        // Top River (rows 0..1)
        else if (tile_y <= 6'd1) begin
            tile_type = T_WATER;
            is_solid  = 1'b1;
        end
        // Bottom Barrier Rail (row 44)
        else if (tile_y == 6'd44) begin
            tile_type = T_RAIL;
            is_solid  = 1'b1;
        end
        // Border Wall & City Toll Gate at tile_x == 18
        else if (tile_x == 6'd18) begin
            if (tile_y == 6'd20 || tile_y == 6'd21) begin
                tile_type = T_GATE;
                is_solid  = ~city_unlocked;
            end else begin
                tile_type = T_WALL;
                is_solid  = 1'b1;
            end
        end
        // ---------------------------------------------------------------------
        // ZONE 1: SLUM (tile_x = 0..17) - Expanded Tin Shacks & Alleys
        // ---------------------------------------------------------------------
        else if (tile_x < 6'd18) begin
            // Public Shower Station at (7, 10) -> world (240, 336)
            if (tile_x == 6'd7 && tile_y == 6'd10) begin
                tile_type = T_SHOWER;
                is_solid  = 1'b1;
            end
            // Tin Shacks (original + expanded slum blocks; roads & trash clear)
            else if ((tile_x >= 6'd1  && tile_x <= 6'd4  && tile_y >= 6'd4  && tile_y <= 6'd8)  ||
                     (tile_x >= 6'd9  && tile_x <= 6'd13 && tile_y >= 6'd4  && tile_y <= 6'd8)  ||
                     (tile_x >= 6'd9  && tile_x <= 6'd13 && tile_y >= 6'd11 && tile_y <= 6'd13) ||
                     (tile_x >= 6'd9  && tile_x <= 6'd13 && tile_y >= 6'd16 && tile_y <= 6'd18) ||
                     (tile_x >= 6'd1  && tile_x <= 6'd4  && tile_y >= 6'd17 && tile_y <= 6'd18) ||
                     (tile_x >= 6'd1  && tile_x <= 6'd4  && tile_y >= 6'd25 && tile_y <= 6'd30) ||
                     (tile_x >= 6'd9  && tile_x <= 6'd14 && tile_y >= 6'd23 && tile_y <= 6'd27) ||
                     (tile_x >= 6'd9  && tile_x <= 6'd14 && tile_y >= 6'd29 && tile_y <= 6'd35) ||
                     (tile_x >= 6'd1  && tile_x <= 6'd4  && tile_y >= 6'd34 && tile_y <= 6'd41) ||
                     (tile_x >= 6'd9  && tile_x <= 6'd14 && tile_y >= 6'd38 && tile_y <= 6'd42) ||
                     (tile_x >= 6'd16 && tile_x <= 6'd17 && tile_y >= 6'd4  && tile_y <= 6'd17) ||
                     (tile_x >= 6'd16 && tile_x <= 6'd17 && tile_y >= 6'd24 && tile_y <= 6'd41)) begin
                tile_type = (tile_x == 6'd11 && tile_y == 6'd8) ? T_SHACK_DOOR : T_SHACK;
                is_solid  = 1'b1;
            end
            // Slum Dirt Roads (Horizontal y=20..21 to Gate + Vertical x=5..6)
            else if ((tile_y == 6'd20 || tile_y == 6'd21) ||
                     ((tile_x == 6'd5 || tile_x == 6'd6) && tile_y >= 6'd3 && tile_y <= 6'd41)) begin
                tile_type = T_DIRT;
                is_solid  = 1'b0;
            end else begin
                tile_type = T_SLUM_GND;
                is_solid  = 1'b0;
            end
        end
        // ---------------------------------------------------------------------
        // ZONE 2: CITY (tile_x = 19..59)
        // ---------------------------------------------------------------------
        else begin
            if (is_city_h_road && is_city_v_road) begin
                tile_type = T_ROAD_X;
                is_solid  = 1'b0;
            end else if (is_city_h_road) begin
                tile_type = T_ROAD_H;
                is_solid  = 1'b0;
            end else if (is_city_v_road) begin
                tile_type = T_ROAD_V;
                is_solid  = 1'b0;
            end
            // Hospital (x=26..32, y=7..13, door at 29,13 -> world 944,432)
            else if (tile_x >= 6'd26 && tile_x <= 6'd32 && tile_y >= 6'd7 && tile_y <= 6'd13) begin
                is_solid = 1'b1;
                if (tile_x == 6'd29 && tile_y == 6'd8)
                    tile_type = T_HOSP_HELI;
                else if (tile_x == 6'd29 && tile_y == 6'd10)
                    tile_type = T_HOSP_CROSS;
                else if (tile_x == 6'd29 && tile_y == 6'd13)
                    tile_type = T_HOSP_DOOR;
                else
                    tile_type = T_HOSPITAL;
            end
            // Item Store / Night Black Market - South-West (x=25..29, y=31..34, door at 27,34 -> world 880,1104)
            else if (tile_x >= 6'd25 && tile_x <= 6'd29 && tile_y >= 6'd31 && tile_y <= 6'd34) begin
                tile_type = (tile_x == 6'd27 && tile_y == 6'd34) ? T_STORE_DOOR : T_STORE;
                is_solid  = 1'b1;
            end
            // Armory / Gear Shop - North-East (x=48..50, y=7..10, door at 49,7 -> world 1584,240)
            else if (tile_x >= 6'd48 && tile_x <= 6'd50 && tile_y >= 6'd7 && tile_y <= 6'd10) begin
                tile_type = (tile_x == 6'd49 && tile_y == 6'd7) ? T_GEAR_DOOR : T_GEAR_SHOP;
                is_solid  = 1'b1;
            end
            // Giant City Central Fountain / Bath Plaza (6x4: x=26..31, y=15..18 -> world center 928,544)
            else if (tile_x >= 6'd26 && tile_x <= 6'd31 && tile_y >= 6'd15 && tile_y <= 6'd18) begin
                tile_type = T_SHOWER;
                is_solid  = 1'b1;
            end
            // Big Mansion (x=31..36, y=23..30, door at 33,23 -> world 1072,752)
            else if (tile_x >= 6'd31 && tile_x <= 6'd36 && tile_y >= 6'd23 && tile_y <= 6'd30) begin
                tile_type = (tile_x == 6'd33 && tile_y == 6'd23) ? T_MANSION_DOOR : T_MANSION;
                is_solid  = 1'b1;
            end
            // Company Building for Corrupt Tycoon (x=41..46, y=7..13, door at 43,13 -> world 1392,432)
            else if (tile_x >= 6'd41 && tile_x <= 6'd46 && tile_y >= 6'd7 && tile_y <= 6'd13) begin
                tile_type = (tile_x == 6'd43 && tile_y == 6'd13) ? T_COMPANY_DOOR : T_COMPANY;
                is_solid  = 1'b1;
            end
            // Parliament Building for Final Boss Sia Noo (x=54..58, y=7..13, door at 56,13 -> world 1808,432)
            else if (tile_x >= 6'd54 && tile_x <= 6'd58 && tile_y >= 6'd7 && tile_y <= 6'd13) begin
                tile_type = (tile_x == 6'd56 && tile_y == 6'd13) ? T_OFFICE_DOOR : T_OFFICE;
                is_solid  = 1'b1;
            end
            // Yakuza-Only Mafia Alley (x=54..58, y=23..34, gate at x=54 y=27..30)
            else if (tile_x >= 6'd54 && tile_x <= 6'd58 && tile_y >= 6'd23 && tile_y <= 6'd34) begin
                if (tile_x == 6'd54 && tile_y >= 6'd27 && tile_y <= 6'd30) begin
                    tile_type = T_MAFIA_GATE;
                    is_solid  = ~is_yakuza;
                end else if (tile_x >= 6'd55 && tile_x <= 6'd57 && tile_y >= 6'd27 && tile_y <= 6'd30) begin
                    tile_type = T_DIRT;
                    is_solid  = 1'b0;
                end else begin
                    tile_type = T_MAFIA_WALL;
                    is_solid  = 1'b1;
                end
            end
            // Work Office Towers (interactive Odd-Job timing pay at (35,7) & (45,39)) + other Office Towers
            else if (tile_x >= 6'd34 && tile_x <= 6'd36 && tile_y >= 6'd7 && tile_y <= 6'd13) begin
                tile_type = (tile_x == 6'd35 && tile_y == 6'd7) ? T_COMPANY_DOOR : T_OFFICE;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd41 && tile_x <= 6'd50 && tile_y >= 6'd39 && tile_y <= 6'd42) begin
                tile_type = (tile_x == 6'd45 && tile_y == 6'd39) ? T_COMPANY_DOOR : T_OFFICE;
                is_solid  = 1'b1;
            end
            else if ((tile_x >= 6'd19 && tile_x <= 6'd20 &&
                      ((tile_y >= 6'd11 && tile_y <= 6'd17) || (tile_y >= 6'd24 && tile_y <= 6'd30))) ||
                     (tile_x >= 6'd33 && tile_x <= 6'd36 && tile_y >= 6'd16 && tile_y <= 6'd18) ||
                     (tile_x >= 6'd25 && tile_x <= 6'd29 && tile_y >= 6'd39 && tile_y <= 6'd42)) begin
                tile_type = T_OFFICE;
                is_solid  = 1'b1;
            end
            // Work Office Mid-East Annex (interactive Odd-Job at (44,18)) + NE Corporate Annex
            else if (tile_x >= 6'd41 && tile_x <= 6'd46 && tile_y >= 6'd16 && tile_y <= 6'd18) begin
                tile_type = (tile_x == 6'd44 && tile_y == 6'd18) ? T_COMPANY_DOOR : T_COMPANY;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd48 && tile_x <= 6'd50 && tile_y >= 6'd13 && tile_y <= 6'd18) begin
                tile_type = T_COMPANY;
                is_solid  = 1'b1;
            end
            // 5 Rob-able City Houses:
            //   #0 (27,24), #1 (43,24), #2 (43,34), #3 (33,39), #4 (56,39)
            else if (tile_x >= 6'd25 && tile_x <= 6'd29 && tile_y >= 6'd24 && tile_y <= 6'd28) begin
                tile_type = (tile_x == 6'd27 && tile_y == 6'd24) ? T_HOUSE_DOOR : T_HOUSE_S;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd41 && tile_x <= 6'd46 && tile_y >= 6'd24 && tile_y <= 6'd28) begin
                tile_type = (tile_x == 6'd43 && tile_y == 6'd24) ? T_HOUSE_DOOR : T_HOUSE_S;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd41 && tile_x <= 6'd46 && tile_y >= 6'd31 && tile_y <= 6'd34) begin
                tile_type = (tile_x == 6'd43 && tile_y == 6'd34) ? T_HOUSE_DOOR : T_HOUSE_S;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd31 && tile_x <= 6'd36 && tile_y >= 6'd39 && tile_y <= 6'd42) begin
                tile_type = (tile_x == 6'd33 && tile_y == 6'd39) ? T_HOUSE_DOOR : T_HOUSE_S;
                is_solid  = 1'b1;
            end
            else if (tile_x >= 6'd54 && tile_x <= 6'd58 && tile_y >= 6'd39 && tile_y <= 6'd42) begin
                tile_type = (tile_x == 6'd56 && tile_y == 6'd39) ? T_HOUSE_DOOR : T_HOUSE_S;
                is_solid  = 1'b1;
            end
            else if ((tile_x >= 6'd48 && tile_x <= 6'd50 && tile_y >= 6'd24 && tile_y <= 6'd28) ||
                     (((tile_x >= 6'd31 && tile_x <= 6'd36) ||
                       (tile_x >= 6'd48 && tile_x <= 6'd50)) && tile_y >= 6'd31 && tile_y <= 6'd34)) begin
                tile_type = T_HOUSE_S;
                is_solid  = 1'b1;
            end
            // City Parks (North grass belts open for North buildings & Gear Shop)
            else if ((tile_x >= 6'd25 && tile_x <= 6'd36 && tile_y >= 6'd5 && tile_y <= 6'd6) ||
                     (tile_x >= 6'd41 && tile_x <= 6'd50 && tile_y >= 6'd5 && tile_y <= 6'd6)) begin
                tile_type = T_GRASS;
                is_solid  = 1'b0;
            end else begin
                tile_type = T_SIDEWALK;
                is_solid  = 1'b0;
            end
        end
    end

endmodule
