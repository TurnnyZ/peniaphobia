`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: battle_logic
// Description: Turn-Based Battle FSM for Peniaphobia:
//              - 2x2 Menu: ATTACK / SKILL / ITEM / FLEE
//              - Smaller DODGE zone (0% dmg) + outer BLOCK zone (-75% dmg)
//              - Base & Super Class Skills (Phantom, Shoplifter, Yakuza,
//                Corrupt Tycoon, Con Artist, Loan Shark)
//              - Multi-turn Stun, Enemy ATK Debuff (50%/30%), Yakuza 10% Yield
//              - Wanted 3..5 Cop/SWAT scaling, Mafia Enemy (#5), CEO Boss (#4)
//////////////////////////////////////////////////////////////////////////////////

module battle_logic (
    input  wire        clk,
    input  wire        rst,
    input  wire        move_tick,       // 60 Hz frame pulse
    input  wire        start_battle,    // 1-cycle start pulse
    input  wire        ambush,          // 1 if caught by cop / failed beg/steal/bribe
    input  wire [2:0]  enemy_id,        // 0=Punk, 1=Scrapper, 2=City, 3=Cop/SWAT, 4=Boss, 5=Mafia, 6=Gangster
    input  wire        move_u_pulse,
    input  wire        move_d_pulse,
    input  wire        move_l_pulse,
    input  wire        move_r_pulse,
    input  wire        action_pulse,
    input  wire        cancel_pulse,
    input  wire [15:0] rnd_data,
    // Player RPG stats & inventory
    input  wire [6:0]  player_hp_in,
    input  wire [6:0]  player_max_hp,
    input  wire [6:0]  player_atk,
    input  wire [3:0]  player_def,
    input  wire [1:0]  player_class,    // 0=Beggar, 1=Thief, 2=Thug, 3=Hustler
    input  wire [2:0]  super_class,     // 0=None, 1=Phantom, 2=Shoplifter, 3=Yakuza, 4=Tycoon, 5=ConArtist, 6=LoanShark
    input  wire [3:0]  stat_hp,
    input  wire [3:0]  stat_spd,
    input  wire [3:0]  stat_luk,
    input  wire [3:0]  inv_bread,
    input  wire [3:0]  inv_soap,
    input  wire [3:0]  inv_smoke,
    input  wire [3:0]  inv_energy,
    input  wire [3:0]  inv_syringe,
    input  wire [3:0]  sp_in,
    input  wire        poisoned_in,
    input  wire        hardcore_mode,
    input  wire        is_night,
    input  wire [2:0]  wanted_level,
    // Battle state outputs
    output reg         battle_active,
    output reg  [3:0]  b_state,
    output reg         b_info_open,
    output reg  [1:0]  b_menu_sel,      // 0=ATK, 1=SKILL, 2=ITEM, 3=FLEE
    output reg  [2:0]  b_item_sel,      // 0=Bread, 1=Soap, 2=Smoke, 3=Energy, 4=Syringe
    output reg  [2:0]  syringe_cd = 3'd0,
    output reg  [7:0]  b_target,
    output reg  [7:0]  b_cursor,
    output reg  [8:0]  b_timer,
    output wire [6:0]  b_crit_half,
    output wire [6:0]  b_hit_half,
    output wire [6:0]  b_dodge_half,
    output wire [6:0]  b_flee_half,
    output reg  [7:0]  enemy_hp,
    output reg  [7:0]  enemy_max_hp,
    output reg  [5:0]  enemy_atk,
    output reg  [3:0]  enemy_def,
    output reg  [1:0]  enemy_hits_left,
    output wire [1:0]  enemy_max_hits,
    output wire        enemy_enraged,
    output reg         enemy_charging,
    output wire        enemy_stunned,
    output reg         is_ambush,
    output reg  [2:0]  cur_enemy_id,
    output reg  [6:0]  battle_player_hp,
    output reg  [3:0]  battle_sp,
    output reg  [3:0]  b_msg,
    output reg  [6:0]  b_last_dmg,
    output reg         done_win,
    output reg         done_flee,
    output reg         done_lose,
    output reg  [6:0]  reward_gold,
    output reg  [6:0]  reward_exp,
    output reg  [4:0]  reward_cln_loss,
    // Event pulses to game_logic / audio
    output reg         stolen_gold_pulse,
    output reg  [4:0]  stolen_gold_amt,
    output reg         use_item_pulse,
    output reg  [2:0]  use_item_id,
    output reg         inflict_poison_pulse,
    output reg         sfx_hit_p,
    output reg         sfx_crit_p,
    output reg         sfx_miss_p,
    output reg         sfx_coin_p
);

    localparam [3:0] B_IDLE      = 4'd0,
                     B_MENU      = 4'd1,
                     B_ATK_BAR   = 4'd2,
                     B_ATK_RES   = 4'd3,
                     B_FLEE_BAR  = 4'd4,
                     B_FLEE_RES  = 4'd5,
                     B_DODGE_BAR = 4'd6,
                     B_ENEMY_RES = 4'd7,
                     B_WIN       = 4'd8,
                     B_ESCAPED   = 4'd9,
                     B_LOSE      = 4'd10,
                     B_SKILL_BAR = 4'd11,
                     B_ITEM_MENU = 4'd12;

    localparam [3:0] MSG_NONE    = 4'd0,
                     MSG_HIT     = 4'd1,
                     MSG_CRIT    = 4'd2,
                     MSG_MISS    = 4'd3,
                     MSG_DODGE   = 4'd4,
                     MSG_OUCH    = 4'd5,
                     MSG_FAIL    = 4'd6,
                     MSG_LUCKY   = 4'd7,
                     MSG_PARRY   = 4'd8,
                     MSG_STUN    = 4'd9,
                     MSG_STEAL   = 4'd10,
                     MSG_HEAL    = 4'd11,
                     MSG_ALT     = 4'd12, // B_WIN: YIELD! (Yakuza), B_ATK_RES: DOUBT! (Con Artist)
                     MSG_CHARGE  = 4'd13,
                     MSG_NO_SP   = 4'd14,
                     MSG_NO_FLEE = 4'd15;

    reg [2:0] base_bar_spd        = 3'd2;
    reg [3:0] enemy_dodge_pen     = 4'd0;
    reg [1:0] base_enemy_max_hits = 2'd1;
    reg [3:0] atk_buff_reg        = 4'd0;
    reg       no_turn_end         = 1'b0;
    reg [1:0] turn_cnt            = 2'd0;
    reg [1:0] stun_turns          = 2'd0;
    reg       first_turn_atk      = 1'b1;

    assign enemy_stunned = (stun_turns > 2'd0);

    // -------------------------------------------------------------------------
    // Dynamic Bar Zone Half-Widths (Smaller Dodge Bar!)
    // -------------------------------------------------------------------------
    wire [3:0] hp_bonus   = (stat_hp  > 4'd1) ? (stat_hp  - 4'd1) : 4'd0;
    wire [3:0] luk_bonus  = (stat_luk > 4'd1) ? (stat_luk - 4'd1) : 4'd0;
    wire [3:0] spd_bonus  = (stat_spd > 4'd1) ? (stat_spd - 4'd1) : 4'd0;

    wire [6:0] dodge_base = 7'd5  + {4'd0, spd_bonus[3:1]}; // Smaller center Dodge zone
    wire [6:0] flee_base  = 7'd10 + {4'd0, spd_bonus[3:1]}; // Tighter Escape zone

    wire [6:0] dodge_sub  = (dodge_base > {4'd0, enemy_dodge_pen[3:1]} + 7'd3) ?
                            (dodge_base - {4'd0, enemy_dodge_pen[3:1]}) : 7'd3;
    wire [6:0] flee_sub   = (flee_base > {4'd0, enemy_dodge_pen[3:1]} + 7'd5) ?
                            (flee_base - {4'd0, enemy_dodge_pen[3:1]}) : 7'd5;

    wire [6:0] block_raw  = b_dodge_half + 7'd9 + {3'd0, hp_bonus} +
                            ((player_class == 2'd2) ? 7'd4 : 7'd0);

    wire [6:0] hit_raw    = 7'd34 + ((player_atk > 7'd5) ? (player_atk - 7'd5) : 7'd0) +
                            ((super_class == 3'd2) ? 7'd4 : 7'd0);

    assign b_dodge_half = (dodge_sub > 7'd14) ? 7'd14 : dodge_sub;
    assign b_crit_half  = (block_raw > 7'd44) ? 7'd44 : block_raw;
    assign b_hit_half   = (hit_raw   > 7'd50) ? 7'd50 : hit_raw;
    assign b_flee_half  = (flee_sub  > 7'd24) ? 7'd24 : flee_sub;

    // Random Critical Hit roll: 2% base + 1% per LUK upgrade
    wire [6:0] crit_pct      = 7'd2 + {3'd0, luk_bonus};
    wire [6:0] rnd_mod_100   = (rnd_data[6:0] >= 7'd100) ? (rnd_data[6:0] - 7'd100) : rnd_data[6:0];
    wire       atk_crit_roll = (rnd_mod_100 < crit_pct);
    wire       yakuza_crit   = (rnd_data[2] == 1'b1); // 50% Crit for Seiken Zuki

    // Enrage: normal <~1/3 HP; Boss Phase 2 <= 125 HP (50% of 250), pipelined 1 clk for timing
    reg enemy_enraged_r = 1'b0;
    wire enemy_enraged_w = battle_active && (enemy_hp > 8'd0) &&
                           ((cur_enemy_id == 3'd4) ? (enemy_hp <= 8'd125) :
                            (({1'b0, enemy_hp} + {enemy_hp, 1'b0}) <= {1'b0, enemy_max_hp}));
    assign enemy_enraged  = enemy_enraged_r;
    assign enemy_max_hits = (cur_enemy_id == 3'd4) ?
                            ((enemy_enraged_r || enemy_charging) ? 2'd3 : 2'd2) :
                            base_enemy_max_hits;

    wire [6:0] rnd_103 = (rnd_data[6:0] > 7'd103) ? (rnd_data[6:0] - 7'd52) : rnd_data[6:0];
    wire [6:0] rnd_79  = (rnd_data[6:0] > 7'd79)  ? (rnd_data[6:0] - 7'd64) : rnd_data[6:0];

    // Effective Player ATK & Basic Attack Damage (2-stage pipeline)
    wire [6:0] eff_patk_sum = player_atk + {3'd0, atk_buff_reg};
    wire [6:0] eff_patk     = (eff_patk_sum > 7'd63) ? 7'd63 : eff_patk_sum;
    reg  [6:0] eff_patk_r   = 7'd5;
    wire [7:0] dist         = (b_cursor >= b_target) ? (b_cursor - b_target) : (b_target - b_cursor);

    wire [6:0] norm_dmg     = (eff_patk_r > {3'd0, enemy_def} + 7'd1) ? (eff_patk_r - {3'd0, enemy_def}) : 7'd1;
    wire [6:0] crit_raw     = {eff_patk_r[5:0], 1'b0}; // <= 126
    wire [6:0] crit_dmg     = (crit_raw > {3'd0, enemy_def} + 7'd2) ? (crit_raw - {3'd0, enemy_def}) : 7'd2;

    // Class & Super-Class Skill SP Cost & Damage Calculations
    wire [3:0] skill_sp_cost = (super_class == 3'd4) ? 4'd5 :
                               (super_class == 3'd3) ? 4'd4 : 4'd3;

    wire [6:0] eff_patk_15x = eff_patk_r + {1'b0, eff_patk_r[6:1]};
    wire [6:0] eff_patk_25x = {eff_patk_r[5:0], 1'b0} + {1'b0, eff_patk_r[6:1]};
    wire [6:0] eff_patk_175 = eff_patk_r + {1'b0, eff_patk_r[6:1]} + {2'd0, eff_patk_r[6:2]};
    wire [6:0] eff_patk_225 = {eff_patk_r[5:0], 1'b0} + {2'd0, eff_patk_r[6:2]};

    // Base class skills
    wire [6:0] pierce_norm  = (eff_patk_r + 7'd2 <= 7'd120) ? (eff_patk_r + 7'd2) : 7'd120;
    wire [6:0] thief_norm   = (norm_dmg + {3'd0, stat_spd[3:1]} <= 7'd120) ? (norm_dmg + {3'd0, stat_spd[3:1]}) : 7'd120;
    wire [6:0] thief_crit   = (crit_dmg + {3'd0, stat_spd[3:1]} <= 7'd120) ? (crit_dmg + {3'd0, stat_spd[3:1]}) : 7'd120;
    wire [6:0] smash_raw    = eff_patk_15x + {2'd0, player_def, 1'b0};
    wire [6:0] smash_norm   = (smash_raw > {3'd0, enemy_def} + 7'd2) ? (smash_raw - {3'd0, enemy_def}) : 7'd2;

    // Super class skills
    wire [6:0] shadow_raw   = first_turn_atk ? eff_patk_25x : eff_patk_15x;
    wire [6:0] shadow_dmg   = (shadow_raw > {3'd0, enemy_def} + 7'd3) ?
                              (((shadow_raw - {3'd0, enemy_def}) > 7'd105) ? 7'd105 : (shadow_raw - {3'd0, enemy_def})) : 7'd3;

    wire [6:0] shoplift_raw = norm_dmg + {3'd0, stat_spd} + 7'd6;
    wire [6:0] shoplift_dmg = (shoplift_raw > 7'd85) ? 7'd85 : shoplift_raw;

    wire [6:0] seiken_norm_s = (eff_patk_175 > {3'd0, enemy_def} + 7'd4) ? (eff_patk_175 - {3'd0, enemy_def}) : 7'd4;
    wire [6:0] seiken_norm   = (seiken_norm_s > 7'd62) ? 7'd62 : seiken_norm_s;
    wire [6:0] seiken_crit_s = (eff_patk_225 > {3'd0, enemy_def} + 7'd4) ? (eff_patk_225 - {3'd0, enemy_def}) : 7'd4;
    wire [6:0] seiken_crit   = (seiken_crit_s > 7'd62) ? 7'd62 : seiken_crit_s;

    wire [6:0] money_th_raw = eff_patk_15x + 7'd6;
    wire [6:0] money_th_sub = (money_th_raw > {3'd0, enemy_def} + 7'd3) ? (money_th_raw - {3'd0, enemy_def}) : 7'd3;
    wire [6:0] money_th_dmg = (money_th_sub > 7'd68) ? 7'd68 : money_th_sub;

    reg [6:0] sk_norm_w, sk_crit_w;
    always @(*) begin
        case (super_class)
            3'd1: begin sk_norm_w = shadow_dmg;   sk_crit_w = shadow_dmg;   end
            3'd2: begin sk_norm_w = shoplift_dmg; sk_crit_w = shoplift_dmg; end
            3'd3: begin sk_norm_w = seiken_norm;  sk_crit_w = seiken_crit;  end
            3'd4: begin sk_norm_w = money_th_dmg; sk_crit_w = money_th_dmg; end
            default: begin
                case (player_class)
                    2'd1:    begin sk_norm_w = thief_norm;  sk_crit_w = thief_crit; end
                    2'd2:    begin sk_norm_w = smash_norm;  sk_crit_w = crit_raw;   end
                    default: begin sk_norm_w = pierce_norm; sk_crit_w = crit_raw;   end
                endcase
            end
        endcase
    end

    reg [6:0] norm_dmg_r = 7'd1, crit_dmg_r = 7'd2, sk_norm_r = 7'd1, sk_crit_r = 7'd2;
    wire [6:0] cur_atk_dmg = (dist <= {1'b0, b_hit_half}) ? (atk_crit_roll ? crit_dmg_r : norm_dmg_r) : 7'd0;
    wire       sk_is_crit  = (super_class == 3'd3) ? yakuza_crit :
                             (super_class == 3'd0) ? atk_crit_roll : 1'b0;
    wire [6:0] cur_sk_dmg  = (dist <= {1'b0, b_hit_half}) ? (sk_is_crit ? sk_crit_r : sk_norm_r) : 7'd0;

    wire [5:0] steal_amt_sum = (super_class == 3'd2) ?
                               (6'd10 + {1'b0, luk_bonus, 1'b0} + {2'd0, luk_bonus}) :
                               (6'd5  + {1'b0, luk_bonus, 1'b0});
    wire [4:0] steal_amt_cap = (steal_amt_sum > 6'd31) ? 5'd31 : steal_amt_sum[4:0];

    // Enemy Attack & Defenses (with Wanted Cop scaling)
    wire [6:0] cop_wnt_bon = (cur_enemy_id == 3'd3) ?
                             ((wanted_level >= 3'd5) ? 7'd2 : (wanted_level >= 3'd3) ? 7'd1 : 7'd0) : 7'd0;
    wire [6:0] e_atk_base  = {1'b0, enemy_atk} +
                             (enemy_enraged_r ? 7'd1 : 7'd0) +
                             (enemy_charging  ? 7'd2 : 7'd0) +
                             (is_night        ? 7'd1 : 7'd0) +
                             cop_wnt_bon;
    wire [6:0] e_atk_hc    = hardcore_mode ? (e_atk_base + {1'b0, e_atk_base[6:1]}) : e_atk_base;
    wire [6:0] tough_bon   = ((player_max_hp >= 7'd30) ? 7'd1 : 7'd0) + ((player_class == 2'd2) ? 7'd1 : 7'd0);
    wire [6:0] tot_pdef    = {3'd0, player_def} + tough_bon;
    wire [6:0] e_after_def = (e_atk_hc > tot_pdef + 7'd1) ? (e_atk_hc - tot_pdef) : 7'd1;

    reg  [6:0] e_debuffed_r  = 7'd1;

    wire [4:0] luk_thresh  = ({luk_bonus, 1'b0} > 5'd14) ? 5'd14 : {luk_bonus, 1'b0};
    wire       lucky_guard = (luk_bonus > 4'd0) && (rnd_data[4:0] < luk_thresh);
    wire [6:0] taken_dmg   = lucky_guard ? ((e_debuffed_r > 7'd1) ? (e_debuffed_r >> 1) : 7'd1) : e_debuffed_r;
    wire [11:0] block_scaled = ({5'd0, e_debuffed_r} * 12'd13) + 12'd16;
    wire [6:0]  block_dmg    = block_scaled[11:5]; // ~40% damage taken (60% reduced)

    wire [7:0] atk_step    = {5'd0, base_bar_spd} + (hardcore_mode ? 8'd1 : 8'd0);
    wire [7:0] dodge_step  = {5'd0, base_bar_spd} + (enemy_enraged_r ? 8'd1 : 8'd0) + (hardcore_mode ? 8'd1 : 8'd0);
    wire [7:0] flee_step   = hardcore_mode ? 8'd6 : 8'd5;

    // Reward helpers
    reg [6:0] init_gold, init_exp;
    always @(*) begin
        case (enemy_id)
            3'd0:    begin init_gold = 7'd9;   init_exp = 7'd14;  end // Slum Punk
            3'd1:    begin init_gold = 7'd16;  init_exp = 7'd24;  end // Slum Scrapper
            3'd2:    begin init_gold = 7'd28;  init_exp = 7'd38;  end // City Citizen / Thug
            3'd3:    begin
                if      (wanted_level >= 3'd5) begin init_gold = 7'd70; init_exp = 7'd85; end // SWAT
                else if (wanted_level >= 3'd3) begin init_gold = 7'd50; init_exp = 7'd65; end // Strong Cop
                else                           begin init_gold = 7'd36; init_exp = 7'd48; end // Cop
            end
            3'd5:    begin init_gold = 7'd64;  init_exp = 7'd75;  end // Mafia (Yakuza-only)
            3'd6:    begin init_gold = 7'd38;  init_exp = 7'd48;  end // City Gangster
            default: begin init_gold = 7'd100; init_exp = 7'd110; end // Final Boss Sia Noo
        endcase
    end
    wire [7:0] hc_gold_sum = {1'b0, init_gold} + {2'd0, init_gold[6:1]};
    wire [7:0] hc_exp_sum  = {1'b0, init_exp}  + {2'd0, init_exp[6:1]};

    wire [3:0] sel_item_cnt = (b_item_sel == 3'd0) ? inv_bread  :
                              (b_item_sel == 3'd1) ? inv_soap   :
                              (b_item_sel == 3'd2) ? inv_smoke  :
                              (b_item_sel == 3'd3) ? inv_energy : inv_syringe;

    reg       b_dir   = 1'b0;
    reg [5:0] res_cnt = 6'd0;

    wire eff_ambush = ambush || (enemy_id == 3'd3 && wanted_level >= 3'd4);

    always @(posedge clk) begin
        if (rst) begin
            battle_active        <= 1'b0;
            b_state              <= B_IDLE;
            b_info_open          <= 1'b0;
            b_menu_sel           <= 2'd0;
            b_item_sel           <= 3'd0;
            syringe_cd           <= 3'd0;
            b_target             <= 8'd100;
            b_cursor             <= 8'd0;
            b_dir                <= 1'b0;
            b_timer              <= 9'd0;
            res_cnt              <= 6'd0;
            enemy_hp             <= 8'd25;
            enemy_max_hp         <= 8'd25;
            enemy_atk            <= 6'd4;
            enemy_def            <= 4'd0;
            enemy_hits_left      <= 2'd1;
            base_enemy_max_hits  <= 2'd1;
            base_bar_spd         <= 3'd2;
            enemy_dodge_pen      <= 4'd0;
            enemy_charging       <= 1'b0;
            stun_turns           <= 2'd0;
            first_turn_atk       <= 1'b1;
            is_ambush            <= 1'b0;
            cur_enemy_id         <= 3'd0;
            battle_player_hp     <= 7'd20;
            battle_sp            <= 4'd10;
            atk_buff_reg         <= 4'd0;
            no_turn_end          <= 1'b0;
            turn_cnt             <= 2'd0;
            b_msg                <= MSG_NONE;
            b_last_dmg           <= 7'd0;
            done_win             <= 1'b0;
            done_flee            <= 1'b0;
            done_lose            <= 1'b0;
            reward_gold          <= 7'd0;
            reward_exp           <= 7'd0;
            reward_cln_loss      <= 5'd0;
            stolen_gold_pulse    <= 1'b0;
            stolen_gold_amt      <= 5'd0;
            use_item_pulse       <= 1'b0;
            use_item_id          <= 3'd0;
            inflict_poison_pulse <= 1'b0;
            sfx_hit_p            <= 1'b0;
            sfx_crit_p           <= 1'b0;
            sfx_miss_p           <= 1'b0;
            sfx_coin_p           <= 1'b0;
            enemy_enraged_r      <= 1'b0;
            e_debuffed_r         <= 7'd1;
            eff_patk_r           <= 7'd5;
            norm_dmg_r           <= 7'd1;
            crit_dmg_r           <= 7'd2;
            sk_norm_r            <= 7'd1;
            sk_crit_r            <= 7'd2;
        end else begin
            enemy_enraged_r      <= enemy_enraged_w;
            e_debuffed_r         <= e_after_def;
            eff_patk_r           <= eff_patk;
            norm_dmg_r           <= norm_dmg;
            crit_dmg_r           <= crit_dmg;
            sk_norm_r            <= sk_norm_w;
            sk_crit_r            <= sk_crit_w;
            done_win             <= 1'b0;
            done_flee            <= 1'b0;
            done_lose            <= 1'b0;
            stolen_gold_pulse    <= 1'b0;
            use_item_pulse       <= 1'b0;
            inflict_poison_pulse <= 1'b0;
            sfx_hit_p            <= 1'b0;
            sfx_crit_p           <= 1'b0;
            sfx_miss_p           <= 1'b0;
            sfx_coin_p           <= 1'b0;

            case (b_state)
                B_IDLE: begin
                    battle_active <= 1'b0;
                    if (start_battle) begin
                        battle_active    <= 1'b1;
                        b_info_open      <= 1'b0;
                        b_menu_sel       <= 2'd0;
                        b_item_sel       <= 3'd0;
                        syringe_cd       <= 3'd0;
                        b_msg            <= MSG_NONE;
                        b_last_dmg       <= 7'd0;
                        cur_enemy_id     <= enemy_id;
                        battle_player_hp <= player_hp_in;
                        battle_sp        <= sp_in;
                        atk_buff_reg     <= 4'd0;
                        enemy_charging   <= 1'b0;
                        stun_turns       <= 2'd0;
                        first_turn_atk   <= 1'b1;
                        no_turn_end      <= 1'b0;
                        turn_cnt         <= 2'd0;
                        is_ambush        <= eff_ambush;

                        case (enemy_id)
                            3'd0: begin
                                enemy_hp <= 8'd26;  enemy_max_hp <= 8'd26;  enemy_atk <= 6'd2;
                                enemy_def <= 4'd0;  base_enemy_max_hits <= 2'd1; base_bar_spd <= 3'd2;
                                enemy_dodge_pen <= 4'd0; reward_cln_loss <= 5'd15;
                            end
                            3'd1: begin
                                enemy_hp <= 8'd48;  enemy_max_hp <= 8'd48;  enemy_atk <= 6'd4;
                                enemy_def <= 4'd2;  base_enemy_max_hits <= 2'd1; base_bar_spd <= 3'd3;
                                enemy_dodge_pen <= 4'd2; reward_cln_loss <= 5'd20;
                            end
                            3'd2: begin
                                enemy_hp <= 8'd82;  enemy_max_hp <= 8'd82;  enemy_atk <= 6'd7;
                                enemy_def <= 4'd4;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd4;
                                enemy_dodge_pen <= 4'd4; reward_cln_loss <= 5'd24;
                            end
                            3'd3: begin
                                if (wanted_level >= 3'd5) begin // 5-Star SWAT
                                    enemy_hp <= 8'd180; enemy_max_hp <= 8'd180; enemy_atk <= 6'd13;
                                    enemy_def <= 4'd7;  base_enemy_max_hits <= 2'd3; base_bar_spd <= 3'd5;
                                    enemy_dodge_pen <= 4'd7; reward_cln_loss <= 5'd30;
                                end else if (wanted_level >= 3'd3) begin // 3..4-Star Strong Cop
                                    enemy_hp <= 8'd145; enemy_max_hp <= 8'd145; enemy_atk <= 6'd11;
                                    enemy_def <= 4'd6;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd5;
                                    enemy_dodge_pen <= 4'd6; reward_cln_loss <= 5'd28;
                                end else begin
                                    enemy_hp <= 8'd110; enemy_max_hp <= 8'd110; enemy_atk <= 6'd8;
                                    enemy_def <= 4'd5;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd4;
                                    enemy_dodge_pen <= 4'd5; reward_cln_loss <= 5'd28;
                                end
                            end
                            3'd5: begin // City Mafia (Yakuza exclusive)
                                enemy_hp <= 8'd145; enemy_max_hp <= 8'd145; enemy_atk <= 6'd10;
                                enemy_def <= 4'd6;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd4;
                                enemy_dodge_pen <= 4'd5; reward_cln_loss <= 5'd20;
                            end
                            3'd6: begin // Aggressive City Gangster
                                enemy_hp <= 8'd105; enemy_max_hp <= 8'd105; enemy_atk <= 6'd9;
                                enemy_def <= 4'd5;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd4;
                                enemy_dodge_pen <= 4'd5; reward_cln_loss <= 5'd24;
                            end
                            default: begin // 3'd4 Final Boss Sia Noo
                                enemy_hp <= 8'd250; enemy_max_hp <= 8'd250; enemy_atk <= 6'd12;
                                enemy_def <= 4'd7;  base_enemy_max_hits <= 2'd2; base_bar_spd <= 3'd5;
                                enemy_dodge_pen <= 4'd6; reward_cln_loss <= 5'd0;
                            end
                        endcase

                        reward_gold <= hardcore_mode ? ((hc_gold_sum > 8'd127) ? 7'd127 : hc_gold_sum[6:0]) : init_gold;
                        reward_exp  <= hardcore_mode ? ((hc_exp_sum  > 8'd127) ? 7'd127 : hc_exp_sum[6:0])  : init_exp;

                        // Yakuza Passive: 10% chance non-boss enemy surrenders on turn 1
                        if (super_class == 3'd3 && enemy_id != 3'd4 && rnd_mod_100 < 7'd10) begin
                            enemy_hp   <= 8'd0;
                            is_ambush  <= 1'b0;
                            b_msg      <= MSG_ALT; // YIELD!
                            sfx_coin_p <= 1'b1;
                            res_cnt    <= 6'd52;
                            b_state    <= B_WIN;
                        end else if (eff_ambush) begin
                            enemy_hits_left <= 2'd1;
                            b_target        <= 8'd60 + {1'b0, rnd_79};
                            b_cursor        <= 8'd0;
                            b_dir           <= 1'b0;
                            b_timer         <= 9'd240;
                            b_state         <= B_DODGE_BAR;
                        end else begin
                            enemy_hits_left <= 2'd1;
                            b_state         <= B_MENU;
                        end
                    end
                end

                // 2x2 Menu: 0=ATTACK, 1=SKILL, 2=ITEM, 3=FLEE + [B] ? Skill/Class Info
                B_MENU: begin
                    b_msg       <= MSG_NONE;
                    is_ambush   <= 1'b0;
                    no_turn_end <= 1'b0;

                    if (b_info_open) begin
                        if (action_pulse || cancel_pulse)
                            b_info_open <= 1'b0;
                    end else if (cancel_pulse) begin
                        b_info_open <= 1'b1;
                    end else begin
                        if (move_l_pulse || move_r_pulse)
                            b_menu_sel[0] <= ~b_menu_sel[0];
                        else if (move_u_pulse || move_d_pulse)
                            b_menu_sel[1] <= ~b_menu_sel[1];

                        if (action_pulse) begin
                            b_cursor <= 8'd0;
                            b_dir    <= 1'b0;
                            case (b_menu_sel)
                                2'd0: begin // ATTACK
                                    b_target <= 8'd48 + {1'b0, rnd_103};
                                    b_timer  <= 9'd300;
                                    b_state  <= B_ATK_BAR;
                                end
                                2'd1: begin // SKILL
                                    if (battle_sp < skill_sp_cost) begin
                                        b_msg       <= MSG_NO_SP;
                                        no_turn_end <= 1'b1;
                                        res_cnt     <= 6'd28;
                                        b_state     <= B_ATK_RES;
                                        sfx_miss_p  <= 1'b1;
                                    end else begin
                                        battle_sp <= battle_sp - skill_sp_cost;
                                        b_target  <= 8'd48 + {1'b0, rnd_103};
                                        b_timer   <= 9'd300;
                                        b_state   <= B_SKILL_BAR;
                                    end
                                end
                                2'd2: begin // ITEM
                                    b_item_sel <= 2'd0;
                                    b_state    <= B_ITEM_MENU;
                                end
                                2'd3: begin // FLEE
                                    if (cur_enemy_id == 3'd4) begin
                                        b_msg       <= MSG_NO_FLEE;
                                        no_turn_end <= 1'b1;
                                        res_cnt     <= 6'd28;
                                        b_state     <= B_ATK_RES;
                                        sfx_miss_p  <= 1'b1;
                                    end else begin
                                        b_target <= 8'd100;
                                        b_timer  <= 9'd240;
                                        b_state  <= B_FLEE_BAR;
                                    end
                                end
                            endcase
                        end
                    end
                end

                B_ITEM_MENU: begin
                    if (cancel_pulse) begin
                        b_state <= B_MENU;
                    end else if (move_r_pulse || move_d_pulse) begin
                        b_item_sel <= (b_item_sel == 3'd4) ? 3'd0 : (b_item_sel + 3'd1);
                    end else if (move_l_pulse || move_u_pulse) begin
                        b_item_sel <= (b_item_sel == 3'd0) ? 3'd4 : (b_item_sel - 3'd1);
                    end else if (action_pulse) begin
                        if (sel_item_cnt > 4'd0) begin
                            if (b_item_sel == 3'd2 && cur_enemy_id == 3'd4) begin
                                b_msg       <= MSG_NO_FLEE;
                                no_turn_end <= 1'b1;
                                res_cnt     <= 6'd28;
                                b_state     <= B_ATK_RES;
                                sfx_miss_p  <= 1'b1;
                            end else if (b_item_sel == 3'd4 && syringe_cd > 3'd0) begin
                                b_msg       <= MSG_NO_SP;
                                no_turn_end <= 1'b1;
                                res_cnt     <= 6'd28;
                                b_state     <= B_ATK_RES;
                                sfx_miss_p  <= 1'b1;
                            end else begin
                                use_item_pulse <= 1'b1;
                                use_item_id    <= b_item_sel;
                                sfx_coin_p     <= 1'b1;
                                if (b_item_sel == 3'd2) begin // SMOKE BOMB
                                    res_cnt <= 6'd40;
                                    b_state <= B_ESCAPED;
                                end else begin
                                    if (b_item_sel == 3'd0) begin // BREAD +15 HP
                                        battle_player_hp <= (battle_player_hp + 7'd15 <= player_max_hp) ?
                                                            (battle_player_hp + 7'd15) : player_max_hp;
                                    end else if (b_item_sel == 3'd3) begin // ENERGY +6 SP, +3 ATK
                                        battle_sp    <= (battle_sp + 4'd6 <= 4'd10) ? (battle_sp + 4'd6) : 4'd10;
                                        atk_buff_reg <= 4'd3;
                                    end else if (b_item_sel == 3'd4) begin // SYRINGE Full HP (5-turn CD)
                                        battle_player_hp <= player_max_hp;
                                        syringe_cd       <= 3'd6;
                                    end
                                    b_msg       <= MSG_HEAL;
                                    no_turn_end <= 1'b0;
                                    res_cnt     <= 6'd36;
                                    b_state     <= B_ATK_RES;
                                end
                            end
                        end else begin
                            sfx_miss_p <= 1'b1;
                        end
                    end
                end

                B_ATK_BAR: begin
                    if (action_pulse) begin
                        first_turn_atk <= 1'b0;
                        b_last_dmg     <= cur_atk_dmg;
                        if (dist <= {1'b0, b_hit_half}) begin
                            if (atk_crit_roll) begin
                                b_msg      <= MSG_CRIT;
                                sfx_crit_p <= 1'b1;
                                battle_sp  <= (battle_sp + 4'd2 <= 4'd10) ? (battle_sp + 4'd2) : 4'd10;
                            end else begin
                                b_msg      <= MSG_HIT;
                                sfx_hit_p  <= 1'b1;
                                battle_sp  <= (battle_sp < 4'd10) ? (battle_sp + 4'd1) : 4'd10;
                            end
                        end else begin
                            b_msg      <= MSG_MISS;
                            sfx_miss_p <= 1'b1;
                        end
                        enemy_hp    <= (enemy_hp > {1'b0, cur_atk_dmg}) ? (enemy_hp - {1'b0, cur_atk_dmg}) : 8'd0;
                        no_turn_end <= 1'b0;
                        res_cnt     <= 6'd44;
                        b_state     <= B_ATK_RES;
                    end else if (move_tick) begin
                        if (b_timer == 9'd0) begin
                            first_turn_atk <= 1'b0;
                            b_last_dmg     <= 7'd0;
                            b_msg          <= MSG_MISS;
                            sfx_miss_p     <= 1'b1;
                            no_turn_end    <= 1'b0;
                            res_cnt        <= 6'd44;
                            b_state        <= B_ATK_RES;
                        end else begin
                            b_timer <= b_timer - 1'b1;
                            if (!b_dir) begin
                                if (b_cursor + atk_step >= 8'd199) begin b_cursor <= 8'd199; b_dir <= 1'b1; end
                                else b_cursor <= b_cursor + atk_step;
                            end else begin
                                if (b_cursor <= atk_step) begin b_cursor <= 8'd0; b_dir <= 1'b0; end
                                else b_cursor <= b_cursor - atk_step;
                            end
                        end
                    end
                end

                B_SKILL_BAR: begin
                    if (action_pulse) begin
                        first_turn_atk <= 1'b0;
                        b_last_dmg     <= cur_sk_dmg;
                        if (dist <= {1'b0, b_hit_half}) begin
                            if (super_class == 3'd1) begin
                                // Phantom Thief: Shadow Strike
                                b_msg      <= first_turn_atk ? MSG_CRIT : MSG_HIT;
                                sfx_crit_p <= first_turn_atk;
                                sfx_hit_p  <= ~first_turn_atk;
                            end else if (super_class == 3'd2) begin
                                // Shoplifter: Steal!!! (+cash +30% stun)
                                stolen_gold_pulse <= 1'b1;
                                stolen_gold_amt   <= steal_amt_cap;
                                sfx_coin_p        <= 1'b1;
                                if (rnd_mod_100 < 7'd30) begin
                                    stun_turns <= 2'd1;
                                    b_msg      <= MSG_STUN;
                                end else begin
                                    b_msg      <= MSG_STEAL;
                                end
                            end else if (super_class == 3'd3) begin
                                // Yakuza: Seiken Zuki (50% Crit)
                                b_msg      <= yakuza_crit ? MSG_CRIT : MSG_HIT;
                                sfx_crit_p <= yakuza_crit;
                                sfx_hit_p  <= ~yakuza_crit;
                            end else if (super_class == 3'd4) begin
                                // Corrupt Tycoon: Money Throw (2-turn Stun)
                                stun_turns <= 2'd2;
                                b_msg      <= MSG_STUN;
                                sfx_crit_p <= 1'b1;
                            end else if (player_class == 2'd1) begin
                                // Base Thief: Snatch (+cash)
                                b_msg             <= MSG_STEAL;
                                stolen_gold_pulse <= 1'b1;
                                stolen_gold_amt   <= steal_amt_cap;
                                sfx_coin_p        <= 1'b1;
                            end else if (player_class == 2'd2) begin
                                // Base Thug: Smash (100% Stun 1 turn)
                                b_msg      <= MSG_STUN;
                                stun_turns <= 2'd1;
                                sfx_crit_p <= 1'b1;
                            end else if (atk_crit_roll) begin
                                b_msg      <= MSG_CRIT;
                                sfx_crit_p <= 1'b1;
                            end else begin
                                b_msg      <= MSG_HIT;
                                sfx_hit_p  <= 1'b1;
                            end
                        end else begin
                            b_msg      <= MSG_MISS;
                            sfx_miss_p <= 1'b1;
                        end
                        enemy_hp    <= (enemy_hp > {1'b0, cur_sk_dmg}) ? (enemy_hp - {1'b0, cur_sk_dmg}) : 8'd0;
                        no_turn_end <= 1'b0;
                        res_cnt     <= 6'd44;
                        b_state     <= B_ATK_RES;
                    end else if (move_tick) begin
                        if (b_timer == 9'd0) begin
                            first_turn_atk <= 1'b0;
                            b_last_dmg     <= 7'd0;
                            b_msg          <= MSG_MISS;
                            sfx_miss_p     <= 1'b1;
                            no_turn_end    <= 1'b0;
                            res_cnt        <= 6'd44;
                            b_state        <= B_ATK_RES;
                        end else begin
                            b_timer <= b_timer - 1'b1;
                            if (!b_dir) begin
                                if (b_cursor + atk_step >= 8'd199) begin b_cursor <= 8'd199; b_dir <= 1'b1; end
                                else b_cursor <= b_cursor + atk_step;
                            end else begin
                                if (b_cursor <= atk_step) begin b_cursor <= 8'd0; b_dir <= 1'b0; end
                                else b_cursor <= b_cursor - atk_step;
                            end
                        end
                    end
                end

                B_ATK_RES: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            if (no_turn_end) begin
                                no_turn_end <= 1'b0;
                                b_msg       <= MSG_NONE;
                                b_state     <= B_MENU;
                            end else if (enemy_hp == 8'd0) begin
                                sfx_coin_p <= 1'b1;
                                res_cnt    <= 6'd60;
                                b_state    <= B_WIN;
                            end else begin
                                // Poison tick on player between turns (leaves >= 1 HP)
                                if (poisoned_in && battle_player_hp > 7'd1)
                                    battle_player_hp <= battle_player_hp - 7'd1;

                                if (stun_turns > 2'd0) begin
                                    stun_turns <= stun_turns - 2'd1;
                                    if (syringe_cd > 3'd0) syringe_cd <= syringe_cd - 3'd1;
                                    b_msg      <= MSG_NONE;
                                    b_state    <= B_MENU;
                                end else if (cur_enemy_id == 3'd4 && turn_cnt == 2'd2 && !enemy_charging) begin
                                    enemy_charging  <= 1'b1;
                                    turn_cnt        <= 2'd0;
                                    enemy_hits_left <= 2'd1;
                                    b_msg           <= MSG_CHARGE;
                                    b_last_dmg      <= 7'd0;
                                    res_cnt         <= 6'd48;
                                    b_state         <= B_ENEMY_RES;
                                end else begin
                                    if (cur_enemy_id == 3'd4)
                                        turn_cnt <= turn_cnt + 2'd1;
                                    enemy_hits_left <= enemy_max_hits;
                                    b_target        <= 8'd60 + {1'b0, rnd_79};
                                    b_cursor        <= 8'd0;
                                    b_dir           <= 1'b0;
                                    b_timer         <= 9'd240;
                                    b_msg           <= MSG_NONE;
                                    b_state         <= B_DODGE_BAR;
                                end
                            end
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                B_FLEE_BAR: begin
                    if (action_pulse) begin
                        if (dist <= {1'b0, b_flee_half}) begin
                            b_msg      <= MSG_NONE;
                            sfx_coin_p <= 1'b1;
                            res_cnt    <= 6'd45;
                            b_state    <= B_ESCAPED;
                        end else begin
                            b_msg      <= MSG_FAIL;
                            sfx_miss_p <= 1'b1;
                            res_cnt    <= 6'd36;
                            b_state    <= B_FLEE_RES;
                        end
                    end else if (move_tick) begin
                        if (b_timer == 9'd0) begin
                            b_msg      <= MSG_FAIL;
                            sfx_miss_p <= 1'b1;
                            res_cnt    <= 6'd36;
                            b_state    <= B_FLEE_RES;
                        end else begin
                            b_timer <= b_timer - 1'b1;
                            if (!b_dir) begin
                                if (b_cursor + flee_step >= 8'd199) begin b_cursor <= 8'd199; b_dir <= 1'b1; end
                                else b_cursor <= b_cursor + flee_step;
                            end else begin
                                if (b_cursor <= flee_step) begin b_cursor <= 8'd0; b_dir <= 1'b0; end
                                else b_cursor <= b_cursor - flee_step;
                            end
                        end
                    end
                end

                B_FLEE_RES: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            enemy_hits_left <= enemy_max_hits;
                            b_target        <= 8'd60 + {1'b0, rnd_79};
                            b_cursor        <= 8'd0;
                            b_dir           <= 1'b0;
                            b_timer         <= 9'd240;
                            b_msg           <= MSG_NONE;
                            b_state         <= B_DODGE_BAR;
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                B_DODGE_BAR: begin
                    if (action_pulse) begin
                        if (dist <= {1'b0, b_dodge_half}) begin
                            b_last_dmg <= 7'd0;
                            b_msg      <= MSG_DODGE;
                            sfx_coin_p <= 1'b1;
                        end else if (dist <= {1'b0, b_crit_half}) begin
                            b_last_dmg <= block_dmg;
                            b_msg      <= MSG_PARRY;
                            battle_sp  <= (battle_sp < 4'd10) ? (battle_sp + 4'd1) : 4'd10;
                            sfx_hit_p  <= 1'b1;
                            battle_player_hp <= (battle_player_hp > block_dmg) ?
                                                (battle_player_hp - block_dmg) : 7'd0;
                        end else begin
                            b_last_dmg <= taken_dmg;
                            b_msg      <= lucky_guard ? MSG_LUCKY : MSG_OUCH;
                            sfx_hit_p  <= 1'b1;
                            battle_player_hp <= (battle_player_hp > taken_dmg) ?
                                                (battle_player_hp - taken_dmg) : 7'd0;
                            if (cur_enemy_id == 3'd1 && rnd_data[11:10] == 2'b00)
                                inflict_poison_pulse <= 1'b1;
                        end
                        res_cnt <= 6'd44;
                        b_state <= B_ENEMY_RES;
                    end else if (move_tick) begin
                        if (b_timer == 9'd0) begin
                            b_last_dmg <= taken_dmg;
                            b_msg      <= lucky_guard ? MSG_LUCKY : MSG_OUCH;
                            sfx_hit_p  <= 1'b1;
                            battle_player_hp <= (battle_player_hp > taken_dmg) ?
                                                (battle_player_hp - taken_dmg) : 7'd0;
                            res_cnt <= 6'd44;
                            b_state <= B_ENEMY_RES;
                        end else begin
                            b_timer <= b_timer - 1'b1;
                            if (!b_dir) begin
                                if (b_cursor + dodge_step >= 8'd199) begin b_cursor <= 8'd199; b_dir <= 1'b1; end
                                else b_cursor <= b_cursor + dodge_step;
                            end else begin
                                if (b_cursor <= dodge_step) begin b_cursor <= 8'd0; b_dir <= 1'b0; end
                                else b_cursor <= b_cursor - dodge_step;
                            end
                        end
                    end
                end

                B_ENEMY_RES: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            if (battle_player_hp == 7'd0) begin
                                sfx_miss_p     <= 1'b1;
                                enemy_charging <= 1'b0;
                                res_cnt        <= 6'd60;
                                b_state        <= B_LOSE;
                            end else if (enemy_hp == 8'd0) begin
                                sfx_coin_p     <= 1'b1;
                                enemy_charging <= 1'b0;
                                res_cnt        <= 6'd60;
                                b_state        <= B_WIN;
                            end else if (b_msg == MSG_CHARGE) begin
                                is_ambush <= 1'b0;
                                b_msg     <= MSG_NONE;
                                b_state   <= B_MENU;
                            end else if (enemy_hits_left > 2'd1) begin
                                enemy_hits_left <= enemy_hits_left - 2'd1;
                                b_target        <= 8'd60 + {1'b0, rnd_79};
                                b_cursor        <= 8'd0;
                                b_dir           <= 1'b0;
                                b_timer         <= 9'd240;
                                b_msg           <= MSG_NONE;
                                b_state         <= B_DODGE_BAR;
                            end else begin
                                enemy_charging <= 1'b0;
                                is_ambush      <= 1'b0;
                                if (syringe_cd > 3'd0) syringe_cd <= syringe_cd - 3'd1;
                                b_msg          <= MSG_NONE;
                                b_state        <= B_MENU;
                            end
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                B_WIN: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            done_win      <= 1'b1;
                            battle_active <= 1'b0;
                            b_state       <= B_IDLE;
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                B_ESCAPED: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            done_flee     <= 1'b1;
                            battle_active <= 1'b0;
                            b_state       <= B_IDLE;
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                B_LOSE: begin
                    if (move_tick) begin
                        if (res_cnt == 6'd0) begin
                            done_lose     <= 1'b1;
                            battle_active <= 1'b0;
                            b_state       <= B_IDLE;
                        end else begin
                            res_cnt <= res_cnt - 1'b1;
                        end
                    end
                end

                default: begin
                    battle_active <= 1'b0;
                    b_state       <= B_IDLE;
                end
            endcase
        end
    end

endmodule
