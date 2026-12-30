//! 1-pass pre-indexed lookup sets for [`super::lifecycle_codex`] eliminating `O(N*M)` quadratic
//! scans across `db.people`, `db.items`, `db.events`, `player`, and `session.knowledge` (`T-147`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::CodexEntryDto;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use crate::codex_discovery::codex_book_entry_level;
use crate::views::{Lang, item_template_id, zh_name};

/// Pre-indexed borrowed lookup sets built in a single pass per `CodexState` request.
pub(super) struct CodexLookupSets<'a> {
    pub(super) known_recipes: BTreeSet<&'a str>,
    pub(super) known_diagrams: BTreeSet<&'a str>,
    pub(super) known_talismans: BTreeSet<&'a str>,
    pub(super) known_blueprints: BTreeSet<&'a str>,
    pub(super) known_formations: BTreeSet<&'a str>,
    pub(super) known_tech_ids: BTreeSet<&'a str>,
    pub(super) known_tech_names: BTreeSet<&'a str>,
    pub(super) owned_bases: BTreeSet<&'a str>,
    pub(super) owned_named: BTreeSet<&'a str>,
    pub(super) owned_templates: BTreeSet<&'a str>,
    pub(super) owned_herbs: BTreeSet<&'a str>,
    pub(super) owned_beast_cast_keys: BTreeSet<&'a str>,
    pub(super) owned_beast_species: BTreeSet<&'a str>,
    pub(super) owned_beast_families: BTreeSet<&'a str>,
    pub(super) owned_insect_species: BTreeSet<&'a str>,
    pub(super) met_cast_keys: BTreeSet<&'a str>,
    pub(super) found_secrets: BTreeSet<&'a str>,
    pub(super) clue_secrets: BTreeSet<&'a str>,
    pub(super) uncovered_history: BTreeSet<&'a str>,
    pub(super) legacy_known: BTreeSet<&'a str>,
    pub(super) legacy_seen: BTreeSet<&'a str>,
}

fn collect_json_keys<'a>(val: Option<&'a Value>, dst: &mut BTreeSet<&'a str>) {
    let Some(v) = val else {
        return;
    };
    match v {
        Value::Object(map) => {
            for (k, mv) in map {
                if mv != &Value::Bool(false) {
                    dst.insert(k.as_str());
                }
            }
        }
        Value::Array(arr) => {
            for el in arr {
                if let Some(s) = el.as_str() {
                    dst.insert(s);
                }
            }
        }
        _ => {}
    }
}

impl<'a> CodexLookupSets<'a> {
    pub(super) fn build(
        session: &'a SessionState,
        db: &'a WorldDb,
        player: Option<&'a PersonRecord>,
    ) -> Self {
        let mut s = Self {
            known_recipes: BTreeSet::new(),
            known_diagrams: BTreeSet::new(),
            known_talismans: BTreeSet::new(),
            known_blueprints: BTreeSet::new(),
            known_formations: BTreeSet::new(),
            known_tech_ids: BTreeSet::new(),
            known_tech_names: BTreeSet::new(),
            owned_bases: BTreeSet::new(),
            owned_named: BTreeSet::new(),
            owned_templates: BTreeSet::new(),
            owned_herbs: BTreeSet::new(),
            owned_beast_cast_keys: BTreeSet::new(),
            owned_beast_species: BTreeSet::new(),
            owned_beast_families: BTreeSet::new(),
            owned_insect_species: BTreeSet::new(),
            met_cast_keys: BTreeSet::new(),
            found_secrets: BTreeSet::new(),
            clue_secrets: BTreeSet::new(),
            uncovered_history: BTreeSet::new(),
            legacy_known: BTreeSet::new(),
            legacy_seen: BTreeSet::new(),
        };

        collect_json_keys(session.knowledge.get("known"), &mut s.legacy_known);
        collect_json_keys(session.knowledge.get("seen"), &mut s.legacy_seen);
        collect_json_keys(session.knowledge.get("found"), &mut s.found_secrets);
        if let Some(arr) = session.knowledge.get("clues").and_then(Value::as_array) {
            for c in arr {
                if let Some(slot) = c
                    .get("slot")
                    .or_else(|| c.get("id"))
                    .and_then(Value::as_str)
                    .filter(|st| !st.is_empty())
                {
                    s.clue_secrets.insert(slot);
                }
            }
        }

        let player_id_str = player.map(|p| p.id.as_str());
        if let Some(p) = player {
            if let Some(arr) = p.extras.get("known_recipes").and_then(Value::as_array) {
                for v in arr.iter().filter_map(Value::as_str) {
                    s.known_recipes.insert(v);
                }
            }
            for d in &p.known_diagrams {
                if let Some(k) = d.as_str().or_else(|| d.get("id").and_then(Value::as_str)) {
                    s.known_diagrams.insert(k);
                }
            }
            for v in &p.known_talisman_patterns {
                if let Some(k) = v.as_str() {
                    s.known_talismans.insert(k);
                }
            }
            for v in &p.known_blueprints {
                if let Some(k) = v.as_str() {
                    s.known_blueprints.insert(k);
                }
            }
            if let Some(m) = p.formations.as_ref().and_then(Value::as_object) {
                for k in m.keys() {
                    s.known_formations.insert(k.as_str());
                }
            }
            for (tk, te) in p.techniques.iter() {
                s.known_tech_ids.insert(tk.as_str());
                if let Some(def) = te.def.as_ref() {
                    if !def.tech_id.is_empty() {
                        s.known_tech_ids.insert(def.tech_id.as_str());
                    }
                    if !def.name.is_empty() {
                        s.known_tech_names.insert(def.name.as_str());
                    }
                }
            }
            if let Some(cols) = p.insect_colonies.as_ref().and_then(Value::as_array) {
                for c in cols {
                    if let Some(sp) = c
                        .get("species_id")
                        .or_else(|| c.get("species"))
                        .and_then(Value::as_str)
                    {
                        s.owned_insect_species.insert(sp);
                    }
                }
            }
            for &iid in db.items_by_owner(&p.id) {
                let Some(it) = db.items.get(iid) else {
                    continue;
                };
                if !crate::views::is_item_not_lost_or_destroyed(it) {
                    continue;
                }
                if let Some(b) = it.base.as_deref().filter(|v| !v.is_empty()) {
                    s.owned_bases.insert(b);
                }
                if let Some(n) = it.named.as_deref().filter(|v| !v.is_empty()) {
                    s.owned_named.insert(n);
                }
                if let Some(tpl) = item_template_id(it) {
                    s.owned_templates.insert(tpl);
                    if it.kind.as_deref() == Some("herb") {
                        s.owned_herbs.insert(tpl);
                    }
                }
                if it.kind.as_deref() == Some("herb")
                    && let Some(raw_t) = it.template.as_ref().and_then(Value::as_str)
                {
                    s.owned_herbs.insert(raw_t);
                }
            }
        }

        // Single pass over `db.people` indexing BOTH met cast members AND owned living beasts
        // (eliminating the ~10.8M quadratic `2,014 * 5,400` scan, `T-147`).
        for (_, p) in db.people.iter() {
            if p.met_player == Some(true)
                && let Some(ck) = p.cast_key.as_deref().filter(|v| !v.is_empty())
            {
                s.met_cast_keys.insert(ck);
            }
            if p.alive
                && p.is_beast
                && player_id_str.is_some()
                && p.owner_id.as_deref() == player_id_str
            {
                if let Some(ck) = p.cast_key.as_deref().filter(|v| !v.is_empty()) {
                    s.owned_beast_cast_keys.insert(ck);
                }
                if let Some(sp) = p.species.as_deref().filter(|v| !v.is_empty()) {
                    s.owned_beast_species.insert(sp);
                }
                if let Some(fk) = p
                    .family_id
                    .as_deref()
                    .or_else(|| p.extras.get("family_id").and_then(Value::as_str))
                    .filter(|v| !v.is_empty())
                {
                    s.owned_beast_families.insert(fk);
                }
            }
        }

        // Single pass over `db.event_store.flags` and `db.events` for uncovered World History (`T-087`).
        for (_, fl) in db.event_store.flags.iter() {
            if let Some(cid) = fl.name.strip_prefix("chronicle_uncovered_")
                && fl.value != Value::Bool(false)
            {
                s.uncovered_history.insert(cid);
            }
        }
        for (_, ev) in db.events.iter() {
            if let Some(data) = ev.data.as_ref()
                && data.get("uncovered").and_then(Value::as_bool) == Some(true)
                && let Some(cid) = data
                    .get("id")
                    .or_else(|| data.get("history_id"))
                    .and_then(Value::as_str)
            {
                s.uncovered_history.insert(cid);
            }
        }

        s
    }

    pub(super) fn resolve_state(
        &self,
        session: &SessionState,
        book: &str,
        account_keys: &[&str],
        live_known: bool,
        legacy_keys: &[&str],
        live_seen: bool,
    ) -> &'static str {
        if live_known
            || legacy_keys.iter().any(|k| self.legacy_known.contains(k))
            || account_keys
                .iter()
                .any(|k| codex_book_entry_level(session, book, k) == "known")
        {
            return "known";
        }
        if live_seen
            || legacy_keys.iter().any(|k| self.legacy_seen.contains(k))
            || account_keys
                .iter()
                .any(|k| codex_book_entry_level(session, book, k) == "seen")
        {
            return "seen";
        }
        "unknown"
    }
}

/// Populates all `BOOK_RECIPES` catalog sources (alchemy, diagrams, talismans, Phù Bảo,
/// formations, artifact bases, craftable blueprints) using 1-pass `idx` sets (`T-147`).
pub(super) fn push_recipe_codex_entries(
    data: &GameData,
    session: &SessionState,
    lang: Lang,
    idx: &CodexLookupSets<'_>,
    entries: &mut Vec<CodexEntryDto>,
) {
    for (_, key, r) in data.items_recipes.recipes.iter() {
        let rk = format!("recipe:{key}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[key, &rk],
            idx.known_recipes.contains(key),
            &[&rk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: rk,
            book: "recipes".to_owned(),
            title: r.name.clone(),
            summary: r.desc.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, dg) in data.crafting_diagrams.diagrams.iter() {
        let dk = format!("diagram:{key}");
        let rk = format!("recipe:{key}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[key, &dk],
            idx.known_diagrams.contains(key),
            &[&dk, &rk],
            false,
        );
        let title = if let Some(zh) = zh_name(&dg.fields).filter(|_| lang == Lang::Zh) {
            zh.to_owned()
        } else if dg.name.is_empty() || (lang == Lang::Vi && !dg.name_vi.is_empty()) {
            dg.name_vi.clone()
        } else {
            dg.name.clone()
        };
        entries.push(CodexEntryDto {
            entry_id: dk,
            book: "recipes".to_owned(),
            title,
            summary: match lang {
                Lang::Vi => format!("Trận đồ phẩm {}", dg.grade),
                Lang::Zh => format!("{}品阵图", dg.grade),
                Lang::En => format!("Grade {} formation diagram", dg.grade),
            },
            state: state.to_owned(),
        });
    }
    for (_, key, tf) in data.crafting_talismans.talismans.iter() {
        let tk = format!("talisman_pattern:{key}");
        let rk = format!("recipe:{key}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[key, &tk],
            idx.known_talismans.contains(key),
            &[&tk, &rk],
            false,
        );
        let title = if let Some(zh) = zh_name(&tf.fields).filter(|_| lang == Lang::Zh) {
            zh.to_owned()
        } else if tf.name_en.is_empty() || lang == Lang::Vi {
            tf.name.clone()
        } else {
            tf.name_en.clone()
        };
        entries.push(CodexEntryDto {
            entry_id: tk,
            book: "recipes".to_owned(),
            title,
            summary: tf
                .fields
                .get("desc")
                .and_then(DataVal::as_str)
                .unwrap_or(lang.pick("Talisman pattern", "Phù văn", "符箓图样"))
                .to_owned(),
            state: state.to_owned(),
        });
    }
    let pb_min_r = data
        .crafting_talismans
        .config
        .get("phu_bao")
        .and_then(|v| v.get("min_realm"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2);
    let pb_count = data
        .crafting_talismans
        .config
        .get("phu_bao_pattern_rarities")
        .and_then(DataVal::as_list)
        .map_or(3, <[DataVal]>::len);
    for i in 0..pb_count {
        let pb_tier = pb_min_r + i as i64;
        let pb_pid = format!("phu_bao_t{pb_tier}");
        let tk = format!("talisman_pattern:{pb_pid}");
        let rk = format!("recipe:{pb_pid}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[&pb_pid, &tk],
            idx.known_talismans.contains(pb_pid.as_str()),
            &[&tk, &rk, &pb_pid],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: tk,
            book: "recipes".to_owned(),
            title: match lang {
                Lang::Vi => format!("Phù Bảo Đồ Phổ (T{pb_tier})"),
                Lang::Zh => format!("符宝图谱 (T{pb_tier})"),
                Lang::En => format!("Phu Bao Pattern (T{pb_tier})"),
            },
            summary: match lang {
                Lang::Vi => format!("Đồ phổ phong ấn Phù Bảo bậc {pb_tier}."),
                Lang::Zh => format!("第{pb_tier}阶符宝封印图谱。"),
                Lang::En => format!("Talisman Treasure sealing pattern for Tier {pb_tier}."),
            },
            state: state.to_owned(),
        });
    }
    for (_, key, fm) in data.crafting_formations.formations.iter() {
        let fk = format!("formation:{key}");
        let rk = format!("recipe:{key}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[key, &fk],
            idx.known_formations.contains(key),
            &[&fk, &rk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: fk,
            book: "recipes".to_owned(),
            title: if fm.name.is_empty() {
                key.to_owned()
            } else {
                fm.name.clone()
            },
            summary: lang
                .pick(
                    "Abode formation blueprint.",
                    "Trận pháp động phủ.",
                    "洞府阵法图谱。",
                )
                .to_owned(),
            state: state.to_owned(),
        });
    }
    for base_val in &data.items_artifacts.bases {
        let Some(bid) = base_val
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        let bk = format!("artifact_base:{bid}");
        let rk = format!("recipe:{bid}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[bid, &bk],
            idx.owned_bases.contains(bid),
            &[&bk, &rk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: bk,
            book: "recipes".to_owned(),
            title: base_val
                .get("name")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(bid)
                .to_owned(),
            summary: base_val
                .get("desc")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            state: state.to_owned(),
        });
    }
    let rarity_offset = data
        .items_artifacts
        .named
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let unique_rarity_min = data
        .items_artifacts
        .named
        .get("unique_rarity_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    for (_, key, ni) in data.named_items.iter() {
        let is_implicit_unique = (i64::from(ni.grade) + rarity_offset) >= unique_rarity_min;
        let craftable = !ni.unique
            && !is_implicit_unique
            && (ni.sources.is_empty() || ni.sources.iter().any(|s| s.as_str() == Some("craft")));
        if !craftable {
            continue;
        }
        let bk = format!("blueprint:{key}");
        let state = idx.resolve_state(
            session,
            "recipes",
            &[key, &bk],
            idx.known_blueprints.contains(key),
            &[&bk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: bk,
            book: "recipes".to_owned(),
            title: ni.name.clone(),
            summary: ni.lore.clone(),
            state: state.to_owned(),
        });
    }
}
