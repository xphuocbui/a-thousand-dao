/**
 * Wave 5B Lane 5B-6 Regression & Contract Suite:
 * - `T-109`: `EventDialogueModal` Minimize / Mercy & Lethal Cancel-first Confirm / Talisman Aid /
 *   missing `win_talismans.png` fix (`sym_talisman.png`) / Advisor Fold (`AdvisorSummaryDto`) & News Unread Badge.
 * - `T-121`: `<PlaceholderArt>` standing rule (`<ArtImageWithFallback>`, ink-wash sigil, zero `?`/404)
 *   & readable `<TraitPill>` / `<TraitPillList>` (WCAG AA contrast on lacquer + parchment, Okabe-Ito CB, zero snake_case).
 * - `T-118` Cross-Lane Handoffs: `HANDOFF-HUD-01` (`TurnControls` single-wrap `en_PSEUDO`)
 *   & `HANDOFF-WIN-01` (`window_locale.ts` single authoritative `L10nStore` singleton).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { AdvisorSummaryDto, CharacterView, PendingModalPayload, WorldSummaryView } from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const fileName = fileURLToPath(url);
      let raw = fs.readFileSync(fileName, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const { outputText } = ts.transpileModule(raw, {
        fileName,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const PO_DIR = path.join(REPO_ROOT, "assets/l10n/ui");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = (): void => undefined;

const {
  L10nStore,
  PSEUDO_LOCALE,
  getSharedL10nStore,
  parsePo,
  peekSharedL10nStore,
  resetSharedL10nStore,
  setSharedL10nStore,
} = await import("../src/l10n/index.js");
const { getWindowL10n, tLabel } = await import("../src/ui/components/window_locale.js");
const { TurnControls, resolveEndTurnLabel } = await import("../src/ui/turn/TurnControls.js");
const { ArtImageWithFallback, PlaceholderArt } = await import("../src/ui/components/PlaceholderArt.js");
const {
  TraitPill,
  TraitPillList,
  formatReadableTraitLabel,
  resolveTraitIconForPill,
  resolveTraitPillColors,
  resolveTraitTone,
} = await import("../src/ui/components/TraitPill.js");
const {
  isLethalEventChoice,
  isLethalMercyAction,
  resolveEventSpeakerName,
  resolveEventTalismanAid,
} = await import("../src/ui/overlays/event_modal_helpers.js");
const {
  EventLethalConfirmBar,
  EventMinimizedPill,
  EventTalismanAidBar,
  TALISMAN_AID_ICON_URL,
} = await import("../src/ui/overlays/event_talisman_bar.js");
const { EventMercySection } = await import("../src/ui/overlays/EventMercySection.js");
const { EventChoicesList } = await import("../src/ui/overlays/EventModalSections.js");
const { buildResolveEventChoiceCommand } = await import("../src/ui/overlays/EventDialogueModal.js");
const {
  isEventModalMinimized,
  requestRestoreMinimizedEventModal,
  resetEventModalMinimizedStore,
  setEventModalMinimized,
  subscribeEventModalMinimized,
} = await import("../src/ui/overlays/event_modal_minimize_store.js");
const {
  advisorSignalsFromSummary,
  buildAdvisorFoldSections,
  resetMutedAlertKindsCache,
  useMutedAlertKinds,
} = await import("../src/ui/overlays/hud_advisor_alerts.js");
const {
  NEWS_UNREAD_SYNC_EVENT,
  formatNewsUnreadBadge,
  getNewsUnreadCount,
  markNewsUnreadRead,
  publishAuthoritativeNewsUnread,
  resetNewsUnreadState,
  subscribeNewsUnread,
  syncNewsUnreadFromSummary,
} = await import("../src/ui/hud/advisor_news_sync.js");
const { AdvisorFoldPopover } = await import("../src/ui/hud/AdvisorFoldPopover.js");
const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");
const { pushModalEscLayer, unwindTopModalEscLayer } = await import("../src/ui/overlays/modal_focus.js");

const SAMPLE_PLAYER: CharacterView = {
  person_id: "p1",
  name: "Hàn Lập",
  nickname: null,
  is_player: true,
  alive: true,
  age: 112,
  lifespan_max: 120,
  realm_index: 2,
  realm_name: "Golden Core",
  stage: 3,
  level: 9,
  tu_vi: 1200,
  dan_doc: 58,
  tam_ma: 52,
  sect_id: "s1",
  sect_name: "Thiên Xu Tông",
  sect_rank: "Elder",
  location_id: "l10",
  location_name: "Ngọc Lộ",
  balance_lt: 10,
  combat_rating: 840,
  hp_ratio: 0.6,
  stats: [
    { key: "tu_vi_req", label: "Req", total: 1000, unit: "", breakdown: { label_key: "req", total: 1000, steps: [] } },
    { key: "tu_vi_rate_season", label: "Rate", total: 20, unit: "", breakdown: { label_key: "rate", total: 20, steps: [] } },
  ],
  cong_phap: [],
  gear: [{ slot: "weapon", item_id: null, item_name: null, grade: 0, controlled: false }],
  traits: [],
  ties: [],
  formation: { preset_slot: "0", diagram_id: null, diagram_name: "", slotted_arts: 0 },
  co_residing: false,
  known_manuals: [],
  plain_arts: [],
  qualified_variant_elems: [],
} as CharacterView;

const SAMPLE_ADVISOR: AdvisorSummaryDto = {
  ripe_herb_count: 3,
  alchemy_ready: true,
  unspent_dao_points: 4,
  claim_box_count: 2,
  active_auction_count: 1,
  sect_duty_available: true,
  urgent_quest_count: 2,
  injured: true,
  beast_ready_count: 1,
  formation_issue: true,
  abode_upkeep_shortfall: true,
  unequipped_gear_slot: true,
  great_project_pending: true,
  tribulation_ready: true,
};

afterEach(() => {
  resetSharedL10nStore();
  resetNewsUnreadState();
  resetEventModalMinimizedStore();
  resetMutedAlertKindsCache();
});

describe("T-109 — EventDialogueModal Talisman Aid, Missing Icon Fix, Minimize Pill & Lethal Confirm", () => {
  it("eliminates missing win_talismans.png and uses disk-verified sym_talisman.png", () => {
    assert.equal(TALISMAN_AID_ICON_URL, "/assets/icons/symbols/sym_talisman.png");
    assert.equal(fs.existsSync(path.join(REPO_ROOT, TALISMAN_AID_ICON_URL.slice(1))), true);
    assert.equal(readSrc("ui/overlays/EventDialogueModal.tsx").includes("win_talismans.png"), false);
    assert.equal(readSrc("ui/overlays/event_talisman_bar.tsx").includes("win_talismans.png"), false);
  });

  it("wires server-authoritative Talisman Aid availability, name, bonus preview & resolve command", () => {
    const withAid: Extract<PendingModalPayload, { kind: "event" }> = {
      kind: "event",
      event_id: "ev_road_01",
      title: "Mountain Ambush",
      body_markup: "A masked cultivator blocks the ridge.",
      choices: [
        { choice_id: "evade", label: "Slip through the mist", hint: "65% · Agility check", disabled: false },
        { choice_id: "execute_foe", label: "Slay them without mercy", hint: "Deadly · Irreversible", disabled: false },
      ],
      speaker_id: "p42",
      speaker_name: "Elder Mạc",
      check_talisman_available: true,
      check_talisman_name: "Godspeed Talisman",
      check_talisman_bonus: 15,
    };
    const aid = resolveEventTalismanAid(withAid);
    assert.deepEqual(aid, {
      serverAuthoritative: true,
      available: true,
      name: "Godspeed Talisman",
      bonus: 15,
    });
    assert.equal(resolveEventSpeakerName(withAid, "Fallback"), "Elder Mạc");

    const noAid = resolveEventTalismanAid({
      ...withAid,
      check_talisman_available: false,
      check_talisman_name: "Ignored",
      check_talisman_bonus: 15,
    });
    assert.deepEqual(noAid, {
      serverAuthoritative: true,
      available: false,
      name: null,
      bonus: null,
    });

    const armedHtml = renderToStaticMarkup(
      createElement(EventTalismanAidBar, { aid, armed: true, busy: false, lang: "en", onToggle: noop }),
    );
    assert.ok(armedHtml.includes(TALISMAN_AID_ICON_URL));
    assert.ok(armedHtml.includes('data-testid="event-talisman-name">Godspeed Talisman<'));
    assert.ok(armedHtml.includes('data-testid="event-talisman-bonus">+15 check<'));
    assert.ok(armedHtml.includes('aria-pressed="true"'));
    assert.equal(/\btitle="/.test(armedHtml), false);

    const unavailableHtml = renderToStaticMarkup(
      createElement(EventTalismanAidBar, { aid: noAid, armed: true, busy: false, lang: "en", onToggle: noop }),
    );
    assert.ok(unavailableHtml.includes('data-talisman-available="false"'));
    assert.ok(unavailableHtml.includes('disabled=""'));

    assert.deepEqual(
      buildResolveEventChoiceCommand("ev_road_01", "evade", { useCheckTalisman: true, prepPreset: "ambush" }),
      {
        kind: "resolve_event_choice",
        event_id: "ev_road_01",
        choice_id: "evade",
        use_check_talisman: true,
        prep_preset: "ambush",
      },
    );
  });

  it("requires Cancel-first inline confirmation for Mercy Execute & lethal event choices and unwinds Escape via Esc layer stack", () => {
    assert.equal(isLethalMercyAction("execute"), true);
    assert.equal(isLethalMercyAction("spare"), false);
    assert.equal(isLethalMercyAction("rob"), false);

    assert.equal(isLethalEventChoice({ choice_id: "kill_foe", label: "Strike down", hint: null }), true);
    assert.equal(isLethalEventChoice({ choice_id: "c1", label: "Bold gamble", hint: "Deadly · 30%" }), true);
    assert.equal(isLethalEventChoice({ choice_id: "c2", label: "Trảm sát kẻ địch", hint: null }), true);
    assert.equal(isLethalEventChoice({ choice_id: "c3", label: "Share tea", hint: "Safe · +5 Affinity" }), false);

    const mercyHtml = renderToStaticMarkup(
      createElement(EventMercySection, {
        payload: { kind: "mercy", fight_id: "f9", opponent_id: "p77", opponent_name: "Lý Hắc", options: ["spare", "execute"] },
        opponentPortraitUrl: "/assets/icons/ui/win_character.png",
        portraitFailed: true,
        opponentSectName: "Hắc Phong Tông",
        opponentCloseTiesCount: 2,
        lang: "en",
        busy: false,
        armedAction: "execute",
        onCancelConfirm: noop,
        onConfirmAction: noop,
        onChoose: noop,
      }),
    );
    assert.ok(mercyHtml.includes('data-testid="mercy-portrait-placeholder"'));
    assert.ok(mercyHtml.includes('data-testid="mercy-confirm-bar"'));
    const cancelIdx = mercyHtml.indexOf('data-testid="btn-mercy-confirm-cancel"');
    const commitIdx = mercyHtml.indexOf('data-testid="btn-mercy-confirm-commit"');
    assert.ok(cancelIdx > 0 && commitIdx > cancelIdx, "Cancel button must precede Confirm Execute");

    const choicesHtml = renderToStaticMarkup(
      createElement(EventChoicesList, {
        payload: {
          kind: "event",
          event_id: "ev_1",
          title: "Ambush",
          body_markup: "Text",
          choices: [
            { choice_id: "c_check", label: "Outrun", hint: "60%", disabled: false },
            { choice_id: "execute_foe", label: "Execute intruder", hint: "Lethal", disabled: false },
          ],
        },
        lang: "en",
        busy: false,
        armedChoiceId: "execute_foe",
        talismanArmedBonus: 15,
        onCancelConfirm: noop,
        onConfirmChoice: noop,
        onPickChoice: noop,
        onClose: noop,
      }),
    );
    assert.ok(choicesHtml.includes('data-testid="event-choice-talisman-bonus-c_check"'));
    assert.ok(choicesHtml.includes('data-testid="event-choice-confirm-bar"'));
    assert.ok(
      choicesHtml.indexOf('data-testid="btn-event-confirm-cancel"') <
        choicesHtml.indexOf('data-testid="btn-event-confirm-commit"'),
    );

    const pillHtml = renderToStaticMarkup(
      createElement(EventMinimizedPill, {
        title: "Mountain Ambush",
        emblemUrl: "/assets/icons/ui/seal_thien_dao.png",
        badgeText: "Chronicle Event",
        lang: "en",
        onRestore: noop,
      }),
    );
    assert.ok(pillHtml.includes('data-testid="event-modal-minimized-pill"'));
    assert.ok(pillHtml.includes('data-minimized="true"'));
    assert.ok(pillHtml.includes('data-testid="event-minimized-pulse"'));
    assert.ok(pillHtml.includes('data-testid="btn-event-restore"'));
    assert.equal(/\btitle="/.test(pillHtml), false);

    // LIFO Esc stack: lethal confirm unwinds BEFORE minimized restore layer.
    const unwound: string[] = [];
    const offMin = pushModalEscLayer(() => { unwound.push("restore"); offMin(); });
    const offConfirm = pushModalEscLayer(() => { unwound.push("cancel_confirm"); offConfirm(); });
    assert.equal(unwindTopModalEscLayer(), true);
    assert.deepEqual(unwound, ["cancel_confirm"]);
    assert.equal(unwindTopModalEscLayer(), true);
    assert.deepEqual(unwound, ["cancel_confirm", "restore"]);

    // RC-W5B6-01: EventDialogueModal must NOT register restoreMinimized on useModalEscLayer
    // (which would set hasOpenModalEscLayer()=true and lock out shell hotkeys while peeking map);
    // instead it syncs event_modal_minimize_store in useLayoutEffect.
    const modalSrc = readSrc("ui/overlays/EventDialogueModal.tsx");
    assert.equal(modalSrc.includes("useModalEscLayer(restoreMinimized"), false);
    assert.ok(modalSrc.includes("useModalEscLayer(dismissConfirm, isConfirming && !effectiveMinimized)"));
    assert.ok(modalSrc.includes("useLayoutEffect("));
    assert.ok(modalSrc.includes("setEventModalMinimized("));
    assert.equal(typeof EventLethalConfirmBar, "function");
  });

  it("RC-W5B6-01: event_modal_minimize_store transitions false -> true -> requestRestore -> false -> reset and notifies listeners", () => {
    assert.equal(isEventModalMinimized(), false);
    assert.equal(requestRestoreMinimizedEventModal(), false);

    const transitions: boolean[] = [];
    const unsub = subscribeEventModalMinimized(() => {
      transitions.push(isEventModalMinimized());
    });

    let restoreCalls = 0;
    setEventModalMinimized(true, () => {
      restoreCalls += 1;
    });
    assert.equal(isEventModalMinimized(), true);
    assert.deepEqual(transitions, [true]);

    // Idempotent set(true) should not double-notify listeners.
    setEventModalMinimized(true, () => {
      restoreCalls += 1;
    });
    assert.deepEqual(transitions, [true]);

    // requestRestoreMinimizedEventModal restores once and transitions back to false.
    assert.equal(requestRestoreMinimizedEventModal(), true);
    assert.equal(restoreCalls, 1);
    assert.equal(isEventModalMinimized(), false);
    assert.deepEqual(transitions, [true, false]);

    // Subsequent restore when already open returns false without invoking callback again.
    assert.equal(requestRestoreMinimizedEventModal(), false);
    assert.equal(restoreCalls, 1);

    // Reset clears minimized state and unsubscribes cleanly.
    setEventModalMinimized(true, () => {
      restoreCalls += 1;
    });
    assert.equal(isEventModalMinimized(), true);
    resetEventModalMinimizedStore();
    assert.equal(isEventModalMinimized(), false);
    assert.equal(requestRestoreMinimizedEventModal(), false);
    unsub();
  });
});

describe("T-109 — Advisor Fold (AdvisorSummaryDto) & Authoritative News Unread Badge Sync", () => {
  it("projects all 14 AdvisorSummaryDto fields cleanly and folds Warnings vs Opportunities", () => {
    const signals = advisorSignalsFromSummary(SAMPLE_ADVISOR);
    assert.equal(signals.ripeHerbCount, 3);
    assert.equal(signals.alchemyReady, true);
    assert.equal(signals.unspentDaoPoints, 4);
    assert.equal(signals.claimBoxCount, 2);
    assert.equal(signals.activeAuctionCount, 1);
    assert.equal(signals.sectDutyAvailable, true);
    assert.equal(signals.urgentQuestCount, 2);
    assert.equal(signals.injured, true);
    assert.equal(signals.beastReadyCount, 1);
    assert.equal(signals.formationIssue, true);
    assert.equal(signals.abodeUpkeepShortfall, true);
    assert.equal(signals.unequippedGearSlot, true);
    assert.equal(signals.greatProjectPending, true);
    assert.equal(signals.tribulationReady, true);
    assert.deepEqual(advisorSignalsFromSummary(null), {});

    const sections = buildAdvisorFoldSections("en", SAMPLE_PLAYER, SAMPLE_ADVISOR, new Set());
    assert.equal(sections.length, 2);
    const warnings = sections.find((s) => s.id === "warnings");
    const opps = sections.find((s) => s.id === "opportunities");
    assert.ok((warnings?.items.length ?? 0) >= 6);
    assert.ok((opps?.items.length ?? 0) >= 8);

    const panelHtml = renderToStaticMarkup(
      createElement(AdvisorFoldPopover, {
        open: true,
        player: SAMPLE_PLAYER,
        advisor: SAMPLE_ADVISOR,
        newsUnreadCount: 5,
        locale: "en",
        mode: "inline",
        onOpenWindow: noop,
        onOpenNews: noop,
        onClose: noop,
      }),
    );
    assert.ok(panelHtml.includes('data-testid="advisor-fold-panel"'));
    assert.ok(panelHtml.includes('data-testid="advisor-section-toggle-warnings"'));
    assert.ok(panelHtml.includes('data-testid="advisor-section-toggle-opportunities"'));
    assert.ok(panelHtml.includes('data-testid="advisor-news-badge">5<'));
    assert.equal(/\btitle="/.test(panelHtml), false);
  });

  it("syncs News unread badge without extra RPCs across summary ticks, authoritative updates, read clear & reset", () => {
    const seen: number[] = [];
    const unsub = subscribeNewsUnread((d) => seen.push(d.unreadCount));
    assert.equal(NEWS_UNREAD_SYNC_EVENT, "ttd:news-unread-sync");

    // Initial load sets baseline -> 0 unread.
    assert.equal(syncNewsUnreadFromSummary(12, true, 0), 0);
    // 4 new events arrive -> 4 unread.
    assert.equal(syncNewsUnreadFromSummary(16, true, 0), 4);
    assert.equal(getNewsUnreadCount(), 4);
    // Authoritative push from NewsView -> 7 unread.
    assert.equal(publishAuthoritativeNewsUnread(7, 16), 7);
    // Another season adds 2 events -> 9 unread.
    assert.equal(syncNewsUnreadFromSummary(18, true, 0), 9);
    // Opening News marks all read -> 0 unread.
    markNewsUnreadRead(18);
    assert.equal(getNewsUnreadCount(), 0);
    // World reset clears baseline cleanly.
    assert.equal(syncNewsUnreadFromSummary(5, true, 1), 0);
    assert.ok(seen.includes(4) && seen.includes(7) && seen.includes(9) && seen.includes(0));
    unsub();

    assert.equal(formatNewsUnreadBadge(0), "");
    assert.equal(formatNewsUnreadBadge(9), "9");
    assert.equal(formatNewsUnreadBadge(120, 99), "99+");

    const topHtml = renderToStaticMarkup(
      createElement(TopHudBar, {
        transport: "wasm-worker",
        summary: {
          year: 1202, season: 0, living_count: 5112, dead_count: 10, total_people: 5122,
          item_count: 10, sect_count: 4, province_count: 10, place_count: 10, tie_count: 10,
          event_count: 18, player_id: "p1", player_balance: 50, money_ledger_gap: 0, sim_hash: "0x1",
          frontend: {} as WorldSummaryView["frontend"], data_loaded: true, active_json_count: 1,
          player_at_war: false, in_calamity: false, observer_mode: false, playthrough_status: "active",
          retreat_wake_on_event: true, retreat_wake_on_season_cap: true, retreat_max_seasons: 20,
          advisor: SAMPLE_ADVISOR,
        } as WorldSummaryView,
        player: SAMPLE_PLAYER,
        realmSpecs: [],
        activeLens: "sect_realms",
        locale: "en",
        statusMessage: "Ready",
        busy: false,
        canImport: false,
        devMode: false,
        outlinerOpen: true,
        ledgerOpen: false,
        onToggleOutliner: noop,
        onToggleLedger: noop,
        onCycleLens: noop,
        onImportY200: noop,
        onOpenSettings: noop,
        onOpenGameMenu: noop,
      }),
    );
    assert.ok(topHtml.includes('data-testid="btn-toggle-advisor-fold"'));
    assert.ok(topHtml.includes('data-testid="topbar-advisor-badge"'));
  });
});

describe("T-121 — <PlaceholderArt> Standing Rule & Readable <TraitPill> Component", () => {
  it("renders crisp ink-wash SVG placeholder with zero broken <img> tags, zero raw '?' boxes, and high-contrast badge", () => {
    const html = renderToStaticMarkup(
      createElement(PlaceholderArt, {
        width: 72,
        height: 88,
        kind: "portrait",
        label: "?",
        title: "Missing Portrait",
        tooltip: "Pending commissioned artwork",
      }),
    );
    assert.ok(html.includes('data-placeholder-art="true"'));
    assert.ok(html.includes('data-testid="placeholder-art-sigil"'));
    assert.ok(html.includes(">PLACEHOLDER<"), "raw '?' must normalize to explicit PLACEHOLDER");
    assert.equal(html.includes("<img"), false, "PlaceholderArt must not emit external <img> requests");
    assert.ok(html.includes("var(--ttd-lacquer-deep)") && html.includes("var(--ttd-gold-tab)"));
    assert.equal(/\btitle="/.test(html), false);

    const crestHtml = renderToStaticMarkup(
      createElement(PlaceholderArt, { width: 96, height: 64, kind: "painting", variant: "crest", label: "SEAL" }),
    );
    assert.ok(crestHtml.includes('data-placeholder-variant="crest"'));

    const fallbackImgHtml = renderToStaticMarkup(
      createElement(ArtImageWithFallback, {
        src: null,
        alt: "Elder Portrait",
        width: 56,
        height: 70,
        kind: "portrait",
        testId: "elder-art",
      }),
    );
    assert.ok(fallbackImgHtml.includes('data-placeholder-art="true"'));
    assert.equal(fallbackImgHtml.includes("<img"), false);
  });

  it("renders WCAG-readable <TraitPill> with localized names (0 snake_case), Okabe-Ito tokens & Rosewood tooltips", () => {
    assert.equal(formatReadableTraitLabel({ id: "sword_heart", name: "sword_heart" }, "en"), "Sword Heart");
    assert.equal(formatReadableTraitLabel({ id: "trait:cracked_dantian", name: null }, "en"), "Cracked Dantian");
    assert.equal(formatReadableTraitLabel({ id: "sword_heart", name: "Kiếm Tâm" }, "vi"), "Kiếm Tâm");
    const pseudoTrait = formatReadableTraitLabel({ id: "sword_heart", name: "Sword Heart" }, PSEUDO_LOCALE);
    assert.ok(pseudoTrait.startsWith("««") && pseudoTrait.endsWith("»»"));
    assert.equal((pseudoTrait.match(/««/g) ?? []).length, 1);

    assert.equal(resolveTraitTone({ id: "enlightened", category: "virtue" }), "positive");
    assert.equal(resolveTraitTone({ id: "cracked_dantian", category: "injury" }), "negative");
    assert.equal(resolveTraitTone({ id: "sword_heart", category: "dao" }), "notable");
    assert.equal(resolveTraitTone({ id: "wanderer", category: "personality" }), "neutral");

    for (const tone of ["positive", "negative", "notable", "neutral"] as const) {
      for (const surface of ["auto", "lacquer", "parchment"] as const) {
        const c = resolveTraitPillColors(tone, surface);
        assert.notEqual(c.bg, "var(--ttd-el-chip-bg)", "must never pair dark el-chip-bg with remapped --ttd-bone");
        assert.notEqual(c.fg, "var(--ttd-bone)", "must never use remapped --ttd-bone on dark chip background");
      }
    }

    assert.equal(resolveTraitIconForPill("sword_heart"), "/assets/icons/traits/sword_heart.png");
    assert.equal(fs.existsSync(path.join(REPO_ROOT, resolveTraitIconForPill("sword_heart").slice(1))), true);
    assert.equal(resolveTraitIconForPill("nonexistent_future_trait"), "/assets/icons/ui/badge_star_dao.png");

    const pillHtml = renderToStaticMarkup(
      createElement(TraitPill, {
        trait: { id: "cracked_dantian", name: "cracked_dantian", category: "affliction", tier: 2, summary: "Reduces Qi cap." },
        lang: "en",
        surface: "parchment",
        colorblind: true,
      }),
    );
    assert.ok(pillHtml.includes("Cracked Dantian"));
    assert.equal(pillHtml.includes("cracked_dantian<"), false);
    assert.ok(pillHtml.includes('data-trait-tone="negative"'));
    assert.ok(/data-testid="trait-pill-cb-marker"[^>]*>−<\//.test(pillHtml));
    assert.ok(/data-testid="trait-pill-tier-cracked_dantian"[^>]*>II<\//.test(pillHtml));
    assert.equal(/\btitle="/.test(pillHtml), false);

    const listHtml = renderToStaticMarkup(
      createElement(TraitPillList, {
        traits: [
          { id: "sword_heart", name: "Sword Heart", category: "dao" },
          { id: "enlightened", name: "Enlightened", category: "virtue" },
          { id: "cracked_dantian", name: "Cracked Dantian", category: "injury" },
        ],
        maxVisible: 2,
        surface: "lacquer",
      }),
    );
    assert.ok(/data-testid="trait-pill-list-overflow"[^>]*>\+1<\//.test(listHtml));

    // RC-W5B6-06: Strip duplicate trailing Roman OR numeric tier before pseudoTransform; preserve non-empty stem.
    const dupRomanHtml = renderToStaticMarkup(
      createElement(TraitPill, { trait: { id: "enlightened", name: "Enlightened II", category: "virtue" }, lang: "en" }),
    );
    assert.ok(dupRomanHtml.includes(">Enlightened<"));
    assert.ok(/data-testid="trait-pill-tier-enlightened"[^>]*>II<\//.test(dupRomanHtml));
    assert.equal(dupRomanHtml.includes("Enlightened II"), false, "must not duplicate Roman tier in label");

    const dupSlugHtml = renderToStaticMarkup(
      createElement(TraitPill, { trait: { id: "enlightened_2", name: "enlightened_2", category: "virtue" }, lang: "en" }),
    );
    assert.ok(dupSlugHtml.includes(">Enlightened<"));
    assert.ok(/data-testid="trait-pill-tier-enlightened_2"[^>]*>II<\//.test(dupSlugHtml));
    assert.equal(dupSlugHtml.includes("Enlightened 2"), false, "must not duplicate Arabic tier from humanized slug");

    const pseudoDupHtml = renderToStaticMarkup(
      createElement(TraitPill, { trait: { id: "enlightened", name: "Enlightened II", category: "virtue" }, lang: PSEUDO_LOCALE }),
    );
    assert.equal((pseudoDupHtml.match(/««/g) ?? []).length, 1, "en_PSEUDO label must wrap cleanly once");
    assert.ok(/data-testid="trait-pill-tier-enlightened"[^>]*>II<\//.test(pseudoDupHtml));
    assert.equal(formatReadableTraitLabel({ id: "enlightened", name: "II" }, "en", 2), "II");
    assert.equal(typeof useMutedAlertKinds, "function");
  });
});

describe("T-118 Cross-Lane Handoffs — HANDOFF-HUD-01 & HANDOFF-WIN-01", () => {
  it("HANDOFF-HUD-01: TurnControls wraps en_PSEUDO exactly once (never double/triple wrapped)", () => {
    const store = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    store.registerPoSource("en", fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8"));
    store.setLocale(PSEUDO_LOCALE);

    const label = resolveEndTurnLabel(store, "Cultivate", "End turn", true);
    assert.ok(label.startsWith("««") && label.endsWith("»»"), `expected single pseudo wrap: ${label}`);
    assert.equal((label.match(/««/g) ?? []).length, 1, `must not double/triple-wrap open delimiter: ${label}`);
    assert.equal((label.match(/»»/g) ?? []).length, 1, `must not double/triple-wrap close delimiter: ${label}`);

    const html = renderToStaticMarkup(
      createElement(TurnControls, {
        focus: "cultivate",
        busy: false,
        hoverLabel: "",
        locale: PSEUDO_LOCALE,
        l10n: store,
        onChangeFocus: noop,
        onNextSeason: noop,
      }),
    );
    const btnMatch = /data-testid="btn-next-season"[^>]*>[\s\S]*?<span>([^<]+)<\/span>/.exec(html);
    assert.ok(btnMatch !== null, "btn-next-season text must render");
    const renderedLabel = btnMatch[1] ?? "";
    assert.equal((renderedLabel.match(/««/g) ?? []).length, 1, `rendered End Turn label triple-wrapped: ${renderedLabel}`);
    assert.equal((renderedLabel.match(/»»/g) ?? []).length, 1, `rendered End Turn label triple-wrapped: ${renderedLabel}`);

    // Travel + staged target in en_PSEUDO also wraps cleanly once.
    const travelHtml = renderToStaticMarkup(
      createElement(TurnControls, {
        focus: "travel",
        stagedTargetName: "Jade Market",
        busy: false,
        hoverLabel: "",
        locale: PSEUDO_LOCALE,
        l10n: store,
        onChangeFocus: noop,
        onNextSeason: noop,
      }),
    );
    const travelMatch = /data-testid="btn-next-season"[^>]*>[\s\S]*?<span>([^<]+)<\/span>/.exec(travelHtml);
    assert.equal((travelMatch?.[1]?.match(/««/g) ?? []).length, 1);
    assert.equal((travelMatch?.[1]?.match(/»»/g) ?? []).length, 1);
  });

  it("HANDOFF-WIN-01: window_locale.ts delegates strictly to the single shared L10nStore singleton", () => {
    const src = readSrc("ui/components/window_locale.ts");
    assert.equal(src.includes("new L10nStore("), false, "window_locale.ts must never instantiate a secondary L10nStore");
    assert.ok(src.includes("getSharedL10nStore()"));

    resetSharedL10nStore();
    assert.equal(peekSharedL10nStore(), null);

    const custom = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    custom.registerCatalog("en", parsePo('msgid "ui.test.singleton"\nmsgstr "Authoritative Singleton"\n'));
    setSharedL10nStore(custom);

    assert.equal(getWindowL10n(), custom);
    assert.equal(getSharedL10nStore(), custom);
    assert.equal(tLabel("ui.test.singleton", "Fallback", "Dự phòng"), "Authoritative Singleton");
  });
});

describe("Lane 5B-6 Hygiene — Pure LF, <= 550 LOC, 0 title=, 0 raw colors, 0 unsafe casts, verified icons", () => {
  it("enforces strict size, encoding, token, tooltip, and asset existence guardrails on all touched files", () => {
    const touched = [
      "ui/overlays/EventDialogueModal.tsx",
      "ui/overlays/event_modal_minimize_store.ts",
      "ui/overlays/EventMercySection.tsx",
      "ui/overlays/EventModalSections.tsx",
      "ui/overlays/event_modal_chrome.tsx",
      "ui/overlays/event_modal_helpers.ts",
      "ui/overlays/event_talisman_bar.tsx",
      "ui/overlays/hud_advisor_alerts.ts",
      "ui/hud/AdvisorFoldPopover.tsx",
      "ui/hud/advisor_news_sync.ts",
      "ui/hud/TopHudBar.tsx",
      "ui/hud/use_shell_hotkeys.ts",
      "ui/windows/news/route.tsx",
      "ui/turn/TurnControls.tsx",
      "ui/components/window_locale.ts",
      "ui/components/PlaceholderArt.tsx",
      "ui/components/TraitPill.tsx",
      "ui/components/index.ts",
    ] as const;

    const shellHostBuf = fs.readFileSync(path.join(SRC, "ui/shell/ShellWindowHosts.tsx"));
    assert.equal(shellHostBuf.includes(13), false, "ui/shell/ShellWindowHosts.tsx must be pure LF (0 CR bytes)");
    assert.ok(shellHostBuf.toString("utf8").split("\n").length <= 600, "ui/shell/ShellWindowHosts.tsx exceeds 600 LOC");

    for (const rel of touched) {
      const buf = fs.readFileSync(path.join(SRC, rel));
      assert.equal(buf.includes(13), false, `${rel} must be pure LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const lines = text.split("\n").length;
      assert.ok(lines <= 550, `${rel} exceeds 550 LOC (${lines})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} contains 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(text), false, `${rel} contains 'as unknown as'`);
      assert.equal(/@ts-(?:ignore|expect-error|nocheck)/.test(text), false, `${rel} contains @ts-* pragma`);
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} contains raw #hex`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/.test(codeOnly), false, `${rel} contains raw rgb/hsl`);
      const nativeHtmlTitle = /<[a-z][a-z0-9]*\b[^>]*\btitle\s*=\s*["'{]/s.test(codeOnly);
      assert.equal(nativeHtmlTitle, false, `${rel} contains native HTML title=`);
      for (const m of codeOnly.matchAll(/"\/(assets\/icons\/[\w./-]+\.png)"/g)) {
        const iconPath = path.join(REPO_ROOT, m[1]!);
        assert.equal(fs.existsSync(iconPath), true, `${rel} references missing icon: /${m[1]}`);
      }
    }
  });
});
