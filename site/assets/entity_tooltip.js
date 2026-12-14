/**
 * Cultivation World Compendium — Shared Entity Hover Tooltip, Touch Bottom Sheet
 * & Deep-Link Runtime (`window.EntityTooltip`).
 *
 * ============================================================================
 * API CONTRACT (for all Compendium pages)
 * ============================================================================
 * Script load order:
 *   Include after `shell.js` (and before or after any `*.data.js` bundles;
 *   indexes are built lazily and missing bundles are loaded per entity type
 *   on demand when hovered or tapped):
 *     <script src="../assets/shell.js"></script>
 *     <script src="../assets/entity_tooltip.js"></script>
 *
 * Declarative DOM Trigger Attributes:
 *   Any element carrying both attributes activates the floating tooltip on
 *   hover (`pointerover`/`pointermove`) and keyboard focus (`focusin`), and
 *   opens the Touch Entity Bottom Sheet (`#siteEntitySheet`) on touch taps:
 *     data-entity-type="<type>"    // required — see Supported Types below
 *     data-entity-id="<id>"        // required — canonical record ID (or effect name)
 *     data-entity-sub="<extra>"    // optional — contextual subtitle / note pill
 *     data-entity-hint="<text>"    // optional — overrides default footer hint
 *     data-entity-link="1"         // optional — show "Click to view details ↗" footer on non-<a> triggers
 *     data-entity-direct="1"       // optional — bypass touch bottom sheet and perform direct click/navigation
 *
 *   Note: Do NOT put a native HTML `title="..."` on tooltip triggers, or the
 *   browser's plain tooltip will overlap `.entity-tooltip`. Use `aria-label` instead.
 *
 * Supported Entity Types (& aliases):
 *   "art"          Combat Art (CODEX_DATA.tabs.arts | CHARACTERS_DATA.lookups.arts)
 *   "item"         Named Artifact (CODEX_DATA.tabs.items.named)
 *   "base"         Artifact Base (CODEX_DATA.tabs.items.bases)
 *   "treasure"     World Treasure (CODEX_DATA.tabs.items.treasures)
 *   "set"          Item Set (CODEX_DATA.tabs.sets)
 *   "cong_phap"    Cultivation Technique (alias: "tech") (CODEX_DATA.tabs.cong_phap.templates)
 *   "diagram"      Combat Formation Diagram (alias: "formation") (CODEX_DATA.tabs.formations.diagrams)
 *   "talisman"     Talisman (CODEX_DATA.tabs.formations.talismans)
 *   "trait"        Trait (CODEX_DATA.tabs.traits.list | CHARACTERS_DATA.lookups.traits)
 *   "root"         Spiritual Root (CODEX_DATA.tabs.traits.elements + variants | CHARACTERS_DATA.lookups.elements)
 *   "perk"         Destiny Perk (CODEX_DATA.tabs.progression.perks)
 *   "mastery"      Cluster Mastery Group (CODEX_DATA.tabs.progression.masteries | DAO_DO_DATA.masteries.groups)
 *   "beast"        Spirit Beast / Family (CODEX_DATA.tabs.creatures.authored_beasts + beast_families | CHARACTERS_DATA)
 *   "insect"       Spirit Insect (CODEX_DATA.tabs.creatures.insects)
 *   "dao"          Đạo Way (DAO_DATA.ways | CHARACTERS_DATA.lookups.dao_ways)
 *   "effect"       Combat Effect (PLANNER_DATA.effects | DAO_DATA.effects | DAO_DO_DATA.effects)
 *   "glossary"     Hán-Việt Term (CODEX_DATA.tabs.glossary.terms)
 *   "char"         Character / Beast (alias: "character") (CHARACTERS_DATA.characters | HISTORY_DATA.people_lookup)
 *   "sect"         Sect (HISTORY_DATA.sects + fallen_sects | CHARACTERS_DATA.lookups.sects | PLACES_DATA.meta.sects)
 *   "place"        Place (PLACES_DATA.places | HISTORY_DATA.places_lookup)
 *
 * Public Helper API (`window.EntityTooltip`):
 *   EntityTooltip.url(type, id)
 *     -> Canonical deep-link URL string via `SiteShell`, or "" if none (e.g. abstract "effect").
 *
 *   EntityTooltip.attrs(type, id, extra?)
 *     -> Safe HTML attribute string: `data-entity-type="..." data-entity-id="..."`
 *        `extra` may be a string (sets `data-entity-sub`) or `{ sub?, hint?, link? }`.
 *
 *   EntityTooltip.linkHtml(type, id, labelHtml, opts?)
 *     -> Returns `<a class="entity-ref-link ..." href="..." data-entity-type="..." data-entity-id="...">...</a>`
 *        (or a focusable `<span>` when `url(type, id)` is empty).
 *        `opts`: {
 *          className?: string,   // extra class(es) appended to "entity-ref-link"
 *          href?: string,        // custom href override
 *          target?: string,      // e.g. "_blank" (auto-adds rel="noopener")
 *          arrow?: boolean,      // append subtle inline "↗" badge
 *          sub?: string,         // data-entity-sub
 *          hint?: string,        // data-entity-hint
 *          ariaLabel?: string    // accessible label (never emits native title="")
 *        }
 *
 *   EntityTooltip.infoBtnHtml(type, id, opts?)
 *     -> Compact inline `↗` icon link (`<a class="entity-info-btn ...">↗</a>`)
 *        designed to slot cleanly beside Planner pickers and compact rows.
 *        `opts`: { className?, target?, sub?, hint?, ariaLabel?, icon? }
 *
 *   EntityTooltip.canResolve(type, id)
 *     -> Boolean: whether `type` + `id` resolves to a record in currently loaded `window.*_DATA`.
 *
 *   EntityTooltip.renderHtml(type, id, opts?)
 *     -> Returns inner HTML string for the tooltip card (or "" if unresolved).
 *        `opts`: { sub?, hint?, showFooter? }
 *
 *   EntityTooltip.ensureBundleForType(type)
 *     -> Lazily loads the single `data/<bundle>.data.js` needed for `type` once
 *        (deduplicated Promise) and refreshes indexes.
 *
 *   EntityTooltip.openSheet(type, id, opts?)
 *     -> Programmatically opens the Touch Entity Bottom Sheet (`#siteEntitySheet`).
 *
 *   EntityTooltip.closeSheet()
 *     -> Closes the Touch Entity Bottom Sheet and unlocks body scroll.
 *
 *   EntityTooltip.refreshIndexes()
 *     -> Forces lazy index Maps to rebuild from current `window.*_DATA` globals.
 *
 *   EntityTooltip.hide()
 *     -> Immediately hides the floating tooltip and cancels pending hover timers.
 * ============================================================================
 */
(function (global) {
  "use strict";

  const HOVER_DELAY_MS = 110;
  const SWITCH_GRACE_MS = 140;
  const VIEWPORT_MARGIN = 12;
  const CURSOR_OFFSET = 16;

  /* ---- Canonical Type Normalization ---- */

  const TYPE_ALIASES = {
    art: "art",
    combat_art: "art",
    item: "item",
    artifact: "item",
    named_item: "item",
    base: "base",
    item_base: "base",
    treasure: "treasure",
    world_treasure: "treasure",
    set: "set",
    item_set: "set",
    cong_phap: "cong_phap",
    tech: "cong_phap",
    technique: "cong_phap",
    diagram: "diagram",
    formation: "diagram",
    talisman: "talisman",
    trait: "trait",
    root: "root",
    element: "root",
    spiritual_root: "root",
    perk: "perk",
    destiny_perk: "perk",
    mastery: "mastery",
    cluster_mastery: "mastery",
    beast: "beast",
    spirit_beast: "beast",
    insect: "insect",
    spirit_insect: "insect",
    dao: "dao",
    dao_way: "dao",
    way: "dao",
    facet: "dao",
    effect: "effect",
    glossary: "glossary",
    term: "glossary",
    char: "char",
    character: "char",
    person: "char",
    npc: "char",
    sect: "sect",
    place: "place",
    location: "place",
    dao_node: "dao_node",
    node: "dao_node",
    keystone: "dao_node",
    capability: "dao_node",
    tribulation: "tribulation",
    tribulation_boss: "tribulation",
    boss: "tribulation",
    recipe: "recipe",
    pill: "recipe",
    material: "material",
    herb: "material"
  };

  /* ---- Per-Type On-Demand Bundle Mapping ---- */

  const BUNDLES = {
    codex: { file: "data/codex.data.js", globalKey: "CODEX_DATA" },
    dao: { file: "data/dao.data.js", globalKey: "DAO_DATA" },
    places: { file: "data/places.data.js", globalKey: "PLACES_DATA" },
    history: { file: "data/history.data.js", globalKey: "HISTORY_DATA" },
    characters: { file: "data/characters.data.js", globalKey: "CHARACTERS_DATA" },
    dao_do: { file: "data/dao_do.data.js", globalKey: "DAO_DO_DATA" }
  };

  const TYPE_TO_BUNDLE = {
    art: "codex",
    item: "codex",
    base: "codex",
    treasure: "codex",
    set: "codex",
    cong_phap: "codex",
    diagram: "codex",
    talisman: "codex",
    trait: "codex",
    root: "codex",
    perk: "codex",
    mastery: "codex",
    beast: "codex",
    insect: "codex",
    glossary: "codex",
    tribulation: "codex",
    recipe: "codex",
    material: "codex",
    realm: "codex",
    dao: "dao",
    effect: "dao",
    place: "places",
    region: "places",
    project: "places",
    great_project: "places",
    sect: "history",
    event: "history",
    era: "history",
    history: "history",
    char: "characters",
    dao_node: "dao_do"
  };

  const _bundlePromises = new Map();

  function bundleKeyForType(type) {
    if (!type) return "";
    const raw = String(type).trim().toLowerCase();
    const nt = normType(raw);
    return TYPE_TO_BUNDLE[nt] || TYPE_TO_BUNDLE[raw] || "";
  }

  function isBundleLoaded(bundleKey) {
    const spec = BUNDLES[bundleKey];
    return Boolean(spec && global[spec.globalKey]);
  }

  function loadBundle(bundleKey) {
    const spec = BUNDLES[bundleKey];
    if (!spec) return Promise.resolve(false);
    if (global[spec.globalKey]) return Promise.resolve(true);
    if (_bundlePromises.has(bundleKey)) return _bundlePromises.get(bundleKey);
    if (typeof document === "undefined") return Promise.resolve(false);
    const target = document.head || document.body;
    if (!target) return Promise.resolve(false);

    const S = shell();
    const src = (S && typeof S.pageUrl === "function") ? S.pageUrl(spec.file) : spec.file;

    const removeScript = (el) => {
      if (!el) return;
      if (typeof el.setAttribute === "function") {
        el.setAttribute("data-et-load-state", "failed");
      }
      if (el.parentNode && typeof el.parentNode.removeChild === "function") {
        el.parentNode.removeChild(el);
      } else if (typeof el.remove === "function") {
        el.remove();
      }
    };

    let settled = false;
    const promise = new Promise((resolve) => {
      const finish = (ok, elToRemove) => {
        if (settled) return;
        settled = true;
        if (!ok && elToRemove) removeScript(elToRemove);
        _bundlePromises.delete(bundleKey);
        resolve(ok);
      };

      let existing = typeof document.querySelector === "function"
        ? document.querySelector(`script[src*="${spec.file}"]`)
        : null;
      if (
        existing &&
        typeof existing.getAttribute === "function" &&
        existing.getAttribute("data-et-load-state") === "failed"
      ) {
        removeScript(existing);
        existing = null;
      }
      if (existing) {
        if (global[spec.globalKey]) {
          refreshIndexes();
          finish(true, null);
          return;
        }
        existing.addEventListener("load", () => {
          refreshIndexes();
          finish(Boolean(global[spec.globalKey]), existing);
        }, { once: true });
        existing.addEventListener("error", () => {
          finish(false, existing);
        }, { once: true });
        return;
      }

      const script = document.createElement("script");
      script.src = src;
      script.async = true;
      script.onload = () => {
        refreshIndexes();
        finish(Boolean(global[spec.globalKey]), script);
      };
      script.onerror = () => {
        finish(false, script);
      };
      target.appendChild(script);
    });

    if (!settled) {
      _bundlePromises.set(bundleKey, promise);
    }
    return promise;
  }

  function ensureBundleForType(type) {
    const key = bundleKeyForType(type);
    if (!key) return Promise.resolve(false);
    return loadBundle(key);
  }

  function needsBundleLoad(type, id) {
    if (canResolve(type, id)) return false;
    const key = bundleKeyForType(type);
    return Boolean(key && !isBundleLoaded(key));
  }

  function extractRealm(realmField) {
    if (realmField == null || realmField === "") return null;
    if (Array.isArray(realmField)) {
      if (!realmField.length || realmField[0] == null) return null;
      return {
        idOrIdx: realmField[0],
        stage: realmField.length > 1 ? realmField[1] : null
      };
    }
    if (typeof realmField === "object") {
      const idOrIdx = realmField.index != null ? realmField.index : realmField.id;
      if (idOrIdx == null || idOrIdx === "") return null;
      return {
        idOrIdx,
        stage: realmField.stage != null ? realmField.stage : null
      };
    }
    return { idOrIdx: realmField, stage: null };
  }

  function normType(raw) {
    if (!raw) return "";
    const k = String(raw).trim().toLowerCase();
    return TYPE_ALIASES[k] || k;
  }

  /* ---- Element & Domain Label Tables ---- */

  const ELEMENT_ALIASES = {
    metal: "kim", kim: "kim",
    wood: "moc", moc: "moc",
    water: "thuy", thuy: "thuy",
    fire: "hoa", hoa: "hoa",
    earth: "tho", tho: "tho",
    wind: "phong", phong: "phong",
    blood: "huyet", huyet: "huyet",
    void: "hu_khong", hu_khong: "hu_khong",
    thunder: "loi", lightning: "loi", loi: "loi",
    dark: "am", darkness: "am", am: "am",
    chaos: "hon_don", primordial_chaos: "hon_don", hon_don: "hon_don",
    light: "quang", quang: "quang",
    ice: "bang", bang: "bang"
  };

  // Fallback stat labels (aligned with Codex / Planner / Dao catalogues)
  const STAT_LABELS = {
    accuracy_pct: ["Accuracy", "Chính Xác", "%"],
    alchemy_success: ["Alchemy Success", "Tỉ Lệ Luyện Đan", "%"],
    alchemy_yield: ["Alchemy Yield", "Sản Lượng Luyện Đan", ""],
    art_cost_health_pct: ["Art Health Cost", "Tiêu Hao Khí Huyết Chiêu", "%"],
    art_cost_pct: ["Art Qi Cost", "Tiêu Hao Linh Lực Chiêu", "%"],
    art_speed_pct: ["Art Cast Speed", "Tốc Độ Thi Triển", "%"],
    artifact_attack_pct: ["Artifact Attack", "Công Kích Pháp Bảo", "%"],
    artifact_defense_pct: ["Artifact Defense", "Phòng Ngự Pháp Bảo", "%"],
    artifact_power_pct: ["Artifact Power", "Uy Lực Pháp Bảo", "%"],
    artifact_slots: ["Artifact Slots", "Ô Pháp Bảo", ""],
    attack_pct: ["Attack Power", "Công Kích", "%"],
    basic_speed_pct: ["Basic Attack Speed", "Tốc Độ Đánh Thường", "%"],
    beast_slots: ["Spirit Beast Slots", "Ô Linh Thú", ""],
    block_rating: ["Block Rating", "Chỉ Số Đỡ Đòn", ""],
    body_shield_pct: ["Body Shield", "Hộ Thể Hộ Thuẫn", "%"],
    breakthrough_chance: ["Breakthrough Chance", "Tỉ Lệ Đột Phá", "%"],
    can_cot: ["Physique (Căn Cốt)", "Căn Cốt", ""],
    cast_ward_duration_pct: ["Ward Duration", "Thời Lượng Hộ Tráo", "%"],
    co_duyen_pct: ["Fortuity (Cơ Duyên)", "Cơ Duyên", "%"],
    companion_health_pct: ["Companion Vitality", "Khí Huyết Linh Sủng", "%"],
    companion_power_pct: ["Companion Power", "Chiến Lực Linh Sủng", "%"],
    companion_speed_pct: ["Companion Speed", "Tốc Độ Linh Sủng", "%"],
    convert_pct: ["Damage Conversion", "Chuyển Hóa Sát Thương", "%"],
    crit_chance_pct: ["Critical Chance", "Tỉ Lệ Bạo Kích", "%"],
    crit_damage_pct: ["Critical Damage", "Sát Thương Bạo Kích", "%"],
    cultivation_speed_pct: ["Cultivation Speed", "Tốc Độ Tu Luyện", "%"],
    cultivation_speed_per_element_pct: ["Cultivation Speed / Root", "Tốc Độ Tu Luyện / Hệ", "%"],
    curse_effect_pct: ["Curse Effect", "Hiệu Lực Nguyền Rủa", "%"],
    damage_more: ["More Damage", "Sát Thương Khuếch Đại", "%"],
    damage_pct: ["Damage", "Sát Thương", "%"],
    dan_doc_decay: ["Pill Toxicity Decay", "Tiêu Tán Đan Độc", ""],
    dan_doc_resist_pct: ["Pill Toxicity Resist", "Kháng Đan Độc", "%"],
    dao_tam: ["Dao Heart (Đạo Tâm)", "Đạo Tâm", ""],
    defense_pct: ["Defense", "Phòng Ngự", "%"],
    density_bonus: ["Spirit Qi Density", "Nồng Độ Linh Khí", "%"],
    element_affinity_pct: ["Elemental Affinity", "Thân Hòa Nguyên Tố", "%"],
    escape_pct: ["Escape Chance", "Tỉ Lệ Thoát Thân", "%"],
    evade_pct: ["Evasion", "Né Tránh", "%"],
    field_plots: ["Spirit Field Plots", "Ô Linh Điền", ""],
    formation_power_pct: ["Formation Power", "Uy Lực Trận Pháp", "%"],
    healing_pct: ["Healing Power", "Hồi Phục", "%"],
    healing_taken_pct: ["Healing Received", "Hồi Phục Nhận Vào", "%"],
    health_regen_inc_pct: ["Health Regen Inc.", "Tăng Hồi Khí Huyết", "%"],
    health_regen_pct: ["Health Regen / Pulse", "Hồi Khí Huyết Mỗi Nhịp", "%"],
    herb_growth_pct: ["Herb Growth Speed", "Tốc Độ Sinh Trưởng Thảo", "%"],
    khi_huyet_pct: ["Vitality (Khí Huyết)", "Khí Huyết", "%"],
    khi_van: ["Fortune (Khí Vận)", "Khí Vận", ""],
    leech_health_pct: ["Health Leech", "Hút Khí Huyết", "%"],
    leech_linh_luc_pct: ["Qi Leech", "Hút Linh Lực", "%"],
    lifespan_pct: ["Lifespan", "Thọ Nguyên", "%"],
    lifespan_years: ["Lifespan", "Thọ Nguyên", " yr"],
    linh_luc_on_crit_pct: ["Qi on Critical", "Hồi Linh Lực Khi Bạo Kích", "%"],
    linh_luc_on_hit_pct: ["Qi on Hit", "Hồi Linh Lực Khi Đánh Trúng", "%"],
    linh_luc_pct: ["Max Spiritual Power", "Linh Lực Tối Đa", "%"],
    linh_luc_regen_inc_pct: ["Qi Regen Inc.", "Tăng Hồi Linh Lực", "%"],
    linh_luc_regen_pct: ["Qi Regen / Pulse", "Hồi Linh Lực Mỗi Nhịp", "%"],
    mi_luc: ["Charisma (Mị Lực)", "Mị Lực", ""],
    mission_income_pct: ["Mission Income", "Thu Nhập Nhiệm Vụ", "%"],
    ngo_tinh: ["Comprehension (Ngộ Tính)", "Ngộ Tính", ""],
    pierce_pct: ["Defense Pierce", "Xuyên Giáp", "%"],
    pill_effect_pct: ["Pill Potency", "Dược Hiệu Đan Dược", "%"],
    qi_deviation_pct: ["Qi Deviation Risk", "Nguy Cơ Tẩu Hỏa", "%"],
    refine_grade_chance: ["Refine Grade Upgrade", "Tỉ Lệ Nâng Phẩm", "%"],
    refining_success: ["Refining Success", "Tỉ Lệ Luyện Khí", "%"],
    reserve_eff_pct: ["Reserve Efficiency", "Hiệu Suất Bảo Lưu Linh Lực", "%"],
    resist_pct: ["Resistance", "Kháng Tính", "%"],
    resist_pen_pct: ["Resistance Penetration", "Xuyên Kháng", "%"],
    safe_failure: ["Safe Breakthrough Failure", "Đột Phá Thất Bại An Toàn", "flag"],
    soul_res_pct: ["Soul Resistance", "Kháng Thần Hồn", "%"],
    stack_duration_pct: ["Stack Duration", "Thời Lượng Tầng", "%"],
    stack_effect_pct: ["Stack Effect", "Hiệu Lực Tầng", "%"],
    stack_grant: ["Extra Stacks Applied", "Tầng Hiệu Ứng Cộng Thêm", ""],
    status_duration_pct: ["Status Duration", "Thời Lượng Trạng Thái", "%"],
    status_resist_pct: ["Status Resistance", "Kháng Trạng Thái", "%"],
    stealth: ["Stealth", "Ẩn Thân", ""],
    swarm_control_pct: ["Swarm Control", "Khống Chế Trùng Đàn", "%"],
    talisman_keep_pct: ["Talisman Preservation", "Bảo Toàn Phù Lục", "%"],
    talisman_power_pct: ["Talisman Power", "Uy Lực Phù Lục", "%"],
    talisman_stock: ["Talisman Fight Stock", "Phù Dự Trữ Chiến Đấu", ""],
    tam_ma_resist_pct: ["Heart-Demon Resist", "Kháng Tâm Ma", "%"],
    taming_chance: ["Beast Taming Chance", "Tỉ Lệ Thuần Phục Linh Thú", "%"],
    than_hon: ["Soul (Thần Hồn)", "Thần Hồn", ""],
    than_thuc_pct: ["Divine Sense (Thần Thức)", "Thần Thức", "%"],
    timer_resist_pct: ["Seal/Timer Resist", "Kháng Trì Hoãn", "%"],
    travel_speed_pct: ["Travel Speed", "Tốc Độ Di Chuyển", "%"],
    ward_bill_pct: ["Foe Ward Drain Bill", "Tiêu Hao Hộ Thuẫn Địch", "%"],
    ward_efficiency_pct: ["Ward Efficiency", "Hiệu Suất Hộ Tráo", "%"],
    x_soul: ["Soul Damage Scaling", "Hệ Số Sát Thương Hồn", "%"]
  };

  // Stats where positive numbers are a cost/drawback and negative numbers are beneficial
  const INVERTED_STATS = new Set([
    "art_cost_pct",
    "art_cost_health_pct",
    "qi_deviation_pct"
  ]);

  const KIND_LABELS = {
    art: { en: "Combat Art", vi: "Chiêu Thức" },
    item: { en: "Named Artifact", vi: "Danh Bảo" },
    base: { en: "Artifact Base", vi: "Phôi Pháp Bảo" },
    treasure: { en: "World Treasure", vi: "Thiên Địa Kỳ Bảo" },
    set: { en: "Artifact Set", vi: "Bộ Trang Bị" },
    cong_phap: { en: "Công Pháp", vi: "Công Pháp" },
    diagram: { en: "Formation Diagram", vi: "Chiến Trận Đồ" },
    talisman: { en: "Talisman", vi: "Phù Lục" },
    trait: { en: "Trait", vi: "Đặc Tính" },
    root: { en: "Spiritual Root", vi: "Linh Căn" },
    perk: { en: "Destiny Perk", vi: "Thiên Mệnh" },
    mastery: { en: "Cluster Mastery", vi: "Tinh Thông Cụm" },
    beast: { en: "Spirit Beast", vi: "Linh Thú" },
    insect: { en: "Spirit Insect", vi: "Linh Trùng" },
    dao: { en: "Đạo Way", vi: "Đại Đạo" },
    effect: { en: "Combat Effect", vi: "Hiệu Ứng" },
    glossary: { en: "Hán-Việt Term", vi: "Thuật Ngữ" },
    char: { en: "Character", vi: "Nhân Vật" },
    sect: { en: "Sect", vi: "Tông Môn" },
    place: { en: "Place", vi: "Địa Danh" },
    tribulation: { en: "Tribulation Boss", vi: "Thiên Kiếp" },
    recipe: { en: "Alchemy Pill", vi: "Đan Dược" },
    material: { en: "Refining Material", vi: "Vật Liệu" }
  };

  const ART_ROLE_LABELS = {
    attack: { en: "Attack", vi: "Công Kích" },
    ward: { en: "Ward / Shield", vi: "Hộ Tráo" },
    heal: { en: "Healing", vi: "Trị Liệu" },
    stance: { en: "Stance", vi: "Thế / Trạng Thái" },
    curse: { en: "Curse", vi: "Nguyền Rủa" },
    utility: { en: "Utility", vi: "Hỗ Trợ" }
  };

  const ITEM_ROLE_LABELS = {
    weapon: { en: "Weapon", vi: "Binh Khí" },
    body_gear: { en: "Body Armour", vi: "Hộ Giáp" },
    armour: { en: "Body Armour", vi: "Hộ Giáp" },
    ring: { en: "Ring", vi: "Giới Chỉ" },
    necklace: { en: "Amulet / Pendant", vi: "Hộ Phù / Bội" },
    utility: { en: "Utility", vi: "Phụ Trợ" },
    focus: { en: "Focus / Vessel", vi: "Pháp Khí" }
  };

  const ITEM_GRADE_LABELS = [
    { en: "Mortal Grade", vi: "Phàm phẩm" },
    { en: "Low Grade", vi: "Hạ phẩm" },
    { en: "Mid Grade", vi: "Trung phẩm" },
    { en: "High Grade", vi: "Thượng phẩm" },
    { en: "Top Grade", vi: "Cực phẩm" }
  ];

  const CP_TIER_LABELS = [
    { en: "Yellow Tier", vi: "Hoàng giai" },
    { en: "Profound Tier", vi: "Huyền giai" },
    { en: "Earth Tier", vi: "Địa giai" },
    { en: "Heaven Tier", vi: "Thiên giai" }
  ];

  const TECH_KIND_LABELS = {
    main: { en: "Main Canon", vi: "Chủ Tu" },
    secret: { en: "Secret Art", vi: "Bí Thuật" },
    body: { en: "Body Tempering", vi: "Luyện Thể" }
  };

  const TALISMAN_CAT_LABELS = {
    slotted_combat: { en: "Slotted Combat", vi: "Chiến Đấu" },
    fight_prep: { en: "Pre-Battle Prep", vi: "Chuẩn Bị" },
    world_utility: { en: "World Utility", vi: "Hành Tẩu" },
    breakthrough: { en: "Breakthrough", vi: "Đột Phá" }
  };

  const SECT_ALIGN_LABELS = {
    chinh: { en: "Righteous (Chính)", vi: "Chính Đạo" },
    ta: { en: "Unorthodox (Tà)", vi: "Tà Đạo" },
    ma: { en: "Demonic (Ma)", vi: "Ma Đạo" },
    trung: { en: "Neutral (Trung)", vi: "Trung Lập" },
    fallen: { en: "Fallen", vi: "Đã Diệt Vong" }
  };

  const SECT_KIND_LABELS = {
    great: { en: "Great Sect", vi: "Đại Tông" },
    minor: { en: "Minor Sect", vi: "Tiểu Tông" },
    fallen: { en: "Fallen Sect", vi: "Cố Tông" },
    clan: { en: "Clan", vi: "Thế Gia" }
  };

  const TRAIT_CAT_CSS = {
    callings: "calling",
    calling: "calling",
    fate: "fate_given",
    fate_given: "fate_given",
    talent: "talent",
    personality: "personality",
    path: "path",
    lifestyle: "lifestyle",
    upbringing: "upbringing",
    gained: "gained",
    health: "health",
    coping: "coping"
  };

  const TRAIT_CAT_FALLBACK = {
    callings: { en: "Calling", vi: "Chức Nghiệp" },
    calling: { en: "Calling", vi: "Chức Nghiệp" },
    fate: { en: "Fate-Given", vi: "Thiên Định" },
    fate_given: { en: "Fate-Given", vi: "Thiên Định" },
    talent: { en: "Talent", vi: "Tư Chất" },
    personality: { en: "Personality", vi: "Tính Cách" },
    path: { en: "Path", vi: "Đạo Tâm" },
    lifestyle: { en: "Lifestyle", vi: "Lối Sống" },
    upbringing: { en: "Upbringing", vi: "Xuất Thân" },
    gained: { en: "Gained", vi: "Hậu Thiên" },
    health: { en: "Health", vi: "Thể Trạng" },
    coping: { en: "Coping", vi: "Tâm Cảnh" }
  };

  /* ---- Shell Bridge Helpers ---- */

  function shell() {
    return global.SiteShell || null;
  }

  function lang() {
    const S = shell();
    return S && typeof S.lang === "function" ? S.lang() : "en";
  }

  function t(en, vi) {
    const S = shell();
    if (S && typeof S.t === "function") return S.t(en, vi);
    return lang() === "vi"
      ? (vi != null && vi !== "" ? String(vi) : String(en == null ? "" : en))
      : (en != null && en !== "" ? String(en) : String(vi == null ? "" : vi));
  }

  function pick(obj, key) {
    if (obj == null) return "";
    const S = shell();
    if (S && typeof S.pick === "function") return S.pick(obj, key);
    if (typeof obj === "string" || typeof obj === "number") return String(obj);
    if (key == null) return t(obj.en, obj.vi);
    return obj[key] == null ? "" : String(obj[key]);
  }

  function esc(str) {
    const S = shell();
    if (S && typeof S.esc === "function") return S.esc(str);
    return String(str == null ? "" : str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function capFirst(str) {
    const S = shell();
    if (S && typeof S.capFirst === "function") return S.capFirst(str);
    const s = String(str == null ? "" : str);
    return s ? s.charAt(0).toUpperCase() + s.slice(1) : "";
  }

  function fmtNum(n) {
    const S = shell();
    if (S && typeof S.fmtNum === "function") return S.fmtNum(n);
    if (n == null || Number.isNaN(Number(n))) return "—";
    return String(n);
  }

  function fmtPower(n) {
    const S = shell();
    if (S && typeof S.fmtPower === "function") return S.fmtPower(n);
    return fmtNum(n);
  }

  function mediaUrl(rel) {
    if (!rel) return "";
    const S = shell();
    if (S && typeof S.mediaUrl === "function") return S.mediaUrl(rel);
    return String(rel);
  }

  function normEl(raw) {
    if (!raw) return "";
    const k = String(raw).trim().toLowerCase();
    return ELEMENT_ALIASES[k] || k;
  }

  function elMeta(raw) {
    const id = normEl(raw);
    const S = shell();
    if (S && S.ELEMENT_META && S.ELEMENT_META[id]) return S.ELEMENT_META[id];
    return null;
  }

  function elPillHtml(raw) {
    const id = normEl(raw);
    if (!id) return "";
    const m = elMeta(id);
    if (!m) return `<span class="badge">${esc(capFirst(id))}</span>`;
    const lbl = lang() === "vi" ? m.vi : m.en;
    return `<span class="el-pill el-${esc(id)}">${esc(m.han)} ${esc(lbl)}</span>`;
  }

  function realmBadgeHtml(realmIdOrIdx, stageIdx) {
    const S = shell();
    if (realmIdOrIdx == null || realmIdOrIdx === "") return "";
    let idx = null;
    if (typeof realmIdOrIdx === "number") {
      idx = realmIdOrIdx;
    } else if (S && Array.isArray(S.REALM_META)) {
      const found = S.REALM_META.find(r => r.id === realmIdOrIdx || String(r.index) === String(realmIdOrIdx));
      if (found) idx = found.index;
    }
    const rName = S && typeof S.realmName === "function" ? S.realmName(realmIdOrIdx) : String(realmIdOrIdx);
    const sName = (stageIdx != null && S && typeof S.realmStageName === "function")
      ? S.realmStageName(realmIdOrIdx, stageIdx)
      : "";
    const full = sName ? `${rName} · ${sName}` : rName;
    const cls = (idx != null && idx >= 0 && idx <= 4) ? `badge realm-${idx}` : "badge";
    return `<span class="${cls}">${esc(full)}</span>`;
  }

  function truncate(str, maxLen) {
    const s = String(str == null ? "" : str).replace(/\s+/g, " ").trim();
    if (!s) return "";
    if (!maxLen || s.length <= maxLen) return s;
    const cut = s.slice(0, maxLen - 1);
    const sp = cut.lastIndexOf(" ");
    return (sp > maxLen * 0.6 ? cut.slice(0, sp) : cut).replace(/[,;:\s]+$/, "") + "…";
  }

  function stripWikiLinks(str) {
    return String(str == null ? "" : str)
      .replace(/\[\[[^\]|]+\|([^\]]+)\]\]/g, "$1")
      .replace(/\[\[([^\]]+)\]\]/g, "$1");
  }

  function cleanIdLabel(id) {
    return String(id == null ? "" : id)
      .replace(/[_-]+/g, " ")
      .replace(/\b\w/g, c => c.toUpperCase());
  }

  function resolvePairName(nameField, viFallback) {
    if (nameField == null) return { primary: "", secondary: "" };
    if (typeof nameField === "object") {
      const en = nameField.en || "";
      const vi = nameField.vi || "";
      const primary = lang() === "vi" ? (vi || en) : (en || vi);
      const other = lang() === "vi" ? en : vi;
      const secondary = (other && other !== primary) ? other : "";
      return { primary, secondary };
    }
    const enStr = String(nameField);
    const viStr = viFallback ? String(viFallback) : "";
    if (viStr && viStr !== enStr) {
      return lang() === "vi"
        ? { primary: viStr, secondary: enStr }
        : { primary: enStr, secondary: viStr };
    }
    return { primary: enStr, secondary: "" };
  }

  /* ---- Lazy Data Indexing ---- */

  let _idx = null;
  let _idxStamp = null;

  function currentBundleRefs() {
    return [
      global.CODEX_DATA || null,
      global.DAO_DATA || null,
      global.DAO_DO_DATA || null,
      global.CHARACTERS_DATA || null,
      global.HISTORY_DATA || null,
      global.PLACES_DATA || null,
      global.PLANNER_DATA || null
    ];
  }

  function stampMatches(a, b) {
    if (!a || !b || a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) {
      if (a[i] !== b[i]) return false;
    }
    return true;
  }

  function buildIndexes() {
    const refs = currentBundleRefs();
    const [CODEX, DAO, DAO_DO, CHARS, HIST, PLACES, PLANNER] = refs;

    const idx = {
      arts: new Map(),
      items: new Map(),
      bases: new Map(),
      treasures: new Map(),
      sets: new Map(),
      cong_phap: new Map(),
      techEffectsByTech: new Map(),
      diagrams: new Map(),
      talismans: new Map(),
      traits: new Map(),
      traitCats: new Map(),
      roots: new Map(),
      perks: new Map(),
      masteries: new Map(),
      beasts: new Map(),
      insects: new Map(),
      daos: new Map(),
      effects: new Map(),
      effectsLower: new Map(),
      glossary: new Map(),
      glossaryTiers: new Map(),
      chars: new Map(),
      sects: new Map(),
      places: new Map(),
      regions: new Map(),
      placeKinds: new Map(),
      tribulationBosses: new Map(),
      tribulationSteps: new Map(),
      recipes: new Map(),
      materials: new Map(),
      tagLabels: (CODEX && CODEX.tag_labels) || {},
      statLabelsPlanner: (PLANNER && PLANNER.stat_labels) || {},
      statLabelsDao: (DAO && DAO.stats) || (DAO_DO && DAO_DO.stats) || {},
      scopeLabels: (DAO && DAO.scopes) || (DAO_DO && DAO_DO.scopes) || {}
    };

    // 1. CODEX_DATA
    const tabs = CODEX && CODEX.tabs;
    if (tabs) {
      if (Array.isArray(tabs.arts)) {
        for (const a of tabs.arts) if (a && a.id != null) idx.arts.set(String(a.id), a);
      }
      if (tabs.items) {
        if (Array.isArray(tabs.items.named)) {
          for (const it of tabs.items.named) if (it && it.id != null) idx.items.set(String(it.id), it);
        }
        if (Array.isArray(tabs.items.bases)) {
          for (const b of tabs.items.bases) if (b && b.id != null) idx.bases.set(String(b.id), b);
        }
        if (Array.isArray(tabs.items.treasures)) {
          for (const tr of tabs.items.treasures) if (tr && tr.id != null) idx.treasures.set(String(tr.id), tr);
        }
      }
      if (Array.isArray(tabs.sets)) {
        for (const s of tabs.sets) if (s && s.id != null) idx.sets.set(String(s.id), s);
      }
      if (tabs.cong_phap) {
        if (Array.isArray(tabs.cong_phap.templates)) {
          for (const c of tabs.cong_phap.templates) if (c && c.id != null) idx.cong_phap.set(String(c.id), c);
        }
        if (Array.isArray(tabs.cong_phap.tech_effects)) {
          for (const te of tabs.cong_phap.tech_effects) {
            if (!te || !te.tech_id) continue;
            const k = String(te.tech_id);
            if (!idx.techEffectsByTech.has(k)) idx.techEffectsByTech.set(k, []);
            idx.techEffectsByTech.get(k).push(te);
          }
        }
      }
      if (tabs.formations) {
        if (Array.isArray(tabs.formations.diagrams)) {
          for (const d of tabs.formations.diagrams) if (d && d.id != null) idx.diagrams.set(String(d.id), d);
        }
        if (Array.isArray(tabs.formations.talismans)) {
          for (const tl of tabs.formations.talismans) if (tl && tl.id != null) idx.talismans.set(String(tl.id), tl);
        }
      }
      if (tabs.traits) {
        if (Array.isArray(tabs.traits.categories)) {
          for (const tc of tabs.traits.categories) if (tc && tc.id != null) idx.traitCats.set(String(tc.id), tc);
        }
        if (Array.isArray(tabs.traits.list)) {
          for (const tr of tabs.traits.list) if (tr && tr.id != null) idx.traits.set(String(tr.id), tr);
        }
        if (Array.isArray(tabs.traits.elements)) {
          for (const el of tabs.traits.elements) {
            if (el && el.id != null) idx.roots.set(String(el.id), Object.assign({ _rootKind: "base" }, el));
          }
        }
        if (Array.isArray(tabs.traits.variants)) {
          for (const v of tabs.traits.variants) {
            if (v && v.id != null) idx.roots.set(String(v.id), Object.assign({ _rootKind: "variant" }, v));
          }
        }
      }
      if (tabs.progression) {
        if (Array.isArray(tabs.progression.perks)) {
          for (const p of tabs.progression.perks) if (p && p.id != null) idx.perks.set(String(p.id), p);
        }
        if (Array.isArray(tabs.progression.masteries)) {
          for (const m of tabs.progression.masteries) {
            if (m && m.id != null) idx.masteries.set(String(m.id), Object.assign({}, m));
          }
        }
      }
      if (tabs.creatures) {
        if (Array.isArray(tabs.creatures.authored_beasts)) {
          for (const b of tabs.creatures.authored_beasts) {
            if (b && b.id != null) idx.beasts.set(String(b.id), Object.assign({ _beastKind: "authored" }, b));
          }
        }
        if (Array.isArray(tabs.creatures.beast_families)) {
          for (const bf of tabs.creatures.beast_families) {
            if (bf && bf.id != null && !idx.beasts.has(String(bf.id))) {
              idx.beasts.set(String(bf.id), Object.assign({ _beastKind: "family" }, bf));
            }
          }
        }
        if (Array.isArray(tabs.creatures.insects)) {
          for (const ins of tabs.creatures.insects) {
            if (ins && ins.id != null) idx.insects.set(String(ins.id), ins);
          }
        }
      }
      if (tabs.glossary) {
        if (Array.isArray(tabs.glossary.tiers)) {
          for (const gt of tabs.glossary.tiers) if (gt && gt.id != null) idx.glossaryTiers.set(String(gt.id), gt);
        }
        if (Array.isArray(tabs.glossary.terms)) {
          for (const g of tabs.glossary.terms) if (g && g.id != null) idx.glossary.set(String(g.id), g);
        }
      }
      if (tabs.alchemy) {
        if (Array.isArray(tabs.alchemy.recipes)) {
          for (const rc of tabs.alchemy.recipes) if (rc && rc.id != null) idx.recipes.set(String(rc.id), rc);
        }
        if (Array.isArray(tabs.alchemy.materials)) {
          for (const mt of tabs.alchemy.materials) if (mt && mt.id != null) idx.materials.set(String(mt.id), mt);
        }
      }
      if (tabs.tribulation) {
        if (Array.isArray(tabs.tribulation.steps)) {
          for (const st of tabs.tribulation.steps) if (st && st.id != null) idx.tribulationSteps.set(String(st.id), st);
        }
        if (Array.isArray(tabs.tribulation.bosses)) {
          for (const b of tabs.tribulation.bosses) if (b && b.id != null) idx.tribulationBosses.set(String(b.id), b);
        }
      }
    }

    // 2. DAO_DATA
    if (DAO) {
      if (Array.isArray(DAO.ways)) {
        for (const w of DAO.ways) if (w && w.id != null) idx.daos.set(String(w.id), w);
      }
      if (Array.isArray(DAO.effects)) {
        for (const row of DAO.effects) {
          if (!Array.isArray(row) || !row[0]) continue;
          const key = String(row[0]);
          const nameObj = typeof row[1] === "object" ? row[1] : { en: String(row[1] || key), vi: String(row[1] || key) };
          const ruleObj = typeof row[2] === "object" ? row[2] : { en: String(row[2] || ""), vi: String(row[2] || "") };
          const rec = { id: key, name: nameObj, rule: ruleObj };
          idx.effects.set(key, rec);
          idx.effectsLower.set(key.toLowerCase(), rec);
        }
      }
    }

    // 3. DAO_DO_DATA
    if (DAO_DO) {
      if (DAO_DO.masteries && Array.isArray(DAO_DO.masteries.groups)) {
        for (const g of DAO_DO.masteries.groups) {
          if (!g || g.id == null) continue;
          const k = String(g.id);
          const existing = idx.masteries.get(k);
          if (existing) {
            if (!existing.desc && (g.desc_en || g.desc_vi)) {
              existing.desc = { en: g.desc_en || "", vi: g.desc_vi || "" };
            }
            if (!existing.accent && g.color) existing.accent = g.color;
          } else {
            idx.masteries.set(k, {
              id: g.id,
              name: { en: g.en || g.id, vi: g.vi || g.en || g.id },
              desc: { en: g.desc_en || "", vi: g.desc_vi || "" },
              accent: g.color || "",
              options: (g.options || []).map(o => ({
                id: o.id,
                name: { en: o.en || o.id, vi: o.vi || o.en || o.id },
                desc: { en: o.desc_en || "", vi: o.desc_vi || "" }
              }))
            });
          }
        }
      }
      if (Array.isArray(DAO_DO.effects)) {
        for (const ef of DAO_DO.effects) {
          if (!ef) continue;
          const key = String(ef.k || ef.id || ef.en || "");
          if (!key) continue;
          const prev = idx.effects.get(key) || idx.effectsLower.get(key.toLowerCase());
          const rec = {
            id: key,
            name: {
              en: ef.en || (prev && prev.name && prev.name.en) || key,
              vi: ef.vi || (prev && prev.name && prev.name.vi) || ef.en || key
            },
            rule: {
              en: ef.rule || (prev && prev.rule && prev.rule.en) || "",
              vi: (prev && prev.rule && prev.rule.vi) || ef.rule_vi || ef.rule || ""
            }
          };
          idx.effects.set(key, rec);
          idx.effectsLower.set(key.toLowerCase(), rec);
        }
      }
    }

    // 4. PLANNER_DATA
    if (PLANNER && PLANNER.effects && typeof PLANNER.effects === "object") {
      for (const [key, val] of Object.entries(PLANNER.effects)) {
        if (!val) continue;
        const prev = idx.effects.get(key) || idx.effectsLower.get(key.toLowerCase());
        const ruleEn = typeof val === "string" ? val : (val.rule || val.en || "");
        const ruleVi = (typeof val === "object" && (val.rule_vi || val.vi)) || (prev && prev.rule && prev.rule.vi) || "";
        const rec = {
          id: key,
          name: (prev && prev.name) || { en: key, vi: key },
          rule: {
            en: ruleEn || (prev && prev.rule && prev.rule.en) || "",
            vi: ruleVi || ruleEn || ""
          },
          conditional: Boolean(val.conditional)
        };
        idx.effects.set(key, rec);
        idx.effectsLower.set(key.toLowerCase(), rec);
      }
    }

    // 5. CHARACTERS_DATA
    if (CHARS) {
      if (Array.isArray(CHARS.characters)) {
        for (const ch of CHARS.characters) {
          if (!ch || ch.id == null) continue;
          const k = String(ch.id);
          idx.chars.set(k, ch);
          if (ch.kind === "beast" && !idx.beasts.has(k)) {
            const rm = extractRealm(ch.realm);
            const portraitPath = typeof ch.portrait === "string"
              ? ch.portrait
              : (ch.portrait && ch.portrait.path ? ch.portrait.path : "");
            const ownerObj = (ch.owner && typeof ch.owner === "object") ? ch.owner : null;
            idx.beasts.set(k, {
              _beastKind: "char_beast",
              id: ch.id,
              name: ch.name,
              han: ch.name_han || "",
              gloss: ch.gloss || "",
              species: ch.species || "",
              realm: rm ? rm.idOrIdx : "",
              stage: rm ? rm.stage : null,
              alive: ch.alive !== false,
              owner_id: ownerObj ? ownerObj.id : (typeof ch.owner === "string" ? ch.owner : ""),
              owner_name: ownerObj ? ownerObj.name : "",
              portrait: portraitPath,
              power: ch.rating ? ch.rating.power : null,
              appearance: ch.role || ""
            });
          }
        }
      }
      const lk = CHARS.lookups;
      if (lk) {
        if (lk.arts) {
          for (const [k, a] of Object.entries(lk.arts)) {
            if (!idx.arts.has(k)) idx.arts.set(k, a);
          }
        }
        if (lk.traits) {
          if (Array.isArray(lk.traits)) {
            for (const tr of lk.traits) {
              if (tr && tr.id != null && !idx.traits.has(String(tr.id))) idx.traits.set(String(tr.id), tr);
            }
          } else {
            for (const [k, tr] of Object.entries(lk.traits)) {
              if (!idx.traits.has(k)) idx.traits.set(k, tr);
            }
          }
        }
        if (lk.dao_ways) {
          for (const [k, w] of Object.entries(lk.dao_ways)) {
            if (!idx.daos.has(k)) idx.daos.set(k, w);
          }
        }
        if (lk.sects) {
          for (const [k, s] of Object.entries(lk.sects)) {
            if (!idx.sects.has(k)) idx.sects.set(k, s);
          }
        }
        if (lk.elements) {
          for (const [k, el] of Object.entries(lk.elements)) {
            if (!idx.roots.has(k)) {
              idx.roots.set(k, {
                _rootKind: el.variant ? "variant" : "base",
                id: el.id || k,
                name: { en: el.name_en || k, vi: el.name_vi || el.name_en || k },
                desc: { en: el.desc_en || "", vi: el.desc_vi || "" }
              });
            }
          }
        }
      }
    }

    // 6. HISTORY_DATA
    if (HIST) {
      if (Array.isArray(HIST.sects)) {
        for (const s of HIST.sects) if (s && s.id != null) idx.sects.set(String(s.id), s);
      }
      if (Array.isArray(HIST.fallen_sects)) {
        for (const s of HIST.fallen_sects) if (s && s.id != null) idx.sects.set(String(s.id), Object.assign({ fallen: true }, s));
      }
      if (Array.isArray(HIST.regions)) {
        for (const r of HIST.regions) if (r && r.id != null) idx.regions.set(String(r.id), r);
      }
      if (HIST.people_lookup) {
        for (const [k, p] of Object.entries(HIST.people_lookup)) {
          if (!idx.chars.has(k)) idx.chars.set(k, Object.assign({ _compact: true, id: k }, p));
        }
      }
      if (HIST.places_lookup) {
        for (const [k, p] of Object.entries(HIST.places_lookup)) {
          if (!idx.places.has(k)) idx.places.set(k, Object.assign({ _compact: true, id: k }, p));
        }
      }
    }

    // 7. PLACES_DATA
    if (PLACES) {
      if (Array.isArray(PLACES.places)) {
        for (const p of PLACES.places) if (p && p.id != null) idx.places.set(String(p.id), p);
      }
      if (Array.isArray(PLACES.regions)) {
        for (const r of PLACES.regions) if (r && r.id != null) idx.regions.set(String(r.id), r);
      }
      if (PLACES.meta) {
        if (Array.isArray(PLACES.meta.kinds)) {
          for (const kd of PLACES.meta.kinds) if (kd && kd.id != null) idx.placeKinds.set(String(kd.id), kd);
        }
        if (PLACES.meta.sects && typeof PLACES.meta.sects === "object") {
          for (const [k, s] of Object.entries(PLACES.meta.sects)) {
            if (!idx.sects.has(k)) {
              idx.sects.set(k, Object.assign({ id: s.key || k }, s));
            } else {
              const cur = idx.sects.get(k);
              if (!cur.color && s.color) cur.color = s.color;
              if ((!cur.leans || !cur.leans.length) && s.leans) cur.leans = s.leans;
            }
          }
        }
      }
    }

    // 8. SiteShell.ELEMENT_META fallback for roots
    const S = shell();
    if (S && S.ELEMENT_META) {
      for (const [k, em] of Object.entries(S.ELEMENT_META)) {
        if (!idx.roots.has(k)) {
          idx.roots.set(k, {
            _rootKind: em.isVariant ? "variant" : "base",
            id: em.id,
            name: { en: em.en, vi: em.vi },
            han: em.han
          });
        }
      }
    }

    _idx = idx;
    _idxStamp = refs;
    return idx;
  }

  function getIndexes() {
    const refs = currentBundleRefs();
    if (_idx && stampMatches(_idxStamp, refs)) return _idx;
    return buildIndexes();
  }

  function refreshIndexes() {
    return buildIndexes();
  }

  /* ---- Stat & Scope Formatters ---- */

  function statInfo(idx, statKey) {
    const k = String(statKey || "");
    const pl = idx.statLabelsPlanner[k];
    if (pl && pl.name) {
      const unit = pl.unit === "pct" ? "%" : (pl.unit === "flag" ? "flag" : "");
      return { en: pl.name.en || k, vi: pl.name.vi || pl.name.en || k, unit };
    }
    const dl = idx.statLabelsDao[k];
    if (dl && dl.n) {
      const unit = dl.u === "pct" ? "%" : (dl.u === "flag" ? "flag" : "");
      return { en: dl.n.en || k, vi: dl.n.vi || dl.n.en || k, unit };
    }
    const fb = STAT_LABELS[k];
    if (fb) return { en: fb[0], vi: fb[1], unit: fb[2] };
    const unit = /_pct$/.test(k) ? "%" : "";
    const label = cleanIdLabel(k.replace(/_pct$/, ""));
    return { en: label, vi: label, unit };
  }

  function formatScope(idx, scopeArr) {
    if (!Array.isArray(scopeArr) || !scopeArr.length) return "";
    const parts = scopeArr.map(sc => {
      const el = elMeta(sc);
      if (el) return lang() === "vi" ? el.vi : el.en;
      const scObj = idx.scopeLabels[sc];
      if (scObj) return pick(scObj);
      const tg = idx.tagLabels[sc];
      if (tg) return pick(tg);
      return cleanIdLabel(sc);
    });
    return parts.join(" · ");
  }

  function formatMod(idx, mod) {
    if (!mod) return null;
    const key = mod.stat || mod.key || "";
    if (!key) return null;
    const info = statInfo(idx, key);
    const label = t(info.en, info.vi);
    const scopeTxt = formatScope(idx, mod.scope);

    if (mod.per_purity != null) {
      const val = Number(mod.per_purity);
      const sign = val >= 0 ? "+" : "";
      const suffix = info.unit === "%" ? "%" : "";
      const txt = `${sign}${val}${suffix} ${label} ${t("/ purity", "/ thuần độ")}`;
      return { text: txt, cls: val >= 0 ? "et-pos" : "et-neg" };
    }

    const rawVal = mod.value;
    if (info.unit === "flag" || rawVal === true) {
      return { text: label, cls: "et-pos" };
    }
    const num = Number(rawVal);
    if (Number.isNaN(num)) {
      return { text: `${label}: ${String(rawVal == null ? "" : rawVal)}`, cls: "et-neutral" };
    }
    const sign = num > 0 ? "+" : "";
    const valStr = Number.isInteger(num) ? String(num) : String(Number(num.toFixed(2)));
    const suffix = info.unit || "";
    const isGood = INVERTED_STATS.has(key) ? (num < 0) : (num >= 0);
    const cls = num === 0 ? "et-neutral" : (isGood ? "et-pos" : "et-neg");
    const scoped = scopeTxt ? ` (${scopeTxt})` : "";
    return { text: `${sign}${valStr}${suffix} ${label}${scoped}`, cls };
  }

  function renderStatRows(rows, maxRows) {
    const clean = (rows || []).filter(Boolean);
    if (!clean.length) return "";
    const cap = maxRows || 6;
    const shown = clean.slice(0, cap);
    const more = clean.length - shown.length;
    let html = `<div class="et-stats">`;
    for (const r of shown) {
      html += `<div class="et-stat-row ${esc(r.cls || "et-neutral")}">${esc(r.text)}</div>`;
    }
    if (more > 0) {
      html += `<div class="et-more">+${more} ${esc(t("more stats", "chỉ số khác"))}</div>`;
    }
    html += `</div>`;
    return html;
  }

  function resolveEffectObj(idx, ef) {
    if (!ef) return null;
    if (typeof ef === "string") {
      const hit = idx.effects.get(ef) || idx.effectsLower.get(ef.toLowerCase());
      if (hit) {
        return {
          name: pick(hit.name) || hit.id,
          rule: pick(hit.rule) || ""
        };
      }
      return { name: "", rule: ef };
    }
    const rawName = ef.name ? pick(ef.name) : "";
    let ruleTxt = ef.rule ? pick(ef.rule) : "";
    // Try enriching with bilingual translation from DAO_DATA.effects if current lang is VI
    if (lang() === "vi" && rawName) {
      const enKey = typeof ef.name === "object" ? (ef.name.en || rawName) : rawName;
      const hit = idx.effects.get(enKey) || idx.effectsLower.get(enKey.toLowerCase());
      if (hit && hit.rule && hit.rule.vi) ruleTxt = hit.rule.vi;
    }
    return { name: rawName, rule: ruleTxt };
  }

  function renderEffectBlocks(blocks, maxBlocks, maxChars) {
    const clean = (blocks || []).filter(b => b && (b.name || b.rule));
    if (!clean.length) return "";
    const cap = maxBlocks || 2;
    const shown = clean.slice(0, cap);
    const more = clean.length - shown.length;
    let html = `<div class="et-effects">`;
    for (const b of shown) {
      html += `<div class="et-fx-block">`;
      if (b.name) html += `<div class="et-fx-name">${esc(b.name)}</div>`;
      if (b.rule) html += `<div class="et-fx">${esc(truncate(b.rule, maxChars || 200))}</div>`;
      html += `</div>`;
    }
    if (more > 0) {
      html += `<div class="et-more">+${more} ${esc(t("more effects", "hiệu ứng khác"))}</div>`;
    }
    html += `</div>`;
    return html;
  }

  function renderIconHtml(relPath, glyph, opts) {
    const o = opts || {};
    const cls = o.className ? `et-icon ${o.className}` : "et-icon";
    if (relPath) {
      const src = mediaUrl(relPath);
      return `<div class="${cls}"><img src="${esc(src)}" alt="" decoding="async"></div>`;
    }
    if (o.swatchColor) {
      return `<div class="${cls} et-icon-swatch" style="--et-accent:${esc(o.swatchColor)}"><span>${esc(glyph || "◆")}</span></div>`;
    }
    if (glyph) {
      return `<div class="${cls} et-icon-glyph"><span>${esc(glyph)}</span></div>`;
    }
    return "";
  }

  function renderHeader(opts) {
    const kindLbl = opts.kindLabel || "";
    const hanHtml = opts.han ? `<span class="et-han">${esc(opts.han)}</span>` : "";
    const subParts = [];
    if (opts.secondary) subParts.push(opts.secondary);
    if (opts.extraSub) subParts.push(opts.extraSub);
    const subHtml = subParts.length
      ? `<div class="et-sub">${esc(subParts.join(" · "))}</div>`
      : "";
    const kindHtml = kindLbl ? `<span class="et-kind">${esc(kindLbl)}</span>` : "";
    return (
      `<div class="et-head">` +
      (opts.iconHtml || "") +
      `<div class="et-titles">` +
      `<div class="et-title-row"><span class="et-title">${esc(opts.title)}</span>${hanHtml}</div>` +
      subHtml +
      `</div>` +
      kindHtml +
      `</div>`
    );
  }

  function renderKvStrip(items) {
    const valid = (items || []).filter(x => x && x.v !== "" && x.v != null);
    if (!valid.length) return "";
    return (
      `<div class="et-kv">` +
      valid.map(x => `<span class="et-kv-item"><span class="et-kv-k">${esc(x.k)}</span><span class="et-kv-v">${esc(x.v)}</span></span>`).join("") +
      `</div>`
    );
  }

  /* ---- Entity Renderers (19 types) ---- */

  function renderArt(idx, id, extraSub) {
    const a = idx.arts.get(id);
    if (!a) return "";
    const nm = resolvePairName(a.name, a.name_vi);
    const title = nm.primary || cleanIdLabel(id);
    const elId = normEl(a.element);
    const pills = [];
    if (elId) pills.push(elPillHtml(elId));
    if (a.role) {
      const rl = ART_ROLE_LABELS[a.role];
      pills.push(`<span class="badge">${esc(rl ? t(rl.en, rl.vi) : capFirst(a.role))}</span>`);
    }
    if (a.kind && a.kind !== "elem" && a.kind !== a.role) {
      pills.push(`<span class="badge">${esc(capFirst(a.kind))}</span>`);
    }

    const kv = [];
    if (a.c_art != null && Number(a.c_art) > 0) {
      kv.push({ k: t("Coeff", "Hệ số"), v: `${Number(a.c_art)}×` });
    }
    if (a.c_heal != null && Number(a.c_heal) > 0) {
      kv.push({ k: t("Heal", "Hồi"), v: `${Number(a.c_heal)}×` });
    }
    if (a.cooldown != null) {
      kv.push({ k: "CD", v: `${a.cooldown}s` });
    }
    if (a.cost_share != null) {
      const pct = Math.round(Number(a.cost_share) * 1000) / 10;
      kv.push({ k: t("Qi", "Linh lực"), v: `${pct}%` });
    }

    const tags = Array.isArray(a.tags) ? a.tags.slice(0, 6).map(tg => {
      const lb = idx.tagLabels[tg];
      return lb ? pick(lb) : cleanIdLabel(tg);
    }) : [];

    // Resolve bilingual effect rule if matched in DAO_DATA.effects
    let ruleTxt = a.rule || "";
    if (lang() === "vi" && a.name && typeof a.name === "object" && a.name.en) {
      const hit = idx.effects.get(a.name.en) || idx.effectsLower.get(a.name.en.toLowerCase());
      if (hit && hit.rule && hit.rule.vi) ruleTxt = hit.rule.vi;
    }
    const loreTxt = pick(a.lore);

    return (
      renderHeader({
        iconHtml: renderIconHtml(a.icon, "訣", { swatchColor: elMeta(elId) ? elMeta(elId).color : "" }),
        title,
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.art.en, KIND_LABELS.art.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (ruleTxt ? `<div class="et-effects"><div class="et-fx-block"><div class="et-fx">${esc(truncate(ruleTxt, 230))}</div></div></div>` : "") +
      (tags.length ? `<div class="et-tags">${tags.map(tg => `<span class="et-tag">${esc(tg)}</span>`).join("")}</div>` : "") +
      (loreTxt ? `<div class="et-lore">${esc(truncate(loreTxt, 160))}</div>` : "")
    );
  }

  function renderItem(idx, id, extraSub) {
    const it = idx.items.get(id);
    if (!it) return "";
    const nm = resolvePairName(it.name);
    const pills = [];
    if (it.grade != null && ITEM_GRADE_LABELS[it.grade]) {
      const gl = ITEM_GRADE_LABELS[it.grade];
      pills.push(`<span class="badge grade-${esc(it.grade)}">${esc(t(gl.en, gl.vi))}</span>`);
    }
    if (it.base) {
      const baseRec = idx.bases.get(String(it.base));
      const baseLbl = baseRec ? resolvePairName(baseRec.name).primary : cleanIdLabel(it.base);
      pills.push(`<span class="badge">${esc(baseLbl)}</span>`);
    }
    if (it.role) {
      const rl = ITEM_ROLE_LABELS[it.role];
      pills.push(`<span class="badge">${esc(rl ? t(rl.en, rl.vi) : cleanIdLabel(it.role))}</span>`);
    }
    if (it.element) pills.push(elPillHtml(it.element));
    if (it.unique) pills.push(`<span class="badge badge-brass">${esc(t("Unique", "Độc Nhất"))}</span>`);
    if (it.set && it.set.name) {
      const sName = pick(it.set.name);
      const pc = it.set.pieces ? ` (${it.set.pieces}pc)` : "";
      pills.push(`<span class="badge et-set-badge">◈ ${esc(sName)}${esc(pc)}</span>`);
    }

    const modRows = (it.modifiers || []).map(m => formatMod(idx, m)).filter(Boolean);
    const fxBlocks = (it.effects || []).map(ef => resolveEffectObj(idx, ef)).filter(Boolean);
    if (!fxBlocks.length && Array.isArray(it.arts) && it.arts.length) {
      for (const ar of it.arts.slice(0, 1)) {
        fxBlocks.push({
          name: `${t("Art", "Chiêu")}: ${pick(ar.name) || cleanIdLabel(ar.id)}`,
          rule: ar.rule || ""
        });
      }
    }
    if (!fxBlocks.length && Array.isArray(it.wards) && it.wards.length) {
      for (const wd of it.wards.slice(0, 1)) {
        fxBlocks.push({
          name: `${t("Ward", "Hộ Tráo")}: ${pick(wd.name) || cleanIdLabel(wd.id)}`,
          rule: wd.rule || ""
        });
      }
    }

    const loreTxt = pick(it.lore);

    return (
      renderHeader({
        iconHtml: renderIconHtml(it.icon, "寶"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.item.en, KIND_LABELS.item.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderStatRows(modRows, 6) +
      renderEffectBlocks(fxBlocks, 2, 185) +
      (loreTxt ? `<div class="et-lore">${esc(truncate(loreTxt, 160))}</div>` : "")
    );
  }

  function renderBase(idx, id, extraSub) {
    const b = idx.bases.get(id);
    if (!b) return "";
    const nm = resolvePairName(b.name);
    const pills = [];
    for (const r of (b.roles || [])) {
      const rl = ITEM_ROLE_LABELS[r];
      pills.push(`<span class="badge">${esc(rl ? t(rl.en, rl.vi) : cleanIdLabel(r))}</span>`);
    }
    if (b.damage_type) pills.push(`<span class="badge">${esc(b.damage_type)}</span>`);

    const kv = [];
    if (b.attack) kv.push({ k: t("Base ATK", "Công Gốc"), v: fmtNum(b.attack) });
    if (b.defense) kv.push({ k: t("Base DEF", "Thủ Gốc"), v: fmtNum(b.defense) });
    if (b.base_value != null) kv.push({ k: t("Value", "Giá Trị"), v: `${fmtNum(b.base_value)} ${t("SS", "LT")}` });

    const lines = [];
    if (b.common_art) {
      const artRec = idx.arts.get(String(b.common_art));
      const artName = artRec ? resolvePairName(artRec.name, artRec.name_vi).primary : cleanIdLabel(b.common_art);
      lines.push(`<div class="et-kv-line"><strong>${esc(t("Common Art", "Chiêu Thông Dụng"))}:</strong> ${esc(artName)}</div>`);
    }
    if (b.common_ward && b.common_ward.name) {
      lines.push(`<div class="et-kv-line"><strong>${esc(t("Common Ward", "Hộ Tráo"))}:</strong> ${esc(pick(b.common_ward.name))}</div>`);
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml(b.icon, "器"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.base.en, KIND_LABELS.base.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (lines.length ? `<div class="et-body">${lines.join("")}</div>` : "")
    );
  }

  function renderTreasure(idx, id, extraSub) {
    const tr = idx.treasures.get(id);
    if (!tr) return "";
    const nm = resolvePairName(tr.name);
    const pills = [];
    if (tr.rarity != null) {
      const gradeIdx = Math.max(0, Math.min(4, Number(tr.rarity) - 1));
      pills.push(`<span class="badge grade-${gradeIdx}">${"★".repeat(Math.min(5, Math.max(1, Number(tr.rarity))))}</span>`);
    }
    if (tr.base_value != null) {
      pills.push(`<span class="badge">${fmtNum(tr.base_value)} ${esc(t("Spirit Stones", "Linh Thạch"))}</span>`);
    }
    const mech = pick(tr.mechanics);
    const desc = pick(tr.desc);

    return (
      renderHeader({
        iconHtml: renderIconHtml(tr.icon, "奇", { swatchColor: "#d9a85a" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.treasure.en, KIND_LABELS.treasure.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      (mech ? `<div class="et-effects"><div class="et-fx-block"><div class="et-fx">${esc(truncate(mech, 220))}</div></div></div>` : "") +
      (desc ? `<div class="et-lore">${esc(truncate(desc, 160))}</div>` : "")
    );
  }

  function renderSet(idx, id, extraSub) {
    const s = idx.sets.get(id);
    if (!s) return "";
    const nm = resolvePairName(s.name);
    const pills = [];
    const pc = s.piece_count || (s.pieces ? s.pieces.length : 0);
    if (pc) pills.push(`<span class="badge badge-brass">${pc} ${esc(t("Pieces", "Món"))}</span>`);
    if (s.max_grade != null && ITEM_GRADE_LABELS[s.max_grade]) {
      const gl = ITEM_GRADE_LABELS[s.max_grade];
      pills.push(`<span class="badge grade-${esc(s.max_grade)}">${esc(t(gl.en, gl.vi))}</span>`);
    }
    for (const el of (s.elements || [])) pills.push(elPillHtml(el));

    let piecesHtml = "";
    if (Array.isArray(s.pieces) && s.pieces.length) {
      const list = s.pieces.slice(0, 5).map(p => `<span class="et-tag">${esc(pick(p.name) || cleanIdLabel(p.id))}</span>`).join("");
      piecesHtml = `<div class="et-tags">${list}</div>`;
    }

    let bonusesHtml = "";
    if (Array.isArray(s.bonuses) && s.bonuses.length) {
      bonusesHtml = `<div class="et-effects">`;
      for (const b of s.bonuses.slice(0, 3)) {
        const hdr = `${b.pieces || pc}-${t("Piece Bonus", "Món")}`;
        const mTxt = (b.modifiers || []).map(m => formatMod(idx, m)).filter(Boolean).map(x => x.text).join(" · ");
        const fx = b.effect ? resolveEffectObj(idx, b.effect) : null;
        bonusesHtml += `<div class="et-fx-block">`;
        bonusesHtml += `<div class="et-fx-name">${esc(hdr)}${fx && fx.name ? ` — ${esc(fx.name)}` : ""}</div>`;
        if (mTxt) bonusesHtml += `<div class="et-stat-row et-pos">${esc(mTxt)}</div>`;
        if (fx && fx.rule) bonusesHtml += `<div class="et-fx">${esc(truncate(fx.rule, 165))}</div>`;
        bonusesHtml += `</div>`;
      }
      bonusesHtml += `</div>`;
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml(s.pieces && s.pieces[0] ? s.pieces[0].icon : "", "套"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.set.en, KIND_LABELS.set.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      piecesHtml +
      bonusesHtml
    );
  }

  function renderCongPhap(idx, id, extraSub) {
    const c = idx.cong_phap.get(id);
    if (!c) return "";
    const nm = resolvePairName(c.name);
    const pills = [];
    if (c.tier != null && CP_TIER_LABELS[c.tier]) {
      const tl = CP_TIER_LABELS[c.tier];
      const gCls = Math.min(4, Number(c.tier) + 1);
      pills.push(`<span class="badge grade-${gCls}">${esc(t(tl.en, tl.vi))}</span>`);
    }
    if (c.tech_kind) {
      const tk = TECH_KIND_LABELS[c.tech_kind];
      pills.push(`<span class="badge">${esc(tk ? t(tk.en, tk.vi) : capFirst(c.tech_kind))}</span>`);
    }
    for (const el of (c.elements || [])) pills.push(elPillHtml(el));

    const kv = [];
    if (c.layers != null) kv.push({ k: t("Layers", "Tầng"), v: fmtNum(c.layers) });
    if (Array.isArray(c.abilities) && c.abilities.length) {
      kv.push({ k: t("Unlocked Arts", "Chiêu Mở Khóa"), v: fmtNum(c.abilities.length) });
    }

    const statRows = [];
    for (const b of (c.bonuses || [])) {
      const fm = formatMod(idx, b);
      if (fm) statRows.push(fm);
    }
    for (const p of (c.passives || [])) {
      const fm = formatMod(idx, p);
      if (fm) statRows.push(fm);
    }

    const techFxList = (Array.isArray(c.tech_effects) && c.tech_effects.length)
      ? c.tech_effects
      : (idx.techEffectsByTech.get(id) || []);
    const fxBlocks = techFxList.map(te => ({
      name: `${pick(te.name)}${te.unlock_layer ? ` (${t("L", "T")}${te.unlock_layer})` : ""}`,
      rule: pick(te.rule)
    }));

    const loreTxt = pick(c.lore);

    return (
      renderHeader({
        iconHtml: renderIconHtml(c.icon, "經"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.cong_phap.en, KIND_LABELS.cong_phap.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      renderStatRows(statRows, 6) +
      renderEffectBlocks(fxBlocks, 2, 175) +
      (loreTxt ? `<div class="et-lore">${esc(truncate(loreTxt, 160))}</div>` : "")
    );
  }

  function renderDiagram(idx, id, extraSub) {
    const d = idx.diagrams.get(id);
    if (!d) return "";
    const nm = resolvePairName(d.name);
    const pills = [];
    if (d.grade != null && ITEM_GRADE_LABELS[d.grade]) {
      const gl = ITEM_GRADE_LABELS[d.grade];
      pills.push(`<span class="badge grade-${esc(d.grade)}">${esc(t(gl.en, gl.vi))}</span>`);
    }
    if (d.realm_min != null) pills.push(realmBadgeHtml(d.realm_min));

    const kv = [];
    if (d.max_level != null) kv.push({ k: t("Max Lv", "Cấp Tối Đa"), v: fmtNum(d.max_level) });
    if (d.reserve_share != null) {
      const pct = Math.round(Number(d.reserve_share) * 1000) / 10;
      kv.push({ k: t("Reserve", "Bảo Lưu"), v: `${pct}%` });
    }
    if (Array.isArray(d.nodes)) kv.push({ k: t("Nodes", "Trận Nhãn"), v: fmtNum(d.nodes.length) });
    if (Array.isArray(d.links) && d.links.length) kv.push({ k: t("Links", "Mạch Nối"), v: fmtNum(d.links.length) });

    const nodeMods = [];
    for (const nd of (d.nodes || [])) {
      if (nd && nd.rule && nd.rule.type === "mod") {
        const fm = formatMod(idx, nd.rule);
        if (fm) {
          if (nd.polarity === "-") fm.cls = "et-neg";
          nodeMods.push(fm);
        }
      }
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml(d.icon, "陣"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.diagram.en, KIND_LABELS.diagram.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (d.idea ? `<div class="et-body">${esc(truncate(pick(d.idea), 185))}</div>` : "") +
      renderStatRows(nodeMods, 4)
    );
  }

  function renderTalisman(idx, id, extraSub) {
    const tl = idx.talismans.get(id);
    if (!tl) return "";
    const nm = resolvePairName(tl.name);
    const pills = [];
    if (tl.element) pills.push(elPillHtml(tl.element));
    if (tl.category) {
      const cl = TALISMAN_CAT_LABELS[tl.category];
      pills.push(`<span class="badge">${esc(cl ? t(cl.en, cl.vi) : cleanIdLabel(tl.category))}</span>`);
    }
    if (tl.tier_mode) {
      const tm = tl.tier_mode === "scaled"
        ? t("Realm-Scaled", "Theo Cảnh Giới")
        : (tl.fixed_tier != null ? `${t("Tier", "Bậc")} ${tl.fixed_tier + 1}` : capFirst(tl.tier_mode));
      pills.push(`<span class="badge">${esc(tm)}</span>`);
    }

    const kv = [];
    if (tl.art_spec) {
      if (tl.art_spec.c_art) kv.push({ k: t("Coeff", "Hệ số"), v: `${tl.art_spec.c_art}×` });
      if (tl.art_spec.cooldown != null) kv.push({ k: "CD", v: `${tl.art_spec.cooldown}s` });
    }
    if (tl.base_value != null) kv.push({ k: t("Value", "Giá"), v: `${fmtNum(tl.base_value)} ${t("SS", "LT")}` });

    return (
      renderHeader({
        iconHtml: renderIconHtml(tl.icon, "符"),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.talisman.en, KIND_LABELS.talisman.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (tl.desc ? `<div class="et-effects"><div class="et-fx-block"><div class="et-fx">${esc(truncate(pick(tl.desc), 210))}</div></div></div>` : "")
    );
  }

  function renderTrait(idx, id, extraSub) {
    const tr = idx.traits.get(id);
    if (!tr) return "";
    const nm = resolvePairName(tr.name, tr.name_vi);
    const title = capFirst(nm.primary || cleanIdLabel(id));
    const sec = nm.secondary ? capFirst(nm.secondary) : "";
    const catKey = tr.category || tr.kind || "";
    const catRec = idx.traitCats.get(catKey) || TRAIT_CAT_FALLBACK[catKey];
    const catCss = TRAIT_CAT_CSS[catKey] || "";
    const pills = [];
    if (catKey) {
      const catLbl = catRec ? pick(catRec.name || catRec) : capFirst(catKey);
      pills.push(`<span class="badge ${catCss ? "tcat-" + esc(catCss) : ""}">${esc(catLbl)}</span>`);
    }
    if (tr.grade) pills.push(`<span class="badge">${esc(capFirst(tr.grade))}</span>`);

    const iconPath = typeof tr.icon === "string" ? tr.icon : (tr.icon && tr.icon.path ? tr.icon.path : "");

    const statRows = [];
    for (const b of (tr.boon || [])) {
      const fm = formatMod(idx, b);
      if (fm) statRows.push(fm);
    }
    for (const c of (tr.cost || [])) {
      const fm = formatMod(idx, c);
      if (fm) statRows.push(fm);
    }
    for (const r of (tr.rows || [])) {
      const fm = formatMod(idx, r);
      if (fm) statRows.push(fm);
    }
    // Tiered talent traits (e.g. Quick-minded / Brilliant / Genius)
    if (!statRows.length && Array.isArray(tr.tiers) && tr.tiers.length) {
      tr.tiers.slice(0, 3).forEach((ti, i) => {
        const tn = tr.tier_names && tr.tier_names[i] ? capFirst(pick(tr.tier_names[i])) : `${t("Tier", "Bậc")} ${i + 1}`;
        const parts = [];
        if (ti.talent) {
          for (const [k, v] of Object.entries(ti.talent)) {
            const fm = formatMod(idx, { stat: k, value: v });
            if (fm) parts.push(fm.text);
          }
        }
        for (const r of (ti.rows || [])) {
          const fm = formatMod(idx, r);
          if (fm) parts.push(fm.text);
        }
        if (parts.length) {
          statRows.push({ text: `${tn}: ${parts.join(", ")}`, cls: "et-pos" });
        }
      });
    }
    // Fallback for CHARACTERS_DATA.lookups.traits `.effects` array of {en, vi}
    if (!statRows.length && Array.isArray(tr.effects)) {
      for (const ef of tr.effects) {
        const txt = pick(ef);
        if (!txt) continue;
        const isNeg = /^\s*-/.test(txt);
        statRows.push({ text: txt, cls: isNeg ? "et-neg" : "et-pos" });
      }
    }

    let extraHtml = "";
    if (tr.meaning) {
      extraHtml += `<div class="et-body">${esc(truncate(pick(tr.meaning), 160))}</div>`;
    }
    if (tr.world_price) {
      extraHtml += `<div class="et-fx-block et-warn-block"><div class="et-fx">${esc(t("World price", "Cái giá"))}: ${esc(truncate(pick(tr.world_price), 140))}</div></div>`;
    }
    if (Array.isArray(tr.opposed) && tr.opposed.length) {
      const oppNames = tr.opposed.map(oid => {
        const oRec = idx.traits.get(String(oid));
        return oRec ? capFirst(resolvePairName(oRec.name, oRec.name_vi).primary) : cleanIdLabel(oid);
      });
      extraHtml += `<div class="et-kv-line"><strong>${esc(t("Opposed", "Đối nghịch"))}:</strong> ${esc(oppNames.join(", "))}</div>`;
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml(iconPath, "性"),
        title,
        secondary: sec,
        extraSub,
        kindLabel: t(KIND_LABELS.trait.en, KIND_LABELS.trait.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderStatRows(statRows, 6) +
      extraHtml
    );
  }

  function renderRoot(idx, id, extraSub) {
    const elId = normEl(id);
    const rt = idx.roots.get(elId) || idx.roots.get(id);
    if (!rt) return "";
    const meta = elMeta(elId);
    const nm = resolvePairName(rt.name);
    const han = rt.han || (meta ? meta.han : "");
    const color = meta ? meta.color : "#d9a85a";
    const pills = [];
    const isVar = rt._rootKind === "variant" || (meta && meta.isVariant);
    pills.push(`<span class="badge">${esc(isVar ? t("Variant Root", "Biến Dị Linh Căn") : t("Five Elements", "Ngũ Hành"))}</span>`);
    if (rt.origin) pills.push(`<span class="badge">${esc(capFirst(rt.origin))}</span>`);
    if (rt.word) pills.push(`<span class="badge">${esc(rt.word)}</span>`);

    const statRows = (rt.effects || []).map(ef => formatMod(idx, ef)).filter(Boolean);
    const descTxt = pick(rt.role_desc) || pick(rt.desc);

    const relLines = [];
    if (rt.generates) {
      const gm = elMeta(rt.generates);
      relLines.push(`${t("Generates", "Tương sinh")}: ${gm ? t(gm.en, gm.vi) : rt.generates}`);
    }
    if (rt.counters) {
      const cm = elMeta(rt.counters);
      relLines.push(`${t("Counters", "Tương khắc")}: ${cm ? t(cm.en, cm.vi) : rt.counters}`);
    }
    if (Array.isArray(rt.requires) && rt.requires.length) {
      const rq = rt.requires.map(r => {
        const rm = elMeta(r);
        return rm ? t(rm.en, rm.vi) : r;
      }).join(" + ");
      relLines.push(`${t("Requires", "Cần")}: ${rq}`);
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml("", han || "根", { swatchColor: color }),
        title: nm.primary || (meta ? t(meta.en, meta.vi) : cleanIdLabel(id)),
        han,
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.root.en, KIND_LABELS.root.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderStatRows(statRows, 5) +
      (descTxt ? `<div class="et-body">${esc(truncate(descTxt, 190))}</div>` : "") +
      (relLines.length ? `<div class="et-kv-line">${esc(relLines.join(" · "))}</div>` : "")
    );
  }

  function renderPerk(idx, id, extraSub) {
    const p = idx.perks.get(id);
    if (!p) return "";
    const nm = resolvePairName(p.name);
    const statRows = (p.effects || []).map(ef => formatMod(idx, ef)).filter(Boolean);
    if (p.birth && typeof p.birth === "object") {
      for (const [k, v] of Object.entries(p.birth)) {
        if (k === "purity_all") {
          statRows.push({ text: `+${v} ${t("Purity to all owned Spiritual Roots at birth", "Thuần độ tất cả Linh Căn bẩm sinh")}`, cls: "et-pos" });
        } else {
          statRows.push({ text: `${cleanIdLabel(k)}: ${v}`, cls: "et-pos" });
        }
      }
    }
    return (
      renderHeader({
        iconHtml: renderIconHtml("", "命", { swatchColor: "#d9a85a" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.perk.en, KIND_LABELS.perk.vi)
      }) +
      (p.desc ? `<div class="et-body">${esc(truncate(pick(p.desc), 190))}</div>` : "") +
      renderStatRows(statRows, 6)
    );
  }

  function renderMastery(idx, id, extraSub) {
    const m = idx.masteries.get(id);
    if (!m) return "";
    const nm = resolvePairName(m.name);
    const accent = m.accent || m.color || "#d9a85a";
    const descTxt = pick(m.desc);
    const opts = Array.isArray(m.options) ? m.options : [];
    let listHtml = "";
    if (opts.length) {
      listHtml = `<div class="et-list">` + opts.slice(0, 5).map(o => {
        const oname = pick(o.name) || cleanIdLabel(o.id);
        const odesc = truncate(pick(o.desc), 78);
        return `<div class="et-list-row"><span class="et-list-key">${esc(oname)}</span>${odesc ? `<span class="et-list-val">${esc(odesc)}</span>` : ""}</div>`;
      }).join("") + `</div>`;
    }

    return (
      renderHeader({
        iconHtml: renderIconHtml("", "精", { swatchColor: accent }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.mastery.en, KIND_LABELS.mastery.vi)
      }) +
      (descTxt ? `<div class="et-body">${esc(truncate(descTxt, 150))}</div>` : "") +
      listHtml
    );
  }

  function renderBeast(idx, id, extraSub) {
    const b = idx.beasts.get(id);
    if (!b) return "";
    if (b._beastKind === "family") {
      const nm = resolvePairName(b.name);
      const elId = normEl(b.default_element);
      const pills = [];
      if (elId) pills.push(elPillHtml(elId));
      if (b.default_dtype) pills.push(`<span class="badge">${esc(capFirst(b.default_dtype))}</span>`);
      if (b.mount_eligible) pills.push(`<span class="badge status-live">${esc(t("Mountable", "Cưỡi Được"))}</span>`);
      const tags = (b.tags || []).slice(0, 5);
      const kv = [];
      if (Array.isArray(b.hooks)) kv.push({ k: t("Combat Hooks", "Kỹ Năng"), v: fmtNum(b.hooks.length) });
      return (
        renderHeader({
          iconHtml: renderIconHtml("", "獸", { swatchColor: elMeta(elId) ? elMeta(elId).color : "#51aca4" }),
          title: nm.primary || cleanIdLabel(id),
          secondary: nm.secondary,
          extraSub,
          kindLabel: t("Beast Family", "Tộc Linh Thú")
        }) +
        (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
        renderKvStrip(kv) +
        (tags.length ? `<div class="et-tags">${tags.map(tg => `<span class="et-tag">${esc(cleanIdLabel(tg))}</span>`).join("")}</div>` : "")
      );
    }

    const pills = [];
    if (b.realm) pills.push(realmBadgeHtml(b.realm, b.stage));
    if (b.species) pills.push(`<span class="badge tier-beast">${esc(capFirst(b.species))}</span>`);
    for (const el of (b.elements || [])) pills.push(elPillHtml(el));
    if (b.alive === false) pills.push(`<span class="badge status-dead">${esc(t("Deceased", "Đã Mất"))}</span>`);

    const kv = [];
    if (b.owner_name) kv.push({ k: t("Owner", "Chủ Nhân"), v: b.owner_name });
    if (b.home_name) kv.push({ k: t("Home", "Cư Ngụ"), v: b.home_name });
    if (b.power != null) kv.push({ k: t("Power", "Chiến Lực"), v: fmtPower(b.power) });

    return (
      renderHeader({
        iconHtml: renderIconHtml(b.portrait, "獸", { className: "et-icon-portrait", swatchColor: "#51aca4" }),
        title: b.name || cleanIdLabel(id),
        han: b.han || "",
        secondary: b.gloss || "",
        extraSub,
        kindLabel: t(KIND_LABELS.beast.en, KIND_LABELS.beast.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (b.appearance ? `<div class="et-lore">${esc(truncate(b.appearance, 165))}</div>` : "")
    );
  }

  function renderInsect(idx, id, extraSub) {
    const ins = idx.insects.get(id);
    if (!ins) return "";
    const nm = resolvePairName(ins.name);
    const elId = normEl(ins.element);
    const pills = [];
    if (elId) pills.push(elPillHtml(elId));
    if (ins.dtype) pills.push(`<span class="badge">${esc(capFirst(ins.dtype))}</span>`);
    if (ins.species_cd_mult != null) {
      pills.push(`<span class="badge">CD ×${ins.species_cd_mult}</span>`);
    }

    const diet = (ins.diet_materials || []).slice(0, 4).map(d => pick(d.name) || cleanIdLabel(d.id));
    const hookSummaries = (ins.hooks || []).slice(0, 2).map(h => {
      const trig = cleanIdLabel(h.on || "trigger");
      const acts = (h.actions || []).map(a => {
        if (a.type === "stacks") return `+${a.n || 1} ${elMeta(a.el) ? t(elMeta(a.el).en, elMeta(a.el).vi) : a.el} ${a.kind || "stack"}`;
        if (a.type === "burn_qi") return `${t("Burn Qi", "Đốt Linh Lực")} ${Math.round((a.share || 0) * 1000) / 10}%`;
        return cleanIdLabel(a.type || "effect");
      }).join(", ");
      return { name: `${t("On", "Khi")} ${trig}${h.cd ? ` (${h.cd}s)` : ""}`, rule: acts };
    });

    return (
      renderHeader({
        iconHtml: renderIconHtml(ins.icon, "蟲", { swatchColor: elMeta(elId) ? elMeta(elId).color : "#58a86a" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.insect.en, KIND_LABELS.insect.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderEffectBlocks(hookSummaries, 2, 140) +
      (diet.length ? `<div class="et-kv-line"><strong>${esc(t("Diet", "Thức Ăn"))}:</strong> ${esc(diet.join(", "))}</div>` : "")
    );
  }

  function renderDao(idx, id, extraSub) {
    const w = idx.daos.get(id);
    if (!w) return "";
    const title = w.name || cleanIdLabel(id);
    const glossTxt = typeof w.gloss === "object" ? pick(w.gloss) : t(w.gloss, w.gloss_vi);
    const secondary = [w.title ? `“${w.title}”` : "", glossTxt].filter(Boolean).join(" — ");
    const pills = [];
    if (typeof w.open === "boolean") {
      pills.push(w.open
        ? `<span class="badge status-live">${esc(t("Open Way", "Công Khai"))}</span>`
        : `<span class="badge badge-brass">${esc(t("Secret Way", "Bí Truyền"))}</span>`
      );
    }
    for (const el of (w.elements || [])) pills.push(elPillHtml(el));

    const kv = [];
    if (w.counts) {
      if (w.counts.nodes != null) kv.push({ k: t("Nodes", "Đạo Văn"), v: fmtNum(w.counts.nodes) });
      if (w.counts.notables != null) kv.push({ k: t("Notables", "Đại Khiếu"), v: fmtNum(w.counts.notables) });
      if (w.counts.capstones != null) kv.push({ k: t("Capstones", "Đạo Ấn"), v: fmtNum(w.counts.capstones) });
    }

    const summaryTxt = typeof w.summary === "object"
      ? pick(w.summary)
      : t(w.summary_en || w.summary, w.summary_vi);

    const facets = Array.isArray(w.facets) ? w.facets.slice(0, 6).map(f => f.name || cleanIdLabel(f.id)) : [];

    return (
      renderHeader({
        iconHtml: renderIconHtml("", "道", { swatchColor: w.accent || "#a981d2" }),
        title,
        secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.dao.en, KIND_LABELS.dao.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (summaryTxt ? `<div class="et-body">${esc(truncate(summaryTxt, 195))}</div>` : "") +
      (facets.length ? `<div class="et-tags">${facets.map(f => `<span class="et-tag">${esc(f)}</span>`).join("")}</div>` : "")
    );
  }

  function renderEffect(idx, id, extraSub) {
    const ef = idx.effects.get(id) || idx.effectsLower.get(String(id).toLowerCase());
    if (!ef) return "";
    const nm = resolvePairName(ef.name);
    const ruleTxt = pick(ef.rule);
    const pills = [];
    if (ef.conditional) {
      pills.push(`<span class="badge badge-brass">${esc(t("Conditional", "Điều Kiện"))}</span>`);
    }
    return (
      renderHeader({
        iconHtml: renderIconHtml("", "印", { swatchColor: "#d9a85a" }),
        title: nm.primary || id,
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.effect.en, KIND_LABELS.effect.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      (ruleTxt ? `<div class="et-effects"><div class="et-fx-block"><div class="et-fx">${esc(truncate(ruleTxt, 260))}</div></div></div>` : "")
    );
  }

  function renderGlossary(idx, id, extraSub) {
    const g = idx.glossary.get(id);
    if (!g) return "";
    const title = lang() === "vi" ? (g.vi || g.en || id) : (g.en_rich || g.en || g.vi || id);
    const alt = lang() === "vi" ? (g.en && g.en !== title ? g.en : "") : (g.vi && g.vi !== title ? g.vi : "");
    const tierRec = g.tier ? idx.glossaryTiers.get(String(g.tier)) : null;
    const pills = [];
    if (g.tier) {
      const tLbl = tierRec ? pick(tierRec.name) : `${t("Tier", "Tầng")} ${g.tier}`;
      pills.push(`<span class="badge">${esc(tLbl)}</span>`);
    }
    const summaryTxt = pick(g.summary) || g.context_notes || stripWikiLinks(pick(g.body));
    const notesTxt = (g.context_notes && summaryTxt !== g.context_notes) ? g.context_notes : "";

    return (
      renderHeader({
        iconHtml: renderIconHtml("", g.han_tu ? Array.from(g.han_tu)[0] : "辭", { swatchColor: "#d9a85a" }),
        title,
        han: g.han_tu || "",
        secondary: alt,
        extraSub,
        kindLabel: t(KIND_LABELS.glossary.en, KIND_LABELS.glossary.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      (summaryTxt ? `<div class="et-body">${esc(truncate(stripWikiLinks(summaryTxt), 210))}</div>` : "") +
      (notesTxt ? `<div class="et-lore">${esc(truncate(notesTxt, 140))}</div>` : "")
    );
  }

  function renderChar(idx, id, extraSub) {
    const ch = idx.chars.get(id);
    if (!ch) return "";
    if (ch._compact) {
      // Compact HISTORY_DATA.people_lookup entry: { n, h, r, s, a, rk, p, pw }
      const pills = [];
      if (ch.r != null) pills.push(realmBadgeHtml(ch.r));
      if (ch.a === 0) pills.push(`<span class="badge status-dead">${esc(t("Deceased", "Đã Mất"))}</span>`);
      const sectRec = ch.s ? idx.sects.get(String(ch.s)) : null;
      const kv = [];
      if (sectRec) kv.push({ k: t("Sect", "Tông"), v: sectRec.name });
      else if (ch.s) kv.push({ k: t("Sect", "Tông"), v: cleanIdLabel(ch.s) });
      if (ch.pw != null) kv.push({ k: t("Power", "Chiến Lực"), v: fmtPower(ch.pw) });
      return (
        renderHeader({
          iconHtml: renderIconHtml(ch.p, "人", { className: "et-icon-portrait" }),
          title: ch.n || cleanIdLabel(id),
          han: ch.h || "",
          extraSub,
          kindLabel: t(KIND_LABELS.char.en, KIND_LABELS.char.vi)
        }) +
        (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
        renderKvStrip(kv)
      );
    }

    const portraitPath = typeof ch.portrait === "string"
      ? ch.portrait
      : (ch.portrait && ch.portrait.path ? ch.portrait.path : "");
    const pills = [];
    const rm = extractRealm(ch.realm);
    if (rm) pills.push(realmBadgeHtml(rm.idOrIdx, rm.stage));
    if (ch.kind === "beast") {
      pills.push(`<span class="badge tier-beast">${esc(t("Spirit Beast", "Linh Thú"))}</span>`);
    } else if (ch.tier) {
      pills.push(`<span class="badge tier-${esc(ch.tier)}">${esc(t("Tier", "Hạng"))} ${esc(ch.tier)}</span>`);
    }
    if (ch.alive === false) pills.push(`<span class="badge status-dead">${esc(t("Deceased", "Đã Mất"))}</span>`);

    const kv = [];
    let sectName = "";
    if (ch.sect && typeof ch.sect === "object" && ch.sect.name) {
      sectName = ch.sect.name;
    } else if (typeof ch.sect === "string" && ch.sect) {
      const sRec = idx.sects.get(ch.sect);
      sectName = (sRec && sRec.name) || cleanIdLabel(ch.sect);
    }
    let ownerName = "";
    if (ch.owner && typeof ch.owner === "object" && ch.owner.name) {
      ownerName = ch.owner.name;
    } else if (typeof ch.owner === "string" && ch.owner) {
      const oRec = idx.chars.get(ch.owner);
      ownerName = (oRec && (oRec.name || oRec.n)) || cleanIdLabel(ch.owner);
    }
    if (sectName) kv.push({ k: t("Sect", "Tông Môn"), v: sectName });
    else if (ownerName) kv.push({ k: t("Owner", "Chủ Nhân"), v: ownerName });
    if (ch.rating && ch.rating.power != null) kv.push({ k: t("Power", "Chiến Lực"), v: fmtPower(ch.rating.power) });
    if (ch.rating && ch.rating.global_rank != null) kv.push({ k: t("Rank", "Hạng"), v: `#${ch.rating.global_rank}` });

    const roleTxt = t(ch.role, ch.role_vi);
    const glossTxt = t(ch.gloss, ch.gloss_vi);

    return (
      renderHeader({
        iconHtml: renderIconHtml(portraitPath, ch.kind === "beast" ? "獸" : "人", { className: "et-icon-portrait" }),
        title: ch.name || cleanIdLabel(id),
        han: ch.name_han || "",
        secondary: glossTxt,
        extraSub,
        kindLabel: ch.kind === "beast" ? t(KIND_LABELS.beast.en, KIND_LABELS.beast.vi) : t(KIND_LABELS.char.en, KIND_LABELS.char.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (roleTxt ? `<div class="et-lore">${esc(truncate(roleTxt, 160))}</div>` : "")
    );
  }

  function renderSect(idx, id, extraSub) {
    const s = idx.sects.get(id);
    if (!s) return "";
    const color = s.color || "#d9a85a";
    const glossTxt = t(s.gloss_en || s.gloss, s.gloss_vi || s.gloss_en || s.gloss);
    const pills = [];
    const isFallen = Boolean(s.fallen || s.status === "fallen" || s.kind === "fallen");
    if (s.kind && SECT_KIND_LABELS[s.kind]) {
      const kl = SECT_KIND_LABELS[s.kind];
      pills.push(`<span class="badge ${s.kind === "great" ? "tier-A" : (isFallen ? "status-dead" : "")}">${esc(t(kl.en, kl.vi))}</span>`);
    }
    if (s.tier != null) {
      pills.push(`<span class="badge">${esc(t("Tier", "Bậc"))} ${s.tier}</span>`);
    }
    if (s.alignment && SECT_ALIGN_LABELS[s.alignment]) {
      const al = SECT_ALIGN_LABELS[s.alignment];
      pills.push(`<span class="badge">${esc(t(al.en, al.vi))}</span>`);
    }
    const els = Array.isArray(s.leans) && s.leans.length ? s.leans : (s.lineage_elements || []);
    for (const el of els.slice(0, 3)) pills.push(elPillHtml(el));

    const kv = [];
    if (s.founded != null) kv.push({ k: t("Founded", "Lập Tông"), v: `${t("Yr", "Năm")} ${s.founded}` });
    if (s.fell != null) kv.push({ k: t("Fell", "Diệt"), v: `${t("Yr", "Năm")} ${s.fell}` });
    if (s.seat_place_name) kv.push({ k: t("Seat", "Sơn Môn"), v: s.seat_place_name });

    const loreTxt = isFallen
      ? t(s.cause_en, s.cause_vi) || t(s.lore_en, s.lore_vi)
      : t(s.lore_en, s.lore_vi);

    return (
      renderHeader({
        iconHtml: renderIconHtml("", s.name_han ? Array.from(s.name_han)[0] : "宗", { swatchColor: color }),
        title: s.name || cleanIdLabel(id),
        han: s.name_han || "",
        secondary: glossTxt,
        extraSub,
        kindLabel: t(KIND_LABELS.sect.en, KIND_LABELS.sect.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (loreTxt ? `<div class="et-lore">${esc(truncate(loreTxt, 165))}</div>` : "")
    );
  }

  function renderPlace(idx, id, extraSub) {
    const p = idx.places.get(String(id));
    if (!p) return "";
    const isCompact = Boolean(p._compact);
    const name = isCompact ? p.n : p.name;
    const han = isCompact ? (p.h || "") : (p.name_han || "");
    const kindKey = isCompact ? p.k : p.kind;
    const regionId = isCompact ? p.r : p.region;

    const kindRec = kindKey ? idx.placeKinds.get(String(kindKey)) : null;
    const regionRec = regionId != null ? idx.regions.get(String(regionId)) : null;
    const pills = [];
    if (kindKey) {
      const kLbl = kindRec ? t(kindRec.en, kindRec.vi) : cleanIdLabel(kindKey);
      pills.push(`<span class="badge">${esc(kLbl)}</span>`);
    }
    if (regionRec && regionRec.name) {
      pills.push(`<span class="badge">${esc(regionRec.name)}</span>`);
    }
    if (!isCompact && p.danger != null && Number(p.danger) > 0) {
      pills.push(`<span class="badge grade-${Math.min(4, Number(p.danger))}">${esc(t("Danger", "Nguy Hiểm"))} ${p.danger}</span>`);
    }

    const kv = [];
    if (!isCompact && p.holder) {
      const sectRec = idx.sects.get(String(p.holder));
      kv.push({ k: t("Holder", "Chủ Quản"), v: sectRec ? sectRec.name : cleanIdLabel(p.holder) });
    }
    if (!isCompact && p.biome) kv.push({ k: t("Biome", "Địa Hình"), v: capFirst(p.biome) });

    const snippet = !isCompact ? (pick(p.look) || pick(p.lore) || "") : "";

    return (
      renderHeader({
        iconHtml: renderIconHtml(p.art, "地", { className: "et-icon-place", swatchColor: kindRec ? kindRec.color : "#5ea987" }),
        title: name || cleanIdLabel(id),
        han,
        secondary: p.gloss || "",
        extraSub,
        kindLabel: t(KIND_LABELS.place.en, KIND_LABELS.place.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (snippet ? `<div class="et-lore">${esc(truncate(snippet, 175))}</div>` : "")
    );
  }

  function renderTribulation(idx, id, extraSub) {
    const b = idx.tribulationBosses.get(id);
    if (!b) return "";
    const nm = resolvePairName(b.name);
    const kindLabels = {
      body: { en: "Body", vi: "Thể Tu", cls: "role-attack" },
      qi: { en: "Qi", vi: "Pháp Tu", cls: "role-ward" },
      soul: { en: "Soul", vi: "Hồn Tu", cls: "role-curse" }
    };
    const mk = kindLabels[b.main_kind] || { en: capFirst(b.main_kind || ""), vi: capFirst(b.main_kind || ""), cls: "" };
    const pills = [];
    for (const sid of (b.steps || [])) {
      const st = idx.tribulationSteps.get(String(sid));
      const isNa = sid === "ket_dan_to_nguyen_anh";
      const stLbl = st ? pick(st.name) : (isNa ? t("Core → Nascent Soul", "Kết Đan → Nguyên Anh") : t("Nascent Soul → Deity", "Nguyên Anh → Hóa Thần"));
      pills.push(`<span class="badge ${isNa ? "realm-3" : "realm-4"}">${esc(stLbl)}</span>`);
    }
    pills.push(`<span class="badge ${mk.cls}">${esc(t(mk.en, mk.vi))}</span>`);

    const kv = [];
    if (b.off_estimate != null) kv.push({ k: "OFF", v: fmtNum(Math.round(b.off_estimate)) });
    if (b.ehp_estimate != null) kv.push({ k: "EHP", v: fmtPower(Math.round(b.ehp_estimate)) });
    if (b.boss_pool_mult != null) kv.push({ k: t("Pool", "Hệ Số"), v: `${b.boss_pool_mult}×` });

    const noteTxt = pick(b.tactical_note);
    const rwLbl = b.reward ? pick(b.reward.label) : "";

    return (
      renderHeader({
        iconHtml: renderIconHtml(b.portrait, "劫", { className: "et-icon-portrait", swatchColor: "#a474e8" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.tribulation.en, KIND_LABELS.tribulation.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (noteTxt ? `<div class="et-lore">${esc(truncate(noteTxt, 175))}</div>` : "") +
      (rwLbl ? `<div class="et-kv-line"><strong>${esc(t("Clear Reward", "Thưởng Vượt Kiếp"))}:</strong> ${esc(rwLbl)}</div>` : "")
    );
  }

  function renderRecipe(idx, id, extraSub) {
    const rc = idx.recipes.get(id);
    if (!rc) return "";
    const nm = resolvePairName(rc.name);
    const pills = [];
    if (rc.min_level != null) pills.push(`<span class="badge realm-1">${esc(t("Alchemy Lv.", "Đan Đạo Cấp"))} ${rc.min_level}+</span>`);
    if (rc.realm) pills.push(realmBadgeHtml(rc.realm));
    const kv = [];
    if (rc.price != null) kv.push({ k: t("Price", "Giá"), v: `${fmtNum(rc.price)} LT` });
    if (rc.toxicity != null) kv.push({ k: t("Toxicity", "Đan Độc"), v: String(rc.toxicity) });
    const descTxt = pick(rc.desc);
    const loreTxt = pick(rc.lore);
    return (
      renderHeader({
        iconHtml: renderIconHtml(rc.icon, "丹", { swatchColor: "#5ea987" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.recipe.en, KIND_LABELS.recipe.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (descTxt ? `<div class="et-body">${esc(truncate(descTxt, 170))}</div>` : "") +
      (loreTxt ? `<div class="et-lore">${esc(truncate(loreTxt, 150))}</div>` : "")
    );
  }

  function renderMaterial(idx, id, extraSub) {
    const mt = idx.materials.get(id);
    if (!mt) return "";
    const nm = resolvePairName(mt.name);
    const pills = [];
    if (mt.element) pills.push(elPillHtml(mt.element));
    if (mt.rarity != null) pills.push(`<span class="badge grade-${Math.min(4, Number(mt.rarity) || 1)}">${esc(t("Rarity", "Phẩm"))} ${mt.rarity}</span>`);
    const kv = [];
    if (mt.base_value != null) kv.push({ k: t("Value", "Giá"), v: `${fmtNum(mt.base_value)} LT` });
    const descTxt = pick(mt.desc);
    return (
      renderHeader({
        iconHtml: renderIconHtml(mt.icon, "礦", { swatchColor: "#d9a85a" }),
        title: nm.primary || cleanIdLabel(id),
        secondary: nm.secondary,
        extraSub,
        kindLabel: t(KIND_LABELS.material.en, KIND_LABELS.material.vi)
      }) +
      (pills.length ? `<div class="et-pills">${pills.join("")}</div>` : "") +
      renderKvStrip(kv) +
      (descTxt ? `<div class="et-body">${esc(truncate(descTxt, 170))}</div>` : "")
    );
  }

  const RENDERERS = {
    art: renderArt,
    item: renderItem,
    base: renderBase,
    treasure: renderTreasure,
    set: renderSet,
    cong_phap: renderCongPhap,
    diagram: renderDiagram,
    talisman: renderTalisman,
    trait: renderTrait,
    root: renderRoot,
    perk: renderPerk,
    mastery: renderMastery,
    beast: renderBeast,
    insect: renderInsect,
    dao: renderDao,
    effect: renderEffect,
    glossary: renderGlossary,
    char: renderChar,
    sect: renderSect,
    place: renderPlace,
    tribulation: renderTribulation,
    recipe: renderRecipe,
    material: renderMaterial
  };

  function canResolve(type, id) {
    const nt = normType(type);
    if (!nt || id == null || id === "") return false;
    const key = String(id);
    const idx = getIndexes();
    switch (nt) {
      case "art": return idx.arts.has(key);
      case "item": return idx.items.has(key);
      case "base": return idx.bases.has(key);
      case "treasure": return idx.treasures.has(key);
      case "set": return idx.sets.has(key);
      case "cong_phap": return idx.cong_phap.has(key);
      case "diagram": return idx.diagrams.has(key);
      case "talisman": return idx.talismans.has(key);
      case "trait": return idx.traits.has(key);
      case "root": return idx.roots.has(normEl(key)) || idx.roots.has(key);
      case "perk": return idx.perks.has(key);
      case "mastery": return idx.masteries.has(key);
      case "beast": return idx.beasts.has(key);
      case "insect": return idx.insects.has(key);
      case "dao": return idx.daos.has(key);
      case "effect": return idx.effects.has(key) || idx.effectsLower.has(key.toLowerCase());
      case "glossary": return idx.glossary.has(key);
      case "char": return idx.chars.has(key);
      case "sect": return idx.sects.has(key);
      case "place": return idx.places.has(key);
      case "tribulation": return idx.tribulationBosses.has(key);
      case "recipe": return idx.recipes.has(key);
      case "material": return idx.materials.has(key);
      default: return false;
    }
  }

  function renderHtml(type, id, opts) {
    const nt = normType(type);
    const fn = RENDERERS[nt];
    if (!fn || id == null || id === "") return "";
    const idx = getIndexes();
    const o = opts || {};
    const bodyHtml = fn(idx, String(id), o.sub || "");
    if (!bodyHtml) return "";
    let footerHtml = "";
    if (o.hint) {
      footerHtml = `<div class="et-footer">${esc(o.hint)}</div>`;
    } else if (o.showFooter) {
      footerHtml = `<div class="et-footer">${esc(t("Click to view details ↗", "Nhấn để xem chi tiết ↗"))}</div>`;
    }
    return bodyHtml + footerHtml;
  }

  /* ---- Canonical URL Builder ---- */

  function codexSubUrl(tab, sub, id) {
    const S = shell();
    const parts = [];
    if (tab) parts.push("tab=" + encodeURIComponent(tab));
    if (sub) parts.push("sub=" + encodeURIComponent(sub));
    if (id != null && id !== "") parts.push("id=" + encodeURIComponent(String(id)));
    const rel = "codex/index.html" + (parts.length ? "#" + parts.join("&") : "");
    return S && typeof S.pageUrl === "function" ? S.pageUrl(rel) : rel;
  }

  function url(type, id) {
    const nt = normType(type);
    const S = shell();
    const sid = (id != null && id !== "") ? String(id) : "";
    const pageUrl = (rel) => (S && typeof S.pageUrl === "function") ? S.pageUrl(rel) : rel;

    switch (nt) {
      case "art":
        return S && S.codexUrl ? S.codexUrl("arts", sid) : codexSubUrl("arts", "", sid);
      case "item":
        return S && S.codexUrl ? S.codexUrl("items", sid) : codexSubUrl("items", "", sid);
      case "base":
        return codexSubUrl("items", "bases", sid);
      case "treasure":
        return codexSubUrl("items", "treasures", sid);
      case "set":
        return S && S.codexUrl ? S.codexUrl("sets", sid) : codexSubUrl("sets", "", sid);
      case "cong_phap":
        return S && S.codexUrl ? S.codexUrl("cong_phap", sid) : codexSubUrl("cong_phap", "", sid);
      case "diagram":
        return S && S.codexUrl ? S.codexUrl("formations", sid) : codexSubUrl("formations", "", sid);
      case "talisman":
        return codexSubUrl("formations", "talismans", sid);
      case "trait":
        return S && S.codexUrl ? S.codexUrl("traits", sid) : codexSubUrl("traits", "", sid);
      case "root":
        return codexSubUrl("traits", "roots", normEl(sid) || sid);
      case "perk":
        return codexSubUrl("progression", "perks", sid);
      case "mastery":
        return codexSubUrl("progression", "masteries", sid);
      case "beast":
        return S && S.codexUrl ? S.codexUrl("creatures", sid) : codexSubUrl("creatures", "", sid);
      case "insect":
        return codexSubUrl("creatures", "insects", sid);
      case "glossary":
        return S && S.codexUrl ? S.codexUrl("glossary", sid) : codexSubUrl("glossary", "", sid);
      case "tribulation":
        return S && S.codexUrl ? S.codexUrl("tribulation", sid) : codexSubUrl("tribulation", "", sid);
      case "recipe":
        return codexSubUrl("alchemy", "recipes", sid);
      case "material":
        return codexSubUrl("alchemy", "materials", sid);
      case "dao":
        return S && S.daoUrl ? S.daoUrl(sid) : pageUrl("dao/index.html" + (sid ? "#id=" + encodeURIComponent(sid) : ""));
      case "dao_node":
        return S && S.daoDoUrl ? S.daoDoUrl(sid) : pageUrl("dao-do/index.html" + (sid ? "#node=" + encodeURIComponent(sid) : ""));
      case "char":
        return S && S.charUrl ? S.charUrl(sid) : pageUrl("characters/index.html" + (sid ? "#id=" + encodeURIComponent(sid) : ""));
      case "sect":
        return S && S.sectUrl ? S.sectUrl(sid) : pageUrl("history/index.html" + (sid ? "#sect=" + encodeURIComponent(sid) : ""));
      case "place":
        return S && S.placeUrl ? S.placeUrl(sid) : pageUrl("places/index.html" + (sid ? "#id=" + encodeURIComponent(sid) : ""));
      case "effect":
        return "";
      default:
        return "";
    }
  }

  /* ---- Template Helpers ---- */

  function attrs(type, id, extra) {
    const nt = normType(type);
    if (!nt || id == null || id === "") return "";
    let out = `data-entity-type="${esc(nt)}" data-entity-id="${esc(String(id))}"`;
    if (typeof extra === "string" && extra) {
      out += ` data-entity-sub="${esc(extra)}"`;
    } else if (extra && typeof extra === "object") {
      if (extra.sub) out += ` data-entity-sub="${esc(extra.sub)}"`;
      if (extra.hint) out += ` data-entity-hint="${esc(extra.hint)}"`;
      if (extra.link) out += ` data-entity-link="1"`;
      if (extra.direct) out += ` data-entity-direct="1"`;
    }
    return out;
  }

  function linkHtml(type, id, labelHtml, opts) {
    const o = opts || {};
    const href = o.href != null ? o.href : url(type, id);
    const cls = o.className ? `entity-ref-link ${o.className}` : "entity-ref-link";
    const attrStr = attrs(type, id, { sub: o.sub, hint: o.hint, link: o.link, direct: o.direct });
    const inner = (labelHtml != null && labelHtml !== "") ? String(labelHtml) : esc(String(id || ""));
    const arrowHtml = o.arrow ? `<span class="entity-ref-arrow" aria-hidden="true">↗</span>` : "";
    const aria = o.ariaLabel ? ` aria-label="${esc(o.ariaLabel)}"` : "";

    if (!href) {
      return `<span class="${esc(cls)} is-static" tabindex="0" ${attrStr}${aria}>${inner}${arrowHtml}</span>`;
    }
    const targetAttr = o.target ? ` target="${esc(o.target)}"${o.target === "_blank" ? ' rel="noopener"' : ""}` : "";
    return `<a class="${esc(cls)}" href="${esc(href)}" ${attrStr}${targetAttr}${aria}>${inner}${arrowHtml}</a>`;
  }

  function infoBtnHtml(type, id, opts) {
    const o = opts || {};
    const href = o.href != null ? o.href : url(type, id);
    const cls = o.className ? `entity-info-btn ${o.className}` : "entity-info-btn";
    const attrStr = attrs(type, id, { sub: o.sub, hint: o.hint });
    const aria = o.ariaLabel || t("View details", "Xem chi tiết");
    const glyph = o.icon || "↗";
    if (!href) {
      return `<span class="${esc(cls)}" tabindex="0" ${attrStr} aria-label="${esc(aria)}">${esc(glyph)}</span>`;
    }
    const targetAttr = o.target ? ` target="${esc(o.target)}"${o.target === "_blank" ? ' rel="noopener"' : ""}` : "";
    return `<a class="${esc(cls)}" href="${esc(href)}" ${attrStr}${targetAttr} aria-label="${esc(aria)}">${esc(glyph)}</a>`;
  }

  /* ---- Delegated Floating Tooltip & Touch Bottom Sheet Controller ---- */

  let _el = null;
  let _activeTrigger = null;
  let _pendingTrigger = null;
  let _openTimer = null;
  let _visible = false;
  let _lastHideTs = 0;
  let _lastPointer = { x: 0, y: 0 };
  let _lastPointerType = "";
  let _lastTouchTs = 0;
  let _lastMouseTs = 0;
  let _rafId = 0;
  let _initialized = false;

  // Touch Bottom Sheet state
  let _sheetEl = null;
  let _sheetBackdropEl = null;
  let _sheetOpen = false;
  let _sheetTrigger = null;
  let _sheetMeta = null;
  let _sheetPrevFocus = null;
  let _swipeStartY = 0;
  let _swipeDeltaY = 0;
  let _swipeActive = false;
  let _swipeFromChrome = false;

  function renderLoadingHtml(type) {
    const nt = normType(type);
    const kl = KIND_LABELS[nt];
    const kindTxt = kl ? t(kl.en, kl.vi) : "";
    const msg = kindTxt
      ? t(`Loading ${kindTxt}…`, `Đang tải ${kindTxt}…`)
      : t("Loading details…", "Đang tải thông tin…");
    return `<div class="et-loading" role="status" aria-live="polite"><span class="site-loading-dot" aria-hidden="true"></span><span>${esc(msg)}</span></div>`;
  }

  function renderFallbackHtml(type, id, trigger, sub) {
    const nt = normType(type);
    const kl = KIND_LABELS[nt];
    const label = (trigger && trigger.textContent ? trigger.textContent.replace(/[↗→×]+/g, "").trim() : "") || cleanIdLabel(id);
    return renderHeader({
      iconHtml: renderIconHtml("", "道", { swatchColor: "#d9a85a" }),
      title: label,
      extraSub: sub || "",
      kindLabel: kl ? t(kl.en, kl.vi) : cleanIdLabel(nt)
    });
  }

  function ensureTooltipEl() {
    if (typeof document === "undefined" || !document.body) return null;
    if (_el && document.body.contains(_el)) return _el;
    const div = document.createElement("div");
    div.id = "siteEntityTooltip";
    div.className = "entity-tooltip";
    div.setAttribute("role", "tooltip");
    div.setAttribute("aria-hidden", "true");
    document.body.appendChild(div);
    _el = div;
    return _el;
  }

  function ensureSheetEls() {
    if (typeof document === "undefined" || !document.body) return null;
    if (_sheetEl && _sheetBackdropEl && document.body.contains(_sheetEl) && document.body.contains(_sheetBackdropEl)) {
      return { sheet: _sheetEl, backdrop: _sheetBackdropEl };
    }
    const backdrop = document.createElement("div");
    backdrop.id = "siteEntitySheetBackdrop";
    backdrop.className = "entity-sheet-backdrop";
    backdrop.setAttribute("aria-hidden", "true");
    backdrop.addEventListener("click", closeSheet);

    const sheet = document.createElement("div");
    sheet.id = "siteEntitySheet";
    sheet.className = "entity-sheet";
    sheet.setAttribute("role", "dialog");
    sheet.setAttribute("aria-modal", "true");
    sheet.setAttribute("aria-hidden", "true");
    sheet.setAttribute("aria-label", t("Entity details", "Chi tiết mục lục"));
    sheet.innerHTML = `
      <div class="entity-sheet-chrome">
        <div class="entity-sheet-handle" aria-hidden="true"></div>
        <button type="button" class="entity-sheet-close" id="siteEntitySheetClose" aria-label="${esc(t("Close", "Đóng"))}">&times;</button>
      </div>
      <div class="entity-sheet-body" id="siteEntitySheetBody"></div>
      <div class="entity-sheet-foot" id="siteEntitySheetFoot"></div>
    `;

    document.body.appendChild(backdrop);
    document.body.appendChild(sheet);

    const closeBtn = sheet.querySelector("#siteEntitySheetClose");
    if (closeBtn) closeBtn.addEventListener("click", closeSheet);

    // Swipe-down to dismiss (deltaY > 64px when body scrollTop === 0 or started on chrome)
    sheet.addEventListener("touchstart", (ev) => {
      if (!_sheetOpen || !ev.touches || ev.touches.length !== 1) return;
      const bodyEl = sheet.querySelector("#siteEntitySheetBody");
      const fromChrome = Boolean(ev.target && ev.target.closest && ev.target.closest(".entity-sheet-chrome"));
      const atTop = !bodyEl || bodyEl.scrollTop <= 0;
      _swipeFromChrome = fromChrome;
      _swipeActive = fromChrome || atTop;
      _swipeStartY = ev.touches[0].clientY;
      _swipeDeltaY = 0;
    }, { passive: true });

    sheet.addEventListener("touchmove", (ev) => {
      if (!_sheetOpen || !_swipeActive || !ev.touches || ev.touches.length !== 1) return;
      const bodyEl = sheet.querySelector("#siteEntitySheetBody");
      const dy = ev.touches[0].clientY - _swipeStartY;
      if (dy > 0 && (_swipeFromChrome || !bodyEl || bodyEl.scrollTop <= 0)) {
        _swipeDeltaY = dy;
        sheet.style.transition = "none";
        sheet.style.transform = `translateY(${Math.round(dy * 0.68)}px)`;
      } else if (dy < 0) {
        _swipeDeltaY = 0;
        sheet.style.transform = "";
        sheet.style.transition = "";
      }
    }, { passive: true });

    const finishSwipe = () => {
      if (!_swipeActive) return;
      const dragged = _swipeDeltaY;
      _swipeActive = false;
      _swipeFromChrome = false;
      _swipeDeltaY = 0;
      sheet.style.transition = "";
      sheet.style.transform = "";
      if (dragged > 64) {
        closeSheet();
      }
    };
    sheet.addEventListener("touchend", finishSwipe, { passive: true });
    sheet.addEventListener("touchcancel", finishSwipe, { passive: true });

    _sheetBackdropEl = backdrop;
    _sheetEl = sheet;
    return { sheet, backdrop };
  }

  function renderSheetFooter() {
    if (!_sheetEl || !_sheetMeta) return;
    const footEl = _sheetEl.querySelector("#siteEntitySheetFoot");
    if (!footEl) return;
    const { type, id, href, target, isDirectAction } = _sheetMeta;
    const resolvedHref = href || url(type, id);
    const closeLabel = t("Close", "Đóng");

    let primaryHtml = "";
    if (isDirectAction && _sheetTrigger) {
      primaryHtml = `<button type="button" class="btn btn-brass entity-sheet-cta" id="siteEntitySheetAction">${esc(t("Open Full Entry →", "Mở chi tiết →"))}</button>`;
    } else if (resolvedHref) {
      const targetAttr = target ? ` target="${esc(target)}"${target === "_blank" ? ' rel="noopener"' : ""}` : "";
      primaryHtml = `<a class="btn btn-brass entity-sheet-cta" id="siteEntitySheetAction" href="${esc(resolvedHref)}"${targetAttr}>${esc(t("Open Full Entry ↗", "Mở trang chi tiết ↗"))}</a>`;
    }

    footEl.innerHTML = `${primaryHtml}<button type="button" class="btn entity-sheet-dismiss" id="siteEntitySheetDismiss">${esc(closeLabel)}</button>`;

    const dismissBtn = footEl.querySelector("#siteEntitySheetDismiss");
    if (dismissBtn) dismissBtn.addEventListener("click", closeSheet);

    const actionEl = footEl.querySelector("#siteEntitySheetAction");
    if (actionEl) {
      if (isDirectAction && _sheetTrigger) {
        actionEl.addEventListener("click", () => {
          const orig = _sheetTrigger;
          closeSheet();
          if (orig && typeof orig.click === "function") {
            const hadDirect = orig.hasAttribute("data-entity-direct");
            orig.setAttribute("data-entity-direct", "1");
            try {
              orig.click();
            } finally {
              if (!hadDirect) orig.removeAttribute("data-entity-direct");
            }
          }
        });
      } else {
        actionEl.addEventListener("click", () => {
          closeSheet();
        });
      }
    }
  }

  function populateSheetContent() {
    if (!_sheetEl || !_sheetMeta) return;
    const bodyEl = _sheetEl.querySelector("#siteEntitySheetBody");
    const closeBtn = _sheetEl.querySelector("#siteEntitySheetClose");
    if (!bodyEl) return;
    if (closeBtn) closeBtn.setAttribute("aria-label", t("Close", "Đóng"));
    _sheetEl.setAttribute("aria-label", t("Entity details", "Chi tiết mục lục"));

    const { type, id, sub } = _sheetMeta;
    const html = renderHtml(type, id, { sub, showFooter: false });
    if (html) {
      bodyEl.innerHTML = html;
      renderSheetFooter();
      return;
    }

    if (needsBundleLoad(type, id)) {
      bodyEl.innerHTML = renderLoadingHtml(type);
      renderSheetFooter();
      const snapshotMeta = _sheetMeta;
      ensureBundleForType(type).then(() => {
        if (!_sheetOpen || _sheetMeta !== snapshotMeta) return;
        const loadedHtml = renderHtml(type, id, { sub, showFooter: false });
        bodyEl.innerHTML = loadedHtml || renderFallbackHtml(type, id, _sheetTrigger, sub);
        renderSheetFooter();
      });
      return;
    }

    bodyEl.innerHTML = renderFallbackHtml(type, id, _sheetTrigger, sub);
    renderSheetFooter();
  }

  function openSheet(type, id, opts) {
    if (!type || id == null || id === "") return;
    const els = ensureSheetEls();
    if (!els) return;
    hide();
    const o = opts || {};
    const trig = o.trigger || null;
    _sheetPrevFocus = (typeof document !== "undefined" && document.activeElement && document.activeElement !== document.body)
      ? document.activeElement
      : trig;
    _sheetTrigger = trig;
    _sheetMeta = {
      type,
      id: String(id),
      sub: o.sub || "",
      href: o.href || "",
      target: o.target || "",
      isDirectAction: Boolean(o.isDirectAction)
    };
    _sheetOpen = true;
    els.sheet.setAttribute("data-et-type", normType(type));
    els.sheet.setAttribute("aria-hidden", "false");
    els.backdrop.setAttribute("aria-hidden", "false");
    els.backdrop.classList.add("open");
    els.sheet.classList.add("open");
    if (document.body) document.body.classList.add("sheet-open");

    const bodyEl = els.sheet.querySelector("#siteEntitySheetBody");
    if (bodyEl) bodyEl.scrollTop = 0;

    populateSheetContent();

    const closeBtn = els.sheet.querySelector("#siteEntitySheetClose");
    if (closeBtn) setTimeout(() => closeBtn.focus(), 10);
  }

  function openSheetForTrigger(trigger) {
    if (!trigger) return;
    const type = trigger.getAttribute("data-entity-type");
    const id = trigger.getAttribute("data-entity-id");
    if (!type || id == null || id === "") return;
    const sub = trigger.getAttribute("data-entity-sub") || "";
    const isLink = trigger.tagName === "A";
    const href = isLink ? (trigger.getAttribute("href") || "") : "";
    const target = isLink ? (trigger.getAttribute("target") || "") : "";
    const isJump = trigger.hasAttribute("data-jump") || (!isLink && trigger.tagName === "BUTTON");
    openSheet(type, id, {
      trigger,
      sub,
      href,
      target,
      isDirectAction: isJump
    });
  }

  function closeSheet() {
    if (!_sheetOpen) return;
    _sheetOpen = false;
    if (_sheetEl) {
      _sheetEl.classList.remove("open");
      _sheetEl.setAttribute("aria-hidden", "true");
      _sheetEl.style.transform = "";
      _sheetEl.style.transition = "";
    }
    if (_sheetBackdropEl) {
      _sheetBackdropEl.classList.remove("open");
      _sheetBackdropEl.setAttribute("aria-hidden", "true");
    }
    if (typeof document !== "undefined" && document.body) {
      document.body.classList.remove("sheet-open");
    }
    const prev = _sheetPrevFocus;
    _sheetPrevFocus = null;
    _sheetTrigger = null;
    _sheetMeta = null;
    if (prev && typeof prev.focus === "function" && typeof document !== "undefined" && document.body && document.body.contains(prev)) {
      prev.focus();
    }
  }

  function isTouchInteraction(ev) {
    const now = Date.now();
    if (ev && ev.pointerType === "touch") return true;
    if (_lastPointerType === "touch" && (now - _lastTouchTs < 1200)) return true;
    if (_lastPointerType === "mouse" && (now - _lastMouseTs < 800)) return false;
    if (typeof global.matchMedia === "function" && global.matchMedia("(hover: none)").matches) return true;
    return false;
  }

  function positionAtPoint(x, y) {
    const el = _el;
    if (!el || !_visible) return;
    const vw = global.innerWidth || document.documentElement.clientWidth || 1280;
    const vh = global.innerHeight || document.documentElement.clientHeight || 800;
    const rect = el.getBoundingClientRect();
    const w = rect.width || 320;
    const h = rect.height || 140;

    let left = x + CURSOR_OFFSET;
    let top = y + CURSOR_OFFSET;

    if (left + w > vw - VIEWPORT_MARGIN) {
      left = x - w - CURSOR_OFFSET;
    }
    if (top + h > vh - VIEWPORT_MARGIN) {
      top = y - h - CURSOR_OFFSET;
    }

    left = Math.max(VIEWPORT_MARGIN, Math.min(vw - w - VIEWPORT_MARGIN, left));
    top = Math.max(VIEWPORT_MARGIN, Math.min(vh - h - VIEWPORT_MARGIN, top));

    el.style.left = Math.round(left) + "px";
    el.style.top = Math.round(top) + "px";
  }

  function positionAtRect(anchorRect) {
    const el = _el;
    if (!el || !_visible || !anchorRect) return;
    const vw = global.innerWidth || document.documentElement.clientWidth || 1280;
    const vh = global.innerHeight || document.documentElement.clientHeight || 800;
    const rect = el.getBoundingClientRect();
    const w = rect.width || 320;
    const h = rect.height || 140;

    let left = anchorRect.left;
    let top = anchorRect.bottom + 8;

    if (top + h > vh - VIEWPORT_MARGIN) {
      top = anchorRect.top - h - 8;
    }
    if (left + w > vw - VIEWPORT_MARGIN) {
      left = anchorRect.right - w;
    }

    left = Math.max(VIEWPORT_MARGIN, Math.min(vw - w - VIEWPORT_MARGIN, left));
    top = Math.max(VIEWPORT_MARGIN, Math.min(vh - h - VIEWPORT_MARGIN, top));

    el.style.left = Math.round(left) + "px";
    el.style.top = Math.round(top) + "px";
  }

  function showForTrigger(trigger, mode) {
    if (!trigger) return;
    const type = trigger.getAttribute("data-entity-type");
    const id = trigger.getAttribute("data-entity-id");
    if (!type || id == null || id === "") return;

    const sub = trigger.getAttribute("data-entity-sub") || "";
    const hint = trigger.getAttribute("data-entity-hint") || "";
    const isLink = trigger.tagName === "A" || trigger.getAttribute("data-entity-link") === "1";

    const html = renderHtml(type, id, { sub, hint, showFooter: isLink });
    const needLoad = !html && needsBundleLoad(type, id);
    if (!html && !needLoad) {
      hide();
      return;
    }

    const el = ensureTooltipEl();
    if (!el) return;

    el.innerHTML = html || renderLoadingHtml(type);
    el.setAttribute("data-et-type", normType(type));
    el.setAttribute("aria-hidden", "false");
    el.classList.add("is-visible");
    _activeTrigger = trigger;
    _pendingTrigger = null;
    _visible = true;

    const reposition = () => {
      if (mode === "focus") {
        positionAtRect(trigger.getBoundingClientRect());
      } else {
        positionAtPoint(_lastPointer.x, _lastPointer.y);
      }
    };
    reposition();

    if (needLoad) {
      ensureBundleForType(type).then(() => {
        if (!_visible || _activeTrigger !== trigger) return;
        const loadedHtml = renderHtml(type, id, { sub, hint, showFooter: isLink });
        if (!loadedHtml) {
          hide();
          return;
        }
        el.innerHTML = loadedHtml;
        reposition();
      });
    }
  }

  function hide() {
    if (_openTimer) {
      clearTimeout(_openTimer);
      _openTimer = null;
    }
    if (_rafId && typeof cancelAnimationFrame === "function") {
      cancelAnimationFrame(_rafId);
      _rafId = 0;
    }
    _pendingTrigger = null;
    _activeTrigger = null;
    if (_visible) {
      _visible = false;
      _lastHideTs = Date.now();
    }
    if (_el) {
      _el.classList.remove("is-visible");
      _el.setAttribute("aria-hidden", "true");
    }
  }

  function findTrigger(node) {
    if (!node || typeof node.closest !== "function") return null;
    return node.closest("[data-entity-type][data-entity-id]");
  }

  function onPointerOver(ev) {
    if (ev.pointerType === "touch") return;
    const trig = findTrigger(ev.target);
    if (!trig) return;
    if (trig === _activeTrigger && _visible) return;

    _lastPointer.x = ev.clientX;
    _lastPointer.y = ev.clientY;

    if (_openTimer) {
      clearTimeout(_openTimer);
      _openTimer = null;
    }

    const immediate = _visible || (Date.now() - _lastHideTs <= SWITCH_GRACE_MS);
    if (immediate) {
      showForTrigger(trig, "pointer");
    } else {
      _pendingTrigger = trig;
      _openTimer = setTimeout(() => {
        _openTimer = null;
        if (_pendingTrigger === trig) {
          showForTrigger(trig, "pointer");
        }
      }, HOVER_DELAY_MS);
    }
  }

  function onPointerMove(ev) {
    if (ev.pointerType === "touch") return;
    _lastPointer.x = ev.clientX;
    _lastPointer.y = ev.clientY;
    if (!_visible || !_activeTrigger) return;
    if (_rafId) return;
    if (typeof requestAnimationFrame === "function") {
      _rafId = requestAnimationFrame(() => {
        _rafId = 0;
        positionAtPoint(_lastPointer.x, _lastPointer.y);
      });
    } else {
      positionAtPoint(_lastPointer.x, _lastPointer.y);
    }
  }

  function onPointerOut(ev) {
    const leaving = findTrigger(ev.target);
    if (!leaving) return;
    const entering = findTrigger(ev.relatedTarget);
    if (entering === leaving) return;
    if (leaving === _activeTrigger || leaving === _pendingTrigger) {
      hide();
    }
  }

  function onFocusIn(ev) {
    const now = Date.now();
    if (_lastPointerType === "touch" && (now - _lastTouchTs < 1200)) return;
    if (typeof global.matchMedia === "function" && global.matchMedia("(hover: none)").matches) {
      try {
        if (!ev.target || !ev.target.matches || !ev.target.matches(":focus-visible")) return;
      } catch (_) {
        return;
      }
    }
    const trig = findTrigger(ev.target);
    if (!trig) return;
    if (_openTimer) {
      clearTimeout(_openTimer);
      _openTimer = null;
    }
    showForTrigger(trig, "focus");
  }

  function onFocusOut(ev) {
    const leaving = findTrigger(ev.target);
    if (!leaving) return;
    const entering = findTrigger(ev.relatedTarget);
    if (entering === leaving) return;
    if (leaving === _activeTrigger || leaving === _pendingTrigger) {
      hide();
    }
  }

  function onKeyDown(ev) {
    if (ev.key === "Escape") {
      if (_sheetOpen) {
        ev.stopPropagation();
        closeSheet();
        return;
      }
      if (_visible || _openTimer) {
        hide();
      }
    }
  }

  function onScroll() {
    if (_visible || _openTimer) hide();
  }

  function onPointerDown(ev) {
    if (ev && ev.pointerType) {
      _lastPointerType = ev.pointerType;
      if (ev.pointerType === "touch") _lastTouchTs = Date.now();
      else if (ev.pointerType === "mouse") _lastMouseTs = Date.now();
    }
    if (_visible || _openTimer) hide();
  }

  function onClickCapture(ev) {
    if (!ev || ev.defaultPrevented) return;
    if (ev.metaKey || ev.ctrlKey || ev.shiftKey || ev.altKey) return;
    if (!isTouchInteraction(ev)) return;
    const trig = findTrigger(ev.target);
    if (!trig) return;
    if (trig.getAttribute("data-entity-direct") === "1") return;
    if (
      trig.classList.contains("char-card") ||
      trig.classList.contains("card") ||
      (trig.closest && trig.closest(".site-nav, .site-drawer, .entity-sheet"))
    ) {
      return;
    }
    const type = trig.getAttribute("data-entity-type");
    const id = trig.getAttribute("data-entity-id");
    if (!type || id == null || id === "") return;
    if (!canResolve(type, id) && !bundleKeyForType(type)) return;

    ev.preventDefault();
    ev.stopPropagation();
    openSheetForTrigger(trig);
  }

  function initListeners() {
    if (_initialized || typeof document === "undefined") return;
    _initialized = true;
    document.addEventListener("pointerover", onPointerOver, true);
    document.addEventListener("pointermove", onPointerMove, { passive: true });
    document.addEventListener("pointerout", onPointerOut, true);
    document.addEventListener("pointerdown", onPointerDown, true);
    document.addEventListener("click", onClickCapture, true);
    document.addEventListener("focusin", onFocusIn, true);
    document.addEventListener("focusout", onFocusOut, true);
    document.addEventListener("scroll", onScroll, true);
    document.addEventListener("keydown", onKeyDown, true);
    if (typeof global.addEventListener === "function") {
      global.addEventListener("blur", hide);
      global.addEventListener("site:langchange", () => {
        if (_visible && _activeTrigger) {
          showForTrigger(_activeTrigger, "pointer");
        }
        if (_sheetOpen) {
          populateSheetContent();
        }
      });
    }
  }

  if (typeof document !== "undefined") {
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", initListeners, { once: true });
    } else {
      initListeners();
    }
  }

  /* ---- Export Public API ---- */

  global.EntityTooltip = {
    url,
    attrs,
    linkHtml,
    infoBtnHtml,
    renderHtml,
    canResolve,
    ensureBundleForType,
    openSheet,
    closeSheet,
    refreshIndexes,
    hide
  };
})(typeof window !== "undefined" ? window : globalThis);
