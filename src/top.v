`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: top
// Project: Peniaphobia (FPGA RPG Game for Nexys A7-100T)
// Description: Top-level integration connecting:
//              - Pushbuttons + Nintendo USB-UART Controller + Switches SW[0..6,15]
//              - game_logic, battle_logic, npc_ai & LFSR PRNG
//              - 8-Digit Smart 7-Segment Display (Money + MM.SS / E-HP / L.P)
//              - VGA Display (60x45 World, Flashlight Night, Shop, 2-Tier Evo,
//                Lockpick, Minimap Radar, NPC/Loan/Company Menus, Battle)
//              - 8-Bit Chiptune PWM Audio & LED16 Police Siren (Aggro-only fix)
//////////////////////////////////////////////////////////////////////////////////

module top (
    input  wire        CLK100MHZ,       // 100 MHz oscillator
    input  wire        CPU_RESETN,      // Active-low CPU reset
    input  wire        UART_TXD_IN,     // USB-UART Nintendo Controller Bridge
    input  wire        BTNC,
    input  wire        BTNU,
    input  wire        BTNL,
    input  wire        BTNR,
    input  wire        BTND,
    // SW[0]=Reset, SW[1]=Stats, SW[2]=7Seg Mode, SW[3]=Minimap,
    // SW[4]=Hardcore, SW[5]=Sprint Toggle, SW[6]=Audio Mute, SW[15]=Cheat (Lv99/$9999)
    input  wire [15:0] SW,
    output wire [15:0] LED,
    output wire        LED16_R,
    output wire        LED16_G,
    output wire        LED16_B,
    output wire [7:0]  AN,
    output wire [6:0]  SEG,
    output wire        DP,
    (* IOB = "TRUE" *) output reg  [3:0] VGA_R  = 4'd0,
    (* IOB = "TRUE" *) output reg  [3:0] VGA_G  = 4'd0,
    (* IOB = "TRUE" *) output reg  [3:0] VGA_B  = 4'd0,
    (* IOB = "TRUE" *) output reg        VGA_HS = 1'b1,
    (* IOB = "TRUE" *) output reg        VGA_VS = 1'b1,
    output wire        AUD_PWM,
    output wire        AUD_SD
);

    wire rst = (~CPU_RESETN) | SW[0];

    // 2-FF synchronizers for SW[1..6] and SW[15]
    reg [6:1] sw_sync_0 = 6'd0, sw_sync = 6'd0;
    reg       sw15_0 = 1'b0, sw15_sync = 1'b0;
    always @(posedge CLK100MHZ) begin
        if (rst) begin
            sw_sync_0 <= 6'd0;
            sw_sync   <= 6'd0;
            sw15_0    <= 1'b0;
            sw15_sync <= 1'b0;
        end else begin
            sw_sync_0 <= SW[6:1];
            sw_sync   <= sw_sync_0;
            sw15_0    <= SW[15];
            sw15_sync <= sw15_0;
        end
    end
    wire sw1_stats    = sw_sync[1];
    wire sw2_7seg     = sw_sync[2];
    wire sw3_minimap  = sw_sync[3];
    wire sw4_hardcore = sw_sync[4];
    wire sw5_sprint   = sw_sync[5];
    wire sw6_mute     = sw_sync[6];
    wire sw15_cheat   = sw15_sync;

    // -------------------------------------------------------------------------
    // 1. Debouncers & Nintendo UART Receiver
    // -------------------------------------------------------------------------
    wire btnU_state, btnU_pulse, btnD_state, btnD_pulse;
    wire btnL_state, btnL_pulse, btnR_state, btnR_pulse;
    wire btnC_state, btnC_pulse;

    debounce #(.CLK_FREQ_HZ(100_000_000), .DEBOUNCE_MS(15)) db_u (.clk(CLK100MHZ), .rst(rst), .btn_in(BTNU), .btn_state(btnU_state), .btn_pulse(btnU_pulse));
    debounce #(.CLK_FREQ_HZ(100_000_000), .DEBOUNCE_MS(15)) db_d (.clk(CLK100MHZ), .rst(rst), .btn_in(BTND), .btn_state(btnD_state), .btn_pulse(btnD_pulse));
    debounce #(.CLK_FREQ_HZ(100_000_000), .DEBOUNCE_MS(15)) db_l (.clk(CLK100MHZ), .rst(rst), .btn_in(BTNL), .btn_state(btnL_state), .btn_pulse(btnL_pulse));
    debounce #(.CLK_FREQ_HZ(100_000_000), .DEBOUNCE_MS(15)) db_r (.clk(CLK100MHZ), .rst(rst), .btn_in(BTNR), .btn_state(btnR_state), .btn_pulse(btnR_pulse));
    debounce #(.CLK_FREQ_HZ(100_000_000), .DEBOUNCE_MS(15)) db_c (.clk(CLK100MHZ), .rst(rst), .btn_in(BTNC), .btn_state(btnC_state), .btn_pulse(btnC_pulse));

    wire joy_up, joy_down, joy_left, joy_right;
    wire joy_a, joy_b, joy_a_pulse, joy_b_pulse, joy_connected;

    uart_joy_rx #(
        .CLK_FREQ_HZ(100_000_000), .BAUD_RATE(115_200), .TIMEOUT_CLKS(50_000_000)
    ) uart_joy_inst (
        .clk(CLK100MHZ), .rst(rst), .rx(UART_TXD_IN),
        .joy_up(joy_up), .joy_down(joy_down), .joy_left(joy_left), .joy_right(joy_right),
        .joy_a(joy_a), .joy_b(joy_b), .joy_a_pulse(joy_a_pulse), .joy_b_pulse(joy_b_pulse),
        .joy_connected(joy_connected)
    );

    wire move_u       = btnU_state | joy_up;
    wire move_d       = btnD_state | joy_down;
    wire move_l       = btnL_state | joy_left;
    wire move_r       = btnR_state | joy_right;
    wire action_pulse = btnC_pulse | joy_a_pulse;
    wire cancel_pulse = joy_b_pulse;
    wire sprint_held  = joy_b | sw5_sprint;

    // -------------------------------------------------------------------------
    // 2. LFSR Pseudo-Random Number Generator
    // -------------------------------------------------------------------------
    wire [15:0] rnd_data;
    lfsr_prng prng_inst (.clk(CLK100MHZ), .rst(rst), .rnd(rnd_data));

    // -------------------------------------------------------------------------
    // 3. Core RPG Game Logic
    // -------------------------------------------------------------------------
    wire [10:0] player_x, player_y, cam_x, cam_y;
    wire        player_face_left, player_walking;
    wire        city_unlocked, in_range, can_loot, can_interact;
    wire [2:0]  near_trash_idx;
    wire [5:0]  near_trash_cd;
    wire [7:0]  trash_ready_mask;
    wire        near_shower, near_fountain, near_hospital, near_gate, near_store, near_gear_shop, near_mansion, near_office, near_company, near_work, near_mafia_gate, near_npc;
    wire [3:0]  near_npc_idx, active_npc_idx_out;
    wire [9:0]  npc_alive_mask, npc_aggro_mask;
    wire [109:0] npc_x_flat, npc_y_flat;
    wire        grace_active;
    wire [13:0] money;
    wire [7:0]  last_loot;
    wire [1:0]  player_class, diff_mode, lives, day_phase, debt_banner, victory_rank;
    wire [2:0]  super_class;
    wire        eff_hardcore;
    wire [3:0]  game_state;
    wire        mg_is_steal;
    wire [7:0]  mg_target, mg_cursor, lp_target, lp_cursor, lp_half;
    wire [8:0]  mg_timer, lp_timer;
    wire [6:0]  play_min, win_min, hp, max_hp, atk_dmg, cleanliness, stamina, level;
    wire [6:0]  mansion_cd, store_cd, company_cd;
    wire [5:0]  play_sec, win_sec, day_num, stat_pts, work_cd;
    wire        has_vip_pass, evo_info_open, b_info_open;
    wire [1:0]  stat_info_page;
    wire [3:0]  player_def, sp, stat_atk, stat_hp, stat_spd, stat_luk;
    wire [3:0]  inv_bread, inv_soap, inv_smoke, inv_energy, inv_syringe, shop_sel;
    wire [2:0]  wanted_level;
    wire [7:0]  exp, exp_next;
    wire [1:0]  stat_sel, evo_sel, lp_stage, eq_weapon, eq_armor, eq_boots;
    wire        poisoned, boss_defeated, shop_is_gear, lp_is_steal;

    wire [3:0]  b_state, b_sp, b_msg;
    wire [2:0]  b_item_sel, b_syringe_cd;
    wire [1:0]  b_menu_sel, b_hits_left, b_max_hits;
    wire [7:0]  b_target, b_cursor, b_enemy_hp, b_enemy_max_hp;
    wire [8:0]  b_timer;
    wire [6:0]  b_crit_half, b_hit_half, b_dodge_half, b_flee_half, b_player_hp, b_last_dmg, b_reward_gold;
    wire [2:0]  b_cur_enemy_id;
    wire        b_enemy_enraged, b_enemy_charging, b_enemy_stunned, b_is_ambush;
    wire        sfx_coin, sfx_hit, sfx_crit, sfx_miss, sfx_levelup, sfx_alarm;

    game_logic game_logic_inst (
        .clk(CLK100MHZ), .rst(rst),
        .move_u(move_u), .move_d(move_d), .move_l(move_l), .move_r(move_r),
        .action_pulse(action_pulse), .cancel_pulse(cancel_pulse),
        .stat_menu_sw(sw1_stats), .sprint_held(sprint_held),
        .hardcore_sw(sw4_hardcore), .cheat_sw(sw15_cheat),
        .rnd_data(rnd_data),
        .player_x(player_x), .player_y(player_y), .player_face_left(player_face_left), .player_walking(player_walking),
        .cam_x(cam_x), .cam_y(cam_y),
        .city_unlocked(city_unlocked), .in_range(in_range), .can_loot(can_loot), .can_interact(can_interact),
        .near_trash_idx(near_trash_idx), .near_trash_cd(near_trash_cd), .trash_ready_mask(trash_ready_mask),
        .near_shower(near_shower), .near_fountain(near_fountain), .near_hospital(near_hospital), .near_gate(near_gate),
        .near_store(near_store), .near_gear_shop(near_gear_shop), .near_mansion(near_mansion), .near_office(near_office),
        .near_company(near_company), .near_work(near_work), .near_mafia_gate(near_mafia_gate),
        .near_npc(near_npc), .near_npc_idx(near_npc_idx),
        .npc_alive_mask(npc_alive_mask), .npc_x_flat(npc_x_flat), .npc_y_flat(npc_y_flat),
        .npc_aggro_mask(npc_aggro_mask), .grace_active(grace_active),
        .money(money), .last_loot(last_loot), .game_state(game_state), .mg_is_steal(mg_is_steal),
        .mg_target(mg_target), .mg_cursor(mg_cursor), .mg_timer(mg_timer),
        .play_min(play_min), .play_sec(play_sec),
        .hp(hp), .max_hp(max_hp), .atk_dmg(atk_dmg), .player_def(player_def),
        .player_class(player_class), .super_class(super_class),
        .diff_mode(diff_mode), .lives(lives), .eff_hardcore(eff_hardcore),
        .cleanliness(cleanliness), .stamina(stamina), .sp(sp),
        .wanted_level(wanted_level), .day_phase(day_phase), .day_num(day_num),
        .poisoned(poisoned), .debt_banner(debt_banner),
        .mansion_cd(mansion_cd), .store_cd(store_cd), .company_cd(company_cd), .work_cd(work_cd),
        .has_vip_pass(has_vip_pass),
        .active_npc_idx_out(active_npc_idx_out),
        .boss_defeated(boss_defeated), .win_min(win_min), .win_sec(win_sec), .victory_rank(victory_rank),
        .level(level), .exp(exp), .exp_next(exp_next), .stat_pts(stat_pts),
        .stat_sel(stat_sel), .stat_info_page(stat_info_page),
        .stat_atk(stat_atk), .stat_hp(stat_hp), .stat_spd(stat_spd), .stat_luk(stat_luk),
        .inv_bread(inv_bread), .inv_soap(inv_soap), .inv_smoke(inv_smoke),
        .inv_energy(inv_energy), .inv_syringe(inv_syringe),
        .eq_weapon(eq_weapon), .eq_armor(eq_armor), .eq_boots(eq_boots),
        .shop_is_gear(shop_is_gear), .shop_sel(shop_sel), .evo_sel(evo_sel), .evo_info_open(evo_info_open),
        .lp_is_steal(lp_is_steal), .lp_stage(lp_stage), .lp_target(lp_target), .lp_cursor(lp_cursor), .lp_timer(lp_timer), .lp_half(lp_half),
        .b_state(b_state), .b_info_open(b_info_open), .b_menu_sel(b_menu_sel), .b_item_sel(b_item_sel), .b_syringe_cd(b_syringe_cd),
        .b_target(b_target), .b_cursor(b_cursor), .b_timer(b_timer),
        .b_crit_half(b_crit_half), .b_hit_half(b_hit_half), .b_dodge_half(b_dodge_half), .b_flee_half(b_flee_half),
        .b_enemy_hp(b_enemy_hp), .b_enemy_max_hp(b_enemy_max_hp), .b_cur_enemy_id(b_cur_enemy_id),
        .b_player_hp(b_player_hp), .b_sp(b_sp), .b_msg(b_msg), .b_last_dmg(b_last_dmg),
        .b_reward_gold(b_reward_gold), .b_enemy_enraged(b_enemy_enraged),
        .b_enemy_charging(b_enemy_charging), .b_enemy_stunned(b_enemy_stunned),
        .b_is_ambush(b_is_ambush), .b_hits_left(b_hits_left), .b_max_hits(b_max_hits),
        .sfx_coin(sfx_coin), .sfx_hit(sfx_hit), .sfx_crit(sfx_crit),
        .sfx_miss(sfx_miss), .sfx_levelup(sfx_levelup), .sfx_alarm(sfx_alarm)
    );

    // -------------------------------------------------------------------------
    // 4. Smart 8-Digit 7-Segment Controller
    // -------------------------------------------------------------------------
    seven_seg_controller seg7_inst (
        .clk(CLK100MHZ), .rst(rst),
        .money(money), .sw_mode(sw2_7seg), .in_battle(game_state == 4'd4),
        .play_min(play_min), .play_sec(play_sec),
        .level(level), .stat_pts(stat_pts), .enemy_hp(b_enemy_hp),
        .an(AN), .seg(SEG), .dp(DP)
    );

    // -------------------------------------------------------------------------
    // 5. VGA Controller & Scene/Overlay/Battle Renderer (Registered IOB Outputs)
    // -------------------------------------------------------------------------
    wire       video_on, p_tick, rom_tick, vga_hs_w, vga_vs_w;
    wire [9:0] pixel_x, pixel_y;
    wire [3:0] vga_r_w, vga_g_w, vga_b_w;

    // Decouple VGA sync generator from SW[0] so monitor always keeps lock during soft reset
    vga_controller vga_ctrl_inst (
        .clk(CLK100MHZ), .rst(~CPU_RESETN),
        .hsync(vga_hs_w), .vsync(vga_vs_w), .video_on(video_on), .p_tick(p_tick), .rom_tick(rom_tick),
        .pixel_x(pixel_x), .pixel_y(pixel_y)
    );

    vga_renderer vga_rend_inst (
        .clk(CLK100MHZ), .rom_tick(rom_tick),
        .video_on(video_on), .pixel_x(pixel_x), .pixel_y(pixel_y),
        .player_x(player_x), .player_y(player_y), .player_face_left(player_face_left), .player_walking(player_walking),
        .cam_x(cam_x), .cam_y(cam_y),
        .city_unlocked(city_unlocked), .in_range(in_range), .can_loot(can_loot),
        .near_trash_idx(near_trash_idx), .near_trash_cd(near_trash_cd), .trash_ready_mask(trash_ready_mask),
        .near_shower(near_shower), .near_fountain(near_fountain), .near_hospital(near_hospital), .near_gate(near_gate),
        .near_store(near_store), .near_gear_shop(near_gear_shop), .near_mansion(near_mansion), .near_office(near_office),
        .near_company(near_company), .near_work(near_work), .near_mafia_gate(near_mafia_gate),
        .near_npc(near_npc), .near_npc_idx(near_npc_idx),
        .npc_alive_mask(npc_alive_mask), .npc_x_flat(npc_x_flat), .npc_y_flat(npc_y_flat),
        .npc_aggro_mask(npc_aggro_mask), .grace_active(grace_active),
        .money(money), .last_loot(last_loot), .game_state(game_state), .mg_is_steal(mg_is_steal),
        .mg_target(mg_target), .mg_cursor(mg_cursor), .mg_timer(mg_timer),
        .hp(hp), .max_hp(max_hp), .atk_dmg(atk_dmg),
        .player_class(player_class), .super_class(super_class), .lives(lives),
        .cleanliness(cleanliness), .stamina(stamina), .sp(sp),
        .wanted_level(wanted_level), .day_phase(day_phase), .day_num(day_num),
        .poisoned(poisoned), .debt_banner(debt_banner),
        .mansion_cd(mansion_cd), .store_cd(store_cd), .company_cd(company_cd), .work_cd(work_cd),
        .has_vip_pass(has_vip_pass),
        .active_npc_idx(active_npc_idx_out),
        .win_min(win_min), .win_sec(win_sec), .victory_rank(victory_rank),
        .level(level), .exp(exp), .exp_next(exp_next), .stat_pts(stat_pts),
        .stat_sel(stat_sel), .stat_info_page(stat_info_page),
        .stat_atk(stat_atk), .stat_hp(stat_hp), .stat_spd(stat_spd), .stat_luk(stat_luk),
        .inv_bread(inv_bread), .inv_soap(inv_soap), .inv_smoke(inv_smoke),
        .inv_energy(inv_energy), .inv_syringe(inv_syringe),
        .eq_weapon(eq_weapon), .eq_armor(eq_armor), .eq_boots(eq_boots),
        .shop_is_gear(shop_is_gear), .shop_sel(shop_sel), .evo_sel(evo_sel), .evo_info_open(evo_info_open),
        .lp_is_steal(lp_is_steal), .lp_stage(lp_stage), .lp_target(lp_target), .lp_cursor(lp_cursor), .lp_timer(lp_timer), .lp_half(lp_half),
        .minimap_en(sw3_minimap), .hardcore_mode(eff_hardcore),
        .boss_defeated(boss_defeated), .anim_tick(siren_cnt[24:23]),
        .b_state(b_state), .b_info_open(b_info_open), .b_menu_sel(b_menu_sel), .b_item_sel(b_item_sel), .b_syringe_cd(b_syringe_cd),
        .b_target(b_target), .b_cursor(b_cursor), .b_timer(b_timer),
        .b_crit_half(b_crit_half), .b_hit_half(b_hit_half), .b_dodge_half(b_dodge_half), .b_flee_half(b_flee_half),
        .b_enemy_hp(b_enemy_hp), .b_enemy_max_hp(b_enemy_max_hp), .b_cur_enemy_id(b_cur_enemy_id),
        .b_player_hp(b_player_hp), .b_sp(b_sp), .b_msg(b_msg), .b_last_dmg(b_last_dmg),
        .b_reward_gold(b_reward_gold), .b_enemy_enraged(b_enemy_enraged),
        .b_enemy_charging(b_enemy_charging), .b_enemy_stunned(b_enemy_stunned),
        .b_is_ambush(b_is_ambush), .b_hits_left(b_hits_left), .b_max_hits(b_max_hits),
        .vga_r(vga_r_w), .vga_g(vga_g_w), .vga_b(vga_b_w)
    );

    always @(posedge CLK100MHZ) begin
        if (~CPU_RESETN) begin
            VGA_HS <= 1'b1;
            VGA_VS <= 1'b1;
            VGA_R  <= 4'd0;
            VGA_G  <= 4'd0;
            VGA_B  <= 4'd0;
        end else if (p_tick) begin
            VGA_HS <= vga_hs_w;
            VGA_VS <= vga_vs_w;
            VGA_R  <= video_on ? vga_r_w : 4'd0;
            VGA_G  <= video_on ? vga_g_w : 4'd0;
            VGA_B  <= video_on ? vga_b_w : 4'd0;
        end
    end

    // -------------------------------------------------------------------------
    // 6. 8-Bit Chiptune Audio Engine (AUD_PWM = A11, AUD_SD = D12)
    // -------------------------------------------------------------------------
    audio_engine audio_inst (
        .clk(CLK100MHZ), .rst(rst), .mute_sw(sw6_mute),
        .in_battle(game_state == 4'd4),
        .is_boss(b_cur_enemy_id == 3'd4),
        .aggro_active((game_state == 4'd0) && (|npc_aggro_mask)),
        .sfx_coin(sfx_coin), .sfx_hit(sfx_hit), .sfx_crit(sfx_crit),
        .sfx_miss(sfx_miss), .sfx_levelup(sfx_levelup), .sfx_alarm(sfx_alarm),
        .aud_pwm(AUD_PWM), .aud_sd(AUD_SD)
    );

    // -------------------------------------------------------------------------
    // 7. Board LEDs & RGB Police Siren Indicators (Only active while chased!)
    // -------------------------------------------------------------------------
    reg [24:0] siren_cnt = 25'd0;
    always @(posedge CLK100MHZ) begin
        if (rst) siren_cnt <= 25'd0;
        else     siren_cnt <= siren_cnt + 25'd1;
    end
    wire siren_active = (game_state == 4'd0) && (|npc_aggro_mask[7:6]);

    assign LED[1:0]  = last_loot[1:0];
    assign LED[2]    = in_range;
    assign LED[3]    = can_interact;
    assign LED[4]    = joy_connected;
    assign LED[5]    = (stat_pts > 6'd0);
    assign LED[6]    = city_unlocked;
    assign LED[7]    = (cleanliness == 7'd0) || poisoned;
    assign LED[14:8] = 7'd0;
    assign LED[15]   = sw15_cheat;

    assign LED16_R   = siren_active ? ~siren_cnt[23] : ((cleanliness == 7'd0) || poisoned);
    assign LED16_G   = siren_active ? 1'b0           : can_interact;
    assign LED16_B   = siren_active ?  siren_cnt[23] : (stat_pts > 6'd0);

endmodule
