/**
 * Auto-registered `succession` full screen backed by live `ViewReq::SuccessionDetail`.
 *
 * Displays life summary, estate value, eligible heir picker, rebirth / lineage
 * succession (`Command::SucceedLife`), sandbox finalization (`FinalizeSandboxDeath`),
 * and observer detach (`SetObserverMode`). Respects post-death Back hiding.
 */

import { useState } from "react";
import type { SuccessionDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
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
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "succession",
  surface: "full_screen",
  titleKey: "ui.succession.title",
};

function SuccessionScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedHeirId, setSelectedHeirId] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<SuccessionDetailView & { readonly kind: "succession_detail" }>(
    "succession_detail",
    { kind: "succession_detail" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;
  const activeHeir = selectedHeirId ?? data?.heirs[0]?.person_id ?? null;

  return (
    <div
      data-testid="window-succession"
      data-post-death={data?.post_death ? "true" : "false"}
      style={{
        height: "100%",
        overflowY: "auto",
        padding: 16,
        backgroundColor: "var(--ttd-rosewood)",
      }}
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, maxWidth: 960, margin: "0 auto" }}>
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
          <>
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
              emblemLabel={data.post_death ? "TỊCH" : "THỪA"}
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
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))",
                  gap: 8,
                }}
              >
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
                  disabled={busyCmd}
                  data-testid="btn-succession-succeed"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "succeed_life",
                        heir_id: activeHeir,
                      }),
                    )
                  }
                >
                  {activeHeir !== null
                    ? uiText(lang, "Pass Mantle to Heir", "Truyền Vị Cho Người Kế Thừa")
                    : uiText(lang, "Reincarnate New Life", "Luân Hồi Chuyển Thế")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  data-testid="btn-succession-rebirth"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "succeed_life",
                        heir_id: null,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Default Rebirth", "Chuyển Thế Mặc Định")}
                </button>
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
                <div
                  style={{
                    display: "grid",
                    gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))",
                    gap: 8,
                  }}
                >
                  {data.heirs.map((heir) => {
                    const selected = activeHeir === heir.person_id;
                    return (
                      <div
                        key={heir.person_id}
                        style={{
                          display: "flex",
                          flexDirection: "column",
                          gap: 5,
                          padding: 10,
                          borderRadius: 4,
                          border: `1px solid ${selected ? "var(--ttd-amber-wood)" : "var(--ttd-gilt)"}`,
                          backgroundColor: selected ? "var(--ttd-parchment-dim)" : "var(--ttd-recess)",
                        }}
                      >
                        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                          <strong style={{ color: "var(--ttd-brass)" }}>{heir.name}</strong>
                          <span style={PILL_BADGE_STYLE}>{humanizeSlug(heir.relation)}</span>
                        </div>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {formatRealm(heir.realm_index, lang)} · {formatNum(heir.age, 0)}{" "}
                          {uiText(lang, "yr", "tuổi")}
                          {heir.sect_name !== null ? ` · ${heir.sect_name}` : ""}
                        </div>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)" }}>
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
                    );
                  })}
                </div>
              )}
            </section>
          </>
        )}
      </div>
    </div>
  );
}

export default SuccessionScreen;
