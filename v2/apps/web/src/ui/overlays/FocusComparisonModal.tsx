/**
 * Auto-registered `focus_comparison` Season Focus & Travel Comparison modal
 * ported from v1 `src/ui/windows/focus_comparison.gd`.
 *
 * Displays every seasonal focus as recessed comparison cards with live gain / stone /
 * season / lifespan / 5-tier risk chips, disabled reasons, Travel utility talisman
 * toggles (`suc_dia` / `an_than`), Closed-Door Retreat duration + `"To Bottleneck"`
 * preview + 6 granular wake prefs, and stages the selected focus/travel for End Turn.
 * A multi-season Cultivate preset runs here instead of being staged, so the server's stop receipt can be
 * shown when the run ends (`T-058`).
 * Opening it for another destination, or clearing the destination, drops the previous
 * journey's posture, talismans and ETA.
 */

import { reportMutationFailure } from "../components/mutation_feedback.js";
import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { AbodeDetailView, CharacterView, InventoryView, PlaceDetailView, TurnLoopReceiptDto, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  InlineSymbol,
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../components/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { CultivateLoopControls, CultivateReceiptPanel } from "../turn/CultivateLoopControls.js";
import {
  buildWakePrefsCommand,
  cultivatePreset,
  describeReceipt,
  formatSeasonsElapsed,
  runCultivateLoop,
  withCultivatePreset,
  type CultivatePresetId,
} from "../turn/cultivate_until_wake.js";
import { FocusRetreatControls, FocusTravelControls } from "./focus_comparison_controls.js";
import {
  CLEARED_FOCUS_PLAN,
  HEART_DEMON_SECLUSION_THRESHOLD,
  buildFocusComparisonOptions,
  countTravelTalismans,
  effectiveTravelSeasons,
  estimateSeasonsToBottleneck,
  estimateTravelSeasonsRaw,
  granularWakeFromSummary,
  openCultivationRate,
  projectSeclusion,
  readGranularWakePrefs,
  saveGranularWakePrefs,
  travelTalismanValues,
  type FocusComparisonPayload,
  type FocusRiskTier,
  type RetreatWakePrefsMap,
  type RoutePosture,
  type StagedTurnPlan,
} from "./focus_comparison_helpers.js";

export const overlay: OverlayMeta = {
  id: "focus_comparison",
  zLayer: "modal",
};

function parsePayload(raw: unknown): FocusComparisonPayload {
  if (typeof raw !== "object" || raw === null) return {};
  return raw as FocusComparisonPayload;
}

function riskChipStyle(tier: FocusRiskTier): CSSProperties {
  const base: CSSProperties = { ...PILL_BADGE_STYLE, fontWeight: 700 };
  if (tier === "safe") return { ...base, backgroundColor: "var(--ttd-odds-high-bg)", color: "var(--ttd-odds-high-fg)", borderColor: "var(--ttd-odds-high-fg)" };
  if (tier === "low") return { ...base, backgroundColor: "var(--ttd-parchment-well)", color: "var(--ttd-jade)", borderColor: "var(--ttd-jade)" };
  if (tier === "moderate") return { ...base, backgroundColor: "var(--ttd-odds-mid-bg)", color: "var(--ttd-odds-mid-fg)", borderColor: "var(--ttd-brass-line)" };
  if (tier === "high") return { ...base, backgroundColor: "var(--ttd-danger-high-bg)", color: "var(--ttd-danger-high-fg)", borderColor: "var(--ttd-danger-high-fg)" };
  return { ...base, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-crimson-edge)" };
}

function FocusComparisonModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const cfg = parsePayload(payload);

  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "focus_cmp_player",
    { kind: "character_detail", person_id: null },
  );
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "focus_cmp_abode",
    { kind: "abode_detail" },
  );

  const summaryQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "focus_cmp_summary",
    { kind: "world_summary" },
  );

  const player = playerQuery.data;
  const abode = abodeQuery.data;
  const hasAbode = cfg.hasAbode ?? Boolean(abode?.has_abode);
  const playerPlaceId = player?.location_id ?? null;
  const atHome = Boolean(abode?.has_abode) && playerPlaceId !== null && abode?.place_id === playerPlaceId;
  const bottleneckSeasons = useMemo(() => estimateSeasonsToBottleneck(player, atHome), [atHome, player]);

  const [selectedId, setSelectedId] = useState<string>(cfg.preselectId ?? cfg.currentFocusId ?? "cultivate");
  const [retreatDraft, setRetreatDraft] = useState<number | null>(null);
  const [sucDia, setSucDia] = useState(false);
  const [anThan, setAnThan] = useState(false);
  const [posture, setPosture] = useState<RoutePosture>(cfg.routePosture ?? "fastest");
  const [destinationCleared, setDestinationCleared] = useState(false);
  const [wakeDraft, setWakeDraft] = useState<RetreatWakePrefsMap | null>(null);
  const { postCommand } = useSimSession();
  const [presetId, setPresetId] = useState<CultivatePresetId>("one");
  const [running, setRunning] = useState(false);
  const [runResult, setRunResult] = useState<TurnLoopReceiptDto | null>(null);
  const [runError, setRunError] = useState<string | null>(null);
  const openRef = useRef(true);
  /** Set at once on click: `running` only disables the button after the next render. */
  const runningRef = useRef(false);
  useEffect(() => { openRef.current = true; return () => { openRef.current = false; }; }, []);
  const preset = cultivatePreset(presetId);
  const [storedWake] = useState<RetreatWakePrefsMap>(readGranularWakePrefs);
  const retreatSeasons = retreatDraft ?? bottleneckSeasons;
  const wakePrefs = wakeDraft ?? granularWakeFromSummary(summaryQuery.data, storedWake);

  const targetPlaceId = destinationCleared ? null : (cfg.targetPlaceId ?? null);
  const targetPlaceName = destinationCleared ? null : (cfg.targetPlaceName ?? null);
  const canTravelTarget = targetPlaceId !== null && targetPlaceId.length > 0 && targetPlaceId !== playerPlaceId;

  useEffect(() => {
    setSelectedId(cfg.preselectId ?? cfg.currentFocusId ?? "cultivate");
  }, [cfg.preselectId, cfg.currentFocusId, cfg.targetPlaceId]);

  // A journey's choices belong to one destination: never carry them to the next.
  useEffect(() => {
    setDestinationCleared(false);
    setPosture(cfg.routePosture ?? "fastest");
    setSucDia(false);
    setAnThan(false);
  }, [cfg.routePosture, cfg.targetPlaceId]);

  const originQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    "focus_cmp_origin",
    { kind: "place_detail", place_id: playerPlaceId ?? "" },
    canTravelTarget && playerPlaceId !== null && playerPlaceId.length > 0,
  );
  const targetQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    "focus_cmp_target",
    { kind: "place_detail", place_id: targetPlaceId ?? "" },
    canTravelTarget,
  );
  const talismanQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "focus_cmp_talismans",
    { kind: "inventory", filter: null, category: "talisman", offset: 0, limit: 200 },
    canTravelTarget,
  );
  const talismanItems = talismanQuery.data?.items ?? null;
  const held = useMemo(() => (talismanItems === null ? null : countTravelTalismans(talismanItems)), [talismanItems]);
  const talismanValues = useMemo(() => travelTalismanValues(talismanItems ?? []), [talismanItems]);

  const travelSeasonsRaw =
    estimateTravelSeasonsRaw({ from: originQuery.data?.tile, to: targetQuery.data?.tile, realmIndex: player?.realm_index ?? 0, posture }) ??
    cfg.travelSeasons ??
    1;

  const options = useMemo(
    () =>
      buildFocusComparisonOptions({
        lang,
        player,
        targetPlaceId,
        targetPlaceName,
        travelSeasons: travelSeasonsRaw,
        retreatSeasons,
        sucDia,
        anThan,
        hasAbode,
        atHome,
        routePosture: posture,
        targetDanger: targetQuery.data?.danger ?? null,
        talismanValues,
      }).map((o) => withCultivatePreset(o, preset, openCultivationRate(player), lang)),
    [anThan, atHome, hasAbode, lang, player, posture, preset, retreatSeasons, sucDia, talismanValues, targetPlaceId, targetPlaceName, targetQuery.data?.danger, travelSeasonsRaw],
  );

  const selectedOpt = options.find((o) => o.id === selectedId && o.enabled) ?? options.find((o) => o.enabled) ?? options[0];

  // Season options outgrow a 720p screen: keep the chosen card and its controls in view.
  const selectedCardId = selectedOpt?.id;
  useEffect(() => {
    dialogRef.current?.querySelector(`[data-testid="focus-card-${selectedCardId}"]`)?.scrollIntoView({ block: "nearest" });
  }, [selectedCardId]);

  const derivedCheckReason = useMemo(() => {
    if (cfg.checkFocusReason && cfg.checkFocusReason.length > 0) return cfg.checkFocusReason;
    if (player !== null) {
      const req = player.stats.find((s) => s.key === "tu_vi_req")?.total ?? 0;
      if (req > 0 && player.tu_vi >= req) {
        return uiText(lang, "Cultivation bottleneck reached — consider attempting Breakthrough before continuing.", "Đã chạm bình cảnh tu vi — hãy cân nhắc Đột Phá trước khi tu tiếp.", "已达修为瓶颈——建议先尝试破境再继续修行。");
      }
      if (player.tam_ma >= HEART_DEMON_SECLUSION_THRESHOLD) {
        return uiText(lang, "Heart demon unrest is high — seclusion carries elevated risk.", "Tâm ma đang dâng cao — bế quan có nguy cơ tẩu hỏa.", "心魔躁动偏高——深度闭关存在较高风险。");
      }
    }
    return "";
  }, [cfg.checkFocusReason, lang, player]);

  const toggleWakePref = (key: keyof RetreatWakePrefsMap): void => {
    setWakeDraft({ ...wakePrefs, [key]: !wakePrefs[key] });
  };

  const stagePlan = (plan: StagedTurnPlan, toastTitle: string): void => {
    cfg.onConfirm?.(plan);
    if (typeof window === "undefined") return;
    window.dispatchEvent(new CustomEvent("ttd:stage-turn-focus", { detail: plan }));
    window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "notice", title: toastTitle } }));
  };

  const handleClearDestination = (): void => {
    playUiCue("button_click");
    setDestinationCleared(true);
    setPosture("fastest");
    setSucDia(false);
    setAnThan(false);
    setSelectedId("cultivate");
    // Only a journey that is already staged has to be taken back from the turn bar.
    if (cfg.currentFocusId === "travel") {
      stagePlan(CLEARED_FOCUS_PLAN, uiText(lang, "Journey cleared: cultivating this season", "Đã bỏ hành trình: mùa này tu luyện", "已取消行程：本季改为修炼"));
    }
  };

  const isCultivateLoop = selectedOpt?.id === "cultivate" && preset.count !== 1;

  const startCultivateLoop = async (): Promise<void> => {
    if (runningRef.current) return;
    runningRef.current = true;
    setRunning(true);
    setRunResult(null);
    setRunError(null);
    saveGranularWakePrefs(wakePrefs);
    const out = await runCultivateLoop(postCommand, preset, buildWakePrefsCommand(wakePrefs, summaryQuery.data)).finally(() => {
      runningRef.current = false;
      if (openRef.current) setRunning(false);
    });
    if (!out.ok) {
      playUiCue("refusal");
      const text = formatUserCommandError(out, lang);
      if (openRef.current) setRunError(text);
      else window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: text } }));
      return;
    }
    // Seasons have passed, so a journey or retreat staged before the run no longer fits.
    if (out.receipt.seasons_elapsed > 0) window.dispatchEvent(new CustomEvent("ttd:stage-turn-focus", { detail: CLEARED_FOCUS_PLAN }));
    // Death opens its own dialogue, and a closed modal has nowhere to show the receipt: use a toast.
    if (out.receipt.stop_reason === "life_over" || !openRef.current) {
      const title = `${uiText(lang, "Cultivated for", "Đã tu luyện", "已修炼")} ${formatSeasonsElapsed(out.receipt.seasons_elapsed, lang)}`;
      window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "notice", title, detail: describeReceipt(out.receipt, player?.realm_index ?? 0, lang).reason } }));
      if (openRef.current) onClose();
      return;
    }
    setRunResult(out.receipt);
  };

  const handleConfirm = (): void => {
    if (runningRef.current) return;
    if (selectedOpt === undefined || !selectedOpt.enabled) {
      playUiCue("refusal");
      return;
    }
    if (isCultivateLoop) {
      playUiCue("button_click");
      void startCultivateLoop();
      return;
    }
    const isTravel = selectedOpt.id === "travel";
    const spendSucDia = sucDia && (held?.sucDia ?? 0) > 0;
    const spendAnThan = anThan && (held?.anThan ?? 0) > 0;
    const plan: StagedTurnPlan = {
      focusId: selectedOpt.id,
      targetId: isTravel ? targetPlaceId : null,
      targetName: isTravel ? targetPlaceName : null,
      seasons: isTravel ? effectiveTravelSeasons(travelSeasonsRaw, spendSucDia) : selectedOpt.id === "closed_door" ? retreatSeasons : 1,
      ...(isTravel ? { routePosture: posture, travelTalismans: { suc_dia: spendSucDia, an_than: spendAnThan } } : {}),
      ...(selectedOpt.id === "closed_door" ? { wakePrefs } : {}),
    };
    if (selectedOpt.id === "closed_door") {
      saveGranularWakePrefs(wakePrefs);
      void dispatchWindowCommand(buildWakePrefsCommand(wakePrefs, summaryQuery.data)).then((res) => { if (!res.ok) reportMutationFailure("set_retreat_wake_prefs", Object.assign(new Error(res.message), { errorCode: res.errorCode }), lang); });
    }
    playUiCue("button_click");
    stagePlan(
      plan,
      uiText(lang, `Focus staged: ${selectedOpt.title}`, `Đã chọn trọng tâm: ${selectedOpt.title}`, `已安排本季重心：${selectedOpt.title}`),
    );
    onClose();
  };

  const footerNode = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%" }}>
      <button type="button" className="ttd-v1-footer-btn" data-testid="btn-focus-cancel" onClick={onClose}>
        {runResult !== null || running ? uiText(lang, "Close", "Đóng", "关闭") : uiText(lang, "Cancel", "Hủy", "取消")}
      </button>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={running || selectedOpt === undefined || !selectedOpt.enabled}
        data-testid="btn-focus-confirm"
        onClick={handleConfirm}
      >
        <InlineSymbol id="check_done" size={14} />
        <span>
          {running
            ? uiText(lang, "Seasons are passing…", "Các mùa đang trôi…", "岁月流逝中…")
            : !isCultivateLoop
              ? uiText(lang, "Set Focus for End Turn", "Đặt Trọng Tâm Mùa Này", "设为本季重心")
              : runResult !== null
                ? uiText(lang, "Keep Cultivating", "Tiếp Tục Tu Luyện", "继续修炼")
                : uiText(lang, "Begin Cultivating", "Bắt Đầu Tu Luyện", "开始修炼")}
        </span>
      </button>
    </div>
  );

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={600}
        maxHeight="calc(100vh - 36px)"
        title={uiText(lang, "Season Focus & Travel Comparison", "So Sánh Trọng Tâm Mùa & Hành Trình", "本季重心与行程对比")}
        emblemUrl="/assets/icons/symbols/sym_time.png"
        footer={footerNode}
        scrimClose
        onClose={onClose}
        closeTestId="btn-focus-close"
        testId="overlay-focus_comparison"
        backdropTestId="overlay-focus_comparison-backdrop"
        zIndexVar="--ttd-z-focus-comparison"
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <QueryErrorNotice query={playerQuery} lang={lang} />
          {runResult !== null && (
            <CultivateReceiptPanel receipt={runResult} realmIndex={player?.realm_index ?? 0} lang={lang} onLeave={onClose} />
          )}
          {runError !== null && (
            <div role="alert" data-testid="cultivate-run-error" style={{ padding: "6px 10px", borderRadius: 3, border: "1.5px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-recess)", color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-compact)", fontWeight: 600 }}>
              {runError}
            </div>
          )}
          {runResult === null && derivedCheckReason.length > 0 && (
            <div
              data-testid="focus-check-banner"
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 10px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-odds-mid-bg)",
                color: "var(--ttd-odds-mid-fg)",
                fontSize: "var(--ttd-text-compact)",
                fontWeight: 600,
              }}
            >
              <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={16} height={16} />
              <span>{derivedCheckReason}</span>
            </div>
          )}

          <div
            role="radiogroup"
            aria-label={uiText(lang, "Seasonal Focus Options", "Các lựa chọn trọng tâm mùa", "本季修行重心选项")}
            style={{
              display: "flex",
              flexDirection: "column",
              gap: 6,
              maxHeight: "min(460px, calc(100vh - 210px))",
              overflowY: "auto",
              padding: 6,
              borderRadius: 3,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-well)",
            }}
          >
            {options.map((opt) => {
              const isSelected = selectedOpt?.id === opt.id;
              const isCurrent = cfg.currentFocusId === opt.id;
              return (
                <div
                  key={opt.id}
                  data-testid={`focus-card-${opt.id}`}
                  data-selected={isSelected ? "true" : "false"}
                  style={{
                    display: "flex",
                    flexDirection: "column",
                    gap: 6,
                    padding: "8px 10px",
                    borderRadius: 3,
                    border: isSelected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: !opt.enabled
                      ? "var(--ttd-parchment-recess)"
                      : isSelected
                        ? "var(--ttd-row-paper-sel)"
                        : "var(--ttd-row-paper)",
                    opacity: opt.enabled ? 1 : 0.72,
                  }}
                >
                  <button
                    type="button"
                    role="radio"
                    aria-checked={isSelected}
                    disabled={!opt.enabled}
                    data-testid={`btn-focus-select-${opt.id}`}
                    onClick={() => { playUiCue("tab_switch"); setSelectedId(opt.id); }}
                    style={{
                      display: "flex",
                      alignItems: "flex-start",
                      gap: 8,
                      width: "100%",
                      border: "none",
                      background: "transparent",
                      fontFamily: "inherit",
                      padding: 0,
                      textAlign: "left",
                      cursor: opt.enabled ? "pointer" : "not-allowed",
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    <img src={opt.icon} alt="" width={24} height={24} style={{ objectFit: "contain", flexShrink: 0, marginTop: 1 }} />
                    <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                        <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{opt.title}</strong>
                        {isCurrent && (
                          <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-line)" }}>
                            {uiText(lang, "Current", "Hiện tại", "当前")}
                          </span>
                        )}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.35 }}>
                        {opt.subtitle}
                      </div>
                      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
                        <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-jade)", borderColor: "var(--ttd-jade)" }} data-testid={`focus-chip-gain-${opt.id}`}>
                          {opt.gainText}
                        </span>
                        <span style={PILL_BADGE_STYLE} data-testid={`focus-chip-stones-${opt.id}`}>
                          {opt.stoneText}
                        </span>
                        <span style={PILL_BADGE_STYLE} data-testid={`focus-chip-seasons-${opt.id}`}>
                          {opt.seasonText}
                        </span>
                        <span style={PILL_BADGE_STYLE} data-testid={`focus-chip-lifespan-${opt.id}`}>
                          {opt.lifespanText}
                        </span>
                        <span style={riskChipStyle(opt.riskTier)} data-testid={`focus-chip-risk-${opt.id}`} data-risk-tier={opt.riskTier}>
                          {opt.riskLabel}
                        </span>
                      </div>
                      {!opt.enabled && opt.disabledReason !== undefined && (
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 600 }} data-testid={`focus-disabled-${opt.id}`}>
                          {opt.disabledReason}
                        </div>
                      )}
                    </div>
                  </button>

                  {opt.id === "travel" && opt.enabled && (
                    <FocusTravelControls
                      lang={lang}
                      posture={posture}
                      sucDia={sucDia}
                      anThan={anThan}
                      held={held}
                      onPosture={setPosture}
                      onSucDia={setSucDia}
                      onAnThan={setAnThan}
                      onClear={handleClearDestination}
                    />
                  )}

                  {opt.id === "cultivate" && isSelected && (
                    <CultivateLoopControls
                      lang={lang}
                      presetId={presetId}
                      wakePrefs={wakePrefs}
                      disabled={running}
                      onPreset={setPresetId}
                      onToggleWake={toggleWakePref}
                    />
                  )}

                  {opt.id === "closed_door" && isSelected && (
                    <FocusRetreatControls
                      lang={lang}
                      projection={projectSeclusion(player, retreatSeasons, atHome)}
                      bottleneckSeasons={bottleneckSeasons}
                      wakePrefs={wakePrefs}
                      onSeasons={setRetreatDraft}
                      onToggleWake={toggleWakePref}
                    />
                  )}
                </div>
              );
            })}
          </div>
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default FocusComparisonModal;
