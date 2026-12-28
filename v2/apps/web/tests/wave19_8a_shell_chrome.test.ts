/**
 * Wave 19 Stage S1 Lane `8A` Regression Test Suite (`RC19-8A-01..07`).
 * Covers mandatory P1 `RC19-8A-01`, P2 functional fixes `RC19-8A-02..05`,
 * `[VISUAL]` P2 fixes `RC19-8A-06..07`, and hard Lane 8A hygiene guardrails.
 * Pure Node test runner (`node --experimental-strip-types --test`), strict LF.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { ItemCardDto, PendingModalPayload } from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const assetDiskPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));

const {
  dispatchObserverHotkey,
  resolveObserverMapHotkey,
} = await import("../src/ui/hud/shell_hotkeys_helpers.js");
const { routeEsc } = await import("../src/ui/shell/esc_router.js");
const { formatLocaleSwitchStatus } = await import("../src/ui/hud/use_world_session.js");
const { resolveItemIcon } = await import("../src/ui/components/asset_resolvers.js");
const { ItemCardView } = await import("../src/ui/components/ItemCardView.js");
const {
  formatCleanAckToast,
  mercyActionFallback,
} = await import("../src/ui/overlays/event_modal_helpers.js");
const { EventChoicesList } = await import("../src/ui/overlays/EventModalSections.js");
const { ObserverWorldPulseDock } = await import("../src/ui/hud/ObserverHudSuite.js");

function makeSampleArtifact(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "i4201",
    name: "An Hồn Thương",
    kind: "artifact",
    template_id: null,
    element: "kim",
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 320,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: ["+14% Attack"],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: true,
    fence_eligible: true,
    consign_eligible: true,
    charges: null,
    max_charges: null,
    appraised_lt: 320,
    lost: false,
    planted: false,
    is_bt: false,
    tier: 2,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 19 Lane 8A Shell, Hotkeys, Session, Components & Overlays (RC19-8A-01..07)", () => {
  it("rc19_8a_01_observer_peek_blocks_dot_enter_space_without_latching_running", () => {
    // 1. Runtime dispatch helper emits canonical `ttd:observer-hotkey` payloads for `.`, `Enter`, and `Space`.
    const dispatched: Array<{ type: string; detail?: unknown }> = [];
    const prevWin = (globalThis as { window?: unknown }).window;
    try {
      (globalThis as { window?: unknown }).window = {
        dispatchEvent: (ev: { type: string; detail?: unknown }) => {
          dispatched.push(ev);
          return true;
        },
      };
      dispatchObserverHotkey({ type: "step" });
      dispatchObserverHotkey({ type: "toggle_run" });
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }
    assert.equal(dispatched.length, 2);
    assert.equal(dispatched[0]?.type, "ttd:observer-hotkey");
    assert.deepEqual(dispatched[0]?.detail, { type: "step" });
    assert.equal(dispatched[1]?.type, "ttd:observer-hotkey");
    assert.deepEqual(dispatched[1]?.detail, { type: "toggle_run" });
    assert.deepEqual(resolveObserverMapHotkey(".", true), { type: "step" });

    // 2. App.tsx forwards `observerPeek: isObserverPeek` to `useShellHotkeys`.
    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes("observerPeek: isObserverPeek"));

    // 3. `use_shell_hotkeys.ts` guards `.`, `Enter`, and `Space` in Observer Peek without calling `onEndTurn` or latching `observerRunning`.
    const hotkeysSrc = readSrc("ui/hud/use_shell_hotkeys.ts");
    assert.equal(
      hotkeysSrc.includes("s.onObserverStep ?? s.onEndTurn"),
      false,
      "`.` hotkey must not fall back to s.onEndTurn and bypass HudOverlaysMount peek guard",
    );
    assert.ok(hotkeysSrc.includes('if (s.observerPeek && !s.observerRunning) dispatchObserverHotkey({ type: "toggle_run" });'));
    assert.ok(hotkeysSrc.includes('if (s.observerPeek) dispatchObserverHotkey({ type: "step" });'));
    assert.ok(hotkeysSrc.includes("setObserverRunning(!s.observerRunning)"));

    // 4. `HudOverlaysMount.tsx` & `observer_hud_effects.ts` enforce read-only toast on `step` & `toggle_run`.
    const mountSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    const obsEffectsSrc = readSrc("ui/overlays/observer_hud_effects.ts");
    assert.ok(
      mountSrc.includes("[isObserverPeek, observerRunning, onSetObserverRunning]"),
      "peek guard useEffect must include observerRunning so running can never latch true in Observer Peek",
    );
    const toggleRunIdx = obsEffectsSrc.indexOf('action.type === "toggle_run"');
    assert.ok(toggleRunIdx > 0, "observer_hud_effects must handle toggle_run observer hotkey");
    const toggleRunSlice = obsEffectsSrc.slice(toggleRunIdx, toggleRunIdx + 220);
    assert.ok(toggleRunSlice.includes("if (s.isObserverPeek) { notifyObserverPeekReadOnly(s.lang); return; }"));

    // 5. Because `observerRunning` stays false in Observer Peek, Escape opens Game Menu rather than being swallowed by `"stop"`.
    assert.equal(routeEsc({ running: false }), "menu");
  });

  it("rc19_8a_02_stale_hud_error_clears_on_post_command_ok_and_world_reset", () => {
    const sessionSrc = readSrc("ui/hud/use_world_session.ts");

    const resetStart = sessionSrc.indexOf("const resetWorldCaches = useCallback(");
    const resetEnd = sessionSrc.indexOf("}, []);", resetStart);
    assert.ok(resetStart > 0 && resetEnd > resetStart);
    const resetBody = sessionSrc.slice(resetStart, resetEnd);
    assert.ok(
      resetBody.includes("setErrorMessage(null);"),
      "resetWorldCaches must clear stale HudErrorBanner errorMessage",
    );

    const postStart = sessionSrc.indexOf("const postCommand = useCallback(");
    const postEnd = sessionSrc.indexOf("postCommandRef.current = postCommand;", postStart);
    assert.ok(postStart > 0 && postEnd > postStart);
    const postBody = sessionSrc.slice(postStart, postEnd);
    const errGuardIdx = postBody.indexOf('if (reply.kind === "error" || reply.kind === "sim_fault") return reply;');
    const clearIdx = postBody.indexOf("setErrorMessage(null);");
    assert.ok(
      errGuardIdx > 0 && clearIdx > errGuardIdx,
      "postCommand must clear stale errorMessage strictly after checking non-error reply completion",
    );
  });

  it("rc19_8a_03_item_card_fallback_and_an_hon_thuong_spear_icon_precedence", () => {
    // 1. Weapon/base noun precedence beats diacritic-stripped `an` and `bao`.
    const cases: ReadonlyArray<readonly [string, string, string]> = [
      ["An Hồn Thương", "artifact", "/assets/icons/items/artifact_thuong.png"],
      ["Canh Kim An Hồn Thương", "artifact", "/assets/icons/items/artifact_thuong.png"],
      ["An Hồn Cung", "artifact", "/assets/icons/items/artifact_cung.png"],
      ["An Hồn Kiếm", "artifact", "/assets/icons/items/artifact_phi_kiem.png"],
      ["Bảo Kiếm", "artifact", "/assets/icons/items/artifact_phi_kiem.png"],
      ["Xích Diễm An Hồn Búa Rèn", "artifact", "/assets/icons/items/artifact_bua_ren.png"],
      ["Huyền Thủy An Hồn Chuông Rong", "artifact", "/assets/icons/items/artifact_chuong_rong.png"],
      ["Canh Kim An Hồn Kéo Cắt", "artifact", "/assets/icons/items/artifact_keo_cat.png"],
      ["Fan of the Morning Sun (Triêu Dương Phiến)", "artifact", "/assets/icons/items/artifact_phien.png"],
      ["Seven-Star Array Flag (Thất Tinh Trận Kỳ)", "artifact", "/assets/icons/items/artifact_ky.png"],
      ["Startled Goose Hairpin (Kinh Hồng Trâm)", "artifact", "/assets/icons/items/artifact_cham.png"],
      ["Undying Ember Lantern (Bất Diệt Tàn Đăng)", "artifact", "/assets/icons/items/artifact_dang.png"],
      ["Anchor of the First Fleet (Sơ Hạm Mao)", "artifact", "/assets/icons/items/artifact_mao.png"],
      ["Huyền Thủy Cuồng Công Côn", "artifact", "/assets/icons/items/artifact_con.png"],
      ["Heartbeat of Heaven Drum (Thiên Tâm Lôi Cổ)", "artifact", "/assets/icons/items/artifact_co.png"],
      ["Dawn Cloud Brush (Triêu Vân Bút)", "artifact", "/assets/icons/items/artifact_but_long.png"],
      ["Huyền Thủy Kiên Bàn Tính", "artifact", "/assets/icons/items/artifact_ban_tinh.png"],
      ["Huyền Thủy Hộ Thân Lạc Thiết", "artifact", "/assets/icons/items/artifact_lac_thiet.png"],
      ["Huyền Thủy Cuồng Công Sào Đò", "artifact", "/assets/icons/items/artifact_sao_do.png"],
      ["North Star Seal (Bắc Thần Ấn)", "artifact", "/assets/icons/items/artifact_an.png"],
      ["Huyền Thủy Đạo Bào", "artifact", "/assets/icons/items/artifact_dao_bao.png"],
      ["Caravan Shield (Thương Đội Thuẫn)", "artifact", "/assets/icons/items/artifact_thuan.png"],
    ];
    for (const [label, kind, expected] of cases) {
      const actual = resolveItemIcon(label, kind);
      assert.equal(actual, expected, `resolveItemIcon(${label}, ${kind}) -> ${actual}`);
      assert.ok(fs.existsSync(assetDiskPath(actual)), `missing icon asset on disk: ${actual}`);
    }

    // 2. ItemCardView falls back to `item.name` when `template_id` is null or an opaque instance/lot ID (`i4201`, `lot_7`).
    const nullTplHtml = renderToStaticMarkup(
      createElement(ItemCardView, { item: makeSampleArtifact({ template_id: null, id: "i4201", name: "An Hồn Thương" }) }),
    );
    assert.ok(nullTplHtml.includes("/assets/icons/items/artifact_thuong.png"), `null template_id should resolve spear via item.name: ${nullTplHtml}`);

    const opaqueIdHtml = renderToStaticMarkup(
      createElement(ItemCardView, { item: makeSampleArtifact({ template_id: "i999", id: "i999", name: "Tử Kim Hồ Lô" }) }),
    );
    assert.ok(opaqueIdHtml.includes("/assets/icons/items/artifact_ho_lo.png"), `opaque i999 template_id should resolve gourd via item.name: ${opaqueIdHtml}`);

    const lotIdHtml = renderToStaticMarkup(
      createElement(ItemCardView, { item: makeSampleArtifact({ template_id: "lot_12", id: "lot_12", name: "Huyền Thiết Giáp" }) }),
    );
    assert.ok(lotIdHtml.includes("/assets/icons/items/artifact_giap.png"), `opaque lot_12 template_id should resolve armor via item.name: ${lotIdHtml}`);

    const realBaseHtml = renderToStaticMarkup(
      createElement(ItemCardView, { item: makeSampleArtifact({ template_id: "chuong", id: "i50", name: "Nameless Relic" }) }),
    );
    assert.ok(realBaseHtml.includes("/assets/icons/items/artifact_chuong.png"), `real base template_id must take priority: ${realBaseHtml}`);
  });

  it("rc19_8a_04_event_and_context_toasts_never_leak_raw_tokens_or_entity_ids", () => {
    // 1. Raw bracket lists, bare entity IDs, and quest stage debug strings fall back cleanly.
    assert.equal(
      formatCleanAckToast("[combat_victory, item:talisman:i16310, stones:+17]", "en", "Event choice resolved."),
      "Event choice resolved.",
    );
    assert.equal(
      formatCleanAckToast("spared p5357 (paid=0)", "en", mercyActionFallback("spare", "Lâm Thanh", "en")),
      "Spared Lâm Thanh.",
    );
    assert.equal(
      formatCleanAckToast("robbed p5357 (paid=42)", "vi", mercyActionFallback("rob", "Lâm Thanh", "vi")),
      "Đã đoạt chiến lợi phẩm của Lâm Thanh.",
    );
    assert.equal(
      formatCleanAckToast("executed p5357 (paid=0)", "zh_CN", mercyActionFallback("execute", "林青", "zh_CN")),
      "已格杀林青。",
    );
    assert.equal(
      formatCleanAckToast("accept q_qt_ordinary_talisman_ward_4806_7 -> active (stage 0)", "en"),
      "Action completed.",
    );
    assert.equal(formatCleanAckToast("combat_victory", "vi"), "Đã hoàn tất thao tác.");
    assert.equal(formatCleanAckToast("Updated", "en", "Fallback"), "");
    assert.equal(formatCleanAckToast("", "en", "Fallback"), "");

    // 2. Clean prose passes through untouched, and trailing raw bracket lists are stripped cleanly.
    assert.equal(
      formatCleanAckToast("Spared Lâm Thanh.", "en", "Fallback"),
      "Spared Lâm Thanh.",
    );
    assert.equal(
      formatCleanAckToast("Recovered 17 spirit stones. [combat_victory, stones:+17]", "en", "Fallback"),
      "Recovered 17 spirit stones.",
    );

    // 3. EventDialogueModal & MapContextMenu both route ack toasts through `formatCleanAckToast`.
    assert.ok(readSrc("ui/overlays/EventDialogueModal.tsx").includes("formatCleanAckToast("));
    assert.ok(readSrc("ui/overlays/MapContextMenu.tsx").includes("formatCleanAckToast("));
  });

  it("rc19_8a_05_locale_switch_formats_status_in_target_locale", () => {
    // Verify `en -> vi -> en -> zh_CN` always renders the label in the target locale (never `"Ngôn ngữ: en"`).
    assert.equal(formatLocaleSwitchStatus("vi"), "Ngôn ngữ: vi");
    assert.equal(formatLocaleSwitchStatus("en"), "Locale: en");
    assert.equal(formatLocaleSwitchStatus("zh_CN"), "语言: zh_CN");
    assert.equal(formatLocaleSwitchStatus("en").includes("Ngôn ngữ"), false);

    const sessionSrc = readSrc("ui/hud/use_world_session.ts");
    const patchStart = sessionSrc.indexOf("const patchSettings = useCallback(");
    const patchEnd = sessionSrc.indexOf("drainQueuedMutationsRef.current =", patchStart);
    assert.ok(patchStart > 0 && patchEnd > patchStart);
    const patchBody = sessionSrc.slice(patchStart, patchEnd);
    assert.ok(patchBody.includes("activeLocaleRef.current = nextLocale;"));
    assert.ok(patchBody.includes("setStatusMessage(formatLocaleSwitchStatus(nextLocale));"));
    assert.equal(patchBody.includes('txStatus("Locale"'), false, "patchSettings must not read stale pre-switch txStatus");
  });

  it("rc19_8a_06_disabled_event_choice_keycap_preserves_framed_badge", () => {
    const payload: Extract<PendingModalPayload, { readonly kind: "event" }> = {
      kind: "event",
      event_id: "ev_keycap_visual",
      title: "Stone Gate",
      body_markup: "Two runes flicker before the threshold.",
      choices: [
        { choice_id: "c0", label: "Inspect the seal", hint: "", disabled: false },
        { choice_id: "c1", label: "Shatter the ward", hint: "Requires Foundation", disabled: true },
      ],
    };
    const html = renderToStaticMarkup(
      createElement(EventChoicesList, {
        payload,
        lang: "en",
        busy: false,
        onPickChoice: () => undefined,
        onClose: () => undefined,
      }),
    );
    const disabledBadge = /<span[^>]*data-testid="event-choice-keycap-2"[^>]*>2<\/span>/.exec(html);
    assert.ok(disabledBadge !== null, "disabled choice keycap [2] must render");
    const tag = disabledBadge[0];
    assert.ok(tag.includes("border:1px solid var(--ttd-brass-line)"), `disabled keycap [2] must have brass border: ${tag}`);
    assert.ok(tag.includes("background-color:var(--ttd-parchment-well)"), `disabled keycap [2] must use recessed parchment-well fill: ${tag}`);
    assert.equal(tag.includes("--ttd-parchment-tab"), false, "disabled keycap [2] must not blend into parchment recess via --ttd-parchment-tab");
  });

  it("rc19_8a_07_world_pulse_compact_filter_bar_and_unclipped_feed", () => {
    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1202 · Spring",
        livingCount: 412,
        warCount: 3,
        dramaCount: 4,
        marketCount: 11,
        feed: [
          { id: "p1", category: "wars", headline: "Northern Frontier Skirmish", dateLabel: "Y1202 · Spring" },
          { id: "p2", category: "dramas", headline: "Elder Schism at Jade Peak", dateLabel: "Y1202 · Spring" },
          { id: "p3", category: "economy", headline: "Spirit Pill Prices Surge", dateLabel: "Y1202 · Spring" },
          { id: "p4", category: "divine", headline: "Heavenly Tribulation Over Azure Sea", dateLabel: "Y1202 · Spring" },
        ],
        locale: "en",
        onOpenLegends: () => undefined,
      }),
    );
    const asideTag = /<aside[^>]*data-testid="observer-world-pulse-dock"[^>]*>/.exec(html);
    assert.ok(asideTag !== null && asideTag[0].includes("max-height:calc(100vh - 104px)"), `dock maxHeight must use full-height calc(100vh - 104px): ${asideTag?.[0]}`);

    const filtersTag = /<div[^>]*data-testid="observer-world-pulse-filters"[^>]*>/.exec(html);
    assert.ok(filtersTag !== null && filtersTag[0].includes("gap:3px"), `filter bar must use compact 3px gap: ${filtersTag?.[0]}`);
    assert.ok(html.includes("padding:0 6px") && html.includes("font-size:var(--ttd-text-xs)"));

    const feedTag = /<div[^>]*data-testid="observer-world-pulse-feed"[^>]*>/.exec(html);
    assert.ok(
      feedTag !== null && feedTag[0].includes("flex:1") && feedTag[0].includes("min-height:120px"),
      `feed container must stretch via flex:1 with 120px min-height: ${feedTag?.[0]}`,
    );
    assert.ok(html.includes("Heavenly Tribulation Over Azure Sea"));
  });

  it("enforces LOC <= 600, strict LF (0 CR), 0 as any, 0 raw colors & 0 three imports across all 12 Lane 8A prod files", () => {
    const lane8aProdFiles = [
      "App.tsx",
      "ui/hud/use_shell_hotkeys.ts",
      "ui/hud/shell_hotkeys_helpers.ts",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/hud/use_world_session.ts",
      "ui/components/ItemCardView.tsx",
      "ui/components/asset_resolvers.ts",
      "ui/overlays/EventDialogueModal.tsx",
      "ui/overlays/EventModalSections.tsx",
      "ui/overlays/event_modal_helpers.ts",
      "ui/overlays/MapContextMenu.tsx",
      "ui/hud/ObserverHudSuite.tsx",
    ];
    for (const rel of lane8aProdFiles) {
      const full = path.join(SRC, rel);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} must be strict LF (0 CR)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC cap (${loc} LOC)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import 'three'`);
      }
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
      assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
      assert.equal(/\bhsla?\s*\(/.test(codeOnly), false, `${rel} must not contain raw hsl()/hsla()`);
    }
  });
});
