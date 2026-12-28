/**
 * Auto-registered `tribulation` full-screen Heavenly Tribulation Confirmation Hall
 * (`V19` TR-01..TR-07).
 *
 * Mounted inside `<FullScreenParchmentShell kind="tribulation" columnWidth={1360}>`,
 * removing the `4.72x` upscaled full-viewport `tribulation_storm.png` + purple fog
 * backdrop and scoping storm FX strictly inside `TribulationHeroBanner`.
 */

import { useEffect, useRef, useState } from "react";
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
  formatUserCommandError,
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
  resolveTribulationBossPortrait,
} from "./tribulation_helpers.js";
import { TribulationConfirmGrid } from "./TribulationConfirmGrid.js";
import { TribulationFooterBar } from "./TribulationFooterBar.js";
import { TribulationHeroBanner } from "./TribulationHeroBanner.js";
import { TribulationPrepControls, filterBreakthroughPills } from "./TribulationPrepControls.js";
import { TribulationResultView } from "./TribulationResultView.js";
import { TribulationLowerSections } from "./TribulationRewardsSection.js";
import {
  buildTribulationResultPayload,
  resolvePhaCanhCount,
  type ExtendedTribulationDetailView,
  type TribulationResultPayload,
} from "./tribulation_logic.js";

export { resolvePhaCanhCount };

export const route: WindowRouteMeta = {
  kind: "tribulation",
  surface: "full_screen",
  titleKey: "ui.tribulation.title",
};

function classifyTribulationOutcome(message: string): "success" | "fatal" | "failed" {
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
  const { revision } = useWindowRuntimeEpoch();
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
  const [resultPayload, setResultPayload] = useState<TribulationResultPayload | null>(null);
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

  const query = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>(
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
        if (query.data !== null && isMajorTribulation) {
          const hpStat = charQuery.data?.stats.find((s) => s.key === "hp" || s.key === "hp_max")?.total ?? 600;
          const qiStat = charQuery.data?.stats.find((s) => s.key === "qi" || s.key === "qi_max")?.total ?? 200;
          const pb = (talQuery.data?.talismans ?? []).find((t) => t.is_phu_bao && !t.reserved && !t.consigned);
          setResultPayload(
            buildTribulationResultPayload(
              query.data as ExtendedTribulationDetailView,
              outcome,
              res.message,
              kind === "ascension",
              hpStat,
              qiStat,
              pb?.charges ?? 0,
              pb?.max_charges ?? 0,
            ),
          );
        }
      } else {
        playUiCue("button_click");
        fxControllerRef.current?.trigger("abode_heal", { intensity: 0.58, durationSec: 1.0 });
      }
      query.refetch();
      charQuery.refetch();
      pillQuery.refetch();
      talQuery.refetch();
    } else {
      if (kind === "attempt" && res.errorCode === "needs_confirm") {
        setNeedsBareConfirm(res.message);
      }
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const breakthroughPills = filterBreakthroughPills(paginatedPills.items, data?.target_realm_index ?? null);
  const playerLevel = charQuery.data?.level ?? 0;
  const isPeakRealm = (data?.current_realm_index ?? 0) >= 4;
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
          canAttempt={!busyCmd && !locked && data !== null && !data.pending && !isPeakRealm}
          isPeakRealm={isPeakRealm}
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
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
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

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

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
            fxStageRef={fxStageRef}
            onPreviewAura={triggerPreviewAura}
            lang={lang}
          />

          {resultPayload !== null && (
            <TribulationResultView
              result={resultPayload}
              targetRealmIndex={data.target_realm_index}
              fallbackReplayFightId={data.replay_fight_id}
              lang={lang}
              onContinue={() => setResultPayload(null)}
            />
          )}

          <TribulationConfirmGrid
            data={data}
            charData={charQuery.data}
            talismanDetail={talQuery.data}
            abodeGrade={abodeQuery.data?.abode_grade ?? 0}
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
        </>
      )}
    </FullScreenParchmentShell>
  );
}

export default TribulationScreen;
