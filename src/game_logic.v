`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: game_logic
// Description: Full RPG & Survival World FSM for Peniaphobia:
//              - 1920x1440 (60x45) Slum -> $20 Gate -> City + Store + Mansion +
//                Company Tower + House + Boss Office
//              - Difficulty Selection (Easy 3 / Normal 2 / Hardcore 1 Lives)
//              - 8 NPCs (Interactive Menu: Fight, Beg 60/25/15, Thief Steal, Hustler Bribe)
//              - Wanted 0..5 Stars (60s passive decay, SWAT at 5*, Store closed >=4*)
//              - Two-Tier Classes (Base Lv.5 $50, Super Lv.15 $300)
//              - SW[15] Cheat (Lv.99, $9999, 60 Stat Pts) & Big City Dumpsters
//////////////////////////////////////////////////////////////////////////////////

module game_logic #(
    parameter integer MOVE_DIV_MAX = 1_666_666, // 60 Hz @ 100 MHz
    parameter integer SEC_DIV_MAX  = 99_999_999,// 1.0 s @ 100 MHz
    parameter integer DAY_SECS     = 120,       // Full Day/Night cycle length in seconds
    parameter [3:0]   INIT_STATE   = 4'd9       // Start at S_TITLE (4'd9)
)(
    input  wire        clk,
    input  wire        rst,
    // Controls (merged Nintendo controller + board buttons/switches)
    input  wire        move_u,
    input  wire        move_d,
    input  wire        move_l,
    input  wire        move_r,
    input  wire        action_pulse,     // Button A / BTNC
    input  wire        cancel_pulse,     // Button B
    input  wire        stat_menu_sw,     // Synced SW[1]
    input  wire        sprint_held,      // Joy B | SW[5]
    input  wire        hardcore_sw,      // Synced SW[4]
    input  wire        cheat_sw,         // Synced SW[15]
    input  wire [15:0] rnd_data,
    // World & Camera outputs
    output reg  [10:0] player_x,
    output reg  [10:0] player_y,
    output reg         player_face_left = 1'b0,
    output wire        player_walking,
    output wire [10:0] cam_x,
    output wire [10:0] cam_y,
    output reg         city_unlocked,
    // Proximity & World Objects
    output wire        in_range,
    output wire        can_loot,
    output wire        can_interact,
    output reg  [2:0]  near_trash_idx,
    output wire [5:0]  near_trash_cd,
    output wire [7:0]  trash_ready_mask,
    output wire        near_shower,
    output wire        near_fountain,
    output wire        near_hospital,
    output wire        near_gate,
    output wire        near_store,
    output wire        near_gear_shop,
    output wire        near_mansion,
    output wire        near_office,
    output wire        near_company,
    output wire        near_work,
    output wire        near_mafia_gate,
    output wire        near_npc,
    output wire [3:0]  near_npc_idx,
    output wire [9:0]  npc_alive_mask,
    output wire [109:0] npc_x_flat,
    output wire [109:0] npc_y_flat,
    output wire [9:0]  npc_aggro_mask,
    output wire        grace_active,
    // Economy, Time & World State
    output reg  [13:0] money,
    output reg  [7:0]  last_loot,        // 0=Miss, 1..255 = $ amount won
    output reg  [3:0]  game_state,       // 0..15
    output reg         mg_is_steal,      // 0=Trash loot, 1=Thief NPC Steal
    output reg  [7:0]  mg_target,
    output reg  [7:0]  mg_cursor,
    output reg  [8:0]  mg_timer,
    output reg  [6:0]  play_min,
    output reg  [5:0]  play_sec,
    // Survival & RPG Progression
    output reg  [6:0]  hp,
    output wire [6:0]  max_hp,
    output wire [6:0]  atk_dmg,
    output wire [3:0]  player_def,
    output reg  [1:0]  player_class,     // 0=Beggar, 1=Thief, 2=Thug
    output reg  [2:0]  super_class,      // 0=None, 1=Phantom, 2=Shoplifter, 3=Yakuza, 4=Tycoon
    output reg  [1:0]  diff_mode,        // 0=Easy, 1=Normal, 2=Hardcore
    output reg  [1:0]  lives,            // Remaining lives (0..3)
    output wire        eff_hardcore,
    output reg  [6:0]  cleanliness,      // 0..100
    output reg  [6:0]  stamina,          // 0..100
    output reg  [3:0]  sp,               // 0..10
    output reg  [2:0]  wanted_level,     // 0..5
    output wire [1:0]  day_phase,        // 0=DAY, 1=DUSK, 2=NIGHT
    output reg  [5:0]  day_num,
    output reg         poisoned,
    output reg  [1:0]  debt_banner,      // 0=None, 1=Paid, 2=Overdue, 3=Empty! $0
    output wire [6:0]  mansion_cd,       // Active heist/company cooldown
    output wire [6:0]  store_cd,         // Store heist cooldown (Shoplifter)
    output wire [6:0]  company_cd,       // Company collect cooldown (Corrupt Tycoon)
    output wire [5:0]  work_cd,          // Nearest Work Office cooldown (0..30s)
    output reg         has_vip_pass,     // $500 Black Market VIP Pass for Parliament Boss
    output reg  [3:0]  active_npc_idx_out,
    output reg         boss_defeated,
    output reg  [6:0]  win_min,
    output reg  [5:0]  win_sec,
    output reg  [1:0]  victory_rank,     // 0=S, 1=A, 2=B, 3=C
    // Level & Upgrade Menu
    output reg  [6:0]  level,
    output reg  [7:0]  exp,
    output wire [7:0]  exp_next,
    output reg  [5:0]  stat_pts,
    output reg  [1:0]  stat_sel,
    output reg  [1:0]  stat_info_page,   // 0=Upgrade, 1=? Stats, 2=? Class/Skill
    output reg  [3:0]  stat_atk,
    output reg  [3:0]  stat_hp,
    output reg  [3:0]  stat_spd,
    output reg  [3:0]  stat_luk,
    // Inventory & Equipment
    output reg  [3:0]  inv_bread,
    output reg  [3:0]  inv_soap,
    output reg  [3:0]  inv_smoke,
    output reg  [3:0]  inv_energy,
    output reg  [3:0]  inv_syringe,
    output reg  [1:0]  eq_weapon,        // 0=None, 1=T1, 2=T2
    output reg  [1:0]  eq_armor,         // 0=None, 1=T1, 2=T2
    output reg  [1:0]  eq_boots,         // 0=None, 1=T1, 2=T2
    // Interactive Overlays (Shop / Evo / Lockpick / Menus)
    output reg         shop_is_gear,     // 0=Item Store, 1=Gear Shop
    output reg  [3:0]  shop_sel,
    output reg  [1:0]  evo_sel,
    output reg         evo_info_open,    // 1 when [B] ? Class Info is open in S_EVO
    output reg         lp_is_steal,      // 1=3-stage NPC Steal, 0=Building Heist
    output reg  [1:0]  lp_stage,
    output reg  [7:0]  lp_target,
    output reg  [7:0]  lp_cursor,
    output reg  [8:0]  lp_timer,
    output wire [7:0]  lp_half,
    // Turn-Based Battle state outputs
    output wire [3:0]  b_state,
    output wire        b_info_open,
    output wire [1:0]  b_menu_sel,
    output wire [2:0]  b_item_sel,
    output wire [2:0]  b_syringe_cd,
    output wire [7:0]  b_target,
    output wire [7:0]  b_cursor,
    output wire [8:0]  b_timer,
    output wire [6:0]  b_crit_half,
    output wire [6:0]  b_hit_half,
    output wire [6:0]  b_dodge_half,
    output wire [6:0]  b_flee_half,
    output wire [7:0]  b_enemy_hp,
    output wire [7:0]  b_enemy_max_hp,
    output wire [2:0]  b_cur_enemy_id,
    output wire [6:0]  b_player_hp,
    output wire [3:0]  b_sp,
    output wire [3:0]  b_msg,
    output wire [6:0]  b_last_dmg,
    output wire [6:0]  b_reward_gold,
    output wire        b_enemy_enraged,
    output wire        b_enemy_charging,
    output wire        b_enemy_stunned,
    output wire        b_is_ambush,
    output wire [1:0]  b_hits_left,
    output wire [1:0]  b_max_hits,
    // 1-clock Audio SFX triggers
    output wire        sfx_coin,
    output wire        sfx_hit,
    output wire        sfx_crit,
    output wire        sfx_miss,
    output wire        sfx_levelup,
    output wire        sfx_alarm
);

    localparam [3:0] S_EXPLORE   = 4'd0,
                     S_MINIGAME  = 4'd1,
                     S_RESULT    = 4'd2,
                     S_STATS     = 4'd3,
                     S_BATTLE    = 4'd4,
                     S_SHOP      = 4'd5,
                     S_EVO       = 4'd6,
                     S_LOCKPICK  = 4'd7,
                     S_VICTORY   = 4'd8,
                     S_TITLE     = 4'd9,
                     S_TUTORIAL  = 4'd10,
                     S_GAMEOVER  = 4'd11,
                     S_DIFF_SEL  = 4'd12,
                     S_NPC_MENU  = 4'd13,
                     S_INTRO     = 4'd14,
                     S_COMPANY   = 4'd15;

    localparam integer DAY_END  = DAY_SECS / 2;
    localparam integer DUSK_END = (DAY_SECS * 2) / 3;

    assign eff_hardcore = (diff_mode == 2'd2) || hardcore_sw;

    // -------------------------------------------------------------------------
    // 1. Frame (60 Hz) & Second (1 Hz) Clock Dividers + Edge Pulses
    // -------------------------------------------------------------------------
    reg [20:0] move_clk_div = 21'd0;
    reg        move_tick    = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            move_clk_div <= 21'd0;
            move_tick    <= 1'b0;
        end else if (move_clk_div >= MOVE_DIV_MAX) begin
            move_clk_div <= 21'd0;
            move_tick    <= 1'b1;
        end else begin
            move_clk_div <= move_clk_div + 1'b1;
            move_tick    <= 1'b0;
        end
    end

    reg [26:0] sec_clk_div = 27'd0;
    reg        sec_tick    = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            sec_clk_div <= 27'd0;
            sec_tick    <= 1'b0;
        end else if (sec_clk_div >= SEC_DIV_MAX) begin
            sec_clk_div <= 27'd0;
            sec_tick    <= 1'b1;
        end else begin
            sec_clk_div <= sec_clk_div + 1'b1;
            sec_tick    <= 1'b0;
        end
    end

    reg move_u_prev = 1'b0, move_d_prev = 1'b0, move_l_prev = 1'b0, move_r_prev = 1'b0;
    reg cheat_sw_prev = 1'b0;
    always @(posedge clk) begin
        if (rst) begin
            move_u_prev   <= 1'b0; move_d_prev <= 1'b0;
            move_l_prev   <= 1'b0; move_r_prev <= 1'b0;
            cheat_sw_prev <= 1'b0;
        end else begin
            move_u_prev   <= move_u; move_d_prev <= move_d;
            move_l_prev   <= move_l; move_r_prev <= move_r;
            cheat_sw_prev <= cheat_sw;
        end
    end
    wire move_u_pulse = move_u & ~move_u_prev;
    wire move_d_pulse = move_d & ~move_d_prev;
    wire move_l_pulse = move_l & ~move_l_prev;
    wire move_r_pulse = move_r & ~move_r_prev;
    wire cheat_pulse  = cheat_sw & ~cheat_sw_prev;

    // -------------------------------------------------------------------------
    // 2. Derived RPG Stats (with Base + Super Class & Equipment bonuses)
    // -------------------------------------------------------------------------
    wire [3:0] hp_ups  = (stat_hp  > 4'd1) ? (stat_hp  - 4'd1) : 4'd0;
    wire [3:0] atk_ups = (stat_atk > 4'd1) ? (stat_atk - 4'd1) : 4'd0;
    wire [3:0] luk_ups = (stat_luk > 4'd1) ? (stat_luk - 4'd1) : 4'd0;

    wire [4:0] cls_luk_bon  = ((player_class == 2'd1) ? 5'd1 : 5'd0) +
                              ((super_class == 3'd1) ? 5'd1 : 5'd0);
    wire [4:0] eff_luk_sum  = {1'b0, luk_ups} + cls_luk_bon;
    wire [3:0] eff_luk_ups  = (eff_luk_sum > 5'd15) ? 4'd15 : eff_luk_sum[3:0];
    wire [3:0] eff_luk_stat = (eff_luk_ups < 4'd15) ? (eff_luk_ups + 4'd1) : 4'd15;
    wire [6:0] lvl_ups      = (level > 7'd1) ? (level - 7'd1) : 7'd0;

    wire [6:0] max_hp_raw = 7'd20 + {1'b0, hp_ups, 2'b00} +
                            ((eq_armor == 2'd2)     ? 7'd10 : 7'd0) +
                            ((player_class == 2'd2) ? 7'd8  : 7'd0) +
                            ((super_class == 3'd3)  ? 7'd8  :
                             (super_class == 3'd4)  ? 7'd4  : 7'd0);
    assign max_hp     = (max_hp_raw > 7'd99) ? 7'd99 : max_hp_raw;
    assign atk_dmg    = 7'd5 + {3'd0, atk_ups} +
                        ((eq_weapon == 2'd2)    ? 7'd7 : (eq_weapon == 2'd1) ? 7'd3 : 7'd0) +
                        ((player_class == 2'd2) ? 7'd2 : 7'd0) +
                        ((super_class == 3'd3)  ? 7'd3 : (super_class == 3'd4) ? 7'd1 : 7'd0);
    assign player_def = ((eq_armor == 2'd2)     ? 4'd5 : (eq_armor == 2'd1) ? 4'd2 : 4'd0) +
                        ((player_class == 2'd2) ? 4'd1 : 4'd0) +
                        ((super_class == 3'd3 || super_class == 3'd4) ? 4'd1 : 4'd0);

    // SPD stat affects timing bars & dodge ONLY (does NOT increase walk/run speed)
    wire [4:0] eff_spd_sum  = {1'b0, stat_spd} +
                              ((eq_boots == 2'd2)    ? 5'd4 : (eq_boots == 2'd1) ? 5'd2 : 5'd0) +
                              ((player_class == 2'd1) ? 5'd2 : 5'd0) +
                              ((super_class == 3'd2)  ? 5'd2 : (super_class == 3'd1) ? 5'd1 : 5'd0);
    wire [3:0] eff_spd_stat = (eff_spd_sum > 5'd15) ? 4'd15 : eff_spd_sum[3:0];
    wire [3:0] eff_spd_ups  = (eff_spd_stat > 4'd1) ? (eff_spd_stat - 4'd1) : 4'd0;

    wire [7:0] exp_calc = 8'd10 + ({lvl_ups[5:0], 2'b00}) + {1'b0, lvl_ups};
    assign exp_next     = (exp_calc > 8'd200) ? 8'd200 : exp_calc;

    reg  [7:0] day_sec = 8'd0;
    assign day_phase = (day_sec < DAY_END[7:0])  ? 2'd0 :
                       (day_sec < DUSK_END[7:0]) ? 2'd1 : 2'd2;
    wire is_night = (day_phase == 2'd2);

    // -------------------------------------------------------------------------
    // 3. Camera Follow (Centered on 24x32 Player, Clamped to 1920x1440 World)
    // -------------------------------------------------------------------------
    assign cam_x = (player_x < 11'd308)  ? 11'd0    :
                   (player_x > 11'd1588) ? 11'd1280 : (player_x - 11'd308);
    assign cam_y = (player_y < 11'd224)  ? 11'd0    :
                   (player_y > 11'd1184) ? 11'd960  : (player_y - 11'd224);

    // -------------------------------------------------------------------------
    // 4. Stamina/Sprint & Walk Speed (stat_spd decoupled) + 4-Corner Collision
    // -------------------------------------------------------------------------
    localparam [10:0] PLAYER_MIN_X = 11'd8;
    localparam [10:0] PLAYER_MAX_X = 11'd1888;
    localparam [10:0] PLAYER_MIN_Y = 11'd64;
    localparam [10:0] PLAYER_MAX_Y = 11'd1372;

    reg        stamina_exhausted = 1'b0;
    reg        stam_drain_tog    = 1'b0;
    reg  [1:0] stam_reg_cnt      = 2'd0;

    wire any_move  = move_u | move_d | move_l | move_r;
    assign player_walking = (game_state == S_EXPLORE) && any_move;
    wire sprinting = (game_state == S_EXPLORE) && sprint_held && any_move &&
                     !stamina_exhausted && (stamina > 7'd0);

    reg  [1:0]  spd_frac   = 2'd0;
    wire [5:0]  cls_run_q2 = (super_class == 3'd2) ? 6'd2 : (player_class == 2'd1) ? 6'd1 : 6'd0;
    wire [5:0]  boots_q2   = (eq_boots == 2'd2) ? 6'd2 : (eq_boots == 2'd1) ? 6'd1 : 6'd0;
    wire [5:0]  speed_q2   = 6'd4 + boots_q2 + cls_run_q2 + (sprinting ? 6'd3 : 6'd0);
    wire [5:0]  step_sum   = {4'd0, spd_frac} + speed_q2;
    wire [10:0] step_px    = {7'd0, step_sum[5:2]};

    wire [10:0] next_x = (move_l && !move_r) ? ((player_x > PLAYER_MIN_X + step_px) ? (player_x - step_px) : PLAYER_MIN_X) :
                         (move_r && !move_l) ? ((player_x + step_px < PLAYER_MAX_X) ? (player_x + step_px) : PLAYER_MAX_X) : player_x;
    wire [10:0] next_y = (move_u && !move_d) ? ((player_y > PLAYER_MIN_Y + step_px) ? (player_y - step_px) : PLAYER_MIN_Y) :
                         (move_d && !move_u) ? ((player_y + step_px < PLAYER_MAX_Y) ? (player_y + step_px) : PLAYER_MAX_Y) : player_y;

    reg        move_x_pend = 1'b0, move_y_pend = 1'b0;
    reg [10:0] move_x_cand = 11'd168, move_y_cand = 11'd656;

    wire [10:0] map_chk_l = move_x_pend ? (move_x_cand + 11'd4)  : (player_x + 11'd4);
    wire [10:0] map_chk_r = move_x_pend ? (move_x_cand + 11'd19) : (player_x + 11'd19);
    wire [10:0] map_chk_t = move_y_pend ? (move_y_cand + 11'd12) : (player_y + 11'd12);
    wire [10:0] map_chk_b = move_y_pend ? (move_y_cand + 11'd30) : (player_y + 11'd30);

    wire sxy0, sxy1, sxy2, sxy3;
    wire is_yakuza_cls = (super_class == 3'd3);
    city_map map_xy0 (.tile_x(map_chk_l[10:5]), .tile_y(map_chk_t[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_cls), .tile_type(), .is_solid(sxy0));
    city_map map_xy1 (.tile_x(map_chk_r[10:5]), .tile_y(map_chk_t[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_cls), .tile_type(), .is_solid(sxy1));
    city_map map_xy2 (.tile_x(map_chk_l[10:5]), .tile_y(map_chk_b[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_cls), .tile_type(), .is_solid(sxy2));
    city_map map_xy3 (.tile_x(map_chk_r[10:5]), .tile_y(map_chk_b[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_cls), .tile_type(), .is_solid(sxy3));
    wire xy_blocked = sxy0 | sxy1 | sxy2 | sxy3;

    // -------------------------------------------------------------------------
    // 5. Interactive World Objects (8 Trash/Dumpsters, Shower, Hospital, Gate,
    //    Store, Mansion/Houses, Company, Office, 8 NPCs)
    // -------------------------------------------------------------------------
    wire [10:0] px_center = player_x + 11'd12;
    wire [10:0] py_center = player_y + 11'd16;

    // 5a. Eight Trash Cans (0..3 Slum small cans, 4..7 Big City Dumpsters)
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

    wire [7:0] in_range_vec;
    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : gen_trash_prox
            wire [10:0] txc = trash_x_arr[g] + ((g >= 4) ? 11'd24 : 11'd16);
            wire [10:0] tyc = trash_y_arr[g] + 11'd22;
            wire [10:0] dxg = (px_center >= txc) ? (px_center - txc) : (txc - px_center);
            wire [10:0] dyg = (py_center >= tyc) ? (py_center - tyc) : (tyc - py_center);
            assign in_range_vec[g] = (dxg <= ((g >= 4) ? 11'd54 : 11'd48)) && (dyg <= 11'd48) &&
                                     ((g < 4) || city_unlocked);
        end
    endgenerate

    assign in_range = |in_range_vec;
    always @(*) begin
        if      (in_range_vec[0]) near_trash_idx = 3'd0;
        else if (in_range_vec[1]) near_trash_idx = 3'd1;
        else if (in_range_vec[2]) near_trash_idx = 3'd2;
        else if (in_range_vec[3]) near_trash_idx = 3'd3;
        else if (in_range_vec[4]) near_trash_idx = 3'd4;
        else if (in_range_vec[5]) near_trash_idx = 3'd5;
        else if (in_range_vec[6]) near_trash_idx = 3'd6;
        else if (in_range_vec[7]) near_trash_idx = 3'd7;
        else                      near_trash_idx = 3'd0;
    end

    reg [5:0] trash_cd [0:7];
    reg [2:0] active_trash_idx = 3'd0;

    assign near_trash_cd    = in_range ? trash_cd[near_trash_idx] : 6'd0;
    assign trash_ready_mask = {
        (trash_cd[7] == 6'd0), (trash_cd[6] == 6'd0), (trash_cd[5] == 6'd0), (trash_cd[4] == 6'd0),
        (trash_cd[3] == 6'd0), (trash_cd[2] == 6'd0), (trash_cd[1] == 6'd0), (trash_cd[0] == 6'd0)
    };
    assign can_loot = (game_state == S_EXPLORE) && in_range && (near_trash_cd == 6'd0);

    // 5b. Slum Shower (240, 336) & City Hospital (944, 432) & Giant Plaza Fountain (928, 544)
    wire [10:0] dx_sh = (px_center >= 11'd240) ? (px_center - 11'd240) : (11'd240 - px_center);
    wire [10:0] dy_sh = (py_center >= 11'd336) ? (py_center - 11'd336) : (11'd336 - py_center);
    assign near_shower = (dx_sh <= 11'd44) && (dy_sh <= 11'd44);

    wire [10:0] dx_hs = (px_center >= 11'd944) ? (px_center - 11'd944) : (11'd944 - px_center);
    wire [10:0] dy_hs = (py_center >= 11'd432) ? (py_center - 11'd432) : (11'd432 - py_center);
    assign near_hospital = city_unlocked && (dx_hs <= 11'd48) && (dy_hs <= 11'd52);

    wire [10:0] dx_ft = (px_center >= 11'd928) ? (px_center - 11'd928) : (11'd928 - px_center);
    wire [10:0] dy_ft = (py_center >= 11'd544) ? (py_center - 11'd544) : (11'd544 - py_center);
    assign near_fountain = city_unlocked && (dx_ft <= 11'd124) && (dy_ft <= 11'd88) && !near_hospital;

    // 5d. City Toll Gate (592, 672)
    wire [10:0] dx_gt = (px_center >= 11'd592) ? (px_center - 11'd592) : (11'd592 - px_center);
    wire [10:0] dy_gt = (py_center >= 11'd672) ? (py_center - 11'd672) : (11'd672 - py_center);
    assign near_gate = (!city_unlocked) && (dx_gt <= 11'd52) && (dy_gt <= 11'd60);

    // 5e. South-West Item Store (880, 1104) & North-East Armory Gear Shop (1584, 240)
    wire [10:0] dx_st = (px_center >= 11'd880) ? (px_center - 11'd880) : (11'd880 - px_center);
    wire [10:0] dy_st = (py_center >= 11'd1104) ? (py_center - 11'd1104) : (11'd1104 - py_center);
    assign near_store = city_unlocked && (dx_st <= 11'd48) && (dy_st <= 11'd52);

    wire [10:0] dx_gs = (px_center >= 11'd1584) ? (px_center - 11'd1584) : (11'd1584 - px_center);
    wire [10:0] dy_gs = (py_center >= 11'd240) ? (py_center - 11'd240) : (11'd240 - py_center);
    assign near_gear_shop = city_unlocked && (dx_gs <= 11'd48) && (dy_gs <= 11'd52);

    // 5f. Company Building Door (1392, 432) + 3 Odd-Job Work Offices (1136,240), (1424,592), (1456,1264)
    wire [10:0] dx_cp = (px_center >= 11'd1392) ? (px_center - 11'd1392) : (11'd1392 - px_center);
    wire [10:0] dy_cp = (py_center >= 11'd432)  ? (py_center - 11'd432)  : (11'd432  - py_center);
    assign near_company = city_unlocked && (dx_cp <= 11'd48) && (dy_cp <= 11'd52);

    reg [5:0] work_cd_reg [0:2];
    reg [1:0] active_work_idx = 2'd0;
    wire [10:0] dx_w0 = (px_center >= 11'd1136) ? (px_center - 11'd1136) : (11'd1136 - px_center);
    wire [10:0] dy_w0 = (py_center >= 11'd240)  ? (py_center - 11'd240)  : (11'd240  - py_center);
    wire        near_w0 = city_unlocked && (dx_w0 <= 11'd48) && (dy_w0 <= 11'd52);
    wire [10:0] dx_w1 = (px_center >= 11'd1424) ? (px_center - 11'd1424) : (11'd1424 - px_center);
    wire [10:0] dy_w1 = (py_center >= 11'd592)  ? (py_center - 11'd592)  : (11'd592  - py_center);
    wire        near_w1 = city_unlocked && (dx_w1 <= 11'd48) && (dy_w1 <= 11'd52);
    wire [10:0] dx_w2 = (px_center >= 11'd1456) ? (px_center - 11'd1456) : (11'd1456 - px_center);
    wire [10:0] dy_w2 = (py_center >= 11'd1264) ? (py_center - 11'd1264) : (11'd1264 - py_center);
    wire        near_w2 = city_unlocked && (dx_w2 <= 11'd48) && (dy_w2 <= 11'd52);
    assign near_work = near_w0 || near_w1 || near_w2;
    assign work_cd   = near_w0 ? work_cd_reg[0] : near_w1 ? work_cd_reg[1] : near_w2 ? work_cd_reg[2] : 6'd0;

    // 5g. Rob-able Buildings:
    //     Slum Shack (368,272), Big Mansion (1072,752),
    //     5 City Houses: #0(880,784), #1(1392,784), #2(1392,1104), #3(1072,1264), #4(1808,1264)
    reg [5:0] shack_cd = 6'd0;
    reg [5:0] house_cd_arr [0:4];
    reg [2:0] active_house_idx = 3'd0;
    reg [6:0] mansion_cd_reg = 7'd0, store_cd_reg = 7'd0, company_cd_reg = 7'd0;
    reg [1:0] heist_bldg = 2'd0; // 0=Shack, 1=House, 2=Mansion (Phantom), 3=Store (Shoplifter)
    assign store_cd      = store_cd_reg;
    assign company_cd    = company_cd_reg;

    wire [10:0] dx_shk = (px_center >= 11'd368)  ? (px_center - 11'd368)  : (11'd368  - px_center);
    wire [10:0] dy_shk = (py_center >= 11'd272)  ? (py_center - 11'd272)  : (11'd272  - py_center);
    wire        near_shack_door = (dx_shk <= 11'd44) && (dy_shk <= 11'd48);

    wire [10:0] dx_h0 = (px_center >= 11'd880)  ? (px_center - 11'd880)  : (11'd880  - px_center);
    wire [10:0] dy_h0 = (py_center >= 11'd784)  ? (py_center - 11'd784)  : (11'd784  - py_center);
    wire        near_hse0 = city_unlocked && (dx_h0 <= 11'd48) && (dy_h0 <= 11'd52);
    wire [10:0] dx_h1 = (px_center >= 11'd1392) ? (px_center - 11'd1392) : (11'd1392 - px_center);
    wire [10:0] dy_h1 = (py_center >= 11'd784)  ? (py_center - 11'd784)  : (11'd784  - py_center);
    wire        near_hse1 = city_unlocked && (dx_h1 <= 11'd48) && (dy_h1 <= 11'd52);
    wire [10:0] dx_h2 = (px_center >= 11'd1392) ? (px_center - 11'd1392) : (11'd1392 - px_center);
    wire [10:0] dy_h2 = (py_center >= 11'd1104) ? (py_center - 11'd1104) : (11'd1104 - py_center);
    wire        near_hse2 = city_unlocked && (dx_h2 <= 11'd48) && (dy_h2 <= 11'd52);
    wire [10:0] dx_h3 = (px_center >= 11'd1072) ? (px_center - 11'd1072) : (11'd1072 - px_center);
    wire [10:0] dy_h3 = (py_center >= 11'd1264) ? (py_center - 11'd1264) : (11'd1264 - py_center);
    wire        near_hse3 = city_unlocked && (dx_h3 <= 11'd48) && (dy_h3 <= 11'd52);
    wire [10:0] dx_h4 = (px_center >= 11'd1808) ? (px_center - 11'd1808) : (11'd1808 - px_center);
    wire [10:0] dy_h4 = (py_center >= 11'd1264) ? (py_center - 11'd1264) : (11'd1264 - py_center);
    wire        near_hse4 = city_unlocked && (dx_h4 <= 11'd48) && (dy_h4 <= 11'd52);

    wire [2:0]  near_house_idx  = near_hse0 ? 3'd0 : near_hse1 ? 3'd1 : near_hse2 ? 3'd2 : near_hse3 ? 3'd3 : 3'd4;
    wire        near_house_door = near_hse0 || near_hse1 || near_hse2 || near_hse3 || near_hse4;

    wire [10:0] dx_mn = (px_center >= 11'd1072) ? (px_center - 11'd1072) : (11'd1072 - px_center);
    wire [10:0] dy_mn = (py_center >= 11'd752)  ? (py_center - 11'd752)  : (11'd752  - py_center);
    wire        near_mansion_door = city_unlocked && (dx_mn <= 11'd48) && (dy_mn <= 11'd52);

    assign near_mansion = near_mansion_door || near_house_door || near_shack_door;
    assign mansion_cd   = near_mansion_door ? mansion_cd_reg :
                          near_house_door   ? {1'b0, house_cd_arr[near_house_idx]} :
                          near_shack_door   ? {1'b0, shack_cd} : mansion_cd_reg;

    // 5h. Parliament Final Boss Door (1808, 432) & Mafia Alley Gate (1728, 912)
    wire [10:0] dx_of = (px_center >= 11'd1808) ? (px_center - 11'd1808) : (11'd1808 - px_center);
    wire [10:0] dy_of = (py_center >= 11'd432)  ? (py_center - 11'd432)  : (11'd432  - py_center);
    assign near_office     = city_unlocked && (dx_of <= 11'd48) && (dy_of <= 11'd52);
    assign near_mafia_gate = city_unlocked && (super_class != 3'd3) &&
                             (px_center >= 11'd1688) && (px_center <= 11'd1744) &&
                             (py_center >= 11'd864)  && (py_center <= 11'd992);

    // 5i. Ten Patrol NPCs (#0..#5 peaceful, #6..#7 Cops, #8..#9 aggressive Gangsters)
    reg [5:0] npc_cd [0:9];
    reg [3:0] active_npc_idx  = 4'd0;
    reg [2:0] active_enemy_id = 3'd0;
    reg [1:0] grace_timer     = 2'd0;
    reg       heist_alert_reg = 1'b0;

    always @(*) active_npc_idx_out = active_npc_idx;

    assign grace_active   = (grace_timer > 2'd0);
    assign npc_alive_mask = {
        (npc_cd[9] == 6'd0), (npc_cd[8] == 6'd0),
        (npc_cd[7] == 6'd0), (npc_cd[6] == 6'd0), (npc_cd[5] == 6'd0), (npc_cd[4] == 6'd0),
        (npc_cd[3] == 6'd0), (npc_cd[2] == 6'd0), (npc_cd[1] == 6'd0), (npc_cd[0] == 6'd0)
    };

    wire       npc_caught;
    wire [3:0] caught_npc_idx;

    npc_ai npc_ai_inst (
        .clk(clk), .rst(rst), .move_tick(move_tick),
        .freeze(game_state != S_EXPLORE),
        .grace_active(grace_active),
        .city_unlocked(city_unlocked),
        .player_x(player_x), .player_y(player_y),
        .cleanliness(cleanliness),
        .npc_alive_mask(npc_alive_mask),
        .wanted_level(wanted_level),
        .heist_alert_pulse(heist_alert_reg),
        .is_night(is_night),
        .is_thief(player_class == 2'd1),
        .super_class(super_class),
        .npc_x_flat(npc_x_flat), .npc_y_flat(npc_y_flat),
        .npc_aggro_mask(npc_aggro_mask),
        .near_npc(near_npc), .near_npc_idx(near_npc_idx),
        .npc_caught(npc_caught), .caught_npc_idx(caught_npc_idx)
    );

    function [2:0] npc_to_enemy_id;
        input [3:0] idx;
        begin
            case (idx)
                4'd0:       npc_to_enemy_id = 3'd0; // Slum Punk
                4'd1:       npc_to_enemy_id = 3'd1; // Slum Scrapper
                4'd2:       npc_to_enemy_id = 3'd0; // Slum Drifter
                4'd3:       npc_to_enemy_id = 3'd2; // City Citizen
                4'd4:       npc_to_enemy_id = 3'd2; // City Broker
                4'd5:       npc_to_enemy_id = 3'd5; // City Mafia (Yakuza-only)
                4'd8, 4'd9: npc_to_enemy_id = 3'd6; // Aggressive City Gangster
                4'd15:      npc_to_enemy_id = 3'd4; // Final Boss Sia Noo (Confirm Modal)
                default:    npc_to_enemy_id = 3'd3; // City Cop / SWAT
            endcase
        end
    endfunction

    assign can_interact = (game_state == S_EXPLORE) &&
                          ((near_npc && !(near_npc_idx == 4'd5 && super_class != 3'd3)) ||
                           (near_shower   && money >= 14'd15) ||
                           (near_hospital && money >= 14'd15 && (hp < max_hp || poisoned || sp < 4'd10)) ||
                           (near_fountain && money >= 14'd25) ||
                           (near_gate     && money >= 14'd20) ||
                           near_store || near_gear_shop ||
                           (near_company  && super_class == 3'd4) ||
                           (near_work     && (work_cd == 6'd0)) ||
                           (near_mansion  && (mansion_cd == 7'd0) && (!near_mansion_door || super_class == 3'd1)) ||
                           (near_office   && (super_class != 3'd0) && has_vip_pass) ||
                           can_loot);

    // -------------------------------------------------------------------------
    // 6. Trash / Big Dumpster / Odd-Job Work Minigames, Lockpick, Shop, Loan Shark
    // -------------------------------------------------------------------------
    wire [6:0] rnd_offset  = (rnd_data[6:0] > 7'd115) ? (rnd_data[6:0] - 7'd60) : rnd_data[6:0];
    wire [7:0] mg_dist     = (mg_cursor >= mg_target) ? (mg_cursor - mg_target) : (mg_target - mg_cursor);
    reg  [7:0] mg_dist_r   = 8'd100;
    wire [3:0] mg_spd_w    = {1'b0, eff_spd_ups[3:1]};
    wire [1:0] mg_reward   = (mg_dist_r <= (8'd4  + {4'd0, mg_spd_w})) ? 2'd3 :
                             (mg_dist_r <= (8'd18 + {4'd0, mg_spd_w})) ? 2'd2 :
                             (mg_dist_r <= (8'd40 + {4'd0, mg_spd_w})) ? 2'd1 : 2'd0;

    wire [6:0] mg_clean_loss = (mg_reward == 2'd3) ? 7'd8  :
                               (mg_reward == 2'd2) ? 7'd14 :
                               (mg_reward == 2'd1) ? 7'd22 : 7'd30;
    wire [7:0] mg_exp_gain   = (mg_reward == 2'd3) ? 8'd6 :
                               (mg_reward == 2'd2) ? 8'd4 :
                               (mg_reward == 2'd1) ? 8'd2 : 8'd1;

    // Trash loot: Slum (0..3) gives $1..$5 + LUK; Big City Dumpsters (4..7) give $6..$12 + LUK
    wire       is_big_dumpster = (active_trash_idx >= 3'd4);
    wire [2:0] dump_rnd_span   = (rnd_data[14:12] > 3'd4) ? (rnd_data[14:12] - 3'd3) : rnd_data[14:12];
    wire [5:0] slum_trash_g    = (mg_reward > 2'd0) ?
                                 ({4'd0, mg_reward} + {5'd0, rnd_data[12]} + {2'd0, eff_luk_ups}) : 6'd0;
    wire [5:0] city_dump_g     = (mg_reward > 2'd0) ?
                                 (6'd5 + {3'd0, dump_rnd_span} + {4'd0, mg_reward} + {2'd0, eff_luk_ups}) : 6'd0;
    wire [5:0] trash_base_g    = is_big_dumpster ? city_dump_g : slum_trash_g;
    wire [6:0] mg_after_night  = (is_night && trash_base_g > 6'd0) ?
                                 ({1'b0, trash_base_g} + {2'd0, trash_base_g[5:1]}) : {1'b0, trash_base_g};
    wire [7:0] mg_total_gold   = (mg_after_night > 7'd35) ? 8'd35 : {1'b0, mg_after_night};

    // Thief NPC Steal minigame gold (3-stage S_LOCKPICK)
    wire [6:0] steal_npc_base = (active_npc_idx >= 3'd3) ? (7'd16 + {4'd0, rnd_data[14:12]} + {3'd0, eff_luk_ups}) :
                                                           (7'd9  + {4'd0, rnd_data[14:12]} + {3'd0, eff_luk_ups});
    wire [7:0] steal_npc_gold = (steal_npc_base > 7'd60) ? 8'd60 : {1'b0, steal_npc_base};

    // Odd-Job Work Tower legal pay ($10..$22 + LUK, 0 Wanted, low dirt)
    wire [6:0] work_base_g = (mg_reward == 2'd3) ? (7'd22 + {3'd0, eff_luk_ups}) :
                             (mg_reward == 2'd2) ? (7'd15 + {3'd0, eff_luk_ups}) :
                             (mg_reward == 2'd1) ? (7'd10 + {3'd0, eff_luk_ups}) : 7'd3;
    wire [7:0] work_gold   = (work_base_g > 7'd45) ? 8'd45 : {1'b0, work_base_g};
    wire [7:0] work_exp    = (mg_reward == 2'd3) ? 8'd12 :
                             (mg_reward == 2'd2) ? 8'd8  :
                             (mg_reward == 2'd1) ? 8'd4  : 8'd2;

    wire [4:0] luk_ch_thr      = ({eff_luk_ups, 1'b0} > 5'd14) ? 5'd14 : {eff_luk_ups, 1'b0};
    wire       clean_hands     = (eff_luk_ups > 4'd0) && (rnd_data[9:5] < luk_ch_thr);
    wire [6:0] eff_mg_cln_loss = clean_hands ? (mg_clean_loss >> 1) : mg_clean_loss;

    // Pipelined minigame outputs (breaks 27-level combinational chain into money_reg)
    reg [1:0]  mg_reward_r       = 2'd0;
    reg [7:0]  mg_total_gold_r   = 8'd0;
    reg [6:0]  eff_mg_cln_loss_r = 7'd25;
    reg [7:0]  mg_exp_gain_r     = 8'd1;
    reg [7:0]  steal_npc_gold_r  = 8'd9;
    reg [7:0]  work_gold_r       = 8'd10;
    reg [7:0]  work_exp_r        = 8'd4;

    // Lockpick & Building Heists
    reg        lp_all_perfect  = 1'b1;
    wire [6:0] lp_rnd_off      = (rnd_data[6:0] > 7'd100) ? (rnd_data[6:0] - 7'd50) : rnd_data[6:0];
    wire [7:0] lp_dist         = (lp_cursor >= lp_target) ? (lp_cursor - lp_target) : (lp_target - lp_cursor);
    reg  [7:0] lp_dist_r       = 8'd100;
    assign     lp_half         = ((player_class == 2'd1) ? 8'd16 : 8'd10) + {4'd0, eff_spd_ups[3:1]};
    wire [2:0] lp_step_raw     = 3'd3 + {1'b0, lp_stage};
    wire [2:0] lp_step         = (eff_spd_stat >= 4'd5 && lp_step_raw > 3'd2) ? (lp_step_raw - 3'd1) : lp_step_raw;
    wire       pin_is_perfect  = (lp_dist_r <= 8'd5);
    wire       final_perfect   = lp_all_perfect && pin_is_perfect;

    wire [5:0] heist_base_thr  = (heist_bldg == 2'd0) ? 6'd26 :
                                 (heist_bldg == 2'd1) ? 6'd24 :
                                 (heist_bldg == 2'd3) ? 6'd28 : 6'd24;
    wire [5:0] heist_thr_sum   = heist_base_thr + {2'd0, eff_luk_ups} +
                                 ((player_class == 2'd1) ? 6'd5 : 6'd0) +
                                 (is_night ? 6'd3 : 6'd0);
    wire [4:0] heist_win_thr   = (heist_thr_sum > 6'd31) ? 5'd31 : heist_thr_sum[4:0];
    wire       heist_got_cash  = (rnd_data[4:0] < heist_win_thr);

    wire [3:0] rnd_0_to_10     = (rnd_data[15:12] > 4'd10) ? (rnd_data[15:12] - 4'd6) : rnd_data[15:12];
    wire [6:0] house_rand_g    = 7'd12 + {3'd0, rnd_0_to_10} + {3'd0, eff_luk_ups};
    wire [6:0] mansion_rand_g  = 7'd60 + {2'd0, rnd_0_to_10, 1'b0} + {2'd0, eff_luk_ups, 1'b0}; // $60..$80 + 2*LUK
    wire [6:0] store_rob_g     = (rnd_data[3:2] == 2'b00) ? 7'd80 : (7'd35 + {3'd0, rnd_0_to_10});
    wire [6:0] heist_raw_g     = (heist_bldg == 2'd0) ? house_rand_g :
                                 (heist_bldg == 2'd1) ? (house_rand_g + 7'd8) :
                                 (heist_bldg == 2'd2) ? mansion_rand_g : store_rob_g;
    wire [7:0] heist_ng_g      = is_night ? ({1'b0, heist_raw_g} + {2'd0, heist_raw_g[6:1]}) : {1'b0, heist_raw_g};
    wire [8:0] heist_perf_g    = (super_class == 3'd1 && final_perfect) ?
                                 ({1'b0, heist_ng_g} + {2'd0, heist_ng_g[7:1]}) : {1'b0, heist_ng_g};
    wire [7:0] lp_final_g      = (heist_perf_g > 9'd250) ? 8'd250 : heist_perf_g[7:0];
    wire [7:0] heist_exp       = (heist_bldg == 2'd0) ? 8'd10 :
                                 (heist_bldg == 2'd1) ? 8'd18 :
                                 (heist_bldg == 2'd3) ? 8'd30 : 8'd48;
    reg        lp_hit_ok_r     = 1'b0;
    reg        pin_is_perf_r   = 1'b0;
    reg [7:0]  lp_final_g_r    = 8'd12;

    // Shop prices (Item Store vs Armory Gear Shop; Daytime vs Night Black Market)
    reg [7:0] shop_price;
    always @(*) begin
        if (shop_is_gear) begin
            case (shop_sel)
                4'd0:    shop_price = is_night ? 8'd24  : 8'd30;  // Weapon T1
                4'd1:    shop_price = is_night ? 8'd28  : 8'd35;  // Armor T1
                4'd2:    shop_price = is_night ? 8'd24  : 8'd30;  // Boots T1
                4'd3:    shop_price = is_night ? 8'd88  : 8'd110; // Weapon T2
                4'd4:    shop_price = is_night ? 8'd96  : 8'd120; // Armor T2
                4'd5:    shop_price = is_night ? 8'd84  : 8'd105; // Boots T2
                default: shop_price = 8'd0;                       // Exit
            endcase
        end else begin
            case (shop_sel)
                4'd0:    shop_price = is_night ? 8'd6   : 8'd8;   // Bread
                4'd1:    shop_price = is_night ? 8'd8   : 8'd10;  // Soap
                4'd2:    shop_price = is_night ? 8'd9   : 8'd12;  // Smoke
                4'd3:    shop_price = is_night ? 8'd11  : 8'd15;  // Energy
                4'd4:    shop_price = is_night ? 8'd50  : 8'd75;  // Syringe
                4'd5:    shop_price = is_night ? 8'd15  : 8'd20;  // Clear Wanted
                default: shop_price = 8'd0;                       // VIP Pass ($500) / Exit / Rob
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // 7. Turn-Based Battle Logic Instance & Unified Start Triggers
    // -------------------------------------------------------------------------
    wire need_evo_t1 = (player_class == 2'd0) && (level >= 7'd5) && (money >= 14'd50);
    wire need_evo_t2 = (player_class != 2'd0) && (super_class == 3'd0) && (level >= 7'd12) && (money >= 14'd200);
    wire need_evo_now = need_evo_t1 || need_evo_t2;

    wire gang_fight_trig    = (game_state == S_EXPLORE) && !stat_menu_sw && !need_evo_now && !npc_caught &&
                              action_pulse && near_npc && (near_npc_idx >= 4'd8);
    wire npc_fight_trig     = (game_state == S_NPC_MENU) && action_pulse && (evo_sel == 2'd0);
    wire npc_beg_ambush     = (game_state == S_NPC_MENU) && (active_npc_idx != 4'd15) &&
                              action_pulse && (evo_sel == 2'd1) && (rnd_data[7:0] >= 8'd218);
    wire steal_fail_ambush  = (game_state == S_LOCKPICK) && lp_is_steal &&
                              ((action_pulse && !lp_hit_ok_r) || (move_tick && (lp_timer == 9'd0)));
    wire cop_catch_trig     = (game_state == S_EXPLORE) && !stat_menu_sw && !need_evo_now && npc_caught;

    wire start_battle_now   = cop_catch_trig || gang_fight_trig ||
                              npc_fight_trig || npc_beg_ambush || steal_fail_ambush;
    wire start_ambush_now   = cop_catch_trig || npc_beg_ambush || steal_fail_ambush;
    wire [2:0] start_enemy_id = cop_catch_trig  ? ((caught_npc_idx >= 4'd8) ? 3'd6 : 3'd3) :
                                gang_fight_trig ? 3'd6 :
                                npc_to_enemy_id(active_npc_idx);

    wire       b_active;
    wire       b_done_win, b_done_flee, b_done_lose;
    wire [6:0] b_reward_exp;
    wire [4:0] b_reward_cln_loss;
    wire       b_stolen_p, b_use_item_p, b_poison_p;
    wire [4:0] b_stolen_amt;
    wire [2:0] b_use_item_id;
    wire       b_sfx_hit, b_sfx_crit, b_sfx_miss, b_sfx_coin;

    battle_logic battle_inst (
        .clk(clk), .rst(rst), .move_tick(move_tick),
        .start_battle(start_battle_now),
        .ambush(start_ambush_now),
        .enemy_id(start_enemy_id),
        .move_u_pulse(move_u_pulse), .move_d_pulse(move_d_pulse),
        .move_l_pulse(move_l_pulse), .move_r_pulse(move_r_pulse),
        .action_pulse(action_pulse), .cancel_pulse(cancel_pulse),
        .rnd_data(rnd_data),
        .player_hp_in(hp), .player_max_hp(max_hp),
        .player_atk(atk_dmg), .player_def(player_def),
        .player_class(player_class), .super_class(super_class),
        .stat_hp(stat_hp), .stat_spd(eff_spd_stat), .stat_luk(eff_luk_stat),
        .inv_bread(inv_bread), .inv_soap(inv_soap),
        .inv_smoke(inv_smoke), .inv_energy(inv_energy), .inv_syringe(inv_syringe),
        .sp_in(sp), .poisoned_in(poisoned),
        .hardcore_mode(eff_hardcore), .is_night(is_night), .wanted_level(wanted_level),
        .battle_active(b_active), .b_state(b_state), .b_info_open(b_info_open),
        .b_menu_sel(b_menu_sel), .b_item_sel(b_item_sel), .syringe_cd(b_syringe_cd),
        .b_target(b_target), .b_cursor(b_cursor), .b_timer(b_timer),
        .b_crit_half(b_crit_half), .b_hit_half(b_hit_half),
        .b_dodge_half(b_dodge_half), .b_flee_half(b_flee_half),
        .enemy_hp(b_enemy_hp), .enemy_max_hp(b_enemy_max_hp),
        .enemy_atk(), .enemy_def(),
        .enemy_hits_left(b_hits_left), .enemy_max_hits(b_max_hits),
        .enemy_enraged(b_enemy_enraged), .enemy_charging(b_enemy_charging),
        .enemy_stunned(b_enemy_stunned),
        .is_ambush(b_is_ambush), .cur_enemy_id(b_cur_enemy_id),
        .battle_player_hp(b_player_hp), .battle_sp(b_sp),
        .b_msg(b_msg), .b_last_dmg(b_last_dmg),
        .done_win(b_done_win), .done_flee(b_done_flee), .done_lose(b_done_lose),
        .reward_gold(b_reward_gold), .reward_exp(b_reward_exp),
        .reward_cln_loss(b_reward_cln_loss),
        .stolen_gold_pulse(b_stolen_p), .stolen_gold_amt(b_stolen_amt),
        .use_item_pulse(b_use_item_p), .use_item_id(b_use_item_id),
        .inflict_poison_pulse(b_poison_p),
        .sfx_hit_p(b_sfx_hit), .sfx_crit_p(b_sfx_crit),
        .sfx_miss_p(b_sfx_miss), .sfx_coin_p(b_sfx_coin)
    );

    // -------------------------------------------------------------------------
    // 8. Unified World FSM, Economy, Day/Night, Wanted, Classes & Audio Pulses
    // -------------------------------------------------------------------------
    reg       mg_dir           = 1'b0;
    reg       lp_dir           = 1'b0;
    reg [5:0] res_timer        = 6'd0;
    reg       dirty_sec_tog    = 1'b0;
    reg [2:0] passive_dirt_cnt = 3'd0;
    reg [1:0] psn_sec_cnt      = 2'd0;
    reg [4:0] poison_sec       = 5'd0;
    reg [1:0] debt_banner_sec  = 2'd0;
    reg [5:0] wanted_decay_cnt = 6'd0;
    reg [5:0] tycoon_sec_cnt   = 6'd0;
    reg       sfx_coin_reg = 1'b0, sfx_hit_reg = 1'b0;
    reg       sfx_miss_reg = 1'b0, sfx_lvl_reg = 1'b0, sfx_alarm_reg = 1'b0;
    integer   i;

    assign sfx_coin    = sfx_coin_reg  | b_sfx_coin;
    assign sfx_hit     = sfx_hit_reg   | b_sfx_hit;
    assign sfx_crit    = b_sfx_crit;
    assign sfx_miss    = sfx_miss_reg  | b_sfx_miss;
    assign sfx_levelup = sfx_lvl_reg;
    assign sfx_alarm   = sfx_alarm_reg;

    wire dirty_faint   = (game_state == S_EXPLORE) && sec_tick &&
                         (cleanliness == 7'd0) && dirty_sec_tog && (hp <= 7'd1);
    wire in_active_run = !boss_defeated && (game_state != S_TITLE) &&
                         (game_state != S_DIFF_SEL) && (game_state != S_INTRO) &&
                         (game_state != S_TUTORIAL) && (game_state != S_GAMEOVER);
    wire new_game_trig = ((game_state == S_GAMEOVER) && action_pulse && (evo_sel[0] || (lives == 2'd0))) ||
                         ((game_state == S_VICTORY) && cancel_pulse);

    wire [13:0] b_gold_plus_luk = {7'd0, b_reward_gold} + {10'd0, eff_luk_ups};
    wire [13:0] b_win_gold      = b_gold_plus_luk;
    reg  [13:0] b_win_gold_r    = 14'd0;
    wire [6:0]  beg_gold        = (active_npc_idx >= 3'd3) ?
                                  (7'd8 + {4'd0, rnd_data[10:8]} + {4'd0, eff_luk_ups[3:1]}) :
                                  (7'd4 + {4'd0, rnd_data[10:8]} + {4'd0, eff_luk_ups[3:1]});
    reg  [6:0]  beg_gold_r      = 7'd4;
    wire [13:0] tycoon_int      = {5'd0, money[13:5]} + {6'd0, money[13:6]} + {8'd0, money[13:8]}; // ~5.08%
    wire [7:0]  tycoon_add_w    = (tycoon_int > 14'd150) ? 8'd150 : tycoon_int[7:0];
    reg  [7:0]  tycoon_add_r    = 8'd0;

    task set_heist_cooldown;
        begin
            case (heist_bldg)
                2'd0:    shack_cd                       <= 6'd20;
                2'd1:    house_cd_arr[active_house_idx] <= 6'd35;
                2'd2:    mansion_cd_reg                 <= 7'd70;
                default: store_cd_reg                   <= 7'd60;
            endcase
        end
    endtask

    task apply_heist_alarm;
        begin
            set_heist_cooldown();
            if (heist_bldg == 2'd2) begin
                // Phantom Thief takes +1 Wanted instead of +2 on Mansion fail
                if (super_class == 3'd1)
                    wanted_level <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                else
                    wanted_level <= (wanted_level + 3'd2 <= 3'd5) ? (wanted_level + 3'd2) : 3'd5;
            end else begin
                wanted_level <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
            end
            heist_alert_reg <= 1'b1;
            sfx_alarm_reg   <= 1'b1;
            game_state      <= S_EXPLORE;
        end
    endtask

    always @(posedge clk) begin
        if (rst || new_game_trig) begin
            player_x          <= 11'd168;
            player_y          <= 11'd656;
            player_face_left  <= 1'b0;
            spd_frac          <= 2'd0;
            move_x_pend       <= 1'b0;
            move_y_pend       <= 1'b0;
            move_x_cand       <= 11'd168;
            move_y_cand       <= 11'd656;
            city_unlocked     <= 1'b0;
            game_state        <= rst ? INIT_STATE : S_TITLE;
            play_min          <= 7'd0;
            play_sec          <= 6'd0;
            money             <= 14'd0;
            last_loot         <= 8'd0;
            mg_is_steal       <= 1'b0;
            mg_target         <= 8'd100;
            mg_cursor         <= 8'd0;
            mg_dir            <= 1'b0;
            mg_timer          <= 9'd0;
            res_timer         <= 6'd0;
            active_trash_idx  <= 3'd0;
            active_npc_idx    <= 4'd0;
            active_enemy_id   <= 3'd0;
            grace_timer       <= 2'd0;
            hp                <= 7'd20;
            player_class      <= 2'd0;
            super_class       <= 3'd0;
            diff_mode         <= 2'd0;
            lives             <= 2'd3;
            cleanliness       <= 7'd100;
            stamina           <= 7'd100;
            stamina_exhausted <= 1'b0;
            stam_drain_tog    <= 1'b0;
            stam_reg_cnt      <= 2'd0;
            sp                <= 4'd10;
            wanted_level      <= 3'd0;
            wanted_decay_cnt  <= 6'd0;
            tycoon_sec_cnt    <= 6'd0;
            day_sec           <= 8'd0;
            day_num           <= 6'd0;
            poisoned          <= 1'b0;
            poison_sec        <= 5'd0;
            psn_sec_cnt       <= 2'd0;
            debt_banner       <= 2'd0;
            debt_banner_sec   <= 2'd0;
            shack_cd          <= 6'd0;
            active_house_idx  <= 3'd0;
            active_work_idx   <= 2'd0;
            for (i = 0; i < 5; i = i + 1) house_cd_arr[i] <= 6'd0;
            for (i = 0; i < 3; i = i + 1) work_cd_reg[i]  <= 6'd0;
            mansion_cd_reg    <= 7'd0;
            store_cd_reg      <= 7'd0;
            company_cd_reg    <= 7'd0;
            has_vip_pass      <= 1'b0;
            heist_bldg        <= 2'd0;
            lp_is_steal       <= 1'b0;
            lp_all_perfect    <= 1'b1;
            heist_alert_reg   <= 1'b0;
            boss_defeated     <= 1'b0;
            win_min           <= 7'd0;
            win_sec           <= 6'd0;
            victory_rank      <= 2'd3;
            dirty_sec_tog     <= 1'b0;
            passive_dirt_cnt  <= 3'd0;
            level             <= 7'd1;
            exp               <= 8'd0;
            stat_pts          <= 6'd0;
            stat_sel          <= 2'd0;
            stat_info_page    <= 2'd0;
            stat_atk          <= 4'd1;
            stat_hp           <= 4'd1;
            stat_spd          <= 4'd1;
            stat_luk          <= 4'd1;
            inv_bread         <= 4'd0;
            inv_soap          <= 4'd0;
            inv_smoke         <= 4'd0;
            inv_energy        <= 4'd0;
            inv_syringe       <= 4'd0;
            eq_weapon         <= 2'd0;
            eq_armor          <= 2'd0;
            eq_boots          <= 2'd0;
            shop_is_gear      <= 1'b0;
            shop_sel          <= 4'd0;
            evo_sel           <= 2'd0;
            evo_info_open     <= 1'b0;
            lp_stage          <= 2'd0;
            lp_target         <= 8'd100;
            lp_cursor         <= 8'd0;
            lp_dir            <= 1'b0;
            lp_timer          <= 9'd0;
            sfx_coin_reg      <= 1'b0;
            sfx_hit_reg       <= 1'b0;
            sfx_miss_reg      <= 1'b0;
            sfx_lvl_reg       <= 1'b0;
            sfx_alarm_reg     <= 1'b0;
            mg_dist_r         <= 8'd100;
            mg_reward_r       <= 2'd0;
            mg_total_gold_r   <= 8'd0;
            eff_mg_cln_loss_r <= 7'd25;
            mg_exp_gain_r     <= 8'd1;
            steal_npc_gold_r  <= 8'd9;
            work_gold_r       <= 8'd10;
            work_exp_r        <= 8'd4;
            lp_dist_r         <= 8'd100;
            lp_hit_ok_r       <= 1'b0;
            pin_is_perf_r     <= 1'b0;
            lp_final_g_r      <= 8'd12;
            b_win_gold_r      <= 14'd0;
            beg_gold_r        <= 7'd4;
            tycoon_add_r      <= 8'd0;
            for (i = 0; i < 8; i = i + 1) trash_cd[i] <= 6'd0;
            for (i = 0; i < 10; i = i + 1) npc_cd[i]  <= 6'd0;
        end else begin
            mg_dist_r         <= mg_dist;
            mg_reward_r       <= mg_reward;
            mg_total_gold_r   <= mg_total_gold;
            eff_mg_cln_loss_r <= eff_mg_cln_loss;
            mg_exp_gain_r     <= mg_exp_gain;
            steal_npc_gold_r  <= steal_npc_gold;
            work_gold_r       <= work_gold;
            work_exp_r        <= work_exp;
            lp_dist_r         <= lp_dist;
            lp_hit_ok_r       <= (lp_dist_r <= lp_half);
            pin_is_perf_r     <= pin_is_perfect;
            lp_final_g_r      <= lp_final_g;
            b_win_gold_r      <= b_win_gold;
            beg_gold_r        <= beg_gold;
            tycoon_add_r      <= tycoon_add_w;
            heist_alert_reg   <= 1'b0;
            sfx_coin_reg  <= 1'b0;
            sfx_hit_reg   <= 1'b0;
            sfx_miss_reg  <= 1'b0;
            sfx_lvl_reg   <= 1'b0;
            sfx_alarm_reg <= 1'b0;

            // SW[15] Cheat Switch: Max Level (99), Max Money ($9999), 60 Stat Pts
            if (cheat_pulse) begin
                level       <= 7'd20;
                money       <= 14'd9999;
                stat_pts    <= 6'd38;
                hp          <= max_hp;
                sp          <= 4'd10;
                sfx_lvl_reg <= 1'b1;
            end

            // Player movement (registered 3-cycle X then Y collision) & Stamina (only in S_EXPLORE)
            if (move_x_pend) begin
                move_x_pend <= 1'b0;
                move_y_pend <= 1'b1;
                if (game_state == S_EXPLORE && !xy_blocked)
                    player_x <= move_x_cand;
            end else if (move_y_pend) begin
                move_y_pend <= 1'b0;
                if (game_state == S_EXPLORE && !xy_blocked)
                    player_y <= move_y_cand;
            end else if (game_state == S_EXPLORE && move_tick) begin
                if (any_move) begin
                    if (move_l && !move_r)      player_face_left <= 1'b1;
                    else if (move_r && !move_l) player_face_left <= 1'b0;
                    move_x_cand <= next_x;
                    move_y_cand <= next_y;
                    move_x_pend <= 1'b1;
                    spd_frac    <= step_sum[1:0];
                end

                if (sprinting) begin
                    stam_reg_cnt   <= 2'd0;
                    stam_drain_tog <= ~stam_drain_tog;
                    if (stam_drain_tog) begin
                        if (stamina <= 7'd1) begin
                            stamina           <= 7'd0;
                            stamina_exhausted <= 1'b1;
                        end else begin
                            stamina <= stamina - 7'd1;
                        end
                    end
                end else begin
                    stam_drain_tog <= 1'b0;
                    if (stam_reg_cnt >= ((stat_hp >= 4'd4) ? 2'd1 : 2'd2)) begin
                        stam_reg_cnt <= 2'd0;
                        if (stamina < 7'd100)
                            stamina <= stamina + 7'd1;
                        if (stamina >= 7'd24)
                            stamina_exhausted <= 1'b0;
                    end else begin
                        stam_reg_cnt <= stam_reg_cnt + 2'd1;
                    end
                end
            end

            // Level-up check whenever EXP reaches threshold (Max Lv 20)
            if (exp >= exp_next && level < 7'd20) begin
                exp         <= exp - exp_next;
                level       <= level + 7'd1;
                stat_pts    <= (stat_pts <= 6'd61) ? (stat_pts + 6'd2) : 6'd63;
                hp          <= max_hp;
                sp          <= 4'd10;
                sfx_lvl_reg <= 1'b1;
            end else if (level >= 7'd20 && exp > exp_next) begin
                exp         <= exp_next;
            end

            // 1-second timers, Day/Night, Wanted 60s decay, Tycoon 5% passive, Poison & Dirty
            if (sec_tick) begin

                if (in_active_run) begin
                    if (play_sec >= 6'd59) begin
                        play_sec <= 6'd0;
                        if (play_min < 7'd99) play_min <= play_min + 7'd1;
                    end else begin
                        play_sec <= play_sec + 6'd1;
                    end
                end

                if (grace_timer > 2'd0)     grace_timer     <= grace_timer - 2'd1;
                if (shack_cd > 6'd0)        shack_cd        <= shack_cd - 6'd1;
                for (i = 0; i < 5; i = i + 1) begin
                    if (house_cd_arr[i] > 6'd0) house_cd_arr[i] <= house_cd_arr[i] - 6'd1;
                end
                for (i = 0; i < 3; i = i + 1) begin
                    if (work_cd_reg[i] > 6'd0) work_cd_reg[i] <= work_cd_reg[i] - 6'd1;
                end
                if (mansion_cd_reg > 7'd0)  mansion_cd_reg  <= mansion_cd_reg - 7'd1;
                if (store_cd_reg > 7'd0)    store_cd_reg    <= store_cd_reg - 7'd1;
                if (company_cd_reg > 7'd0)  company_cd_reg  <= company_cd_reg - 7'd1;
                if (debt_banner_sec > 2'd0) debt_banner_sec <= debt_banner_sec - 2'd1;
                else                        debt_banner     <= 2'd0;

                for (i = 0; i < 8; i = i + 1) begin
                    if (trash_cd[i] > 6'd0) trash_cd[i] <= trash_cd[i] - 1'b1;
                end
                for (i = 0; i < 10; i = i + 1) begin
                    if (npc_cd[i]   > 6'd0) npc_cd[i]   <= npc_cd[i]   - 1'b1;
                end

                if (game_state == S_EXPLORE) begin
                    if (day_sec + 8'd1 >= DAY_SECS[7:0]) begin
                        day_sec <= 8'd0;
                        if (day_num < 6'd63) day_num <= day_num + 6'd1;
                    end else begin
                        day_sec <= day_sec + 8'd1;
                    end

                    // Passive dirtiness in S_EXPLORE: -1 CLN every 4s moving / 6s idle
                    if (passive_dirt_cnt >= (any_move ? 3'd3 : 3'd5)) begin
                        passive_dirt_cnt <= 3'd0;
                        if (cleanliness > 7'd0)
                            cleanliness <= cleanliness - 7'd1;
                    end else begin
                        passive_dirt_cnt <= passive_dirt_cnt + 3'd1;
                    end

                    // Wanted cooldown: 60 seconds out of police aggro drops 1 star
                    if (wanted_level > 3'd0 && npc_aggro_mask[7:6] == 2'd0) begin
                        if (wanted_decay_cnt >= 6'd59) begin
                            wanted_decay_cnt <= 6'd0;
                            wanted_level     <= wanted_level - 3'd1;
                        end else begin
                            wanted_decay_cnt <= wanted_decay_cnt + 6'd1;
                        end
                    end else begin
                        wanted_decay_cnt <= 6'd0;
                    end

                    // Corrupt Tycoon passive: +5% wallet cash every 1 minute (60s)
                    if (super_class == 3'd4) begin
                        if (tycoon_sec_cnt >= 6'd59) begin
                            tycoon_sec_cnt <= 6'd0;
                            if (tycoon_add_r > 8'd0) begin
                                money <= (money + {6'd0, tycoon_add_r} <= 14'd9999) ? (money + {6'd0, tycoon_add_r}) : 14'd9999;
                                sfx_coin_reg <= 1'b1;
                            end
                        end else begin
                            tycoon_sec_cnt <= tycoon_sec_cnt + 6'd1;
                        end
                    end else begin
                        tycoon_sec_cnt <= 6'd0;
                    end

                    // Poison HP drain every 3s
                    if (poisoned) begin
                        if (psn_sec_cnt >= 2'd2) begin
                            psn_sec_cnt <= 2'd0;
                            if (hp > 7'd1) hp <= hp - 7'd1;
                            if (poison_sec <= 5'd1) begin
                                poisoned   <= 1'b0;
                                poison_sec <= 5'd0;
                            end else begin
                                poison_sec <= poison_sec - 5'd1;
                            end
                        end else begin
                            psn_sec_cnt <= psn_sec_cnt + 2'd1;
                        end
                    end else begin
                        psn_sec_cnt <= 2'd0;
                    end

                    // Cleanliness = 0 HP drain every 2s
                    if (cleanliness == 7'd0) begin
                        dirty_sec_tog <= ~dirty_sec_tog;
                        if (dirty_sec_tog && hp > 7'd1)
                            hp <= hp - 7'd1;
                    end else begin
                        dirty_sec_tog <= 1'b0;
                    end
                end else begin
                    dirty_sec_tog    <= 1'b0;
                    passive_dirt_cnt <= 3'd0;
                end
            end

            // Main Game FSM
            case (game_state)
                S_TITLE: begin
                    if (move_u_pulse || move_d_pulse || move_l_pulse || move_r_pulse)
                        evo_sel[0] <= ~evo_sel[0];
                    if (action_pulse) begin
                        if (evo_sel[0]) begin
                            evo_sel    <= 2'd0;
                            game_state <= S_TUTORIAL;
                        end else begin
                            evo_sel    <= 2'd0; // Default Easy
                            game_state <= S_DIFF_SEL;
                        end
                        sfx_coin_reg <= 1'b1;
                    end
                end

                S_DIFF_SEL: begin
                    if (cancel_pulse) begin
                        evo_sel    <= 2'd0;
                        game_state <= S_TITLE;
                    end else begin
                        if (move_l_pulse || move_u_pulse)
                            evo_sel <= (evo_sel == 2'd0) ? 2'd2 : (evo_sel - 2'd1);
                        else if (move_r_pulse || move_d_pulse)
                            evo_sel <= (evo_sel == 2'd2) ? 2'd0 : (evo_sel + 2'd1);

                        if (action_pulse) begin
                            diff_mode    <= evo_sel; // 0=Easy, 1=Normal, 2=Hardcore
                            lives        <= (evo_sel == 2'd0) ? 2'd3 :
                                            (evo_sel == 2'd1) ? 2'd2 : 2'd1;
                            evo_sel      <= 2'd0;
                            sfx_coin_reg <= 1'b1;
                            game_state   <= S_INTRO;
                        end
                    end
                end

                S_INTRO: begin
                    if (action_pulse || cancel_pulse) begin
                        sfx_coin_reg <= 1'b1;
                        game_state   <= S_EXPLORE;
                    end
                end

                S_TUTORIAL: begin
                    if (action_pulse || cancel_pulse) begin
                        evo_sel    <= 2'd0;
                        game_state <= S_TITLE;
                    end
                end

                S_EXPLORE: begin
                    if (dirty_faint) begin
                        hp           <= 7'd0;
                        if (lives > 2'd0) lives <= lives - 2'd1;
                        evo_sel      <= (lives <= 2'd1) ? 2'd1 : 2'd0;
                        sfx_miss_reg <= 1'b1;
                        game_state   <= S_GAMEOVER;
                    end else if (stat_menu_sw) begin
                        game_state <= S_STATS;
                    end else if (need_evo_now) begin
                        evo_sel       <= 2'd0;
                        evo_info_open <= 1'b0;
                        game_state    <= S_EVO;
                    end else if (npc_caught) begin
                        active_npc_idx  <= caught_npc_idx;
                        active_enemy_id <= (caught_npc_idx >= 4'd8) ? 3'd6 : 3'd3;
                        game_state      <= S_BATTLE;
                    end else if (action_pulse) begin
                        if (near_npc) begin
                            if (near_npc_idx >= 4'd8) begin
                                active_npc_idx  <= near_npc_idx;
                                active_enemy_id <= 3'd6;
                                game_state      <= S_BATTLE;
                            end else if (near_npc_idx == 4'd5 && super_class != 3'd3) begin
                                sfx_miss_reg <= 1'b1; // Mafia only fights Yakuza
                            end else begin
                                active_npc_idx <= near_npc_idx;
                                evo_sel        <= 2'd0;
                                game_state     <= S_NPC_MENU;
                            end
                        end else if (near_shower && money >= 14'd15) begin
                            money        <= money - 14'd15;
                            cleanliness  <= 7'd100;
                            poisoned     <= 1'b0;
                            poison_sec   <= 5'd0;
                            sfx_coin_reg <= 1'b1;
                        end else if (near_hospital && money >= 14'd15 &&
                                     (hp < max_hp || poisoned || sp < 4'd10)) begin
                            money        <= money - 14'd15;
                            hp           <= (hp + 7'd20 <= max_hp) ? (hp + 7'd20) : max_hp;
                            sp           <= 4'd10;
                            poisoned     <= 1'b0;
                            poison_sec   <= 5'd0;
                            sfx_coin_reg <= 1'b1;
                        end else if (near_fountain && money >= 14'd25) begin
                            money             <= money - 14'd25;
                            cleanliness       <= 7'd100;
                            poisoned          <= 1'b0;
                            poison_sec        <= 5'd0;
                            stamina           <= 7'd100;
                            stamina_exhausted <= 1'b0;
                            sfx_coin_reg      <= 1'b1;
                        end else if (near_gate && money >= 14'd20) begin
                            money         <= money - 14'd20;
                            city_unlocked <= 1'b1;
                            sfx_lvl_reg   <= 1'b1;
                        end else if (near_store) begin
                            if (!is_night && (wanted_level >= 3'd4 || cleanliness < 7'd30)) begin
                                sfx_miss_reg <= 1'b1; // Closed daytime if Wanted>=4 or Stinky
                            end else begin
                                shop_is_gear <= 1'b0;
                                shop_sel     <= 4'd0;
                                game_state   <= S_SHOP;
                            end
                        end else if (near_gear_shop) begin
                            if (!is_night && (wanted_level >= 3'd4 || cleanliness < 7'd30)) begin
                                sfx_miss_reg <= 1'b1;
                            end else begin
                                shop_is_gear <= 1'b1;
                                shop_sel     <= 4'd0;
                                game_state   <= S_SHOP;
                            end
                        end else if (near_company) begin
                            if (super_class == 3'd4) begin
                                evo_sel    <= 2'd0;
                                game_state <= S_COMPANY;
                            end else begin
                                sfx_miss_reg <= 1'b1; // Corrupt Tycoon exclusive
                            end
                        end else if (near_work) begin
                            if (work_cd == 6'd0) begin
                                active_work_idx <= near_w0 ? 2'd0 : near_w1 ? 2'd1 : 2'd2;
                                mg_is_steal     <= 1'b1;
                                mg_target       <= 8'd42 + {1'b0, rnd_offset};
                                mg_cursor       <= 8'd0;
                                mg_dir          <= 1'b0;
                                mg_timer        <= 9'd400;
                                game_state      <= S_MINIGAME;
                            end else begin
                                sfx_miss_reg <= 1'b1;
                            end
                        end else if (near_mansion) begin
                            if (near_mansion_door && super_class != 3'd1) begin
                                sfx_miss_reg <= 1'b1; // Big Mansion is Phantom Thief exclusive
                            end else if (mansion_cd == 7'd0) begin
                                active_house_idx <= near_house_idx;
                                heist_bldg       <= near_mansion_door ? 2'd2 : near_house_door ? 2'd1 : 2'd0;
                                lp_is_steal      <= 1'b0;
                                lp_stage         <= 2'd0;
                                lp_all_perfect   <= 1'b1;
                                lp_target        <= 8'd50 + {1'b0, lp_rnd_off};
                                lp_cursor        <= 8'd0;
                                lp_dir           <= 1'b0;
                                lp_timer         <= 9'd260;
                                game_state       <= S_LOCKPICK;
                            end
                        end else if (near_office) begin
                            if (super_class != 3'd0 && has_vip_pass) begin
                                active_npc_idx <= 4'd15; // Parliament Boss Sia Noo Confirmation Modal
                                evo_sel        <= 2'd0;
                                game_state     <= S_NPC_MENU;
                            end else begin
                                sfx_miss_reg <= 1'b1; // Requires Final Class + $500 Black Market VIP Pass
                            end
                        end else if (can_loot) begin
                            active_trash_idx <= near_trash_idx;
                            mg_is_steal      <= 1'b0;
                            mg_target        <= 8'd42 + {1'b0, rnd_offset};
                            mg_cursor        <= 8'd0;
                            mg_dir           <= 1'b0;
                            mg_timer         <= 9'd400;
                            game_state       <= S_MINIGAME;
                        end
                    end
                end

                S_NPC_MENU: begin
                    if (cancel_pulse) begin
                        game_state <= S_EXPLORE;
                    end else if (active_npc_idx == 4'd15) begin
                        // Final Boss Sia Noo Confirmation Modal: 0=FIGHT SIA NOO!, 1=CANCEL
                        if (move_u_pulse || move_d_pulse || move_l_pulse || move_r_pulse)
                            evo_sel <= {1'b0, ~evo_sel[0]};
                        if (action_pulse) begin
                            if (evo_sel == 2'd0) begin
                                active_enemy_id <= 3'd4;
                                game_state      <= S_BATTLE;
                            end else begin
                                game_state <= S_EXPLORE;
                            end
                        end
                    end else begin
                        // 0=FIGHT, 1=BEG, 2=STEAL (Thief line only)
                        if (move_u_pulse || move_l_pulse) begin
                            if (evo_sel == 2'd0)
                                evo_sel <= (player_class == 2'd1) ? 2'd2 : 2'd1;
                            else
                                evo_sel <= evo_sel - 2'd1;
                        end else if (move_d_pulse || move_r_pulse) begin
                            if (player_class == 2'd1)
                                evo_sel <= (evo_sel == 2'd2) ? 2'd0 : (evo_sel + 2'd1);
                            else
                                evo_sel <= (evo_sel == 2'd1) ? 2'd0 : (evo_sel + 2'd1);
                        end

                        if (action_pulse) begin
                            case (evo_sel)
                                2'd0: begin // FIGHT
                                    active_enemy_id <= npc_to_enemy_id(active_npc_idx);
                                    game_state      <= S_BATTLE;
                                end
                                2'd1: begin // BEG (60% cash+EXP, 25% $0, 15% ambush fight)
                                    if (rnd_data[7:0] < 8'd154) begin
                                        last_loot <= {1'b0, beg_gold_r};
                                        money     <= (money + {7'd0, beg_gold_r} <= 14'd9999) ?
                                                     (money + {7'd0, beg_gold_r}) : 14'd9999;
                                        exp       <= (exp + 8'd8 <= 8'd255) ? (exp + 8'd8) : 8'd255;
                                        npc_cd[active_npc_idx] <= 6'd15;
                                        sfx_coin_reg           <= 1'b1;
                                        res_timer              <= 6'd50;
                                        game_state             <= S_RESULT;
                                    end else if (rnd_data[7:0] < 8'd218) begin
                                        last_loot              <= 8'd0;
                                        npc_cd[active_npc_idx] <= 6'd10;
                                        debt_banner            <= 2'd3; // EMPTY! $0
                                        debt_banner_sec        <= 2'd2;
                                        sfx_miss_reg           <= 1'b1;
                                        game_state             <= S_EXPLORE;
                                    end else begin
                                        active_enemy_id <= npc_to_enemy_id(active_npc_idx);
                                        sfx_alarm_reg   <= 1'b1;
                                        game_state      <= S_BATTLE;
                                    end
                                end
                                default: begin // 2: STEAL (Thief line -> 3-stage pickpocket)
                                    if (player_class == 2'd1) begin
                                        lp_is_steal    <= 1'b1;
                                        lp_stage       <= 2'd0;
                                        lp_all_perfect <= 1'b1;
                                        lp_target      <= 8'd50 + {1'b0, lp_rnd_off};
                                        lp_cursor      <= 8'd0;
                                        lp_dir         <= 1'b0;
                                        lp_timer       <= 9'd260;
                                        game_state     <= S_LOCKPICK;
                                    end
                                end
                            endcase
                        end
                    end
                end

                S_COMPANY: begin
                    if (cancel_pulse) begin
                        game_state <= S_EXPLORE;
                    end else begin
                        if (move_u_pulse || move_l_pulse)
                            evo_sel <= (evo_sel == 2'd0) ? 2'd2 : (evo_sel - 2'd1);
                        else if (move_d_pulse || move_r_pulse)
                            evo_sel <= (evo_sel == 2'd2) ? 2'd0 : (evo_sel + 2'd1);

                        if (action_pulse) begin
                            if (evo_sel == 2'd0) begin // COLLECT +$80 + 20 EXP (every 90s)
                                if (company_cd_reg == 7'd0) begin
                                    money          <= (money + 14'd80 <= 14'd9999) ? (money + 14'd80) : 14'd9999;
                                    exp            <= (exp + 8'd20 <= 8'd255) ? (exp + 8'd20) : 8'd255;
                                    last_loot      <= 8'd80;
                                    company_cd_reg <= 7'd90;
                                    sfx_lvl_reg    <= 1'b1;
                                    res_timer      <= 6'd45;
                                    game_state     <= S_RESULT;
                                end else begin
                                    sfx_miss_reg <= 1'b1;
                                end
                            end else if (evo_sel == 2'd1) begin // CLEAR WANTED ($15)
                                if (wanted_level > 3'd0 && money >= 14'd15) begin
                                    money        <= money - 14'd15;
                                    wanted_level <= 3'd0;
                                    sfx_coin_reg <= 1'b1;
                                end else begin
                                    sfx_miss_reg <= 1'b1;
                                end
                            end else begin
                                game_state <= S_EXPLORE;
                            end
                        end
                    end
                end

                S_MINIGAME: begin
                    if (action_pulse) begin
                        if (mg_is_steal) begin
                            last_loot                    <= work_gold_r;
                            money                        <= (money + {6'd0, work_gold_r} <= 14'd9999) ?
                                                            (money + {6'd0, work_gold_r}) : 14'd9999;
                            exp                          <= (exp + work_exp_r <= 8'd255) ? (exp + work_exp_r) : 8'd255;
                            cleanliness                  <= (cleanliness > 7'd4) ? (cleanliness - 7'd4) : 7'd0;
                            work_cd_reg[active_work_idx] <= 6'd30;
                            sfx_coin_reg                 <= 1'b1;
                            res_timer                    <= 6'd60;
                            game_state                   <= S_RESULT;
                        end else begin
                            last_loot <= (mg_reward_r > 2'd0) ? mg_total_gold_r : 8'd0;
                            money     <= (money + {6'd0, mg_total_gold_r} <= 14'd9999) ?
                                         (money + {6'd0, mg_total_gold_r}) : 14'd9999;

                            if (mg_reward_r > 2'd0) sfx_coin_reg <= 1'b1;
                            else begin
                                sfx_miss_reg <= 1'b1;
                                if (rnd_data[10] == 1'b0) begin
                                    poisoned   <= 1'b1;
                                    poison_sec <= 5'd12;
                                end
                            end

                            cleanliness                <= (cleanliness > eff_mg_cln_loss_r) ? (cleanliness - eff_mg_cln_loss_r) : 7'd0;
                            exp                        <= (exp + mg_exp_gain_r <= 8'd255) ? (exp + mg_exp_gain_r) : 8'd255;
                            trash_cd[active_trash_idx] <= is_big_dumpster ? 6'd45 : 6'd25;
                            res_timer                  <= 6'd60;
                            game_state                 <= S_RESULT;
                        end
                    end else if (move_tick) begin
                        if (mg_timer == 9'd0) begin
                            if (mg_is_steal) begin
                                last_loot                    <= 8'd3;
                                money                        <= (money + 14'd3 <= 14'd9999) ? (money + 14'd3) : 14'd9999;
                                exp                          <= (exp + 8'd2 <= 8'd255) ? (exp + 8'd2) : 8'd255;
                                cleanliness                  <= (cleanliness > 7'd4) ? (cleanliness - 7'd4) : 7'd0;
                                work_cd_reg[active_work_idx] <= 6'd30;
                                sfx_coin_reg                 <= 1'b1;
                                res_timer                    <= 6'd60;
                                game_state                   <= S_RESULT;
                            end else begin
                                last_loot                  <= 8'd0;
                                sfx_miss_reg               <= 1'b1;
                                poisoned                   <= 1'b1;
                                poison_sec                 <= 5'd12;
                                cleanliness                <= (cleanliness > 7'd25) ? (cleanliness - 7'd25) : 7'd0;
                                exp                        <= (exp + 8'd1 <= 8'd255) ? (exp + 8'd1) : 8'd255;
                                trash_cd[active_trash_idx] <= is_big_dumpster ? 6'd45 : 6'd25;
                                res_timer                  <= 6'd60;
                                game_state                 <= S_RESULT;
                            end
                        end else begin
                            mg_timer <= mg_timer - 1'b1;
                            if (!mg_dir) begin
                                if (mg_cursor >= 8'd197) begin mg_cursor <= 8'd199; mg_dir <= 1'b1; end
                                else mg_cursor <= mg_cursor + 8'd2;
                            end else begin
                                if (mg_cursor <= 8'd2) begin mg_cursor <= 8'd0; mg_dir <= 1'b0; end
                                else mg_cursor <= mg_cursor - 8'd2;
                            end
                        end
                    end
                end

                S_RESULT: begin
                    if (move_tick) begin
                        if (res_timer == 6'd0) begin
                            mg_is_steal <= 1'b0;
                            lp_is_steal <= 1'b0;
                            game_state  <= S_EXPLORE;
                        end else begin
                            res_timer <= res_timer - 1'b1;
                        end
                    end
                end

                S_STATS: begin
                    if (!stat_menu_sw) begin
                        stat_info_page <= 2'd0;
                        game_state     <= S_EXPLORE;
                    end else begin
                        if (cancel_pulse) begin
                            stat_info_page <= (stat_info_page == 2'd2) ? 2'd0 : (stat_info_page + 2'd1);
                        end else if (stat_info_page != 2'd0) begin
                            if (move_r_pulse)      stat_info_page <= (stat_info_page == 2'd2) ? 2'd1 : 2'd2;
                            else if (move_l_pulse) stat_info_page <= (stat_info_page == 2'd1) ? 2'd2 : 2'd1;
                            else if (action_pulse) stat_info_page <= 2'd0;
                        end else begin
                            if (move_u_pulse)
                                stat_sel <= (stat_sel == 2'd0) ? 2'd3 : (stat_sel - 2'd1);
                            else if (move_d_pulse)
                                stat_sel <= (stat_sel == 2'd3) ? 2'd0 : (stat_sel + 2'd1);
                            else if (move_r_pulse || move_l_pulse)
                                stat_info_page <= 2'd1;

                            if (action_pulse && stat_pts > 6'd0) begin
                                case (stat_sel)
                                    2'd0: if (stat_atk < 4'd15) begin stat_atk <= stat_atk + 4'd1; stat_pts <= stat_pts - 6'd1; sfx_coin_reg <= 1'b1; end
                                    2'd1: if (stat_hp  < 4'd15) begin stat_hp  <= stat_hp  + 4'd1; hp <= (hp + 7'd4 <= 7'd99) ? (hp + 7'd4) : 7'd99; stat_pts <= stat_pts - 6'd1; sfx_coin_reg <= 1'b1; end
                                    2'd2: if (stat_spd < 4'd15) begin stat_spd <= stat_spd + 4'd1; stat_pts <= stat_pts - 6'd1; sfx_coin_reg <= 1'b1; end
                                    2'd3: if (stat_luk < 4'd15) begin stat_luk <= stat_luk + 4'd1; stat_pts <= stat_pts - 6'd1; sfx_coin_reg <= 1'b1; end
                                endcase
                            end
                        end
                    end
                end

                S_SHOP: begin
                    if (cancel_pulse) begin
                        game_state <= S_EXPLORE;
                    end else begin
                        // Dual Shop 3x2 cards (0..5) + bottom bar:
                        // Item Store: 6=VIP PASS, 7=EXIT, 8=ROB (Shoplifter)
                        // Gear Shop : 7=EXIT
                        if (shop_is_gear) begin
                            if (move_r_pulse) begin
                                if (shop_sel == 4'd5)      shop_sel <= 4'd7;
                                else if (shop_sel >= 4'd7) shop_sel <= 4'd0;
                                else                       shop_sel <= shop_sel + 4'd1;
                            end else if (move_l_pulse) begin
                                if (shop_sel == 4'd0)      shop_sel <= 4'd7;
                                else if (shop_sel >= 4'd7) shop_sel <= 4'd5;
                                else                       shop_sel <= shop_sel - 4'd1;
                            end else if (move_d_pulse) begin
                                if      (shop_sel <= 4'd2) shop_sel <= shop_sel + 4'd3;
                                else if (shop_sel <= 4'd5) shop_sel <= 4'd7;
                                else                       shop_sel <= 4'd0;
                            end else if (move_u_pulse) begin
                                if      (shop_sel >= 4'd3 && shop_sel <= 4'd5) shop_sel <= shop_sel - 4'd3;
                                else if (shop_sel >= 4'd7)                     shop_sel <= 4'd4;
                                else                                           shop_sel <= 4'd7;
                            end
                        end else begin
                            if (move_r_pulse) begin
                                if (shop_sel == 4'd7 && super_class != 3'd2) shop_sel <= 4'd0;
                                else shop_sel <= (shop_sel < 4'd8) ? (shop_sel + 4'd1) : 4'd0;
                            end else if (move_l_pulse) begin
                                if (shop_sel == 4'd0) shop_sel <= (super_class == 3'd2) ? 4'd8 : 4'd7;
                                else shop_sel <= shop_sel - 4'd1;
                            end else if (move_d_pulse) begin
                                if      (shop_sel <= 4'd2) shop_sel <= shop_sel + 4'd3;
                                else if (shop_sel == 4'd3) shop_sel <= 4'd6;
                                else if (shop_sel == 4'd4) shop_sel <= 4'd7;
                                else if (shop_sel == 4'd5) shop_sel <= (super_class == 3'd2) ? 4'd8 : 4'd7;
                                else                       shop_sel <= 4'd0;
                            end else if (move_u_pulse) begin
                                if      (shop_sel >= 4'd3 && shop_sel <= 4'd5) shop_sel <= shop_sel - 4'd3;
                                else if (shop_sel == 4'd6)                     shop_sel <= 4'd3;
                                else if (shop_sel == 4'd7)                     shop_sel <= 4'd4;
                                else if (shop_sel == 4'd8)                     shop_sel <= 4'd5;
                                else                                           shop_sel <= 4'd7;
                            end
                        end

                        if (action_pulse) begin
                            if (shop_sel == 4'd7) begin
                                game_state <= S_EXPLORE;
                            end else if (!shop_is_gear && shop_sel == 4'd8) begin
                                if (super_class == 3'd2 && store_cd_reg == 7'd0) begin
                                    heist_bldg     <= 2'd3;
                                    lp_is_steal    <= 1'b0;
                                    lp_stage       <= 2'd0;
                                    lp_all_perfect <= 1'b1;
                                    lp_target      <= 8'd50 + {1'b0, lp_rnd_off};
                                    lp_cursor      <= 8'd0;
                                    lp_dir         <= 1'b0;
                                    lp_timer       <= 9'd260;
                                    game_state     <= S_LOCKPICK;
                                end else begin
                                    sfx_miss_reg <= 1'b1;
                                end
                            end else if (!shop_is_gear && shop_sel == 4'd6) begin
                                if (is_night && !has_vip_pass && money >= 14'd500) begin
                                    has_vip_pass <= 1'b1;
                                    money        <= money - 14'd500;
                                    sfx_lvl_reg  <= 1'b1;
                                end else begin
                                    sfx_miss_reg <= 1'b1;
                                end
                            end else if (money >= {8'd0, shop_price}) begin
                                if (shop_is_gear) begin
                                    case (shop_sel)
                                        4'd0: if (eq_weapon == 2'd0) begin eq_weapon <= 2'd1; money <= money - {8'd0, shop_price}; sfx_lvl_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd1: if (eq_armor  == 2'd0) begin eq_armor  <= 2'd1; money <= money - {8'd0, shop_price}; sfx_lvl_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd2: if (eq_boots  == 2'd0) begin eq_boots  <= 2'd1; money <= money - {8'd0, shop_price}; sfx_lvl_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd3: if (eq_weapon <  2'd2) begin eq_weapon <= 2'd2; money <= money - {8'd0, shop_price}; sfx_lvl_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd4: if (eq_armor  <  2'd2) begin
                                                  eq_armor <= 2'd2;
                                                  hp       <= (hp + 7'd10 <= 7'd99) ? (hp + 7'd10) : 7'd99;
                                                  money    <= money - {8'd0, shop_price};
                                                  sfx_lvl_reg <= 1'b1;
                                              end else sfx_miss_reg <= 1'b1;
                                        4'd5: if (eq_boots  <  2'd2) begin eq_boots  <= 2'd2; money <= money - {8'd0, shop_price}; sfx_lvl_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        default: ;
                                    endcase
                                end else begin
                                    case (shop_sel)
                                        4'd0: if (inv_bread   < 4'd9) begin inv_bread   <= inv_bread   + 4'd1; money <= money - {8'd0, shop_price}; sfx_coin_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd1: if (inv_soap    < 4'd9) begin inv_soap    <= inv_soap    + 4'd1; money <= money - {8'd0, shop_price}; sfx_coin_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd2: if (inv_smoke   < 4'd9) begin inv_smoke   <= inv_smoke   + 4'd1; money <= money - {8'd0, shop_price}; sfx_coin_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd3: if (inv_energy  < 4'd9) begin inv_energy  <= inv_energy  + 4'd1; money <= money - {8'd0, shop_price}; sfx_coin_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd4: if (inv_syringe < 4'd9) begin inv_syringe <= inv_syringe + 4'd1; money <= money - {8'd0, shop_price}; sfx_coin_reg <= 1'b1; end else sfx_miss_reg <= 1'b1;
                                        4'd5: if (wanted_level > 3'd0) begin
                                                  wanted_level <= 3'd0;
                                                  money        <= money - {8'd0, shop_price};
                                                  sfx_coin_reg <= 1'b1;
                                              end else sfx_miss_reg <= 1'b1;
                                        default: ;
                                    endcase
                                end
                            end else begin
                                sfx_miss_reg <= 1'b1;
                            end
                        end
                    end
                end

                S_EVO: begin
                    if (evo_info_open) begin
                        if (action_pulse || cancel_pulse)
                            evo_info_open <= 1'b0;
                    end else if (cancel_pulse) begin
                        evo_info_open <= 1'b1;
                    end else begin
                        if (move_r_pulse || move_l_pulse || move_u_pulse || move_d_pulse)
                            evo_sel[0] <= ~evo_sel[0];

                        if (action_pulse) begin
                            if (player_class == 2'd0) begin
                                // Tier 1 Base Class: 2 cards (0=Thief, 1=Thug), costs $50
                                money         <= (money >= 14'd50) ? (money - 14'd50) : 14'd0;
                                player_class  <= evo_sel[0] ? 2'd2 : 2'd1;
                                hp            <= evo_sel[0] ?
                                                 ((max_hp + 7'd8 <= 7'd99) ? (max_hp + 7'd8) : 7'd99) : max_hp;
                            end else begin
                                // Tier 2 Super Class: 2 cards per path, costs $200
                                money         <= (money >= 14'd200) ? (money - 14'd200) : 14'd0;
                                super_class   <= (player_class == 2'd1) ? (evo_sel[0] ? 3'd2 : 3'd1) :
                                                                          (evo_sel[0] ? 3'd4 : 3'd3);
                                hp            <= (max_hp + 7'd8 <= 7'd99) ? (max_hp + 7'd8) : 7'd99;
                            end
                            sp            <= 4'd10;
                            sfx_lvl_reg   <= 1'b1;
                            evo_info_open <= 1'b0;
                            evo_sel       <= 2'd0;
                            game_state    <= S_EXPLORE;
                        end
                    end
                end

                S_LOCKPICK: begin
                    if (action_pulse) begin
                        if (lp_hit_ok_r) begin
                            if (!pin_is_perf_r) lp_all_perfect <= 1'b0;

                            if (lp_stage == 2'd2) begin
                                if (lp_is_steal) begin
                                    last_loot              <= steal_npc_gold_r;
                                    money                  <= (money + {6'd0, steal_npc_gold_r} <= 14'd9999) ?
                                                              (money + {6'd0, steal_npc_gold_r}) : 14'd9999;
                                    exp                    <= (exp + 8'd12 <= 8'd255) ? (exp + 8'd12) : 8'd255;
                                    wanted_level           <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                                    npc_cd[active_npc_idx] <= 6'd20;
                                    lp_is_steal            <= 1'b0;
                                    sfx_lvl_reg            <= 1'b1;
                                    res_timer              <= 6'd50;
                                    game_state             <= S_RESULT;
                                end else begin
                                    set_heist_cooldown();
                                    if (heist_bldg == 2'd3) begin
                                        // Shoplifter Store Heist: +2 random items + cash/bonus stat pt
                                        if (rnd_data[6:5] == 2'd0 && inv_bread  < 4'd9) inv_bread  <= inv_bread  + 4'd1;
                                        if (rnd_data[6:5] == 2'd1 && inv_soap   < 4'd9) inv_soap   <= inv_soap   + 4'd1;
                                        if (rnd_data[6:5] == 2'd2 && inv_smoke  < 4'd9) inv_smoke  <= inv_smoke  + 4'd1;
                                        if (rnd_data[6:5] == 2'd3 && inv_energy < 4'd9) inv_energy <= inv_energy + 4'd1;
                                        if (rnd_data[8:7] == 2'd0 && inv_smoke  < 4'd9) inv_smoke  <= inv_smoke  + 4'd1;
                                        if (rnd_data[8:7] == 2'd1 && inv_energy < 4'd9) inv_energy <= inv_energy + 4'd1;
                                        if (rnd_data[8:7] == 2'd2 && inv_bread  < 4'd9) inv_bread  <= inv_bread  + 4'd1;
                                        if (rnd_data[8:7] == 2'd3 && inv_soap   < 4'd9) inv_soap   <= inv_soap   + 4'd1;
                                        if (rnd_data[3:2] == 2'b01 && stat_pts < 6'd63) stat_pts   <= stat_pts   + 6'd1;
                                        money     <= (money + {6'd0, lp_final_g_r} <= 14'd9999) ? (money + {6'd0, lp_final_g_r}) : 14'd9999;
                                        last_loot <= lp_final_g_r;
                                        exp       <= ({1'b0, exp} + {1'b0, heist_exp} <= 9'd255) ? (exp + heist_exp) : 8'd255;
                                        sfx_lvl_reg <= 1'b1;
                                        res_timer   <= 6'd55;
                                        game_state  <= S_RESULT;
                                    end else if (heist_got_cash) begin
                                        money     <= (money + {6'd0, lp_final_g_r} <= 14'd9999) ? (money + {6'd0, lp_final_g_r}) : 14'd9999;
                                        last_loot <= lp_final_g_r;
                                        exp       <= ({1'b0, exp} + {1'b0, heist_exp} <= 9'd255) ? (exp + heist_exp) : 8'd255;
                                        if (heist_bldg != 2'd0)
                                            wanted_level <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                                        sfx_lvl_reg <= 1'b1;
                                        res_timer   <= 6'd55;
                                        game_state  <= S_RESULT;
                                    end else begin
                                        last_loot <= 8'd0;
                                        exp       <= ({1'b0, exp} + 9'd3 <= 9'd255) ? (exp + 8'd3) : 8'd255;
                                        if (heist_bldg != 2'd0)
                                            wanted_level <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                                        debt_banner     <= 2'd3;
                                        debt_banner_sec <= 2'd3;
                                        sfx_miss_reg    <= 1'b1;
                                        game_state      <= S_EXPLORE;
                                    end
                                end
                            end else begin
                                lp_stage     <= lp_stage + 2'd1;
                                lp_target    <= 8'd50 + {1'b0, lp_rnd_off};
                                lp_cursor    <= 8'd0;
                                lp_dir       <= 1'b0;
                                lp_timer     <= 9'd240;
                                sfx_coin_reg <= 1'b1;
                            end
                        end else if (lp_is_steal) begin
                            wanted_level    <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                            active_enemy_id <= npc_to_enemy_id(active_npc_idx);
                            lp_is_steal     <= 1'b0;
                            sfx_alarm_reg   <= 1'b1;
                            game_state      <= S_BATTLE;
                        end else begin
                            apply_heist_alarm();
                        end
                    end else if (move_tick) begin
                        if (lp_timer == 9'd0) begin
                            if (lp_is_steal) begin
                                wanted_level    <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                                active_enemy_id <= npc_to_enemy_id(active_npc_idx);
                                lp_is_steal     <= 1'b0;
                                sfx_alarm_reg   <= 1'b1;
                                game_state      <= S_BATTLE;
                            end else begin
                                apply_heist_alarm();
                            end
                        end else begin
                            lp_timer <= lp_timer - 1'b1;
                            if (!lp_dir) begin
                                if (lp_cursor + {5'd0, lp_step} >= 8'd199) begin lp_cursor <= 8'd199; lp_dir <= 1'b1; end
                                else lp_cursor <= lp_cursor + {5'd0, lp_step};
                            end else begin
                                if (lp_cursor <= {5'd0, lp_step}) begin lp_cursor <= 8'd0; lp_dir <= 1'b0; end
                                else lp_cursor <= lp_cursor - {5'd0, lp_step};
                            end
                        end
                    end
                end

                S_BATTLE: begin
                    if (b_stolen_p) begin
                        money             <= (money + {9'd0, b_stolen_amt} <= 14'd9999) ?
                                             (money + {9'd0, b_stolen_amt}) : 14'd9999;
                        stamina           <= (stamina + 7'd15 <= 7'd100) ? (stamina + 7'd15) : 7'd100;
                        stamina_exhausted <= 1'b0;
                    end

                    if (b_poison_p) begin
                        poisoned   <= 1'b1;
                        poison_sec <= 5'd12;
                    end

                    if (b_use_item_p) begin
                        case (b_use_item_id)
                            3'd0: if (inv_bread  > 4'd0) inv_bread  <= inv_bread  - 4'd1;
                            3'd1: begin
                                      if (inv_soap > 4'd0) inv_soap <= inv_soap - 4'd1;
                                      cleanliness <= (cleanliness + 7'd40 <= 7'd100) ? (cleanliness + 7'd40) : 7'd100;
                                      poisoned    <= 1'b0;
                                      poison_sec  <= 5'd0;
                                  end
                            3'd2: if (inv_smoke   > 4'd0) inv_smoke   <= inv_smoke   - 4'd1;
                            3'd3: if (inv_energy  > 4'd0) inv_energy  <= inv_energy  - 4'd1;
                            3'd4: if (inv_syringe > 4'd0) inv_syringe <= inv_syringe - 4'd1;
                            default: ;
                        endcase
                    end

                    if (b_done_win) begin
                        money <= (money + b_win_gold_r <= 14'd9999) ? (money + b_win_gold_r) : 14'd9999;
                        exp   <= (exp + {1'b0, b_reward_exp} <= 8'd255) ? (exp + {1'b0, b_reward_exp}) : 8'd255;
                        hp    <= b_player_hp;
                        sp    <= b_sp;

                        if (active_enemy_id == 3'd4) begin
                            if (!boss_defeated) begin
                                boss_defeated <= 1'b1;
                                win_min       <= play_min;
                                win_sec       <= play_sec;
                                victory_rank  <= ((play_min < 7'd10) || (eff_hardcore && play_min < 7'd13)) ? 2'd0 :
                                                 (play_min < 7'd14) ? 2'd1 :
                                                 (play_min < 7'd18) ? 2'd2 : 2'd3;
                            end
                            sfx_lvl_reg <= 1'b1;
                            game_state  <= S_VICTORY;
                        end else begin
                            cleanliness <= (cleanliness > {2'd0, b_reward_cln_loss}) ?
                                           (cleanliness - {2'd0, b_reward_cln_loss}) : 7'd0;
                            npc_cd[active_npc_idx] <= 6'd20;

                            if (active_enemy_id == 3'd3)
                                wanted_level <= (wanted_level + 3'd2 <= 3'd5) ? (wanted_level + 3'd2) : 3'd5;
                            else if (active_enemy_id != 3'd6)
                                wanted_level <= (wanted_level < 3'd5) ? (wanted_level + 3'd1) : 3'd5;
                            game_state <= S_EXPLORE;
                        end
                    end else if (b_done_flee) begin
                        hp          <= b_player_hp;
                        sp          <= b_sp;
                        grace_timer <= 2'd3;
                        game_state  <= S_EXPLORE;
                    end else if (b_done_lose) begin
                        hp           <= 7'd0;
                        if (lives > 2'd0) lives <= lives - 2'd1;
                        evo_sel      <= (lives <= 2'd1) ? 2'd1 : 2'd0;
                        sfx_miss_reg <= 1'b1;
                        game_state   <= S_GAMEOVER;
                    end else if (b_active) begin
                        hp <= b_player_hp;
                        sp <= b_sp;
                    end
                end

                S_VICTORY: begin
                    if (action_pulse)
                        game_state <= S_EXPLORE;
                end

                S_GAMEOVER: begin
                    if (lives > 2'd0) begin
                        if (move_u_pulse || move_d_pulse || move_l_pulse || move_r_pulse)
                            evo_sel[0] <= ~evo_sel[0];
                        if (action_pulse && !evo_sel[0]) begin // CONTINUE (25% money remaining)
                            player_x          <= 11'd168;
                            player_y          <= 11'd656;
                            spd_frac          <= 2'd0;
                            hp                <= max_hp;
                            sp                <= 4'd10;
                            cleanliness       <= 7'd50;
                            stamina           <= 7'd100;
                            stamina_exhausted <= 1'b0;
                            money             <= (money >> 2); // 25% of current money kept
                            wanted_level      <= 3'd0;
                            poisoned          <= 1'b0;
                            poison_sec        <= 5'd0;
                            grace_timer       <= 2'd3;
                            evo_sel           <= 2'd0;
                            game_state        <= S_EXPLORE;
                        end
                    end else begin
                        evo_sel <= 2'd1; // Only NEW GAME allowed when 0 lives left
                    end
                end

                default: game_state <= S_EXPLORE;
            endcase
        end
    end

endmodule
