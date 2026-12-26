//! Exhaustive in-place [`Side::reset`] preserving reusable collection capacities.

use super::enums::{EMPTY_STR_HASH, MAXST};
use super::expr::{Context, ProtectRule};
use super::state::{Side, empty_profile_arc};
use super::state_sub::StatusState;

impl Side {
    /// Resets every field to default in place while preserving heap capacities.
    pub fn reset(&mut self) {
        let Self {
            profile,
            label,
            idx,
            u,
            u_att,
            g,
            hp_max,
            qi_base,
            hp,
            qi,
            reserve_keep,
            ready,
            charges,
            fired,
            step,
            use_live_arts,
            live_arts,
            art_removed,
            art_locked,
            art_copied,
            art_half_first_cd,
            using_alt_loadout,
            max_art_slots,
            last_seen_foe_art_id,
            ground_tags,
            deferred_hp_cost,
            deferred_hp_blood,
            art_stock,
            tal_extra_fired,
            pre_swap_talisman_usages,
            tal_shields,
            next_tal_shield_uid,
            has_talisman_cleanse,
            status_seq,
            next_status_uid,
            next_status_timer_id,
            pb_armed,
            pb_ready_cd_ms,
            pb_uses_left,
            pb_ready,
            pb_windup_until,
            pb_charges_used,
            pb_blood_hp_paid,
            pb_non_fire_reasons,
            talisman_non_fire_reasons,
            basic_ready,
            comp_ready,
            down,
            fled,
            crossed,
            body_bar,
            sward,
            sward_peak,
            wshields,
            xwards,
            next_bar_id,
            next_batch_id,
            buffs,
            debuffs,
            sts,
            order,
            n_order,
            lockouts,
            lockout_mask,
            tam_ma,
            ts_spent,
            soul_ready,
            dealt,
            direct_dmg,
            trig_dmg,
            trig_count,
            decoys,
            avoided,
            spent,
            qi_spent_pulse,
            hesitate_count,
            fat,
            healed,
            ward_paid,
            last_cost,
            hp_paid,
            dry_at_ms,
            channel_until,
            channel_e,
            t_act,
            t_move,
            last_hit_t,
            last_rhythm_state,
            art_misses,
            pill_used,
            pills_left,
            pill_doubled,
            belt_pill_used,
            soul_bar_share,
            dealt_soul,
            has_non_rolled_payoff,
            held_rest_counter_idx,
            held_rest_charge,
            held_rest_active_bonus,
            life_cost_years,
            meters,
            window_on,
            window_until,
            window_next,
            window_every,
            window_spec,
            window_used,
            loss_log,
            loss_prev_hp,
            loss_prev_qi,
            has_loss_prev,
            next_cost,
            nc_idx,
            soul_charges,
            curse_charges,
            protect,
            bc,
            bc_ok,
            dc,
            dc_ok,
            eff_state,
            eff_pulse_n,
            temp_mods,
            banked,
            counters,
            counter_times,
            extra_counters,
            fire_log,
            has_cur_ev,
            cur_ev,
            last_art,
            state_idx,
            state_hash,
            state_since,
            active_states,
            n_active_states,
            active_states_mask,
            stagger_pool,
            stagger_buckets,
            in_foe_debuff_read,
            in_art_speed_deficit_read,
            in_overcap_res_read,
            delays,
            summons,
            next_summon_id,
            refusals_left,
            reflected,
            crit_meter,
            in_more,
            has_body_shield,
            layer_read_mask,
            art_soul_ready,
            mods_ver,
            live_mask_ver,
            live_mask,
            clipped,
            engine_counts,
            effect_counts,
        } = self;

        for &sid in &order[..*n_order] {
            if sid >= 0
                && let Some(st) = sts.get_mut(sid as usize)
            {
                let mut by_dtype = std::mem::take(&mut st.by_dtype);
                let mut each = std::mem::take(&mut st.each);
                let mut clock = std::mem::take(&mut st.clock);
                by_dtype.clear();
                each.clear();
                clock.clear();
                *st = StatusState::default();
                st.by_dtype = by_dtype;
                st.each = each;
                st.clock = clock;
            }
        }
        if sts.len() != MAXST {
            sts.resize_with(MAXST, StatusState::default);
        }

        *profile = empty_profile_arc();
        *label = 'A';
        *idx = 0;
        *u = 0.0;
        *u_att = 0.0;
        *g = 0.0;
        *hp_max = 0.0;
        *qi_base = 0.0;
        *hp = 0.0;
        *qi = 0.0;
        *reserve_keep = 1.0;
        ready.clear();
        charges.clear();
        fired.clear();
        step.clear();
        *use_live_arts = false;
        live_arts.clear();
        art_removed.clear();
        art_locked.clear();
        art_copied.clear();
        art_half_first_cd.clear();
        *using_alt_loadout = false;
        *max_art_slots = 0;
        last_seen_foe_art_id.clear();
        ground_tags.clear();
        *deferred_hp_cost = 0.0;
        *deferred_hp_blood = false;
        art_stock.clear();
        tal_extra_fired.clear();
        pre_swap_talisman_usages.clear();
        tal_shields.clear();
        *next_tal_shield_uid = 1;
        *has_talisman_cleanse = false;
        *status_seq = 0;
        *next_status_uid = 1;
        *next_status_timer_id = 1;
        *pb_armed = false;
        *pb_ready_cd_ms = 0;
        *pb_uses_left = 0;
        *pb_ready = -1;
        *pb_windup_until = -1;
        *pb_charges_used = 0;
        *pb_blood_hp_paid = 0.0;
        pb_non_fire_reasons.clear();
        talisman_non_fire_reasons.clear();
        *basic_ready = 0;
        comp_ready.clear();
        *down = false;
        *fled = false;
        *crossed = false;
        *body_bar = 0.0;
        *sward = 0.0;
        *sward_peak = 0.0;
        wshields.clear();
        xwards.clear();
        *next_bar_id = 1;
        *next_batch_id = 1;
        buffs.clear();
        debuffs.clear();
        order.fill(-1);
        *n_order = 0;
        lockouts.fill(-1);
        *lockout_mask = 0;
        *tam_ma = 0.0;
        *ts_spent = 0.0;
        *soul_ready = 0;
        *dealt = 0.0;
        *direct_dmg = 0.0;
        *trig_dmg = 0.0;
        *trig_count = 0;
        *decoys = 0;
        *avoided = 0;
        *spent = 0.0;
        *qi_spent_pulse = 0.0;
        *hesitate_count = 0;
        *fat = 0.0;
        *healed = 0.0;
        *ward_paid = 0.0;
        *last_cost = 0.0;
        *hp_paid = 0.0;
        *dry_at_ms = -1;
        *channel_until = -1;
        *channel_e = 0.0;
        *t_act = -1;
        *t_move = -1;
        *last_hit_t = 0;
        *last_rhythm_state = -1;
        art_misses.clear();
        *pill_used = false;
        *pills_left = 0;
        *pill_doubled = false;
        *belt_pill_used = false;
        *soul_bar_share = 1.0;
        *dealt_soul = false;
        *has_non_rolled_payoff = false;
        *held_rest_counter_idx = -1;
        *held_rest_charge = 0.0;
        *held_rest_active_bonus = 0.0;
        *life_cost_years = 0.0;
        meters.clear();
        *window_on = false;
        *window_until = 0;
        *window_next = 0;
        *window_every = 0;
        window_spec.hits.clear();
        window_spec.seconds = 0.0;
        window_spec.every = 0.0;
        window_spec.spend_hash = 0;
        window_spec.spend_counter_idx = -1;
        *window_used = false;
        loss_log.clear();
        *loss_prev_hp = 0.0;
        *loss_prev_qi = 0.0;
        *has_loss_prev = false;
        next_cost.clear();
        *nc_idx = -1;
        soul_charges.clear();
        curse_charges.clear();
        protect.fill(ProtectRule::default());
        bc.fill(0.0);
        *bc_ok = false;
        dc.fill(0.0);
        *dc_ok = false;
        eff_state.clear();
        eff_pulse_n.clear();
        temp_mods.clear();
        banked.clear();
        counters.clear();
        counter_times.clear();
        extra_counters.clear();
        fire_log.clear();
        *has_cur_ev = false;
        *cur_ev = Context::default();
        *last_art = -1;
        *state_idx = -1;
        *state_hash = EMPTY_STR_HASH;
        *state_since = 0;
        active_states.fill(-1);
        *n_active_states = 0;
        *active_states_mask = 0;
        *stagger_pool = 0.0;
        stagger_buckets.fill(0.0);
        *in_foe_debuff_read = false;
        *in_art_speed_deficit_read = false;
        *in_overcap_res_read = false;
        delays.clear();
        summons.clear();
        *next_summon_id = 1;
        *refusals_left = 1;
        *reflected = false;
        *crit_meter = 0;
        *in_more = false;
        *has_body_shield = false;
        *layer_read_mask = 0;
        art_soul_ready.clear();
        *mods_ver = 0;
        *live_mask_ver = -1;
        *live_mask = [0, 0];
        clipped.clear();
        engine_counts.clear();
        effect_counts.clear();
    }
}
