//! Wave 6A Lane 3 (`T-086` + `T-110`) integration tests:
//! - Single-RPC `WikiView.category_counts` + `grand_total` across all 13 canonical categories
//! - `wants_cat` gated scans, universal pagination, global search, and server `sub_category`
//!   filtering across all 10 canonical `traits.json` categories and 7 item groups
//! - Full localized EN/VI/ZH-safe factual prose for all 151 NPC traits and all 50 formations
//! - Authoritative `guide/getting_started` onboarding entry in EN/VI/ZH matching live v2 mechanics
//! - Possessed-elder & First-Steps wire verification on `WorldSummaryView` + `PlayerHudSummaryView`

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use sim_api::{Command, Reply, ViewReq, WikiView, WireRequest};
use sim_core::OrdMap;
use sim_data::{DataVal, FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::views::story::{
    CANONICAL_TRAIT_CATEGORIES, build_wiki_index_filtered, wiki_category_counts,
};

type TestRes = Result<(), String>;

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

const ALL_13_CATEGORIES: [&str; 13] = [
    "art",
    "dao_node",
    "dao_way",
    "effect",
    "element",
    "formation",
    "glossary",
    "guide",
    "item",
    "realm",
    "sect",
    "tie",
    "trait",
];

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn post_cmd(host: &mut SimHost, command: Command, locale: &str) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode cmd reply: {e}"))
}

fn post_view(host: &mut SimHost, view: ViewReq, locale: &str) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode view: {e}"))?;
    serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode view reply: {e}"))
}

fn query_wiki(
    host: &mut SimHost,
    query: Option<&str>,
    category: Option<&str>,
    sub_category: Option<&str>,
    offset: Option<u32>,
    limit: Option<u32>,
    locale: &str,
) -> Result<WikiView, String> {
    let reply = post_view(
        host,
        ViewReq::WikiIndex {
            query: query.map(str::to_owned),
            category: category.map(str::to_owned),
            offset,
            limit,
            sub_category: sub_category.map(str::to_owned),
        },
        locale,
    )?;
    match reply {
        Reply::WikiIndex(w) => Ok(w),
        other => Err(format!("expected WikiIndex reply, got {other:?}")),
    }
}

fn load_y200_host(gd: Arc<GameData>) -> Result<SimHost, String> {
    let json = String::from_utf8(Y200.to_vec()).map_err(|e| format!("utf8: {e}"))?;
    let mut host = SimHost::new(20_261_230);
    host.attach_game_data(gd);
    let reply = post_cmd(&mut host, Command::ImportGodotJson { json }, "en")?;
    if !matches!(reply, Reply::WorldSummary(_)) {
        return Err(format!("import failed: {reply:?}"));
    }
    Ok(host)
}

#[test]
fn t086_single_rpc_category_counts_and_grand_total() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(42);
    host.attach_game_data(Arc::clone(&gd));

    // A single narrow RPC returns full category_counts across all 13 canonical categories.
    let view = query_wiki(&mut host, None, Some("guide"), None, Some(0), Some(5), "en")?;
    assert_eq!(view.total, 22);
    assert_eq!(view.entries.len(), 5);
    assert_eq!(view.offset, Some(0));
    assert_eq!(view.limit, Some(5));

    let counts = view
        .category_counts
        .as_ref()
        .ok_or("missing category_counts")?;
    assert_eq!(counts.len(), 13);
    let ref_counts = wiki_category_counts(Some(&gd));
    for cat in ALL_13_CATEGORIES {
        let got = counts.get(cat).copied();
        let expected = ref_counts.get(cat).copied();
        assert_eq!(got, expected, "category_counts mismatch for {cat}");
        assert!(got.unwrap_or(0) > 0, "expected non-zero count for {cat}");
    }
    assert_eq!(counts.get("trait").copied(), Some(151));
    assert_eq!(counts.get("formation").copied(), Some(50));
    assert_eq!(counts.get("tie").copied(), Some(11));
    assert_eq!(counts.get("guide").copied(), Some(22));

    let sum: u32 = counts.values().copied().sum();
    assert_eq!(view.grand_total, Some(sum));

    // Without GameData attached, returns empty counts cleanly.
    let empty_view = build_wiki_index_filtered(None, None, None, None, None, "en", None);
    assert_eq!(empty_view.total, 0);
    assert_eq!(empty_view.grand_total, Some(0));
    assert!(
        empty_view
            .category_counts
            .as_ref()
            .is_some_and(|m| m.is_empty())
    );
    Ok(())
}

#[test]
fn t086_gated_scans_universal_pagination_and_global_search() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(43);
    host.attach_game_data(Arc::clone(&gd));

    // Category-gated scan returns ONLY requested category and matches category_counts[cat]
    // across ALL 13 canonical categories (non-tautological live emission parity, RC-W6AR3-06).
    let mut emitted_grand_total = 0_u32;
    let mut first_counts = None;
    for cat in ALL_13_CATEGORIES {
        let w = query_wiki(&mut host, None, Some(cat), None, None, None, "en")?;
        let counts_map = w
            .category_counts
            .as_ref()
            .ok_or_else(|| format!("missing category_counts for {cat}"))?;
        let expected = counts_map
            .get(cat)
            .copied()
            .ok_or_else(|| format!("missing count for {cat}"))?;
        assert_eq!(w.total, expected, "total mismatch for {cat}");
        assert_eq!(w.entries.len() as u32, expected);
        assert!(
            w.entries.iter().all(|e| e.category == cat),
            "gated scan leaked foreign category into {cat}"
        );
        emitted_grand_total = emitted_grand_total.saturating_add(w.total);
        if first_counts.is_none() {
            first_counts = Some((counts_map.clone(), w.grand_total));
        }
    }
    let (counts_snapshot, grand_total_opt) = first_counts.ok_or("no categories checked")?;
    assert_eq!(
        grand_total_opt,
        Some(emitted_grand_total),
        "grand_total must equal sum of all 13 live emitted category totals"
    );
    assert_eq!(
        counts_snapshot.values().copied().sum::<u32>(),
        emitted_grand_total
    );

    // Edge cases (`RC-W6AR3-06`): limit clamping (0 -> 1, 999_999 -> 5_000), whitespace query,
    // mismatched category+sub_category, sub_category+query, formation grade_0..grade_4, UTF-8 search.
    let lim0 = query_wiki(&mut host, None, Some("guide"), None, Some(0), Some(0), "en")?;
    assert_eq!(lim0.limit, Some(1));
    assert_eq!(lim0.entries.len(), 1);
    let lim_hi = query_wiki(
        &mut host,
        None,
        Some("guide"),
        None,
        Some(0),
        Some(999_999),
        "en",
    )?;
    assert_eq!(lim_hi.limit, Some(5_000));
    assert_eq!(lim_hi.entries.len(), 22);

    let ws_q = query_wiki(
        &mut host,
        Some("   "),
        Some("guide"),
        None,
        None,
        None,
        "en",
    )?;
    assert_eq!(ws_q.total, 22);

    let mismatch = query_wiki(
        &mut host,
        None,
        Some("guide"),
        Some("personality"),
        None,
        None,
        "en",
    )?;
    assert_eq!(mismatch.total, 0);
    assert!(mismatch.entries.is_empty());
    assert_eq!(
        mismatch
            .category_counts
            .as_ref()
            .and_then(|m| m.get("guide").copied()),
        Some(22)
    );

    let sub_q = query_wiki(
        &mut host,
        Some("brave"),
        Some("trait"),
        Some("personality"),
        None,
        None,
        "en",
    )?;
    assert!(sub_q.entries.iter().any(|e| e.slug == "trait/brave"));
    assert!(
        sub_q
            .entries
            .iter()
            .all(|e| e.sub_category.as_deref() == Some("personality"))
    );

    let mut form_grade_sum = 0_u32;
    for g in 0..=4 {
        let gsub = format!("grade_{g}");
        let fg = query_wiki(
            &mut host,
            None,
            Some("formation"),
            Some(&gsub),
            None,
            None,
            "en",
        )?;
        assert_eq!(fg.sub_category.as_deref(), Some(gsub.as_str()));
        assert!(
            fg.entries
                .iter()
                .all(|e| e.sub_category.as_deref() == Some(gsub.as_str()))
        );
        form_grade_sum = form_grade_sum.saturating_add(fg.total);
    }
    assert_eq!(form_grade_sum, 50);

    for (q, loc) in [
        ("Trường Xà", "vi"),
        ("truong xa", "vi"),
        ("长蛇阵", "zh_CN"),
    ] {
        let hit = query_wiki(&mut host, Some(q), Some("formation"), None, None, None, loc)?;
        assert!(
            hit.entries.iter().any(|e| e.slug == "formation/truong_xa"),
            "UTF-8 query {q:?} ({loc}) failed to find formation/truong_xa"
        );
    }

    // Universal pagination across traits (151 entries in pages of 40) has zero overlaps/gaps.
    let mut seen = BTreeSet::new();
    let mut offset = 0_u32;
    let page_size = 40_u32;
    loop {
        let page = query_wiki(
            &mut host,
            None,
            Some("trait"),
            None,
            Some(offset),
            Some(page_size),
            "en",
        )?;
        assert_eq!(page.total, 151);
        assert_eq!(page.offset, Some(offset));
        assert_eq!(page.limit, Some(page_size));
        if page.entries.is_empty() {
            break;
        }
        for e in &page.entries {
            assert!(
                seen.insert(e.slug.clone()),
                "duplicate slug across pages: {}",
                e.slug
            );
        }
        offset = offset.saturating_add(page_size);
    }
    assert_eq!(seen.len(), 151);

    // Out-of-range offset returns empty entries while preserving total & category_counts.
    let oob = query_wiki(
        &mut host,
        None,
        Some("formation"),
        None,
        Some(999),
        Some(20),
        "en",
    )?;
    assert_eq!(oob.total, 50);
    assert!(oob.entries.is_empty());
    assert_eq!(
        oob.category_counts
            .as_ref()
            .and_then(|m| m.get("formation").copied()),
        Some(50)
    );

    // Global search across all categories finds entries in multiple categories + paginates cleanly.
    let global_all = query_wiki(&mut host, Some("sword"), None, None, None, None, "en")?;
    assert!(
        global_all.total >= 5,
        "expected multiple global matches for 'sword'"
    );
    let cats_found: BTreeSet<&str> = global_all
        .entries
        .iter()
        .map(|e| e.category.as_str())
        .collect();
    assert!(
        cats_found.len() >= 2,
        "global search for 'sword' should span >= 2 categories, got {cats_found:?}"
    );
    let global_p1 = query_wiki(
        &mut host,
        Some("sword"),
        Some("all"),
        None,
        Some(0),
        Some(3),
        "en",
    )?;
    let global_p2 = query_wiki(
        &mut host,
        Some("sword"),
        Some("all"),
        None,
        Some(3),
        Some(3),
        "en",
    )?;
    assert_eq!(global_p1.total, global_all.total);
    assert_eq!(global_p2.total, global_all.total);
    assert_eq!(global_p1.entries.len(), 3);
    assert_ne!(global_p1.entries[0].slug, global_p2.entries[0].slug);

    // `dao_do/node_{id}` alias query still resolves canonical `dao_node/{id}`.
    let node_alias = query_wiki(
        &mut host,
        Some("dao_do/node_0"),
        Some("dao_node"),
        None,
        Some(0),
        Some(10),
        "en",
    )?;
    assert!(
        node_alias.entries.iter().any(|e| e.slug == "dao_node/0"),
        "expected dao_do/node_0 alias to match dao_node/0"
    );
    Ok(())
}

#[test]
fn t086_server_sub_category_filtering_all_10_trait_categories_and_items() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(44);
    host.attach_game_data(Arc::clone(&gd));

    let expected_trait_counts = [
        ("personality", 37_u32),
        ("callings", 14_u32),
        ("fate", 4_u32),
        ("gained", 16_u32),
        ("upbringing", 12_u32),
        ("talent", 12_u32),
        ("path", 24_u32),
        ("lifestyle", 14_u32),
        ("health", 10_u32),
        ("coping", 8_u32),
    ];
    assert_eq!(CANONICAL_TRAIT_CATEGORIES.len(), 10);

    let mut sum_traits = 0_u32;
    for (sub, expected_n) in expected_trait_counts {
        assert!(CANONICAL_TRAIT_CATEGORIES.contains(&sub));
        let w = query_wiki(&mut host, None, Some("trait"), Some(sub), None, None, "en")?;
        assert_eq!(w.sub_category.as_deref(), Some(sub));
        assert_eq!(w.total, expected_n, "trait sub_category={sub}");
        assert_eq!(w.entries.len() as u32, expected_n);
        assert!(
            w.entries
                .iter()
                .all(|e| e.category == "trait" && e.sub_category.as_deref() == Some(sub)),
            "all entries under sub_category={sub} must tag sub_category"
        );
        sum_traits = sum_traits.saturating_add(w.total);
    }
    assert_eq!(sum_traits, 151);

    // Alias normalization + pagination on top of sub_category.
    let calling_alias = query_wiki(
        &mut host,
        None,
        Some("trait"),
        Some("calling"),
        Some(4),
        Some(5),
        "en",
    )?;
    assert_eq!(calling_alias.sub_category.as_deref(), Some("callings"));
    assert_eq!(calling_alias.total, 14);
    assert_eq!(calling_alias.entries.len(), 5);

    // `"all"` clears sub_category filter.
    let all_traits = query_wiki(
        &mut host,
        None,
        Some("trait"),
        Some("all"),
        None,
        None,
        "en",
    )?;
    assert_eq!(all_traits.sub_category, None);
    assert_eq!(all_traits.total, 151);

    // Server-side item sub_category filters partition the item catalog cleanly.
    let all_items = query_wiki(&mut host, None, Some("item"), None, None, None, "en")?;
    let mut item_sum = 0_u32;
    for sub in [
        "gear",
        "pills",
        "herbs",
        "materials",
        "talismans",
        "recipes",
        "treasures",
    ] {
        let w = query_wiki(&mut host, None, Some("item"), Some(sub), None, None, "en")?;
        assert_eq!(w.sub_category.as_deref(), Some(sub));
        assert!(
            w.entries
                .iter()
                .all(|e| e.category == "item" && e.sub_category.as_deref() == Some(sub)),
            "item sub_category={sub} mismatch"
        );
        item_sum = item_sum.saturating_add(w.total);
    }
    assert_eq!(
        item_sum, all_items.total,
        "sum of 7 item sub-categories must equal total item count"
    );
    Ok(())
}

#[test]
fn t086_all_151_traits_full_localized_factual_prose_no_stubs() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(45);
    host.attach_game_data(Arc::clone(&gd));

    let en = query_wiki(&mut host, None, Some("trait"), None, None, None, "en")?;
    let vi = query_wiki(&mut host, None, Some("trait"), None, None, None, "vi")?;
    let zh = query_wiki(&mut host, None, Some("trait"), None, None, None, "zh_CN")?;

    for (loc, view) in [("en", &en), ("vi", &vi), ("zh_CN", &zh)] {
        assert_eq!(view.total, 151, "locale={loc}");
        assert_eq!(view.entries.len(), 151, "locale={loc}");
        for entry in &view.entries {
            let line_count = entry.body_markup.lines().count();
            assert!(
                line_count >= 3,
                "trait {} in {loc} degraded to short stub ({line_count} lines): {:?}",
                entry.slug,
                entry.body_markup
            );
            assert!(
                entry
                    .sub_category
                    .as_deref()
                    .is_some_and(|c| CANONICAL_TRAIT_CATEGORIES.contains(&c)),
                "trait {} missing canonical sub_category: {:?}",
                entry.slug,
                entry.sub_category
            );
            if loc == "vi" {
                for bad in [
                    "Category:",
                    "Boon:",
                    "Cost:",
                    "Modifiers:",
                    "trait).",
                    " — ",
                ] {
                    assert!(
                        !entry.body_markup.contains(bad),
                        "VI trait {} leaked raw token {bad:?}: {}",
                        entry.slug,
                        entry.body_markup
                    );
                }
            } else if loc == "zh_CN" {
                for bad in ["Category:", "Boon:", "Cost:", "Modifiers:", "trait)."] {
                    assert!(
                        !entry.body_markup.contains(bad),
                        "ZH trait {} leaked raw token {bad:?}: {}",
                        entry.slug,
                        entry.body_markup
                    );
                }
                // `RC-W6AR3-03`: 0 comma-style `特质。` stub prefixes & 0 `"。 "` ASCII space joins.
                let first_line = entry.body_markup.lines().next().unwrap_or("");
                assert!(
                    !first_line.contains("特质。"),
                    "ZH trait {} leaked comma-style stub prefix: {first_line}",
                    entry.slug
                );
                assert!(
                    !entry.body_markup.contains("。 "),
                    "ZH trait {} joined sentences with ASCII space: {}",
                    entry.slug,
                    entry.body_markup
                );
            }
        }
    }

    // Spot-check representative traits across categories & locales.
    fn find_slug<'a>(w: &'a WikiView, slug: &str) -> Result<&'a sim_api::WikiEntryDto, String> {
        w.entries
            .iter()
            .find(|e| e.slug == slug)
            .ok_or_else(|| format!("missing {slug}"))
    }

    let brave_en = find_slug(&en, "trait/brave")?;
    let brave_vi = find_slug(&vi, "trait/brave")?;
    let brave_zh = find_slug(&zh, "trait/brave")?;
    assert!(brave_en.body_markup.contains("+4%") && brave_en.body_markup.contains("-1.6%"));
    assert!(brave_vi.body_markup.contains("Lợi thế:") && brave_vi.body_markup.contains("Hạn chế:"));
    assert!(brave_zh.body_markup.contains("增益:") && brave_zh.body_markup.contains("代价:"));
    assert!(
        brave_en.links.as_ref().is_some_and(|ls| ls
            .iter()
            .any(|l| l.key == "trait/cautious" && l.kind.as_deref() == Some("opposed"))),
        "trait/brave should link opposed trait/cautious"
    );
    assert_ne!(brave_en.body_markup, brave_vi.body_markup);
    assert_ne!(brave_en.body_markup, brave_zh.body_markup);
    assert_ne!(brave_vi.body_markup, brave_zh.body_markup);

    let spirit_en = find_slug(&en, "trait/spirit_eyed")?;
    assert!(spirit_en.body_markup.contains("World Cost:"));

    let scarred_en = find_slug(&en, "trait/scarred")?;
    assert!(scarred_en.body_markup.contains("Trigger:"));

    let qm_en = find_slug(&en, "trait/quick_minded")?;
    assert!(qm_en.body_markup.contains("T1") && qm_en.body_markup.contains("T3"));

    // `RC-W6AR3-03` spot-checks for previously leaked ZH comma stubs + authored CJK join.
    for (slug, expected_prefix) in [
        ("trait/alchemist", "命格职司特质"),
        ("trait/battle_hardened", "后天特质"),
        ("trait/demon_seeded", "罕见先天命格"),
    ] {
        let e = find_slug(&zh, slug)?;
        assert!(
            e.body_markup.starts_with(expected_prefix),
            "ZH {slug} should start with category overview {expected_prefix:?}, got: {}",
            e.body_markup
        );
    }
    let gambler_zh = find_slug(&zh, "trait/gambler")?;
    assert!(
        gambler_zh.body_markup.contains("。日常习性"),
        "ZH trait/gambler should join authored desc and overview with no ASCII space: {}",
        gambler_zh.body_markup
    );
    Ok(())
}

#[test]
fn t086_all_50_formations_full_localized_factual_prose_no_stubs() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(46);
    host.attach_game_data(Arc::clone(&gd));

    let en = query_wiki(&mut host, None, Some("formation"), None, None, None, "en")?;
    let vi = query_wiki(&mut host, None, Some("formation"), None, None, None, "vi")?;
    let zh = query_wiki(
        &mut host,
        None,
        Some("formation"),
        None,
        None,
        None,
        "zh_CN",
    )?;

    for (loc, view) in [("en", &en), ("vi", &vi), ("zh_CN", &zh)] {
        assert_eq!(view.total, 50, "locale={loc}");
        assert_eq!(view.entries.len(), 50, "locale={loc}");
        for entry in &view.entries {
            let line_count = entry.body_markup.lines().count();
            assert!(
                line_count >= 5,
                "formation {} in {loc} degraded to short stub ({line_count} lines): {:?}",
                entry.slug,
                entry.body_markup
            );
            assert!(
                entry.body_markup.contains("[[guide/combat_formations|"),
                "formation {} missing combat_formations guide link in {loc}",
                entry.slug
            );
            assert!(
                entry
                    .links
                    .as_ref()
                    .is_some_and(|ls| ls.iter().any(|l| l.key == "guide/combat_formations")),
                "formation {} missing structured guide link in {loc}",
                entry.slug
            );
            let leaf = entry.slug.strip_prefix("formation/").unwrap_or(&entry.slug);
            assert!(
                !entry.body_markup.contains(&format!("Trận đồ: {leaf}"))
                    && !entry.body_markup.contains(&format!("阵图：{leaf}"))
                    && !entry
                        .body_markup
                        .contains(&format!("Combat formation diagram: {leaf}")),
                "formation {} still emitting legacy 1-line stub in {loc}",
                entry.slug
            );
            if loc != "en" {
                for bad in [
                    "Grade:",
                    "Requirement:",
                    "Qi Reserve:",
                    "Taught By:",
                    "Node 1",
                ] {
                    assert!(
                        !entry.body_markup.contains(bad),
                        "{loc} formation {} leaked English label {bad:?}: {}",
                        entry.slug,
                        entry.body_markup
                    );
                }
            }
            // `RC-W6AR3-02`: 0 zero-indexed `N0` link endpoints across all 50 formations × 3 locales.
            for bad_n0 in ["N0→", "→N0", "N0↔", "↔N0"] {
                assert!(
                    !entry.body_markup.contains(bad_n0),
                    "{loc} formation {} rendered broken zero-indexed link {bad_n0:?}: {}",
                    entry.slug,
                    entry.body_markup
                );
            }
        }
    }

    // Spot-check starter formation `truong_xa` (Long Serpent Line / Trường Xà Trận / 长蛇阵).
    let tx_en = en
        .entries
        .iter()
        .find(|e| e.slug == "formation/truong_xa")
        .ok_or("missing truong_xa en")?;
    let tx_vi = vi
        .entries
        .iter()
        .find(|e| e.slug == "formation/truong_xa")
        .ok_or("missing truong_xa vi")?;
    let tx_zh = zh
        .entries
        .iter()
        .find(|e| e.slug == "formation/truong_xa")
        .ok_or("missing truong_xa zh")?;

    assert_eq!(tx_en.title, "Long Serpent Line");
    assert_eq!(tx_vi.title, "Trường Xà Trận");
    assert_eq!(tx_zh.title, "长蛇阵");
    // `RC-W6AR3-07`: clean grade phrasing (no duplicated "Grade: Grade 0" or awkward "品阶: 阶 0").
    assert!(tx_en.body_markup.contains("Grade: 0 · Max Lv 3"));
    assert!(!tx_en.body_markup.contains("Grade: Grade"));
    assert!(tx_zh.body_markup.contains("品阶: 第 0 阶 · 最高等级 3"));
    assert!(tx_en.body_markup.contains("Damage +14% (heavy)"));
    assert!(
        tx_en
            .body_markup
            .contains("Node 4 (-, Lv 3): Art Qi Cost +12%")
    );
    assert!(tx_en.body_markup.contains("N2→N1 (0.8s, L1)"));
    assert!(tx_vi.body_markup.contains("Sát thương +14% (trọng kích)"));
    assert!(tx_zh.body_markup.contains("伤害 +14% (重击)"));
    assert_ne!(tx_en.body_markup, tx_vi.body_markup);
    assert_ne!(tx_en.body_markup, tx_zh.body_markup);

    // `RC-W6AR3-02` spot-checks for `adj` link `"a"`/`"b"` keys (`quy_giap` & `cuu_cung`).
    let qg_en = en
        .entries
        .iter()
        .find(|e| e.slug == "formation/quy_giap")
        .ok_or("missing quy_giap en")?;
    assert!(
        qg_en.body_markup.contains("N1↔N2 (L1), N1↔N4 (L1)"),
        "formation/quy_giap adj links incorrect: {}",
        qg_en.body_markup
    );
    let cc_en = en
        .entries
        .iter()
        .find(|e| e.slug == "formation/cuu_cung")
        .ok_or("missing cuu_cung en")?;
    assert!(
        cc_en.body_markup.contains("N6↔N2 (L3)") && cc_en.body_markup.contains("N9↔N2 (L5)"),
        "formation/cuu_cung adj links incorrect: {}",
        cc_en.body_markup
    );
    Ok(())
}

#[test]
fn t110_guide_getting_started_accurate_v2_mechanics_across_locales() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(47);
    host.attach_game_data(Arc::clone(&gd));

    let mut bodies = Vec::new();
    for (loc, must_contain, must_exclude) in [
        (
            "en",
            vec![
                "Ten Thousand Daos",
                "[[glossary/mua|",
                "[[glossary/dao_do|",
                "[[glossary/dong_phu|",
                "[[glossary/dot_pha|",
                "Quests (J)",
            ],
            vec!["Tian Yuan Dao", "or Crafting", "glossary/linh_dien"],
        ),
        (
            "vi",
            vec![
                "Vạn Đạo Trường Sinh",
                "[[glossary/mua|",
                "[[glossary/dao_do|",
                "[[glossary/dong_phu|",
                "[[glossary/dot_pha|",
                "Nhiệm Vụ (J)",
            ],
            vec!["Thiên Nguyên Đạo", "hoặc Luyện Chế", "glossary/linh_dien"],
        ),
        (
            "zh_CN",
            vec![
                "万道长生",
                "历练",
                "[[glossary/mua|",
                "[[glossary/dao_do|",
                "[[glossary/dong_phu|",
                "[[glossary/dot_pha|",
                "任务（J）",
            ],
            vec!["天元大道", "或炼制", "glossary/linh_dien"],
        ),
    ] {
        let guides = query_wiki(&mut host, None, Some("guide"), None, None, None, loc)?;
        assert_eq!(guides.total, 22, "locale={loc}");
        assert_eq!(
            guides.entries[0].slug, "guide/getting_started",
            "getting_started should lead the Guides chapter ({loc})"
        );

        let searched = query_wiki(
            &mut host,
            Some("getting_started"),
            None,
            None,
            None,
            None,
            loc,
        )?;
        let entry = searched
            .entries
            .iter()
            .find(|e| e.slug == "guide/getting_started")
            .ok_or_else(|| format!("global search failed to find guide/getting_started ({loc})"))?;
        for needle in must_contain {
            assert!(
                entry.body_markup.contains(needle),
                "guide/getting_started ({loc}) missing {needle:?}: {}",
                entry.body_markup
            );
        }
        for banned in must_exclude {
            assert!(
                !entry.body_markup.contains(banned),
                "guide/getting_started ({loc}) must not contain {banned:?}: {}",
                entry.body_markup
            );
        }
        assert!(
            entry.links.as_ref().is_some_and(|ls| ls.len() >= 4),
            "guide/getting_started ({loc}) should expose related guide links"
        );
        bodies.push(entry.body_markup.clone());
    }
    assert_ne!(bodies[0], bodies[1]);
    assert_ne!(bodies[0], bodies[2]);
    assert_ne!(bodies[1], bodies[2]);
    Ok(())
}

fn extract_inline_link_targets(markup: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut rest = markup;
    while let Some(start) = rest.find("[[") {
        let after = &rest[start + 2..];
        let Some(end) = after.find("]]") else {
            break;
        };
        let inside = &after[..end];
        let target = inside.split('|').next().unwrap_or("").trim();
        if !target.is_empty() {
            out.push(target.to_owned());
        }
        rest = &after[end + 2..];
    }
    out
}

#[test]
fn rc_w6ar3_01_all_guides_ties_formations_cross_links_resolve_with_zero_self_links() -> TestRes {
    let gd = shared_gd()?;
    let mut host = SimHost::new(48);
    host.attach_game_data(Arc::clone(&gd));

    // Build complete set of live 13-category slugs + glossary bare IDs.
    let mut all_slugs = BTreeSet::new();
    for cat in ALL_13_CATEGORIES {
        let w = query_wiki(&mut host, None, Some(cat), None, None, None, "en")?;
        for e in w.entries {
            all_slugs.insert(e.slug);
        }
    }
    let glossary_ids: BTreeSet<String> = gd.glossary.iter().map(|(_, _, g)| g.id.clone()).collect();

    let verify_entries = |label: &str, entries: &[sim_api::WikiEntryDto]| -> TestRes {
        for e in entries {
            for target in extract_inline_link_targets(&e.body_markup) {
                assert_ne!(
                    target, e.slug,
                    "{label}: self-link [[{target}]] inside {}",
                    e.slug
                );
                if target.contains('/') {
                    assert!(
                        all_slugs.contains(&target),
                        "{label}: broken inline link [[{target}]] in {}",
                        e.slug
                    );
                } else {
                    assert!(
                        glossary_ids.contains(&target),
                        "{label}: broken bare glossary link [[{target}]] in {}",
                        e.slug
                    );
                }
            }
            if let Some(links) = &e.links {
                for l in links {
                    assert_ne!(
                        l.key, e.slug,
                        "{label}: structured self-link {} inside {}",
                        l.key, e.slug
                    );
                    assert!(
                        all_slugs.contains(&l.key),
                        "{label}: broken structured link {} in {}",
                        l.key,
                        e.slug
                    );
                }
            }
        }
        Ok(())
    };

    for loc in ["en", "vi", "zh_CN"] {
        for cat in ["guide", "tie", "formation"] {
            let w = query_wiki(&mut host, None, Some(cat), None, None, None, loc)?;
            verify_entries(&format!("{loc}/{cat}"), &w.entries)?;
        }
        // Static no-overlay fallback check (`WIKI_GUIDE_SPECS` with empty `l10n_overlays`).
        let no_overlay = GameData::empty();
        let fallback_guides = build_wiki_index_filtered(
            None,
            Some("guide"),
            None,
            None,
            None,
            loc,
            Some(&no_overlay),
        );
        assert_eq!(fallback_guides.total, 22);
        verify_entries(&format!("fallback/{loc}/guide"), &fallback_guides.entries)?;
    }
    Ok(())
}

#[test]
fn rc_w6ar3_05_artifact_bases_malformed_id_count_and_emission_parity() -> TestRes {
    let mut gd = (*shared_gd()?).clone();
    let orig_items = wiki_category_counts(Some(&gd))
        .get("item")
        .copied()
        .ok_or("missing item count")?;

    let mut missing_id = OrdMap::new();
    missing_id.insert("name".to_owned(), DataVal::Str("Nameless".to_owned()));
    let mut empty_id = OrdMap::new();
    empty_id.insert("id".to_owned(), DataVal::Str(String::new()));
    empty_id.insert("name".to_owned(), DataVal::Str("Empty".to_owned()));
    gd.items_artifacts
        .bases
        .push(DataVal::Map(Box::new(missing_id)));
    gd.items_artifacts
        .bases
        .push(DataVal::Map(Box::new(empty_id)));

    let counts = wiki_category_counts(Some(&gd));
    assert_eq!(counts.get("item").copied(), Some(orig_items));

    let view = build_wiki_index_filtered(None, Some("item"), None, None, None, "en", Some(&gd));
    assert_eq!(view.total, orig_items);
    assert_eq!(
        view.category_counts
            .as_ref()
            .and_then(|m| m.get("item").copied()),
        Some(orig_items)
    );
    let expected_grand: u32 = view
        .category_counts
        .as_ref()
        .ok_or("missing category_counts")?
        .values()
        .copied()
        .sum();
    assert_eq!(view.grand_total, Some(expected_grand));
    assert!(
        !view.entries.iter().any(|e| e.slug == "artifact_base/"),
        "malformed empty-id artifact_base/ must never be emitted"
    );
    Ok(())
}

#[test]
fn t110_possessed_elder_and_first_steps_wire_verification() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(gd)?;

    // 1. Verify FirstSteps frontend persistence is ADR-0007 sim_hash-pure on WorldSummaryView.
    let ws0 = match post_view(&mut host, ViewReq::WorldSummary, "en")? {
        Reply::WorldSummary(w) => w,
        other => return Err(format!("expected WorldSummary, got {other:?}")),
    };
    let mut next_fe = ws0.frontend.clone();
    next_fe.first_steps_done = vec!["focus".to_owned(), "market".to_owned()];
    let _ = post_cmd(
        &mut host,
        Command::UpdateFrontend { frontend: next_fe },
        "en",
    )?;
    let ws1 = match post_view(&mut host, ViewReq::WorldSummary, "en")? {
        Reply::WorldSummary(w) => w,
        other => {
            return Err(format!(
                "expected WorldSummary after frontend, got {other:?}"
            ));
        }
    };
    assert_eq!(
        ws1.sim_hash, ws0.sim_hash,
        "first_steps_done must be sim_hash-pure"
    );
    assert_eq!(
        ws1.frontend.first_steps_done,
        vec!["focus".to_owned(), "market".to_owned()]
    );

    // 2. Find a living Foundation+ elder (`realm_index >= 1`), detach, enable sandbox, and possess.
    let elder_id = host
        .db()
        .people
        .iter()
        .find(|(_, p)| {
            p.alive
                && !p.is_beast
                && p.realm_index >= 1
                && p.cast_compacted != Some(true)
                && p.compacted != Some(true)
                && !p.name.trim().is_empty()
                && p.extras.get("ascended").and_then(|v| v.as_bool()) != Some(true)
                && p.id != ws1.player_id.as_deref().unwrap_or("")
        })
        .map(|(_, p)| p.id.clone())
        .ok_or("expected at least one living realm >= 1 elder in Y200 fixture")?;

    let detach_rep = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
        "en",
    )?;
    assert!(
        matches!(detach_rep, Reply::ActionAck { .. }),
        "detach failed: {detach_rep:?}"
    );
    let sb_rep = post_cmd(&mut host, Command::EnableSandboxMode, "en")?;
    assert!(
        matches!(sb_rep, Reply::ActionAck { .. }),
        "sandbox enable failed: {sb_rep:?}"
    );
    let pos_rep = post_cmd(
        &mut host,
        Command::PossessNpc {
            person_id: elder_id.clone(),
        },
        "en",
    )?;
    assert!(
        matches!(pos_rep, Reply::ActionAck { .. }),
        "possess elder failed: {pos_rep:?}"
    );

    // 3. Existing per-tick HUD views expose possessed-elder realm_index >= 1 with zero redundant fields.
    let ws2 = match post_view(&mut host, ViewReq::WorldSummary, "en")? {
        Reply::WorldSummary(w) => w,
        other => return Err(format!("expected WorldSummary, got {other:?}")),
    };
    assert!(!ws2.observer_mode);
    assert_eq!(ws2.player_id.as_deref(), Some(elder_id.as_str()));

    let hud = match post_view(
        &mut host,
        ViewReq::PlayerHudSummary { person_id: None },
        "en",
    )? {
        Reply::PlayerHudSummary(h) => h,
        other => return Err(format!("expected PlayerHudSummary, got {other:?}")),
    };
    assert_eq!(hud.person_id, elder_id);
    assert!(
        hud.realm_index >= 1,
        "possessed elder must expose realm_index >= 1 on PlayerHudSummaryView"
    );
    Ok(())
}
