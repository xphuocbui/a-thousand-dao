//! Pure spiritual root (`LinhCan`) affinity, purity, variant lines, and Dao Do area-scale rules.

use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

/// Dao Do area scaling kinds matching `dao_do_tree.gd`.
pub const AREA_EXACT: u8 = 0;
/// Dao Do area tied to one base element.
pub const AREA_ELEMENT: u8 = 1;
/// Dao Do area tied to one variant element.
pub const AREA_VARIANT: u8 = 2;
/// Dao Do border area averaging two elements.
pub const AREA_BORDER: u8 = 3;
/// Dao Do primordial chaos area.
pub const AREA_CHAOS: u8 = 4;

/// Default five-element generating cycle used when `GameData::empty()` has no cycle loaded.
pub const DEFAULT_ELEMENT_CYCLE: &[&str] = &["moc", "hoa", "tho", "kim", "thuy"];

/// A single generating pair along the five-element cycle (`from -> to`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GeneratingPair {
    /// Generating element ID.
    pub from: String,
    /// Generated element ID.
    pub to: String,
}

/// One stat modifier line derived from an owned variant root.
#[derive(Debug, Clone, PartialEq)]
pub struct VariantStatLine {
    /// Variant ID producing this line.
    pub variant_id: String,
    /// Stat key slug.
    pub stat: String,
    /// Quantized modifier value (floored to 0.1 on hundredths).
    pub value: f64,
}

/// Pure spiritual root state extracted from a [`PersonRecord`] or built directly in tests.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct LinhCan {
    /// Owned base element purities (`kim`, `moc`, `thuy`, `hoa`, `tho`).
    pub elements: OrdMap<String, f64>,
    /// Owned variant root purities (`phong`, `huyet`, `loi`, `bang`, `hon_don`, ...).
    pub variants: OrdMap<String, f64>,
    /// Purity bonuses granted by Dao Do roads (owned or unowned).
    pub road: OrdMap<String, f64>,
    /// Variant IDs already rolled.
    pub rolled: Vec<String>,
    /// Variant IDs declined during Self-made birth.
    pub declined: Vec<String>,
}

impl LinhCan {
    /// Creates an empty [`LinhCan`].
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Parses a [`LinhCan`] from [`PersonRecord::linh_can`] without mutating the record.
    #[must_use]
    pub fn from_person(person: &PersonRecord) -> Self {
        match &person.linh_can {
            Some(raw) => Self::from_dataval(&DataVal::from_json(raw)),
            None => Self::default(),
        }
    }

    /// Parses a [`LinhCan`] from a [`DataVal`] map.
    #[must_use]
    pub fn from_dataval(val: &DataVal) -> Self {
        let mut lc = Self::default();
        if let Some(els) = val.get("elements").and_then(DataVal::as_map) {
            for (k, v) in els.iter() {
                if let Some(p) = v.as_f64() {
                    lc.elements.insert(k.clone(), p);
                }
            }
        }
        if let Some(vars) = val.get("variants").and_then(DataVal::as_map) {
            for (k, v) in vars.iter() {
                if let Some(p) = v.as_f64() {
                    lc.variants.insert(k.clone(), p);
                }
            }
        }
        if let Some(roads) = val.get("road").and_then(DataVal::as_map) {
            for (k, v) in roads.iter() {
                if let Some(p) = v.as_f64() {
                    lc.road.insert(k.clone(), p);
                }
            }
        }
        if let Some(rolled) = val.get("rolled").and_then(DataVal::as_list) {
            for item in rolled {
                if let Some(s) = item.as_str() {
                    lc.rolled.push(s.to_owned());
                }
            }
        }
        if let Some(declined) = val.get("declined").and_then(DataVal::as_list) {
            for item in declined {
                if let Some(s) = item.as_str() {
                    lc.declined.push(s.to_owned());
                }
            }
        }
        lc
    }

    /// Effective purity of a base element or variant (owned purity plus road purity).
    #[must_use]
    pub fn purity(&self, id: &str) -> f64 {
        let key = id.to_owned();
        let r = self.road.get(&key).copied().unwrap_or(0.0);
        if let Some(base) = self.elements.get(&key) {
            *base + r
        } else {
            self.variants.get(&key).copied().unwrap_or(0.0) + r
        }
    }

    /// Returns `true` if `id` is owned as a base element or variant root.
    #[must_use]
    pub fn has(&self, id: &str) -> bool {
        let key = id.to_owned();
        self.elements.contains_key(&key) || self.variants.contains_key(&key)
    }

    /// Number of owned base elements.
    #[must_use]
    pub fn base_count(&self) -> usize {
        self.elements.len()
    }

    /// Number of owned innate variants (`origin == "innate"`).
    #[must_use]
    pub fn innate_count(&self, gd: &GameData) -> usize {
        let mut count = 0usize;
        for id in self.variants.keys() {
            if variant_origin(gd, id) == Some("innate") {
                count += 1;
            }
        }
        count
    }

    /// Effective root count (`n_eff`), capped by `linh_can.n_cap` (default `5`).
    #[must_use]
    pub fn n_eff(&self, gd: &GameData) -> usize {
        let cap = linh_can_cfg_f64(gd, "n_cap", 5.0).max(1.0) as usize;
        (self.base_count() + self.innate_count(gd)).min(cap)
    }

    /// Highest-purity owned base element (ties broken in insertion order).
    #[must_use]
    pub fn strongest_element(&self) -> Option<&str> {
        let mut best: Option<(&str, f64)> = None;
        for (el, _) in self.elements.iter() {
            let p = self.purity(el);
            match best {
                None => best = Some((el.as_str(), p)),
                Some((_, bp)) if p > bp => best = Some((el.as_str(), p)),
                _ => {}
            }
        }
        best.map(|(el, _)| el)
    }

    /// Average effective purity across the supplied IDs (`0.0` when empty or any ID is unowned).
    #[must_use]
    pub fn average_purity(&self, ids: &[String]) -> f64 {
        if ids.is_empty() {
            return 0.0;
        }
        let mut sum = 0.0;
        for id in ids {
            if !self.has(id) {
                return 0.0;
            }
            sum += self.purity(id);
        }
        sum / (ids.len() as f64)
    }

    /// Returns `true` if a derived variant's required base elements are all owned
    /// (`false` for innate or unknown variants; matches `linh_can.gd:261-269`).
    #[must_use]
    pub fn requirement_met(&self, gd: &GameData, variant_id: &str) -> bool {
        let Some(vdef) = variant_def(gd, variant_id) else {
            return false;
        };
        if vdef.get("origin").and_then(DataVal::as_str) == Some("innate") {
            return false;
        }
        for e in variant_requires(gd, variant_id) {
            if !self.elements.contains_key(&e) {
                return false;
            }
        }
        true
    }

    /// Formulas D1: probability that `variant_id` forms at current purities (`linh_can.gd:273-286`).
    #[must_use]
    pub fn variant_chance(&self, gd: &GameData, variant_id: &str) -> f64 {
        let Some(vdef) = variant_def(gd, variant_id) else {
            return 0.0;
        };
        let origin = vdef.get("origin").and_then(DataVal::as_str).unwrap_or("");
        if origin == "innate" {
            return gd
                .character_attributes
                .sections
                .get("linh_can")
                .and_then(|lc| lc.get("innate_chance"))
                .and_then(|ic| ic.get(variant_id))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
        }
        let req = variant_requires(gd, variant_id);
        let factor = if origin == "convergence" {
            if req.len() > 2 {
                linh_can_cfg_f64(gd, "chaos_factor", 5.0)
            } else {
                linh_can_cfg_f64(gd, "convergence_factor", 0.6)
            }
        } else {
            linh_can_cfg_f64(gd, "transmutation_factor", 0.12)
        };
        let mut chance = factor;
        for e in &req {
            chance *= self.purity(e) / 100.0;
        }
        chance.min(1.0)
    }

    /// Formulas D2: derived variant purity from current base element purities, roads included
    /// (`linh_can.gd:291-303`).
    #[must_use]
    pub fn derived_purity(&self, gd: &GameData, variant_id: &str) -> f64 {
        let has_vp = gd
            .character_attributes
            .sections
            .get("linh_can")
            .and_then(|lc| lc.get("variant_parents"))
            .and_then(DataVal::as_map)
            .is_some_and(|vp| vp.contains_key(variant_id));
        if has_vp {
            return parent_purity(self, gd, variant_id).max(1.0);
        }
        let req = variant_requires(gd, variant_id);
        if req.is_empty() {
            return 0.0;
        }
        let mut product = 1.0_f64;
        for e in &req {
            product *= self.purity(e);
        }
        let mean = if product <= 0.0 {
            0.0
        } else {
            gmath::pow(product, 1.0 / (req.len() as f64))
        };
        let factor = linh_can_cfg_f64(gd, "variant_purity_factor", 0.8);
        gmath::roundf(factor * mean).max(1.0)
    }

    /// Recomputes every owned derived variant after element or road purity changes, and raises
    /// innate variants to `max(current, parent_purity)` (`linh_can.gd:351-356`).
    pub fn recompute_derived(&mut self, gd: &GameData) {
        let ids: Vec<String> = self.variants.keys().cloned().collect();
        for id in ids {
            if variant_origin(gd, &id) != Some("innate") {
                let dp = self.derived_purity(gd, &id);
                self.variants.insert(id, dp);
            } else {
                let cur = self.variants.get(&id).copied().unwrap_or(0.0);
                let pp = parent_purity(self, gd, &id);
                self.variants.insert(id, cur.max(pp));
            }
        }
    }

    /// Capability #24 Mutation Awakening (`IC-W15-M1-C02B`, `linh_can.gd:336-346`):
    /// rolls once for every derived variant that is not owned, not declined, and whose base
    /// element requirements are met, in catalogue order. Returns newly formed variant IDs.
    pub fn awakening_pass(&mut self, gd: &GameData, rng: &mut GodotPcg32) -> Vec<String> {
        let mut formed = Vec::new();
        for vdef in &gd.character_elements.variants {
            let Some(id) = vdef.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            if self.variants.contains_key(id)
                || self.declined.iter().any(|d| d == id)
                || !self.requirement_met(gd, id)
            {
                continue;
            }
            if !self.rolled.iter().any(|r| r == id) {
                self.rolled.push(id.to_owned());
            }
            if f64::from(rng.randf()) < self.variant_chance(gd, id) {
                let dp = self.derived_purity(gd, id);
                self.variants.insert(id.to_owned(), dp);
                formed.push(id.to_owned());
            }
        }
        formed
    }

    /// Serializes this [`LinhCan`] into the canonical [`DataVal`] map shape (`linh_can.gd:502-510`).
    #[must_use]
    pub fn to_dataval(&self) -> DataVal {
        let f64_map = |src: &OrdMap<String, f64>| {
            let mut m = OrdMap::with_capacity(src.len());
            for (k, &v) in src.iter() {
                let clean = if v.is_finite() { v } else { 0.0 };
                m.insert(k.clone(), DataVal::Float(clean));
            }
            DataVal::Map(Box::new(m))
        };
        let str_list =
            |src: &[String]| DataVal::List(src.iter().cloned().map(DataVal::Str).collect());
        let mut root = OrdMap::with_capacity(5);
        root.insert("elements".to_owned(), f64_map(&self.elements));
        root.insert("variants".to_owned(), f64_map(&self.variants));
        root.insert("road".to_owned(), f64_map(&self.road));
        root.insert("rolled".to_owned(), str_list(&self.rolled));
        root.insert("declined".to_owned(), str_list(&self.declined));
        DataVal::Map(Box::new(root))
    }

    /// Serializes this [`LinhCan`] into a deterministic JSON object string matching `to_dict()`.
    #[must_use]
    pub fn to_json_string(&self) -> String {
        let mut out = String::from("{");
        out.push_str("\"elements\":");
        write_f64_map_json(&mut out, &self.elements);
        out.push_str(",\"variants\":");
        write_f64_map_json(&mut out, &self.variants);
        out.push_str(",\"road\":");
        write_f64_map_json(&mut out, &self.road);
        out.push_str(",\"rolled\":");
        write_str_list_json(&mut out, &self.rolled);
        out.push_str(",\"declined\":");
        write_str_list_json(&mut out, &self.declined);
        out.push('}');
        out
    }

    /// Writes this [`LinhCan`] back onto [`PersonRecord::linh_can`] (`IC-W15-M1-C02B`).
    pub fn write_to_person(&self, person: &mut PersonRecord) {
        let raw = self.to_json_string();
        if let Ok(val) = sim_data::parse_json_strict(raw.as_bytes(), "linh_can") {
            person.linh_can = Some(val);
        }
    }
}

/// Active element generating cycle from `GameData`, falling back to [`DEFAULT_ELEMENT_CYCLE`].
#[must_use]
pub fn element_cycle(gd: &GameData) -> Vec<&str> {
    if gd.character_elements.cycle.is_empty() {
        DEFAULT_ELEMENT_CYCLE.to_vec()
    } else {
        gd.character_elements
            .cycle
            .iter()
            .map(String::as_str)
            .collect()
    }
}

/// Owned generating pairs along the element cycle in cycle order.
#[must_use]
pub fn generating_pairs(lc: &LinhCan, gd: &GameData) -> Vec<GeneratingPair> {
    let cycle = element_cycle(gd);
    let len = cycle.len();
    if len < 2 {
        return Vec::new();
    }
    let mut out = Vec::new();
    for i in 0..len {
        let a = cycle[i];
        let b = cycle[(i + 1) % len];
        if lc.elements.contains_key(a) && lc.elements.contains_key(b) {
            out.push(GeneratingPair {
                from: a.to_owned(),
                to: b.to_owned(),
            });
        }
    }
    out
}

/// Convenience free function for effective purity of `id`.
#[must_use]
pub fn purity(lc: &LinhCan, id: &str) -> f64 {
    lc.purity(id)
}

/// Owned base element with the lowest purity (ties broken in cycle order).
#[must_use]
pub fn weakest_element(lc: &LinhCan, gd: &GameData) -> Option<String> {
    let mut best: Option<(String, f64)> = None;
    for el in element_cycle(gd) {
        if lc.elements.contains_key(el) {
            let p = lc.purity(el);
            match &best {
                None => best = Some((el.to_owned(), p)),
                Some((_, bp)) if p < *bp => best = Some((el.to_owned(), p)),
                _ => {}
            }
        }
    }
    best.map(|(el, _)| el)
}

/// Variant parent purity (`variant_parents`, roads included): exact parent purity for
/// one parent (e.g., Ice = Water) or rounded geometric mean across multiple parents.
#[must_use]
pub fn parent_purity(lc: &LinhCan, gd: &GameData, variant_id: &str) -> f64 {
    let parents = variant_parents(gd, variant_id);
    if parents.is_empty() {
        return 0.0;
    }
    if parents.len() == 1 {
        return lc.purity(&parents[0]);
    }
    let mut product = 1.0_f64;
    for p in &parents {
        product *= lc.purity(p);
    }
    if product <= 0.0 {
        return 0.0;
    }
    gmath::roundf(gmath::pow(product, 1.0 / (parents.len() as f64)))
}

/// Stat lines of one owned variant root at its current purity (Formulas E).
/// Floors to 0.1 on hundredths so `0.30 * 51 = 15.3`.
#[must_use]
pub fn variant_lines(lc: &LinhCan, gd: &GameData, variant_id: &str) -> Vec<VariantStatLine> {
    let key = variant_id.to_owned();
    if !lc.variants.contains_key(&key) {
        return Vec::new();
    }
    let p = lc.purity(variant_id);
    let mut out = Vec::new();
    if let Some(effects) = gd.character_elements.variant_effects.get(&key) {
        for fx in effects {
            let Some(stat) = fx.get("stat").and_then(DataVal::as_str) else {
                continue;
            };
            let per_purity = fx
                .get("per_purity")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let hundredths = gmath::roundf(per_purity * 100.0);
            let value = gmath::floor(hundredths * p / 10.0 + 1e-6) / 10.0;
            out.push(VariantStatLine {
                variant_id: key.clone(),
                stat: stat.to_owned(),
                value,
            });
        }
    }
    out
}

/// Returns all owned variant stat lines in authored `character_elements.variants` order.
#[must_use]
pub fn all_variant_lines(lc: &LinhCan, gd: &GameData) -> Vec<(String, VariantStatLine)> {
    if lc.variants.is_empty() {
        return Vec::new();
    }
    let mut out = Vec::new();
    for vdef in &gd.character_elements.variants {
        let Some(id) = vdef.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        if lc.variants.contains_key(id) {
            let name = vdef.get("name").and_then(DataVal::as_str).unwrap_or(id);
            for line in variant_lines(lc, gd, id) {
                out.push((name.to_owned(), line));
            }
        }
    }
    out
}

/// Dao Do v5 node area scale (`AREA_EXACT`, `AREA_ELEMENT`, `AREA_VARIANT`, `AREA_BORDER`, `AREA_CHAOS`).
///
/// Mirrors `dao_do_tree.gd` lines 446-521:
/// - `AREA_EXACT` => `1.0`
/// - `AREA_ELEMENT` => owned/variant-parent purity adds `base_owned + best / 100.0`, else
///   `base_absent + road_purity / 100.0` (capped/scaled per `character_elements.element_effects`).
/// - `AREA_BORDER` => mean of two element scales.
/// - `AREA_CHAOS` => `hon_don` purity if owned, else `weakest_element` purity if `chaos_gate_open`,
///   else `base_absent`.
#[must_use]
pub fn area_scales(
    lc: &LinhCan,
    gd: &GameData,
    area_kind: u8,
    elements: &[&str],
    chaos_gate_open: bool,
) -> f64 {
    let base_owned = gd
        .character_elements
        .element_effects
        .get("tree_scale_base")
        .copied()
        .unwrap_or(0.5);
    let base_absent = gd
        .character_elements
        .element_effects
        .get("absent_element_tree_scale")
        .copied()
        .unwrap_or(0.25);

    match area_kind {
        AREA_EXACT => 1.0,
        AREA_ELEMENT => elements.first().map_or(1.0, |el| {
            element_area_scale(lc, gd, el, base_owned, base_absent)
        }),
        AREA_VARIANT => elements.first().map_or(1.0, |el| {
            let base = if lc.variants.contains_key(*el) {
                base_owned
            } else {
                base_absent
            };
            base + lc.purity(el) / 100.0
        }),
        AREA_BORDER => {
            if elements.len() < 2 {
                return elements.first().map_or(1.0, |el| {
                    element_area_scale(lc, gd, el, base_owned, base_absent)
                });
            }
            let s0 = element_area_scale(lc, gd, elements[0], base_owned, base_absent);
            let s1 = element_area_scale(lc, gd, elements[1], base_owned, base_absent);
            0.5 * (s0 + s1)
        }
        AREA_CHAOS => {
            if lc.variants.contains_key("hon_don") {
                base_owned + lc.purity("hon_don") / 100.0
            } else if chaos_gate_open {
                let p = weakest_element(lc, gd).map_or(0.0, |el| lc.purity(&el));
                base_owned + p / 100.0
            } else {
                // A closed gate still pays the road purity (v1 `dao_do_tree.gd:521-528`).
                base_absent + lc.purity("hon_don") / 100.0
            }
        }
        _ => 1.0,
    }
}

fn element_area_scale(
    lc: &LinhCan,
    gd: &GameData,
    el: &str,
    base_owned: f64,
    base_absent: f64,
) -> f64 {
    let el_key = el.to_owned();
    let is_variant = gd
        .character_elements
        .variants
        .iter()
        .any(|v| v.get("id").and_then(DataVal::as_str) == Some(el));
    if is_variant {
        let owned = lc.variants.contains_key(&el_key);
        let base = if owned { base_owned } else { base_absent };
        return base + lc.purity(el) / 100.0;
    }
    let mut owned = lc.elements.contains_key(&el_key);
    let mut best = lc.purity(el);
    for vdef in &gd.character_elements.variants {
        if let Some(vid) = vdef.get("id").and_then(DataVal::as_str)
            && lc.variants.contains_key(vid)
            && variant_parents(gd, vid).iter().any(|p| p == el)
        {
            owned = true;
            best = best.max(lc.purity(vid));
        }
    }
    let base = if owned { base_owned } else { base_absent };
    base + best / 100.0
}

/// Returns `linh_can.pair_bonus_pct` from `character_attributes.json` (default `0.0` if absent).
#[must_use]
pub fn pair_bonus_pct(gd: &GameData) -> f64 {
    linh_can_cfg_f64(gd, "pair_bonus_pct", 0.0)
}

/// Display name for a base element (`character_elements.elements[id].name`).
#[must_use]
pub fn element_name<'a>(gd: &'a GameData, id: &'a str) -> &'a str {
    gd.character_elements
        .elements
        .get(id)
        .and_then(|v| v.get("name"))
        .and_then(DataVal::as_str)
        .unwrap_or(id)
}

/// Variant parent list from `character_attributes.linh_can.variant_parents`.
#[must_use]
pub fn variant_parents(gd: &GameData, variant_id: &str) -> Vec<String> {
    gd.character_attributes
        .sections
        .get("linh_can")
        .and_then(|lc| lc.get("variant_parents"))
        .and_then(|vp| vp.get(variant_id))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn variant_def<'a>(gd: &'a GameData, variant_id: &str) -> Option<&'a DataVal> {
    gd.character_elements
        .variants
        .iter()
        .find(|v| v.get("id").and_then(DataVal::as_str) == Some(variant_id))
}

fn variant_requires(gd: &GameData, variant_id: &str) -> Vec<String> {
    variant_def(gd, variant_id)
        .and_then(|v| v.get("requires"))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn variant_origin<'a>(gd: &'a GameData, variant_id: &str) -> Option<&'a str> {
    variant_def(gd, variant_id).and_then(|v| v.get("origin").and_then(DataVal::as_str))
}

fn push_json_str(out: &mut String, s: &str) {
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                use std::fmt::Write;
                let _ = write!(out, "\\u{:04x}", c as u32);
            }
            c => out.push(c),
        }
    }
    out.push('"');
}

fn write_f64_map_json(out: &mut String, map: &OrdMap<String, f64>) {
    use std::fmt::Write;
    out.push('{');
    for (idx, (k, &v)) in map.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        push_json_str(out, k);
        out.push(':');
        let clean = if v.is_finite() && v != 0.0 { v } else { 0.0 };
        let _ = write!(out, "{clean}");
    }
    out.push('}');
}

fn write_str_list_json(out: &mut String, list: &[String]) {
    out.push('[');
    for (idx, item) in list.iter().enumerate() {
        if idx > 0 {
            out.push(',');
        }
        push_json_str(out, item);
    }
    out.push(']');
}

fn linh_can_cfg_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.character_attributes
        .sections
        .get("linh_can")
        .and_then(|lc| lc.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}
