# Phase C Independent Review — Claude Opus 5.5 (High)

**Date:** 2026-12-12
**Reviewer:** independent code, lore and content reviewer (read-only on game files)
**Scope:** Phase C lanes C1–C6 as implemented in the working tree on top of `c9ffe10bf`
**Method:** I read every new or changed C1 code path in full (`evergreen_world_cycles.gd`, and the C1 hunks of `sect_politics.gd`, `world_ticker_demographics.gd`, `families.gd`, `interaction_service.gd`, `world_builder.gd`, `game_query.gd`, `query_market.gd`, `market_window.gd`, `places_panel.gd`). I traced callers into `WorldDB`, `GameSession.sync_player`, `Character.to_dict`, `quest_generator`/`quest_service`, `Loc.render_chronicle`, the S2/S3 ticker pipeline and `world_money`. I ran `python -I` audits over every C2–C6 data file and both locale overlays, and ran `python -I tools/run-tests-balanced.py` on the three Phase C suites: **22/22 cases pass**. That pass is weaker than it looks; see P1-2.

---

## Verdict: **PASS WITH FIXES**

| Tier | Count |
|---|---:|
| P0 | **0** |
| P1 | **2** |
| P2 | **8** |
| P3 | **12** |

No crash, save corruption or hard soft-lock was found. The two P1s are features the code claims, and the tests certify, that do not work in the real game.

- The player cannot actually be released from a collapsed sect.
- The quest re-homing never runs against real quest records.

The C2–C6 data is in good shape. I found one kin-direction error and one canon naming split that needs a ruling.

---

## Swarm fix list: verified status

| Swarm # | Item | Status |
|---|---|---|
| P0-1 | 10 `history.*` templates missing | **Fixed.** All 10 are present in `l10n/{en,vi}/world_generation.json` (bare and `history.` keys) and in `assets/l10n/ui/{en,vi}.po` (e.g. `en.po:16606`). Placeholders match the emitters (see the table below). |
| P1-2 | Courtship-arc protection + same-surname guard | **Fixed.** `_COURTSHIP_ARC_PROTECTED_KEYS` (24 keys) plus runtime merge from `cast_life_events.json`. `Families.shares_surname` (single + compound surnames + `clan_id`) is used in both the worldgen and annual passes. |
| P1-3 | 69/148 `grandparent_of` mislabels | **Fixed.** Now 45 `grandparent_of`. Every swarm example is retagged (`cat_luu_quang→cat_doan_nhac` is `parent_of`, `cat_doan_nhac→cat_tinh_chuy` is `extended_kin`, and so on). One new direction error remains (P2-7). |
| P1-4 | Ôn↔Tưởng rivalry, asymmetric Lục→Vương, clan l10n | **Fixed.** `on`/`tuong` are now `allied_clans`, `vuong.rival_clans` includes `luc`, and `clan.*` overlays exist 9/9 in EN and VI. |
| P1-5 | Dead data silos | **Fixed.** The `world_history.features` duplicate is removed, `clan_id` is passed through (`world_builder.gd:1668`) and read by the ripple, `grand_auctions` is read by the evergreen auction, and black markets and features are surfaced in the market and places UI. Partial: P2-5 and P2-6. |
| P1-6 | `di nguyện thầy` | **Fixed** (`di nguyện cố viện chủ`). |
| P2-7 | `swe_c2` overlay parity | **Fixed.** All 42 `SWE-c2-*` chronicle ids resolve in both overlays. |
| P3-8 | `viên tịch` | **Fixed.** No occurrences remain in `swe_c2_*`. |
| P3-9 | Bare "Nascent Soul" | **Fixed:** "Nascent Soul (Nguyên Anh)". |
| P3-10 | `Bắc Thần Ước` → `Minh Ước` | **Applied, but the premise is contested.** See P3-1. |

### Chronicle placeholder contract (C1)

| Key | Template uses | Emitter provides | Result |
|---|---|---|---|
| `evergreen_secret_realm` | year, site, region, ruling_sect, winner | all | OK |
| `evergreen_beast_tide` | year, region, place, ruling_sect | all | OK, but the mode is lost (P2-1) |
| `evergreen_grand_auction` | year, auction_venue, place, region, host_sect, co_host_sect | all | OK (P3-4) |
| `evergreen_sect_tournament` | year, host_sect, place, winner | all | OK |
| `evergreen_prodigy_wave` | year, prodigy_names | all | OK |
| `tick_npc_marriage` | a, b, place | all | OK |
| `sect_fallen` | s1 | `_check_fall` gives s1 | OK |
| `sect_minor_collapsed` | year, s1 | all | OK |
| `vassal_splinter_switch` | year, s1, s2, s3 | all | OK |
| `vassal_splinter_independent` | year, s1, s2 | all | OK |

No missing keys and no raw placeholders. Proper nouns pass through as Hán-Việt, as intended. `test_all_ten_c1_chronicle_keys_render_clean_en_and_vi_without_raw_vi_fallback` covers this and passes.

---

## P0 — None

---

## P1 — Must fix

### P1-1 · Releasing the player from a collapsed minor sect is undone the same season
- **Where:** `src/gameplay/sects/sect_politics.gd:2660-2668` (release loop) and `:2556` (vitality-collapse route), together with `src/gameplay/session/game_session.gd:604-617` (`sync_player`) and `src/gameplay/character/character.gd:337-415` (`to_dict`).
- **Root cause:**
  - `_collapse_minor_sect` clears `sect_id` and sets `former_sect_id` on the player's **WorldDB record**.
  - The session's authoritative player is the `Character` object `player`.
  - After `ticker.tick()`, `end_season` pulls back only `tie_rows` and then calls `sync_player()`. That rebuilds the whole people record from `player.to_dict()`.
  - The stale `sect_id` is written back, so the player is again a member of a sect whose `status == "fallen"`.
  - `former_sect_id` is dropped, because `to_dict` has no such field.
- **Reachability:** the extinction route is guarded (`:2553 ... and not player_here`), but the **vitality route (`:2556`) has no `player_here` guard**. A player in a weak minor sect (no Trúc Cơ+ NPCs, treasury ≤ 0 or `collapsing` for 8 seasons) triggers it. Nothing in `game_session.gd` handles a player whose sect is fallen.
- **Same root cause, smaller:** `Families.apply_widow_transition` writes `marital_status = "widowed_open"`, `late_spouse` and `late_dao_lu` onto the player's db record (`families.gd:170-189`). `to_dict` carries none of these fields, so they are erased at the next `sync_player`.
- **Why the test is green:** `test_emergent_minor_sect_collapse_...` checks the db record directly and never runs a `GameSession` season.
- **Why P1, not P0:** `SectMembers.leave()` (`sect_members.gd:319-342`) has no sect-status check, so the player can still leave the dead sect by hand. It is not a hard soft-lock. Until they leave, sect-scoped UI and missions point at a fallen sect.
- **Minimal fix:**
  - **(a)** In `_collapse_minor_sect`, do not edit the player's db record. Record the player in the result (e.g. `SectPolitics.last_released_player_sect = sid`). After `ticker.tick()` in `end_season`, call `sect_members.leave(player, false)`. With `desert = false` it costs no standing; it only erases the player from `members` and clears `sect_id`/`sect_rank`. Then set a new `Character.former_sect_id` before `sync_player()`.
  - **(b)** Give the widow fields a home on `Character` (`marital_status`, `late_spouse`, `late_dao_lu`, serialized in `to_dict`/`from_dict`), or have `sync_player` carry them over from `old` the same way it already carries `death_year` and `cast_key`.
  - **(c)** Add a session-level regression test (collapse, then `end_season`, then assert `session.player.sect_id == ""`). Watch it fail first.

### P1-2 · Quest re-homing is dead code in production, and the test fixture invents the schema
- **Where:** `src/gameplay/sects/sect_politics.gd:2671-2687`; fixture at `tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:361-363`, assertion at `:414`.
- **Root cause:**
  - The loop filters on `q.get("status")` and rewrites `q["sect_id"]`.
  - Real quest records (`quest_generator.gd:295-325`) store their lifecycle in **`state`** (`"offered"`, `"active"`, …) and have **no `sect_id`** field, only `offerer_sect_id`.
  - So `qst` is always `""` and every real quest is skipped.
  - The test seeds a hand-made quest with `"status": "active", "sect_id": ...`. It passes against a schema production never writes.
- **Actual player impact (no soft-lock):**
  - Sect-offered quests reach the existing orphan path (`quest_service.gd:1830-1857`). They become **orphaned**, or are **dropped** when `_orphan_has_solvent_payer` (`:1993`) finds no payer. The collapse moved the sect treasury away, so payment then depends only on the offering person being alive or having an estate.
  - Board quests (`offer_kind == "board"`) whose `offerer_sect_id` is the fallen sect are not orphaned at all.
  - The "re-homed to suzerain" behaviour claimed in the doc comment, the swarm review and the test never happens.
- **Minimal fix:**
  - Filter on `str(q.get("state", ""))` in `["offered", "active"]`.
  - Rewrite only `offerer_sect_id`, plus `offerer_id` when `offer_kind == "board"`, because `quest_generator.gd:302` stores the sect id there.
  - If `active_lord_id == ""`, leave the quest alone and let `quest_service`'s orphan rule handle it. Re-homing to `""` would strand the payer.
  - Rebuild the test fixture with `QuestGenerator`, or copy the real record shape, and watch the assertion fail before the fix.

---

## P2 — Should fix

### P2-1 · Templates flatten the evergreen chronicles: Demonic Incursions are printed as Beast Tides
- **Where:** `src/gameplay/world/evergreen_world_cycles.gd:515` (`mode`), `:271-288` (fallen-sect / relic / previous-winner variants), `:1009-1013`; templates at `l10n/{en,vi}/world_generation.json` and `assets/l10n/ui/{en,vi}.po:16606-16616`.
- **Root cause:**
  - `render_chronicle` prefers `text_key`, and templates now exist in both locales, so the branching raw VI `text` is never shown in **either** locale.
  - The single `history.evergreen_beast_tide` template always says "Beast Tide (Thú Triều)", even when `mode == "demonic_incursion"`. The raw text says "Ma Kiếp xâm nhiễu".
  - The fallen-sect ruin opening, the relic rumour (`relic`), and the previous-winner and previous-region memory are also lost. That memory was the point of the "chronicle memory" design (file header, lines 7-9).
- **Fix:** add `history.evergreen_demonic_incursion` and emit it when `mode == "demonic_incursion"`. Add `history.evergreen_secret_realm_ruin` for the `fallen_sect` case. Add optional suffix keys (`history.evergreen_relic_rumour {relic}`, `history.evergreen_previous_winner {previous_winner}`), stored in a `text_suffix_keys` array, or emit them as separate short events.

### P2-2 · A collapsed minor sect still holds its non-HQ territory
- **Where:** `src/gameplay/sects/sect_politics.gd:2690-2698`.
- **Root cause:** only the HQ place's `holder` is reassigned. In the shipped data, **358 places** have a minor sect as `holder` (`world_continent.json`, about 8 per minor), and they keep pointing at the fallen sect.
  - `world_money.gd:1159-1172` degrades gracefully, because an inactive holder routes output to the market.
  - The places panel `holder_name` (`game_query.gd`, `known_places`) still names a dead sect. Other `place.holder` readers (`quest_board`, `quest_generator`, `event_conditions`, `map_change`) were not traced individually.
- **Note:** this mirrors a pre-existing gap in `_check_fall` for Great Sects, but the emergent rule makes it routine after 1250.
- **Fix:** in `_collapse_minor_sect`, loop `db.all("places")` and set `holder = active_lord_id` where `holder == sid` (and `territory` likewise). Then call `ProvinceBuildings.invalidate_bills(db)`, which is already called.

### P2-3 · Widow transition is missed when the player slays a quest adversary, which locks the survivor as "married" forever
- **Where:** `Families.apply_widow_transition` is called only from `world_ticker_demographics._bereave` (`:268`, reached by `npc_death` and `bereave_close_ties`) and `sect_politics._war_losses` (`:2024`). NPC death paths that bypass both:
  - `quest_service.gd:2345-2390` `_kill_adversary_at_knockout`. This is a primary kill path: it settles the purse, sets `alive = false` and calls `InteractionService.on_npc_death`, but never calls `npc_death` or `bereave_close_ties`.
  - `event_resolver.gd:694`. Only the fallback taken when `kill_npc_fn` is unset (it is cleared in `game_session.gd:8960`). The normal route `_kill_npc_from_event` goes through `ticker.npc_death` and is fine.
  - `quest_service.gd:898` is a post-hoc hook called after `npc_death`, so it is **not** a gap.
- **Consequence:** the survivor keeps `marital_status == "married"`. The new procedural marriage pass treats `ms == "married"` as already married (`has_spouse`), even though `Ties.dao_lu_of` filters out dead partners. That NPC can never remarry, and is counted as married toward the 30 % target share.
- **Fix:** call `Families.apply_widow_transition(_gd, _db, adv_rec)` in `_kill_adversary_at_knockout` (and in the resolver fallback). Alternatively, compute `has_spouse` only from `Ties.dao_lu_of(...) != ""` and treat a stale `"married"` with no living đạo lữ as `widowed_open`.

### P2-4 · The emergent splinter supersedes the existing vassal rebellion mechanic, and the doc is wrong
- **Where:** `src/gameplay/sects/sect_politics.gd:2591`, `:2745-2757`.
- **Root cause:**
  - The gate is `(lord_at_war or lord_crisis or reg_crisis) or crit_s >= EMERGENT_SPLINTER_SEASONS (2)`, so **every** vassal at loyalty ≤ 15 splinters by its second season regardless of crisis. The docstrings say "on critically low loyalty during war/crisis".
  - The rival-lord filter accepts any Great Sect with attitude toward the vassal ≥ -10, or any rival of the lord. The base `_loyalty` switch needs `seek_attitude` ≥ 20 (`sects_members.json:404`).
  - `_loyalty` and `_maybe_rebel` run first each season, but a defiant vassal that neither found a lord nor won the `rebel_odds` roll can be pre-empted by a peaceful splinter after 1250, instead of reaching a rebellion war.
  - The independent branch writes `loyalty_state = "independent"`. The shipped data has **0 lordless minors**, so this is a brand-new runtime state that `loyalty_state()` never produces. `sect_economy.gd:323` and `world_money.gd:2040` skip lordless sects safely, and `pay_by_state` has no entry for it.
- **Fix:** make the gate `(lord_at_war or lord_crisis or reg_crisis) and crit_s >= 1`, or `or crit_s >= 6`, so that crisis is what drives it. Reuse `c.seek_attitude` for the rival filter. Set `loyalty_state` to a state `loyalty_state()` can produce, or add `"independent"` to `pay_by_state`. Correct the docstring.

### P2-5 · Inline `_vi`/`_en` strings bypass the l10n overlay pipeline
- **Where:** `src/gameplay/session/query_market.gd:570-620`, `src/gameplay/session/game_query.gd:1182-1260` (duplicated logic), `evergreen_world_cycles.gd:712-721`.
- **Root cause:** black-market names, lore and opening conditions, and auction venue names and themes, are picked with a hand-rolled `is_vi` branch over `economy.json` fields instead of `Loc.resolve_data` overlays.
  - zh_CN (machine-synced from overlays per `.claude/rules/l10n-zh-sync.md`) will always show English here.
  - The pseudo-locale transform is skipped.
  - Two copies of the same resolver can drift apart.
- **Fix:** move `black_markets.hubs[*]` and `grand_auctions.venues[*]` text into `l10n/{en,vi}/economy.json` records (`black_market.<id>`, `grand_auction.<place_id>`). Resolve them with the provider's `resolve_optional_data`, as `_place_features_info` already does for features. Keep one shared helper.

### P2-6 · `grand_auctions` schedule fields and `host_sect` are ignored
- **Where:** `src/gameplay/world/evergreen_world_cycles.gd:617-769`.
- **Root cause:**
  - Only `name_vi/en`, `theme_vi/en` and `co_host_sect` are read.
  - `circuit_period_years`, each venue's `season`/`year_offset` and `flagship` are unused. The auction fires only in Spring on the evergreen 25-40-year cadence and rotates by sorted place id.
  - Venue `host_sect` is ignored in favour of the region holder (`_ruling_sect_for_place`). If the holder ever equals `co_host_sect`, the line reads "hosted by X alongside X".
- **Fix:** either use `host_sect` when that sect is active (falling back to the region holder) and pick the venue from `flagship`/`year_offset` order, or trim the unused schedule fields from `economy.json` and its `_doc`, so the data does not promise a calendar the code does not run.

### P2-7 · Kin direction error: `khuc_lao_dieu → khuc_tich_ba` is `parent_of`, but the prose says grandfather
- **Where:** `assets/data/world_history.json` `ties` (kind `kin`).
- **Evidence:** `khuc_tich_ba` (born 1183) has the role "Outer disciple; rows for her **grandfather** the isle's ferryman". `khuc_lao_dieu` (born 1140) is "Ferryman to the Evening Isle".
- **Fix:** change `relation` to `grandparent_of`. This was the only prose contradiction among 430 kin ties in my automated pass. The three 290–360-year `parent_of` gaps (`kieu_man_lau`, `huong_da_dang`, `manh_da_vu`) are confirmed by their prose.

### P2-8 · New tuning constants are hardcoded, against the data-driven rule
- **Where:**
  - `evergreen_world_cycles.gd:42-80` (`CYCLE_SCHEDULE`, `PRODIGY_MAX_AGE`/`COUNT`, plus inline `+25.0` reputation, `-4.0` loyalty, `abs_season + 8`)
  - `sect_politics.gd:29-32` (`EMERGENT_*`)
  - `world_ticker_demographics.gd:10-14` (`PROC_MARRIAGE_*`)
  - `families.gd:14-15` (`WORLDGEN_MARRIAGE_*`)
  - `interaction_service.gd:2805` (ripple 0.25, cap 6)
- **Root cause:** this violates `.claude/rules/gameplay-code.md` ("ALL gameplay values MUST come from external config"). Every other politics knob already lives in `sects_members.json`.
- **Fix:** move them into `sects_members.json` (`emergent`), `world_generation.json` (`marriage`, `evergreen_cycles`) and `npc_interactions.json` (`clan_ripple`), read through `_cfg(gd)` with the current values as defaults.

---

## P3 — Polish

1. **`Bắc Thần Ước` vs `Bắc Thần Minh Ước` canon split. It needs a ruling, not a blind fix.** Before Phase C, `world_history.json` used `Bắc Thần Ước` 19 times and `Minh Ước` 0 times. The new `swe_c2_11` also uses `Bắc Thần Ước`. `great_projects.json` and, after the swarm fix, `tribulation_bosses.json` use `Minh Ước`. `events_stories.json` mixes them (5 and 12). The swarm's P3-10 assumed `Minh Ước` is canonical. The world history says otherwise. **Fix:** record one form in `glossary.json` and align all files to it.
2. **"Cửu Châu" vs "Thiên Nguyên".** The EN and VI prodigy template (`en.po:16615`) and the evergreen fallbacks (`evergreen_world_cycles.gd:249`, `:707`, `:1009`) call the continent "Cửu Châu". Authored world data never does (0 hits in `world_history`, `world_continent` and `glossary`). The C4 black-market lore says "across Thiên Nguyên". The `Cửu Châu` uses in `world_ticker.gd:1486`, `:1517` and `:1549` and `event_resolver.gd:2153` are pre-existing. **Fix:** pick one continent name in the glossary and use it in the template and fallbacks.
3. **Raw Vietnamese in the EN UI.** `ui.places.black_market_badge` has the EN msgstr "Hắc Thị" (`en.po:16637`). The EN banner also reads "Black Market (Hắc Thị): Night Rain Black Market (Dạ Vũ Hắc Thị) — …", which repeats "Black Market" three times. **Fix:** EN pill "Black Market". Banner `{p0} — {p1}`, with the annotation carried by the name alone.
4. **The EN auction template doubles the term.** "{auction_venue} — a Continental Grand Auction (Đấu Giá Hội) —" renders as "Vật Hoa Mật Liêm Đấu Giá Hội — a Continental Grand Auction (Đấu Giá Hội) —". `auction_venue_en` is emitted but unused. **Fix:** use `{auction_venue_en} ({auction_venue})` or drop the middle gloss.
5. **The market banner keeps its old language after a locale switch.** `market_window.gd:176-184` `refresh_locale` re-shows the cached `view`, whose `black_market_name`/`_lore`/`_opening` were resolved in the old locale by `query_market.gd`. The `_t` chrome updates; the banner text does not until the view is re-fetched. Re-query `market_view` in `refresh_locale`, or resolve the hub text in the window via `_t` and overlays.
6. **Two lead actors may not live to their primary branches.** `swe_c2_06` (`tao_mo_tu`, Trúc Cơ at the start, age 224 by 1304, against a realm lifespan of 200) and `swe_c2_14` (`bach_ngung_lo`, Luyện Khí, age 156 by 1338, lifespan 120) fall back to `fallback_actor` unless they break through first. The fallback is complete, so this is content reach, not breakage. Confirm in a long simulation, or move the year earlier.
7. **The procedural marriage age-gap guard is an `and`** (`world_ticker_demographics.gd:1001`). A pair is skipped only when the age gap is over 45 **and** the realm gap is over 1. A 24-year-old and a 110-year-old in the same realm pass, limited only by the elderly-visage filter. If a hard cap is intended, use `or`, or scale the gap by realm lifespan.
8. **Region-scoped features bloat tooltips.** Features without a `place_id` (`chiet_kich_nguyen`, `van_cot_trung`, the 3 caves) attach their full ~400-character lore to **every** place row in regions 9, 14, 15 and 19 (`places_panel.gd:1462-1473`). Show only the name and gloss on rows, and keep the lore for the place detail view.
9. **The clan ripple scans every living person** (`interaction_service.gd:2848`, `living_raw()` with 5,000+ people) on each interaction with |Δ| ≥ 6 against a clan NPC. It then always picks the 6 lowest-id members, so the same few clan members absorb every ripple. Index clan members once (at build time, or with a lazily cached `clan_id → ids` map). Pick the 6 by keyed hash per interaction, or by tie strength.
10. **Redundant event mutation.** `evergreen_world_cycles.gd:1147-1150` (and the copies in `sect_politics` and `world_ticker_demographics`) re-fetches the event after `log_event` and writes `text_key`/`text_params` at the top level. `data` already carries both, and `render_chronicle` reads either. This duplicates `text_params` in every save. Remove the post-write.
11. **Templates have two sources of truth.** All 10 keys live in both `world_generation` overlays and the `.po` catalogues, and `.po` wins (`loc.gd:609`). Keep them in one place so edits do not silently fail to apply.
12. **Đạo Ngôn polish (C6).** The 301/301 quotes are unique, annotated and mostly strong. Nits from a 22-quote sample:
    - `van_co`: "ten thousand ages drink calmly and stay" is awkward English.
    - `thai_hu`: "Great Vacuum" reads oddly; "Great Void" is the conventional gloss.
    - About 37 % of quotes use the "X; Y" semicolon frame; vary it on the next pass.

---

## Verified clean

- **Determinism (C1):** `cycle_index_for_year` and `next_cycle_year` are pure `stable_hash` walks. Every pick sorts by id with keyed tie-breaks. Marriage passes use `RngUtils.keyed_rng`. No caller RNG is consumed. Cycle state is persisted in `world:w_evergreen_cycles`, with a `fired[year]` idempotency guard.
- **WorldDB semantics:** `get_record`, `all`, `find` and `living_raw` return live references, so the in-place streak counters (`collapse_vitality_seasons`, `critical_loyalty_seasons`) do persist. They are not a lost-write bug.
- **Money (C1 collapse):** the treasury moves through `MoneyLedger.transfer`, member purses are synced before writes, and `_end_war` is symmetric for attacker and defender.
- **S2 `sect_realm_counts`:** these are the same counts that already drive sect strength, so new sects are patched in (`world_ticker.gd:903-920`) and the false "0 members" risk is no worse than for strength.
- **C2:** 14/14 events have a complete `fallback_actor` and legacy title and summary in EN and VI. Every cast, sect, tie, chronicle-person, flag, place and region id resolves. Each event has a default (flag-free) branch. `protected_romance_flags` is per-arc and read by `cast_life_engine.gd:846`.
- **C3:**
  - 9 clans, all `clan_id` values valid, rivalries symmetric.
  - 430 kin ties: 0 dangling, 0 duplicate pairs, no child with more than 2 parents.
  - 105 `dao_lu` ties, all matching `marital_status == married`, none same-surname or same-sex.
  - 80/80 `tile_secrets` and 28/28 `hidden_slots`, with EN and VI overlays complete, every candidate tile inside the 540×360 grid, no duplicate names, and every `origin` resolving to an event. The prose sample (7 entries) reads well in both locales.
- **C5 tribulation hooks:** all 5 lore lines read cleanly and tie to authored history (Lạc Thiều Âm, Hầu Xuân Lôi 480, Khúc Hồ Già 425, Quý Trường Kích 803, the Compact). The naming split is in P3-1.
- **C4:** all 10 venues and 3 hubs resolve to the right place and region. All `host_sect`, `co_host_sect`, `patron_sect` and `sovereign_sect` keys (including `thien_bao` and `da_quang`) exist. 19 features have 19/19 EN and VI overlays and correct place/region pairs.
- **C5:** 137 rewritten provinces: overlays present, EN equals base, VI is translated, and no repeated sentences or openers.
- **C6:** 301/301 quotes, no duplicates in EN or VI, no ARPG jargon.
- **UI keys:** all 5 new `.po` keys (`ui.market.black_market_badge`, `ui.market.black_market_tip_title`, `ui.places.black_market_badge`, `ui.places.black_market_tip`, `ui.places.search_wilds_tip`) exist in EN and VI. All 10 `history.*` keys have exactly one `msgid` in each of `en.po` and `vi.po`. The `known_places` cache key now includes the active locale, so the places panel re-resolves after a language switch (the market banner does not; see P3-5).

## Not verified (stated, not asserted)

- Long-run political balance: how many minors collapse or splinter per century after 1250. This needs a multi-seed headless simulation.
- That the native S2 backend's `sect_heads_flat` matches the GDScript path for edge records.
- Released members' stale `soa_sect` index for the rest of the collapse tick (S4 onward). Probably one season of sect-attributed income, not checked.
- How the new banner and pill look: no screenshot was taken. The UI story still needs retained evidence in `production/qa/evidence/` per the coding standards.
- zh_CN, which is excluded by rule.
