/**
 * Auto-registered `tribulation` full-screen Heavenly Tribulation Confirmation Hall
 * (`V19` TR-01..TR-07).
 *
 * Mounted inside `<FullScreenParchmentShell kind="tribulation" columnWidth={1360}>`,
 * removing the `4.72x` upscaled full-viewport `tribulation_storm.png` + purple fog
 * backdrop and scoping storm FX strictly inside `TribulationHeroBanner`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type {
  AbodeDetailView,
  CharacterView,
  InventoryView,
  SettingsView,
  TalismanDetailView,
  TalismanItemDto,
  TribulationDetailView,
} from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import {
  TRIBULATION_BADGE_ICON,
  loadTribulationTalismanUseMap,
  recallTribulationStockNames,
  rememberTribulationStockNames,
  resolveTribulationBossPortrait,
} from "./tribulation_helpers.js";
import { formatBreakthroughOutcome } from "../character/breakthrough_quote.js";
import { TribulationConfirmGrid } from "./TribulationConfirmGrid.js";
import { TribulationFooterBar } from "./TribulationFooterBar.js";
import { TribulationHeroBanner } from "./TribulationHeroBanner.js";
import { TribulationPrepControls, filterBreakthroughPills } from "./TribulationPrepControls.js";
import { TribulationResultView } from "./TribulationResultView.js";
import { TribulationLowerSections } from "./TribulationRewardsSection.js";
import {
  buildTribulationResultPayload,
  endsThisLife,
  hydrateTribulationResultPayload,
  resolvePhaCanhCount,
  type TribulationOutcome,
  type TribulationResultPayload,
} from "./tribulation_logic.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export { resolvePhaCanhCount };

export const route: WindowRouteMeta = {
  kind: "tribulation",
  surface: "full_screen",
  titleKey: "ui.tribulation.title",
};

type TribulationReply = TribulationDetailView & { readonly kind: "tribulation_detail" };

function classifyTribulationOutcome(message: string): TribulationOutcome {
  const lower = message.trim().toLowerCase();
  if (
    lower.includes("claimed your life") ||
    lower.includes("fatal qi deviation") ||
    lower.includes("perished") ||
    lower.includes("tử vong") ||
    lower.includes("陨落")
  ) {
    return "fatal";
  }
  if (lower.includes("failed") || lower.includes("thất bại") || lower.includes("失败")) {
    return "failed";
  }
  return "success";
}

function TribulationScreen({ locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxControllerRef = useRef<NonCombatFxController | null>(null);
  const mountWaveSfxPlayedRef = useRef(false);
  const [selectedPillId, setSelectedPillId] = useState<string>("");
  const [useTalisman, setUseTalisman] = useState(false);
  const [burnLife, setBurnLife] = useState(false);
  const [selectedReward, setSelectedReward] = useState<string>("");
  const [phase2Preview, setPhase2Preview] = useState(false);
  const [talismanUseMap, setTalismanUseMap] = useState<ReadonlyMap<string, string>>(() => new Map());
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [liveResultPayload, setLiveResultPayload] = useState<TribulationResultPayload | null>(null);
  const [resultSeq, setResultSeq] = useState(0);
  const [resultDismissed, setResultDismissed] = useState(false);
  /** The refreshed view can arrive before this attempt's own result; it must not show the waves early. */
  const [attemptRunning, setAttemptRunning] = useState(false);
  const [needsBareConfirm, setNeedsBareConfirm] = useState<string | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [armTriggerSeq, setArmTriggerSeq] = useState(0);

  useEffect(() => {
    let cancelled = false;
    void loadTribulationTalismanUseMap().then((map) => {
      if (!cancelled) setTalismanUseMap(map);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  const query = useWindowQuery<TribulationReply>(
    "tribulation_detail",
    { kind: "tribulation_detail" },
  );
  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const charQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail",
    { kind: "character_detail", person_id: null },
  );
  const pillQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory",
    { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 200 },
  );
  const talQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "tribulation_talismans",
    { kind: "talisman_detail" },
  );
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "tribulation_abode",
    { kind: "abode_detail" },
  );
  const paginatedPills = usePaginatedInventory({
    firstPageItems: pillQuery.data?.items,
    total: pillQuery.data?.total ?? 0,
    pageSize: 200,
    category: "pill",
    revision,
  });
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  // Scope FX overlay strictly to the clipped hero banner (ZERO full-screen storm fog backdrop).
  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxControllerRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
    }
    return () => {
      controller.dispose();
      fxControllerRef.current = null;
    };
  }, []);

  useEffect(() => {
    if (
      !mountWaveSfxPlayedRef.current &&
      query.data !== null &&
      query.data.current_realm_index >= 2 &&
      query.data.strike_waves > 0
    ) {
      mountWaveSfxPlayedRef.current = true;
      playGameSfx("tribulation_wave");
    }
  }, [query.data]);

  useEffect(() => {
    fxControllerRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  const triggerPreviewAura = (): void => {
    fxControllerRef.current?.trigger("breakthrough_aura", { intensity: 0.78, durationSec: 1.25 });
  };

  const runCommand = async (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "ascension" | "meditate" | "reward" | "retire",
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const isMajorTribulation =
      kind === "ascension" ||
      ((query.data?.current_realm_index ?? 0) >= 2 && (query.data?.strike_waves ?? 0) > 0);
    if (kind === "attempt" || kind === "ascension") {
      setLiveResultPayload(null);
      setResultDismissed(false);
      setAttemptRunning(true);
      if (isMajorTribulation) playGameSfx("tribulation_start");
      fxControllerRef.current?.trigger("breakthrough_aura", { intensity: 0.6, durationSec: 0.9 });
    }
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      setNeedsBareConfirm(null);
      if (kind === "attempt" || kind === "ascension") {
        const outcome = classifyTribulationOutcome(res.message);
        if (outcome === "fatal") {
          playGameSfx("tribulation_fail");
          fxControllerRef.current?.triggerLightningFlash({ intensity: 0.9, durationSec: 0.9 });
        } else if (outcome === "failed") {
          playGameSfx("breakthrough_fail");
          fxControllerRef.current?.triggerLightningFlash({ intensity: 0.72, durationSec: 0.7 });
        } else {
          playGameSfx(isMajorTribulation ? "tribulation_pass" : "breakthrough_success");
          fxControllerRef.current?.trigger("breakthrough", { intensity: 0.85, durationSec: 1.3 });
        }
        if (isMajorTribulation) {
          // The view on screen was read before the attempt; only a fresh read carries this attempt's waves.
          const after = await fetchWindowView<TribulationReply>({ kind: "tribulation_detail" }).catch(() => null);
          rememberTribulationStockNames(worldResetEpoch, personId, stockNames);
          setResultSeq((n) => n + 1);
          setLiveResultPayload(buildTribulationResultPayload(after, outcome, kind === "ascension"));
        }
      } else {
        playUiCue("button_click");
        fxControllerRef.current?.trigger("abode_heal", { intensity: 0.58, durationSec: 1.0 });
      }
    } else {
      if (kind === "attempt" && res.errorCode === "needs_confirm") {
        setNeedsBareConfirm(res.message);
      }
      playUiCue("refusal");
    }
    setAttemptRunning(false);
  };

  const data = query.data;
  const personId = data?.person_id ?? "";
  // A refetch with the same waves keeps the same object, so the result does not reset or scroll again.
  const hydratedSig = JSON.stringify(hydrateTribulationResultPayload(data));
  const hydratedResult = useMemo(() => hydrateTribulationResultPayload(data), [hydratedSig]);
  const storedResult = attemptRunning ? null : hydratedResult;
  const effectiveResult = liveResultPayload ?? (resultDismissed ? null : storedResult);
  const lifeEnded = endsThisLife(effectiveResult);
  const breakthroughPills = filterBreakthroughPills(paginatedPills.items, data?.target_realm_index ?? null);
  const playerLevel = charQuery.data?.level ?? 0;
  const isPeakRealm = data?.is_peak_realm ?? (data?.current_realm_index ?? 0) >= 4;
  // Carry-over stock is keyed by art id or talisman template; kept from before the attempt, as death empties the bag.
  const stockNames = new Map([
    ...(charQuery.data?.plain_arts ?? []).map((a) => [a.art_id, a.name] as const),
    ...(talQuery.data?.talismans ?? []).map((t) => [t.template_id ?? t.item_id, t.name] as const),
  ]);
  const isHeavenlyTribulation = data !== null && data.current_realm_index >= 2 && data.strike_waves > 0;
  const resolveTalUse = (t: TalismanItemDto): string => {
    if (typeof t.use_kind === "string" && t.use_kind.length > 0) return t.use_kind;
    const tpl = (t.template_id ?? "").trim().toLowerCase();
    if (tpl.length > 0 && talismanUseMap.has(tpl)) return talismanUseMap.get(tpl) ?? "";
    const byId = talismanUseMap.get(t.item_id.trim().toLowerCase());
    if (byId !== undefined) return byId;
    return talismanUseMap.get(t.name.trim().toLowerCase()) ?? "";
  };
  const allChargedTalismans = (talQuery.data?.talismans ?? []).filter((t) => t.charges > 0 && !t.reserved && !t.consigned);
  const ownedDefTalismans = allChargedTalismans.filter((t) => {
    const use = resolveTalUse(t);
    return use === "prep_defense" || (use.length === 0 && !t.name.toLowerCase().includes("phá cảnh"));
  });
  const phaCanhCount = resolvePhaCanhCount(data, talQuery.data?.talismans ?? []);
  const activeRewardObj =
    selectedReward.length > 0
      ? (data?.rewards.find((r) => r.reward_id === selectedReward) ?? data?.rewards[0] ?? null)
      : (data?.rewards[0] ?? null);
  const activeReward = activeRewardObj?.reward_id ?? "";
  const bossRevealed = isHeavenlyTribulation && (data?.boss_id ?? "").trim().length > 0;
  const bossPortraitUrl =
    data !== null && isHeavenlyTribulation
      ? resolveTribulationBossPortrait(data.boss_id, data.boss_name, phase2Preview)
      : TRIBULATION_BADGE_ICON;

  return (
    <FullScreenParchmentShell
      kind="tribulation"
      columnWidth={1360}
      testId="window-tribulation"
      footer={
        <TribulationFooterBar
          canAttempt={!busyCmd && !locked && data !== null && !data.pending && !isPeakRealm && !lifeEnded}
          isPeakRealm={isPeakRealm}
          lifeEnded={lifeEnded}
          onArmAttempt={() => setArmTriggerSeq((n) => n + 1)}
          lang={lang}
        />
      }
    >
      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="tribulation-command-status"
        >
          {cmdStatus.ok ? formatBreakthroughOutcome(cmdStatus.message, lang) : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {paginatedPills.pageError !== null && (
        <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} role="alert" data-testid="tribulation-pill-page-error">
          <span>{uiText(lang, `Failed to load remaining pills (${paginatedPills.pageError}).`, `Lỗi tải đan dược (${paginatedPills.pageError}).`, `丹药加载失败（${paginatedPills.pageError}）。`)}</span>
          <button type="button" className="ttd-wood-btn" onClick={paginatedPills.retryPage}>
            {uiText(lang, "Retry", "Thử lại", "重试")}
          </button>
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Reading heavenly tribulation forecast...", "Đang tải thiên kiếp dự báo...", "正在推演天劫征兆...")}
        </div>
      )}

      <QueryErrorNotice query={query} lang={lang} />

      {data !== null && (
        <>
          {data.pending && (
            <div
              role="alert"
              data-testid="tribulation-pending-reward-banner"
              style={{
                ...NOTICE_STYLE,
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                borderColor: "var(--ttd-cinnabar)",
              }}
            >
              <strong>
                {uiText(
                  lang,
                  "Heavenly Tribulation reward waiting — claim below to continue normal play.",
                  "Đang có phần thưởng Thiên Kiếp chờ nhận — hãy chọn thưởng bên dưới.",
                  "天劫奖励待领取——请在下方选择奖励以继续游玩。",
                )}
              </strong>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd || locked || activeReward.length === 0}
                onClick={() =>
                  void runCommand(
                    () => dispatchWindowCommand({ kind: "choose_tribulation_reward", reward_id: activeReward }),
                    "reward",
                  )
                }
              >
                {activeRewardObj !== null
                  ? uiText(lang, `Claim: ${activeRewardObj.title}`, `Nhận: ${activeRewardObj.title}`, `领取：${activeRewardObj.title}`)
                  : uiText(lang, "Claim Selected", "Nhận Ngay", "立即领取")}
              </button>
            </div>
          )}

          <TribulationHeroBanner
            data={data}
            isHeavenlyTribulation={isHeavenlyTribulation}
            concluded={effectiveResult !== null}
            fxStageRef={fxStageRef}
            onPreviewAura={triggerPreviewAura}
            lang={lang}
          />

          {effectiveResult !== null && (
            <TribulationResultView
              key={liveResultPayload !== null ? `live-${resultSeq}` : "stored"}
              result={effectiveResult}
              initialRevealAll={liveResultPayload === null}
              targetRealmIndex={data.target_realm_index}
              stockNames={recallTribulationStockNames(worldResetEpoch, personId) ?? stockNames}
              lang={lang}
              onContinue={() => {
                setLiveResultPayload(null);
                setResultDismissed(true);
              }}
              onProceedToSuccession={() => navigateToWindow("succession", "", "post_death")}
            />
          )}

          {effectiveResult === null && storedResult !== null && (
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ alignSelf: "flex-start" }}
              data-testid="btn-tribulation-reopen-waves"
              onClick={() => {
                playUiCue("button_click");
                setResultDismissed(false);
              }}
            >
              {uiText(lang, "Show Wave Results", "Xem Lại Các Đợt Thiên Kiếp", "查看各波战果")}
            </button>
          )}

          {!lifeEnded && (
            <TribulationConfirmGrid
              data={data}
              charData={charQuery.data}
              talismanDetail={talQuery.data}
              abodeArrayLevel={abodeQuery.data?.array_level ?? 0}
              useTalisman={useTalisman}
              burnLife={burnLife}
              isPeakRealm={isPeakRealm}
              isHeavenlyTribulation={isHeavenlyTribulation}
              bossRevealed={bossRevealed}
              bossPortraitUrl={bossPortraitUrl}
              phase2Preview={phase2Preview}
              onTogglePhase2={() => setPhase2Preview((p) => !p)}
              ownedDefTalismans={ownedDefTalismans}
              phaCanhCount={phaCanhCount}
              lang={lang}
              prepControlsSlot={
                <TribulationPrepControls
                  data={data}
                  lang={lang}
                  quote={data.pending ? null : (charQuery.data?.breakthrough_quote ?? null)}
                  talismanUsed={!data.pending && charQuery.data?.bt_talisman_used === true}
                  breakthroughPills={breakthroughPills}
                  selectedPillId={selectedPillId}
                  onSelectPill={setSelectedPillId}
                  useTalisman={useTalisman}
                  onToggleTalisman={setUseTalisman}
                  burnLife={burnLife}
                  onToggleBurnLife={setBurnLife}
                  phaCanhCount={phaCanhCount}
                  isPeakRealm={isPeakRealm}
                  playerLevel={playerLevel}
                  busyCmd={busyCmd}
                  locked={locked}
                  armTriggerSeq={armTriggerSeq}
                  needsBareConfirm={needsBareConfirm}
                  onCancelBareConfirm={() => setNeedsBareConfirm(null)}
                  onRunCommand={runCommand}
                />
              }
            />
          )}

          {!lifeEnded && (
            <TribulationLowerSections
              data={data}
              lang={lang}
              activeReward={activeReward}
              onSelectReward={setSelectedReward}
              prepCounts={{
                breakthroughPills: breakthroughPills.reduce((sum, p) => sum + Math.max(1, Math.round(p.qty)), 0),
                phaCanhCount,
                defenseTalismans: ownedDefTalismans.length,
              }}
              busyCmd={busyCmd}
              locked={locked}
              onRunCommand={runCommand}
            />
          )}
        </>
      )}
    </FullScreenParchmentShell>
  );
}

export default TribulationScreen;
