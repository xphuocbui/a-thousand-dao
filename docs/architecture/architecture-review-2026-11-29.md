## Architecture Review Report
Date: 2026-11-29
Mode: full
Workflow: standard
Engine: Godot 4.7 (4.7.1 installed — `4.7.1.stable.official.a13da4feb`)
GDDs Reviewed: 52 top-level `.md` files in `design/gdd/` (**47 system GDDs**, `47/47` carry `## Summary`; 5 non-system files: `game-concept.md`, `systems-index.md`, `npc-traits-catalogue.md`, `gdd-cross-review-2026-11-05.md`, `gdd-cross-review-2026-11-29.md`)
ADRs Reviewed: 14 (`ADR-0001` through `ADR-0014` — **14 Accepted, 0 Proposed, 0 Deprecated, 0 Superseded**)

Reviewed-Content-Hash: docs/architecture/adr-0001-combat-engine-in-godot.md e3ce39a08662a48093090b7518ac57f22bdcd559
Reviewed-Content-Hash: docs/architecture/adr-0002-random-streams.md a9e56947f6feff080479a4d47cbd9a85cb0f9b64
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 66f580acfe9dcc44b083287e529d1511122319e3
Reviewed-Content-Hash: docs/architecture/adr-0004-dao-do-from-the-drawn-map.md 2f616ecb6e3cfdbff33d7a3a1d3b8ac80840d291
Reviewed-Content-Hash: docs/architecture/adr-0005-tooltip-layer.md 09d65527b0438c0974561872c9128e69ed9cece0
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md a7abfdcdd3f074746b85647f95effeceb4eaf1b7
Reviewed-Content-Hash: docs/architecture/adr-0007-frontend-block-in-saves.md 6b50a70ec74ef5a7d5c4e6cb05c542eac754eb78
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md 9faade2885705d6d31d8c3edeab9dc3c187232e5
Reviewed-Content-Hash: docs/architecture/adr-0009-world-depth-export.md bcad6d75ecde3e449c6d053f4c5450e354ea7d4d
Reviewed-Content-Hash: docs/architecture/adr-0010-string-externalization.md b9e298c06623c52fbf61204de40a361e9c31f7c2
Reviewed-Content-Hash: docs/architecture/adr-0011-save-format-and-worlddb-persistence.md 1a21ccff2430aaabffbb9d9bb44a445db4c165d2
Reviewed-Content-Hash: docs/architecture/adr-0012-data-driven-config-and-registry.md f233a05f17819e41e8c304472907840925c744d3
Reviewed-Content-Hash: docs/architecture/adr-0013-stat-sheet-and-provider-interface.md 05c7b10425639c7900d86066562965c432e0ff43
Reviewed-Content-Hash: docs/architecture/adr-0014-world-scale-and-simulation-budget.md c8884ade3bed291feebdf966d966d944d2cc0709
Reviewed-Content-Hash: design/gdd/achievements.md efea7967e3099871f8717b3d3395b62c5a3a7832
Reviewed-Content-Hash: design/gdd/alchemy.md 2e411d4869b8d5ab714732770de9f501c7549a26
Reviewed-Content-Hash: design/gdd/artifact-refining.md 2791c520271c8f56ea7340bf470819cff7f2c87d
Reviewed-Content-Hash: design/gdd/balance-harness.md d7794abff2b373bddf8027cbb74f998739b602ce
Reviewed-Content-Hash: design/gdd/canh-gioi.md 6e215001c313faf90df4dba920e0ad3c780d5e99
Reviewed-Content-Hash: design/gdd/cave-abode.md 24aff4724b1f6bb7782984ca2ec0e04dbcd03853
Reviewed-Content-Hash: design/gdd/character-stats.md 5f203605a70adb47435f4c066d3f5107b128271a
Reviewed-Content-Hash: design/gdd/codex-karmic-carryover.md 2e644274e090a150ec46c2d1df21c958ecb8053b
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 3ffa7155480537a532063a7fa86bdfdf0b841587
Reviewed-Content-Hash: design/gdd/combat-defence.md 01b8a5aee5f1d1ed62e239ec02158557d11d3cf5
Reviewed-Content-Hash: design/gdd/combat.md 84b712511dd8b15ce3f4c362e74c4824efd57523
Reviewed-Content-Hash: design/gdd/cong-phap.md 09613cb4a7a51fb6f2200a0aaceef88cc35f2c65
Reviewed-Content-Hash: design/gdd/dao-do.md dd59cfccf694bf916564972553be5c6c71a611a1
Reviewed-Content-Hash: design/gdd/dao.md b3e1b6d30f9d47b298289e20d405cbc434dc5418
Reviewed-Content-Hash: design/gdd/data-driven-config.md ca9aac92b0ec6606b433dd260015b210388d363b
Reviewed-Content-Hash: design/gdd/debug-terminal.md a310075a3916edbc964150ab9649f90c77337c89
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md c80345c96fb136adb3031bcf7d0803c28def0d8f
Reviewed-Content-Hash: design/gdd/effects.md 26e0c5158879b418c95daf549a4877d87b00d9cd
Reviewed-Content-Hash: design/gdd/event-engine.md f46711c58d1c639bb5a491f2ef756727a9f29509
Reviewed-Content-Hash: design/gdd/formations.md 8004ae5dbd0b9d8b7e7ffe359ae516ec8273f597
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/gdd-cross-review-2026-11-05.md 38354eddb0586d34b024e781910689c9b02d4e5f
Reviewed-Content-Hash: design/gdd/gdd-cross-review-2026-11-29.md 3f81fd6cdcac9f5b04a425227dc2e777e2db695c
Reviewed-Content-Hash: design/gdd/guidance-layer.md 16021cd1eb8c8bf75b32c2a9db6d7def2222af7e
Reviewed-Content-Hash: design/gdd/item-database.md 553f1e9901d414cf3d5b4a05d173562d7c2c2f0a
Reviewed-Content-Hash: design/gdd/linh-can.md 03bd58f201c147f074e03580fa02e040470aeddc
Reviewed-Content-Hash: design/gdd/living-world-tick.md 99a70bee07c300bc9d8dd7aa3382b7dcc74477f2
Reviewed-Content-Hash: design/gdd/localization.md 2186a2dba4975c91ce7e88e130bee3fe4b126072
Reviewed-Content-Hash: design/gdd/market.md df1c5ccf3102fbb41285dd258031491d59b75865
Reviewed-Content-Hash: design/gdd/modifiers.md e536c5b1d11937a5679539d3e6a6a709e37b1f5b
Reviewed-Content-Hash: design/gdd/npc-builds.md dbea7d1084e9b30d1159a1c6fd995cbe1db5a2a0
Reviewed-Content-Hash: design/gdd/npc-interaction-dialogue.md 6f84c32e5434eb9ad2a54bdea213497eb590c541
Reviewed-Content-Hash: design/gdd/npc-relationships.md 99a5596fa20c973a59bd94b6f0e158d7ea590157
Reviewed-Content-Hash: design/gdd/npc-traits-catalogue.md 97fe8139a773abf26f93ea610b595463e41f307c
Reviewed-Content-Hash: design/gdd/npc-traits.md de2f2b3cb5be1f54182751f55d19c40eca1323e8
Reviewed-Content-Hash: design/gdd/power-rankings.md c65022dbe34b7e1cd3a24812f7616e488934a6cb
Reviewed-Content-Hash: design/gdd/progression-edges.md fe53a6d8401e66967d7525a3240034ab91927df5
Reviewed-Content-Hash: design/gdd/provinces.md 8e9dc6a42342783dcdd2c34a7a40a6d66d36a441
Reviewed-Content-Hash: design/gdd/quests.md c97f105e9e9949a3f800ab6df128d8e4cfcf1884
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 00821c47321f31fec24f6cf21cfa27d95212fff8
Reviewed-Content-Hash: design/gdd/save-load.md d31d257dd202fa737f7c9eeab2443776de3bebd0
Reviewed-Content-Hash: design/gdd/sects.md fd33ba85126d4646653e539eb0e570636173b17e
Reviewed-Content-Hash: design/gdd/spirit-beasts.md 5f076850175045c742df164177ad11ceaa734ab9
Reviewed-Content-Hash: design/gdd/spirit-herbs.md d72932dd5276b41ac4d0da6e6188fee267ce6768
Reviewed-Content-Hash: design/gdd/systems-index.md 39a514a003903620f106dd5921d5a7f77a9bc5d3
Reviewed-Content-Hash: design/gdd/talismans.md 20bd44c556c2d6403518301c7277a0abb6d0fc05
Reviewed-Content-Hash: design/gdd/thien-kiep.md f018e33424216be8c56d74c5fdcf6598baea4957
Reviewed-Content-Hash: design/gdd/time-and-turn.md 9376614bea3d297a0b92e8098bdbb4e7d878672c
Reviewed-Content-Hash: design/gdd/trade-goods.md e4209d0b7c32f47a458a0a1d5c20fe8ac7f99ca5
Reviewed-Content-Hash: design/gdd/travel-map.md c5b5d5aa1010fcd66e8732bb53d0ec7835a6d497
Reviewed-Content-Hash: design/gdd/world-database.md 5618efb650e8ce8ef12eaba77907aa2ffe79c61e
Reviewed-Content-Hash: design/gdd/world-generation.md c88c9e0f5cc29ffe5794b85bc9d24792b4cf789c
Reviewed-Content-Hash: docs/architecture/tr-registry.yaml 65648952f50617535ff1d6ba4040e45381bb23e2
Reviewed-Content-Hash: docs/architecture/architecture.md dfbb66556aa89f5ab52c69018eed432f651e8c1e
Reviewed-Content-Hash: docs/engine-reference/godot/VERSION.md 1cb94d877f72e90eb4f84a912b748fbe2d6cc473
Reviewed-Content-Hash: docs/engine-reference/godot/breaking-changes.md 9b8d8f98f4813a2374bc8e43598bc9b6e2191a3a
Reviewed-Content-Hash: docs/engine-reference/godot/current-best-practices.md 827062c832efc5343fb81bb15280586e5dc6b321
Reviewed-Content-Hash: docs/engine-reference/godot/deprecated-apis.md f508f0ef094de410a01fc6792c8e4e4677fdf10c
Reviewed-Content-Hash: docs/engine-reference/godot/modules/animation.md 4bce2779cc0d41b2aa12bd5e82fac12c53156621
Reviewed-Content-Hash: docs/engine-reference/godot/modules/audio.md d0f6de82e7d2e8f111508b44e607de502803fcb4
Reviewed-Content-Hash: docs/engine-reference/godot/modules/input.md fc6c9931d44a3fa0c9df3a250a646d0c77b19e45
Reviewed-Content-Hash: docs/engine-reference/godot/modules/navigation.md 54c79b925ecead33ed242efbc6ff52ad4e3a6e32
Reviewed-Content-Hash: docs/engine-reference/godot/modules/networking.md c5dfbada9d7f8da0dc78e7038c45f80da41ec368
Reviewed-Content-Hash: docs/engine-reference/godot/modules/physics.md a7d6386afee5ab2c513a6e0a5206a764f2b44a7b
Reviewed-Content-Hash: docs/engine-reference/godot/modules/rendering.md 97551ebe56c07d9ce19acc9bd277128a62ce25c8
Reviewed-Content-Hash: docs/engine-reference/godot/modules/ui.md 7c9b24a009ea61211873e959bdfc76cca77613ff
Reviewed-Content-Hash: project.yaml 133207ed97f1c717b9f7061b6c83a7a339505b82
Reviewed-Content-Hash: .agents/docs/technical-preferences.md 99d8f5af90a46636de9f22ce4282cdc89febe1c5
Reviewed-Content-Hash: docs/consistency-failures.md 4ad645d98c6d08351e51200ecc782ad84be0791c
Reviewed-Content-Hash: .agents/skills/architecture-review/SKILL.md 7b8264b10a6cdc5dd313612ea11d9e02f484b192
Reviewed-Content-Hash: .agents/skills/architecture-review/references/1-load.md 67964282a6630cdfd9f7d34864f063290aef4952
Reviewed-Content-Hash: .agents/skills/architecture-review/references/2-extract-requirements.md 0c96ee88dd722aab66c476578685e9a461ce29a9
Reviewed-Content-Hash: .agents/skills/architecture-review/references/3-traceability.md acebe51081175b41f21147c27db5983403a1259a
Reviewed-Content-Hash: .agents/skills/architecture-review/references/4-conflicts.md b7a2bf6495a6b36d4f08c3d4c20e57b246ade5cd
Reviewed-Content-Hash: .agents/skills/architecture-review/references/5-engine.md 95f7d30a8a561c9a3393fb4539f9c574ced327d8
Reviewed-Content-Hash: .agents/skills/architecture-review/references/6-document-coverage.md cbdfcc2fc2198ea34f4e1801b821efd4df6bf8f2
Reviewed-Content-Hash: .agents/skills/architecture-review/references/7-report.md a3a5678a7b747bd15d7aeb7cffbded7510bbb3bf
Reviewed-Content-Hash: .agents/skills/architecture-review/references/8-write.md 72736b41900edfaa09f270f84afbe2eed623c693
Reviewed-Content-Hash: .agents/skills/architecture-review/references/9-handoff.md b5c9353609cbe05bb5683b12056304da12c386bc
Reviewed-Content-Hash: .agents/skills/architecture-review/references/lens-engine.md 080db64ba3ec43a105b4b5581fee044eeea8011f

---

### Freshness Check & Scope Delta (vs. `architecture-review-2026-11-22.md`)
- `review-receipts.sh check` against `docs/architecture/architecture-review-2026-11-22.md` (`Mode: full`, `Workflow: standard`, `Verdict: FAIL`, 6 ADRs / 34 GDD files / 30 TRs) found zero `UNRESOLVED` globs and zero `GONE` files, with broad substantive changes across every phase:
  - **ADRs:** `8 NEW` (`ADR-0007` through `ADR-0014`), `5 CHANGED` (`ADR-0001`, `0002`, `0003`, `0005`, `0006`), `1 UNCHANGED` (`ADR-0004`). All 14 ADRs are now `Accepted`.
  - **GDDs:** `18 NEW` `.md` files (`17` new system GDDs + `gdd-cross-review-2026-11-29.md`), `33 CHANGED`, `1 UNCHANGED` (`gdd-cross-review-2026-11-05.md`). All `47/47` system GDDs carry `## Summary`.
  - **Global inputs `CHANGED`:** `docs/architecture/architecture.md` (Version 2, `2026-11-29`), `docs/architecture/tr-registry.yaml`, `project.yaml`, `docs/consistency-failures.md`, `docs/engine-reference/godot/*.md` & `modules/*.md`, and `.agents/` skill/reference files.
- **Scope note:** All 14 ADRs, `architecture.md` v2, `tr-registry.yaml`, `docs/registry/architecture.yaml`, `docs/engine-reference/godot/*`, empirical 4.7.1 probes (`godot-471-api-probes-2026-11-29.md`, `export-probe-2026-11-29.md`), and all 47 system GDDs (targeted extraction across performance, persistence, determinism, config, localization, threading, and scale contracts) were audited. No `production/epics/` exists yet, so Phase 3b RTM story/test linkage did not run. Phase 5's engine specialist look ran inline from `references/lens-engine.md` (no subagents spawned).

---

### Traceability Summary
| Metric | 2026-11-22 Baseline | 2026-11-29 Review | Delta |
|---|---:|---:|---:|
| **Total registered TRs** | 30 (`28` active, `2` parked) | **34** (`32` active, `2` parked) | `+4` new (`TR-config-001`, `TR-l10n-001`, `TR-ach-001`, `TR-save-004`) |
| ✅ **Covered (Accepted ADR)** | 9 (`30.0%` total / `32.1%` active) | **30** (`88.2%` total / **`93.8%` active**) | **`+21`** (**`100%` of Foundation, Core, Application, and Presentation critical TRs**) |
| 🟡 **Covered (Proposed ADR)** | 2 | **0** | **`-2`** (`ADR-0005` & `ADR-0006` Accepted 2026-11-29) |
| ⚠️ **Partial** | 5 | **1** (`TR-travel-001`) | **`-4`** (`TR-sim-002`, `TR-save-001`, `TR-modifiers-001`, `TR-meridian-001`, `TR-ui-001` all closed; `TR-travel-001` moved from Gap to Partial) |
| ❌ **Gaps** | 12 | **1** (`TR-dao-001`) | **`-11`** (all Foundation/Core/World-Scale/Codex gaps closed by `ADR-0010`–`0014`) |
| ➖ **Parked (deprecated)** | 2 (`TR-llm-001`, `TR-llm-002`) | **2** (`TR-llm-001`, `TR-llm-002`) | `0` (`#29` LLM Game Master parked 2026-11-15) |

Full traceability matrix: `docs/architecture/requirements-traceability.md`.

### Coverage Gaps (Non-Blocking under `workflow: standard`)
- ❌ **`TR-dao-001`**: `design/gdd/dao.md` → `#39` The Way (*Đạo*) → *"94 Ways, each a graph of about 150 nodes"* (`~14,000` nodes in `dao.json`, loader & save/UI schema).
  - **Layer:** Feature (explicitly deferred to Milestone 3 `Alpha` in `docs/architecture/architecture.md:284, 292`; non-critical under `workflow: standard`).
  - **Suggested ADR:** `/architecture-decision the-way-94-way-graph-loader` (before Milestone 3).
  - **Domain:** Data loading / Progression · **Engine Risk:** LOW.
- ⚠️ **Partial — `TR-travel-001`**: `design/gdd/travel-map.md` → `#25` Travel & Map → *"One authored tile continent built from index images and stored by a build tool"*.
  - **Layer:** Feature (non-critical under `workflow: standard`).
  - **What is covered:** Province records (`705` provinces, `Provinces.season`, `provinces_version`) in `ADR-0008`, world-depth cast/history export (`world_history.json`, `world_data_version`) in `ADR-0009`, and `MapKnowledge` bitset / fail-closed `map_version` check against `world_continent.json` in `ADR-0011`.
  - **What lacks a dedicated ADR:** The continent index-image → binary grid/qi build tool (`tools/design/map/export_continent.py` / `land_qi.py` → `assets/map/continent_11_qi.bin`, offline build `<= 60 s`), painted far-paper/near-relief tile atlas pipeline, and `TravelGrid` routing (`<= 50 ms` per query).
  - **Suggested ADR (advisory / optional unless pipeline changes):** `/architecture-decision fixed-world-continent-map-pipeline` · **Engine Risk:** LOW.

---

### Cross-ADR Conflicts
- **Known conflict-prone areas (`docs/consistency-failures.md`):** Prior entries are all GDD-level numeric/formula drift when one document amends a constant or formula copied elsewhere. No prior architecture-level conflicts exist; the same pattern applies to cross-ADR copied facts (status labels, node counts, and signature errata).
- **Hard Cross-ADR Conflicts (🔴):** **None (`0`).**
  - **Data ownership:** Clean and disjoint across all 14 ADRs (`DataRegistry`/`GameData` `ADR-0012`; `WorldDB` `ADR-0011`/`0014`; `SaveStore`/`CodexStore`/`AchievementStore` `ADR-0011`; `"frontend"` 4-key block `ADR-0007`; `StatSheet`/`Ladder` `ADR-0013`; `GameSession` `ADR-0006`/`0002`; `RatingService` `ADR-0003`; `Loc`/`LocaleFormat`/`TextNorm` `ADR-0010`).
  - **Integration contracts:** Previously flagged inconsistencies from `2026-11-22` are all resolved — `ADR-0005` ↔ `ADR-0006` mutual cycle broken (`ADR-0005` depends on `ADR-0006`; `ADR-0006` lists `ADR-0005` in `Enables`), `ADR-0003` Engine Compatibility & Fallback reconciled with Decisions 13 & 13a, `ADR-0007` reconciled with `ADR-0006` D6 & `ADR-0011` D5/D6.4, and `ADR-0008` `provinces_version` & `Provinces.season(gd, db, season_i, year)` errata reconciled with `ADR-0011` & `ADR-0014`.
  - **Performance budgets & threading:** Consistent across the two documented concurrency boundaries (`BackgroundCall` single worker thread in `ADR-0006` D6; off-process `-- --rating-worker` pool in `ADR-0003` D13/D13a; serial `WorldTicker` in `ADR-0014`).
- **Non-blocking structural / editorial findings (Housekeeping, not conflicts):**
  1. **Missing ADR template sections (`adr-status.sh`):**
     - `ADR-0004` omits `Performance Implications` *(load time & `AC-KMD-54` allocator budget are now governed in `ADR-0014`)*.
     - `ADR-0007` omits `Risks`, `GDD Requirements Addressed`, `Performance Implications`, and `Migration Plan` *(4 sections missing — traceability finding)*.
  2. **Stale parenthetical `Proposed` labels in `ADR Dependencies` prose:** `ADR-0007:32` (`ADR-0006`, `ADR-0011`), `ADR-0011:34, 363` (`ADR-0006`), `ADR-0013:35` (`ADR-0005`, `ADR-0006`), and `ADR-0014:34` (`ADR-0006`) still say `Proposed` even though all 14 ADRs are `Accepted`.
  3. **Minor Đạo Đồ node-count wording drift:** `ADR-0004:33, 48, 118` and `ADR-0014:34` cite `8,057` nodes (`7,295` marks), whereas `design/gdd/dao-do.md`, `docs/architecture/architecture.md:100`, and live `assets/data/dao_do_map.json` hold **`8,051` nodes (`7,289` Dao marks)**.

---

### ADR Dependency Order
Deterministic `adr-dep-graph.sh docs/architecture` output: **14 ADRs**, **0 `NO_DEPS_SECTION`**, **0 `UNFILLED_DEPS`**, **0 `CYCLE`**, **0 `BLOCKED_BY_CYCLE`**, **0 unresolved dependencies** (all 14 `Accepted`).

**Recommended ADR Implementation Order (exact topological `ORDER:` from `adr-dep-graph.sh`):**
- **Foundation / Root (no dependencies):**
  1. `ADR-0001`: The Combat Engine in Godot *(Accepted)*
- **Tier 1 (depends on Root / Foundation):**
  2. `ADR-0002`: Random Streams *(requires `ADR-0001`)*
  3. `ADR-0003`: Fight-Based Power Ratings *(requires `ADR-0001`, `ADR-0002`)*
  4. `ADR-0004`: Đạo Đồ from the Drawn Map *(requires `ADR-0001`, `ADR-0002`)*
  5. `ADR-0012`: Data-Driven Config, Validation, and Worker Snapshot Contract *(requires `ADR-0003`)*
- **Tier 2 (Core & Foundation Utilities):**
  6. `ADR-0010`: String Externalization, Localization, and `TextNorm` *(requires `ADR-0002`, `ADR-0012`)*
  7. `ADR-0013`: `StatSheet`, Provider Interface & Realm Ladder Contract *(requires `ADR-0001`, `ADR-0004`, `ADR-0012`)*
- **Tier 3 (Application Facade, UI, & World Records):**
  8. `ADR-0006`: `GameSession` Facade and Frontend Rule *(requires `ADR-0002`, `ADR-0003`, `ADR-0010`, `ADR-0012`, `ADR-0013`)*
  9. `ADR-0005`: Tooltip Layer *(requires `ADR-0006`, `ADR-0010`, `ADR-0013`)*
  10. `ADR-0008`: Provinces as World Records and the Economy's Unit *(requires `ADR-0002`, `ADR-0006`)*
  11. `ADR-0009`: The World-Depth Export *(requires `ADR-0001`, `ADR-0002`, `ADR-0004`, `ADR-0006`, `ADR-0008`)*
- **Tier 4 (Persistence, Frontend Save Block, & World Scale Integration):**
  12. `ADR-0011`: Save Format and `WorldDB` Persistence *(requires `ADR-0002`, `ADR-0006`, `ADR-0008`, `ADR-0009`, `ADR-0010`, `ADR-0012`)*
  13. `ADR-0007`: The Frontend's Own Block in Save Files *(requires `ADR-0006`, `ADR-0011`)*
  14. `ADR-0014`: World Scale, Tick Order, and Simulation Budget *(requires `ADR-0001`, `ADR-0002`, `ADR-0003`, `ADR-0004`, `ADR-0006`, `ADR-0008`, `ADR-0009`, `ADR-0011`, `ADR-0012`, `ADR-0013`)*

---

### GDD Revision Flags (Architecture → Design Feedback)
All GDD assumptions are consistent with verified Godot 4.7.1 engine behavior (Probes #1–#5 and the release-export probe). Two minor GDD-vs-Accepted-ADR wording discrepancies remain and should be synced before their Milestone 0 / Phase C stories close:

| GDD | Assumption in GDD | Reality (from Accepted ADR) | Action |
|---|---|---|---|
| `design/gdd/living-world-tick.md` (`Rule 7`, `AC-LW-13` `:415`, `OQ 6` `:451`) | *"The duel does not injure or kill in the Vertical Slice"* / *"neither fighter's `alive` changes"* | Accepted `ADR-0014` Decision 2b (S5) & Risk 3 (matching shipped `world_ticker.gd:134–137` and `npc-builds.md` F7) allow lethal world duels (`duel_kill_p = 0.05`, `duel_kill_p_max = 0.25`) with `humbled` and rival tie enqueue | Sync `living-world-tick.md` Rule 7, `AC-LW-13`, and OQ 6 to `ADR-0014` S5 |
| `design/gdd/travel-map.md` (`AC-TM-138` `:1846`) | *"after 400 seasons the save's map delta is ≤ 500 KB, and a load including the stored map takes ≤ 3 s"* | Accepted `ADR-0011` Decision 4 & `travel-map.md:511` retired seed-plus-delta persistence in favor of full 20/21-table `WorldDB` snapshots (`<= 25 MiB` total save, `<= 2.0 s` p95 off-thread load) | Sync `AC-TM-138` `:1846` wording to `ADR-0011` D4 (`save-load.md` `AC-SL-26`) |

*(Note: `design/gdd/debug-terminal.md:41` also still notes `ADR-0006` as `Status: Proposed` — trivial editorial note, not a behavioral conflict. Per headless delegation scope, `systems-index.md` was not modified by this run.)*

---

### Engine Compatibility Issues
- **Engine:** Godot 4.7 (`4.7.1.stable.official.a13da4feb` installed).
- **ADRs with `## Engine Compatibility` section:** **14 / 14**.
- **Version Consistency:** Consistent across all 14 ADRs (Godot 4.7 / 4.7.1). Zero stale version references.
- **Deprecated API References (`deprecated-apis.md`):** **None (`0`).** References to `DisplayServer.AccessibilityLiveMode` (`ADR-0005`, `ADR-0010`) and `OS.get_ticks_msec()` (`ADR-0014`) explicitly prohibit them in favor of `AccessibilityServer.AccessibilityLiveMode` and `Time.get_ticks_usec()`.
- **Post-Cutoff API Consistency (Empirically Verified on Godot 4.7.1, `2026-11-29`):** Zero contradictory assumptions across ADRs. All five empirical API probes (`production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`) and the release export probe (`export-probe-2026-11-29.md`) are faithfully codified:
  - **Probe #1 (retired `.duplicate(true)` risk):** `Dictionary.duplicate(true)` / `Array.duplicate(true)` cleanly deep-copy 3+ level pure JSON trees (`ADR-0006`, `ADR-0011`, `ADR-0013`); `duplicate_deep()` reserved for nested `Resource`s.
  - **Probes #2–#3 (`make_read_only()` & `store_var` gotchas):** Shallow `make_read_only()` closed by recursive post-order `DataRegistry.freeze()`, and `store_var(v, false)` / `get_var(false)` silent `EncodedObjectAsID` passthrough closed by `DataRegistry.validate_json_value()` (`ADR-0012`, `ADR-0003`).
  - **Probe #4 (AccessKit & IME gotchas):** `AccessibilityServer.AccessibilityLiveMode` typed enum, explicit `== 1` checks on tri-state `int` `DisplayServer.accessibility_*()` helpers (`-1` is truthy!), and `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` guard before `ime_get_text()` (`ADR-0005`, `ADR-0010`).
  - **Probe #5 (`.po`/`.mo` & `OptimizedTranslation` gotcha):** Direct `ResourceLoader.load()` as `Translation` (no `TranslationPO`, no `.import` needed), isolated `TranslationDomain`, and explicit ban on `OptimizedTranslation.generate()` because it silently drops all `msgctxt` entries (`ADR-0010`).
  - **Release Export Probe (`-s` stripping):** Godot 4.7.1 release templates strip `-s` / `--script` and `--path`; `ADR-0003` Decision 13a replaces `-s` with bootstrap `-- --rating-worker` user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard.
- **Open Unverified / `NOT SOURCEABLE` Runtime Gates (tracked for Milestone 0 Track 2 / Pre-Production):**
  1. **`ADR-0003` D13a release-export worker dispatch (`NOT SOURCEABLE` `OS.create_process` / `Thread`):** Decision 13a (`-- --rating-worker` minimal bootstrap scene + `TTD_RATING_WORKER=1` guard) is architected but **not yet landed in live `rating_worker_pool.gd` or re-verified in `TenThousandDaos.console.exe`** (live exported smoke boot still requires `--ratings-off` to prevent `-s` fork-bombing).
  2. **`ADR-0014` `WorldTicker` release-export profiling (`~459 ms → <= 150 ms`):** Live tick averages `~459 ms/season` against `TR-world-002` (`<= 150 ms` mean / `<= 250 ms` p99); Milestone 0 Track 2 profiling & optimization gate required before Pre-Production.
  3. **`ADR-0005` & `ADR-0010` live Windows desktop QA gates (user ruling A2):** Visible-window release-export tooltip demo (`1280×720` & `1920×1080`), NVDA/Narrator live screen-reader checks (tooltips + `LIVE_POLITE`), and live Telex/Unikey/EVKey IME + `Esc` focus check remain open for Pre-Production/Release QA.
  4. **`ADR-0001` post-Effect-slice release bench:** Re-verify `<= 50 ms` p95 after v5 Đạo Đồ + world-depth Effects (prior Slice 1–2 bench passed at `23.4 ms` worst p95).

#### Engine Specialist Findings (`references/lens-engine.md` — Godot)
1. **Factual Engine-Reference Contradiction in `docs/architecture/architecture.md:23` (Rendering):** `architecture.md:23` states *"D3D12 is the default on Windows since 4.6 (`renderer/rendering_method="forward_plus"`)"*. Per `docs/engine-reference/godot/modules/rendering.md:17, 70, 75` and `docs/engine-reference/godot/current-best-practices.md:83` (verified against Godot `main/main.cpp` through `4.7.2`), **Vulkan is still the Windows default driver; D3D12 is opt-in** (`rendering/rendering_device/driver.windows = "d3d12"`). Correct `architecture.md:23` so future shader/rendering decisions do not assume D3D12 by default.
2. **Node-Type, Autoload, and Scene-Tree Discipline:** Clean across all 14 ADRs. Every simulation and core module is plain `RefCounted` (`Fight`, `StatSheet`, `Ladder`, `DataRegistry`, `GameData`, `WorldDB`, `GameSession`, `SaveStore`, `TextNorm`, `Loc`, `LocaleFormat`, `TooltipChain`); zero global Autoload singletons added (`Loc` is explicitly root-constructed and dependency-injected per `ADR-0010`); no physics/raycast/per-entity `Timer` anti-patterns; `TooltipLayer` is a thin `Control` view with a documented `CanvasLayer` escape hatch if embedded popups are added (`ADR-0005`).
3. **Per-Frame Hover Allocation Guard (`ADR-0005`, `ADR-0006`, `ADR-0013`):** Confirm Milestone 0 Track 2 lands the `GameSession._read_cache` (`state_revision`-keyed) per-refresh caching for `GameQuery.breakdown()` (`game_query.gd:249`) so Callable tooltips never rebuild `StatSheet` per hover frame, and profile `TooltipLayer.words()` child traversal if dense tooltips exceed `1 ms`.
4. **Release Export Packaging & Bootstrap Hygiene (`ADR-0003` D13a, `ADR-0010`, `ADR-0012`):** `export_presets.cfg` `[preset.1]` (`2.06 GB` `.pck` after `reports/*, docs/*, addons/gdUnit4/*` trim, `67/67` JSONs, `3/3` fonts) should be tracked in git so filters (`*.po, *.mo, *.json, *.otf, *.ttf`) do not regress, and the `ADR-0003` D13a bootstrap `main_scene` must dispatch `--rating-worker` before preloading `map_screen.tscn` / `RosewoodTheme` so worker processes avoid GPU/texture/theme startup cost.

---

### Architecture Document Coverage
`docs/architecture/architecture.md` (Version 2, `2026-11-29`) is **current and comprehensive**:
- **Systems coverage:** **50 / 50** catalogued systems from `design/gdd/systems-index.md` (`#1–#48`, `#21a`, `#21b`) appear explicitly in the System Layer Map (`#29` LLM explicitly labeled Parked 2026-11-15; `#37` Game UI governed by `design/ux/`; `#38` Audio marked Full Vision / separate thread; `#39` The Way marked unbuilt, M3).
- **Data flows & API boundaries:** Complete across all 4 data flows (`S0` + `S1–S11` turn path, `result.events`/fights, off-thread Save/Load + `"frontend"` + profile stores, startup initialization & freeze) and all 9 API boundaries.
- **Orphaned architecture:** **None** (dormant `#29` `LlmService` explicitly marked Parked).
- **Minor items to update in `architecture.md` (non-blocking):**
  1. Fix line `23` Windows rendering driver claim (`D3D12 default` → `Vulkan default; D3D12 opt-in` per `modules/rendering.md:17`).
  2. Update lines `10` & `272` TR count from `30` (`28` active) to `34` (`32` active, `2` deprecated) after this review.
  3. Generate `docs/architecture/control-manifest.md` via `/create-control-manifest` (next step in Wave 3).

---

### Verdict: CONCERNS

**Zero blocking issues (`0` critical gaps, `0` hard conflicts, `0` dependency cycles, `14/14` ADRs `Accepted`).**
Under `workflow: standard`, **100% of Foundation, Core, Application, and Presentation technical requirements (`30 / 32` active TRs; `93.8%`) are covered by `Accepted` ADRs**, closing all 4 Blocking Issues from the `2026-11-22` `FAIL` report. The verdict is **CONCERNS** (not `PASS`) because:
1. `1` Feature-layer Gap (`TR-dao-001`, `#39` The Way — explicitly deferred to Milestone 3 `Alpha`) and `1` Feature-layer Partial (`TR-travel-001`, continent build pipeline & `TravelGrid` routing) remain.
2. `docs/architecture/architecture.md:23` states D3D12 is the Windows default driver since 4.6, contradicting `docs/engine-reference/godot/modules/rendering.md:17` (Vulkan default through 4.7.2).
3. `2` minor GDD wording flags remain (`living-world-tick.md` Rule 7 / `AC-LW-13` vs `ADR-0014` S5; `travel-map.md:1846` `AC-TM-138` vs `ADR-0011` D4).
4. Tracked Milestone 0 Track 2 / Pre-Production runtime verification gates remain open in live code (`ADR-0003` D13a release-export `-- --rating-worker` dispatch, `ADR-0014` `WorldTicker` `~459 ms → <= 150 ms`, `ADR-0005`/`0010` desktop NVDA/Narrator + release-export tooltip demo + Telex/Unikey IME checks).

### Blocking Issues (must resolve before PASS)
None — verdict is `CONCERNS` (not `FAIL`).

### Required ADRs (Advisory / Future Milestones)
1. **Milestone 3 (`Alpha`):** `/architecture-decision the-way-94-way-graph-loader` (`TR-dao-001` — `#39` The Way, 94 Ways × ~150 nodes `dao.json` loader, UI, and save schema).
2. **Optional / Advisory (if map build or routing changes):** `/architecture-decision fixed-world-continent-map-pipeline` (`TR-travel-001` remainder — index-image → `.bin`/qi build tool and `TravelGrid` `<= 50 ms` routing).

---

### Pre-Gate Checklist (Phase 9 — Ahead of `Technical Setup → Pre-Production`)
- ✅ `tests/unit/` and `tests/integration/` exist
- ❌ `.github/workflows/tests.yml` — missing (run `/test-setup` before Pre-Production gate)
- ✅ `design/accessibility-requirements.md` exists
- ✅ `design/ux/interaction-patterns.md` exists
- ❌ `docs/architecture/control-manifest.md` — missing (run `/create-control-manifest` next in Wave 3)

### Housekeeping Owed (Not Modified in This Run)
1. Fix `docs/architecture/architecture.md:23` (`D3D12` → `Vulkan` default on Windows per `modules/rendering.md`) and update TR counts (`30 → 34`).
2. Sync `docs/registry/architecture.yaml` (`last_updated: "2026-11-22"`, 19 entries covering `ADR-0001`–`0006` only) with stances and budgets from `ADR-0007`–`0014`.
3. Clean up stale `(Proposed)` parenthetical labels in `ADR-0007:32`, `ADR-0011:34, 363`, `ADR-0013:35`, and `ADR-0014:34`, plus `8,057 → 8,051` node-count wording in `ADR-0004` & `ADR-0014:34`, and add missing template sections to `ADR-0007` (`Risks`, `GDD Requirements Addressed`, `Performance Implications`, `Migration Plan`) and `ADR-0004` (`Performance Implications`).
4. Sync the 2 flagged GDD lines (`living-world-tick.md` Rule 7 / `AC-LW-13` and `travel-map.md:1846` `AC-TM-138`) in the next doc hygiene pass.
5. Append the Phase 8 session extract to `production/session-state/active.md` (left untouched per isolated delegation rules).
