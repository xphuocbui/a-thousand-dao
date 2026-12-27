/**
 * Wave 19 Lane `8B` (`apps/web` 24 Windows) regression suite (`RC19-8B-01..07`).
 *
 * Covers every P2, `[VISUAL]`, and `[UX]` fix in:
 * `character`, `refining`, `market`, `barter`, `inventory`, `auction`,
 * `news`, `quests`, `wiki`, and `provinces`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const publicAssetExists = (urlPath: string): boolean => {
  const rel = urlPath.replace(/^\/+/, "");
  return fs.existsSync(path.join(REPO_ROOT, rel));
};

const { formatCongPhapSlotLabel, isCongPhapSlotFilled } = await import(
  "../src/ui/windows/character/character_helpers.js"
);
const { resolveItemIconUrl } = await import("../src/ui/windows/market/market_helpers.js");
const { formatNewsCategoryLabel } = await import("../src/ui/windows/news/news_helpers.js");
const { TIE_GLOSSARY_SLUGS, resolveWikiEntryIcon } = await import(
  "../src/ui/windows/wiki/wiki_helpers.js"
);
const { fold } = await import("../src/l10n/text_norm.js");
const { uiText } = await import("../src/ui/components/panel_styles.js");

function extractExportedFunction<T>(relPath: string[], fnName: string, deps: Record<string, unknown>): T {
  const src = readWin(...relPath);
  const start = src.indexOf(`export function ${fnName}`);
  assert.ok(start >= 0, `Missing exported function ${fnName} in ${relPath.join("/")}`);
  let braceDepth = 0;
  let bodyStarted = false;
  let end = -1;
  for (let i = start; i < src.length; i += 1) {
    const ch = src[i];
    if (ch === "{") {
      braceDepth += 1;
      bodyStarted = true;
    } else if (ch === "}" && bodyStarted) {
      braceDepth -= 1;
      if (braceDepth === 0) {
        end = i + 1;
        break;
      }
    }
  }
  assert.ok(end > start, `Could not parse body of ${fnName}`);
  const snippet = src.slice(start, end).replace(/^export\s+/, "");
  const js = ts.transpileModule(snippet, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext },
  }).outputText;
  const argNames = Object.keys(deps);
  const argVals = Object.values(deps);
  return new Function(...argNames, `${js}\nreturn ${fnName};`)(...argVals) as T;
}

describe("Wave 19 Lane 8B — apps/web 24 Windows (RC19-8B-01..07)", () => {
  it("rc19_8b_01_character_cong_phap_empty_slots_count_localize_and_label_1based", () => {
    // Strictly checks (tech_id ?? "").trim().length > 0 — ignores Rust's "Empty" placeholder name.
    assert.equal(isCongPhapSlotFilled({ tech_id: "cp_thai_bach" }), true);
    assert.equal(isCongPhapSlotFilled({ tech_id: "  cp_hoa  " }), true);
    assert.equal(isCongPhapSlotFilled({ tech_id: null }), false);
    assert.equal(isCongPhapSlotFilled({ tech_id: "" }), false);
    assert.equal(isCongPhapSlotFilled({ tech_id: "   " }), false);

    // 1-based Aux numbering across EN/VI/ZH
    assert.equal(formatCongPhapSlotLabel("main", "en"), "Main");
    assert.equal(formatCongPhapSlotLabel("main", "vi"), "Chính");
    assert.equal(formatCongPhapSlotLabel("main", "zh_CN"), "主修");
    assert.equal(formatCongPhapSlotLabel("second", "en"), "Second");
    assert.equal(formatCongPhapSlotLabel("second", "vi"), "Song tu");
    assert.equal(formatCongPhapSlotLabel("second", "zh_CN"), "副主修");
    assert.equal(formatCongPhapSlotLabel("aux:0", "en"), "Aux 1");
    assert.equal(formatCongPhapSlotLabel("aux:1", "en"), "Aux 2");
    assert.equal(formatCongPhapSlotLabel("aux:0", "vi"), "Phụ 1");
    assert.equal(formatCongPhapSlotLabel("aux:1", "zh_CN"), "辅修 2");

    // Verify all 3 Character views wire the shared helpers and suppress L0/L1 on empty slots
    const overviewSrc = readWin("character", "CharacterOverviewCongPhapCard.tsx");
    assert.match(overviewSrc, /isCongPhapSlotFilled/);
    assert.match(overviewSrc, /formatCongPhapSlotLabel/);
    assert.doesNotMatch(overviewSrc, /s\.name\.trim\(\)\.length > 0/);
    assert.match(overviewSrc, /"Empty",\s*"Trống",\s*"空槽"/);

    const bioSrc = readWin("character", "CharacterBiographyTab.tsx");
    assert.match(bioSrc, /isCongPhapSlotFilled/);
    assert.match(bioSrc, /formatCongPhapSlotLabel/);
    assert.match(bioSrc, /\{hasManual && \(\s*<span[^>]*>\s*L\{Math\.max\(1, slot\.layer\)\}/);
    assert.match(bioSrc, /data\.cong_phap\.filter\(isCongPhapSlotFilled\)\.length/);

    const editorSrc = readWin("character", "CharacterCongPhapEditor.tsx");
    assert.match(editorSrc, /isCongPhapSlotFilled/);
    assert.match(editorSrc, /formatCongPhapSlotLabel/);
    assert.match(editorSrc, /\{hasManual && slot\.layer > 0 &&/);
    assert.doesNotMatch(editorSrc, /humanizeSlug\(slot\.slot\)/);
  });

  it("rc19_8b_02_alchemy_recipes_show_known_locked_never_base_shape", () => {
    const src = readWin("refining", "RefiningRecipesTab.tsx");
    const alchemySrc = readWin("refining", "RefiningAlchemyTab.tsx");
    const alchemyIdx = alchemySrc.indexOf("Alchemy Cauldron Recipes");
    assert.ok(alchemyIdx > 0, "RefiningAlchemyTab must render dedicated Alchemy Cauldron Recipes branch");
    const alchemyBranch = alchemySrc.slice(alchemyIdx);
    assert.equal(alchemyBranch.includes("Base Shape"), false, "Alchemy recipes must never label rows Base Shape");
    assert.match(alchemyBranch, /rec\.known\s*\?\s*uiText\(lang,\s*"Known",\s*"Đã học"[^)]*\)\s*:\s*uiText\(lang,\s*"Locked",\s*"Chưa học"[^)]*\)/);
    // Still routes forge vs named_forge correctly
    assert.match(src, /op: isNamedBlueprintRow \? "named_forge" : "custom_forge"/);
  });

  it("rc19_8b_03_market_gear_pavilion_shadow_barter_inventory_icons_avoid_manual_and_opaque_id_collisions", () => {
    // "artifact" must NOT match manual icon (`cong_phap_kim.png`)
    assert.equal(resolveItemIconUrl("artifact", "Huyền Thiết Kiếm"), "/assets/icons/items/artifact_phi_kiem.png");
    assert.equal(resolveItemIconUrl("artifact", "Thanh Vân Đạo Bào"), "/assets/icons/items/artifact_dao_bao.png");
    assert.equal(resolveItemIconUrl("artifact", "Bạch Ngọc Bội"), "/assets/icons/items/artifact_ngoc_boi.png");
    assert.equal(resolveItemIconUrl("artifact", "Tử Kim Nhẫn"), "/assets/icons/items/artifact_nhan.png");
    assert.equal(resolveItemIconUrl("artifact", "Trúc Tiêu"), "/assets/icons/items/artifact_tien_tieu.png");
    // True arts/manuals still resolve to manual icon
    assert.equal(resolveItemIconUrl("art", "Kiếm Quyết"), "/assets/icons/items/cong_phap_kim.png");
    assert.equal(resolveItemIconUrl("combat_art", "Hỏa Cầu"), "/assets/icons/items/cong_phap_kim.png");
    assert.equal(resolveItemIconUrl("cong_phap", "Thái Bạch"), "/assets/icons/items/cong_phap_kim.png");

    // Verify every window caller guards against opaque i<N> / lot_ IDs and falls back to item name
    const opaquePattern = /\^?\(\?:i\\d\+\|lot_\)\/i/;
    const inlineCallers = [
      ["market", "MarketNetworkTabs.tsx"],
      ["market", "MarketShadowDeskTab.tsx"],
      ["barter", "BarterSideColumn.tsx"],
      ["inventory", "inventory_helpers.ts"],
      ["auction", "AuctionConsignBar.tsx"],
    ];
    for (const segs of inlineCallers) {
      const text = readWin(...segs);
      assert.match(text, opaquePattern, `${segs.join("/")} must guard opaque i<N>/lot_ IDs`);
      assert.match(text, /\.name/, `${segs.join("/")} must fall back to item name`);
    }
    for (const segs of [
      ["inventory", "InventoryDetailPane.tsx"],
      ["inventory", "InventoryEquipmentStrip.tsx"],
    ]) {
      assert.match(readWin(...segs), /resolveInventoryIconKey\(/, `${segs.join("/")} must guard opaque IDs via resolveInventoryIconKey`);
    }
    const marketHelpers = readWin("market", "market_helpers.ts");
    assert.doesNotMatch(marketHelpers, /k\.includes\("art"\)/);
  });

  it("rc19_8b_04_news_row_badges_normalize_story_ids_and_localize_en_vi_zh", () => {
    // Template story/event IDs normalize to localized "Personal" (v1 12_news.png parity)
    assert.equal(formatNewsCategoryLabel("st_a7o_03_4", "en"), "Personal");
    assert.equal(formatNewsCategoryLabel("st_a7o_03_4", "vi"), "Cá nhân");
    assert.equal(formatNewsCategoryLabel("st_a7o_03_4", "zh_CN"), "个人");
    assert.equal(formatNewsCategoryLabel("ev_road_ambush", "en"), "Personal");
    assert.equal(formatNewsCategoryLabel("EV_MARKET_BOOM", "vi"), "Cá nhân");
    assert.equal(formatNewsCategoryLabel("", "zh_CN"), "个人");

    // Standard categories localized across EN/VI/ZH
    assert.equal(formatNewsCategoryLabel("war", "en"), "War");
    assert.equal(formatNewsCategoryLabel("war", "vi"), "Chiến sự");
    assert.equal(formatNewsCategoryLabel("war", "zh_CN"), "战事");
    assert.equal(formatNewsCategoryLabel("breakthrough", "vi"), "Đột phá");
    assert.equal(formatNewsCategoryLabel("tie_end", "en"), "Bond Ended");
    assert.equal(formatNewsCategoryLabel("sect_schism", "zh_CN"), "宗门分裂");
    assert.equal(formatNewsCategoryLabel("hermit_inheritance", "vi"), "Truyền thừa");
    assert.equal(formatNewsCategoryLabel("death", "zh_CN"), "陨落");
    assert.equal(formatNewsCategoryLabel("relic", "en"), "Relic");
    assert.equal(formatNewsCategoryLabel("era", "vi"), "Kỷ nguyên");
    assert.equal(formatNewsCategoryLabel("personal", "zh_CN"), "个人");
    assert.equal(formatNewsCategoryLabel("world", "vi"), "Thế giới");

    const newsCard = readWin("news", "NewsRowCard.tsx");
    assert.match(newsCard, /formatNewsCategoryLabel\(row\.category,\s*lang\)/);
    assert.doesNotMatch(newsCard, /humanizeSlug\(row\.category\)/);
  });

  it("rc19_8b_05_quest_action_banner_displays_localized_title_never_raw_quest_id", () => {
    const formatQuestActionBanner = extractExportedFunction<
      (action: "accept" | "stage" | "mission" | "deliver" | "abandon", title: string | undefined, raw: string, lang: string) => string
    >(["quests", "route.tsx"], "formatQuestActionBanner", { uiText });

    const rawAccept = "accept q_qt_ordinary_talisman_ward_4806_7 -> active (stage 0)";
    assert.equal(
      formatQuestActionBanner("accept", "Talisman Ward Commission", rawAccept, "en"),
      "Accepted: Talisman Ward Commission",
    );
    assert.equal(
      formatQuestActionBanner("accept", "Ủy thác Phù Lục", rawAccept, "vi"),
      "Đã nhận: Ủy thác Phù Lục",
    );
    assert.equal(
      formatQuestActionBanner("deliver", "护符委托", "deliver q_123 -> done (stage 2)", "zh_CN"),
      "已交付：护符委托",
    );
    assert.equal(
      formatQuestActionBanner("stage", "Patrol Ridge", "stage q_9 -> active (stage 1)", "en"),
      "Advanced: Patrol Ridge",
    );
    assert.equal(
      formatQuestActionBanner("abandon", "Herb Run", "", "en"),
      "Abandoned: Herb Run",
    );
    // Clean localized prose passes through untouched
    assert.equal(
      formatQuestActionBanner("deliver", "Herb Run", "Rewarded 45 Spirit Stones.", "en"),
      "Rewarded 45 Spirit Stones.",
    );

    const questRoute = readWin("quests", "route.tsx");
    assert.match(questRoute, /onAccept=\{\(id\) => void runQuestAction\(id, "accept", offer\.title\)\}/);
    assert.match(questRoute, /onDeliver=\{\(id\) => void runQuestAction\(id, "deliver", q\.title\)\}/);
    assert.match(questRoute, /onAdvance=\{\(id\) => void runQuestAction\(id, "stage", q\.title\)\}/);
    assert.match(questRoute, /onAbandon=\{\(id\) => void runQuestAction\(id, "abandon", q\.title\)\}/);
  });

  it("rc19_8b_06_wiki_term_chips_use_30px_sockets_and_distinct_verified_icons", () => {
    const wikiRoute = readWin("wiki", "route.tsx");
    assert.match(wikiRoute, /wikiIconSocketStyle\(44\)/);
    assert.match(wikiRoute, /width=\{38\}\s+height=\{38\}/);

    const highVisTerms = [
      "thien_dinh", "tu_dinh", "canh_gioi", "linh_can", "phap_bao",
      "cong_phap", "luyen_bao", "luyen_dan", "tran_phap", "phu_luc",
      "khi_huyet", "linh_luc", "than_thuc", "co_duyen", "ky_ngo",
    ];
    for (const slug of highVisTerms) {
      const icon = resolveWikiEntryIcon(
        { slug: `term/${slug}`, category: "glossary", title: slug, body_markup: "" },
        "terms",
      );
      assert.notEqual(icon, "/assets/icons/ui/win_wiki.png", `${slug} must not fall back to win_wiki.png`);
      assert.ok(publicAssetExists(icon), `Missing wiki icon file on disk: ${icon}`);
    }

    // Tie glossary entries must span >= 5 distinct verified tie icons instead of collapsing to friend.png
    const tieIcons = new Set<string>();
    for (const slug of TIE_GLOSSARY_SLUGS) {
      const icon = resolveWikiEntryIcon(
        { slug: `term/${slug}`, category: "glossary", title: slug, body_markup: "" },
        "ties",
      );
      assert.ok(icon.startsWith("/assets/icons/ties/"), `Expected ties icon for ${slug}, got ${icon}`);
      assert.ok(publicAssetExists(icon), `Missing tie icon file on disk: ${icon}`);
      tieIcons.add(icon);
    }
    assert.ok(tieIcons.size >= 5, `Expected >= 5 distinct tie icons, got ${tieIcons.size}`);
  });

  it("rc19_8b_07_provinces_jump_input_resolves_names_and_v_ids", () => {
    const resolveProvinceJumpInput = extractExportedFunction<
      (raw: string, cells: readonly { id: number; name: string }[]) => string | null
    >(["provinces", "ProvincePlacesTab.tsx"], "resolveProvinceJumpInput", { fold });

    const cells = [
      { id: 1, name: "Hạc Đình Châu" },
      { id: 42, name: "Thiên Tuyền" },
      { id: 108, name: "Thanh Lâm Châu" },
      { id: 109, name: "Thanh Vân Châu" },
      { id: 255, name: "Bắc Hải Đạo" },
    ];

    assert.equal(resolveProvinceJumpInput("v42", cells), "v42");
    assert.equal(resolveProvinceJumpInput(" V108 ", cells), "v108");
    assert.equal(resolveProvinceJumpInput("Thiên Tuyền", cells), "v42");
    assert.equal(resolveProvinceJumpInput("thien tuyen", cells), "v42");
    assert.equal(resolveProvinceJumpInput("bac hai", cells), "v255");
    assert.equal(resolveProvinceJumpInput("Hạc Đình", cells), "v1");
    assert.equal(resolveProvinceJumpInput("Thanh", cells), null); // ambiguous prefix
    assert.equal(resolveProvinceJumpInput("   ", cells), null);
    assert.equal(resolveProvinceJumpInput("nonexistent", cells), null);

    const provRoute = readWin("provinces", "route.tsx");
    assert.match(provRoute, /"provinces_jump_index"/);
    assert.match(provRoute, /kind:\s*"map_snapshot",\s*lens:\s*"sect_realms"/);
    assert.match(provRoute, /<datalist id="province-jump-options">/);
    assert.match(provRoute, /resolveProvinceJumpInput/);
  });
});
