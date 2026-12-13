# Phase D review of A Thousand Daos

**Verdict — FAIL.** Hold the polish gate for four player-facing issues. English dialogue and event choices are disconnected from their translations on the main play paths. The convent departure leaves the character vowed and enrolled. Twenty-three replacement choices can kill the player while the outcome summary omits the damage amount.

| P0 | P1 | P2 | P3 | Verdict |
|---:|---:|---:|---:|---|
| 0 | 4 | 7 | 4 | FAIL |

Reviewed 2026-12-13 against the working tree at HEAD `c9ffe10bf`. The diff includes earlier waves. “Introduced” below refers to new data or code. Some findings concern existing runtime behavior exposed by that content. P1 blocks acceptance, P2 materially affects correctness or discoverability, P3 covers resilience or minor copy issues. Findings are source-verified unless a specific limitation is stated.

**Inputs found.** All five requested data groups, both locales, both UI PO files, the three Phase D suites, live gameplay and UI consumers, the engine pin, ADR-0006, event rules and budgets, sect teaching, cast builds, ratings and world history. I used read-only `python -I` comparisons, joins, schema checks and route calculations. All paths below are repository-relative. In the choice ledger, the three line numbers refer to the third label in the base, EN and VI files, in that order.

## P1 — Required before approval

### 1. D1 — English interactions use the Vietnamese base library

`src/ui/windows/character_window.gd:1488,2106` emits the verb. `src/ui/greybox/map_screen.gd:5499–5500,4354–4387` forwards the arguments, removes the preparation flag and starts the worker. It supplies neither `raw_lines` nor `locale_opts`. `src/gameplay/session/game_session.gd:7917–7933` forwards those same options. `src/gameplay/interaction/interaction_service.gd:562–591` reads both exclusively from the options. With no override, `src/gameplay/interaction/dialogue_voice.gd:353–357,1202–1205` uses the base file and relational register. `src/ui/greybox/map_screen.gd:4425–4441` shows the returned lines directly. The locale-aware route at `game_session.gd:7989–8000` belongs to narrator talk.

For example, Tô Cẩm Loan's acceptance comes from `assets/data/npc_dialogue_lines.json:348` even with English selected. The English record is at `assets/data/l10n/en/npc_dialogue_lines.json:342`. The tests supply both documents directly at `tests/unit/interaction/phase_d_dialogue_voice_test.gd:95–127,180–191`, so they bypass the missing connection.

**Fix.** At dispatch, snapshot the active merged dialogue document and pure locale values on the UI thread using `src/ui/l10n/loc.gd:409–428,498–508`. Pre-resolve any history and realm values needed by the worker to avoid calling UI-bound closures there. Exercise all three verbs through the map dispatch path in EN and VI, including a refusal and a repeat greeting. Assert the displayed reply, register and variant key.

### 2. D2 — All three departures leave Văn Thanh Lê inside the convent

`assets/data/world_history.json:793,81450–81458,81502` establishes Lê Hoa Am's strict policy, her `le_hoa` affiliation, `chan_truyen` rank and `vowed` status. In `assets/data/cast_life_events.json:1611–1799`, Stage 2 `war_crossed`, `player_blessed` and `peaceful_trial` all describe returning her robe and leaving for lay life. See both `assets/data/l10n/en/cast_life_events.json:155–166` and `assets/data/l10n/vi/cast_life_events.json:155–166`. The prose is consistent across locales.

`src/gameplay/world/cast_life_engine.gd:831–915,925–948,1776–1808` checks living actors, existing bonds, player courtship, timing, friendship and flags. Stage 1 requests +45 friend and sets the spark. Stage 2 requests another +45 friend, sets `cl_court_03_trial`, logs and advances. No branch removes membership, clears rank or changes the vow. After at least 12 more seasons and a friendship score of 65, war parting requests +15 rival and leaves her vowed indefinitely. A successful quiet or blessed pin sets both actors to married while she remains in the strict sect. `src/gameplay/relationships/ties.gd:386–418` checks kin, master and other ties without enforcing the player's romance policy. The player-facing gate still sees her vow between stages at `src/gameplay/interaction/interaction_rules.gd:568–645`.

**Fix.** Model the release as a data-driven Stage 2 mutation through the membership service, including roster, rank, vow, derived records and invalidation. Retain the original sect IDs for Stage 3 war selection and the blessed +10 relations effect. Simply clearing `sect_id` breaks those lookups at `cast_life_engine.gd:875–879,905–909`. Record a vow outcome only after successful pin creation. Test all three Stage 2 branches, interruption after Stage 2, save/load, war parting and both vow endings.

### 3. D5 — The English event card bypasses the 60 translated choices

`src/gameplay/events/event_template_source.gd:476–489,1401–1416,1443–1463` reads the base templates and renders their label and outcome with substitutions. `src/gameplay/events/event_conditions.gd:664–681` selects a variant and replaces tokens. `src/gameplay/events/event_validator.gd:162–169` keeps those strings. `src/gameplay/session/game_query.gd:364–398` copies and enriches the pending event. `src/ui/greybox/map_screen.gd:4792–4799` passes it to `src/ui/windows/centre_window.gd:843–852,1561–1574`, which strips trait and chronicle IDs and uses the resulting label. The title lookup at `src/ui/l10n/loc.gd:1137–1143` serves chronicle parameters. It does not resolve choice text. The resolver also starts from the rendered base outcome at `src/gameplay/events/event_resolver.gd:515–518,553`.

**Fix.** Retain template ID, original choice index, selected text variant and substitution values through filtering. Resolve the matching overlay at presentation time for the label and result, including after locale changes. Preserve the existing choice order, checks and RNG. Exercise `ev_a7p_129` with its named NPC and a filtered-choice fixture. The full affected list is below.

### 4. D5 — Lethal vitality losses appear as a raw effect name

All 23 rows marked HP loss below use an unconditional success effect. For example, `assets/data/events_templates.json:2795–2816` takes 10 percentage points in `ev_dao_glimpse_natural_pulse`. At 8% vitality, that is lethal without a rescue. `src/gameplay/events/event_resolver.gd:1549–1551,535–544` subtracts from normalized vitality, then checks death and capability 5. `assets/data/session_actions.json:238` enables death at zero.

`src/gameplay/session/game_query.gd:405–427` prints only `khi_huyet_loss_pct`, dropping the number. `src/ui/windows/centre_window.gd:961–968,974–1021,1231–1254` formats vitality for always-costs and warns for hidden deadly outcomes. These choices use neither path. The same summary drops the sign and amount for `tam_ma`, `dan_doc` and standing, making a cost indistinguishable from relief. See `design/gdd/event-engine.md:236–238,674`.

**Fix.** Render localized, signed values for success effects as well as always-costs. Flag potentially lethal damage against current vitality, accounting for rescue, and suppress the duplicated failure summary for a no-check choice. Test 6%, 8% and 10% losses just above and below the threshold and verify both languages.

## P2 — Correctness and coverage

### 5. D5 — The collector's market shock changes no price

`assets/data/events_templates.json:24486–24514`, `ev_p3_high_realm_08`, uses `good_kind = material`. The accepted delta and duration are +0.12 and two seasons. `src/gameplay/events/event_validator.gd:672–677` clamps those numbers but accepts arbitrary kind strings. `assets/data/economy.json:84–91` and `src/gameplay/economy/world_economy.gd:205–226,253–257` build rarity bands for herb, ore, beast and special. No ID or kind matches material. `src/gameplay/events/event_resolver.gd:1949–1972` still appends a shock record and reports +12% when a market exists. `src/gameplay/world/cast_life_engine.gd:1140–1145` can observe the spurious active shock. Expiry records alone do not guarantee a fixed two-season price multiplier.

**Fix.** Use a real kind such as ore and align both texts, or explicitly expand the intended basket. Validate the domain and emit a shock only after a match. Assert changed versus unaffected classes, price bounds and expiry.

### 6. D5 — Standing penalties can hit the wrong sect or disappear

In `assets/data/events_templates.json:22668,26055`, `ev_a8p_22` snubs a host and `ev_p3_high_realm_21` dismisses three envoys. Both use an unqualified standing input of −5. `src/gameplay/events/event_context.gd:94` supplies the player's sect. `src/gameplay/events/event_template_source.gd:1530` carries that ID. `src/gameplay/events/event_resolver.gd:1913–1920,2507–2519` prefers event sect, then player sect, then place. An affiliated guest can therefore offend a host but lose standing at home. An empty target silently skips the penalty. `src/gameplay/sects/sect_members.gd:196–200` scales the input through `standing_step`.

**Fix.** Bind the host or petitioning sect during event preparation. Define a consequence for unbound or unaffiliated cases, or rewrite the consequence as a personal cost. Test a visitor from another sect and a rogue in an unheld town.

### 7. D5 — Four specific finds use an unrestricted material roll

`assets/data/events_templates.json:4529,5629,13821,15628` promises lightning-touched wood, ore, frost crystals and a bronze plate. Each specifies only a rarity ceiling. `src/gameplay/events/event_validator.gd:496–502`, `src/gameplay/events/event_resolver.gd:1619–1623` and `src/gameplay/items/item_factory.gd:1263–1275` allow even beast hide or spring water. In `ev_a7p_14` the closest literal item, `loi_kich_moc` at `assets/data/items_materials.json:75`, has rarity 4 and cannot enter the rarity-2 pool. This event also runs for NPCs. `event_resolver.gd:1422–1437,2220–2420` implements vitality loss but has no material branch, so the NPC pays 7% and gets no material benefit.

**Fix.** Select budget-compatible catalog IDs or describe a generic salvage trade. For the NPC-capable row, use a supported NPC benefit or implement the intended item grant. Test the actual item ID and the NPC result independently.

### 8. D5 — Four payouts narrate success when the source is empty

`assets/data/events_templates.json:23883,24486,25099,26055` grants from stash or commons without `empty_text` or `{paid}`. `src/gameplay/economy/money_ledger.gd:56–85,312–317,503–506` caps by the holder's balance and can return zero. `src/gameplay/events/event_resolver.gd:1513–1531,515–518` omits a zero grant line and keeps the success story unless an empty alternative exists. Other costs still apply. This is a reporting defect. The ledger conserves money.

**Fix.** Add localized depleted-source alternatives and use the actual paid amount or neutral wording for partial transfers. Check balances of zero, less than requested and fully funded for both pools. See `design/gdd/event-engine.md:155–158,524–527`.

### 9. D3 — Searching Lam Yên Sơn Lộ can miss Lam Yên Thị

Place 45 has three named links at `assets/data/world_continent.json:63843,64243,67975`. `src/gameplay/session/game_query.gd:1213–1222,1290–1329,216–217,5779–5780` favors the direct entry, then trunks before roads, and returns two. From an unrelated origin the two trunks displace road 45–1110. `src/ui/windows/places_panel.gd:1565–1593,1693–1704` searches only that display list. A known Lam Yên Thị can therefore disappear from results for its own road name or gloss.

**Fix.** Retain the two-row tooltip limit but index folded names and glosses of every incident named route, refreshed with the locale. Test both endpoints from an unrelated origin, including when only #45 is known. The existing suite at `tests/unit/world/phase_d_named_routes_test.gd:100–234` covers direct display and locale refresh.

### 10. D4 — The ring dates the Night Rain Edict one year late

`assets/data/l10n/en/items_named.json:51–54` and `assets/data/l10n/vi/items_named.json:51–54` stamp `blade-unbroken-edge-ring` with the edict in 906. `assets/data/world_history.json:91096,91170,91184` distinguishes proclamation in 905 (C167) from the response a year later (A274, C196), including Cố Dạ Lan's arrival. The VI lore already describes her response.

**Fix.** Date the edict 905, or stamp the ring as Cố Dạ Lan's response in 906. Clarify the same distinction in the English lore. Assert both date and event identity.

### 11. D1 — A hostile repeat greeting can cross into spouse dialogue

`assets/data/npc_interactions.json:11,39–49` sets a base greeting gain of 2 and cold at −29. `src/gameplay/interaction/interaction_service.gd:511,576–588,668–670,2786–2795` captures the old attitude but mutates the NPC before voice selection. At −30 with no earlier greeting that year and neutral presence, `src/gameplay/interaction/interaction_rules.gd:203–211` yields +2. `src/gameplay/interaction/dialogue_voice.gd:358,385` now sees −28 and allows a family greeting. The direct hostile fixture at `tests/unit/interaction/phase_d_dialogue_voice_test.gd:325` cannot exercise this ordering.

**Fix.** Use the pre-greeting band for the exclusion if speakers hostile at the start must never share these lines. Keep the earned attitude change. Exercise −31, −30 and −29 through the service. If the intended rule uses the post-gain band, document that choice and pin it with the same test.

## P3 — Resilience and copy

### 12. D1 — The first world-history lookup persists across registries

`src/gameplay/interaction/dialogue_voice.gd:105,786–797,850–867` fills a static dictionary only when empty. Two GameData fixtures with different names for the same key return the first fixture's name on the second lookup. A history hit precedes WorldDB's cast-key scan. The shared map contains names, not live WorldDB references. `docs/architecture/adr-0006-game-session-facade.md:271–274` explicitly names GameQuery, StateSnapshot and Advisor. This is a cache isolation risk in DialogueVoice, not a direct violation of that named-module restriction.

**Fix.** Own the immutable name index on the loaded registry or inject a resolver. Test two registries sequentially, including a key absent from the first. Limit spouse-context work to relevant dialogue paths where feasible.

### 13. D3 — Re-export drops route identity and lore

`assets/data/world_continent.json:3` identifies the exporter as the authoring path. `tools/design/map/export_continent.py:624–655,706` reconstructs route records from geometry, tracks and seat moves without joining the 28 names, IDs, Han names and lore. The overlays alone cannot restore them because `src/gameplay/session/game_query.gd:1252–1254` skips routes without IDs.

**Fix.** Keep authored metadata in an exporter input keyed by canonical endpoint pair. Merge after all replacements and fail on duplicate or orphaned pairs. Add a round-trip comparison of the 28 identities, costs and localized keys. This conclusion comes from the exporter source. No export was run.

### 14. D3 — “The steepest ascent” overstates the route data

`assets/data/world_continent.json:69127–69130` and `assets/data/l10n/en/world_continent.json:8290–8295` give #28–874 an absolute superlative. Average endpoint rise is 1.66 km over 156.1 km, about 1.06%. #15–184 rises 4.56 km over 150 km, about 3.04% (`world_continent.json:69081–69086`). Seven edges exceed the first mean grade. These figures do not resolve maximum local slope. `assets/data/l10n/vi/world_continent.json:8290–8295` uses a less categorical description.

**Fix.** Use “one of the continent’s most daunting climbs” in base and EN, or verify a maximum-slope claim against actual paths.

### 15. D4 — The base diagram origin never reaches the UI fallback

`src/gameplay/session/game_query.gd:5337–5354,5421–5454` copies idea and teaching into the live diagram view but omits origin. `src/ui/windows/character_window.gd:4033,5181,5220–5229` passes the missing field as an empty fallback. `src/ui/l10n/loc.gd:296–306` normally finds the active or fallback overlay. If both are missing or Loc is unavailable, the origin vanishes even though the catalog has it.

**Fix.** Copy the base origin in `diagram_view()`. Exercise the actual query with no overlay, a missing entry and Plain Row. Keep Plain Row blank.

## Verified checks and limits of each result

### D1 — Voice selection and world state

- `src/gameplay/interaction/interaction_service.gd:428–435,499–527,550–563,1649–1716,1946–1981,2051–2081,2255` distinguishes eligibility failures from attempted verbs. The former return before the voice call. Attempted bond and trait verbs pass accept/refuse and the original verb ID. A successful bond adds its pin before selection. Dual cultivation also needs the self-side trait hook and eligibility checks. First contact uses `first_meeting`, and a started scene can display a banner instead of the selected reply.
- `src/gameplay/interaction/dialogue_voice.gd:379–471` tries a matching spouse-specific person bucket before ordinary personal lines. Accepted greetings may still yield to a matching bond or world reaction on the keyed reactive slot. The two proposal verbs do not take that detour. Generic spouse tone, then bare spouse mode, precede ordinary tone/band fallback when personal variants are absent. The two bare buckets are defensive fallbacks given complete coverage of all eight tones.
- Joined all 16 `story_dl_` IDs from `assets/data/events_stories.json` to 12 living cast and four timed arrivals (Tô Ngân Tuyết, Chu Hòa Linh, Diệp Hoàng Hà and Nguyệt Thanh Trà). Per document, base/EN/VI each have 64 personal result buckets with two variants each, 128 unique proposal strings, 14 bespoke greeting buckets with two variants each and 18 generic buckets with two variants each. All targeted spouse variants carry the appropriate token. All six married speakers match four real pinned pairs. The eight widowed speakers match five linked dead cast and three cleanable names.
- `src/gameplay/relationships/ties.gd:179–187` checks living partners. `src/gameplay/interaction/dialogue_voice.gd:800–900` suppresses the player's own pin, requires a name and a valid mode, and filters unresolved variant tokens. A living pin takes priority over stale status. A genuinely single, untied NPC gets no spouse mode. Late-name order is explicit substitution, WorldDB ID, history key, WorldDB cast key, then cleaned label. Cleanup unwraps a name dictionary, tries a record ID, removes parentheticals and strips English widow prefixes. All 36 history links point to dead people. Of 100 unlinked labels, 98 have usable names and two descriptions fall back safely (Ôn Thục Hà and Sầm Vãn Nương). `src/gameplay/relationships/families.gd:224–252` supplies runtime deaths as a cast key or person ID plus name.

### D2 — Mechanical and localized diffs

- Across the entire `assets/data/cast_life_events.json` working diff, 68 changed paths comprise 64 prose fields and four protected-flag array edits on arcs 01, 02, 04 and 05. These guard changes involve `trieu_xich_ha`, `bach_ngung_lo`, `tieu_lac_anh` and `tham_chieu_anh`. They affect player-courtship suppression at `src/gameplay/world/cast_life_engine.gd:845–851`. They are outside the court_03 prose edit. No changes to event rewards, actor IDs, timing, tie deltas, branch conditions, sect deltas or grant flags were found.
- Court_03 accounts for 36 base prose fields and 15 overlay fields per language. Other prose changes affect court_09–12 and the arrival biography of `ta_tuyet_ngan`. Overall EN/VI overlays changed 29/21 paths. All 12 arc titles and all 84 branch headline/body pairs match their respective base language fields. `src/ui/l10n/loc.gd:655–720` derives the same stage and branch keys. At `cast_life_engine.gd:962–981`, boolean false imposes no war requirement. The ordered war branch excludes a blessing, so blessed paths can still win during war.

### D3 — Route graph, query and panel

- All 28 named records have distinct IDs, names and undirected pairs. The 14 trunks, eight roads and six lanes retain their original endpoints, kinds, tiles, distance and cost against HEAD. Every EN and VI lore field names both endpoints. All 12 lane endpoints are coastal, including #214 and #1346 where port is false. Region, biome, elevation and direction checks found no reversed endpoint or misplaced named region. Both overlays contain all four fields per route. EN lore matches base. The 205 Tùng Hạ origin is supported by A049. The 1001–1006 Thúy Vi wording is shared with `assets/data/l10n/en/world_place_lore.json:9,6663`, with the move recorded in 1001 by N-thuy_vi-03.
- `src/gameplay/session/game_query.gd:156–220,1227–1302,5752–5780` uses symmetric continent IDs and deep-copied route entries. The outer key includes revision, location, place count, knowledge count and locale. The index key contains locale, GameData instance and route count. `src/gameplay/session/game_session.gd:647–649` clears the session cache on revision. This covers normal locale and location changes. Same-size in-place asset replacement without invalidation is outside that key.
- `src/ui/greybox/map_screen.gd:3261–3312,3327–3331` forwards both route fields and fills durations asynchronously across frames. `src/ui/windows/places_panel.gd:488–545,1304–1321,1430–1453,1482–1500,1540–1593` rebuilds on locale refresh, resolves current labels, suppresses via text for here/unknown/unreachable, and lists incident roads separately. A multi-hop destination with no direct named pair gets a generic duration. Independent Dijkstra on all 670 authored links using road speed 54 and sea speed 90 found no cheaper multi-hop alternative for any of the 28. The via label establishes a named endpoint pair only. `game_query.gd:294–311` prefers tile A* and returns time alone, so the exact traveled tiles remain unverified.
- `assets/l10n/ui/en.po:16666–16670` and `assets/l10n/ui/vi.po:16666–16670` each define both new keys once, with matching `{p0}` and `{p1}`. The 5,534 single-line ID/string pairs in each file had identical key sets and matching Places placeholders.

### D4 — Formation and provenance checks

- The entire `assets/data/crafting_diagrams.json` diff consists of 50 origin additions. Each is unique in its locale, nonblank, equal to EN and distinct from VI. All named active sects identified in the English stamps teach the corresponding diagram in `assets/data/sects_teaching.json`. The named fallen schools match history. A provenance label need not list every school that teaches a diagram.
- `src/ui/windows/character_window.gd:900–906,3869–3876,3900–3901,4029–4039,5181–5197` rebuilds from the current view, restores scroll, uses a vertical compact layout, places the centered wrapping 12px origin after the idea and before the pouch, and sets tooltip lore. `src/ui/tooltip/tooltip_layer.gd:841` reads lore. Nominal sRGB contrast of #C9B896 on #1D130D is 9.36:1. `tests/unit/items/phase_d_provenance_and_diagrams_test.gd:98–198` checks the label and tooltip across a locale switch. This does not verify clipping or readability on a rendered screen.
- Both `assets/data/l10n/en/items_named.json` and `assets/data/l10n/vi/items_named.json` have 754 IDs matching `assets/data/items_named.json`. Using the full working tree, I isolated the 205 non-set rows with neither holder nor legendary key. All 205 have distinct nonblank single-line stamps per language, different translations and matching numeric references. No square brackets, unresolved tokens or flagged aliases appeared. Repeated holder labels elsewhere are outside this subset. The item card resolves by named ID at `src/ui/windows/item_card_view.gd:502–521`.
- Of 27 stamps naming people, all names resolve to living cast in both languages and 26 match the named character's starting build. The remaining `earth-stone-debt-necklace` describes issuance to Chu Tinh Khu in both overlays at lines 701–704. His starting loadout at `assets/data/world_history.json:173084` lacks the necklace. Issue history does not require active equipment, so I did not classify this as an ownership conflict. Checked the 26 dated stamps against historical anchors, including the 498, 590, 705, 781, 874 and 1003 falls. Finding 10 identifies the edict discrepancy.
- `src/gameplay/combat/ranking/rating_service.gd:26–42,977–1026,1030–1047` includes the base diagram and teaching files because NPC diagrams are enabled, plus mastery data and selective world-generation fields. A prose-only base origin change affects the digest. Item overlay changes alone do not. `assets/data/cast_ratings.json` stores `db317cae40fc99d8`. Ranking and history versions match, and all 1,851 living cast plus 44 beasts exactly match the 1,895 entry keys. Python serialization did not reproduce the Godot-specific hash. Digest acceptance remains unverified, with no inference of stale ratings from that difference.

### D5 — Effect and condition audit

- Exactly 60 of 224 templates changed. Every base change was inside choice index 2. All 60 use check `none` with no show condition. The 133 effects use the accepted field names and allowed types, no outcome exceeds three effects and all tags are allowed. `assets/data/events_budgets.json:13,154–226`, `src/gameplay/events/event_data_validator.gd:281–366,605–623` and `src/gameplay/events/event_validator.gd:401–475,483–502,521–557,652–677` establish those constraints. Four NPC-capable rows contain no forbidden player-only effect. The missing NPC material application is covered in finding 7.
- The 33 cultivation and 16 stone effects use ordered `budget_frac` pairs converted to rounded amounts by `src/gameplay/events/event_template_source.gd:1414–1416,2127–2160`. Twelve always-costs use commons and four gains use three commons and one stash. The field is `source`. `src/gameplay/events/event_resolver.gd:2447–2461` maps it to the regional ledger counterparty. Formula H conservation holds for populated markets via matched debits and credits. The legacy no-market fallback at `money_ledger.gd:312–331` directly changes the purse. No runtime conservation simulation was performed.
- All 12 relationship effects target a new event NPC. The 37 heart-demon and three toxicity inputs fit ±15. Positive inputs use resistance, negative inputs skip it, and state clamps at the attribute bounds (`src/gameplay/character/character_rules.gd:117–135`). The 23 vitality inputs are 6–10 against a cap of 60. NPC wounds floor at 0.1 (`event_resolver.gd:2263–2272`). Four material ceilings, one herb age span and one `an_than` talisman quantity fit their eligible realms and catalog. The two standing inputs and one shock use legal scalar ranges, subject to findings 5 and 6.
- `src/gameplay/events/event_validator.gd:146–162,188–206` checks unlocked choices for negative always stone costs and can append a free exit. No changed event requires that fallback. Three have one stone-free choice, 17 have two and 40 have three. “Stone-free” does not guarantee safety or a successful check.
- All 60 translated third labels and success texts are present. VI matches base. Four formerly absent VI choice arrays now contain all three entries. Three EN/VI token-count differences are supported by a bound NPC (23 and 49 in the A7 pulse series, plus the 129 label). No missing target was found. All authored third labels fit the 80-character budget before substitutions.
- `assets/data/events_hooks.json:132622,132774` now uses numeric realm 4 at root under `all`. `src/gameplay/events/event_conditions.gd:124–136,684–696,796–806` compares realm ≥4 and stage ≥3. The old symbolic ID also resolves with valid GameData. The numeric value avoids the unresolved-string fallback to zero. `src/gameplay/events/event_template_source.gd:1036–1055` still checks the cap or pinnacle milestone. The first is once per life. The revisit also requires world flag `ov_pinnacle_hoa_than_110` and retains its 12-season cooldown.
- `assets/data/quest_templates.json:3` is the only changed field in that file. Exact tier counts are 24 errand, 54 ordinary, 109 major and 38 legendary, totaling 225.

## Not assessed

No Godot or GdUnit4 process, gameplay session, screenshot, export, compiled build, profiler, concurrent cache stress or save migration was run. No separate engine helper was launched from this independent reviewer. The analysis does not certify GDScript parsing, the Godot digest bytes, final on-screen contrast, tile path geometry, narrative quality, economy balance over time or translations beyond EN and VI. The multi-wave working tree has no separate Phase D baseline. The 205-stamp subset was reconstructed by the metadata filters above. No game, test, design, data or tool file was edited.

## Appendix — Every changed third choice

The line triplet links by position to `assets/data/events_templates.json`, `assets/data/l10n/en/events_templates.json` and `assets/data/l10n/vi/events_templates.json`. Free columns count one-based, unconditionally visible choices without negative always stone costs. NPC means the template permits an NPC root. LT and TV percentages are fractions of the event's stone and cultivation budgets. TM and DD are heart demon and toxicity inputs. HP loss is percentage points of full vitality. Values are authored inputs before rounding, resistance, ledger caps and standing scaling.

| Template | Base/EN/VI lines | Free | NPC | Third-choice effects |
|---|---|---|---|---|
| lao_gia_ban_thao | 100/27/27 | 2 | — | LT commons -8…-4%, TV +4…+7%, attitude +10 |
| dong_phu_co | 458/114/68 | 1,2,3 | yes | TV +6…+10%, HP loss +8% |
| linh_can_qua_chin | 1223/327/139 | 1,2,3 | — | TV +5…+9%, TM +3 |
| ev_dao_glimpse_natural_pulse | 2795/754/254 | 1,2,3 | — | TV +7…+12%, HP loss +10% |
| ev_a7p_08 | 3795/1002/502 | 1,2,3 | yes | TV +5…+9%, TM +2 |
| ev_a7p_12 | 4306/1126/626 | 1,2,3 | — | HP loss +9%, TM -5 |
| ev_a7p_13 | 4423/1154/654 | 1,2,3 | — | TV +5…+8%, HP loss +6% |
| ev_a7p_14 | 4529/1182/682 | 1,2,3 | yes | material ≤2, HP loss +7% |
| ev_a7p_16 | 4750/1241/741 | 1,2,3 | yes | TV +5…+9%, HP loss +8% |
| ev_a7p_18 | 5001/1303/803 | 1,2 | — | LT commons -7…-4%, attitude +10, TV +4…+7% |
| ev_a7p_19 | 5140/1334/834 | 1,2,3 | — | TV +5…+8%, TM +4 |
| ev_a7p_20 | 5273/1365/865 | 1,2,3 | — | TM -3, attitude -8 |
| ev_a7p_23 | 5629/1461/961 | 1,2,3 | — | material ≤2, attitude -8 |
| ev_a7p_24 | 5755/1492/992 | 1,2,3 | — | TV +5…+8%, HP loss +6% |
| ev_a7p_25 | 5902/1523/1023 | 1,2 | — | LT commons -6…-3%, attitude +10, TV +4…+7% |
| ev_a7p_27 | 6162/1588/1088 | 1,2 | — | LT commons -8…-4%, TM +2, attitude +6 |
| ev_a7p_29 | 6412/1650/1150 | 1,2,3 | — | TV +5…+8%, TM +3 |
| ev_a7p_32 | 6787/1743/1243 | 1,2,3 | — | HP loss +8%, TM -4 |
| ev_a7p_35 | 7191/1833/1333 | 1,2,3 | — | TV +5…+9%, HP loss +8% |
| ev_a7p_37 | 7447/1895/1395 | 1,2,3 | — | TM -7, HP loss +7% |
| ev_a7p_38 | 7593/1926/1426 | 1,2,3 | — | TM -4, attitude -8 |
| ev_a7p_39 | 7721/1957/1457 | 1,2 | — | LT commons -8…-5%, TM -6, TV +5…+8% |
| ev_a7p_40 | 7855/1988/1488 | 1,2,3 | — | TV +6…+10%, HP loss +9% |
| ev_a7p_42 | 8133/2053/1553 | 1,2,3 | — | HP loss +6%, TM -4 |
| ev_a7p_45 | 8494/2137/1637 | 1,2 | — | LT commons -6…-3%, attitude +9, TV +4…+7% |
| ev_a7p_47 | 8720/2196/1696 | 1,2,3 | — | TV +5…+8%, DD +3 |
| ev_a7p_49 | 8959/2258/1758 | 1,2,3 | — | TV +5…+8%, TM +4 |
| ev_a7p_87 | 13575/3385/2885 | 1,2,3 | — | TM -4, attitude -8 |
| ev_a7p_89 | 13821/3444/2944 | 1,2,3 | — | material ≤3, HP loss +8% |
| ev_a7p_93 | 14338/3568/3068 | 2,3 | — | TM -6, HP loss +6% |
| ev_a7p_94 | 14467/3599/3099 | 1,2,3 | — | TV +5…+9%, TM +3 |
| ev_a7p_102 | 15497/3850/3350 | 2,3 | — | TV +5…+9%, HP loss +8% |
| ev_a7p_103 | 15628/3881/3381 | 1,2,3 | — | material ≤3, HP loss +8% |
| ev_a7p_104 | 15758/3909/3409 | 2,3 | — | TV +5…+9%, DD +4 |
| ev_a7p_107 | 16143/4002/3502 | 1,2,3 | — | TM -6, attitude -6 |
| ev_a7p_128 | 18754/4644/4144 | 1,2 | — | LT commons -8…-4%, TM -3, attitude +10 |
| ev_a7p_129 | 18883/4675/4175 | 1,2 | — | LT commons -7…-4%, an_than ×1, TM +3 |
| ev_a7p_134 | 19527/4827/4327 | 1,2,3 | — | TM -5, attitude -8 |
| ev_a7p_135 | 19652/4855/4355 | 2,3 | — | TV +5…+9%, TM +3 |
| ev_a7p_138 | 20030/4942/4442 | 2 | — | LT commons -7…-4%, TM -8, TV +4…+7% |
| ev_a8p_03 | 20407/5020/4520 | 3 | — | TV +5…+8%, TM +3 |
| ev_a8p_22 | 22668/5525/5025 | 1,2,3 | — | TM -5, standing -5 |
| ev_a8p_23 | 22781/5553/5053 | 1,2,3 | — | TV +5…+8%, TM +3 |
| ev_a8p_24 | 22900/5581/5081 | 1,2,3 | — | TM -7, HP loss +6% |
| ev_p3_high_realm_01 | 23623/5783/5283 | 1,2 | — | LT commons -7…-4%, TV +6…+10%, TM -5 |
| ev_p3_high_realm_02 | 23763/5811/5311 | 1,3 | — | herb ≤2 age 12–35, TM +4 |
| ev_p3_high_realm_03 | 23883/5839/5339 | 1,2,3 | — | LT stash +10…+16%, TM +4 |
| ev_p3_high_realm_04 | 23999/5867/5367 | 1,2,3 | — | TV +6…+10%, DD +4 |
| ev_p3_high_realm_05 | 24115/5895/5395 | 1,2,3 | — | TV +5…+9%, HP loss +7% |
| ev_p3_high_realm_07 | 24354/5951/5451 | 1,2,3 | — | TM -5, HP loss +8% |
| ev_p3_high_realm_08 | 24486/5979/5479 | 1,3 | — | LT commons +6…+10%, material shock +12% ×2, TM +3 |
| ev_p3_high_realm_10 | 24725/6035/5535 | 1,2 | — | LT commons -8…-5%, TM -6, TV +5…+9% |
| ev_p3_high_realm_11 | 24856/6063/5563 | 1,2,3 | — | TM -5, HP loss +7% |
| ev_p3_high_realm_12 | 24971/6091/5591 | 1,2,3 | — | TV +5…+9%, HP loss +8% |
| ev_p3_high_realm_13 | 25099/6119/5619 | 1,2,3 | — | LT commons +10…+16%, TM +5 |
| ev_p3_high_realm_16 | 25462/6203/5703 | 1,2,3 | — | TV +5…+9%, HP loss +7% |
| ev_p3_high_realm_17 | 25591/6231/5731 | 1,3 | — | TM -7, HP loss +8% |
| ev_p3_high_realm_19 | 25820/6287/5787 | 1,2,3 | — | TV +5…+9%, TM +4 |
| ev_p3_high_realm_21 | 26055/6343/5843 | 1,2,3 | — | LT commons +10…+16%, standing -5 |
| ev_p3_high_realm_24 | 26421/6430/5930 | 1,2 | — | LT commons -7…-4%, TM -8, TV +5…+8% |
