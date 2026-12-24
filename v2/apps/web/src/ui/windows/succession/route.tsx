/**
 * Auto-registered `succession` full-screen Samsara & Succession hall backed by live
 * `ViewReq::SuccessionDetail`.
 *
 * Uses `NonCombatFxController` (`samsara` backdrop + `succession` burst), interactive
 * `LineageTreeCanvas`, painted heir portrait cards with `frame_portrait_realm_{0..4}.png`
 * rings, heirloom/Dao legacy inheritance preview, `succeed_life`, `retire_peacefully`,
 * `finalize_sandbox_death`, and observer detach. Respects post-death Back locking.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, SuccessionDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import { LineageTreeCanvas } from "../../widgets/LineageTreeCanvas.js";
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
  WATERMARK_BAGUA_URL,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../character/portrait_resolver.js";
import {
  SUCCESSION_BANNER_ID,
  SUCCESSION_MEMORIAL_ICON,
  SUCCESSION_SEAL_JADE,
  SUCCESSION_SEAL_VERMILION,
  buildSuccessionLineageGraph,
  resolveHeirloomIcon,
  resolveRealmRingFrame,
} from "./succession_helpers.js";

export const route: WindowRouteMeta = {
  kind: "succession",
  surface: "full_screen",
  titleKey: "ui.succession.title",
};

function SuccessionScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedHeirId, setSelectedHeirId] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
      controller.attachSamsaraBackdrop();
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const query = useWindowQuery<SuccessionDetailView & { readonly kind: "succession_detail" }>(
    "succession_detail",
    { kind: "succession_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "succession_heirlooms_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 80 },
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    pulseSamsara = false,
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playGameSfx("breakthrough_success");
      if (pulseSamsara && fxRef.current !== null) {
        fxRef.current.trigger("succession", { intensity: 0.85, durationSec: 1.4 }, performance.now());
        fxRef.current.advance(0.18);
      }
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const activeHeir = selectedHeirId ?? data?.heirs[0]?.person_id ?? null;
  const transferableHeirlooms = (invQuery.data?.items ?? []).filter((it) => !it.bound);

  const lineageGraph = useMemo(() => {
    if (data === null) return null;
    return buildSuccessionLineageGraph(data, manifest);
  }, [data, manifest]);

  return (
    <div
      ref={fxStageRef}
      data-testid="window-succession"
      data-post-death={data?.post_death ? "true" : "false"}
      style={{
        position: "relative",
        height: "100%",
        overflowY: "auto",
        overflowX: "hidden",
        padding: 16,
        backgroundColor: "var(--ttd-lacquer-deep)",
      }}
    >
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        style={{
          position: "fixed",
          right: "4%",
          bottom: "4%",
          width: 280,
          height: 280,
          objectFit: "contain",
          opacity: 0.06,
          pointerEvents: "none",
          zIndex: 1,
        }}
      />

      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, maxWidth: 980, margin: "0 auto", position: "relative", zIndex: 10 }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="succession-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading lineage ledger...", "Đang tải sổ truyền thừa...")}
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
              title={
                data.post_death
                  ? uiText(lang, "Legacy & Succession", "Di Trạch & Truyền Thừa")
                  : uiText(lang, "Lineage & Heir Planning", "Gia Tộc & Người Kế Vị")
              }
              subtitle={
                data.death_cause !== null
                  ? `${data.person_name} — ${data.death_cause}`
                  : data.person_name
              }
              iconUrl={data.post_death ? SUCCESSION_SEAL_VERMILION : SUCCESSION_SEAL_JADE}
              bannerId={SUCCESSION_BANNER_ID}
              realmTone={data.peak_realm_index}
              badge={
                <span
                  style={{
                    ...PILL_BADGE_STYLE,
                    borderColor: data.post_death ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                    color: data.post_death ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  }}
                >
                  {data.post_death
                    ? uiText(lang, "Fallen (Back Locked)", "Đã Vẫn Lạc")
                    : uiText(lang, "Living", "Còn Sống")}
                </span>
              }
            >
              <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))", gap: 8 }}>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Age", "Tuổi thọ")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatNum(data.age, 1)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Peak Realm", "Cảnh giới cao nhất")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatRealm(data.peak_realm_index, lang)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Estate", "Di sản")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatLt(data.estate_lt)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Past Lives", "Tiền kiếp")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.past_lives_count}</span>
                </div>
              </div>

              {data.post_death && (
                <div style={ERROR_NOTICE_STYLE}>
                  {uiText(
                    lang,
                    "This life has ended. Return-to-map is disabled until you choose an heir, reincarnate, or detach to Observer mode.",
                    "Đời này đã khép lại. Không thể quay về bản đồ trước khi chọn người kế vị, luân hồi hoặc chuyển sang Quan Sát.",
                  )}
                </div>
              )}

              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || !data.post_death}
                  title={
                    !data.post_death
                      ? uiText(lang, "Succession activates only after the current life ends.", "Truyền thừa chỉ mở sau khi kết thúc kiếp hiện tại.")
                      : undefined
                  }
                  data-testid="btn-succession-succeed"
                  onClick={() =>
                    void runAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "succeed_life",
                          heir_id: activeHeir,
                        }),
                      true,
                    )
                  }
                >
                  {activeHeir !== null
                    ? uiText(lang, "Pass Mantle to Heir", "Truyền Vị Cho Người Kế Thừa")
                    : uiText(lang, "Select Default Heir", "Chọn Người Kế Vị Mặc Định")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd || !data.post_death}
                  title={
                    !data.post_death
                      ? uiText(lang, "Available only after death; selects eldest living child or any living heir.", "Chỉ mở sau khi mất; chọn con trưởng hoặc tu sĩ còn sống.")
                      : uiText(lang, "Passes estate to eldest living child or another living cultivator.", "Truyền di sản cho con trưởng hoặc tu sĩ còn sống.")
                  }
                  data-testid="btn-succession-rebirth"
                  onClick={() =>
                    void runAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "succeed_life",
                          heir_id: null,
                        }),
                      true,
                    )
                  }
                >
                  {uiText(lang, "Default Heir (Eldest / Living)", "Kế Vị Mặc Định (Trưởng / Sống)")}
                </button>
                {!data.post_death && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-succession-retire"
                    onClick={() =>
                      void runAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "end_playthrough",
                            retire_peacefully: true,
                          }),
                        true,
                      )
                    }
                  >
                    {uiText(lang, "Retire Peacefully", "Quy Ẩn Thanh Nhàn")}
                  </button>
                )}
                {data.can_detach_observer && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-succession-detach-observer"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "set_observer_mode",
                          enabled: true,
                          detach: true,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Detach to Observer", "Chuyển Sang Quan Sát")}
                  </button>
                )}
                {data.sandbox_active && data.post_death && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-succession-finalize-sandbox"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({ kind: "finalize_sandbox_death" }),
                      )
                    }
                  >
                    {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Sandbox")}
                  </button>
                )}
              </div>
            </IllustratedFrame>

            {lineageGraph !== null && (
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <img src={SUCCESSION_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} />
                    {uiText(lang, "Blood & Master-Disciple Lineage Tree", "Gia Phả Huyết Mạch & Sư Môn")}
                  </span>
                </h3>
                <LineageTreeCanvas
                  nodes={lineageGraph.nodes}
                  edges={lineageGraph.edges}
                  locale={lang}
                  height={250}
                  onSelectPerson={(personId) => {
                    if (data.heirs.some((h) => h.person_id === personId)) {
                      setSelectedHeirId(personId);
                    } else {
                      navigateToWindow("character", personId);
                    }
                  }}
                />
              </section>
            )}

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Heirloom & Dao Legacy Preview", "Di Sản & Truyền Thừa Đạo Thống")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{transferableHeirlooms.length}</span>
              </h3>
              {transferableHeirlooms.length === 0 ? (
                <div style={NOTICE_STYLE} data-testid="succession-heirlooms-empty">
                  {uiText(
                    lang,
                    "No unbound items currently held to pass on as heirlooms.",
                    "Hiện không có vật phẩm không khóa nào để truyền lại.",
                  )}
                </div>
              ) : (
                <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(185px, 1fr))", gap: 8 }}>
                  {transferableHeirlooms.slice(0, 12).map((item) => (
                    <div
                      key={item.id}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        gap: 8,
                        padding: "7px 9px",
                        borderRadius: 4,
                        border: "1px solid var(--ttd-parchment-border)",
                        backgroundColor: "var(--ttd-parchment-light)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      <img
                        src={resolveHeirloomIcon(item.template_id ?? item.id, item.kind)}
                        alt={item.name}
                        width={30}
                        height={30}
                        style={{
                          flexShrink: 0,
                          objectFit: "contain",
                          borderRadius: 3,
                          backgroundColor: "var(--ttd-lacquer-deep)",
                          padding: 2,
                        }}
                      />
                      <div style={{ minWidth: 0 }}>
                        <strong style={{ display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {item.name}
                        </strong>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                          {formatLt(item.value_lt)} · G{item.grade}
                        </span>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Eligible Heirs", "Ứng Viên Kế Thừa")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.heirs.length}</span>
              </h3>
              {data.heirs.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(
                    lang,
                    "No eligible children, disciples, or clan heirs found. Default rebirth remains available.",
                    "Chưa có con cháu, đệ tử hay tộc nhân phù hợp. Có thể chọn luân hồi mặc định.",
                  )}
                </div>
              ) : (
                <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(245px, 1fr))", gap: 8 }}>
                  {data.heirs.map((heir) => {
                    const selected = activeHeir === heir.person_id;
                    const portraitUrl = resolvePortraitUrl(
                      {
                        person_id: heir.person_id,
                        name: heir.name,
                        age: heir.age,
                        realm_index: heir.realm_index,
                        sect_id: null,
                        sect_name: heir.sect_name,
                      },
                      manifest,
                    );
                    return (
                      <div
                        key={heir.person_id}
                        style={{
                          display: "flex",
                          gap: 9,
                          alignItems: "center",
                          padding: 10,
                          borderRadius: 4,
                          border: `1.5px solid ${selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                          backgroundColor: selected ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
                        }}
                      >
                        <div style={{ position: "relative", width: 52, height: 52, flexShrink: 0 }}>
                          <img
                            src={portraitUrl}
                            alt={heir.name}
                            width={46}
                            height={46}
                            style={{
                              position: "absolute",
                              left: 3,
                              top: 3,
                              objectFit: "cover",
                              borderRadius: "50%",
                            }}
                          />
                          <img
                            src={resolveRealmRingFrame(heir.realm_index)}
                            alt=""
                            aria-hidden="true"
                            width={52}
                            height={52}
                            style={{ position: "relative", display: "block", pointerEvents: "none" }}
                          />
                        </div>
                        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                            <strong style={{ color: "var(--ttd-ink-gilt)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                              {heir.name}
                            </strong>
                            <span style={PILL_BADGE_STYLE}>{humanizeSlug(heir.relation)}</span>
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {formatRealm(heir.realm_index, lang)} · {formatNum(heir.age, 0)}{" "}
                            {uiText(lang, "yr", "tuổi")}
                            {heir.sect_name !== null ? ` · ${heir.sect_name}` : ""}
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                            {formatLt(heir.estate_lt)}
                          </div>
                          <div style={FILTER_ROW_STYLE}>
                            <button
                              type="button"
                              className={`ttd-btn ttd-btn-compact ${selected ? "ttd-btn-active" : ""}`}
                              data-testid={`heir-select-${heir.person_id}`}
                              onClick={() => setSelectedHeirId(heir.person_id)}
                            >
                              {selected ? uiText(lang, "Selected", "Đã chọn") : uiText(lang, "Select", "Chọn")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              onClick={() => navigateToWindow("character", heir.person_id)}
                            >
                              {uiText(lang, "Inspect", "Xem")}
                            </button>
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </section>
          </div>
        )}
      </div>
    </div>
  );
}

export default SuccessionScreen;
