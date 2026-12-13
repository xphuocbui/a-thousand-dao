# World Content Polish · Independent review of Phases A and B

**Verdict — FAIL** for the working tree reviewed against `c9ffe10bf` on 2026-12-13. The adult-only rule still fails before an event reaches its effect guard. Five further defects affect durable relationship state, old saves, political history, rank propagation and delivery of one-time events.

| P0 | P1 | P2 | P3 | Verdict |
|---:|---:|---:|---:|---|
| 1 | 5 | 8 | 2 | FAIL |

I treated a reachable violation of the explicit 18+ presentation requirement as P0, durable state or major progression failures as P1, broken content delivery or persistence risks as P2 and isolated presentation defects as P3. The P0 concerns the offer and successful narrative. The current effect guard does reject the underage pin.

## Evidence and scope

I reviewed the uncommitted changes with `git diff c9ffe10bf`, inspected callers and consumers in the current files, compared JSON against the same revision with read-only `python -I` audits, and decoded the shipped travel grid in memory. Paths and line numbers below are repository-relative to this snapshot. Reproduction steps are source-derived scenarios. I rechecked the Opus corrections and relevant UI changes. I excluded issues specific to the C and D reviews and excluded zh_CN. No game, test, design, asset or tool file was written.

## P0

### P0-1 · A1/A2 · An underage contact can still offer and celebrate a Dao Companion oath

**Evidence.** At Year 1200, Ổ Tiểu Sào is 16, alive and single (`assets/data/world_history.json:6643-6654`). He is one of 155 living cast members under 18 outside the audited adult arcs. Meet such a contact at attitude 45 or above, with pacing available and no higher-priority scene. Greeting falls through to a bound `on_talk` hook at `src/gameplay/interaction/interaction_service.gd:688-699,717-733`. The draw at `src/gameplay/events/event_engine.gd:1214-1259` and binding at `src/gameplay/events/event_template_source.gd:1975-1987` admit `ev_ov_r12`. Its conditions check only attitude and absence of an existing pair bond (`assets/data/events_hooks.json:75481-75546`). The proposal, oath choice, success prose and log have already been selected before the structural check in `src/gameplay/events/event_resolver.gd:1621-1627`. Returning an empty result from that one effect leaves the remaining effects in the loop at lines 513-521, including +24 relationship and −10 tâm ma. This path also admits adults below the ordinary close threshold of 60 or outside realm parity (`assets/data/npc_interactions.json:45,600-602`, `src/gameplay/interaction/interaction_rules.gd:632-643,691-758`).

**Fix.** Apply the shared eligibility predicate to the bound pair before the proposal enters the draw, including on deferred delivery. Revalidate before committing a choice. On failure suppress the oath, rewards, flags and success log together. Make any intended adult-only exception to attainable requirements explicit. Cover age 17 versus 18 on both sides, kin, master, living spouse, vows and a change of state while waiting.

## P1

### P1-1 · A1/B1 · Event marriage can leave a married character without a spouse or complete an unearned ending

**Evidence.** `src/gameplay/events/event_resolver.gd:1628-1641,2384-2396` queues the pin and immediately writes both raw statuses. `src/gameplay/relationships/tie_tick.gd:87-88` discards the result from `src/gameplay/relationships/ties.gd:392-432`. Queue a pair, then give one endpoint a competing living spouse before the queue flushes. The rejected pair's other endpoint keeps a raw married status. Two non-notable NPCs on the unauthored path also fail the lower-level requirement. `src/gameplay/session/query_common.gd:500-531` displays that raw status even without a spouse and `src/gameplay/interaction/interaction_rules.gd:691-699` blocks the target. Conversely, when the initial check itself rejects a bond, later effects can still set a success flag and finish the story, as in `assets/data/events_stories.json:67076-67126` (`st_s2_bnl_3a`, `ov_seed2_bach_ngung_lo_daolu`) and `:72748` (`st_s2_ndd_3a`).

**Fix.** Commit or atomically reserve both endpoints through one operation. Write status, story flags and ending only after confirmed success. Handle an existing identical pair idempotently and return a distinct blocked outcome. Test a queue conflict and a blocked final choice through the subsequent tick and reload.

### P1-2 · A1/A3 · Compatible pre-campaign saves lose policy enforcement

**Evidence.** The baseline has 1,833 living cast records without the new status field and 50 sects without the new policy. The world data version remains 1 and map version remains `c0deaf04bb7f894f`. `src/gameplay/session/session_persistence.gd:191-234,400` accepts matching metadata and restores the saved database. The new-world hydration at `src/gameplay/world/world_builder.gd:254-278,454,1680-1702` does not run on this path. Load a matching older world with Chu Tuyết Thanh (`assets/data/world_history.json:31112`) at Lê Hoa. A new world has her vow and strict sect policy. Missing fields on the old records resolve to single and open at `src/gameplay/interaction/interaction_rules.gd:599-611`. Other requirements can still apply.

**Fix.** Add a versioned, idempotent migration keyed by sect and cast keys. Restore missing static policy and reconcile missing social fields with the save's actual marriages, deaths, releases and sect transfers. Avoid replaying Year-1200 ties over later history. If migration is unsupported, use the existing incompatibility gate explicitly. Verify both a pre-change fixture and a second load after migration.

### P1-3 · B1/A5 · Two political weddings conflict with the new starting marriages

**Evidence.** Keep the starting couples alive and together. Hướng Vãn Chu is married to Ô Thạch Tùng and Hách Ánh Hà to Lô Xướng Vãn (`assets/data/world_history.json:193190-193193,193136-193139`). All three branches of `swe_geo_19_verdant_pine_dynastic_wedding` in 1217 pair Hướng Vãn Chu with Đàm Thanh Giang instead (`assets/data/world_scripted_events.json:22924-23071`). The 1324 `swe_geo_22_grand_century_alliance_wedding` pairs Hách Ánh Hà with Trình Hi Quang and has empty `requires_alive` (`:23394-23521`). `src/gameplay/world/scripted_world_events.gd:1098-1125` skips the pin but allows diplomacy to count as success. The selected branch's wedding flags and news still publish through lines 112-118 and 1671-1765. Thus the chronicle and downstream flags can contradict the family graph even when monogamy holds.

**Fix.** Separate diplomatic success from a wedding actually performed. Choose a pact-only branch with its own flags, people and EN/VI text for unavailable participants, or reserve eligible participants at world creation. Recheck both partners before publishing. Royal and cast-life paths call the lower-level pin API directly (`src/gameplay/world/cast_life_engine.gd:842,903-922`, `src/gameplay/relationships/ties.gd:398-424`). Share the invariant checks for age, kin, vows and spouse availability, with explicit exceptions for authored vow changes.

### P1-4 · B3/A1/A5 · Five ranks disappear for 262 living members and a sixth is collapsed

**Evidence.** Compare `assets/data/sects_members.json:229` with `assets/data/world_generation.json:806-815`. The runtime mapping omits `chap_su` (139), `tap_dich` (54), `chan_truyen` (46), `khach_khanh` (12) and `thai_thuong` (11). Two `retired_head` records become `truong_lao`. For example, inspect Hứa Thanh Đào (`assets/data/world_history.json:80741`). `src/gameplay/world/world_builder.gd:374,387,418,433` supplies an empty rank on a miss, including the authored build path at `src/gameplay/world/cast_builds.gd:67`. Character and roster queries read this normalized value at `src/gameplay/session/game_query.gd:1670-1674,5717-5725`. The non-head label at `src/ui/windows/sect_window.gd:1520-1524` consequently loses the title. Rank-dependent eligibility and fallback order also read the reduced rank (`src/gameplay/interaction/interaction_rules.gd:32-34,599,720`, `src/gameplay/world/scripted_world_events.gd:248`).

**Fix.** Preserve a distinct authored rank for display and rank-specific policy, with an explicit mapping to any smaller mechanical ladder. Update it on promotion, retirement or transfer. Assert the six cases in both roster and character queries plus elder eligibility and succession ordering.

### P1-5 · B6 · One advancement can consume a story without showing it and skip realm entry

**Evidence.** With story capacity and pacing available, advance through a tribulation to realm 3 or 4 (`assets/data/tribulation_rules.json:4,70`). `src/gameplay/session/game_session.gd:6747-6750,7118-7129` raises `on_tribulation_end` first. `story_b6_04` or `05` can occupy the pending slot. After the season passes, lines 6782-6795 still raise `on_breakthrough`, then omit `on_realm_enter` whenever an event is pending. Lines 921-935 and 953-964 omit the pending signal to the engine and discard a returned event if the slot is occupied. `src/gameplay/events/event_engine.gd:155-195,1270-1300,1375,1485-1527` can already have started a story and drained its first stage. At realm 4 this can strand `story_b6_03`. At realm 3 a sect member can miss `story_b6_02` and the ceremony pool entirely. See `assets/data/events_stories.json:31515,31583,31651,31706,31761`. Even a free slot gives the hook story first claim over ordinary ceremonies. This is conditional on the draw and pending state.

**Fix.** Capture each successful transition once with its realm, date and result. Pass pending/mercy state before scheduling, queue outstanding milestones and mark delivery only when accepted. Preserve pacing without deleting one-shot requests. Test with and without a waiting event, with a competing story and across save/load. Confirm every started story has a visible or queued stage.

## P2

### P2-1 · B6 · Eight of nine entry ceremonies use the entry hook

**Evidence.** `assets/data/events_hooks.json:134986-135012` puts `ev_b6_01` on `on_season_start` with only realm 2 minimum and maximum. Remain in Kết Đan for several seasons. The fresh-breakthrough congratulations are still eligible at `src/gameplay/session/game_session.gd:1426-1431`, while the realm-entry draw at line 6795 excludes them. Only `ev_b6_02` through `09` use `on_realm_enter` (`assets/data/events_hooks.json:135112-136082`).

**Fix.** Restore the first entry hook and check for exactly three per realm. If delayed delivery is intentional, bind it to a saved, unconsumed entry milestone instead of testing current realm alone.

### P2-2 · B6 · English cards can produce Vietnamese chronicle entries

**Evidence.** Resolve `ev_b6_01` or finish `story_b6_01` in English and inspect News, including after switching languages. English fields exist at `assets/data/l10n/en/events_hooks.json:27795` and `assets/data/l10n/en/events_stories.json:34356-34362`. `src/ui/windows/centre_window.gd:466,1670-1714` translates the display copy. `src/gameplay/events/event_template_source.gd:1422,1561` renders the base log. `src/gameplay/events/event_engine.gd:436-459,611-649` only supplies translation keys when authored logs are absent. The chronicle resolver handles keyed, scripted-world, cast-life and historical events, then returns raw text (`src/ui/l10n/loc.gd:598-673`, `src/ui/windows/news_window.gd:444,576`). There is no equivalent lookup of the hook or lifecycle story log here.

**Fix.** Persist domain, template or story ID, field (`log`, `log_done`, `log_timeout` or `log_failed`), substitutions and chosen variant. Resolve them on read with the stored text as fallback. Verify EN → VI → EN after saving.

### P2-3 · B3 · Wonder cards lose live state, and the unclaimed sanctuary loses its identity

**Evidence.** `assets/data/great_projects.json:572-589` gives #181 no founder and #214 a stage-4 Ngọc Hồ Đại Trận. The catalog correctly keys overrides by place and kind and carries custom fields (`src/gameplay/world/great_projects_catalog.gd:218-280,302-335,735,785,938`). But `src/gameplay/session/game_query.gd:3328-3366` supplies no live Wonders array. `src/ui/windows/sect_window.gd:1258-1285,1557-1595` falls back to the starting list even for an explicitly empty array. Change stage or ownership and reopen the sect. Its starting stage can persist. #181 has neither a founding sect nor an active sect seat. In Places both project projections use generic kind names and omit custom lore (`src/gameplay/session/query_great_projects.gd:429-432,721-724`, `src/ui/windows/places_panel.gd:1969-1973,2166-2170`). Even the custom project name prepared at `src/gameplay/world/great_projects_sim.gd:1991-1998` can be overwritten by the kind at `src/ui/l10n/loc.gd:1142-1145`.

**Fix.** Project live records, including the empty case, through one localized name/lore resolver for Places, sect cards and news. Keep founding history separately labelled. Exercise #181, #214, a different kind at the same place and an ownership change across reload.

### P2-4 · B3/B4 · All 150 sect teaching references resolve, but the live teaching screen only offers formations

**Evidence.** `assets/data/sects_teaching.json:815-868` includes the corrected `listening-rain-sutra`. There are three valid manuals for each of 50 sects. Searching production callers of `src/gameplay/sects/sect_members.gd:166-169` and `src/gameplay/items/item_factory.gd:926-948` finds only the definitions of `taught_cong_phap` and `sect_cong_phap_manuals`. Join the sect and inspect Teaching at the required rank. `src/gameplay/session/game_query.gd:3386-3412` and `src/ui/windows/sect_window.gd:2232-2235` expose formation diagrams. Independent manual pools do not implement these sect assignments.

**Fix.** Add a manual section backed by the rank-aware helper, showing the signature, required rank and source. Connect the intended acquisition action to the same eligibility check. If informational only, expose the source and rank without promising a Learn action.

### P2-5 · B4 · Eleven named holders do not control placement

**Evidence.** `assets/data/items_named.json:2076` and `assets/data/l10n/en/items_named.json:233-237` identify Red Plum as held by Hoa Triêu Dương. It is absent from her compiled equipment and the canonical legendary list. `src/gameplay/world/world_builder.gd:1611-1652` reads the legendary record's holder only. Lines 1653-1677 roll an unrelated holder or lost location for ordinary uniques. The card and Codex render static provenance at `src/ui/windows/item_card_view.gd:737-756` and `src/ui/windows/codex_window.gd:838-847`. Cross-checking named holder keys against both guaranteed sources leaves these IDs.

`bt-red-plum`, `dm-blood-seal`, `lh-evening-glow-brush`, `lh-lone-duck-ring`, `ln-ember-pendant`, `mf-golden-valley-seal`, `pm-right-wing-fan`, `pm-wutong-seal`, `tb-third-price-mirror`, `tvl-cone-ash-ring`, `tvl-soul-vault-lamp`.

**Fix.** Resolve valid holder keys before the ordinary roll while honoring unique availability and equipment restrictions. Where a holder is historical only, say so in EN/VI and use descriptive metadata. The 28 prose hints moved to `spawn_hint` have no placement consumer and should remain clearly descriptive.

### P2-6 · B4 · The Terms index omits 72 enabled glossary entries

**Evidence.** The current data has 84/84 enabled, including `thien_nguyen` and `bac_than_uoc` (`assets/data/glossary.json:143,161`). A direct glossary lookup can work at `src/ui/windows/wiki_data.gd:348-365`. Browse the Terms category instead. Lines 543-578 enumerate 11 UI terms and six supplemental entries. Only 12 IDs intersect the 84 enabled records. Other wiki categories or deep links can still reach individual concepts.

**Fix.** Merge enabled glossary IDs into the Terms index, deduplicate by canonical key, resolve title and summary in both locales and test the complete allowed set in category search.

### P2-7 · A4 · The route patch repairs the place graph but leaves the grid and exporter behind

**Evidence.** Compared with the baseline, 18 lanes and two tracks connect all 636 settled nodes in the JSON graph. The shipped `assets/map/continent_11_grid.bin` is unchanged. I flood-filled eight-neighbour passability with roads and place exceptions, allowing even river terrain as a conservative upper bound (`src/gameplay/world/travel_grid.gd:102,227-241,387-400`). Fifteen of the 20 added links span different components. The settled IDs outside the main grid component are #9, #264, #491, #737, #755, #993, #996, #998, #1000, #1004, #1006, #1010, #1085, #1086 and #1088. Ground place-to-place travel still falls back to graph routing at `src/gameplay/world/travel.gd:714-754`. This does not imply stranded players, but those journeys cannot supply the equivalent continuous ground tile path.

The source `design/map/continent-11/origins_proposal.json:5` retains 30 sect origins versus 50 in `assets/data/world_continent.json:69319`. `tools/design/map/export_continent.py:491-522,534,711-723,741-773,826-836` rebuilds from source inputs. Its timestamp check stops an export only while the target is newer than the newest input. A newer unrelated input can permit regeneration without the additions.

**Fix.** Move the overrides into reproducible design inputs or a committed merge step, regenerate the route raster and grid together, and compare the resulting 50 origins and 636-node graph in a non-writing audit. Document any intentionally graph-only ferry connections.

### P2-8 · A4/B3 · The fourteen famous-site lore records disappear during construction

**Evidence.** All fourteen entries have a valid region and prose, starting with Thiết Mã Cảnh at `assets/data/world_history.json:105604`. `src/gameplay/world/world_builder.gd:683-712` copies name, gloss, tile, region and mechanical fields but drops lore and provides no continent ID. Requesting the site's place lore returns an empty dictionary at `src/gameplay/session/game_query.gd:1276-1283`. The only other direct reader of `famous_sites` is the event data validator.

**Fix.** Preserve a stable famous-site key and resolve localized lore in a separate namespace before the continent-ID early return. Test these fourteen independently of the 1,494 ordinary place entries. Keep editorial etymology notes private.

## P3

### P3-1 · A1 · Vietnamese interaction locks and scandal feedback retain English text

**Evidence.** With VI selected, inspect an attainable but unmet parity or affinity requirement. `src/gameplay/interaction/interaction_rules.gd:733-754` constructs English reasons. `src/gameplay/interaction/interaction_service.gd:129,211` forwards them and `src/ui/windows/character_window.gd:1375,1477-1482,1500-1511` adds a literal `[Locked]` or embeds the raw reason in a tooltip. The righteous-sect scandal effect at `src/gameplay/interaction/interaction_service.gd:2070-2080` likewise formats an English sentence.

**Fix.** Carry reason IDs and values through the view and resolve labels, thresholds and effect feedback in the active locale. Reopen or refresh a blocked interaction after switching languages.

### P3-2 · B2 · Đinh Vạn Tác still describes his wife as present after bereavement

**Evidence.** Start with `dinh_van_tac` and `lieu_tay_sa` married, then let her die and greet him or request a rumour. `assets/data/npc_dialogue_lines.json:9266-9278` names Liêu Tẩy Sa literally and describes current actions. `src/gameplay/interaction/dialogue_voice.gd:407-446,961` filters token availability, but ordinary personal variants with literal names remain eligible when the live spouse changes.

**Fix.** Put the lines behind the specific living-pair condition and add neutral or late-spouse variants for both languages. Check a surviving, widowed and remarried speaker.

## Verified clean checks and qualifications

### A1–A2 · Interaction and authored age floor

- Direct Charm, Dao Companion and Song Tu verbs route through eligibility (`assets/data/npc_interactions.json:579-608,736-760,832-848`, `src/gameplay/interaction/interaction_rules.gd:632-758,874`). Structural blocks are suppressed at `src/gameplay/interaction/interaction_service.gd:124,504` and `src/ui/windows/character_window.gd:1357`. The latter resolves the SocialStatusBadge at lines 2362-2388 from current status, with EN/VI terms resolved at `src/gameplay/session/query_common.gd:539-581`. Menu chrome refreshes at `src/ui/windows/game_menu.gd:622-627,818`.
- Song Tu retains its source-trait gate. Spouses require friendly affinity and bypass parity. Non-spouses require close affinity and a qualifying sect or mutual trait. Accepted non-spouse Song Tu in the player's `chinh` sect applies the configured −8 standing request through `change_standing` and returns the actual delta (`assets/data/npc_interactions.json:51`, `src/gameplay/interaction/interaction_service.gd:2064-2080`). No separate global reputation deduction was found. Spouse and refusal paths avoid this penalty.
- Recomputed age from 1200 minus birth year, then applied the first eligible year for delayed arcs. The 12 immediate and four delayed `story_dl_` cases and 19 immediate plus five delayed courtship cases meet 18 at first eligibility. The three previously suspect English callbacks were corrected. Rechecked `st_s2_bnl_3a`, `st_s2_smd_3`, `st_s2_ndd_1` and the Ôn ward in `st_a8o_04_1` (`assets/data/l10n/en/events_stories.json:7975,8633,9030-9047,32522`, `assets/data/l10n/vi/events_stories.json:5070,5728,6125-6142,29617`). Also checked the opening and sequel age strings against base stories and cast-life data. This does not close the generic hook in P0-1.

### A3–A5 · World construction, routes and historical continuity

- All 34 master ties link distinct living disciples to living masters, with zero current conflicts and a minimum 38-year gap. The minimum explicit master-field gap is 15. `src/gameplay/world/world_builder.gd:583-620` preserves an existing different resolvable master before importing through `set_master`. All 11 fallen sects have resolvable ruins including Phi Tuyết #1394 (lines 309-312). The 1,851 living records include 130 elderly appearances. Lines 1680-1702 synchronize the visual band and old-age flag in both directions.
- The 34 canonical relics resolve to distinct Grade-4 unique templates. Thirteen are accounted for in authored equipment, three further held entries resolve to living owners and 18 are lost. The builder orders cast items before the ordinary named sweep, checks availability and handles canonical holders and places (`src/gameplay/world/world_builder.gd:66,83,1523-1563,1611-1652`). All 743 previous template IDs survive, with 11 additions and 754 corresponding combat records in `assets/data/items_named.json` and `assets/data/combat_library.json`. This verifies template identity and source-level deduplication, not stable sequential database IDs between different world builds.
- 50 active sect keys map to 50 Tông Môn origins. All 14 famous sites have positive regions. The added Vương, Thẩm and Lâm groups have six living members each at #86, #57 and #60. They are named residents with personal dialogue. The player-family generator deliberately filters out `cast_key` at `src/gameplay/session/game_session.gd:2754-2773`, so a clan origin does not automatically make these eighteen the player's immediate relatives.
- Across 1,011 historical events I found no pre-birth person references. Four references after death are retrospective or commemorative (`N-thien_xu-12`, `N-lac_ha-02`, `N-thinh_vu-09`, `N-yen_quang-03`). The A7 fallback set now comprises 06, 07, 16, 18, 19, 37, 38, 40, 41, 42 and 45 (`assets/data/world_scripted_events.json:31601-37770`). Inline EN/VI legacy fields are present and the ten obsolete legacy overlay records are gone.
- Traced deterministic selection, actor substitution, ties, technique dissemination, geopolitical references, flag application and chronicle people at `src/gameplay/world/scripted_world_events.gd:285-503,562-571,716-776,1358,1671-1765`. Legacy rendering reaches `src/ui/l10n/loc.gd:676-710`. Fallback selection does not consume the shared tick RNG. This claim is limited to actor resolution and legacy dispatch, with separately keyed gear logic outside it.

### B1–B2 · Family, economics, diplomacy and dialogue

- 105 starting `dao_lu` pairs use 210 unique living married endpoints. No pair shares a surname, direct kin or master tie, underage endpoint or strict-celibate membership. The 136 widowed records split into 122 vowed and 14 open. All 36 explicit late-partner keys resolve to deceased records (32 and four). All 30 cities have living cast. The policy distribution is 40 open, four elder-celibate Quán, two restricted, two hereditary, one dual-cultivation and one strict.
- Five Thiên Xu elders now have Kết Đan stage 3 and births in 840, 850, 855, 865 and 875. Ten Thiên Xu Nguyên Anh remain. `thinh_vu`, `hong_dau`, `da_quang`, `thu_phan` and `vu_linh` agree across history, continent origins and sect membership. The ten added relations split into four border disputes, three grudges, two counter-coalitions and one pact. `src/gameplay/sects/sect_politics.gd:395-414` now honors the authored types. Six vassals have adjusted loyalty 36–42. Kim Cốc Viên has two deceased historical figures, founder Thạch Kim Cốc and last head Lục Hàn Châu (`luc_minh_chau`), not two simultaneous founders.
- Traced killer precedence and shared estate selection at `src/gameplay/world/world_ticker_demographics.gd:204-211,249`. `src/gameplay/world/inheritance.gd:73-116,173-246` checks living spouse, kin, disciple, master and fallback. Hereditary leadership compares eligible non-player sect kin with the configured +1 realm advantage, falling back to ordinary succession. `src/gameplay/economy/world_money.gd:2055-2084` uses ledger transfers for an NPC, bound player or sect, then accounts for heirless loss by explicit burn and possible market stash. No second award appeared in this path. Spouse, kin, parents and children are deduplicated at `src/gameplay/interaction/interaction_service.gd:2840-2895`.
- `src/gameplay/interaction/dialogue_voice.gd:178-247,372-448,550-570,736-751,996-1007` selects spouse address forms, pre-bond responses and qualifying world reactions. Checked Băng Tâm bond text, reachable refusal buckets with at least two variants, the eighteen new clan speakers and Đinh Vạn Tác in base and EN/VI. For all 36 world-flag lines and 14 regional rumours I matched 50 distinct keys to world-scope writers, including 23 scripted-world mutations, 18 staged story producers and nine hook producers. Checked immediate prerequisites, schema and overlay parity. A producer exists for each key. The audit does not guarantee every branch occurs in one life.

### B3–B4 · Sects, Wonders, items and lore

- The 15 suffix mappings, including gender-sensitive Abbess and Manor Lady, reach the head display via `src/gameplay/sects/sect_members.gd:53-70,109-131` and `src/ui/windows/sect_window.gd:381-389`. All 50 sects resolve among ten archetype presets. The builder now propagates the authored field even for the 12 records whose fallback differs (`src/gameplay/world/world_builder.gd:277`, `src/gameplay/sects/sect_members.gd:134-158`, `src/gameplay/sects/sect_economy.gd:162`).
- All 12 starting Wonders carry EN/VI names and lore, including #214. The kind-sensitive override lookup and serialization preserve custom fields by inspection. The live display gap is P2-3. All 1,494 ordinary place records have EN/VI coverage, including #1394. `src/gameplay/session/game_query.gd:1276-1307,3360` resolves place fields and exposes the seat's look. `src/ui/greybox/map_screen.gd:3812` requests place lore.
- The 445 set items resolve their set stories. The card renders the set story independently and suppresses duplicate lore (`src/ui/windows/item_card_view.gd:1040-1045,1495-1504`). Codex uses the story only as a fallback after individual lore (`src/ui/windows/codex_window.gd:850-869`). All 445 have individual lore in both languages, so this fallback does not imply 445 additional visible Codex stories. Counts exclude the lives bucket and the stale book specification was removed (`src/gameplay/session/game_query.gd:6072-6094`, `src/gameplay/meta/codex_store.gd:95-110`, `src/gameplay/meta/codex.gd:244-279`).
- Compared 269 manuals against baseline. Edits to the 11 fallen and 50 signature manuals preserve mechanical fields. All signature references resolve. The 69 folklore changes split into two creature groups of eight, 28 herbs and 25 materials. The differences are descriptive, preserving Formula B inputs. Provenance lookups reach the card and Codex. The Đạo Ngôn path resolves localized quotes in `src/ui/dao_do/way_glimpse_modal.gd:485-503,531-532,1094-1096`, `src/ui/dao_do/way_graph_view.gd:1353,1503-1509,1599` and `src/ui/tooltip/tooltip_layer.gd:852-864`. Current quote coverage is 301, including later additions.

### B6 · Lifecycle content

- Counted 48 hooks across 11 trigger families and 12 stories with 36 stage templates. Nonterminal choices have advancement paths. EN/VI labels and outcome records match the audited templates. `st_a7e_03_3` is synchronized (`assets/data/events_stories.json:16743`, `assets/data/l10n/en/events_stories.json:15954`, `assets/data/l10n/vi/events_stories.json:13049`). Display overlay lookup preserves original choice indices. Delivery and history exceptions are P1-5 and P2-1/2.

## Not assessed

No Godot or GdUnit4 invocation, screenshot inspection, visual sign-off, running-world observation, actual save round-trip, full simulation, measured money-conservation run, seed replay or exporter execution. The review does not certify every weighted branch, translation nuance, historical name substitution or timing interaction. Existing Phase C/D-only defects, zh_CN and any work outside the listed A/B scope are excluded. The next verification should exercise the six blocking scenarios first, then compare live UI and persisted records in EN and VI.
