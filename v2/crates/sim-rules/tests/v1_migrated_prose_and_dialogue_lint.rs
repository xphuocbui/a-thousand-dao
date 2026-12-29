//! Wave 15 v1->v2 migrated prose composer & multi-locale dialogue lint suite (Cluster M07).
//!
//! Migrates invariants from `prose_composer_test.gd`, `test_cycle4_prose_and_chronicle.gd`,
//! `test_cycle15_prose_polish.gd`, `dialogue_voice_multi_locale_test.gd`, and
//! `test_cycle11_opus_92_gates.gd`.

use std::cmp::Reverse;
use std::collections::BTreeSet;
use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap, SimResult, gmath};
use sim_data::{
    DataVal, FsAssetSource, GameData, L10nOverlay, L10nOverlayLoader, Locale, NpcDialogueLinesDef,
    parse_json_strict,
};
use sim_rules::text::{
    self, AddressInput, DialogueExtras, DialogueOverlayMeta, DialogueOverlays, DialogueRenderReq,
    bilingual::{render_dialogue_localized_gd, resolve_address_forms_with_mode_gd},
};

const VI_BARE: &str = "chợt|bỗng|nay|chính|riêng|tự|lại|vừa|sớm|kịp|càng|vẫn|đích|thẳng|quyết|lặng|bèn|liền|mới|đã|khẽ|đoạn|thoắt|ngầm|hẳn|tức|đang|cũng";
const ARC_FAMS: &str = "blood_vendetta|forbidden_bond|relic_scramble|mentor_betrayal|prodigy_rivalry|sect_schism|fallen_sect_revival|hermit_inheritance";
const MS_KINDS: &str = "forge_signature_art_or_relic|take_protege|usurp_elder_seat|found_branch_clan|seclusion_trial|ruin_pilgrimage";
const MEM_KINDS: &str = "betrayal|duel_win|duel_loss|tribulation_scar|relic_claim|sect_fall|forged_art|forged_relic|founded_clan|bond_formed|bereavement|arc_climax|divine_touch|seclusion_insight|sought_protege|prestige_gain";
const TRAITS: &str = "brave|cautious|wrathful|calm|ambitious|vengeful|greedy|generous|deceitful|honest|arrogant|humble|paranoid|patient|impatient|reclusive|devout|pragmatic|stubborn|reckless|stoic";
const MOTIVES: &str = "seek_breakthrough|hunt_rival|vendetta|explore_secret_realm|seek_treasure|serve_sect|trade_or_auction|seek_master_or_dao_lu|flee_danger|wander_for_fate|cultivate_diligently|ambition|honor|greed|devotion|survival|legacy|rivalry";
const REALMS: &str = "luyen_khi|truc_co|ket_dan|nguyen_anh|hoa_than";

type OvPair<'a> = (&'a L10nOverlay, &'a L10nOverlay);

fn asset_src() -> FsAssetSource {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    FsAssetSource::new(dir, None)
}

fn load_prose() -> SimResult<(L10nOverlay, L10nOverlay)> {
    let (src, mut ld) = (asset_src(), L10nOverlayLoader::default());
    let en = ld.load_domain(&src, Locale::En, "prose_composer")?.clone();
    let vi = ld.load_domain(&src, Locale::Vi, "prose_composer")?.clone();
    Ok((en, vi))
}

fn load_gd_dlg() -> SimResult<(GameData, DialogueOverlays)> {
    let src = asset_src();
    let gd = GameData::load(&src)?;
    let ovs = DialogueOverlays::load(&src, &mut L10nOverlayLoader::default())?;
    Ok((gd, ovs))
}

fn sl(spec: &str) -> OrdMap<String, String> {
    let mut m = OrdMap::new();
    for (k, v) in spec.split('|').filter_map(|p| p.split_once('=')) {
        m.insert(k.to_owned(), v.to_owned());
    }
    m
}

fn rp(eid: &str, cid: &str, s: &OrdMap<String, String>, ovs: OvPair<'_>) -> (String, String) {
    let e = text::render_event_with_peer(eid, cid, s, "en", Some(ovs.0), Some(ovs.1));
    let v = text::render_event_with_peer(eid, cid, s, "vi", Some(ovs.1), Some(ovs.0));
    (e, v)
}

fn dv_get<'a>(mut cur: &'a DataVal, path: &str) -> Option<&'a DataVal> {
    for seg in path.split('.') {
        cur = match seg.parse::<usize>() {
            Ok(i) => cur.as_list()?.get(i)?,
            Err(_) => cur.get(seg)?,
        };
    }
    Some(cur)
}

fn dv_l<'a>(v: &'a DataVal, k: &str) -> &'a [DataVal] {
    v.get(k).and_then(DataVal::as_list).unwrap_or(&[])
}

fn dv_m<'a>(v: &'a DataVal, k: &str) -> Option<&'a OrdMap<String, DataVal>> {
    v.get(k)?.as_map()
}

fn brace_tokens(s: &str) -> BTreeSet<&str> {
    let ok = |k: &&str| !k.is_empty() && k.bytes().all(|b| b.is_ascii_lowercase() || b == b'_');
    s.split('{')
        .skip(1)
        .filter_map(|p| p.split_once('}').map(|(k, _)| k))
        .filter(ok)
        .collect()
}

fn tree_parity(en: &DataVal, vi: &DataVal, path: &str, errs: &mut Vec<String>) {
    match (en, vi) {
        (DataVal::Map(em), DataVal::Map(vm)) if em.len() == vm.len() => {
            for (k, ev) in em.iter() {
                match vm.get(k) {
                    Some(vv) => tree_parity(ev, vv, &format!("{path}.{k}"), errs),
                    None => errs.push(format!("MISSING {path}.{k}")),
                }
            }
        }
        (DataVal::List(el), DataVal::List(vl)) if el.len() == vl.len() => {
            for (i, (ev, vv)) in el.iter().zip(vl.iter()).enumerate() {
                tree_parity(ev, vv, &format!("{path}[{i}]"), errs);
            }
        }
        (DataVal::Str(a), DataVal::Str(b)) if brace_tokens(a) == brace_tokens(b) => {}
        (DataVal::Bool(a), DataVal::Bool(b)) if a == b => {}
        (DataVal::Int(a), DataVal::Int(b)) if a == b => {}
        (DataVal::Float(a), DataVal::Float(b)) if (a - b).abs() < 1e-9 => {}
        (DataVal::Null, DataVal::Null) => {}
        _ => errs.push(format!("DIFF {path}")),
    }
}

fn leaves_lower(v: &DataVal) -> String {
    match v {
        DataVal::Str(s) => format!("\n{}", s.to_lowercase()),
        DataVal::List(xs) => xs.iter().map(leaves_lower).collect(),
        DataVal::Map(m) => m.values().map(leaves_lower).collect(),
        _ => String::new(),
    }
}

fn has_any(text: &str, needles: &str) -> bool {
    let low = text.to_lowercase();
    needles
        .split('|')
        .any(|n| !n.is_empty() && low.contains(&n.to_lowercase()))
}

fn prose_err(text: &str, vi_bare: bool) -> Option<String> {
    let t = text.trim();
    if t.is_empty() {
        return Some("empty".into());
    }
    let bad = "{|}|[MISSING:|  | ,| .|,.|,,|at .|with ,|tại .|cùng ,";
    if let Some(hit) = bad.split('|').find(|n| t.contains(n)) {
        return Some(format!("bad '{hit}': {t}"));
    }
    if t.starts_with([',', ';', '—']) {
        return Some(format!("leading punct: {t}"));
    }
    if vi_bare {
        let sep = |c: char| c.is_whitespace() || matches!(c, ',' | ':' | ';');
        let w0 = t.split(sep).find(|w| !w.is_empty())?.to_lowercase();
        if VI_BARE.split('|').any(|p| p == w0) {
            return Some(format!("VI bare '{w0}': {t}"));
        }
    }
    None
}

fn sweep(id: (&str, usize, &str), sp: &str, b: (&str, &str), o: OvPair<'_>) -> Option<String> {
    let s = sl(sp);
    for i in 0..id.1 {
        let (e, v) = rp(&format!("{}_{i:02}", id.0), id.2, &s, o);
        if let Some(err) = prose_err(&e, false).or_else(|| prose_err(&v, false)) {
            return Some(format!("{}#{i} {err}", id.0));
        }
        let hit = (!b.0.is_empty() && has_any(&e, b.0)) || (!b.1.is_empty() && has_any(&v, b.1));
        if hit {
            return Some(format!("{}#{i} ban: {e} | {v}", id.0));
        }
    }
    None
}

fn double_fronted_en(text: &str) -> bool {
    let (low, bad) = (text.trim().to_lowercase(), ['.', '—', ';', '!', '?']);
    let Some((l1, rest)) = low.split_once(',') else {
        return false;
    };
    let (l1, w1) = (l1.trim(), l1.split_whitespace().next().unwrap_or(""));
    let ok1 = "when|while|as|after|before|amid|amidst|beneath|under|through|along|across";
    if !(3..=75).contains(&l1.len()) || l1.contains(bad) || !ok1.split('|').any(|k| k == w1) {
        return false;
    }
    let Some((l2, _)) = rest.trim_start().split_once(',') else {
        return false;
    };
    let (l2, w2) = (l2.trim(), l2.split_whitespace().next().unwrap_or(""));
    let ok2 = "following|having|driven|forced|shattered|scarred|wounded|pressed|caught|cornered";
    let hit = l2.starts_with("beaten on the field") || ok2.split('|').any(|k| k == w2);
    l2.len() <= 52 && !l2.contains(bad) && hit
}

fn corpus_err(e: &str, v: &str, pl: &str, sc: &str, chk_loc: bool) -> Option<String> {
    if let Some(err) = prose_err(e, false).or_else(|| prose_err(v, true)) {
        return Some(err);
    }
    let (el, vl) = (e.to_lowercase(), v.to_lowercase());
    let ing = |w: &str| w.len() >= 5 && w.ends_with("ing");
    let semi_ing = el.split("; ").skip(1).any(|seg| {
        let mut ws = seg
            .split_whitespace()
            .map(|w| w.trim_matches(|c: char| !c.is_alphabetic()));
        ws.next()
            .is_some_and(|w| ing(w) || (w.ends_with("ly") && ws.next().is_some_and(ing)))
    });
    if semi_ing || el.matches("leaving ").count() > 1 || vl.matches("để lại ").count() > 1 {
        return Some(format!("syntax: {e} | {v}"));
    }
    let leak = has_any(e, "phế động phủ|tán tu|nhất mạch")
        || has_any(v, "các người|quanh vùng nơi|lật kèo|khai hỏa");
    if leak {
        return Some(format!("leak: {e} | {v}"));
    }
    if chk_loc {
        let (p3, s3) = (pl.chars().count() >= 3, sc.chars().count() >= 3);
        let both = p3 && s3 && pl != sc && !pl.contains(sc) && !sc.contains(pl);
        for t in [e, v] {
            let dup = (p3 && t.matches(pl).count() > 1) || (s3 && t.matches(sc).count() > 1);
            if dup || (both && t.contains(pl) && t.contains(sc)) {
                return Some(format!("loc({pl},{sc}): {t}"));
            }
        }
    }
    None
}

fn mask_names(text: &str, slots: &OrdMap<String, String>) -> String {
    let ks = "actor=<NAME>|target=<NAME>|place=<PLACE>|sect=<SECT>|other_sect=<SECT>|item=<ITEM>|lineage=<LINEAGE>";
    let mut ps: Vec<(&str, &str)> = Vec::new();
    for (k, t) in ks.split('|').filter_map(|p| p.split_once('=')) {
        if let Some(v) = slots.get(k).filter(|v| !v.trim().is_empty()) {
            ps.push((v.as_str(), t));
        }
    }
    ps.sort_by_key(|a| Reverse(a.0.len()));
    let mut out = text.to_owned();
    for (n, t) in ps {
        out = out.replace(n, t);
    }
    out
}

fn variety(lines: &[String], masked: &[String]) -> (f64, f64, f64, f64) {
    let (n, mut exact, mut stems) = (lines.len(), OrdMap::new(), OrdMap::new());
    let bump = |m: &mut OrdMap<String, usize>, k: String| {
        if let Some(c) = m.get_mut(&k) {
            *c += 1;
        } else {
            m.insert(k, 1);
        }
    };
    let sep = |c: char| c.is_whitespace() || matches!(c, ',' | ';' | ':' | '—' | '.' | '(' | ')');
    for (h, m) in lines.iter().zip(masked.iter()) {
        bump(&mut exact, h.clone());
        let low = m.to_lowercase();
        let st: Vec<_> = low.split(sep).filter(|w| !w.is_empty()).take(3).collect();
        bump(&mut stems, st.join(" "));
    }
    let nf = n.max(2) as f64;
    let ent = |m: &OrdMap<String, usize>| {
        let term = |&c: &usize| -(c as f64 / nf) * gmath::log2(c as f64 / nf);
        m.values().filter(|&&c| c > 0).map(term).sum::<f64>() / gmath::log2(nf)
    };
    let mut vals: Vec<usize> = stems.values().copied().collect();
    vals.sort_by(|a, b| b.cmp(a));
    let n1 = n.max(1) as f64;
    let t10 = vals.iter().take(10).sum::<usize>() as f64 / n1;
    let dup = n.saturating_sub(exact.len()) as f64 / n1;
    (ent(&exact), ent(&stems), t10, dup)
}

fn pick_p(xs: &str, i: usize) -> &str {
    let v: Vec<&str> = xs.split('|').collect();
    v.get(i % v.len().max(1)).copied().unwrap_or("")
}

fn opt(cond: bool, s: &str) -> &str {
    if cond { s } else { "" }
}

fn bench_pick(i: usize, surn: &[&str], s: &mut OrdMap<String, String>) -> &'static str {
    let rows = "arc_stage;family_id;F;stage;1|2|3|4\narc_fallback;outcome;soft_pivot|actor_died|timeout|possessed|courting|closure;;\nmilestone_intent;kind;M;;\nmilestone_outcome;outcome;forged_art|forged_relic|took_protege|sought_protege|usurped_elder|prestige_gain|repelled|founded_clan|seclusion_insight|scarred|ruin_pilgrimage;kind;M\nmemory_entry;mem_kind;E;;\ntrait_shift;old_trait;T;new_trait;T\nlineage_founded;kind;blood|su_mon;;\ncoloc_duel;outcome;lethal|upset|victory;;\ncoloc_bond;outcome;dao_lu|sworn|friend|master_disciple|reconcile;;\ncoloc_betrayal;outcome;betrayal|grudge|ambush;;\ndynamic_era_shift;era_id;warring_sects|immortal_ascendance|golden_trade|demon_tide|waning_qi|great_compact;;\ngreat_power_shift;kind;hegemon_change|top6_enter|top6_exit|sect_promoted|sect_demoted|sect_shattered;;\nruin_formed;kind;fallen_great_sect|mega_battle|hoa_than_fall|monument;;";
    let idx = match i % 20 {
        0..=7 => 0,
        8 => 1,
        9..=10 => 2,
        11..=12 => 3,
        13..=18 => (i % 20) - 9,
        _ => 10 + ((i / 20) % 3),
    };
    let c: Vec<&str> = rows.lines().nth(idx).unwrap_or("").split(';').collect();
    let exp = |t| match t {
        "F" => ARC_FAMS,
        "M" => MS_KINDS,
        "E" => MEM_KINDS,
        "T" => TRAITS,
        o => o,
    };
    if let (Some(&k), Some(&v)) = (c.get(1), c.get(2)) {
        s.insert(k.into(), pick_p(exp(v), i).into());
    }
    if let (Some(&k), Some(&v)) = (c.get(3), c.get(4))
        && !k.is_empty()
    {
        let j = if idx == 5 { i + 6 } else { i };
        s.insert(k.into(), pick_p(exp(v), j).into());
    }
    if idx == 6 {
        s.insert("lineage".into(), format!("House of {}", surn[i % 16]));
    }
    c.first().copied().unwrap_or("arc_stage")
}

fn zh_tw_dlg() -> Option<NpcDialogueLinesDef> {
    let j = r#"{"schema_version":1,"locale":"zh_TW","address_mode":"relational","tone_by_trait":{"arrogant":"haughty","calm":"courteous"},"address_table":{"hostile_or_haughty":{"you":"你","self":"我"},"master_to_disciple":{"you":"徒兒","self":"為師"},"disciple_to_master":{"you":"師父","self":"徒兒"},"dao_lu":{"you":"道侶","self":"我"},"ket_nghia_senior":{"you_m":"賢弟","you_f":"賢妹","self_m":"為兄","self_f":"為姊"},"ket_nghia_junior":{"you_m":"兄長","you_f":"姊姊","self_m":"小弟","self_f":"小妹"},"same_sect_senior":{"you_m":"師弟","you_f":"師妹","self_m":"師兄","self_f":"師姊"},"same_sect_junior":{"you_m":"師兄","you_f":"師姊","self_m":"師弟","self_f":"師妹"},"same_sect_peer":{"you":"同門","self":"在下"},"senior":{"you":"小友","self_m_old":"老夫","self_f_old":"老身","self_high":"本座","self":"我"},"junior":{"you":"前輩","self":"晚輩"},"peer":{"you":"道友","self":"在下"}},"default_tokens":{"history":"閉關清修","place":"此地","sect":"散修","npc":"對方","player":"修士"},"fallback_empty":"{npc}微微點頭。","lines":{"greet":{"accept":{"generic":["{you}光臨{place}，{self}有禮了。"]}}}}"#;
    let DataVal::Map(entries) = DataVal::from_json(&parse_json_strict(j.as_bytes(), "tw").ok()?)
    else {
        return None;
    };
    let (l, d) = (Locale::ZhCn, "npc_dialogue_lines".into());
    let ov = L10nOverlay {
        requested: l,
        resolved: l,
        domain: d,
        entries: *entries,
    };
    Some(text::dialogue_table_from_overlay(&ov))
}

fn ov_with(
    b: &NpcDialogueLinesDef,
    m: &DialogueOverlayMeta,
    v: &str,
    sp: &str,
) -> DialogueOverlays {
    let (mut dl, mut by_res) = (b.clone(), OrdMap::new());
    for (rk, line) in sp.split('|').filter_map(|p| p.split_once('=')) {
        let mut st = OrdMap::new();
        st.insert("generic".into(), vec![line.to_owned()]);
        by_res.insert(rk.to_owned(), st);
    }
    dl.lines.insert(v.to_owned(), by_res);
    let mut ovs = DialogueOverlays::default();
    (ovs.en, ovs.en_meta) = (Some(dl), m.clone());
    ovs
}

#[test]
fn m07_01_prose_composer_json_en_vi_1to1_parity_and_bank_hygiene() {
    let (en_ov, vi_ov) = load_prose().expect("prose");
    for ov in [&en_ov, &vi_ov] {
        let sv = ov.entries.get("schema_version").and_then(DataVal::as_i64);
        let dm = ov.entries.get("domain").and_then(DataVal::as_str);
        assert_eq!((sv, dm), (Some(1), Some("prose_composer")));
    }
    let en_r = en_ov.entries.get("records").expect("en");
    let vi_r = vi_ov.entries.get("records").expect("vi");
    let mut errs = Vec::new();
    tree_parity(en_r, vi_r, "records", &mut errs);
    assert!(errs.is_empty(), "EN/VI parity: {errs:?}");

    let floors = "sect_phrases.inline=32|cores_milestone_outcome.seclusion_insight=90|cores_milestone_outcome.holy_pilgrimage=50|cores_milestone_outcome.ruin_pilgrimage=50|cores_milestone_outcome.grand_concoction=40|codas.general=32|codas.martial=28|codas.social=24|codas.bond=24|codas.craft=24|codas.cultivation=24|cores_sect_succession.natural=20|cores_sect_succession.violent=20|cores_sect_succession.coup=20|cores_sect_succession.vacant=20|cores_sect_succession.default=20|cores_memory_entry.widowed=12|art_prefixes=24|relic_cores=24";
    for (p, m) in floors.split('|').filter_map(|s| s.split_once('=')) {
        let n = dv_get(en_r, p)
            .and_then(DataVal::as_list)
            .map_or(0, |x| x.len());
        assert!(n >= m.parse::<usize>().expect("min"), "{p}: {n} < {m}");
    }
    let exacts = "en:realms.luyen_khi=Qi Refining|en:loc_phrases.inline.5=in {place}|vi:loc_phrases.inline.5=nơi {place}|en:frame_banks.8.parts.1.0=courtyards|vi:frame_banks.8.parts.1.0=đình viện|en:frame_banks.9.parts.1.0=mountain passes|vi:frame_banks.9.parts.1.0=sơn đạo";
    for (lp, exp) in exacts.split('|').filter_map(|s| s.split_once('=')) {
        let (loc, p) = lp.split_once(':').expect("loc");
        let root = if loc == "en" { en_r } else { vi_r };
        assert_eq!(dv_get(root, p).and_then(DataVal::as_str), Some(exp), "{lp}");
    }
    let bf = dv_l(en_r, "lineage_blood_formats");
    assert!(bf.len() == 4 && bf.iter().all(|v| v.as_str() == Some("House of {surname}")));

    let (en_g, vi_g) = (
        dv_m(en_r, "grammars").expect("eg"),
        dv_m(vi_r, "grammars").expect("vg"),
    );
    for gk in ["base_caused", "with_place_caused", "with_sect_caused"] {
        for gm in [en_g, vi_g] {
            for tpl in gm.get(gk).and_then(DataVal::as_list).expect(gk) {
                let s = tpl.as_str().unwrap_or("");
                let ok =
                    !s.contains("{cause}") || s.contains(", {cause}") || s.contains("— {cause}");
                assert!(ok, "{gk}: {s}");
            }
        }
    }
    for (gk, gv) in en_g.iter() {
        let a = gv.as_list().expect("g");
        let cnt = |f: fn(&str) -> bool| a.iter().filter(|v| v.as_str().is_some_and(f)).count();
        let d = cnt(|s| s.starts_with("{core}"));
        let nf = cnt(|s| !s.starts_with("{frame}"));
        assert!(
            d >= 2 && (nf as f64) / (a.len().max(1) as f64) >= 0.30,
            "{gk}"
        );
    }
    let (en_fb, vi_fb) = (dv_l(en_r, "frame_banks"), dv_l(vi_r, "frame_banks"));
    let (mut tw, mut nw, mut pw, mut pnw) = (0_i64, 0_i64, 0_i64, 0_i64);
    for (bi, (eb, vb)) in en_fb.iter().zip(vi_fb.iter()).enumerate() {
        let w = eb.get("weight").and_then(DataVal::as_i64).unwrap_or(1);
        assert_eq!(w, vb.get("weight").and_then(DataVal::as_i64).unwrap_or(-1));
        let is_nw = matches!(bi, 0 | 5 | 7 | 12 | 13 | 14);
        tw += w;
        nw += i64::from(is_nw) * w;
        if bi != 0 && eb.get("exterior_rumor").and_then(DataVal::as_bool) != Some(true) {
            pw += w;
            pnw += i64::from(is_nw) * w;
        }
    }
    assert!((nw as f64) / (tw.max(1) as f64) >= 0.50 && (pnw as f64) / (pw.max(1) as f64) >= 0.40);

    let cs = en_r.get("cores_arc_stage").expect("cs");
    let d4 = leaves_lower(cs.get("default.4").expect("d4"));
    let (ea, va) = (leaves_lower(en_r), leaves_lower(vi_r));
    let fe = leaves_lower(en_r.get("frame_banks").expect("f"));
    let fv = leaves_lower(vi_r.get("frame_banks").expect("f"));
    let d4_ban = "closed a memorable personal chapter|closed a contested chapter|closed a defining chapter|sealed the outcome of seasons of struggle|settled an arduous karmic thread|resonant final verdict|personal saga|karmic entanglement";
    let en_ban = "fell into hand|crisp|autumn mist|autumn fog|qi condensation|frost-rime|steady gallery lamps flickered|broken shields and cold silence|through the valley,|under open skies|scorched scorings|punching above modest qi refining standing";
    let vi_ban = "sương thu|lật kèo|khai hỏa|các người|quanh vùng nơi|dưới trời rộng|«|»";
    assert!(!has_any(&d4, d4_ban) && !has_any(&ea, en_ban) && ea.contains("storm clouds"));
    assert!(!has_any(&va, vi_ban) && !has_any(&fe, "whenever|frost-rime"));
    assert!(!has_any(&fv, "mỗi khi|mỗi lúc|băng giá|tinh ý"));
}

#[test]
fn m07_02_exact_outcome_banks_prevent_semantic_contradictions() {
    let (en_ov, vi_ov) = load_prose().expect("prose");
    let ovs = (&en_ov, &vi_ov);
    let tbl = "e_d|coloc_duel|outcome|lethal,upset,victory|actor=Mạc Vũ Hiên;target=Công Tôn Nga;place=Thanh Hà Trấn;trait_id=brave|3\ne_b|coloc_bond|outcome|dao_lu,sworn,friend,master_disciple,reconcile|actor=Tần Mộng Dao;target=Hứa Thanh Phong|5\ne_x|coloc_betrayal|outcome|betrayal,grudge,ambush|actor=Ôn Độc Tâm;target=Kỷ Vân Hạc|3\ne_m|milestone_outcome|outcome|forged_art,forged_relic,took_protege,sought_protege,usurped_elder,prestige_gain,repelled,founded_clan,seclusion_insight,scarred,ruin_pilgrimage|actor=Biện Vãn Tình;target=Mục Tiểu Lục;item=Biện Crimson Jade Mirror;lineage=House of Biện|11\ne_f|arc_fallback|outcome|soft_pivot,actor_died,timeout,possessed,courting,closure|actor=Triệu Trường Không;target=Lương Lâm|6\ne_e|memory_entry|mem_kind|seclusion_insight,sought_protege,prestige_gain,widowed,demoted|actor=Trương Đan Phượng;target=Liễu Thanh Yên;sect=Thiên Xu Tông|5";
    for line in tbl.lines() {
        let c: Vec<&str> = line.split('|').collect();
        let (mut es, mut vs) = (BTreeSet::new(), BTreeSet::new());
        for oc in c[3].split(',') {
            let mut s = sl(&c[4].replace(';', "|"));
            s.insert(c[2].into(), oc.into());
            let (e, v) = rp(c[0], c[1], &s, ovs);
            assert_eq!(prose_err(&e, false).or_else(|| prose_err(&v, true)), None);
            es.insert(e);
            vs.insert(v);
        }
        let w: usize = c[5].parse().expect("want");
        assert_eq!((es.len(), vs.len()), (w, w), "{}", c[1]);
    }
    let pol = "e_l|coloc_duel|actor=Diệp Cô Thành;target=Hàn Lập Quân;lethal=true;upset=true|slew,slaying,killed,fatal,slain,ended,death,cutting|chém gục,hạ sát,đoạt mạng,lấy mạng,giết chết,chí mạng,vẫn lạc,chém chết|\ne_m|milestone_outcome|actor=Biện Vãn Tình;outcome=repelled|repelled,foiled,fell short,rebuff,defeat,turned away,yielded|đánh bật,thất bại,chịu thua,chặn đứng,đẩy lùi,bước lùi,hóa giải|claimed a coveted elder seat,ascended to elder rank,triumphed\ne_m|milestone_outcome|actor=Biện Vãn Tình;outcome=scarred|scar,backlash,recoil,wounded,tremor,deviation|phản phệ,tổn thương,tiều tụy,tẩu hỏa,phản chấn,vết sẹo,trọng thương,vết thương|\ne_m|milestone_outcome|actor=Biện Vãn Tình;outcome=sought_protege|no fitting heir,postpone,fruitless,no apprentice,fell short,without choosing,deferred,empty-handed||\nc9t|milestone_outcome|actor=Giáp Tân Mai;outcome=forged_relic;item=Giáp Radiant Lotus Sabre Form|||crucible,raw ore,forged";
    let want = |t: &str, k: &str| k.is_empty() || has_any(t, &k.replace(',', "|"));
    for line in pol.lines() {
        let c: Vec<&str> = line.split('|').collect();
        let (e, v) = rp(c[0], c[1], &sl(&c[2].replace(';', "|")), ovs);
        assert!(want(&e, c[3]) && want(&v, c[4]), "{e} | {v}");
        assert!(
            c[5].is_empty() || !has_any(&e, &c[5].replace(',', "|")),
            "{e}"
        );
    }
    let bans = "rb|12|coloc_bond|actor=Hàn Lập;target=Lệ Phi Vũ;outcome=friend;renewed_bond=true|new friendship,struck up|thiện duyên mới\nbx|12|coloc_betrayal|actor=Ôn Độc Tâm;target=Kỷ Vân Hạc;outcome=grudge|life-for-life reckoning,vowing to repay the injury|máu trả bằng máu\nm1|4|memory_entry|actor=Lâm Thanh Hư;mem_kind=bond_formed|rival cultivator|đối thủ\nm2|4|memory_entry|actor=Lâm Thanh Hư;mem_kind=dao_lu_bond|rival cultivator|đối thủ\nm3|4|memory_entry|actor=Lâm Thanh Hư;mem_kind=sworn_brother|rival cultivator|đối thủ\nm4|4|memory_entry|actor=Lâm Thanh Hư;mem_kind=took_protege|rival cultivator|đối thủ";
    for line in bans.lines() {
        let c: Vec<&str> = line.split('|').collect();
        let (n, sp) = (c[1].parse::<usize>().expect("n"), c[3].replace(';', "|"));
        let (be, bv) = (c[4].replace(',', "|"), c[5].replace(',', "|"));
        assert_eq!(sweep((c[0], n, c[2]), &sp, (&be, &bv), ovs), None);
    }
    let te = |sp| rp("c9_te", "tie_end", &sl(sp), ovs).0;
    let dl = te("actor=Hùng Đà Linh|target=Phùng Cổ Âm|tie_kind=dao_lu");
    let kn = te("actor=Hùng Đà Linh|target=Lôi Long|tie_kind=ket_nghia");
    let dv = te("actor=Hùng Đà Linh|target=Phùng Cổ Âm|tie_kind=dao_lu|reason=divorced");
    assert!(dl != kn && dl != dv && !has_any(&dv, "death|passing"));
}

#[test]
fn m07_03_coda_polarity_c11b_c11c_category_gating_and_dynamic_places() {
    let (en_ov, vi_ov) = load_prose().expect("prose");
    let ovs = (&en_ov, &vi_ov);
    let w_en = "the winner|marked the winner|marking the winner|conqueror|triumphed over|clear victor|achieved victory|claimed the crown";
    let w_vi = "kẻ thắng|bên thắng|người chiến thắng|đắc thắng|kẻ chinh phục";
    let g_en = "mourning|unspoken grief|solemn grief|quiet grief|shadow of mourning|vacant seat|tragic fate|funerary|bitter loss|bitter remembrance";
    let g_vi = "tang thương|nỗi bi thương|bóng tang|chỗ ngồi trống vắng|mất mát cay đắng|kết cục bi thảm|nỗi mất mát khôn nguôi";
    let pr = "long-brewing tensions|veiled maneuvering|scarce cultivation resources|ambitions long concealed|crossed the point of no return|solemn scar etched permanently into the map|even high walls can fall|haunted monument|mighty halls can crumble|bleak signpost";
    let art = "artisan|maker|workshop|furnace|crucible|cauldron|refiner|smith";
    let inf = "showing keen presence of mind|without breaking stride|guided by a steady dao heart|displaying quiet resolve|with seasoned composure";
    let rum = "scribes noted|boatmen whispered|innkeepers noted|scouts reported|couriers spread word|whispered that|without wasting a single motion|radiating the condensed pressure|leaving behind kin|etching a grave warning";

    let checks = "c11_d|30|war_ended|sect=Thiên Xu Tông;other_sect=Băng Tâm Các;winner_sect_id=;outcome=draw;place=Thanh Hà Trấn|W|W\nc11_t|30|war_ended|sect=Thiên Xu Tông;other_sect=Băng Tâm Các;winner_sect_id=;outcome=truce;place=Thanh Hà Trấn|W|W\nc11_s|30|war_ended|sect=Thiên Xu Tông;other_sect=Băng Tâm Các;winner_sect_id=;outcome=stalemate;place=Thanh Hà Trấn|W|W\nc11_e|30|war_ended|sect=Thiên Xu Tông;other_sect=Băng Tâm Các;winner_sect_id=;outcome=exhaustion;place=Thanh Hà Trấn|W|W\nc11_w|30|sect_war_ended|sect=Thiên Xu Tông;other_sect=Băng Tâm Các;winner_sect_id=;outcome=draw;place=Thanh Hà Trấn|W|W\nc9_ex|40|great_power_shift|sect=Chân Hạc Cốc;kind=top6_exit|reputation already on the rise|\nc9_dm|40|great_power_shift|sect=Chân Hạc Cốc;kind=sect_demoted|reputation already on the rise|\nc7_sh|40|great_power_shift|sect=Huyền Minh Tông;kind=sect_shattered|within the sect|\nc9_ru|40|ruin_formed|place=Phế động phủ của Doãn Bình;kind=mega_battle|no spirit pill could ever undo;ruin of ruined;of ruined abode|\nnb_tr|40|memory_entry|actor=Thẩm Thanh Thu;place=Vân Tiêu Phong;mem_kind=tribulation_scar;realm_id=ket_dan|G|G\nnb_bt|40|memory_entry|actor=Thẩm Thanh Thu;place=Vân Tiêu Phong;mem_kind=realm_breakthrough;realm_id=ket_dan|G|G\nnb_sc|40|memory_entry|actor=Thẩm Thanh Thu;place=Vân Tiêu Phong;mem_kind=seclusion_insight;realm_id=ket_dan|G|G\nnb_wd|40|coloc_bond|actor=Hàn Lập;target=Nam Cung Uyển;outcome=dao_lu;tie_kind=dao_lu;mem_kind=bereavement|G|G\nnb_dv|40|coloc_duel|actor=Hàn Lập;target=Lệ Phi Vũ;outcome=victory;mem_kind=bereavement|G|G\ngp_dl|35|coloc_bond|actor=Tần Mộng Dao;target=Hứa Thanh Phong;place=Mai Hoa Đàm;outcome=dao_lu;tie_kind=dao_lu|PR|\ngp_hp|35|milestone_outcome|actor=Cố Trường Thanh;place=Thánh Phong;kind=pilgrimage_holy_peak;outcome=holy_pilgrimage|PR;ART;beneath the skies of|\ngp_rp|35|milestone_outcome|actor=Cố Trường Thanh;place=Cổ Tháp;kind=ruin_pilgrimage;outcome=ruin_pilgrimage;sect=Thiên Xu Tông|PR;ART;among the elders of|\ngp_sc|35|milestone_outcome|actor=Cố Trường Thanh;place=Linh Vụ Sơn;kind=seclusion_trial;outcome=seclusion_insight;trait_id=reclusive|PR;ART;brief encounter;stepping boldly;boasting;thunderous cheers|\ngp_al|35|milestone_outcome|actor=Cố Trường Thanh;place=Ngọc Tuyền Cốc;kind=alchemy_grand_concoction;outcome=grand_concoction|PR;talisman paper|\ngm_rf|35|ruin_formed|sect=Huyền Minh Tông;place=Cổ Chiến Trường;kind=fallen_great_sect;trait_id=brave|INF|\ngm_er|35|dynamic_era_shift|era_id=warring_sects;trait_id=ambitious|INF|\ngm_wd|35|war_declared|sect=Thiên Xu Tông;other_sect=Lạc Hà Tông;kind=border|INF;brief lull;cautious counsel of seniors|\ngm_ss|35|sect_schism|sect=Lạc Hà Tông;other_sect=Thanh Phong Các;kind=doctrine|INF|\ngm_me|35|memory_entry|actor=Tang Kế Ti;target=Liễu Thanh Yên;place=Thanh Hà Trấn;mem_kind=widowed;realm_id=ket_dan|RUM|\ngm_bt|35|coloc_betrayal|actor=Mặc Cư Nhân;target=Hàn Lập;hook_kind=courtship;outcome=betrayal|no spirit pill;secret devotion;forbidden love|\ngm_du|35|coloc_duel|actor=Hàn Lập;target=Lệ Phi Vũ;sect=Thiên Xu Tông;place=Thanh Hà Trấn;outcome=victory|across the domains of;across the grounds of;on the grounds of|\ngm_lt|35|artifact_chronicle|actor=Hàn Lập;target=Lệ Phi Vũ;item=Tĩnh Thủy Đạo Y;outcome=looted|healing pills;scorched earth|";
    let m = [
        ("W", w_en),
        ("G", g_en),
        ("PR", pr),
        ("ART", art),
        ("INF", inf),
        ("RUM", rum),
    ];
    for line in checks.lines() {
        let c: Vec<&str> = line.split('|').collect();
        let (n, sp) = (c[1].parse::<usize>().expect("n"), c[3].replace(';', "|"));
        let be = m
            .iter()
            .fold(c[4].replace(';', "|"), |a, (k, v)| a.replace(k, v));
        let bv = match c[5] {
            "W" => w_vi,
            "G" => g_vi,
            s => s,
        };
        assert_eq!(sweep((c[0], n, c[2]), &sp, (&be, bv), ovs), None);
    }
    let fcids = "war_ended|sect_war_ended|coloc_duel|ruin_formed|sect_schism|sect_succession";
    let fbase = "actor=Hàn Lập|target=Lệ Phi Vũ|sect=Thiên Xu Tông|other_sect=Băng Tâm Các|place=Thanh Hà Trấn|winner_sect_id=|outcome=";
    for cid in fcids.split('|') {
        let oc = ["lethal", "draw"][usize::from(cid.contains("war"))];
        let s = sl(&format!("{fbase}{oc}"));
        for i in 0..25 {
            let (e, v) = rp(&format!("c11c_{cid}_{i:02}"), cid, &s, ovs);
            assert!(!double_fronted_en(&e), "C11-C: {e}");
            assert_eq!(prose_err(&e, false).or_else(|| prose_err(&v, false)), None);
        }
    }
    let fr = sl("sect=Thiên Xu Tông|core=beaten on the field, {sect} withdrew");
    let f0 = rp("c11c_x", "war_ended", &fr, ovs).0;
    assert!(f0.starts_with("Beaten on the field,"));
    let hp_s = sl(
        "actor=Cố Trường Thanh|place=Thánh Phong|kind=pilgrimage_holy_peak|outcome=holy_pilgrimage",
    );
    for i in 0..40 {
        let (e, v) = rp(&format!("sky_{i}"), "milestone_outcome", &hp_s, ovs);
        let vl = v.to_lowercase();
        assert!(e.to_lowercase().matches("skies").count() <= 1);
        assert!(vl.matches("bầu trời").count() + vl.matches("vòm trời").count() <= 1);
    }
    let places = "Phế động phủ của Trịnh Hồng Tiên=Ruined Abode of Trịnh Hồng Tiên|Động phủ của Lâm Thanh Hư=Cave Abode of Lâm Thanh Hư|Động phủ ở Bắc Cương=Cave Abode in Bắc Cương|Di tích Huyền Minh Tông=Ruins of Huyền Minh Tông|Phế tích Thanh Vân=Ruins of Thanh Vân|Di chỉ Lạc Hà Cựu Tông=Ruins of Lạc Hà Cựu Tông|Cố địa Thái Hư=Former Grounds of Thái Hư|Bí cảnh Cửu U=Secret Realm of Cửu U|Bí cảnh ở Nam Hải=Secret Realm in Nam Hải|Phúc địa Đông Lâm=Blessed Land of Đông Lâm|Thanh Hà Trấn=Thanh Hà Trấn";
    for (vi_in, en_exp) in places.split('|').filter_map(|p| p.split_once('=')) {
        assert_eq!(text::localize_dynamic_place_name(vi_in, true), en_exp);
        assert_eq!(text::localize_dynamic_place_name(vi_in, false), vi_in);
    }
    let rp_sp = "actor=Mạc Vũ Hiên|target=Công Tôn Nga|place=Phế động phủ của Trịnh Hồng Tiên|outcome=victory|hook_kind=rival";
    let (re, rv) = rp("c4_ruin_place_1", "coloc_duel", &sl(rp_sp), ovs);
    assert!(re.contains("Ruined Abode of Trịnh Hồng Tiên") && !re.contains("Phế động phủ"));
    assert!(rv.contains("Phế động phủ của Trịnh Hồng Tiên"));
    let (ev, ee) =
        text::compose_living_era("e1", "era_spirit_vein_surge", "Phế động phủ của Lâm", 1360);
    let (av, ae) = text::compose_arc_beat("a1", "blood_vendetta", "Hàn Lập", "Vương Thiền", true);
    assert!(ev.contains("Phế động phủ") && ee.contains("Ruined Abode of Lâm"));
    assert_eq!(
        prose_err(&av, false).or_else(|| prose_err(&ae, false)),
        None
    );
}

#[test]
fn m07_04_corpus_600_and_2500_anti_leak_and_stem_entropy_benchmark() {
    let (en_ov, vi_ov) = load_prose().expect("prose");
    let ovs = (&en_ov, &vi_ov);
    let det_sp = "actor=Lâm Thanh Hư|target=Trần Mặc Vân|place=Thanh Hà Trấn|sect=Lạc Hà Tông|family_id=blood_vendetta|stage=3|motive_id=vendetta|trait_id=wrathful|realm_id=ket_dan";
    let det = sl(det_sp);
    let (ea, va) = rp("e_det_101", "arc_stage", &det, ovs);
    assert_eq!(ea, rp("e_det_101", "arc_stage", &det, ovs).0);
    assert_ne!(ea, va);
    let (mut ve, mut vv) = (BTreeSet::new(), BTreeSet::new());
    for i in 0..24 {
        let (e, v) = rp(&format!("e_var_{i}"), "arc_stage", &det, ovs);
        ve.insert(e);
        vv.insert(v);
    }
    assert!(ve.len() > 18 && vv.len() > 18);
    let cids13 = "arc_stage|arc_fallback|milestone_intent|milestone_outcome|memory_entry|trait_shift|lineage_founded|coloc_duel|coloc_bond|coloc_betrayal|dynamic_era_shift|great_power_shift|ruin_formed";
    for (ci, cid) in cids13.split('|').enumerate() {
        for empty in [false, true] {
            let s = sl(if empty { "" } else { "actor=Hàn Thanh" });
            let (e, v) = rp(&format!("sp_{ci}_{empty}"), cid, &s, ovs);
            assert_eq!(prose_err(&e, false).or_else(|| prose_err(&v, false)), None);
        }
    }
    let sv = |s: &'static str| s.split('|').collect::<Vec<&str>>();
    let mk = |n: usize, a: &[&str], b: &[&str], d: usize| -> Vec<String> {
        (0..n)
            .map(|i| format!("{} {}", a[i / d], b[i % b.len()]))
            .collect()
    };
    let surn = sv("Lâm|Trần|Tô|Bạch|Cố|Lục|Thẩm|Diệp|Tần|Hứa|Mục|Kỷ|Tạ|Ôn|Hàn|Nghiêm");
    let giv_s = "Thanh Hư|Mặc Vân|Hàn Nguyệt|Diệc Phong|Trường Thanh|Triều Ca|Uyên Minh|Cô Thành|Mộng Dao|Vân Hạc";
    let actors = mk(80, &surn, &sv(giv_s), 10);
    let pp_s = "Thanh|Bạch|Hắc|Xích|Hoàng|Ngọc|Linh|Vân|Sương|Nguyệt|Thái|Huyền|Kim|Mộc|Thủy|Hỏa|Phong|Lôi|Băng|Tử|Bích|Đông|Tây|Nam|Bắc|Thương|Minh|U|Cửu|Vạn|Long|Phượng|Hạc|Tùng|Mai|Trúc|Liên|Thạch|Tuyền|Khê";
    let ps = sv("Hà Trấn|Sơn Cốc|Vân Phong|Linh Đàm|Cổ Thành|Thạch Lĩnh|Đạo Cảng|Hải Đảo");
    let places = mk(40, &sv(pp_s), &ps, 1);
    let sp_s = "Lạc Hà|Thiên Xu|Băng Tâm|Vân Tiêu|Xích Diễm|Thanh Liên|Huyền Minh|Kim Kiếm|Ngọc Hồ|Thái Dương|Thái Âm|Hàn Giang|Yên Vũ|Cửu Lôi|Bạch Hạc|Tử Vi|Trường Sinh|Phong Lôi|U Minh|Đông Hải";
    let sects = mk(20, &sv(sp_s), &["Tông", "Cung", "Các", "Lâu", "Môn"], 1);
    let it_s = "Thanh Liên Cổ Ấn|Huyền Thiên Kiếm|Ngọc Hồ Đỉnh|Xích Hỏa Châu|Thái Ất Phù Kính|Lôi Âm Chung|Băng Phách Trâm|Cửu U Cổ Đao";
    let items = sv(it_s);

    let ch_s = "war_declared;kind;border\nwar_ended;outcome;victory|truce|default|exhaustion|annihilation\ncoloc_duel;outcome;lethal\nsect_shattered;kind;war_defeat|internal_collapse|default|divine_wrath\nsect_schism;kind;doctrine|succession|default|elder_revolt\nsect_succession;kind;old_age|duel|coup|succession|vacant";
    let ch_rows: Vec<&str> = ch_s.lines().collect();
    let (mut ce, mut cv, mut cme, mut cmv) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
    for i in 0..600 {
        let (a, t) = (&actors[i % 6], &actors[(i + 2) % 6 + 6]);
        let (sc, os, pl) = (&sects[i % 6], &sects[(i + 3) % 6], &places[i % 6]);
        let sp = format!("actor={a}|target={t}|sect={sc}|other_sect={os}|place={pl}");
        let mut s = sl(&sp);
        let c: Vec<&str> = ch_rows[i % 6].split(';').collect();
        s.insert(c[1].into(), pick_p(c[2], i).into());
        let (e, v) = rp(&format!("c5c_ch_{i:04}"), c[0], &s, ovs);
        assert_eq!(corpus_err(&e, &v, pl, sc, false), None, "chaos #{i}");
        cme.push(mask_names(&e, &s));
        cmv.push(mask_names(&v, &s));
        ce.push(e);
        cv.push(v);
    }
    let ((_, ch_en, _, _), (_, ch_vi, _, _)) = (variety(&ce, &cme), variety(&cv, &cmv));
    assert!(
        ch_en >= 0.88 && ch_vi >= 0.87,
        "chaos H {ch_en:.4} {ch_vi:.4}"
    );

    let (mut e25, mut v25, mut em25, mut vm25) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
    for i in 0..2500 {
        let mut ti = (i * 7 + 13) % 80;
        if ti == i % 80 {
            ti = (i + 1) % 80;
        }
        let pl = opt(i % 7 != 0, &places[(i * 3 + 5) % 40]);
        let sc = opt(i % 3 != 0, &sects[(i * 5 + 2) % 20]);
        let (a, t) = (&actors[i % 80], &actors[ti]);
        let (os, it) = (&sects[(i * 5 + 9) % 20], items[i % 8]);
        let (mo, tr, rm) = (pick_p(MOTIVES, i), pick_p(TRAITS, i * 3), pick_p(REALMS, i));
        let sp = format!(
            "actor={a}|target={t}|place={pl}|sect={sc}|other_sect={os}|item={it}|motive_id={mo}|trait_id={tr}|realm_id={rm}"
        );
        let mut s = sl(&sp);
        let cid = bench_pick(i, &surn, &mut s);
        let (e, v) = rp(&format!("e_bench_{i}"), cid, &s, ovs);
        let chk = !matches!(cid, "ruin_formed" | "great_power_shift");
        assert_eq!(corpus_err(&e, &v, pl, sc, chk), None, "bench #{i} {cid}");
        em25.push(mask_names(&e, &s));
        vm25.push(mask_names(&v, &s));
        e25.push(e);
        v25.push(v);
    }
    let (h_hl_en, h_st_en, t10_en, dup_en) = variety(&e25, &em25);
    let (h_hl_vi, h_st_vi, t10_vi, dup_vi) = variety(&v25, &vm25);
    assert!(h_hl_en >= 0.85 && h_hl_vi >= 0.85 && h_st_en >= 0.88 && h_st_vi >= 0.87);
    assert!(t10_en <= 0.08 && t10_vi <= 0.08 && dup_en <= 0.015 && dup_vi <= 0.015);
}

#[test]
fn m07_05_dialogue_12_row_address_register_vi_en_zh_cn_and_zh_tw() {
    let (gd, ovs) = load_gd_dlg().expect("gd+dlg");
    let (vi_dl, en_dl) = (&gd.npc_dialogue_lines, ovs.en.as_ref().expect("en"));
    let cn_dl = ovs.zh_cn.as_ref().expect("zh_CN");
    let tw_dl = zh_tw_dlg().expect("zh_TW");
    let addr = |dl: &NpcDialogueLinesDef, m: &str, inp: AddressInput<'_>| {
        resolve_address_forms_with_mode_gd(dl, &inp, m, Some(&gd))
    };
    let rows = "hostile_or_haughty|hostile|peer|cold||0|male|male|30|1|0|ngươi|ta||你|你|我\nmaster_to_disciple|friendly|senior|courteous|su_do|0|male|male|30|3|0|đồ nhi|vi sư|Đồ nhi|徒儿|徒兒|为师\ndisciple_to_master|friendly|junior|courteous|su_do|0|male|male|30|0|0|sư phụ|đồ nhi|Sư phụ|师父|師父|徒儿\ndao_lu|close|peer|gentle|dao_lu|0|female|male|30|1|0|phu quân|ta|My husband|道侣|道侶|我\ndao_lu|close|peer|gentle|dao_lu|0|female|female|30|1|0|tri kỷ|ta|Beloved|道侣|道侶|我\nket_nghia_senior|friendly|peer|wild|ket_nghia|0|male|male|40|1|0|hiền đệ|vi huynh|Hiền đệ|贤弟|賢弟|为兄\nket_nghia_senior|friendly|peer|wild|ket_nghia|0|male|female|40|1|0|hiền muội|vi huynh|Hiền muội|贤妹|賢妹|为兄\nket_nghia_junior|friendly|peer|wild|ket_nghia|0|male|male|20|1|0|huynh trưởng|tiểu đệ|Huynh trưởng|兄长|兄長|小弟\nket_nghia_junior|friendly|peer|wild|ket_nghia|0|male|female|20|1|0|tỷ tỷ|tiểu đệ|Tỷ tỷ|姐姐|姊姊|小弟\nsame_sect_senior|warm|senior|courteous||1|male|male|30|2|0|sư đệ|sư huynh|Sư đệ|师弟|師弟|师兄\nsame_sect_senior|warm|senior|courteous||1|male|female|30|2|0|sư muội|sư huynh|Sư muội|师妹|師妹|师兄\nsame_sect_junior|warm|junior|courteous||1|male|male|30|0|0|sư huynh|sư đệ|Sư huynh|师兄|師兄|师弟\nsame_sect_junior|warm|junior|courteous||1|male|female|30|0|0|sư tỷ|sư đệ|Sư tỷ|师姐|師姊|师弟\nsame_sect_peer|warm|peer|courteous||1|male|male|30|1|0|đồng môn|tại hạ|Đồng môn|同门|同門|在下\nsenior|neutral|senior|courteous||0|male|male|59.9|2|0|tiểu hữu|ta|Tiểu hữu|小友|小友|我\nsenior|neutral|senior|courteous||0|male|male|60.0|2|0|tiểu hữu|lão phu|Tiểu hữu|小友|小友|老夫\nsenior|neutral|senior|courteous||0|female|male|60.0|2|0|tiểu hữu|lão thân|Tiểu hữu|小友|小友|老身\nsenior|neutral|senior|courteous||0|male|male|60.0|2|1|tiểu hữu|ta|Tiểu hữu|小友|小友|我\nsenior|neutral|senior|courteous||0|male|male|45.0|3|0|tiểu hữu|bản tọa|Tiểu hữu|小友|小友|本座\njunior|neutral|junior|courteous||0|male|male|30|0|0|tiền bối|vãn bối|Tiền bối|前辈|前輩|晚辈\npeer|neutral|peer|courteous||0|male|male|30|1|0|đạo hữu|tại hạ|Đạo hữu|道友|道友|在下";
    let s = String::as_str;
    for line in rows.lines() {
        let c: Vec<&str> = line.split('|').collect();
        let ties: Vec<String> = c[4].split_whitespace().map(str::to_owned).collect();
        let inp = AddressInput {
            band: c[1],
            seniority: c[2],
            tone: c[3],
            bond_ties: &ties,
            same_sect: c[5] == "1",
            speaker_gender: c[6],
            listener_gender: c[7],
            speaker_age: c[8].parse().expect("a"),
            listener_age: 30.0,
            speaker_realm: c[9].parse().expect("r"),
            speaker_looks_young: c[10] == "1",
        };
        let fv = addr(vi_dl, "relational", inp);
        let fe = addr(en_dl, "vocative_en", inp);
        let fc = addr(cn_dl, "relational", inp);
        let ft = addr(&tw_dl, "relational", inp);
        assert_eq!((s(&fv.row), s(&fv.you), s(&fv.me)), (c[0], c[11], c[12]));
        let en_g = (s(&fe.vocative), s(&fe.you), s(&fe.me));
        assert_eq!(en_g, (c[13], "you", "I"));
        assert_eq!((s(&fc.you), s(&ft.you), s(&fc.me)), (c[14], c[15], c[16]));
        assert!(!c[13].is_empty() || fe.vocative_lead.is_empty());
    }
}

#[test]
fn m07_06_dialogue_vi_capitalization_en_hostile_defaults_and_all_36_verbs() {
    let (gd, ovs) = load_gd_dlg().expect("gd+dlg");
    let (vi_dl, ex0) = (&gd.npc_dialogue_lines, DialogueExtras::default());
    let base = DialogueRenderReq {
        verb: "greet",
        result: "first_meeting",
        band: "warm",
        seniority: "peer",
        cast_key: "mac_quy_khu",
        traits: &[],
        npc_name: "Mạc Quy Khư",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Lâm An",
        place_name: "Thanh Hà Trấn",
        realm_index: 4,
        gender: "male",
        param_text: "",
        seed_key: "100:1:mac",
    };
    let rnd = |o: &DialogueOverlays, ex: &DialogueExtras<'_>, r: &DialogueRenderReq<'_>, l| {
        render_dialogue_localized_gd(vi_dl, o, ex, r, l, Some(&gd)).text
    };
    assert!(rnd(&ovs, &ex0, &base, "vi").contains("tìm tại hạ. Đạo hữu muốn hỏi"));

    let mut cap_dl = NpcDialogueLinesDef::default();
    let at = &mut cap_dl.address_table;
    at.insert("peer".into(), sl("you=đạo hữu|self=ấy"));
    let cap_sp = "accept={you} đến rồi. {you} ở đâu? {self} ẩn cư! {you} ấy sao?|accent={target} có khỏe không?";
    let cap_ov = ov_with(&cap_dl, &DialogueOverlayMeta::default(), "cap", cap_sp);
    let cap_t = cap_ov.en.as_ref().expect("cap");
    let mut r = base.clone();
    (r.verb, r.result, r.cast_key, r.param_text) = ("cap", "accept", "", "ứng viên");
    let out1 = text::render_dialogue_bilingual(cap_t, &r, "vi").text;
    let want1 = "Đạo hữu đến rồi. Đạo hữu ở đâu? Ấy ẩn cư! Đạo hữu ấy sao?";
    assert_eq!(out1, want1);
    r.result = "accent";
    let out2 = text::render_dialogue_bilingual(cap_t, &r, "vi").text;
    assert_eq!(out2, "Ứng viên có khỏe không?");

    let mut foe = base.clone();
    (foe.verb, foe.result, foe.band, foe.cast_key) = ("greet", "accept", "hostile", "");
    (foe.npc_name, foe.player_name, foe.realm_index) = ("Lu Sha", "Lin Feng", 1);
    foe.seed_key = "42:3:foe";
    let ft = rnd(&ovs, &ex0, &foe, "en");
    assert!(!ft.starts_with(',') && !ft.contains("  ") && !ft.contains(['{', '}']));

    let tc_sp = "collapse={vocative_lead}you dare block my path?|defaults={vocative_lead}{npc} ({realm}, {sect}) at {place} tells {player} about {history}, {rumour}, {target}, {item}, {lesson}.";
    let c_ovs = ov_with(ovs.en.as_ref().expect("en"), &ovs.en_meta, "tc", tc_sp);
    let mut cr = foe.clone();
    (cr.verb, cr.result) = ("tc", "collapse");
    assert_eq!(rnd(&c_ovs, &ex0, &cr, "en"), "You dare block my path?");
    (cr.result, cr.band, cr.npc_name, cr.player_name) = ("defaults", "warm", "", "");
    (cr.place_name, cr.param_text) = ("", "");
    let dt = rnd(&c_ovs, &ex0, &cr, "en");
    let vn = "lặng lẽ tu hành|nơi này|tán tu|đối phương|tu sĩ|luyện khí|tin tức gần đây|người ấy|món đồ này|tâm đắc";
    assert!(!has_any(&dt, vn) && !dt.contains(['{', '}']));

    let mut e_ovs = DialogueOverlays::default();
    (e_ovs.en, e_ovs.en_meta) = (Some(NpcDialogueLinesDef::default()), ovs.en_meta.clone());
    (foe.verb, foe.result, foe.npc_name) = ("missing_verb", "accept", "Ye Qing");
    assert_eq!(rnd(&e_ovs, &ex0, &foe, "en"), "Ye Qing gives a quiet nod.");
    let sub = text::substitute_tokens("Hello {player}.", &sl("player={npc}|npc=EVIL"));
    assert_eq!(sub, "Hello {npc}.");

    assert_eq!(gd.npc_interactions.verbs.len(), 36);
    let (rng, calm) = (GodotPcg32::from_seed(987_654), vec!["calm".to_owned()]);
    let before = rng.state();
    let mut ex = ex0;
    (ex.speaker_sect_name, ex.item_name) = ("Thanh Vân Tông", "Fire Mushroom");
    (ex.lesson_text, ex.history_text) = ("Sword Intent", "Core Formation");
    let mut vr = base;
    (vr.band, vr.cast_key, vr.traits, vr.npc_name) = ("warm", "", &calm, "Hàn Hạc");
    (vr.player_name, vr.realm_index, vr.param_text) = ("Lâm Phong", 1, "Chen Wuji");
    vr.seed_key = "77:4:p_npc";
    let (mut pairs, fb) = (0usize, ["accept".to_owned(), "refuse".to_owned()]);
    for (_, _, v) in gd.npc_interactions.verbs.iter() {
        let rks = if v.required_results.is_empty() {
            &fb[..]
        } else {
            &v.required_results
        };
        for rk in rks {
            (vr.verb, vr.result) = (&v.id, rk);
            let (e1, e2) = (rnd(&ovs, &ex, &vr, "en"), rnd(&ovs, &ex, &vr, "en"));
            let (v1, z1) = (rnd(&ovs, &ex, &vr, "vi"), rnd(&ovs, &ex, &vr, "zh_CN"));
            assert_eq!(e1, e2, "det {}.{}", v.id, rk);
            for t in [&e1, &v1, &z1] {
                assert!(!t.trim().is_empty() && !t.contains(['{', '}']), "{rk}: {t}");
            }
            pairs += 1;
        }
    }
    assert!(pairs >= 70 && rng.state() == before);
}
