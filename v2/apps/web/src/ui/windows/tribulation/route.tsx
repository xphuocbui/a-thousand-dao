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
import type { TribulationDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  formatRealm,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  TRIBULATION_BADGE_ICON,
  TRIBULATION_PREP_CHECKLIST,
  TRIBULATION_SEAL_VERMILION,
  TRIBULATION_STORM_BANNER,
  resolveTribulationBossPortrait,
} from "./tribulation_helpers.js";

export const route: WindowRouteMeta = {
  kind: "tribulation",
  surface: "full_screen",
  titleKey: "ui.tribulation.title",
};

function TribulationScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxControllerRef = useRef<NonCombatFxController | null>(null);
  const [selectedReward, setSelectedReward] = useState<string>("");
  const [phase2Preview, setPhase2Preview] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>(
    "tribulation_detail",
    { kind: "tribulation_detail" },
  );

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxControllerRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
      controller.attachStormSkyBackdrop();
      controller.triggerLightningFlash({ intensity: 0.55, durationSec: 0.7 }, performance.now());
      controller.advance(0.14);
    }
    playGameSfx("tribulation_wave");
    return () => {
      controller.dispose();
      fxControllerRef.current = null;
    };
  }, []);

  const triggerPreviewAura = (useThunder = false): void => {
    const controller = fxControllerRef.current;
    if (controller === null) return;
    if (useThunder) {
      controller.triggerLightningFlash({ intensity: 0.8, durationSec: 0.7 }, performance.now());
    } else {
      controller.trigger("breakthrough_aura", { intensity: 0.78, durationSec: 1.25 }, performance.now());
    }
    controller.advance(0.18);
  };

  const runCommand = async (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "reward",
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    if (kind === "attempt") {
      playGameSfx("tribulation_start");
      triggerPreviewAura(true);
    }
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playGameSfx(kind === "attempt" ? "tribulation_pass" : "breakthrough_success");
      fxControllerRef.current?.trigger("breakthrough", { intensity: 0.85, durationSec: 1.3 }, performance.now());
      fxControllerRef.current?.advance(0.18);
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const activeReward =
    selectedReward.length > 0 ? selectedReward : (data?.rewards[0]?.reward_id ?? "");
  const bossPortraitUrl =
    data !== null
      ? resolveTribulationBossPortrait(data.boss_id, data.boss_name, phase2Preview)
      : "";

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
      label: uiText(lang, `${data.strike_waves} Strike Waves`, `${data.strike_waves} Đợt Lôi Kiếp`),
      tone: data.strike_waves >= 5 ? "warn" : "neutral",
      icon: data.strike_waves >= 5 ? "warn" : "ok",
    });
    preflightItems.push({
      id: "talismans",
      label: uiText(lang, "Check Defense Talismans", "Kiểm Tra Hộ Thân Phù"),
      tone: "warn",
      icon: "warn",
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
        overflowY: "auto",
        overflowX: "hidden",
        padding: 16,
        backgroundColor: "var(--ttd-lacquer-deep)",
        backgroundImage: `linear-gradient(180deg, var(--ttd-backdrop) 0%, var(--ttd-lacquer-deep) 100%), url("${TRIBULATION_STORM_BANNER}")`,
        backgroundSize: "cover",
        backgroundPosition: "center top",
      }}
    >
      <WindowTooltipPortal />

      <div
        style={{
          ...LIST_STACK_STYLE,
          maxWidth: 980,
          margin: "0 auto",
          position: "relative",
          zIndex: 10,
        }}
      >
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="tribulation-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Reading heavenly tribulation forecast...", "Đang tải thiên kiếp dự báo...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {query.error}
          </div>
        )}

        {data !== null && (
          <div className="ttd-parchment-window" style={{ borderRadius: 6, padding: 12, display: "flex", flexDirection: "column", gap: 12 }}>
            <IllustratedFrame
              title={uiText(lang, "Heavenly Tribulation Gate", "Thiên Kiếp Độ Phá")}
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
                    ? uiText(lang, "Active Crisis", "Đang Độ Kiếp")
                    : uiText(lang, "Preparation", "Chuẩn Bị")}
                </span>
              }
              headerAction={
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-tribulation-preview-aura"
                  onClick={() => triggerPreviewAura(false)}
                >
                  {uiText(lang, "Aura Pulse", "Xem Hào Quang")}
                </button>
              }
            >
              <div style={{ display: "flex", gap: 14, flexWrap: "wrap", alignItems: "center" }}>
                <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 5 }}>
                  <div
                    style={{
                      width: 112,
                      height: 112,
                      borderRadius: 6,
                      overflow: "hidden",
                      border: "2px solid var(--ttd-cinnabar)",
                      backgroundColor: "var(--ttd-lacquer-deep)",
                      boxShadow: "0 4px 16px var(--ttd-shadow)",
                    }}
                  >
                    <img
                      src={bossPortraitUrl}
                      alt={data.boss_name}
                      style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                    />
                  </div>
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
                    {data.boss_name}
                  </div>
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(120px, 1fr))", gap: 8 }}>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Target Realm", "Cảnh Giới Đích")}</span>
                      <span style={KPI_VALUE_STYLE}>{data.target_realm_name}</span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Strike Waves", "Số Đợt Sét")}</span>
                      <span style={KPI_VALUE_STYLE}>{data.strike_waves}</span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Survival Odds", "Xác Suất Sống")}</span>
                      <span
                        style={{
                          ...KPI_VALUE_STYLE,
                          color: data.survival_estimate >= 0.7 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                        }}
                      >
                        {formatNum(data.survival_estimate * 100, 0)}%
                      </span>
                    </div>
                  </div>

                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                    <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Wave Seals:", "Ấn Lôi Kiếp:")}</span>
                    {Array.from({ length: Math.min(9, Math.max(1, data.strike_waves)) }, (_, i) => (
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

              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd}
                  data-testid="btn-tribulation-attempt"
                  onClick={() =>
                    void runCommand(
                      () =>
                        dispatchWindowCommand({
                          kind: "attempt_breakthrough",
                          pill_item_id: null,
                          use_talisman: true,
                        }),
                      "attempt",
                    )
                  }
                >
                  {uiText(lang, "Attempt Breakthrough", "Bắt Đầu Độ Kiếp")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-tribulation-playback"
                  onClick={() =>
                    navigateToWindow(
                      "fight",
                      data.replay_fight_id ?? data.person_id ?? "",
                      "playback",
                    )
                  }
                >
                  {data.replay_fight_id !== null
                    ? uiText(lang, "View Strike Playback", "Xem Lại Lôi Kiếp")
                    : uiText(lang, "Open Fight Preview", "Xem Trận Mẫu")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  onClick={() => navigateToWindow("dao_do", data.person_id ?? "")}
                >
                  {uiText(lang, "Open Dao Do", "Mở Đạo Đồ")}
                </button>
              </div>
            </IllustratedFrame>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Preparation Pills & Wards", "Chuẩn Bị Đan Phù & Hộ Trận")}</span>
              </h3>
              <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(190px, 1fr))", gap: 8 }}>
                {TRIBULATION_PREP_CHECKLIST.map((item) => (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => navigateToWindow(item.targetKind, "")}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      padding: "7px 9px",
                      borderRadius: 4,
                      border: "1px solid var(--ttd-parchment-border)",
                      backgroundColor: "var(--ttd-parchment-light)",
                      color: "var(--ttd-ink-dark)",
                      fontSize: "var(--ttd-text-compact)",
                      textAlign: "left",
                      cursor: "pointer",
                    }}
                  >
                    <img
                      src={item.iconUrl}
                      alt=""
                      aria-hidden="true"
                      width={28}
                      height={28}
                      style={{
                        flexShrink: 0,
                        objectFit: "contain",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-lacquer-deep)",
                        padding: 2,
                      }}
                    />
                    <strong>{uiText(lang, item.en, item.vi)}</strong>
                  </button>
                ))}
              </div>
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Post-Tribulation Rewards", "Thưởng Sau Độ Kiếp")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.rewards.length}</span>
              </h3>
              <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 8 }}>
                {data.rewards.map((reward) => {
                  const selected = activeReward === reward.reward_id;
                  return (
                    <button
                      key={reward.reward_id}
                      type="button"
                      data-testid={`tribulation-reward-${reward.reward_id}`}
                      onClick={() => setSelectedReward(reward.reward_id)}
                      style={{
                        display: "flex",
                        flexDirection: "column",
                        gap: 4,
                        padding: 10,
                        borderRadius: 4,
                        border: `1.5px solid ${selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                        backgroundColor: selected ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
                        color: "var(--ttd-ink-dark)",
                        fontFamily: "var(--ttd-font-body)",
                        textAlign: "left",
                        cursor: "pointer",
                      }}
                    >
                      <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                        {reward.title}
                      </strong>
                      <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                        {reward.summary}
                      </span>
                    </button>
                  );
                })}
              </div>
              <div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || !data.pending || activeReward.length === 0}
                  title={
                    !data.pending
                      ? uiText(lang, "Survive a pending heavenly tribulation to claim a reward.", "Cần vượt qua thiên kiếp đang chờ để nhận phần thưởng.")
                      : undefined
                  }
                  data-testid="btn-tribulation-claim-reward"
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
                  {data.pending
                    ? uiText(lang, "Choose Selected Reward", "Chọn Phần Thưởng")
                    : uiText(lang, "No Pending Reward", "Chưa Có Phần Thưởng")}
                </button>
              </div>
            </section>

            {data.prep_notes.length > 0 && (
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Preparation Notes", "Ghi Chú Chuẩn Bị")}</span>
                </h3>
                <ul style={{ margin: 0, paddingLeft: 18, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                  {data.prep_notes.map((note, idx) => (
                    <li key={`prep-${idx}`}>{note}</li>
                  ))}
                </ul>
              </section>
            )}
          </div>
        )}
      </div>
    </div>
  );
}

export default TribulationScreen;
