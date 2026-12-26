//! Configuration struct for relationship ties matching `assets/data/npc_relationships.json`.

use sim_data::{DataVal, GameData};

/// Configuration matching `assets/data/npc_relationships.json`.
#[derive(Debug, Clone)]
pub struct TiesConfig {
    pub pin_kin: f64,
    pub pin_su_do: f64,
    pub pin_ket_nghia: f64,
    pub pin_dao_lu: f64,
    pub pin_companion: f64,
    pub feud_weight: f64,
    pub soft_friend: f64,
    pub soft_rival: f64,
    pub soft_enmity: f64,
    pub debt_debtor: f64,
    pub debt_creditor: f64,
    pub rate_friend: i64,
    pub rate_rival: i64,
    pub rate_enmity: i64,
    pub rate_debt: i64,
    pub cap_ordinary: usize,
    pub cap_notable: usize,
    pub soft_reserve_ordinary: usize,
    pub soft_reserve_notable: usize,
    pub met_notable_max: usize,
    pub feud_threshold: i64,
    pub inherit_feud_max: usize,
    pub inherit_enmity: i64,
    pub inherit_debt: f64,
    pub mourner_max: usize,
    pub master_cult_pct: f64,
    pub daolu_cult_pct: f64,
    pub hook_slice_k: usize,
    pub rival_gap: f64,
    pub rival_power_ratio: f64,
    pub delta_betrayal_enmity: i64,
    pub delta_repay_friend: i64,
    pub delta_close_fight_rival: i64,
}

impl Default for TiesConfig {
    fn default() -> Self {
        Self {
            pin_kin: 30.0,
            pin_su_do: 30.0,
            pin_ket_nghia: 40.0,
            pin_dao_lu: 50.0,
            pin_companion: 20.0,
            feud_weight: -60.0,
            soft_friend: 25.0,
            soft_rival: -10.0,
            soft_enmity: -50.0,
            debt_debtor: 30.0,
            debt_creditor: 10.0,
            rate_friend: 100,
            rate_rival: 100,
            rate_enmity: 50,
            rate_debt: 25,
            cap_ordinary: 6,
            cap_notable: 16,
            soft_reserve_ordinary: 2,
            soft_reserve_notable: 4,
            met_notable_max: 500,
            feud_threshold: 90,
            inherit_feud_max: 3,
            inherit_enmity: 50,
            inherit_debt: 0.5,
            mourner_max: 5,
            master_cult_pct: 5.0,
            daolu_cult_pct: 8.0,
            hook_slice_k: 32,
            rival_gap: 100.0,
            rival_power_ratio: 0.85,
            delta_betrayal_enmity: 70,
            delta_repay_friend: 30,
            delta_close_fight_rival: 30,
        }
    }
}

impl TiesConfig {
    /// Hydrates [`TiesConfig`] from `gd.npc_relationships.config` (`RC6-03-P3-12`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        let c = &gd.npc_relationships.config;
        if c.is_empty() {
            return cfg;
        }
        let f = |k: &str, d: f64| c.get(k).and_then(DataVal::as_f64).unwrap_or(d);
        let i = |k: &str, d: i64| c.get(k).and_then(DataVal::as_i64).unwrap_or(d);
        let sub_f = |sec: &str, k: &str, d: f64| {
            c.get(sec)
                .and_then(|s| s.get(k))
                .and_then(DataVal::as_f64)
                .unwrap_or(d)
        };
        let sub_i = |sec: &str, k: &str, d: i64| {
            c.get(sec)
                .and_then(|s| s.get(k))
                .and_then(DataVal::as_i64)
                .unwrap_or(d)
        };
        cfg.pin_kin = sub_f("pin", "kin", cfg.pin_kin);
        cfg.pin_su_do = sub_f("pin", "su_do", cfg.pin_su_do);
        cfg.pin_ket_nghia = sub_f("pin", "ket_nghia", cfg.pin_ket_nghia);
        cfg.pin_dao_lu = sub_f("pin", "dao_lu", cfg.pin_dao_lu);
        cfg.pin_companion = sub_f("pin", "companion", cfg.pin_companion);
        cfg.feud_weight = f("feud", cfg.feud_weight);
        cfg.soft_friend = sub_f("soft", "friend", cfg.soft_friend);
        cfg.soft_rival = sub_f("soft", "rival", cfg.soft_rival);
        cfg.soft_enmity = sub_f("soft", "enmity", cfg.soft_enmity);
        cfg.debt_debtor = sub_f("debt", "debtor", cfg.debt_debtor);
        cfg.debt_creditor = sub_f("debt", "creditor", cfg.debt_creditor);
        cfg.rate_friend = sub_i("rate", "friend", cfg.rate_friend).max(1);
        cfg.rate_rival = sub_i("rate", "rival", cfg.rate_rival).max(1);
        cfg.rate_enmity = sub_i("rate", "enmity", cfg.rate_enmity).max(1);
        cfg.rate_debt = sub_i("rate", "debt", cfg.rate_debt).max(1);
        cfg.cap_ordinary = i("cap_ordinary", cfg.cap_ordinary as i64).max(1) as usize;
        cfg.cap_notable = i("cap_notable", cfg.cap_notable as i64).max(1) as usize;
        cfg.soft_reserve_ordinary =
            (sub_i("soft_reserve", "ordinary", cfg.soft_reserve_ordinary as i64).max(0) as usize)
                .min(cfg.cap_ordinary);
        cfg.soft_reserve_notable =
            (sub_i("soft_reserve", "notable", cfg.soft_reserve_notable as i64).max(0) as usize)
                .min(cfg.cap_notable);
        cfg.met_notable_max = i("met_notable_max", cfg.met_notable_max as i64).max(0) as usize;
        cfg.feud_threshold = i("feud_threshold", cfg.feud_threshold);
        cfg.inherit_feud_max = i("inherit_feud_max", cfg.inherit_feud_max as i64).max(0) as usize;
        cfg.inherit_enmity = i("inherit_enmity", cfg.inherit_enmity);
        cfg.inherit_debt = f("inherit_debt", cfg.inherit_debt);
        cfg.mourner_max = i("mourner_max", cfg.mourner_max as i64).max(0) as usize;
        cfg.master_cult_pct = f("master_cult_pct", cfg.master_cult_pct);
        cfg.daolu_cult_pct = f("daolu_cult_pct", cfg.daolu_cult_pct);
        cfg.hook_slice_k = i("hook_slice_k", cfg.hook_slice_k as i64).max(1) as usize;
        cfg.rival_gap = f("rival_gap", cfg.rival_gap);
        cfg.rival_power_ratio = f("rival_power_ratio", cfg.rival_power_ratio);
        cfg.delta_betrayal_enmity = sub_i("delta", "betrayal_enmity", cfg.delta_betrayal_enmity);
        cfg.delta_repay_friend = sub_i("delta", "repay_friend", cfg.delta_repay_friend);
        cfg.delta_close_fight_rival =
            sub_i("delta", "close_fight_rival", cfg.delta_close_fight_rival);
        cfg
    }

    /// Returns the fade rate (in hundredths per season) for `rate_key`.
    #[must_use]
    pub fn fade_rate(&self, rate_key: &str) -> i64 {
        match rate_key {
            "friend" => self.rate_friend,
            "rival" => self.rate_rival,
            "enmity" => self.rate_enmity,
            "debt" => self.rate_debt,
            _ => 100,
        }
    }

    pub(super) fn pin_weight(&self, kind: &str) -> f64 {
        match kind {
            "kin" => self.pin_kin,
            "su_do" => self.pin_su_do,
            "ket_nghia" => self.pin_ket_nghia,
            "dao_lu" => self.pin_dao_lu,
            "companion" => self.pin_companion,
            _ => 0.0,
        }
    }

    pub(super) fn soft_weight(&self, kind: &str) -> f64 {
        match kind {
            "friend" => self.soft_friend,
            "rival" => self.soft_rival,
            "enmity" => self.soft_enmity,
            _ => 0.0,
        }
    }
}
