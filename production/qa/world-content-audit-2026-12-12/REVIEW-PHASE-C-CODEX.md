# Phase C independent systems, code and data review

**A Thousand Daos · 2026-12-12 · Godot 4.7.1 · Codex**

| Priority | Count | Impact |
| --- | ---: | --- |
| P0 | 0 | No confirmed crash or unrecoverable save failure |
| P1 | 4 | Persistent state, ownership and quest integrity |
| P2 | 10 | Gameplay, content delivery and simulation correctness |
| P3 | 3 | Presentation, test coverage and maintenance |

## Scope and evidence

**Found** all requested C1–C6 scripts, tests, base data, EN/VI overlays, PO catalogs, the pinned engine reference, ADR-0014, and the continent grid. Reviewed the working tree against `c9ffe10bf`. Phases A and B share this uncommitted diff, so counts against HEAD describe the combined changes where applicable. Paths below are repository-relative.

**Method** used targeted source tracing and read-only `python -I` comparisons, including decompression of the grid's REGN layer. No game files changed. **Not assessed** live Godot execution, rendered layout, runtime costs and full session replay. The report-only write constraint excluded launching the runner or generating screenshots and logs. The findings below follow from the checked code and data. Test references describe fixture behavior, without claiming a passing run.

## P1

### P1-1 · Session sync reverses player release and erases widow history

`src/gameplay/sects/sect_politics.gd:2656–2668`, `src/gameplay/relationships/families.gd:175–193`, `src/gameplay/session/game_session.gd:604–616,1426–1433,1496`, `src/gameplay/character/character.gd:415–416,1554–1555`.

The collapse path clears only the WorldDB player's affiliation. The session copies back tie rows, then replaces the record with the live Character's old sect and rank. Joining another sect still fails the membership check at `src/gameplay/sects/sect_members.gd:228`. The same replacement loses `former_sect_id`, `marital_status`, `late_spouse` and `late_dao_lu`. Saving calls this sync again at `src/gameplay/session/session_persistence.gd:31`. The collapse fixture checks a standalone DB record before any session sync.

**Fix** reconcile an explicit collapse release into the live Character immediately after the tick, before quest and benefit processing. Preserve the four DB-owned fields in `sync_player` alongside `cast_key`. Test the eighth weak season and spouse death through session advancement, save and reload.

### P1-2 · Real quests bypass collapse rehoming

`src/gameplay/sects/sect_politics.gd:2670–2687`, `src/gameplay/quests/quest_generator.gd:301–319`, `src/gameplay/quests/quest_service.gd:343–345,1819–1834,2178–2189`, `tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:361–363`.

Production quests store `state`. The collapse loop and its fixture use `status`, so every ordinary active or offered quest is skipped. A sect quest subsequently sees a fallen sponsor and can become orphaned even with a living suzerain. Updating only `offerer_sect_id` also leaves a sect-valued offerer or the dead original speaker in place.

**Fix** read `state`, rebind the affected sect offerer and its live speaker to the active successor through the quest service, and retain the normal orphan path if no successor exists. Use a generated offer and an accepted quest in the regression test.

### P1-3 · Collapse leaves outlying holdings controlled by a fallen sect

`src/gameplay/sects/sect_politics.gd:2689–2709`, `src/gameplay/world/world_builder.gd:186–191,336–340`, `assets/data/world_continent.json` places 11, 167, 1170, 1175, 1176, 1178, 1181, 1491.

Only the HQ holder is checked. At start, 41 minor sects hold 315 non-seat places in total. Vạn Hác Viện owns eight places. If it falls with its initial holdings, seven still name it as holder. `src/gameplay/session/game_query.gd:181–195` resolves those names even for fallen sects.

**Fix** on collapse, visit every place still held by the sect. Reassign to the active lord or active regional sovereign, preserve unrelated territorial ownership, and notify the existing holder-change and geography caches as in `src/gameplay/world/map_change.gd:175–183`. Preserve the fallen sect's historical HQ reference. Assert no current holder points to the fallen ID.

### P1-4 · Existing saves silently reinterpret discovered tile secrets

`assets/data/world_history.json` IDs `S1-1`, `S1-4`, `world_data_version`; `src/gameplay/world/world_builder.gd:93–100,652–660`, `src/gameplay/session/session_persistence.gd:226–234`, `src/gameplay/meta/codex.gd:204–217,298–308`.

Compared with HEAD, 13 of 80 old slot IDs disappear. Of the 67 retained, 47 change kind and 51 change candidate lists. Both versions use world data version 1. An old ledger retains `S1-1` as a pocket vein with candidate [296,126], while the current Codex resolves it as a rare herb patch with first candidate [300,124]. A known `S1-4` has no current lookup.

**Fix** retain legacy IDs for unchanged secrets, including the 66 identical candidate lists, and give genuinely new sites fresh IDs. Keep legacy definitions for saved discoveries or migrate ledger, knowledge and Codex IDs together using an explicit data revision. Verify both examples against a pre-C save.

## P2

### P2-1 · Fourteen market shocks and parts of five trade partnerships have no market

`assets/data/world_scripted_events.json` IDs `swe_c2_01…08`, `swe_c2_12`; `src/gameplay/world/scripted_world_events.gd:845–849,880–887,1012–1017`, `src/gameplay/economy/world_economy.gd:230–251`.

Across 42 branches, 14 of 25 direct shocks use minor IDs. All five trade partnerships have at least one minor endpoint, including three with two minors. Markets exist only for active Great Sects. For example, `swe_c2_01/forged_thirteenth_leaf` looks up a nonexistent Vạn Hác market. Trade diplomacy can still succeed while its price effects disappear.

**Fix** resolve each minor's seat region through `WorldEconomy.market_of_region` for the economic effect, keeping the original diplomatic participants. Apply a shared market once per partnership. Verify a changed class price and shock record for the example and a two-minor partnership.

### P2-2 · Places drops every new black-market pill and feature tooltip

`src/gameplay/session/game_query.gd:189–207`, `src/ui/greybox/map_screen.gd:3261–3305`, `src/ui/windows/places_panel.gd:983–997,1454–1479`.

The map reconstructs each row from a whitelist that omits both `black_market` and `features`. The panel therefore sees empty defaults at all three hubs and all feature locations. The query-level test at `tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:645–670` stops before this conversion.

**Fix** pass the nested `black_market` dictionary and `features` array through `row_d`. Both panel readers already accept them. Check hub 42 and feature 1 through the actual Places panel, then switch locales while open.

### P2-3 · All 108 authored secret names and descriptions miss the discovery and Codex paths

`src/gameplay/world/world_builder.gd:652–660,720–737,886–903`, `src/gameplay/world/discovery.gd:266–305`, `src/gameplay/meta/codex.gd:374–401`, `src/ui/windows/codex_window.gd:553–571`.

For example, `hidden_slot.R-1` is named Tinh Vẫn Thiết Cảnh, yet the place gets a generated regional name. Tile discoveries use only the kind. The Codex rebuilds generic kind/region titles and uses an origin event or boilerplate even though all 28 hidden slots and 80 tile secrets have complete overlays.

**Fix** prefer the authored name in `_hidden_name`, retain slot identity for discovery, and resolve `hidden_slot.<slot>` or `tile_secret.<slot>` name and lore in the Codex and discovery presentation. Keep the existing generic strings for missing fields and undiscovered entries.

### P2-4 · A spouse can become a parent without meeting the parent age rule

`assets/data/world_generation.json` key `families.parent_age_gap`, `src/gameplay/world/world_ticker_demographics.gd:301–309,401–405,423–438`, `src/gameplay/relationships/families.gd:129–145,255–274`.

Intake creates age-16 children and requires an 18-year gap for the selected parent. The spouse automatically contributes inherited traits and gets a parent pin regardless of age. A 34-year-old with a 24-year-old spouse produces a child just eight years younger than the second parent. The fixture at `tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:234–240,286–295` explicitly accepts a 29-year-old co-parent.

**Fix** resolve one eligible co-parent before rolling traits, enforce the configured gap against the intake age, and pass that same result to both inheritance and linking. Otherwise use the single-parent path. Test ages 33 and 34.

### P2-5 · Co-parent children disappear from subsequent sibling checks

`src/gameplay/relationships/families.gd:94–110,140–145,264–266`, `src/gameplay/world/world_db.gd:2562–2574,2595–2620`, `src/gameplay/interaction/interaction_rules.gd:474–486`.

A child with primary A and co-parent B is absent from B's child index. If B later has a child with C as co-parent, neither the primary B lookup nor C's children include A's child. The half-siblings lack a kin pin, can bear different surnames and pass the direct kin check. The same omission persists after index rebuild.

**Fix** maintain a second-parent sibling lookup on link and reload, consult it for both parents, and keep the primary-only capacity accounting separate. Test A+B followed by B+C across a reload.

### P2-6 · Prodigy selection reads a nonexistent talent

`src/gameplay/world/evergreen_world_cycles.gd:941–945`, `assets/data/character_attributes.json:5`, `tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:72,81`.

The scorer and fixture use `ngoc_cot`. The shipped physique attribute is `can_cot`. Standard characters all get the fallback 50 for this term, so changing physique from minimum to maximum has no influence.

**Fix** use `can_cot` in the scorer and fixtures. Hold age, fortune, stage and realm fixed across three candidates and assert that the two highest physiques win.

### P2-7 · A wave can announce advancement without changing cultivation

`src/gameplay/world/evergreen_world_cycles.gd:919–933,964–1001`, `assets/data/cultivation_realms.json` ID `ket_dan`.

An age-eligible realm-2 stage-3 candidate has no next stage and fails the realm cap check. The code still consumes one of two slots, grants reputation, marks the person permanently promoted and reports advancement. Higher realms at their final stage have the same behavior.

**Fix** filter out candidates who cannot advance under the cap before sorting and taking two. Verify that a capped high scorer yields the slot to an eligible lower scorer and receives no promotion marker.

### P2-8 · The auction venue schedule is ignored

`assets/data/economy.json` keys `grand_auctions.circuit_period_years`, `venues[place_id=48]`; `src/gameplay/world/evergreen_world_cycles.gd:143–155,611–643,688–703`.

Eight of ten venues specify summer, autumn or winter. Every gathering fires in spring. The code sorts venue matches by generated place ID and rotates by count without reading the four-year period, year offset or season. For example, the winter auction at 48 is always announced in spring when selected.

**Fix** retain the 25–40 year macro cadence, select an auction venue whose year offset matches the circuit year, persist the pending venue and fire on its configured season. Keep spring tournaments and one firing per due cycle. Test a winter auction with a midyear save.

### P2-9 · Fallen minor sects can still co-host auctions

`src/gameplay/world/evergreen_world_cycles.gd:646–652,716–719,745–746`, `assets/data/economy.json` venue 46.

The key lookup accepts any status. After Vạn Hác Viện falls, the Tùng Hạ auction still names it as co-host and publishes its key. The unconditional signature-house fallback can also name a fallen Thiên Bảo Trai.

**Fix** resolve only active co-hosts, validate the fallback house, and emit the actual selected key. When neither exists, use a single-host template.

### P2-10 · The localized chronicle misreports demonic incursions and loses cycle memory

`src/gameplay/world/evergreen_world_cycles.gd:284–288,515–516,563–582,747–752,832–848,1006–1022`, `src/ui/l10n/loc.gd:603–615`, `assets/data/l10n/{en,vi}/world_generation.json` and `assets/l10n/ui/{en,vi}.po` IDs `history.evergreen_*`.

The renderer returns the template before reaching raw prose. Both languages label `demonic_incursion` as a Beast Tide. No evergreen template consumes the previous winner, region, market or prodigy, so repeat-cycle callbacks disappear. EN uses the Vietnamese auction name even when `auction_venue_en` is populated, including venue 46.

**Fix** select a mode-specific template and localized optional callback when the relevant prior value exists. Use the English venue field with a display-name fallback in EN. Update both translation tiers together. Assert the displayed event mode, venue and previous winner, in addition to checking for unresolved braces.

## P3

### P3-1 · Non-news marriages displace important rumours

`src/gameplay/world/world_ticker_demographics.gd:1045–1052,1072–1084`, `src/gameplay/world/world_ticker.gd:1227–1233`, `src/gameplay/session/game_session.gd:1548–1564`.

Marriage events marked `news=false` still enter the shared news list after the evergreen events. The session takes the last three entries without checking that flag, so three ordinary marriages can displace an earlier crisis.

**Fix** keep every ID in `logged` for S8 processing, but append to the separate news array only when `is_news` is true.

### P3-2 · Regional pressure outlasts its flag by one season

`src/gameplay/world/evergreen_world_cycles.gd:532–537,589–590`, `src/gameplay/sects/sect_politics.gd:2587–2592`, `src/gameplay/events/event_store.gd:119–121,203–213`.

At the exact expiry season, the event store drops the flag while politics accepts the same timestamp as active pressure. A vassal can break away on its first critical season because of an already expired crisis.

**Fix** require `now_abs < expires_season` and test the boundary at +7 and +8.

### P3-3 · The RNG test observes an unrelated generator

`tests/unit/world/evergreen_cycles_and_emergent_sects_test.gd:113–134,162–173`, `src/gameplay/world/world_ticker.gd:267–271,1212–1264`.

The test seeds a local guard never supplied to any code being exercised. Its unchanged state cannot detect consumption of the session RNG. The reload section replays historical dates, which tests duplicate suppression but leaves future continuation untested.

**Fix** capture the actual ticker RNG immediately around the new S8 calls in a test harness. Compare continuous and reloaded runs through the next due year, including trace order, event payloads, promotion results, cycle state and final RNG state.

## Checks with no additional defect established

- **Simulation** found the new S8 calls inside the existing trace order before S8b. Scheduling uses the 32-bit stable hash and pairing uses keyed RNG. A Python reproduction over seeds 0–99 and years 1350–1750 produced 498 secret, 815 tide, 1,233 gathering and 2,016 prodigy due dates. These are schedule counts only. The persisted state uses string year keys and per-cycle fired checks. No direct session RNG draw was found in the added calls.
- **Sects and money** the emergent pass filters active minors. All seven Great Sects are excluded from this collapse path. The ledger validates the recipient before debit and transfers the same amount to the recipient at `src/gameplay/economy/money_ledger.gd:53–84`. No direct conservation loss was identified.
- **Relationships** verified 12 courtship arcs with 24 distinct actors, all 16 story targets, five strict-celibacy sects, five removed stale flag IDs, compound-surname matching and the second-living-spouse refusal. The clan ripple scans living people only for a nonempty clan, deduplicates spouse and kin first, sorts recipients and caps changed clanmates at six. Its scan is linear. No measured latency claim is made.
- **C2** all 14 events have three branches. All 28 required flag references have earlier scripted producers. All 42 chronicle IDs resolve with matching EN/VI bodies and headlines. Actor, tie endpoint, sect, place and region references resolve. Market reachability is addressed in P2-1.
- **C3 and C4** verified nine clan records and 85 linked persons, 80 living. All 430 kin pairs have distinct unordered endpoints per pair and a relation type. The split is 200 parent, 45 grandparent, 73 sibling, 108 extended and four in-law records. Minimum directed birth gaps were 18 and 45 years. All 321 candidate coordinates agree with their grid regions. Seed `1` places both `S-9` and `S15-3` on [385,170]. Discovery iterates by slot, so this alone does not demonstrate a lost discovery. All 19 features match their grid regions and linked place tiles where present. All three hubs and ten venues resolve by place name, region and sect key. The normal Market locale refresh fetches a fresh query via `src/ui/windows/window_host.gd:225–237`.
- **Localization and C5–C6** all ten history templates agree across PO and JSON in each locale. All four black-market UI keys exist in both catalogs. The 137 province and five boss edits change only lore, with identical changed ID sets across EN/VI. All 301 Ways have distinct nonempty quotes in each language. The one-line base Dao file is 2,111,643 bytes and differs from HEAD only in `ways[].dao_quote`.

## Verdict

**PASS WITH FIXES** · Resolve the four P1 state-integrity defects before sign-off. Verify the repaired paths through a session save/reload, an actual sect quest, and the live Places panel in both locales.
