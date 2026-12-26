/**
 * Auto-registered `tribulation` full-screen Heavenly Tribulation staging altar backed
 * by live `ViewReq::TribulationDetail`.
 *
 * Uses real `/assets/art/ui_banners/tribulation_storm.png`, disk-verified painted
 * tribulation boss portraits (`/assets/portraits/tribulation/tk_*.webp` + `__p2.webp`),
 * persistent `storm_sky` backdrop + rate-limited `imp_thunder_cloud` /
 * `imp_ko_heaven_shatter` / `heal_lotus_bloom` flipbooks via `NonCombatFxController`,
 * `seal_vermilion.png` wave seals, preparation pills/wards checklist, and audio cues.
 */

import { useEffect, useRef, useState } from "react";
import type {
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
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatRealm,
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
  TRIBULATION_SEAL_VERMILION,
  TRIBULATION_STORM_BANNER,
  loadTribulationTalismanUseMap,
  resolveTribulationBossPortrait,
} from "./tribulation_helpers.js";
import { TribulationPrepControls, filterBreakthroughPills } from "./TribulationPrepControls.js";
import { TribulationLowerSections } from "./TribulationRewardsSection.js";
import { resolvePhaCanhCount } from "./tribulation_logic.js";

export { resolvePhaCanhCount };

export const route: WindowRouteMeta = {
  kind: "tribulation",
  surface: "full_screen",
  titleKey: "ui.tribulation.title",
};

/**
 * Classifies an `ActionAck` (`ok: true`) breakthrough message into audio/VFX outcome buckets (`RC8B-P3-11`).
 * Guarded against empty messages and checks fatal/failed indicators before defaulting to success.
 */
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
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    let cancelled = false;
    void loadTribulationTalismanUseMap().then((map) => {
      if (!cancelled) setTalismanUseMap(map);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  const query = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>("tribulation_detail", { kind: "tribulation_detail" });
  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>("settings", { kind: "settings" });
  const charQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("character_detail", { kind: "character_detail", person_id: null });
  const pillQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>("inventory", { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 200 });
  const talQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>("tribulation_talismans", { kind: "talisman_detail" });
  const paginatedPills = usePaginatedInventory({
    firstPageItems: pillQuery.data?.items,
    total: pillQuery.data?.total ?? 0,
    pageSize: 200,
    category: "pill",
    revision,
  });
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxControllerRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
      controller.attachStormSkyBackdrop();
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
      // Use non-flash aura pre-command so MIN_FLASH_GAP_MS never drops the success burst.
      fxControllerRef.current?.trigger("breakthrough_aura", { intensity: 0.6, durationSec: 0.9 });
    }
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (kind === "attempt" || kind === "ascension") {
        // NOTE: backend returns ActionAck (ok=true) even on tribulation failure/death until structured `survived` is exposed.
        const outcome = classifyTribulationOutcome(res.message);
        if (outcome === "fatal") {
          playGameSfx("tribulation_fail");
          fxControllerRef.current?.triggerLightningFlash({ intensity: 0.9, durationSec: 0.9 });
        } else if (outcome === "failed") {
          playGameSfx("breakthrough_fail");
          fxControllerRef.current?.triggerLightningFlash({ intensity: 0.72, durationSec: 0.7 });
        } else {
          // Heavenly tribulation fires ONLY `tribulation_pass` so `dawn_of_a_new_realm` -> `after_the_tribulation_rain` is never clobbered.
          playGameSfx(isMajorTribulation ? "tribulation_pass" : "breakthrough_success");
          fxControllerRef.current?.trigger("breakthrough", { intensity: 0.85, durationSec: 1.3 });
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

  const preflightItems: PreflightBadgeItem[] = [];
  if (data !== null) {
    const survivalPct = Math.round(data.survival_estimate * 100);
    preflightItems.push({
      id: "survival",
      label: uiText(lang, `Survival ${survivalPct}%`, `Sống sót ${survivalPct}%`),
      tone: survivalPct >= 70 ? "ok" : survivalPct >= 45 ? "warn" : "error",
      icon: survivalPct >= 70 ? "ok" : survivalPct >= 45 ? "warn" : "lock",
      targetKind: "character",
    });
    preflightItems.push({
      id: "waves",
      label: isHeavenlyTribulation
        ? uiText(lang, `${data.strike_waves} Strike Waves`, `${data.strike_waves} Đợt Lôi Kiếp`)
        : uiText(lang, "Minor Breakthrough", "Tiểu Đột Phá"),
      tone: isHeavenlyTribulation && data.strike_waves >= 5 ? "warn" : "neutral",
      icon: isHeavenlyTribulation && data.strike_waves >= 5 ? "warn" : "ok",
    });
    preflightItems.push({
      id: "talismans",
      label:
        ownedDefTalismans.length > 0
          ? uiText(lang, `${ownedDefTalismans.length} Defense Talismans`, `${ownedDefTalismans.length} Phù Hộ Sẵn Sàng`)
          : uiText(lang, "No Defense Talismans", "Chưa Có Hộ Thân Phù"),
      tone: ownedDefTalismans.length > 0 ? "ok" : "warn",
      icon: ownedDefTalismans.length > 0 ? "ok" : "warn",
      targetKind: "talismans",
    });
  }

  return (
    <div
      ref={fxStageRef}
      data-testid="window-tribulation"
      style={{
        position: "relative",
        height: "100%",
        overflow: "hidden",
        backgroundColor: "var(--ttd-lacquer-deep)",
        backgroundImage: `linear-gradient(180deg, var(--ttd-backdrop) 0%, var(--ttd-lacquer-deep) 100%), url("${TRIBULATION_STORM_BANNER}")`,
        backgroundSize: "cover",
        backgroundPosition: "center top",
      }}
    >
      <div
        style={{
          ...LIST_STACK_STYLE,
          position: "relative",
          zIndex: 10,
          height: "100%",
          overflowY: "auto",
          overflowX: "hidden",
          padding: 16,
        }}
      >
        <div
          style={{
            ...LIST_STACK_STYLE,
            maxWidth: 980,
            width: "100%",
            margin: "0 auto",
          }}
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
          <div
            style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
            role="alert"
            data-testid="tribulation-pill-page-error"
          >
            <span>
              {uiText(
                lang,
                `Failed to load remaining breakthrough pills (${paginatedPills.pageError}).`,
                `Không tải được phần đan đột phá còn lại (${paginatedPills.pageError}).`,
                `加载剩余突破丹失败（${paginatedPills.pageError}）。`,
              )}
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={paginatedPills.retryPage}>
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        {paginatedPills.loadingExtra && (
          <div style={NOTICE_STYLE} data-testid="tribulation-pill-loading-extra">
            {uiText(lang, "Loading remaining pills...", "Đang tải thêm đan dược...", "正在加载其余丹药...")}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Reading heavenly tribulation forecast...", "Đang tải thiên kiếp dự báo...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}

        {data !== null && (
          <div className="ttd-parchment-window" style={{ borderRadius: 6, padding: 12, display: "flex", flexDirection: "column", gap: 12 }}>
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
                  borderColor: "var(--ttd-cinnabar-light)",
                }}
              >
                <strong>
                  {uiText(
                    lang,
                    "Heavenly Tribulation reward waiting — claim below to continue normal play.",
                    "Đang có phần thưởng Thiên Kiếp chờ nhận — hãy chọn thưởng bên dưới để tiếp tục.",
                    "天劫奖励待领取——请在下方选择奖励以继续游玩。",
                  )}
                </strong>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || locked || activeReward.length === 0}
                  onClick={() =>
                    void runCommand(
                      () =>
                        dispatchWindowCommand({
                          kind: "choose_tribulation_reward",
                          reward_id: activeReward,
                        }),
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

            <IllustratedFrame
              title={
                isHeavenlyTribulation
                  ? uiText(lang, "Heavenly Tribulation Gate", "Thiên Kiếp Độ Phá")
                  : uiText(lang, "Realm Breakthrough Gate", "Cửa Đột Phá Cảnh Giới")
              }
              subtitle={`${formatRealm(data.current_realm_index, lang)} → ${data.target_realm_name}`}
              iconUrl={TRIBULATION_BADGE_ICON}
              bannerId="tribulation_storm"
              realmTone={data.target_realm_index}
              testId="tribulation-header-frame"
              badge={
                <span
                  style={{
                    ...PILL_BADGE_STYLE,
                    borderColor: data.pending ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                    color: data.pending ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  }}
                >
                  {data.pending
                    ? uiText(lang, "Reward Pending", "Chờ Nhận Thưởng")
                    : uiText(lang, "Preparation", "Chuẩn Bị")}
                </span>
              }
              headerAction={
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-tribulation-preview-aura"
                  onClick={triggerPreviewAura}
                >
                  {uiText(lang, "Aura Pulse", "Xem Hào Quang")}
                </button>
              }
            >
              <div style={{ display: "flex", gap: 14, flexWrap: "wrap", alignItems: "center" }}>
                <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 5 }}>
                  <div style={{ width: 112, height: 112, borderRadius: 6, overflow: "hidden", border: "2px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-lacquer-deep)", boxShadow: "0 4px 16px var(--ttd-shadow)" }}>
                    <img src={bossPortraitUrl} alt={data.boss_name} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
                  </div>
                  {bossRevealed && (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 8px" }}
                      onClick={() => setPhase2Preview((p) => !p)}
                    >
                      {phase2Preview
                        ? uiText(lang, "Phase 1 Form", "Hình Thái 1")
                        : uiText(lang, "Phase 2 Wrath", "Hình Thái 2")}
                    </button>
                  )}
                </div>

                <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 8 }}>
                  <div
                    style={{
                      fontFamily: "var(--ttd-font-heading)",
                      fontSize: "var(--ttd-text-heading)",
                      fontWeight: 700,
                      color: "var(--ttd-ink-link)",
                    }}
                    data-testid="tribulation-boss-name"
                  >
                    {isHeavenlyTribulation
                      ? data.boss_name
                      : uiText(lang, "Foundation / Qi Breakthrough (no heavenly boss)", "Đột phá bình cảnh (không có thiên kiếp)", "小境界突破（无天劫boss）")}
                  </div>
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(120px, 1fr))", gap: 8 }}>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Target Realm", "Cảnh Giới Đích")}</span>
                      <span style={KPI_VALUE_STYLE}>{data.target_realm_name}</span>
                    </div>
                    {isHeavenlyTribulation && (
                      <div style={KPI_BOX_STYLE}>
                        <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Strike Waves", "Số Đợt Sét")}</span>
                        <span style={KPI_VALUE_STYLE}>{data.strike_waves}</span>
                      </div>
                    )}
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Survival Odds", "Xác Suất Sống")}</span>
                      <span
                        style={{
                          ...KPI_VALUE_STYLE,
                          color:
                            data.survival_estimate >= 0.7
                              ? "var(--ttd-jade)"
                              : data.survival_estimate >= 0.45
                                ? "var(--ttd-amber-wood)"
                                : "var(--ttd-cinnabar-light)",
                        }}
                      >
                        {formatNum(data.survival_estimate * 100, 0)}%
                      </span>
                    </div>
                  </div>

                  {isHeavenlyTribulation ? (
                    <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Wave Seals:", "Ấn Lôi Kiếp:")}</span>
                      {Array.from({ length: Math.min(9, data.strike_waves) }, (_, i) => (
                        <img
                          key={`wave-seal-${i}`}
                          src={TRIBULATION_SEAL_VERMILION}
                          alt=""
                          aria-hidden="true"
                          width={22}
                          height={22}
                          style={{ objectFit: "contain", opacity: i < 3 ? 1 : 0.72 }}
                        />
                      ))}
                    </div>
                  ) : (
                    <div style={SUBTLE_LABEL_STYLE}>
                      {uiText(lang, "Minor realm breakthrough — no heavenly lightning waves.", "Đột phá tiểu cảnh giới — không có lôi kiếp.")}
                    </div>
                  )}

                  <div className="ttd-kit-bar-trough" style={{ height: 11 }}>
                    <div
                      style={{
                        height: "100%",
                        width: `${Math.max(4, Math.min(100, data.survival_estimate * 100)).toFixed(1)}%`,
                        backgroundColor:
                          data.survival_estimate >= 0.7
                            ? "var(--ttd-cult-bar-fill)"
                            : data.survival_estimate >= 0.45
                              ? "var(--ttd-brass-bright)"
                              : "var(--ttd-cinnabar)",
                        borderRadius: 2,
                      }}
                    />
                  </div>
                </div>
              </div>

              <BuildPreflightStrip items={preflightItems} lang={lang} testId="tribulation-preflight" />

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
                onRunCommand={runCommand}
              />
            </IllustratedFrame>

            <TribulationLowerSections
              data={data}
              lang={lang}
              activeReward={activeReward}
              onSelectReward={setSelectedReward}
              busyCmd={busyCmd}
              locked={locked}
              onRunCommand={runCommand}
            />
          </div>
        )}
        </div>
      </div>
    </div>
  );
}

export default TribulationScreen;
