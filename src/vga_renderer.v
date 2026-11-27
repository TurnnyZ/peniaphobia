`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: vga_renderer
// Description: Full RPG & World VGA Compositor (640x480 @ 60Hz):
//              - Delegates Battle screen -> battle_renderer
//              - Delegates Overlays/Menus/Minimap -> overlay_renderer
//              - Two-zone 1920x1440 (60x45) city_map w/ Company Tower & Dumpsters
//              - Day / Dusk / Night Octagonal Flashlight shading on world layer
//              - Top HUD with HP, CLN, EXP, Stamina, LV, PTS, Lives, Wanted *, Badge
//////////////////////////////////////////////////////////////////////////////////

module vga_renderer (
    input  wire        clk,
    input  wire        rom_tick,
    input  wire        video_on,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    // World & Camera state
    input  wire [10:0] player_x,
    input  wire [10:0] player_y,
    input  wire [10:0] cam_x,
    input  wire [10:0] cam_y,
    input  wire        city_unlocked,
    // Interactive world objects
    input  wire        in_range,
    input  wire        can_loot,
    input  wire [2:0]  near_trash_idx,
    input  wire [5:0]  near_trash_cd,
    input  wire [7:0]  trash_ready_mask,
    input  wire        near_shower,
    input  wire        near_fountain,
    input  wire        near_hospital,
    input  wire        near_gate,
    input  wire        near_store,
    input  wire        near_gear_shop,
    input  wire        near_mansion,
    input  wire        near_office,
    input  wire        near_company,
    input  wire        near_work,
    input  wire        near_mafia_gate,
    input  wire        near_npc,
    input  wire [3:0]  near_npc_idx,
    input  wire [9:0]  npc_alive_mask,
    input  wire [109:0] npc_x_flat,
    input  wire [109:0] npc_y_flat,
    input  wire [9:0]  npc_aggro_mask,
    input  wire        grace_active,
    // Economy, Survival & World State
    input  wire [13:0] money,
    input  wire [7:0]  last_loot,
    input  wire [3:0]  game_state,
    input  wire        mg_is_steal,
    input  wire [7:0]  mg_target,
    input  wire [7:0]  mg_cursor,
    input  wire [8:0]  mg_timer,
    input  wire [6:0]  hp,
    input  wire [6:0]  max_hp,
    input  wire [6:0]  atk_dmg,
    input  wire [1:0]  player_class,
    input  wire [2:0]  super_class,
    input  wire [1:0]  lives,
    input  wire [6:0]  cleanliness,
    input  wire [6:0]  stamina,
    input  wire [3:0]  sp,
    input  wire [2:0]  wanted_level,
    input  wire [1:0]  day_phase,
    input  wire [5:0]  day_num,
    input  wire        poisoned,
    input  wire [1:0]  debt_banner,
    input  wire [6:0]  mansion_cd,
    input  wire [6:0]  store_cd,
    input  wire [6:0]  company_cd,
    input  wire [5:0]  work_cd,
    input  wire        has_vip_pass,
    input  wire [3:0]  active_npc_idx,
    input  wire [6:0]  win_min,
    input  wire [5:0]  win_sec,
    input  wire [1:0]  victory_rank,
    // Level & Upgrade Menu
    input  wire [6:0]  level,
    input  wire [7:0]  exp,
    input  wire [7:0]  exp_next,
    input  wire [5:0]  stat_pts,
    input  wire [1:0]  stat_sel,
    input  wire [1:0]  stat_info_page,
    input  wire [3:0]  stat_atk,
    input  wire [3:0]  stat_hp,
    input  wire [3:0]  stat_spd,
    input  wire [3:0]  stat_luk,
    // Inventory, Equipment & Overlays
    input  wire [3:0]  inv_bread,
    input  wire [3:0]  inv_soap,
    input  wire [3:0]  inv_smoke,
    input  wire [3:0]  inv_energy,
    input  wire [3:0]  inv_syringe,
    input  wire [1:0]  eq_weapon,
    input  wire [1:0]  eq_armor,
    input  wire [1:0]  eq_boots,
    input  wire        shop_is_gear,
    input  wire [3:0]  shop_sel,
    input  wire [1:0]  evo_sel,
    input  wire        evo_info_open,
    input  wire        lp_is_steal,
    input  wire [1:0]  lp_stage,
    input  wire [7:0]  lp_target,
    input  wire [7:0]  lp_cursor,
    input  wire [8:0]  lp_timer,
    input  wire [7:0]  lp_half,
    input  wire        minimap_en,
    input  wire        hardcore_mode,
    input  wire        boss_defeated,
    input  wire        player_face_left,
    input  wire        player_walking,
    input  wire [1:0]  anim_tick,
    // Turn-Based Battle signals
    input  wire [3:0]  b_state,
    input  wire        b_info_open,
    input  wire [1:0]  b_menu_sel,
    input  wire [2:0]  b_item_sel,
    input  wire [2:0]  b_syringe_cd,
    input  wire [7:0]  b_target,
    input  wire [7:0]  b_cursor,
    input  wire [8:0]  b_timer,
    input  wire [6:0]  b_crit_half,
    input  wire [6:0]  b_hit_half,
    input  wire [6:0]  b_dodge_half,
    input  wire [6:0]  b_flee_half,
    input  wire [7:0]  b_enemy_hp,
    input  wire [7:0]  b_enemy_max_hp,
    input  wire [2:0]  b_cur_enemy_id,
    input  wire [6:0]  b_player_hp,
    input  wire [3:0]  b_sp,
    input  wire [3:0]  b_msg,
    input  wire [6:0]  b_last_dmg,
    input  wire [6:0]  b_reward_gold,
    input  wire        b_enemy_enraged,
    input  wire        b_enemy_charging,
    input  wire        b_enemy_stunned,
    input  wire        b_is_ambush,
    input  wire [1:0]  b_hits_left,
    input  wire [1:0]  b_max_hits,
    // VGA 12-bit RGB outputs
    output reg  [3:0]  vga_r,
    output reg  [3:0]  vga_g,
    output reg  [3:0]  vga_b
);

    localparam [3:0] S_EXPLORE  = 4'd0,
                     S_MINIGAME = 4'd1,
                     S_RESULT   = 4'd2,
                     S_STATS    = 4'd3,
                     S_BATTLE   = 4'd4;

    localparam [4:0] T_WATER        = 5'd0,  T_GRASS        = 5'd1,  T_SIDEWALK     = 5'd2,
                     T_ROAD_H       = 5'd3,  T_ROAD_V       = 5'd4,  T_ROAD_X       = 5'd5,
                     T_RAIL         = 5'd6,  T_HOUSE_S      = 5'd7,  T_MANSION      = 5'd8,
                     T_STORE        = 5'd9,  T_HOSPITAL     = 5'd10, T_OFFICE       = 5'd11,
                     T_HOSP_CROSS   = 5'd12, T_SLUM_GND     = 5'd13, T_SHACK        = 5'd14,
                     T_DIRT         = 5'd15, T_WALL         = 5'd16, T_GATE         = 5'd17,
                     T_SHOWER       = 5'd18, T_HOSP_HELI    = 5'd19, T_HOSP_DOOR    = 5'd20,
                     T_STORE_DOOR   = 5'd21, T_MANSION_DOOR = 5'd22, T_OFFICE_DOOR  = 5'd23,
                     T_SHACK_DOOR   = 5'd24, T_HOUSE_DOOR   = 5'd25, T_COMPANY      = 5'd26,
                     T_COMPANY_DOOR = 5'd27, T_MAFIA_WALL   = 5'd28, T_MAFIA_GATE   = 5'd29,
                     T_GEAR_SHOP    = 5'd30, T_GEAR_DOOR    = 5'd31;

    localparam [11:0] COLOR_BLACK     = 12'h000, COLOR_WHITE     = 12'hFFF,
                      COLOR_ROAD      = 12'h333, COLOR_ROAD_LINE = 12'hFE0,
                      COLOR_SIDEWALK  = 12'h999, COLOR_PAVE_LINE = 12'h777,
                      COLOR_PANEL_BG  = 12'h112, COLOR_GREEN     = 12'h1C3,
                      COLOR_ORANGE    = 12'hF80, COLOR_RED       = 12'hE22,
                      COLOR_GOLD      = 12'hFD0;

    localparam [5:0] CH_A     = 6'd10, CH_B     = 6'd11, CH_C     = 6'd12, CH_D     = 6'd13,
                     CH_E     = 6'd14, CH_F     = 6'd15, CH_G     = 6'd16, CH_H     = 6'd17,
                     CH_I     = 6'd18, CH_K     = 6'd20, CH_L     = 6'd21, CH_M     = 6'd22,
                     CH_N     = 6'd23, CH_O     = 6'd24, CH_P     = 6'd25, CH_Q     = 6'd26,
                     CH_R     = 6'd27, CH_S     = 6'd28, CH_T     = 6'd29, CH_U     = 6'd30,
                     CH_V     = 6'd31, CH_W     = 6'd32, CH_X     = 6'd33, CH_Y     = 6'd34,
                     CH_Z     = 6'd35, CH_PLUS  = 6'd36, CH_DLR   = 6'd37, CH_EXCL  = 6'd38,
                     CH_LBRK  = 6'd39, CH_RBRK  = 6'd40, CH_LT    = 6'd41, CH_GT    = 6'd42,
                     CH_SLASH = 6'd43, CH_COLON = 6'd44, CH_MINUS = 6'd45, CH_STAR  = 6'd46,
                     CH_PCT   = 6'd47, CH_DOT   = 6'd48, CH_QMARK = 6'd49, CH_SPACE = 6'd63;

    function [3:0] dec_tens;
        input [6:0] v;
        begin
            if      (v >= 7'd90) dec_tens = 4'd9;
            else if (v >= 7'd80) dec_tens = 4'd8;
            else if (v >= 7'd70) dec_tens = 4'd7;
            else if (v >= 7'd60) dec_tens = 4'd6;
            else if (v >= 7'd50) dec_tens = 4'd5;
            else if (v >= 7'd40) dec_tens = 4'd4;
            else if (v >= 7'd30) dec_tens = 4'd3;
            else if (v >= 7'd20) dec_tens = 4'd2;
            else if (v >= 7'd10) dec_tens = 4'd1;
            else                 dec_tens = 4'd0;
        end
    endfunction

    wire is_night = (day_phase == 2'd2);

    // -------------------------------------------------------------------------
    // 1. Sub-Renderers: Battle & Expanded Overlays
    // -------------------------------------------------------------------------
    wire [11:0] battle_rgb;
    battle_renderer battle_rend_inst (
        .clk(clk), .rom_tick(rom_tick),
        .pixel_x(pixel_x), .pixel_y(pixel_y),
        .player_hp(b_player_hp), .player_max_hp(max_hp),
        .player_class(player_class), .super_class(super_class), .battle_sp(b_sp),
        .inv_bread(inv_bread), .inv_soap(inv_soap),
        .inv_smoke(inv_smoke), .inv_energy(inv_energy), .inv_syringe(inv_syringe),
        .enemy_hp(b_enemy_hp), .enemy_max_hp(b_enemy_max_hp),
        .cur_enemy_id(b_cur_enemy_id), .wanted_level(wanted_level),
        .b_state(b_state), .b_info_open(b_info_open),
        .b_menu_sel(b_menu_sel), .b_item_sel(b_item_sel), .syringe_cd(b_syringe_cd),
        .b_target(b_target), .b_cursor(b_cursor), .b_timer(b_timer),
        .b_crit_half(b_crit_half), .b_hit_half(b_hit_half),
        .b_dodge_half(b_dodge_half), .b_flee_half(b_flee_half),
        .b_msg(b_msg), .b_last_dmg(b_last_dmg), .reward_gold(b_reward_gold),
        .enemy_enraged(b_enemy_enraged), .enemy_charging(b_enemy_charging),
        .enemy_stunned(b_enemy_stunned),
        .is_ambush(b_is_ambush),
        .enemy_hits_left(b_hits_left), .enemy_max_hits(b_max_hits),
        .boss_defeated(boss_defeated), .anim_tick(anim_tick),
        .battle_rgb(battle_rgb)
    );

    wire        ov_active;
    wire [11:0] ov_rgb;
    overlay_renderer ov_rend_inst (
        .clk(clk), .rom_tick(rom_tick),
        .pixel_x(pixel_x), .pixel_y(pixel_y),
        .game_state(game_state),
        .is_night(is_night),
        .hardcore_mode(hardcore_mode),
        .money(money), .level(level), .lives(lives),
        .shop_is_gear(shop_is_gear), .shop_sel(shop_sel),
        .inv_bread(inv_bread), .inv_soap(inv_soap),
        .inv_smoke(inv_smoke), .inv_energy(inv_energy), .inv_syringe(inv_syringe),
        .eq_weapon(eq_weapon), .eq_armor(eq_armor), .eq_boots(eq_boots),
        .wanted_level(wanted_level), .store_cd(store_cd), .has_vip_pass(has_vip_pass),
        .evo_sel(evo_sel), .evo_info_open(evo_info_open),
        .player_class(player_class), .super_class(super_class),
        .active_npc_idx(active_npc_idx),
        .company_cd(company_cd),
        .lp_is_steal(lp_is_steal), .lp_stage(lp_stage), .lp_target(lp_target), .lp_cursor(lp_cursor),
        .lp_timer(lp_timer), .lp_half(lp_half),
        .win_min(win_min), .win_sec(win_sec), .victory_rank(victory_rank),
        .minimap_en(minimap_en), .city_unlocked(city_unlocked),
        .player_x(player_x), .player_y(player_y),
        .trash_ready_mask(trash_ready_mask),
        .npc_alive_mask(npc_alive_mask),
        .npc_x_flat(npc_x_flat), .npc_y_flat(npc_y_flat),
        .npc_aggro_mask(npc_aggro_mask),
        .anim_tick(anim_tick),
        .ov_active(ov_active), .ov_rgb(ov_rgb)
    );

    // -------------------------------------------------------------------------
    // 2. World Coordinates & 60x45 City Map Lookup
    // -------------------------------------------------------------------------
    wire [10:0] world_x = {1'b0, pixel_x} + cam_x;
    wire [10:0] world_y = {1'b0, pixel_y} + cam_y;
    wire [5:0]  tile_x  = world_x[10:5];
    wire [5:0]  tile_y  = world_y[10:5];
    wire [4:0]  tx      = world_x[4:0];
    wire [4:0]  ty      = world_y[4:0];

    wire [4:0] tile_type;
    city_map map_rend (
        .tile_x(tile_x), .tile_y(tile_y), .city_unlocked(city_unlocked),
        .is_yakuza(super_class == 3'd3),
        .tile_type(tile_type), .is_solid()
    );

    wire [4:0] tx_wave = tx + {anim_tick, 3'd0};
    reg [11:0] bg_rgb;
    always @(*) begin
        case (tile_type)
            T_WATER:        bg_rgb = ((ty == 5'd7 || ty == 5'd16 || ty == 5'd25) && tx_wave[3:2] == 2'b01) ? 12'h8FF :
                                     (ty[2] && tx_wave[3:1] == 3'b100) ? 12'h6DF : 12'h3BD;
            T_GRASS:        bg_rgb = ((tx == 5'd5 || tx == 5'd21) && ty == 5'd12) ? 12'hFE5 :
                                     ((tx[2] ^ ty[2]) && ty[1]) ? 12'h273 : 12'h394;
            T_SIDEWALK:     bg_rgb = (tx == 5'd0 || ty == 5'd0) ? COLOR_PAVE_LINE :
                                     (tx == 5'd31 || ty == 5'd31) ? 12'hAAA : COLOR_SIDEWALK;
            T_SLUM_GND:     bg_rgb = ((tx == 5'd7 && ty == 5'd11) || (tx == 5'd22 && ty == 5'd24)) ? 12'h321 :
                                     ((tx[2] ^ ty[3]) ? 12'h543 : 12'h654);
            T_DIRT:         bg_rgb = (tx[3] ^ ty[2]) ? 12'h753 : 12'h864;
            T_WALL:         bg_rgb = (ty[2] == 1'b0 || (tx[3] == 1'b0 && ty[2:1] != 2'b00)) ? 12'hAAA : 12'h733;
            T_GATE:         bg_rgb = city_unlocked ? ((ty <= 5'd1 || ty >= 5'd30) ? 12'h2C4 : COLOR_ROAD) :
                                                     ((tx >= 5'd12 && tx <= 5'd19) ? (((tx[2] ^ ty[2])) ? 12'hE22 : 12'hFD0) : 12'h556);
            T_SHOWER: begin
                if (tile_x >= 6'd20) begin
                    // Giant 6x4 City Plaza Fountain (x=26..31, y=15..18)
                    if ((tile_x == 6'd26 && tx <= 5'd3) || (tile_x == 6'd31 && tx >= 5'd28) ||
                        (tile_y == 6'd15 && ty <= 5'd3) || (tile_y == 6'd18 && ty >= 5'd28))
                        bg_rgb = 12'hDDD;
                    else if ((tile_x == 6'd26 && tx == 5'd4) || (tile_x == 6'd31 && tx == 5'd27) ||
                             (tile_y == 6'd15 && ty == 5'd4) || (tile_y == 6'd18 && ty == 5'd27))
                        bg_rgb = 12'h9AA;
                    else if ((tile_x == 6'd28 || tile_x == 6'd29) && (tile_y == 6'd16 || tile_y == 6'd17) &&
                             (tile_x == 6'd28 ? tx >= 5'd16 : tx <= 5'd15) &&
                             (tile_y == 6'd16 ? ty >= 5'd16 : ty <= 5'd15))
                        bg_rgb = ((tile_x == 6'd28 ? tx >= 5'd26 : tx <= 5'd5) &&
                                  (tile_y == 6'd16 ? ty >= 5'd26 : ty <= 5'd5)) ?
                                 (anim_tick[0] ? 12'hFFF : 12'h5EF) : 12'hEEF;
                    else if ((tx[2] ^ ty[2]) == anim_tick[0]) bg_rgb = 12'h6EF;
                    else bg_rgb = 12'h29E;
                end else begin
                    if (tx == 5'd0 || tx == 5'd31 || ty == 5'd0 || ty == 5'd31) bg_rgb = 12'h28A;
                    else if (ty >= 5'd4 && ty <= 5'd8 && tx >= 5'd12 && tx <= 5'd19) bg_rgb = 12'hDDD;
                    else if ((tx == 5'd11 || tx == 5'd15 || tx == 5'd20) && ty >= 5'd10 && ty[2] == anim_tick[0]) bg_rgb = 12'h2AF;
                    else bg_rgb = 12'h7EF;
                end
            end
            T_SHACK: begin
                if (tile_y == 6'd4 || tile_y == 6'd25 || tile_y == 6'd29)
                    bg_rgb = (ty == 5'd31) ? 12'h321 : (tx[1] ^ ty[2]) ? 12'h843 : 12'h532;
                else if (tx == 5'd0 || tx == 5'd31 || ty == 5'd31) bg_rgb = 12'h321;
                else if (tx >= 5'd10 && tx <= 5'd21 && ty >= 5'd10 && ty <= 5'd19)
                    bg_rgb = (tx == 5'd15 || ty == 5'd14) ? 12'h321 : (is_night ? 12'hFD5 : 12'h468);
                else bg_rgb = ty[2] ? 12'h642 : 12'h531;
            end
            T_SHACK_DOOR: begin
                if (ty <= 5'd4 || tx <= 5'd3 || tx >= 5'd28) bg_rgb = 12'h532;
                else if (tx >= 5'd8 && tx <= 5'd23 && ty >= 5'd8)
                    bg_rgb = (tx == 5'd20 && ty == 5'd18) ? 12'hFD0 : (tx[2] ? 12'h421 : 12'h321);
                else bg_rgb = 12'h642;
            end
            T_ROAD_H: begin
                if (((tile_y == 6'd3 || tile_y == 6'd20 || tile_y == 6'd36) && ty <= 5'd1) ||
                    ((tile_y == 6'd4 || tile_y == 6'd21 || tile_y == 6'd37) && ty >= 5'd30)) bg_rgb = 12'hEEE;
                else if ((((tile_y == 6'd3 || tile_y == 6'd20 || tile_y == 6'd36) && ty >= 5'd30) ||
                          ((tile_y == 6'd4 || tile_y == 6'd21 || tile_y == 6'd37) && ty <= 5'd1)) && (tx[4] == 1'b0)) bg_rgb = COLOR_ROAD_LINE;
                else bg_rgb = COLOR_ROAD;
            end
            T_ROAD_V: begin
                if (((tile_x == 6'd22 || tile_x == 6'd38 || tile_x == 6'd52) && tx <= 5'd1) ||
                    ((tile_x == 6'd23 || tile_x == 6'd39 || tile_x == 6'd53) && tx >= 5'd30)) bg_rgb = 12'hEEE;
                else if ((((tile_x == 6'd22 || tile_x == 6'd38 || tile_x == 6'd52) && tx >= 5'd30) ||
                          ((tile_x == 6'd23 || tile_x == 6'd39 || tile_x == 6'd53) && tx <= 5'd1)) && (ty[4] == 1'b0)) bg_rgb = COLOR_ROAD_LINE;
                else bg_rgb = COLOR_ROAD;
            end
            T_ROAD_X:       bg_rgb = ((tx <= 5'd1 || tx >= 5'd30) && (ty <= 5'd1 || ty >= 5'd30)) ? 12'h888 : COLOR_ROAD;
            T_RAIL:         bg_rgb = ((ty >= 5'd4 && ty <= 5'd7) || (tx[3:0] < 4'd2 && ty <= 5'd14)) ? 12'h444 : 12'hAAA;
            T_HOUSE_S: begin
                if (tile_y == 6'd24 || tile_y == 6'd31 || tile_y == 6'd39) bg_rgb = (ty >= 5'd29) ? 12'h621 : (tx[2] ^ ty[2]) ? 12'hB43 : 12'h932;
                else if (tx == 5'd0 || tx == 5'd31 || ty == 5'd31) bg_rgb = 12'h864;
                else if (((tx >= 5'd6 && tx <= 5'd12) || (tx >= 5'd19 && tx <= 5'd25)) && (ty >= 5'd8 && ty <= 5'd18))
                    bg_rgb = (tx == 5'd9 || tx == 5'd22 || ty == 5'd13) ? 12'h642 : (is_night ? 12'hFE6 : 12'h9DF);
                else if (((tx >= 5'd6 && tx <= 5'd12) || (tx >= 5'd19 && tx <= 5'd25)) && ty == 5'd19)
                    bg_rgb = 12'h293;
                else bg_rgb = 12'hEDC;
            end
            T_HOUSE_DOOR: begin
                if (ty <= 5'd4 || tx <= 5'd3 || tx >= 5'd28) bg_rgb = 12'h932;
                else if (tx >= 5'd8 && tx <= 5'd23 && ty >= 5'd10)
                    bg_rgb = (tx == 5'd20 && ty == 5'd20) ? 12'hFD0 : 12'h742;
                else bg_rgb = 12'hEDC;
            end
            T_MANSION: begin
                if (tile_y == 6'd23) bg_rgb = (ty == 5'd30) ? 12'hFD0 : (tx[1] ^ ty[1]) ? 12'h446 : 12'h335;
                else if (tx == 5'd0 || tx == 5'd31 || ty == 5'd31) bg_rgb = 12'h754;
                else if (((tx >= 5'd5 && tx <= 5'd11) || (tx >= 5'd20 && tx <= 5'd26)) && (ty >= 5'd6 && ty <= 5'd22))
                    bg_rgb = (ty == 5'd14 || tx == 5'd8 || tx == 5'd23) ? 12'hFD2 : (is_night ? 12'hFC6 : 12'h7AE);
                else bg_rgb = 12'hDB9;
            end
            T_MANSION_DOOR: begin
                if (ty <= 5'd4 || tx <= 5'd2 || tx >= 5'd29) bg_rgb = 12'h335;
                else if (tx >= 5'd6 && tx <= 5'd25 && ty >= 5'd8)
                    bg_rgb = (tx == 5'd15 || tx == 5'd16 || (ty == 5'd18 && (tx == 5'd13 || tx == 5'd18))) ? 12'hFD0 : 12'h632;
                else bg_rgb = 12'hDB9;
            end
            T_STORE: begin
                if (tile_y == 6'd31) bg_rgb = (ty >= 5'd28) ? 12'h334 : tx[2] ? 12'hD22 : COLOR_WHITE;
                else if (tx >= 5'd4 && tx <= 5'd27 && ty >= 5'd8 && ty <= 5'd24)
                    bg_rgb = (ty == 5'd16) ? 12'hC92 : (is_night ? 12'h94F : 12'h6CF);
                else bg_rgb = 12'hDDE;
            end
            T_STORE_DOOR: begin
                if (ty <= 5'd7) bg_rgb = tx[2] ? (is_night ? 12'h92D : 12'h2B5) : COLOR_GOLD;
                else if (tx >= 5'd6 && tx <= 5'd25 && ty >= 5'd10)
                    bg_rgb = (tx == 5'd15 || tx == 5'd16) ? 12'hFD0 : 12'h4DF;
                else bg_rgb = 12'hDDE;
            end
            T_HOSPITAL: begin
                if (ty == 5'd0 || ty == 5'd31) bg_rgb = 12'hBCC;
                else if (((tx >= 5'd5 && tx <= 5'd11) || (tx >= 5'd20 && tx <= 5'd26)) && (ty >= 5'd8 && ty <= 5'd20))
                    bg_rgb = (ty == 5'd14) ? 12'hEFF : 12'h7CE;
                else bg_rgb = 12'hEFF;
            end
            T_HOSP_CROSS:   bg_rgb = ((tx >= 5'd11 && tx <= 5'd20 && ty >= 5'd4 && ty <= 5'd27) ||
                                      (ty >= 5'd11 && ty <= 5'd20 && tx >= 5'd4 && tx <= 5'd27)) ? 12'hE11 : 12'hEFF;
            T_HOSP_HELI:    bg_rgb = ((tx >= 5'd7 && tx <= 5'd10 && ty >= 5'd6 && ty <= 5'd25) ||
                                      (tx >= 5'd21 && tx <= 5'd24 && ty >= 5'd6 && ty <= 5'd25) ||
                                      (ty >= 5'd14 && ty <= 5'd17 && tx >= 5'd7 && tx <= 5'd24) ||
                                      (tx == 5'd2 || tx == 5'd29 || ty == 5'd2 || ty == 5'd29)) ? 12'hFE2 : 12'h556;
            T_HOSP_DOOR:    bg_rgb = (ty < 5'd8) ? (tx[2] ? 12'h1B5 : 12'hEFF) :
                                     (tx >= 5'd7 && tx <= 5'd24 && ty >= 5'd10) ? ((tx == 5'd15 || tx == 5'd16) ? 12'h245 : 12'h5CE) : 12'hEFF;
            T_OFFICE: begin
                if (ty <= 5'd3) bg_rgb = 12'hFD0;
                else if (tx[2:0] <= 3'd2 && ty >= 5'd5 && ty <= 5'd27) bg_rgb = (tx[2:0] == 3'd1) ? 12'hFFF : 12'hDDD;
                else if (ty >= 5'd28) bg_rgb = 12'hAAA;
                else if (ty >= 5'd10 && ty <= 5'd22 && tx >= 5'd3) bg_rgb = 12'h247;
                else bg_rgb = 12'h468;
            end
            T_OFFICE_DOOR: begin
                if (ty <= 5'd5) bg_rgb = 12'hFD0;
                else if (tx >= 5'd6 && tx <= 5'd25 && ty >= 5'd8)
                    bg_rgb = (tx == 5'd15 || tx == 5'd16 || ty == 5'd8) ? 12'hFD0 : 12'h922;
                else bg_rgb = 12'hEEE;
            end
            T_COMPANY: begin
                if (tx == 5'd0 || tx == 5'd31 || ty == 5'd0 || ty == 5'd31) bg_rgb = 12'hC92;
                else if (ty == 5'd15 || ty == 5'd16) bg_rgb = 12'h223;
                else if ((tx >= 5'd4 && tx <= 5'd13) || (tx >= 5'd18 && tx <= 5'd27))
                    bg_rgb = (ty >= 5'd4 && ty <= 5'd12 || ty >= 5'd19 && ty <= 5'd27) ? (is_night ? 12'hFE8 : 12'h59D) : 12'h346;
                else bg_rgb = 12'h235;
            end
            T_COMPANY_DOOR: begin
                if (ty <= 5'd5) bg_rgb = 12'hFD0;
                else if (tx >= 5'd6 && tx <= 5'd25 && ty >= 5'd8)
                    bg_rgb = (tx == 5'd15 || tx == 5'd16) ? 12'hFD0 : 12'h58B;
                else bg_rgb = 12'h223;
            end
            T_MAFIA_WALL: begin
                if (ty == 5'd0 || ty == 5'd31 || tx == 5'd0 || tx == 5'd31) bg_rgb = 12'h301;
                else if (ty[2:0] == 3'd0 || (ty[3] ? (tx[3:0] == 4'd0) : (tx[3:0] == 4'd8))) bg_rgb = 12'h201;
                else bg_rgb = 12'h612;
            end
            T_MAFIA_GATE: begin
                if (super_class == 3'd3) begin
                    if (ty <= 5'd3 || ty >= 5'd28) bg_rgb = 12'h912;
                    else bg_rgb = ((tx[1] ^ ty[1]) && ty[2:0] == 3'd3) ? 12'h543 : 12'h432;
                end else begin
                    if (tx >= 5'd10 && tx <= 5'd21)
                        bg_rgb = (ty[2:0] == 3'd2 || ty[2:0] == 3'd5) ? 12'hF22 : 12'h212;
                    else
                        bg_rgb = (ty[2] ^ tx[2]) ? 12'h412 : 12'h311;
                end
            end
            T_GEAR_SHOP: begin
                if (tile_y == 6'd7) bg_rgb = (ty >= 5'd28) ? 12'h223 : tx[2] ? 12'h952 : 12'hD83;
                else if (tx >= 5'd5 && tx <= 5'd26 && ty >= 5'd8 && ty <= 5'd23)
                    bg_rgb = (ty == 5'd15) ? 12'hFA2 : (is_night ? 12'hE73 : 12'h468);
                else bg_rgb = (tx == 5'd0 || tx == 5'd31 || ty == 5'd31) ? 12'h334 : 12'h766;
            end
            T_GEAR_DOOR: begin
                if (ty <= 5'd7) bg_rgb = tx[2] ? 12'hD72 : COLOR_GOLD;
                else if (tx >= 5'd6 && tx <= 5'd25 && ty >= 5'd10)
                    bg_rgb = (tx == 5'd15 || tx == 5'd16) ? COLOR_GOLD : 12'h632;
                else bg_rgb = 12'h766;
            end
            default:        bg_rgb = COLOR_SIDEWALK;
        endcase
    end

    // -------------------------------------------------------------------------
    // 3. 8 Trash Cans / Big City Dumpsters, 8 Dynamic NPCs & Class Sprite
    // -------------------------------------------------------------------------
    wire [10:0] trash_x_arr [0:7];
    wire [10:0] trash_y_arr [0:7];
    assign trash_x_arr[0] = 11'd128;  assign trash_y_arr[0] = 11'd320;
    assign trash_x_arr[1] = 11'd224;  assign trash_y_arr[1] = 11'd960;
    assign trash_x_arr[2] = 11'd480;  assign trash_y_arr[2] = 11'd448;
    assign trash_x_arr[3] = 11'd480;  assign trash_y_arr[3] = 11'd1024;
    assign trash_x_arr[4] = 11'd656;  assign trash_y_arr[4] = 11'd256;
    assign trash_x_arr[5] = 11'd656;  assign trash_y_arr[5] = 11'd1056;
    assign trash_x_arr[6] = 11'd1536; assign trash_y_arr[6] = 11'd160;
    assign trash_x_arr[7] = 11'd1504; assign trash_y_arr[7] = 11'd1200;

    wire [10:0] near_tx = trash_x_arr[near_trash_idx];
    wire [10:0] near_ty = trash_y_arr[near_trash_idx];

    reg        hit_trash;
    reg [2:0]  hit_idx;
    reg [10:0] hit_tx, hit_ty;
    integer    ti;
    always @(*) begin
        hit_trash = 1'b0; hit_idx = 3'd0; hit_tx = 11'd0; hit_ty = 11'd0;
        for (ti = 0; ti < 8; ti = ti + 1) begin
            if (!hit_trash && ((ti < 4) || city_unlocked) &&
                (world_x >= trash_x_arr[ti]) && (world_x < trash_x_arr[ti] + ((ti >= 4) ? 11'd48 : 11'd32)) &&
                (world_y >= trash_y_arr[ti]) && (world_y < trash_y_arr[ti] + 11'd44)) begin
                hit_trash = 1'b1; hit_idx = ti[2:0]; hit_tx = trash_x_arr[ti]; hit_ty = trash_y_arr[ti];
            end
        end
    end

    wire [5:0] tx_rel = world_x - hit_tx;
    wire [5:0] ty_rel = world_y - hit_ty;

    reg        trash_opaque;
    reg [11:0] trash_rgb;
    always @(*) begin
        trash_opaque = 1'b0; trash_rgb = COLOR_BLACK;
        if (hit_trash) begin
            if (hit_idx >= 3'd4) begin
                // Big City Dumpster (48x44 px, blue/gold industrial bin)
                if (in_range && (hit_idx == near_trash_idx) && !near_npc && !near_shower && !near_fountain && !near_hospital &&
                    !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && !near_mansion && !near_office && !near_mafia_gate &&
                    (tx_rel == 6'd0 || tx_rel == 6'd47 || ty_rel == 6'd0 || ty_rel == 6'd43)) begin
                    trash_opaque = 1'b1; trash_rgb = can_loot ? COLOR_GOLD : COLOR_RED;
                end else if (ty_rel >= 6'd1 && ty_rel <= 6'd4 && ((tx_rel >= 6'd8 && tx_rel <= 6'd16) || (tx_rel >= 6'd31 && tx_rel <= 6'd39))) begin
                    trash_opaque = 1'b1; trash_rgb = 12'h222;
                end else if (ty_rel >= 6'd5 && ty_rel <= 6'd11 && tx_rel >= 6'd1 && tx_rel <= 6'd46) begin
                    trash_opaque = 1'b1; trash_rgb = trash_ready_mask[hit_idx] ? 12'h259 : 12'h345;
                end else if (ty_rel >= 6'd12 && ty_rel <= 6'd42 && tx_rel >= 6'd3 && tx_rel <= 6'd44) begin
                    trash_opaque = 1'b1;
                    if (ty_rel >= 6'd15 && ty_rel <= 6'd17)
                        trash_rgb = trash_ready_mask[hit_idx] ? 12'hFD0 : 12'h555; // Gold city stripe
                    else if (tx_rel == 6'd12 || tx_rel == 6'd23 || tx_rel == 6'd34)
                        trash_rgb = trash_ready_mask[hit_idx] ? 12'h136 : 12'h233;
                    else
                        trash_rgb = trash_ready_mask[hit_idx] ? 12'h26A : 12'h344;
                end else if (ty_rel == 6'd43 && tx_rel >= 6'd4 && tx_rel <= 6'd43) begin
                    trash_opaque = 1'b1; trash_rgb = 12'h111;
                end
            end else begin
                // Slum Small Trash Can (32x44 px)
                if (in_range && (hit_idx == near_trash_idx) && !near_npc && !near_shower && !near_fountain && !near_hospital &&
                    !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && !near_mansion && !near_office && !near_mafia_gate &&
                    (tx_rel == 6'd0 || tx_rel == 6'd31 || ty_rel == 6'd0 || ty_rel == 6'd43)) begin
                    trash_opaque = 1'b1; trash_rgb = can_loot ? COLOR_GOLD : COLOR_RED;
                end else if (ty_rel >= 6'd1 && ty_rel <= 6'd3 && tx_rel >= 6'd12 && tx_rel <= 6'd19) begin
                    trash_opaque = 1'b1; trash_rgb = 12'h222;
                end else if (ty_rel >= 6'd4 && ty_rel <= 6'd9 && tx_rel >= 6'd1 && tx_rel <= 6'd30) begin
                    trash_opaque = 1'b1; trash_rgb = trash_ready_mask[hit_idx] ? 12'h467 : 12'h345;
                end else if (ty_rel >= 6'd10 && ty_rel <= 6'd42 && tx_rel >= 6'd3 && tx_rel <= 6'd28) begin
                    trash_opaque = 1'b1;
                    trash_rgb    = (tx_rel == 6'd8 || tx_rel == 6'd15 || tx_rel == 6'd22) ?
                                   (trash_ready_mask[hit_idx] ? 12'h153 : 12'h233) :
                                   (trash_ready_mask[hit_idx] ? 12'h274 : 12'h344);
                end else if (ty_rel == 6'd43 && tx_rel >= 6'd4 && tx_rel <= 6'd27) begin
                    trash_opaque = 1'b1; trash_rgb = 12'h111;
                end
            end
        end
    end

    wire [10:0] npc_x_arr [0:9];
    wire [10:0] npc_y_arr [0:9];
    genvar ni_g;
    generate
        for (ni_g = 0; ni_g < 10; ni_g = ni_g + 1) begin : gen_npc_unpack
            assign npc_x_arr[ni_g] = npc_x_flat[ni_g*11 +: 11];
            assign npc_y_arr[ni_g] = npc_y_flat[ni_g*11 +: 11];
        end
    endgenerate
    wire [10:0] near_nx = npc_x_arr[near_npc_idx];
    wire [10:0] near_ny = npc_y_arr[near_npc_idx];

    reg        hit_npc, hit_aggro;
    reg [3:0]  hit_npc_idx;
    reg [10:0] hit_nx, hit_ny, agg_nx, agg_ny;
    integer    ni;
    always @(*) begin
        hit_npc = 1'b0; hit_npc_idx = 4'd0; hit_nx = 11'd0; hit_ny = 11'd0;
        hit_aggro = 1'b0; agg_nx = 11'd0; agg_ny = 11'd0;
        for (ni = 0; ni < 10; ni = ni + 1) begin
            if (!hit_npc && npc_alive_mask[ni] &&
                (world_x >= npc_x_arr[ni]) && (world_x < npc_x_arr[ni] + 11'd24) &&
                (world_y >= npc_y_arr[ni]) && (world_y < npc_y_arr[ni] + 11'd32)) begin
                hit_npc = 1'b1; hit_npc_idx = ni[3:0]; hit_nx = npc_x_arr[ni]; hit_ny = npc_y_arr[ni];
            end
            if (!hit_aggro && npc_alive_mask[ni] && npc_aggro_mask[ni] &&
                (world_x >= npc_x_arr[ni] + 11'd6) && (world_x <= npc_x_arr[ni] + 11'd17) &&
                (world_y + 11'd17 >= npc_y_arr[ni]) && (world_y + 11'd2 <= npc_y_arr[ni])) begin
                hit_aggro = 1'b1; agg_nx = npc_x_arr[ni]; agg_ny = npc_y_arr[ni];
            end
        end
    end

    wire        agg_is_border = (world_x == agg_nx + 11'd6 || world_x == agg_nx + 11'd17 ||
                                 world_y + 11'd17 == agg_ny || world_y + 11'd2 == agg_ny);
    wire        agg_is_mark   = (world_x >= agg_nx + 11'd10 && world_x <= agg_nx + 11'd13) &&
                                ((world_y + 11'd14 >= agg_ny && world_y + 11'd8 <= agg_ny) ||
                                 (world_y + 11'd6 >= agg_ny  && world_y + 11'd4 <= agg_ny));
    wire [11:0] agg_rgb       = agg_is_border ? 12'hF33 : (agg_is_mark ? 12'hFF2 : 12'h400);

    wire in_world_player = (world_x >= player_x) && (world_x < player_x + 11'd24) &&
                           (world_y >= player_y) && (world_y < player_y + 11'd32);
    wire [10:0] wp_dx = world_x - player_x, wp_dy = world_y - player_y;
    wire [10:0] wn_dx = world_x - hit_nx,   wn_dy = world_y - hit_ny;

    wire [3:0] player_spr_id = boss_defeated          ? 4'd13 :
                               (super_class != 3'd0)  ? (4'd8 + {1'b0, super_class}) :
                               (player_class == 2'd0) ? 4'd0 :
                               (player_class == 2'd1) ? 4'd1 : 4'd2;
    wire [3:0] npc_spr_id    = (hit_npc_idx == 4'd0) ? 4'd3 :
                               (hit_npc_idx == 4'd1) ? 4'd4 :
                               (hit_npc_idx == 4'd2) ? 4'd3 :
                               (hit_npc_idx == 4'd3) ? 4'd2 :
                               (hit_npc_idx == 4'd4) ? 4'd6 :
                               (hit_npc_idx == 4'd5) ? 4'd8 :
                               (hit_npc_idx >= 4'd8) ? 4'd14 : 4'd5;

    wire [1:0] p_walk_f = player_walking ? anim_tick : 2'd0;
    wire       n_face_l = (hit_nx > player_x);
    wire [1:0] n_walk_f = npc_aggro_mask[hit_npc_idx] ? anim_tick : {1'b0, anim_tick[0]};

    wire        wspr_opaque;
    wire [11:0] wspr_rgb;
    player_sprite world_spr_inst (
        .clk(clk), .en(rom_tick),
        .class_id(in_world_player ? player_spr_id : npc_spr_id),
        .sx(in_world_player ? wp_dx[4:0] : (hit_npc ? wn_dx[4:0] : 5'd0)),
        .sy(in_world_player ? wp_dy[4:0] : (hit_npc ? wn_dy[4:0] : 5'd0)),
        .face_left(in_world_player ? player_face_left : n_face_l),
        .walk_frame(in_world_player ? p_walk_f : n_walk_f),
        .opaque(wspr_opaque), .rgb(wspr_rgb)
    );
    wire char_opaque = (in_world_player || hit_npc) && wspr_opaque;

    // -------------------------------------------------------------------------
    // 4. Shared Pixel Font ROM (Top HUD, Popups, Stats Modal, Minigame/Result)
    // -------------------------------------------------------------------------
    wire [3:0] hp_t  = dec_tens(hp), hp_o = hp - (hp_t * 4'd10);
    wire [3:0] mhp_t = dec_tens(max_hp), mhp_o = max_hp - (mhp_t * 4'd10);
    wire [3:0] cln_h = (cleanliness >= 7'd100) ? 4'd1 : 4'd0;
    wire [6:0] cln_r = (cleanliness >= 7'd100) ? (cleanliness - 7'd100) : cleanliness;
    wire [3:0] cln_t = dec_tens(cln_r), cln_o = cln_r - (cln_t * 4'd10);
    wire [3:0] lv_t  = dec_tens(level), lv_o = level - (lv_t * 4'd10);
    wire [3:0] pts_t = dec_tens({1'b0, stat_pts}), pts_o = stat_pts - (pts_t * 4'd10);

    wire [3:0] exp_h = (exp >= 8'd200) ? 4'd2 : (exp >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] exp_r = (exp >= 8'd200) ? (exp - 8'd200) : (exp >= 8'd100) ? (exp - 8'd100) : exp[6:0];
    wire [3:0] exp_t = dec_tens(exp_r), exp_o = exp_r - (exp_t * 4'd10);

    wire [3:0] exn_h = (exp_next >= 8'd200) ? 4'd2 : (exp_next >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] exn_r = (exp_next >= 8'd200) ? (exp_next - 8'd200) : (exp_next >= 8'd100) ? (exp_next - 8'd100) : exp_next[6:0];
    wire [3:0] exn_t = dec_tens(exn_r), exn_o = exn_r - (exn_t * 4'd10);

    wire [3:0] cd_t  = dec_tens({1'b0, near_trash_cd}), cd_o = near_trash_cd - (cd_t * 4'd10);
    wire [3:0] mcd_t = dec_tens(mansion_cd),             mcd_o = mansion_cd - (mcd_t * 4'd10);
    wire [3:0] wcd_t = dec_tens({1'b0, work_cd}),        wcd_o = work_cd - (wcd_t * 4'd10);

    wire [3:0] satk_t = dec_tens({3'd0, stat_atk}), satk_o = stat_atk - (satk_t * 4'd10);
    wire [3:0] dmg_t  = dec_tens(atk_dmg),          dmg_o  = atk_dmg - (dmg_t * 4'd10);
    wire [3:0] shp_t  = dec_tens({3'd0, stat_hp}),  shp_o  = stat_hp - (shp_t * 4'd10);
    wire [3:0] sspd_t = dec_tens({3'd0, stat_spd}), sspd_o = stat_spd - (sspd_t * 4'd10);
    wire [3:0] sluk_t = dec_tens({3'd0, stat_luk}), sluk_o = stat_luk - (sluk_t * 4'd10);

    wire [3:0] loot_h = (last_loot >= 8'd200) ? 4'd2 : (last_loot >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] loot_r = (last_loot >= 8'd200) ? (last_loot - 8'd200) : (last_loot >= 8'd100) ? (last_loot - 8'd100) : last_loot[6:0];
    wire [3:0] loot_t = dec_tens(loot_r), loot_o = loot_r - (loot_t * 4'd10);

    reg  [5:0] font_char;
    reg  [2:0] font_row, font_col;
    wire [4:0] font_row_bits;
    pixel_font font_inst (.clk(clk), .en(rom_tick), .char_code(font_char), .row(font_row), .row_bits(font_row_bits));
    wire font_pixel_on = (font_col <= 3'd4) ? font_row_bits[3'd4 - font_col] : 1'b0;

    // Top HUD text regions
    wire in_hud_hp_lbl = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd10  && pixel_x <= 10'd31);
    wire in_hud_hp_num = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd126 && pixel_x <= 10'd183);
    wire in_hud_cl_lbl = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd194 && pixel_x <= 10'd227);
    wire in_hud_cl_num = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd320 && pixel_x <= 10'd353);
    wire in_hud_lv_txt = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd360 && pixel_x <= 10'd417);
    wire in_hud_pt_txt = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd422 && pixel_x <= 10'd467);
    wire in_hud_lv_cnt = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd472 && pixel_x <= 10'd505);
    wire in_hud_wnt    = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd510 && pixel_x <= 10'd567);
    wire in_hud_badge  = (pixel_y >= 10'd4 && pixel_y <= 10'd17) && (pixel_x >= 10'd574 && pixel_x <= 10'd631);
    wire in_debt_txt   = (debt_banner > 2'd0) && (game_state == S_EXPLORE) &&
                         (pixel_x >= 10'd267 && pixel_x <= 10'd372) && (pixel_y >= 10'd40 && pixel_y <= 10'd53);

    // Stat Upgrade Modal & [B] ? Info Pages text regions
    wire in_st_hdr     = (game_state == S_STATS) && (pixel_x >= 10'd201 && pixel_x <= 10'd414) && (pixel_y >= 10'd86  && pixel_y <= 10'd99);
    wire in_st_qbtn    = (game_state == S_STATS) && (pixel_x >= 10'd444 && pixel_x <= 10'd509) && (pixel_y >= 10'd80  && pixel_y <= 10'd103);
    wire in_st_qtxt    = (game_state == S_STATS) && (pixel_x >= 10'd448 && pixel_x <= 10'd505) && (pixel_y >= 10'd85  && pixel_y <= 10'd98);
    wire in_st_exp     = (game_state == S_STATS) && (pixel_y >= 10'd108 && pixel_y <= 10'd121) &&
                         ((stat_info_page == 2'd0) ? (pixel_x >= 10'd255 && pixel_x <= 10'd384) : (pixel_x >= 10'd207 && pixel_x <= 10'd432));
    wire in_st_row0    = (game_state == S_STATS) && (pixel_y >= 10'd147 && pixel_y <= 10'd160) &&
                         ((stat_info_page == 2'd0) ? (pixel_x >= 10'd237 && pixel_x <= 10'd402) : (pixel_x >= 10'd164 && pixel_x <= 10'd473));
    wire in_st_row1    = (game_state == S_STATS) && (pixel_y >= 10'd199 && pixel_y <= 10'd212) &&
                         ((stat_info_page == 2'd0) ? (pixel_x >= 10'd237 && pixel_x <= 10'd402) : (pixel_x >= 10'd164 && pixel_x <= 10'd473));
    wire in_st_row2    = (game_state == S_STATS) && (pixel_y >= 10'd251 && pixel_y <= 10'd264) &&
                         ((stat_info_page == 2'd0) ? (pixel_x >= 10'd237 && pixel_x <= 10'd402) : (pixel_x >= 10'd164 && pixel_x <= 10'd473));
    wire in_st_row3    = (game_state == S_STATS) && (pixel_y >= 10'd303 && pixel_y <= 10'd316) &&
                         ((stat_info_page == 2'd0) ? (pixel_x >= 10'd237 && pixel_x <= 10'd402) : (pixel_x >= 10'd164 && pixel_x <= 10'd473));
    wire in_st_ftr     = (game_state == S_STATS) && (pixel_x >= 10'd171 && pixel_x <= 10'd468) && (pixel_y >= 10'd360 && pixel_y <= 10'd373);

    // Minigame & Result text regions
    wire in_mg_prompt  = (game_state == S_MINIGAME) && (pixel_x >= 10'd279 && pixel_x <= 10'd360) && (pixel_y >= 10'd176 && pixel_y <= 10'd189);
    wire in_mg_win     = (game_state == S_RESULT) && (last_loot > 8'd0)  && (pixel_x >= 10'd262 && pixel_x <= 10'd377) && (pixel_y >= 10'd168 && pixel_y <= 10'd195);
    wire in_mg_miss    = (game_state == S_RESULT) && (last_loot == 8'd0) && (pixel_x >= 10'd291 && pixel_x <= 10'd348) && (pixel_y >= 10'd176 && pixel_y <= 10'd189);

    // Proximity popup priority
    wire pop_is_npc      = (game_state == S_EXPLORE) && near_npc;
    wire pop_is_shower   = (game_state == S_EXPLORE) && !near_npc && near_shower;
    wire pop_is_hosp     = (game_state == S_EXPLORE) && !near_npc && !near_shower && near_hospital;
    wire pop_is_fountain = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && near_fountain;
    wire pop_is_gate     = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && near_gate;
    wire pop_is_store    = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && near_store;
    wire pop_is_gear     = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && near_gear_shop;
    wire pop_is_company  = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && near_company;
    wire pop_is_work     = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && !near_company && near_work;
    wire pop_is_mansion  = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && near_mansion;
    wire pop_is_office   = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && !near_mansion && near_office;
    wire pop_is_mafia    = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && !near_mansion && !near_office && near_mafia_gate;
    wire pop_is_trash    = (game_state == S_EXPLORE) && !near_npc && !near_shower && !near_hospital && !near_fountain && !near_gate && !near_store && !near_gear_shop && !near_company && !near_work && !near_mansion && !near_office && !near_mafia_gate && in_range;

    wire in_npc_txt  = pop_is_npc && (world_x >= near_nx - 11'd41) && (world_x <= near_nx + 11'd64) && (world_y >= near_ny - 11'd21) && (world_y <= near_ny - 11'd8);
    wire in_shw_txt  = pop_is_shower && (world_y >= 11'd299) && (world_y <= 11'd312) &&
                       ((money >= 14'd15) ? (world_x >= 11'd169 && world_x <= 11'd310) : (world_x >= 11'd193 && world_x <= 11'd286));
    wire in_fnt_txt  = pop_is_fountain && (world_y >= 11'd528) && (world_y <= 11'd541) &&
                       ((money >= 14'd25) ? (world_x >= 11'd857 && world_x <= 11'd998) : (world_x >= 11'd881 && world_x <= 11'd974));
    wire in_hsp_txt  = pop_is_hosp && (world_y >= 11'd395) && (world_y <= 11'd408) &&
                       ((hp >= max_hp && !poisoned && sp >= 4'd10) ? (world_x >= 11'd903 && world_x <= 11'd984) :
                        (money >= 14'd15) ? (world_x >= 11'd879 && world_x <= 11'd1008) : (world_x >= 11'd897 && world_x <= 11'd990));
    wire in_gat_txt  = pop_is_gate && (world_y >= 11'd635) && (world_y <= 11'd648) &&
                       ((money >= 14'd20) ? (world_x >= 11'd551 && world_x <= 11'd632) : (world_x >= 11'd545 && world_x <= 11'd638));

    wire        mns_is_shk     = (player_x < 11'd608);
    wire        mns_is_mansion = (player_x >= 11'd980) && (player_x <= 11'd1230) && (player_y < 11'd940);
    wire [10:0] heist_ax       = mns_is_shk             ? 11'd368  :
                                 mns_is_mansion         ? 11'd1072 :
                                 (player_y >= 11'd1185) ? ((player_x < 11'd1440) ? 11'd1072 : 11'd1808) :
                                 (player_y >= 11'd940)  ? 11'd1392 :
                                 (player_x < 11'd980)   ? 11'd880  : 11'd1392;
    wire [10:0] heist_ay       = mns_is_shk             ? 11'd272  :
                                 mns_is_mansion         ? 11'd752  :
                                 (player_y >= 11'd1185) ? 11'd1264 :
                                 (player_y >= 11'd940)  ? 11'd1104 : 11'd784;
    wire [10:0] work_ax        = (player_y < 11'd420)  ? 11'd1136 : (player_y < 11'd920) ? 11'd1424 : 11'd1456;
    wire [10:0] work_ay        = (player_y < 11'd420)  ? 11'd240  : (player_y < 11'd920) ? 11'd592  : 11'd1264;

    wire in_str_txt  = pop_is_store   && (world_y >= 11'd1067) && (world_y <= 11'd1080) && (world_x >= 11'd827  && world_x <= 11'd932);
    wire in_gear_txt = pop_is_gear    && (world_y >= 11'd203)  && (world_y <= 11'd216)  && (world_x >= 11'd1531 && world_x <= 11'd1636);
    wire in_cmp_txt  = pop_is_company && (world_y >= 11'd395)  && (world_y <= 11'd408)  && (world_x >= 11'd1339 && world_x <= 11'd1444);
    wire in_wrk_txt  = pop_is_work    && (world_y >= work_ay - 11'd37)  && (world_y <= work_ay - 11'd24)  && (world_x >= work_ax - 11'd53  && world_x <= work_ax + 11'd52);
    wire in_mns_txt  = pop_is_mansion && (world_y >= heist_ay - 11'd37) && (world_y <= heist_ay - 11'd24) && (world_x >= heist_ax - 11'd53 && world_x <= heist_ax + 11'd52);
    wire in_ofc_txt  = pop_is_office  && (world_y >= 11'd459) && (world_y <= 11'd472) && (world_x >= 11'd1743 && world_x <= 11'd1872);
    wire in_maf_txt  = pop_is_mafia   && (world_y >= 11'd884) && (world_y <= 11'd897) && (world_x >= 11'd1647 && world_x <= 11'd1776);
    wire in_cd_text  = pop_is_trash && (near_trash_cd > 6'd0) && (world_x >= near_tx - 11'd1) && (world_x <= near_tx + 11'd32) && (world_y >= near_ty - 11'd31) && (world_y <= near_ty - 11'd18);
    wire in_rdy_text = pop_is_trash && (near_trash_cd == 6'd0) && (world_x >= near_tx - 11'd1) && (world_x <= near_tx + 11'd32) && (world_y >= near_ty - 11'd21) && (world_y <= near_ty - 11'd8);
    wire in_quest_bar = (game_state == S_EXPLORE) && (pixel_y >= 10'd458);
    wire in_quest_txt = in_quest_bar && (pixel_x >= 10'd104 && pixel_x <= 10'd533) && (pixel_y >= 10'd462 && pixel_y <= 10'd475);

    reg        txt_highlight_gold;
    reg [10:0] txt_x_off, txt_y_off;
    integer    ci;

    always @(*) begin
        font_char = CH_SPACE; font_row = 3'd0; font_col = 3'd7;
        txt_highlight_gold = 1'b0; txt_x_off = 11'd0; txt_y_off = 11'd0;

        if (in_hud_hp_lbl) begin
            txt_x_off = {1'b0, pixel_x - 10'd10}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            if      (txt_x_off <= 11'd9)                      begin font_char = CH_H; font_col = (txt_x_off - 11'd0)  >> 1; end
            else if (txt_x_off >= 11'd12 && txt_x_off <= 11'd21) begin font_char = CH_P; font_col = (txt_x_off - 11'd12) >> 1; end
        end else if (in_hud_hp_num) begin
            txt_x_off = {1'b0, pixel_x - 10'd126}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=(hp_t==0)?CH_SPACE:{2'd0,hp_t}; 1:font_char={2'd0,hp_o}; 2:font_char=CH_SLASH; 3:font_char={2'd0,mhp_t}; 4:font_char={2'd0,mhp_o}; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_cl_lbl) begin
            txt_x_off = {1'b0, pixel_x - 10'd194}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 3; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_C; 1:font_char=CH_L; 2:font_char=CH_N; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_cl_num) begin
            txt_x_off = {1'b0, pixel_x - 10'd320}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 3; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=(cln_h==0)?CH_SPACE:{2'd0,cln_h}; 1:font_char=(cln_h==0&&cln_t==0)?CH_SPACE:{2'd0,cln_t}; 2:font_char={2'd0,cln_o}; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_lv_txt) begin
            txt_x_off = {1'b0, pixel_x - 10'd360}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_L; 1:font_char=CH_V; 2:font_char=CH_COLON; 3:font_char=(lv_t==0)?CH_SPACE:{2'd0,lv_t}; 4:font_char={2'd0,lv_o}; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_pt_txt) begin
            txt_x_off = {1'b0, pixel_x - 10'd422}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_P; 1:font_char=CH_COLON; 2:font_char=(pts_t==0)?CH_SPACE:{2'd0,pts_t}; 3:font_char={2'd0,pts_o}; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_lv_cnt) begin
            txt_x_off = {1'b0, pixel_x - 10'd472}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 3; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_L; 1:font_char=CH_COLON; 2:font_char={4'd0,lives}; default:font_char=CH_SPACE; endcase
            end
        end else if (in_hud_wnt) begin
            txt_x_off = {1'b0, pixel_x - 10'd510}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                font_char = (ci[2:0] < wanted_level) ? CH_STAR : CH_SPACE;
            end
        end else if (in_hud_badge) begin
            txt_x_off = {1'b0, pixel_x - 10'd574}; txt_y_off = {1'b0, pixel_y - 10'd4}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (poisoned)          begin case (ci) 0:font_char=CH_P;1:font_char=CH_S;2:font_char=CH_N;3:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase end
                else if (grace_active) begin case (ci) 0:font_char=CH_S;1:font_char=CH_A;2:font_char=CH_F;3:font_char=CH_E;default:font_char=CH_SPACE; endcase end
                else if (hardcore_mode)begin case (ci) 0:font_char=CH_H;1:font_char=CH_C;2:font_char=CH_MINUS;3:font_char=is_night?CH_N:CH_D;default:font_char=CH_SPACE; endcase end
                else                   begin case (ci) 0:font_char=is_night?CH_N:CH_D;1:font_char=is_night?CH_I:CH_A;2:font_char=is_night?CH_G:CH_Y;3:font_char=is_night?CH_H:CH_SPACE;default:font_char=CH_SPACE; endcase end
            end
        end else if (in_debt_txt) begin
            txt_x_off = {1'b0, pixel_x - 10'd267}; txt_y_off = {1'b0, pixel_y - 10'd40}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_E;1:font_char=CH_M;2:font_char=CH_P;3:font_char=CH_T;4:font_char=CH_Y;5:font_char=CH_EXCL;7:font_char=CH_DLR;8:font_char=6'd0;default:font_char=CH_SPACE; endcase
            end
        end else if (in_st_hdr) begin
            txt_x_off = {1'b0, pixel_x - 10'd201}; txt_y_off = {1'b0, pixel_y - 10'd86}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 18; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (stat_info_page == 2'd0)
                    case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_A;3:font_char=CH_T;4:font_char=CH_S;6:font_char=CH_L;7:font_char=CH_V;8:font_char=CH_COLON;9:font_char=(lv_t==0)?CH_SPACE:{2'd0,lv_t};10:font_char={2'd0,lv_o};12:font_char=CH_P;13:font_char=CH_T;14:font_char=CH_S;15:font_char=CH_COLON;16:font_char=(pts_t==0)?CH_SPACE:{2'd0,pts_t};17:font_char={2'd0,pts_o};default:font_char=CH_SPACE; endcase
                else if (stat_info_page == 2'd1)
                    case (ci) 0:font_char=CH_QMARK;2:font_char=CH_S;3:font_char=CH_T;4:font_char=CH_A;5:font_char=CH_T;6:font_char=CH_S;8:font_char=CH_I;9:font_char=CH_N;10:font_char=CH_F;11:font_char=CH_O;13:font_char=CH_LBRK;14:font_char=6'd1;15:font_char=CH_SLASH;16:font_char=6'd2;17:font_char=CH_RBRK;default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:font_char=CH_QMARK;2:font_char=CH_C;3:font_char=CH_L;4:font_char=CH_A;5:font_char=CH_S;6:font_char=CH_S;8:font_char=CH_I;9:font_char=CH_N;10:font_char=CH_F;11:font_char=CH_O;13:font_char=CH_LBRK;14:font_char=6'd2;15:font_char=CH_SLASH;16:font_char=6'd2;17:font_char=CH_RBRK;default:font_char=CH_SPACE; endcase
            end
        end else if (in_st_qtxt) begin
            txt_x_off = {1'b0, pixel_x - 10'd448}; txt_y_off = {1'b0, pixel_y - 10'd85}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_B;2:font_char=CH_RBRK;3:font_char=CH_COLON;4:font_char=CH_QMARK;default:font_char=CH_SPACE; endcase
            end
        end else if (in_st_exp) begin
            txt_y_off = {1'b0, pixel_y - 10'd108}; font_row = txt_y_off[3:1];
            if (stat_info_page == 2'd0) begin
                txt_x_off = {1'b0, pixel_x - 10'd255};
                for (ci = 0; ci < 11; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_E;1:font_char=CH_X;2:font_char=CH_P;3:font_char=CH_COLON;4:font_char=(exp_h==0)?CH_SPACE:{2'd0,exp_h};5:font_char=(exp_h==0&&exp_t==0)?CH_SPACE:{2'd0,exp_t};6:font_char={2'd0,exp_o};7:font_char=CH_SLASH;8:font_char=(exn_h==0)?CH_SPACE:{2'd0,exn_h};9:font_char=(exn_h==0&&exn_t==0)?CH_SPACE:{2'd0,exn_t};10:font_char={2'd0,exn_o};default:font_char=CH_SPACE; endcase
                end
            end else if (stat_info_page == 2'd1) begin
                txt_x_off = {1'b0, pixel_x - 10'd207};
                for (ci = 0; ci < 19; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_A;3:font_char=CH_T;5:font_char=CH_E;6:font_char=CH_F;7:font_char=CH_F;8:font_char=CH_E;9:font_char=CH_C;10:font_char=CH_T;11:font_char=CH_S;13:font_char=CH_D;14:font_char=CH_E;15:font_char=CH_T;16:font_char=CH_A;17:font_char=CH_I;18:font_char=CH_L;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = {1'b0, pixel_x - 10'd207};
                for (ci = 0; ci < 19; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    if      (super_class == 3'd1) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_P;6:font_char=CH_H;7:font_char=CH_A;8:font_char=CH_N;9:font_char=CH_T;10:font_char=CH_O;11:font_char=CH_M;13:font_char=CH_T;14:font_char=CH_H;15:font_char=CH_I;16:font_char=CH_E;17:font_char=CH_F;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd2) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_S;6:font_char=CH_H;7:font_char=CH_O;8:font_char=CH_P;9:font_char=CH_L;10:font_char=CH_I;11:font_char=CH_F;12:font_char=CH_T;13:font_char=CH_E;14:font_char=CH_R;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd3) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_Y;6:font_char=CH_A;7:font_char=CH_K;8:font_char=CH_U;9:font_char=CH_Z;10:font_char=CH_A;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd4) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_C;6:font_char=CH_O;7:font_char=CH_R;8:font_char=CH_R;9:font_char=CH_U;10:font_char=CH_P;11:font_char=CH_T;13:font_char=CH_T;14:font_char=CH_Y;15:font_char=CH_C;16:font_char=CH_O;17:font_char=CH_O;18:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd1) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_T;6:font_char=CH_H;7:font_char=CH_I;8:font_char=CH_E;9:font_char=CH_F;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd2) case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_T;6:font_char=CH_H;7:font_char=CH_U;8:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    else                          case (ci) 0:font_char=CH_N;1:font_char=CH_O;2:font_char=CH_W;3:font_char=CH_COLON;5:font_char=CH_B;6:font_char=CH_E;7:font_char=CH_G;8:font_char=CH_G;9:font_char=CH_A;10:font_char=CH_R;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_st_row0) begin
            txt_y_off = {1'b0, pixel_y - 10'd147}; font_row = txt_y_off[3:1];
            if (stat_info_page == 2'd0) begin
                txt_x_off = {1'b0, pixel_x - 10'd237};
                for (ci = 0; ci < 14; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_A;1:font_char=CH_T;2:font_char=CH_K;3:font_char=CH_COLON;4:font_char=(satk_t==0)?CH_SPACE:{2'd0,satk_t};5:font_char={2'd0,satk_o};8:font_char=CH_D;9:font_char=CH_M;10:font_char=CH_G;11:font_char=CH_COLON;12:font_char=(dmg_t==0)?CH_SPACE:{2'd0,dmg_t};13:font_char={2'd0,dmg_o};default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = {1'b0, pixel_x - 10'd164};
                for (ci = 0; ci < 26; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    if (stat_info_page == 2'd1)
                        case (ci) 0:font_char=CH_A;1:font_char=CH_T;2:font_char=CH_K;3:font_char=CH_COLON;5:font_char=CH_PLUS;6:font_char=6'd1;8:font_char=CH_D;9:font_char=CH_M;10:font_char=CH_G;12:font_char=CH_PLUS;13:font_char=CH_H;14:font_char=CH_I;15:font_char=CH_T;17:font_char=CH_B;18:font_char=CH_A;19:font_char=CH_R;21:font_char=CH_Z;22:font_char=CH_O;23:font_char=CH_N;24:font_char=CH_E;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd1)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_R;7:font_char=CH_O;8:font_char=CH_B;10:font_char=CH_M;11:font_char=CH_A;12:font_char=CH_N;13:font_char=CH_S;14:font_char=CH_I;15:font_char=CH_O;16:font_char=CH_N;18:font_char=CH_H;19:font_char=CH_E;20:font_char=CH_I;21:font_char=CH_S;22:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd2)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_R;7:font_char=CH_O;8:font_char=CH_B;10:font_char=CH_S;11:font_char=CH_T;12:font_char=CH_O;13:font_char=CH_R;14:font_char=CH_E;16:font_char=CH_I;17:font_char=CH_T;18:font_char=CH_E;19:font_char=CH_M;20:font_char=CH_S;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd3)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_E;7:font_char=CH_N;8:font_char=CH_T;9:font_char=CH_E;10:font_char=CH_R;12:font_char=CH_M;13:font_char=CH_A;14:font_char=CH_F;15:font_char=CH_I;16:font_char=CH_A;18:font_char=CH_A;19:font_char=CH_L;20:font_char=CH_L;21:font_char=CH_E;22:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd4)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd5;8:font_char=CH_PCT;10:font_char=CH_W;11:font_char=CH_A;12:font_char=CH_L;13:font_char=CH_L;14:font_char=CH_E;15:font_char=CH_T;16:font_char=CH_SLASH;17:font_char=CH_M;19:font_char=CH_PLUS;20:font_char=CH_C;21:font_char=CH_O;22:font_char=CH_R;23:font_char=CH_P;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd1)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd2;8:font_char=CH_S;9:font_char=CH_P;10:font_char=CH_D;12:font_char=CH_PLUS;13:font_char=6'd1;14:font_char=CH_L;15:font_char=CH_U;16:font_char=CH_K;18:font_char=CH_S;19:font_char=CH_T;20:font_char=CH_E;21:font_char=CH_A;22:font_char=CH_L;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd2)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd8;9:font_char=CH_M;10:font_char=CH_A;11:font_char=CH_X;12:font_char=CH_H;13:font_char=CH_P;15:font_char=CH_PLUS;16:font_char=6'd2;18:font_char=CH_A;19:font_char=CH_T;20:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    else
                        case (ci) 0:font_char=CH_B;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_E;4:font_char=CH_COLON;6:font_char=CH_S;7:font_char=CH_T;8:font_char=CH_R;9:font_char=CH_E;10:font_char=CH_E;11:font_char=CH_T;13:font_char=CH_S;14:font_char=CH_U;15:font_char=CH_R;16:font_char=CH_V;17:font_char=CH_I;18:font_char=CH_V;19:font_char=CH_O;20:font_char=CH_R;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_st_row1) begin
            txt_y_off = {1'b0, pixel_y - 10'd199}; font_row = txt_y_off[3:1];
            if (stat_info_page == 2'd0) begin
                txt_x_off = {1'b0, pixel_x - 10'd237};
                for (ci = 0; ci < 14; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_H;1:font_char=CH_P;3:font_char=CH_COLON;4:font_char=(shp_t==0)?CH_SPACE:{2'd0,shp_t};5:font_char={2'd0,shp_o};8:font_char=CH_M;9:font_char=CH_A;10:font_char=CH_X;11:font_char=CH_COLON;12:font_char={2'd0,mhp_t};13:font_char={2'd0,mhp_o};default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = {1'b0, pixel_x - 10'd164};
                for (ci = 0; ci < 26; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    if (stat_info_page == 2'd1)
                        case (ci) 0:font_char=CH_H;1:font_char=CH_P;3:font_char=CH_COLON;5:font_char=CH_PLUS;6:font_char=6'd4;8:font_char=CH_M;9:font_char=CH_A;10:font_char=CH_X;11:font_char=CH_H;12:font_char=CH_P;14:font_char=CH_PLUS;15:font_char=CH_D;16:font_char=CH_E;17:font_char=CH_F;18:font_char=CH_SLASH;19:font_char=CH_S;20:font_char=CH_T;21:font_char=CH_A;22:font_char=CH_M;23:font_char=CH_I;24:font_char=CH_N;25:font_char=CH_A;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd1)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd5;8:font_char=6'd0;9:font_char=CH_PCT;11:font_char=CH_P;12:font_char=CH_E;13:font_char=CH_R;14:font_char=CH_F;16:font_char=CH_PLUS;17:font_char=CH_S;18:font_char=CH_T;19:font_char=CH_E;20:font_char=CH_A;21:font_char=CH_L;22:font_char=CH_T;23:font_char=CH_H;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd2)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_F;7:font_char=CH_A;8:font_char=CH_S;9:font_char=CH_T;10:font_char=CH_E;11:font_char=CH_S;12:font_char=CH_T;14:font_char=CH_R;15:font_char=CH_U;16:font_char=CH_N;18:font_char=CH_PLUS;19:font_char=6'd2;21:font_char=CH_S;22:font_char=CH_P;23:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd3)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=6'd1;7:font_char=6'd0;8:font_char=CH_PCT;10:font_char=CH_Y;11:font_char=CH_I;12:font_char=CH_E;13:font_char=CH_L;14:font_char=CH_D;16:font_char=CH_PLUS;17:font_char=CH_H;18:font_char=CH_P;19:font_char=CH_SLASH;20:font_char=CH_A;21:font_char=CH_T;22:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd4)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=CH_DLR;8:font_char=6'd8;9:font_char=6'd0;11:font_char=6'd2;12:font_char=CH_M;14:font_char=CH_DLR;15:font_char=6'd1;16:font_char=6'd5;18:font_char=CH_C;19:font_char=CH_L;20:font_char=CH_R;22:font_char=CH_STAR;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd1)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_N;7:font_char=CH_I;8:font_char=CH_G;9:font_char=CH_H;10:font_char=CH_T;12:font_char=CH_S;13:font_char=CH_T;14:font_char=CH_E;15:font_char=CH_A;16:font_char=CH_L;17:font_char=CH_T;18:font_char=CH_H;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd2)
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd1;9:font_char=CH_D;10:font_char=CH_E;11:font_char=CH_F;13:font_char=CH_PLUS;14:font_char=CH_W;15:font_char=CH_I;16:font_char=CH_D;17:font_char=CH_E;19:font_char=CH_B;20:font_char=CH_L;21:font_char=CH_O;22:font_char=CH_C;23:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    else
                        case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_S;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=CH_DLR;9:font_char=CH_B;10:font_char=CH_E;11:font_char=CH_G;13:font_char=CH_H;14:font_char=CH_I;15:font_char=CH_G;16:font_char=CH_H;18:font_char=CH_S;19:font_char=CH_T;20:font_char=CH_M;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_st_row2) begin
            txt_y_off = {1'b0, pixel_y - 10'd251}; font_row = txt_y_off[3:1];
            if (stat_info_page == 2'd0) begin
                txt_x_off = {1'b0, pixel_x - 10'd237};
                for (ci = 0; ci < 14; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_S;1:font_char=CH_P;2:font_char=CH_D;3:font_char=CH_COLON;4:font_char=(sspd_t==0)?CH_SPACE:{2'd0,sspd_t};5:font_char={2'd0,sspd_o};8:font_char=CH_B;9:font_char=CH_A;10:font_char=CH_R;11:font_char=CH_S;12:font_char=CH_PLUS;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = {1'b0, pixel_x - 10'd164};
                for (ci = 0; ci < 26; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    if (stat_info_page == 2'd1)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_P;2:font_char=CH_D;3:font_char=CH_COLON;5:font_char=CH_W;6:font_char=CH_I;7:font_char=CH_D;8:font_char=CH_E;9:font_char=CH_R;11:font_char=CH_D;12:font_char=CH_O;13:font_char=CH_D;14:font_char=CH_G;15:font_char=CH_E;16:font_char=CH_SLASH;17:font_char=CH_L;18:font_char=CH_O;19:font_char=CH_C;20:font_char=CH_K;21:font_char=CH_SLASH;22:font_char=CH_F;23:font_char=CH_L;24:font_char=CH_E;25:font_char=CH_E;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd1)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_H;6:font_char=CH_A;7:font_char=CH_D;8:font_char=CH_O;9:font_char=CH_W;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd2;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_T;22:font_char=6'd1;24:font_char=CH_D;25:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd2)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_T;6:font_char=CH_E;7:font_char=CH_A;8:font_char=CH_L;9:font_char=CH_EXCL;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=CH_A;17:font_char=CH_T;18:font_char=CH_K;19:font_char=CH_PLUS;20:font_char=CH_S;21:font_char=CH_P;22:font_char=CH_D;24:font_char=CH_DLR;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd3)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_E;6:font_char=CH_I;7:font_char=CH_K;8:font_char=CH_E;9:font_char=CH_N;11:font_char=6'd4;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd7;19:font_char=6'd5;20:font_char=CH_X;22:font_char=6'd5;23:font_char=6'd0;24:font_char=CH_PCT;25:font_char=CH_C;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd4)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_DLR;5:font_char=CH_T;6:font_char=CH_H;7:font_char=CH_R;8:font_char=CH_O;9:font_char=CH_W;11:font_char=6'd5;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_PLUS;22:font_char=6'd2;23:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd1)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_N;6:font_char=CH_A;7:font_char=CH_T;8:font_char=CH_C;9:font_char=CH_H;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=CH_S;17:font_char=CH_T;18:font_char=CH_L;20:font_char=CH_DLR;21:font_char=CH_PLUS;22:font_char=CH_D;23:font_char=CH_M;24:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd2)
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_M;6:font_char=CH_A;7:font_char=CH_S;8:font_char=CH_H;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_S;22:font_char=CH_T;23:font_char=CH_U;24:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    else
                        case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_P;5:font_char=CH_I;6:font_char=CH_E;7:font_char=CH_R;8:font_char=CH_C;9:font_char=CH_E;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_D;22:font_char=CH_M;23:font_char=CH_G;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_st_row3) begin
            txt_y_off = {1'b0, pixel_y - 10'd303}; font_row = txt_y_off[3:1];
            if (stat_info_page == 2'd0) begin
                txt_x_off = {1'b0, pixel_x - 10'd237};
                for (ci = 0; ci < 14; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_L;1:font_char=CH_U;2:font_char=CH_K;3:font_char=CH_COLON;4:font_char=(sluk_t==0)?CH_SPACE:{2'd0,sluk_t};5:font_char={2'd0,sluk_o};8:font_char=CH_C;9:font_char=CH_R;10:font_char=CH_I;11:font_char=CH_T;12:font_char=CH_PLUS;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = {1'b0, pixel_x - 10'd164};
                for (ci = 0; ci < 26; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    if (stat_info_page == 2'd1)
                        case (ci) 0:font_char=CH_L;1:font_char=CH_U;2:font_char=CH_K;3:font_char=CH_COLON;5:font_char=CH_PLUS;6:font_char=CH_C;7:font_char=CH_R;8:font_char=CH_I;9:font_char=CH_T;10:font_char=CH_PCT;12:font_char=CH_PLUS;13:font_char=CH_L;14:font_char=CH_O;15:font_char=CH_O;16:font_char=CH_T;17:font_char=CH_PCT;19:font_char=CH_PLUS;20:font_char=CH_G;21:font_char=CH_U;22:font_char=CH_A;23:font_char=CH_R;24:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd1)
                        case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_U;4:font_char=CH_S;5:font_char=CH_COLON;7:font_char=CH_T;8:font_char=6'd2;10:font_char=CH_PLUS;11:font_char=6'd1;12:font_char=CH_DOT;13:font_char=6'd5;14:font_char=CH_X;16:font_char=CH_N;17:font_char=CH_I;18:font_char=CH_G;19:font_char=CH_H;20:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd2)
                        case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_U;4:font_char=CH_S;5:font_char=CH_COLON;7:font_char=6'd3;8:font_char=6'd0;9:font_char=CH_PCT;11:font_char=6'd1;12:font_char=CH_T;14:font_char=CH_S;15:font_char=CH_T;16:font_char=CH_U;17:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd3)
                        case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_U;4:font_char=CH_S;5:font_char=CH_COLON;7:font_char=CH_C;8:font_char=CH_R;9:font_char=CH_I;10:font_char=CH_T;12:font_char=6'd2;13:font_char=CH_DOT;14:font_char=6'd2;15:font_char=6'd5;16:font_char=CH_X;18:font_char=CH_D;19:font_char=CH_M;20:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    else if (super_class == 3'd4)
                        case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_U;4:font_char=CH_S;5:font_char=CH_COLON;7:font_char=CH_S;8:font_char=CH_T;9:font_char=CH_U;10:font_char=CH_N;11:font_char=CH_S;13:font_char=CH_B;14:font_char=CH_O;15:font_char=CH_S;16:font_char=CH_S;18:font_char=CH_S;19:font_char=CH_I;20:font_char=CH_A;22:font_char=CH_N;23:font_char=CH_O;24:font_char=CH_O;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd1)
                        case (ci) 0:font_char=CH_E;1:font_char=CH_V;2:font_char=CH_O;3:font_char=6'd1;4:font_char=6'd2;5:font_char=CH_COLON;7:font_char=CH_P;8:font_char=CH_H;9:font_char=CH_A;10:font_char=CH_N;11:font_char=CH_T;12:font_char=CH_M;14:font_char=CH_SLASH;16:font_char=CH_S;17:font_char=CH_H;18:font_char=CH_P;19:font_char=CH_L;20:font_char=CH_F;21:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    else if (player_class == 2'd2)
                        case (ci) 0:font_char=CH_E;1:font_char=CH_V;2:font_char=CH_O;3:font_char=6'd1;4:font_char=6'd2;5:font_char=CH_COLON;7:font_char=CH_Y;8:font_char=CH_A;9:font_char=CH_K;10:font_char=CH_U;11:font_char=CH_Z;12:font_char=CH_A;14:font_char=CH_SLASH;16:font_char=CH_T;17:font_char=CH_Y;18:font_char=CH_C;19:font_char=CH_O;20:font_char=CH_O;21:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    else
                        case (ci) 0:font_char=CH_E;1:font_char=CH_V;2:font_char=CH_O;3:font_char=6'd5;4:font_char=CH_COLON;6:font_char=CH_DLR;7:font_char=6'd5;8:font_char=6'd0;10:font_char=CH_T;11:font_char=CH_H;12:font_char=CH_I;13:font_char=CH_E;14:font_char=CH_F;16:font_char=CH_SLASH;18:font_char=CH_T;19:font_char=CH_H;20:font_char=CH_U;21:font_char=CH_G;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_st_ftr) begin
            txt_x_off = {1'b0, pixel_x - 10'd171}; txt_y_off = {1'b0, pixel_y - 10'd360}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 25; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (stat_info_page == 2'd0)
                    case (ci) 0:font_char=CH_U;1:font_char=CH_SLASH;2:font_char=CH_D;3:font_char=CH_COLON;4:font_char=CH_P;5:font_char=CH_I;6:font_char=CH_C;7:font_char=CH_K;9:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 10:begin font_char=CH_A;txt_highlight_gold=1'b1; end 11:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 12:font_char=CH_COLON;13:font_char=CH_PLUS;15:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 16:begin font_char=CH_B;txt_highlight_gold=1'b1; end 17:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 18:font_char=CH_COLON;19:font_char=CH_QMARK;20:font_char=CH_I;21:font_char=CH_N;22:font_char=CH_F;23:font_char=CH_O;default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:font_char=CH_LT;1:font_char=CH_SLASH;2:font_char=CH_GT;3:font_char=CH_COLON;4:font_char=CH_P;5:font_char=CH_A;6:font_char=CH_G;7:font_char=CH_E;9:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 10:begin font_char=CH_B;txt_highlight_gold=1'b1; end 11:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 12:font_char=CH_COLON;13:font_char=CH_N;14:font_char=CH_E;15:font_char=CH_X;16:font_char=CH_T;18:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 19:begin font_char=CH_A;txt_highlight_gold=1'b1; end 20:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 21:font_char=CH_COLON;22:font_char=CH_U;23:font_char=CH_P;24:font_char=CH_G;default:font_char=CH_SPACE; endcase
            end
        end else if (in_mg_prompt) begin
            txt_x_off = {1'b0, pixel_x - 10'd279}; txt_y_off = {1'b0, pixel_y - 10'd176}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (mg_is_steal)
                    case (ci) 0:font_char=CH_W;1:font_char=CH_O;2:font_char=CH_R;3:font_char=CH_K;5:begin font_char=CH_A;txt_highlight_gold=1'b1; end default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:font_char=CH_P;1:font_char=CH_R;2:font_char=CH_E;3:font_char=CH_S;4:font_char=CH_S;6:begin font_char=CH_A;txt_highlight_gold=1'b1; end default:font_char=CH_SPACE; endcase
            end
        end else if (in_mg_win) begin
            txt_x_off = {1'b0, pixel_x - 10'd262}; txt_y_off = {1'b0, pixel_y - 10'd168}; font_row = txt_y_off[4:2];
            if      (txt_x_off <= 11'd19)                        begin font_char=CH_PLUS; font_col=(txt_x_off-11'd0)>>2; end
            else if (txt_x_off >= 11'd24 && txt_x_off <= 11'd43) begin font_char=CH_DLR;  font_col=(txt_x_off-11'd24)>>2; end
            else if (txt_x_off >= 11'd48 && txt_x_off <= 11'd67) begin font_char=(loot_h!=0)?{2'd0,loot_h}:(loot_t!=0)?{2'd0,loot_t}:{2'd0,loot_o}; font_col=(txt_x_off-11'd48)>>2; end
            else if (txt_x_off >= 11'd72 && txt_x_off <= 11'd91) begin font_char=(loot_h!=0)?{2'd0,loot_t}:(loot_t!=0)?{2'd0,loot_o}:CH_SPACE; font_col=(txt_x_off-11'd72)>>2; end
            else if (txt_x_off >= 11'd96 && txt_x_off <= 11'd115)begin font_char=(loot_h!=0)?{2'd0,loot_o}:CH_SPACE; font_col=(txt_x_off-11'd96)>>2; end
        end else if (in_mg_miss) begin
            txt_x_off = {1'b0, pixel_x - 10'd291}; txt_y_off = {1'b0, pixel_y - 10'd176}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_M;1:font_char=CH_I;2:font_char=CH_S;3:font_char=CH_S;4:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_npc_txt) begin
            txt_x_off = world_x - (near_nx - 11'd41); txt_y_off = world_y - (near_ny - 11'd21); font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (near_npc_idx >= 4'd8) begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_F;5:font_char=CH_I;6:font_char=CH_G;7:font_char=CH_H;8:font_char=CH_T;default:font_char=CH_SPACE; endcase
                end else if (near_npc_idx == 4'd5 && super_class != 3'd3) begin
                    case (ci) 1:font_char=CH_Y;2:font_char=CH_A;3:font_char=CH_K;4:font_char=CH_U;5:font_char=CH_Z;6:font_char=CH_A;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_T;5:font_char=CH_A;6:font_char=CH_L;7:font_char=CH_K;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_shw_txt) begin
            txt_y_off = world_y - 11'd299; font_row = txt_y_off[3:1];
            if (money >= 14'd15) begin
                txt_x_off = world_x - 11'd169;
                for (ci = 0; ci < 12; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_W;5:font_char=CH_A;6:font_char=CH_S;7:font_char=CH_H;9:font_char=CH_DLR;10:font_char=6'd1;11:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = world_x - 11'd193;
                for (ci = 0; ci < 8; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_E;3:font_char=CH_D;5:font_char=CH_DLR;6:font_char=6'd1;7:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_fnt_txt) begin
            txt_y_off = world_y - 11'd528; font_row = txt_y_off[3:1];
            if (money >= 14'd25) begin
                txt_x_off = world_x - 11'd857;
                for (ci = 0; ci < 12; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_B;5:font_char=CH_A;6:font_char=CH_T;7:font_char=CH_H;9:font_char=CH_DLR;10:font_char=6'd2;11:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = world_x - 11'd881;
                for (ci = 0; ci < 8; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_E;3:font_char=CH_D;5:font_char=CH_DLR;6:font_char=6'd2;7:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_hsp_txt) begin
            txt_y_off = world_y - 11'd395; font_row = txt_y_off[3:1];
            if (hp >= max_hp && !poisoned && sp >= 4'd10) begin
                txt_x_off = world_x - 11'd903;
                for (ci = 0; ci < 7; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_H;1:font_char=CH_P;3:font_char=CH_F;4:font_char=CH_U;5:font_char=CH_L;6:font_char=CH_L;default:font_char=CH_SPACE; endcase
                end
            end else if (money >= 14'd15) begin
                txt_x_off = world_x - 11'd879;
                for (ci = 0; ci < 11; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_PLUS;5:font_char=6'd2;6:font_char=6'd0;8:font_char=CH_DLR;9:font_char=6'd1;10:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = world_x - 11'd897;
                for (ci = 0; ci < 8; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_E;3:font_char=CH_D;5:font_char=CH_DLR;6:font_char=6'd1;7:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_gat_txt) begin
            txt_y_off = world_y - 11'd635; font_row = txt_y_off[3:1];
            if (money >= 14'd20) begin
                txt_x_off = world_x - 11'd551;
                for (ci = 0; ci < 7; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_DLR;5:font_char=6'd2;6:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end
            end else begin
                txt_x_off = world_x - 11'd545;
                for (ci = 0; ci < 8; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                    font_col = (txt_x_off - ci*12) >> 1;
                    case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_E;3:font_char=CH_D;5:font_char=CH_DLR;6:font_char=6'd2;7:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_str_txt) begin
            txt_x_off = world_x - 11'd827; txt_y_off = world_y - 11'd1067; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (!is_night && wanted_level >= 3'd4) begin
                    case (ci) 1:font_char=CH_C;2:font_char=CH_L;3:font_char=CH_O;4:font_char=CH_S;5:font_char=CH_E;6:font_char=CH_D;default:font_char=CH_SPACE; endcase
                end else if (!is_night && cleanliness < 7'd30) begin
                    case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_I;3:font_char=CH_N;4:font_char=CH_K;5:font_char=CH_Y;6:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end
                              4:font_char=is_night?CH_M:CH_S;5:font_char=is_night?CH_K:CH_T;6:font_char=is_night?CH_T:CH_O;7:font_char=is_night?CH_SPACE:CH_R;8:font_char=is_night?CH_SPACE:CH_E;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_gear_txt) begin
            txt_x_off = world_x - 11'd1531; txt_y_off = world_y - 11'd203; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (!is_night && wanted_level >= 3'd4) begin
                    case (ci) 1:font_char=CH_C;2:font_char=CH_L;3:font_char=CH_O;4:font_char=CH_S;5:font_char=CH_E;6:font_char=CH_D;default:font_char=CH_SPACE; endcase
                end else if (!is_night && cleanliness < 7'd30) begin
                    case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_I;3:font_char=CH_N;4:font_char=CH_K;5:font_char=CH_Y;6:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end
                              4:font_char=CH_G;5:font_char=CH_E;6:font_char=CH_A;7:font_char=CH_R;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_cmp_txt) begin
            txt_x_off = world_x - 11'd1339; txt_y_off = world_y - 11'd395; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (super_class == 3'd4)
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end 4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_R;7:font_char=CH_P;default:font_char=CH_SPACE; endcase
                else
                    case (ci) 1:font_char=CH_T;2:font_char=CH_Y;3:font_char=CH_C;4:font_char=CH_O;5:font_char=CH_O;6:font_char=CH_N;default:font_char=CH_SPACE; endcase
            end
        end else if (in_wrk_txt) begin
            txt_x_off = world_x - (work_ax - 11'd53); txt_y_off = world_y - (work_ay - 11'd37); font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (work_cd > 6'd0)
                    case (ci) 3:font_char={2'd0,wcd_t};4:font_char={2'd0,wcd_o};5:font_char=CH_S;default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end
                              4:font_char=CH_W;5:font_char=CH_O;6:font_char=CH_R;7:font_char=CH_K;default:font_char=CH_SPACE; endcase
            end
        end else if (in_mns_txt) begin
            txt_x_off = world_x - (heist_ax - 11'd53); txt_y_off = world_y - (heist_ay - 11'd37); font_row = txt_y_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (mns_is_mansion && super_class != 3'd1) begin
                    case (ci) 1:font_char=CH_P;2:font_char=CH_H;3:font_char=CH_A;4:font_char=CH_N;5:font_char=CH_T;6:font_char=CH_O;7:font_char=CH_M;default:font_char=CH_SPACE; endcase
                end else if (mansion_cd > 7'd0) begin
                    case (ci) 3:font_char={2'd0,mcd_t};4:font_char={2'd0,mcd_o};5:font_char=CH_S;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end
                              4:font_char=CH_H;5:font_char=CH_E;6:font_char=CH_I;7:font_char=CH_S;8:font_char=CH_T;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_ofc_txt) begin
            txt_x_off = world_x - 11'd1743; txt_y_off = world_y - 11'd459; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 11; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (super_class == 3'd0) begin
                    case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_E;3:font_char=CH_D;5:font_char=CH_S;6:font_char=CH_U;7:font_char=CH_P;8:font_char=CH_E;9:font_char=CH_R;default:font_char=CH_SPACE; endcase
                end else if (!has_vip_pass) begin
                    case (ci) 1:font_char=CH_N;2:font_char=CH_E;3:font_char=CH_E;4:font_char=CH_D;6:font_char=CH_P;7:font_char=CH_A;8:font_char=CH_S;9:font_char=CH_S;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:begin font_char=CH_LBRK;txt_highlight_gold=1'b1; end 1:begin font_char=CH_A;txt_highlight_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_highlight_gold=1'b1; end
                              4:font_char=CH_S;5:font_char=CH_I;6:font_char=CH_A;8:font_char=CH_N;9:font_char=CH_O;10:font_char=CH_O;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_maf_txt) begin
            txt_x_off = world_x - 11'd1647; txt_y_off = world_y - 11'd884; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 11; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_Y;1:font_char=CH_A;2:font_char=CH_K;3:font_char=CH_U;4:font_char=CH_Z;5:font_char=CH_A;7:font_char=CH_O;8:font_char=CH_N;9:font_char=CH_L;10:font_char=CH_Y;default:font_char=CH_SPACE; endcase
            end
        end else if (in_cd_text) begin
            txt_x_off = world_x - (near_tx - 11'd1); txt_y_off = world_y - (near_ty - 11'd31); font_row = txt_y_off[3:1];
            if      (txt_x_off <= 11'd9)                         begin font_char=(cd_t==0)?CH_SPACE:{2'd0,cd_t}; font_col=(txt_x_off-11'd0)>>1; end
            else if (txt_x_off >= 11'd12 && txt_x_off <= 11'd21) begin font_char={2'd0,cd_o}; font_col=(txt_x_off-11'd12)>>1; end
            else if (txt_x_off >= 11'd24 && txt_x_off <= 11'd33) begin font_char=CH_S; font_col=(txt_x_off-11'd24)>>1; end
        end else if (in_rdy_text) begin
            txt_x_off = world_x - (near_tx - 11'd1); txt_y_off = world_y - (near_ty - 11'd21); font_row = txt_y_off[3:1];
            if      (txt_x_off <= 11'd9)                         begin font_char=CH_LBRK; font_col=(txt_x_off-11'd0)>>1; end
            else if (txt_x_off >= 11'd12 && txt_x_off <= 11'd21) begin font_char=CH_A;    font_col=(txt_x_off-11'd12)>>1; end
            else if (txt_x_off >= 11'd24 && txt_x_off <= 11'd33) begin font_char=CH_RBRK; font_col=(txt_x_off-11'd24)>>1; end
        end else if (in_quest_txt) begin
            txt_x_off = {1'b0, pixel_x - 10'd104}; txt_y_off = {1'b0, pixel_y - 10'd462}; font_row = txt_y_off[3:1];
            for (ci = 0; ci < 36; ci = ci + 1) if (txt_x_off >= ci*12 && txt_x_off <= ci*12+9) begin
                font_col = (txt_x_off - ci*12) >> 1;
                if (boss_defeated)
                    case (ci) 0:font_char=CH_Q;1:font_char=CH_COLON;3:font_char=CH_P;4:font_char=CH_R;5:font_char=CH_I;6:font_char=CH_M;7:font_char=CH_E;
                              9:font_char=CH_M;10:font_char=CH_I;11:font_char=CH_N;12:font_char=CH_I;13:font_char=CH_S;14:font_char=CH_T;15:font_char=CH_E;16:font_char=CH_R;17:font_char=CH_EXCL;
                              19:font_char=CH_F;20:font_char=CH_R;21:font_char=CH_E;22:font_char=CH_E;24:font_char=CH_R;25:font_char=CH_O;26:font_char=CH_A;27:font_char=CH_M;29:font_char=CH_N;30:font_char=CH_O;31:font_char=CH_W;32:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                else if (!city_unlocked)
                    case (ci) 0:font_char=CH_Q;1:font_char=6'd1;2:font_char=CH_COLON;4:font_char=CH_E;5:font_char=CH_A;6:font_char=CH_R;7:font_char=CH_N;
                              9:font_char=CH_DLR;10:font_char=6'd2;11:font_char=6'd0;13:font_char=CH_MINUS;14:font_char=CH_GT;
                              16:font_char=CH_O;17:font_char=CH_P;18:font_char=CH_E;19:font_char=CH_N;21:font_char=CH_E;22:font_char=CH_A;23:font_char=CH_S;24:font_char=CH_T;
                              26:font_char=CH_C;27:font_char=CH_I;28:font_char=CH_T;29:font_char=CH_Y;31:font_char=CH_G;32:font_char=CH_A;33:font_char=CH_T;34:font_char=CH_E;default:font_char=CH_SPACE; endcase
                else if (player_class == 2'd0)
                    case (ci) 0:font_char=CH_Q;1:font_char=6'd2;2:font_char=CH_COLON;4:font_char=CH_R;5:font_char=CH_E;6:font_char=CH_A;7:font_char=CH_C;8:font_char=CH_H;
                              10:font_char=CH_L;11:font_char=CH_V;12:font_char=6'd5;14:font_char=CH_PLUS;16:font_char=CH_DLR;17:font_char=6'd5;18:font_char=6'd0;
                              20:font_char=CH_T;21:font_char=CH_O;23:font_char=CH_E;24:font_char=CH_V;25:font_char=CH_O;27:font_char=CH_C;28:font_char=CH_L;29:font_char=CH_A;30:font_char=CH_S;31:font_char=CH_S;33:font_char=6'd1;default:font_char=CH_SPACE; endcase
                else if (super_class == 3'd0)
                    case (ci) 0:font_char=CH_Q;1:font_char=6'd3;2:font_char=CH_COLON;4:font_char=CH_R;5:font_char=CH_E;6:font_char=CH_A;7:font_char=CH_C;8:font_char=CH_H;
                              10:font_char=CH_L;11:font_char=CH_V;12:font_char=6'd1;13:font_char=6'd2;15:font_char=CH_PLUS;17:font_char=CH_DLR;18:font_char=6'd2;19:font_char=6'd0;20:font_char=6'd0;
                              22:font_char=CH_T;23:font_char=CH_O;25:font_char=CH_E;26:font_char=CH_V;27:font_char=CH_O;29:font_char=CH_S;30:font_char=CH_U;31:font_char=CH_P;32:font_char=CH_E;33:font_char=CH_R;default:font_char=CH_SPACE; endcase
                else if (!has_vip_pass)
                    case (ci) 0:font_char=CH_Q;1:font_char=6'd4;2:font_char=CH_COLON;4:font_char=CH_N;5:font_char=CH_I;6:font_char=CH_G;7:font_char=CH_H;8:font_char=CH_T;
                              10:font_char=CH_M;11:font_char=CH_K;12:font_char=CH_T;14:font_char=CH_B;15:font_char=CH_U;16:font_char=CH_Y;
                              18:font_char=CH_V;19:font_char=CH_I;20:font_char=CH_P;22:font_char=CH_P;23:font_char=CH_A;24:font_char=CH_S;25:font_char=CH_S;
                              27:font_char=CH_DLR;28:font_char=6'd5;29:font_char=6'd0;30:font_char=6'd0;default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:font_char=CH_Q;1:font_char=6'd5;2:font_char=CH_COLON;4:font_char=CH_P;5:font_char=CH_A;6:font_char=CH_R;7:font_char=CH_L;8:font_char=CH_I;9:font_char=CH_A;10:font_char=CH_M;11:font_char=CH_E;12:font_char=CH_N;13:font_char=CH_T;
                              15:font_char=CH_N;16:font_char=CH_E;18:font_char=CH_MINUS;19:font_char=CH_GT;21:font_char=CH_B;22:font_char=CH_E;23:font_char=CH_A;24:font_char=CH_T;
                              26:font_char=CH_S;27:font_char=CH_I;28:font_char=CH_A;30:font_char=CH_N;31:font_char=CH_O;32:font_char=CH_O;33:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // 5. Top HUD Bars + Day/Night Flashlight Post-Processing + Final Compositor
    // -------------------------------------------------------------------------
    wire        in_top_hud   = (pixel_y < 10'd34);
    wire [13:0] hud_hp_lhs   = (pixel_x - 10'd40) * max_hp;
    wire [13:0] hud_hp_rhs   = ({hp, 6'd0} + {hp, 4'd0});
    wire        hud_hp_fill  = (hud_hp_lhs < hud_hp_rhs);

    wire [14:0] hud_cln_lhs  = (pixel_x - 10'd234) * 7'd100;
    wire [14:0] hud_cln_rhs  = ({cleanliness, 6'd0} + {cleanliness, 4'd0}); // * 80
    wire        hud_cln_fill = (hud_cln_lhs < hud_cln_rhs);

    wire [17:0] hud_exp_lhs  = (pixel_x - 10'd11) * exp_next;
    wire [17:0] hud_exp_rhs  = exp * 10'd618;
    wire        hud_exp_fill = (hud_exp_lhs < hud_exp_rhs);

    wire [16:0] hud_stm_lhs  = (pixel_x - 10'd11) * 7'd100;
    wire [16:0] hud_stm_rhs  = stamina * 10'd618;
    wire        hud_stm_fill = (hud_stm_lhs < hud_stm_rhs);

    wire in_stats_modal = (game_state == S_STATS) && (pixel_x >= 10'd120) && (pixel_x <= 10'd519) && (pixel_y >= 10'd72) && (pixel_y <= 10'd403);
    wire in_st_box0     = (pixel_x >= 10'd148 && pixel_x <= 10'd491 && pixel_y >= 10'd132 && pixel_y <= 10'd175);
    wire in_st_box1     = (pixel_x >= 10'd148 && pixel_x <= 10'd491 && pixel_y >= 10'd184 && pixel_y <= 10'd227);
    wire in_st_box2     = (pixel_x >= 10'd148 && pixel_x <= 10'd491 && pixel_y >= 10'd236 && pixel_y <= 10'd279);
    wire in_st_box3     = (pixel_x >= 10'd148 && pixel_x <= 10'd491 && pixel_y >= 10'd288 && pixel_y <= 10'd331);

    wire in_mg_overlay  = (game_state == S_MINIGAME || game_state == S_RESULT) && (pixel_x >= 10'd190) && (pixel_x <= 10'd449) && (pixel_y >= 10'd150) && (pixel_y <= 10'd309);
    wire [9:0] cursor_x = 10'd220 + {2'd0, mg_cursor};
    wire [9:0] cursor_dist = (pixel_x >= cursor_x) ? (pixel_x - cursor_x) : (cursor_x - pixel_x);
    wire [9:0] bar_x    = pixel_x - 10'd220;
    wire [9:0] bar_dist = (bar_x >= {2'd0, mg_target}) ? (bar_x - {2'd0, mg_target}) : ({2'd0, mg_target} - bar_x);

    wire in_npc_popup   = pop_is_npc && (world_x >= near_nx - 11'd45) && (world_x <= near_nx + 11'd68) && (world_y >= near_ny - 11'd24) && (world_y <= near_ny - 11'd5);
    wire in_shw_popup   = pop_is_shower && (world_y >= 11'd296) && (world_y <= 11'd315) && ((money >= 14'd15) ? (world_x >= 11'd165 && world_x <= 11'd314) : (world_x >= 11'd189 && world_x <= 11'd290));
    wire in_fnt_popup   = pop_is_fountain && (world_y >= 11'd525) && (world_y <= 11'd544) && ((money >= 14'd25) ? (world_x >= 11'd853 && world_x <= 11'd1002) : (world_x >= 11'd877 && world_x <= 11'd978));
    wire in_hsp_popup   = pop_is_hosp && (world_y >= 11'd392) && (world_y <= 11'd411) && ((hp >= max_hp && !poisoned && sp >= 4'd10) ? (world_x >= 11'd899 && world_x <= 11'd988) : (money >= 14'd15) ? (world_x >= 11'd875 && world_x <= 11'd1012) : (world_x >= 11'd893 && world_x <= 11'd994));
    wire in_gat_popup   = pop_is_gate && (world_y >= 11'd632) && (world_y <= 11'd651) && ((money >= 14'd20) ? (world_x >= 11'd547 && world_x <= 11'd636) : (world_x >= 11'd541 && world_x <= 11'd642));
    wire in_str_popup   = pop_is_store && (world_y >= 11'd1064) && (world_y <= 11'd1083) && (world_x >= 11'd823 && world_x <= 11'd936);
    wire in_gear_popup  = pop_is_gear && (world_y >= 11'd200) && (world_y <= 11'd219) && (world_x >= 11'd1527 && world_x <= 11'd1640);
    wire in_cmp_popup   = pop_is_company && (world_y >= 11'd392) && (world_y <= 11'd411) && (world_x >= 11'd1335 && world_x <= 11'd1448);
    wire in_wrk_popup   = pop_is_work && (world_y >= work_ay - 11'd40) && (world_y <= work_ay - 11'd21) && (world_x >= work_ax - 11'd57 && world_x <= work_ax + 11'd56);
    wire in_mns_popup   = pop_is_mansion && (world_y >= heist_ay - 11'd40) && (world_y <= heist_ay - 11'd21) && (world_x >= heist_ax - 11'd57 && world_x <= heist_ax + 11'd56);
    wire in_ofc_popup   = pop_is_office && (world_y >= 11'd456) && (world_y <= 11'd475) && (world_x >= 11'd1739 && world_x <= 11'd1876);
    wire in_maf_popup   = pop_is_mafia && (world_y >= 11'd881) && (world_y <= 11'd900) && (world_x >= 11'd1643 && world_x <= 11'd1780);
    wire in_cd_popup    = pop_is_trash && (near_trash_cd > 6'd0) && (world_x >= near_tx - 11'd18) && (world_x <= near_tx + 11'd49) && (world_y >= near_ty - 11'd36) && (world_y <= near_ty - 11'd5);
    wire in_rdy_popup   = pop_is_trash && (near_trash_cd == 6'd0) && (world_x >= near_tx - 11'd4) && (world_x <= near_tx + 11'd35) && (world_y >= near_ty - 11'd24) && (world_y <= near_ty - 11'd5);
    wire in_debt_popup  = (debt_banner > 2'd0) && (game_state == S_EXPLORE) && (pixel_x >= 10'd262 && pixel_x <= 10'd377 && pixel_y >= 10'd37 && pixel_y <= 10'd56);

    // Octagonal Flashlight around player screen center
    wire [10:0] p_scr_x = ({1'b0, player_x} - cam_x) + 11'd12;
    wire [10:0] p_scr_y = ({1'b0, player_y} - cam_y) + 11'd16;
    wire [10:0] fl_dx   = ({1'b0, pixel_x} >= p_scr_x) ? ({1'b0, pixel_x} - p_scr_x) : (p_scr_x - {1'b0, pixel_x});
    wire [10:0] fl_dy   = ({1'b0, pixel_y} >= p_scr_y) ? ({1'b0, pixel_y} - p_scr_y) : (p_scr_y - {1'b0, pixel_y});
    wire [10:0] fl_max  = (fl_dx >= fl_dy) ? fl_dx : fl_dy;
    wire [10:0] fl_min  = (fl_dx <  fl_dy) ? fl_dx : fl_dy;
    wire [10:0] fl_dist = fl_max + (fl_min >> 1);

    wire [11:0] world_raw_rgb = hit_aggro    ? agg_rgb   :
                                char_opaque  ? wspr_rgb  :
                                trash_opaque ? trash_rgb : bg_rgb;

    wire [3:0] wr = world_raw_rgb[11:8], wg = world_raw_rgb[7:4], wb = world_raw_rgb[3:0];
    wire [3:0] d_r = wr, d_g = (wg - (wg >> 2)), d_b = (wb >> 1);
    wire [3:0] n_mid_b = (wb >> 1) + 4'd1;
    wire [3:0] n_far_b = (wb >> 2) + 4'd1;

    wire [11:0] world_shaded_rgb = (day_phase == 2'd0) ? world_raw_rgb :
                                   (day_phase == 2'd1) ? {d_r, d_g, d_b} :
                                   (fl_dist < 11'd84)  ? world_raw_rgb :
                                   (fl_dist < 11'd128) ? {wr >> 1, wg >> 1, (n_mid_b > 4'd15 ? 4'd15 : n_mid_b)} :
                                                         {wr >> 2, wg >> 2, (n_far_b > 4'd15 ? 4'd15 : n_far_b)};

    reg [11:0] rgb_out;

    always @(*) begin
        if (!video_on) begin
            rgb_out = COLOR_BLACK;
        end else if (game_state == S_BATTLE) begin
            rgb_out = battle_rgb;
        end else if (ov_active && ((game_state >= 4'd8 && game_state <= 4'd12) || game_state == 4'd14)) begin
            rgb_out = ov_rgb;
        end else if (in_top_hud) begin
            if (pixel_y == 10'd33) begin
                rgb_out = 12'h445;
            end else if (pixel_x >= 10'd10 && pixel_x <= 10'd629 && pixel_y >= 10'd21 && pixel_y <= 10'd26) begin
                if (pixel_x == 10'd10 || pixel_x == 10'd629 || pixel_y == 10'd21 || pixel_y == 10'd26) rgb_out = 12'h556;
                else if (hud_exp_fill) rgb_out = 12'hC6F;
                else                   rgb_out = 12'h223;
            end else if (pixel_x >= 10'd10 && pixel_x <= 10'd629 && pixel_y >= 10'd28 && pixel_y <= 10'd31) begin
                if (pixel_x == 10'd10 || pixel_x == 10'd629 || pixel_y == 10'd28 || pixel_y == 10'd31) rgb_out = 12'h444;
                else if (hud_stm_fill) rgb_out = 12'hFD2;
                else                   rgb_out = 12'h222;
            end else if ((in_hud_hp_lbl || in_hud_hp_num || in_hud_cl_lbl || in_hud_cl_num ||
                          in_hud_lv_txt || in_hud_pt_txt || in_hud_lv_cnt || in_hud_wnt || in_hud_badge) && font_pixel_on) begin
                if      (in_hud_pt_txt && stat_pts > 6'd0)          rgb_out = COLOR_GOLD;
                else if (in_hud_lv_cnt)                              rgb_out = (lives == 2'd1) ? 12'hF44 : 12'h2F4;
                else if (in_hud_cl_lbl && cleanliness < 7'd30)      rgb_out = 12'hF44;
                else if (in_hud_wnt)                                rgb_out = (wanted_level >= 3'd3) ? 12'hF33 : COLOR_GOLD;
                else if (in_hud_badge && poisoned)                  rgb_out = 12'hC4F;
                else if (in_hud_badge && grace_active)              rgb_out = 12'h2DF;
                else if (in_hud_badge && hardcore_mode)             rgb_out = 12'hF44;
                else if (in_hud_badge)                              rgb_out = is_night ? 12'h8BF : 12'hFE4;
                else                                                rgb_out = COLOR_WHITE;
            end else if (pixel_x >= 10'd38 && pixel_x <= 10'd121 && pixel_y >= 10'd4 && pixel_y <= 10'd17) begin
                if (pixel_x <= 10'd39 || pixel_x >= 10'd120 || pixel_y == 10'd4 || pixel_y == 10'd17) rgb_out = COLOR_WHITE;
                else if (hud_hp_fill) rgb_out = ({hp, 1'b0} >= max_hp) ? 12'h1D3 : ({hp, 2'b00} >= max_hp) ? COLOR_ORANGE : COLOR_RED;
                else rgb_out = 12'h222;
            end else if (pixel_x >= 10'd232 && pixel_x <= 10'd315 && pixel_y >= 10'd4 && pixel_y <= 10'd17) begin
                if (pixel_x <= 10'd233 || pixel_x >= 10'd314 || pixel_y == 10'd4 || pixel_y == 10'd17) rgb_out = COLOR_WHITE;
                else if (hud_cln_fill) rgb_out = (cleanliness >= 7'd50) ? 12'h2DF : (cleanliness >= 7'd30) ? 12'hFB0 : 12'hF22;
                else rgb_out = 12'h222;
            end else begin
                rgb_out = COLOR_PANEL_BG;
            end
        end else if (ov_active) begin
            rgb_out = ov_rgb;
        end else if (in_quest_bar) begin
            if (pixel_y == 10'd458) rgb_out = COLOR_GOLD;
            else if (in_quest_txt && font_pixel_on) rgb_out = boss_defeated ? 12'hFF4 : 12'hFD0;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_stats_modal) begin
            if (pixel_x <= 10'd121 || pixel_x >= 10'd518 || pixel_y <= 10'd73 || pixel_y >= 10'd402) rgb_out = COLOR_GOLD;
            else if (in_st_qbtn) begin
                if (pixel_x == 10'd444 || pixel_x == 10'd509 || pixel_y == 10'd80 || pixel_y == 10'd103)
                    rgb_out = (stat_info_page != 2'd0) ? COLOR_GOLD : 12'h2DF;
                else if (in_st_qtxt && font_pixel_on)
                    rgb_out = (stat_info_page != 2'd0) ? COLOR_GOLD : 12'h2EF;
                else
                    rgb_out = (stat_info_page != 2'd0) ? 12'h224 : 12'h113;
            end
            else if (in_st_hdr && font_pixel_on) rgb_out = COLOR_GOLD;
            else if (in_st_exp && font_pixel_on) rgb_out = (stat_info_page != 2'd0) ? 12'h2EF : 12'hD8F;
            else if (in_st_ftr && font_pixel_on) rgb_out = txt_highlight_gold ? COLOR_GOLD : 12'hCCC;
            else if (in_st_box0) rgb_out = (pixel_x<=149||pixel_x>=490||pixel_y<=133||pixel_y>=174)?((stat_info_page==2'd0 && stat_sel==0)?COLOR_GOLD:12'h446):(in_st_row0&&font_pixel_on)?((stat_info_page!=2'd0)?COLOR_GOLD:(stat_sel==0)?COLOR_GOLD:COLOR_WHITE):((stat_info_page==2'd0 && stat_sel==0)?12'h223:COLOR_PANEL_BG);
            else if (in_st_box1) rgb_out = (pixel_x<=149||pixel_x>=490||pixel_y<=185||pixel_y>=226)?((stat_info_page==2'd0 && stat_sel==1)?COLOR_GOLD:12'h446):(in_st_row1&&font_pixel_on)?((stat_info_page!=2'd0)?12'h2F4:(stat_sel==1)?COLOR_GOLD:COLOR_WHITE):((stat_info_page==2'd0 && stat_sel==1)?12'h223:COLOR_PANEL_BG);
            else if (in_st_box2) rgb_out = (pixel_x<=149||pixel_x>=490||pixel_y<=237||pixel_y>=278)?((stat_info_page==2'd0 && stat_sel==2)?COLOR_GOLD:12'h446):(in_st_row2&&font_pixel_on)?((stat_info_page!=2'd0)?12'h2EF:(stat_sel==2)?COLOR_GOLD:COLOR_WHITE):((stat_info_page==2'd0 && stat_sel==2)?12'h223:COLOR_PANEL_BG);
            else if (in_st_box3) rgb_out = (pixel_x<=149||pixel_x>=490||pixel_y<=289||pixel_y>=330)?((stat_info_page==2'd0 && stat_sel==3)?COLOR_GOLD:12'h446):(in_st_row3&&font_pixel_on)?((stat_info_page!=2'd0)?12'hD8F:(stat_sel==3)?COLOR_GOLD:COLOR_WHITE):((stat_info_page==2'd0 && stat_sel==3)?12'h223:COLOR_PANEL_BG);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_mg_overlay) begin
            if (pixel_x <= 10'd191 || pixel_x >= 10'd448 || pixel_y <= 10'd151 || pixel_y >= 10'd308) rgb_out = COLOR_WHITE;
            else if (in_mg_prompt && font_pixel_on) rgb_out = txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE;
            else if (in_mg_win && font_pixel_on)    rgb_out = (last_loot >= 8'd20) ? 12'hFF2 : (last_loot >= 8'd5) ? 12'h1D3 : 12'hF90;
            else if (in_mg_miss && font_pixel_on)   rgb_out = 12'hF33;
            else if (pixel_y >= 10'd214 && pixel_y <= 10'd253 && cursor_dist <= 10'd1) rgb_out = COLOR_WHITE;
            else if (pixel_y >= 10'd214 && pixel_y <= 10'd253 && cursor_dist == 10'd2) rgb_out = COLOR_BLACK;
            else if (pixel_x >= 10'd218 && pixel_x <= 10'd421 && pixel_y >= 10'd218 && pixel_y <= 10'd249) begin
                if (pixel_x < 10'd220 || pixel_x >= 10'd420 || pixel_y < 10'd220 || pixel_y >= 10'd248) rgb_out = COLOR_WHITE;
                else if (bar_dist <= 10'd4)  rgb_out = 12'hFF2;
                else if (bar_dist <= 10'd18) rgb_out = COLOR_GREEN;
                else if (bar_dist <= 10'd40) rgb_out = 12'hE70;
                else                         rgb_out = 12'h811;
            end else if (pixel_x >= 10'd219 && pixel_x <= 10'd420 && pixel_y >= 10'd273 && pixel_y <= 10'd282) begin
                if (pixel_x == 10'd219 || pixel_x == 10'd420 || pixel_y == 10'd273 || pixel_y == 10'd282) rgb_out = 12'h777;
                else if ((game_state == S_MINIGAME) && ((pixel_x - 10'd220) < {1'b0, mg_timer[8:1]})) rgb_out = (mg_timer > 9'd100) ? 12'h2DF : 12'hF33;
                else rgb_out = 12'h222;
            end else rgb_out = COLOR_PANEL_BG;
        end else if (in_debt_popup) begin
            if (pixel_x == 10'd262 || pixel_x == 10'd377 || pixel_y == 10'd37 || pixel_y == 10'd56) rgb_out = COLOR_ORANGE;
            else if (in_debt_txt && font_pixel_on) rgb_out = COLOR_GOLD;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_npc_popup) begin
            if (world_x == near_nx - 11'd45 || world_x == near_nx + 11'd68 || world_y == near_ny - 11'd24 || world_y == near_ny - 11'd5)
                rgb_out = ((near_npc_idx >= 4'd8) || (near_npc_idx == 4'd5 && super_class != 3'd3)) ? COLOR_RED : 12'h2DF;
            else if (in_npc_txt && font_pixel_on)
                rgb_out = (near_npc_idx == 4'd5 && super_class != 3'd3) ? 12'hF66 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_shw_popup) begin
            if (world_y == 11'd296 || world_y == 11'd315 || ((money >= 14'd15) ? (world_x == 11'd165 || world_x == 11'd314) : (world_x == 11'd189 || world_x == 11'd290)))
                rgb_out = (money >= 14'd15) ? 12'h2DF : COLOR_RED;
            else if (in_shw_txt && font_pixel_on)
                rgb_out = (money >= 14'd15) ? (txt_highlight_gold ? COLOR_GOLD : 12'h7EF) : 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_fnt_popup) begin
            if (world_y == 11'd525 || world_y == 11'd544 || ((money >= 14'd25) ? (world_x == 11'd853 || world_x == 11'd1002) : (world_x == 11'd877 || world_x == 11'd978)))
                rgb_out = (money >= 14'd25) ? 12'h2EF : COLOR_RED;
            else if (in_fnt_txt && font_pixel_on)
                rgb_out = (money >= 14'd25) ? (txt_highlight_gold ? COLOR_GOLD : 12'h7EF) : 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_hsp_popup) begin
            if (world_y == 11'd392 || world_y == 11'd411 || ((hp >= max_hp && !poisoned && sp >= 4'd10) ? (world_x == 11'd899 || world_x == 11'd988) : (money >= 14'd15) ? (world_x == 11'd875 || world_x == 11'd1012) : (world_x == 11'd893 || world_x == 11'd994)))
                rgb_out = (hp >= max_hp && !poisoned && sp >= 4'd10) ? 12'h2DF : (money >= 14'd15) ? 12'h1D3 : COLOR_RED;
            else if (in_hsp_txt && font_pixel_on)
                rgb_out = (hp >= max_hp && !poisoned && sp >= 4'd10) ? 12'h7EF : (money >= 14'd15) ? (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE) : 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_gat_popup) begin
            if (world_y == 11'd632 || world_y == 11'd651 || ((money >= 14'd20) ? (world_x == 11'd547 || world_x == 11'd636) : (world_x == 11'd541 || world_x == 11'd642)))
                rgb_out = (money >= 14'd20) ? COLOR_GOLD : COLOR_RED;
            else if (in_gat_txt && font_pixel_on)
                rgb_out = (money >= 14'd20) ? (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE) : 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_str_popup) begin
            if (world_x == 11'd823 || world_x == 11'd936 || world_y == 11'd1064 || world_y == 11'd1083)
                rgb_out = (!is_night && (wanted_level >= 3'd4 || (cleanliness < 7'd30))) ? COLOR_RED : (is_night ? 12'hB4F : COLOR_GOLD);
            else if (in_str_txt && font_pixel_on)
                rgb_out = (!is_night && (wanted_level >= 3'd4 || (cleanliness < 7'd30))) ? 12'hF66 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_gear_popup) begin
            if (world_x == 11'd1527 || world_x == 11'd1640 || world_y == 11'd200 || world_y == 11'd219)
                rgb_out = (!is_night && (wanted_level >= 3'd4 || (cleanliness < 7'd30))) ? COLOR_RED : 12'hF82;
            else if (in_gear_txt && font_pixel_on)
                rgb_out = (!is_night && (wanted_level >= 3'd4 || (cleanliness < 7'd30))) ? 12'hF66 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_cmp_popup) begin
            if (world_x == 11'd1335 || world_x == 11'd1448 || world_y == 11'd392 || world_y == 11'd411)
                rgb_out = (super_class == 3'd4) ? COLOR_GOLD : COLOR_RED;
            else if (in_cmp_txt && font_pixel_on)
                rgb_out = (super_class == 3'd4) ? (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE) : 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_wrk_popup) begin
            if (world_x == work_ax - 11'd57 || world_x == work_ax + 11'd56 || world_y == work_ay - 11'd40 || world_y == work_ay - 11'd21)
                rgb_out = (work_cd > 6'd0) ? COLOR_ORANGE : 12'h2DF;
            else if (in_wrk_txt && font_pixel_on)
                rgb_out = (work_cd > 6'd0) ? 12'hFD6 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_mns_popup) begin
            if (world_x == heist_ax - 11'd57 || world_x == heist_ax + 11'd56 || world_y == heist_ay - 11'd40 || world_y == heist_ay - 11'd21)
                rgb_out = (mns_is_mansion && super_class != 3'd1) ? COLOR_RED : (mansion_cd > 7'd0) ? COLOR_ORANGE : COLOR_GOLD;
            else if (in_mns_txt && font_pixel_on)
                rgb_out = (mns_is_mansion && super_class != 3'd1) ? 12'hF66 : (mansion_cd > 7'd0) ? 12'hFD6 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_ofc_popup) begin
            if (world_x == 11'd1739 || world_x == 11'd1876 || world_y == 11'd456 || world_y == 11'd475)
                rgb_out = (super_class == 3'd0 || !has_vip_pass) ? COLOR_RED : 12'hD6F;
            else if (in_ofc_txt && font_pixel_on)
                rgb_out = (super_class == 3'd0 || !has_vip_pass) ? 12'hF66 : (txt_highlight_gold ? COLOR_GOLD : COLOR_WHITE);
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_maf_popup) begin
            if (world_x == 11'd1643 || world_x == 11'd1780 || world_y == 11'd881 || world_y == 11'd900)
                rgb_out = COLOR_RED;
            else if (in_maf_txt && font_pixel_on)
                rgb_out = 12'hF66;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_cd_popup) begin
            if (world_x == near_tx - 11'd18 || world_x == near_tx + 11'd49 || world_y == near_ty - 11'd36 || world_y == near_ty - 11'd5) rgb_out = 12'hF42;
            else if (in_cd_text && font_pixel_on) rgb_out = 12'hFD6;
            else if (world_x >= near_tx - 11'd14 && world_x <= near_tx + 11'd45 && world_y >= near_ty - 11'd12 && world_y <= near_ty - 11'd9)
                rgb_out = ((world_x - (near_tx - 11'd14)) < {4'd0, near_trash_cd, 1'b0}) ? COLOR_ORANGE : 12'h333;
            else rgb_out = COLOR_PANEL_BG;
        end else if (in_rdy_popup) begin
            if (world_x == near_tx - 11'd4 || world_x == near_tx + 11'd35 || world_y == near_ty - 11'd24 || world_y == near_ty - 11'd5) rgb_out = COLOR_GOLD;
            else if (in_rdy_text && font_pixel_on) rgb_out = COLOR_GOLD;
            else rgb_out = COLOR_PANEL_BG;
        end else begin
            rgb_out = world_shaded_rgb;
        end
    end

    always @(*) begin
        vga_r = rgb_out[11:8];
        vga_g = rgb_out[7:4];
        vga_b = rgb_out[3:0];
    end

endmodule
