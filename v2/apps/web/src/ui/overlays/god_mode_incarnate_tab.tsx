/**
 * Full v1 `Incarnate` tab for `GodModeDrawer.tsx` (CRITICAL #2, `god_mode_drawer.gd:7282-7635`).
 *
 * Renders:
 * - Target cultivator picker (`Pick`, `Pick on Map`) + target portrait card
 * - `HostComparisonCard`: Current Host vs Target Vessel (Realm, Spirit Stones, Age/Lifespan,
 *   Ties, Items, Natal Treasure + numeric deltas)
 * - Blocked-reason badge (dead, beast, already current host, still embodied -> detach first)
 * - `Possess Cultivator` with Cancel-first cinnabar confirmation dispatching `Command::PossessNpc`
 * - `Detach to Observer`, `Return to Mortal Play`, `Return to Previous Host`, and Prior Hosts list (`Select`/`View`)
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { CharacterView, ObserverDashboardView } from "@ttd/bridge-types";
import {
  dispatchWindowCommand,
  formatLt,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import {
  recordPriorHost,
  useGodSessionSnapshot,
  type GodMapPickMode,
} from "./god_mode_state_store.js";

export interface GodModeIncarnateTabProps {
  readonly lang: UiLang;
  readonly targetId: string;
  readonly currentYear: number;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly hasEmbodiedPlayer: boolean;
  readonly playerId: string | null;
  readonly onSetTargetId: (pid: string) => void;
  readonly onPickTarget: () => void;
  readonly onPickOnMap: (mode: GodMapPickMode, field: string) => void;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>, okSfx?: string) => Promise<void>;
}

const COMPARE_ROW_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "82px minmax(0, 1fr) minmax(0, 1fr) 54px",
  gap: 4,
  padding: "3px 4px",
  fontSize: "var(--ttd-text-xs)",
  borderBottom: "1px solid var(--ttd-parchment-border)",
  alignItems: "center",
};

function formatSignedDelta(delta: number, suffix = ""): string {
  if (!Number.isFinite(delta) || delta === 0) return "0";
  const rounded = Math.round(delta);
  return `${rounded > 0 ? "+" : ""}${rounded}${suffix}`;
}

export function GodModeIncarnateTab({
  lang,
  targetId,
  currentYear,
  busyCmd,
  sandboxOn,
  hasEmbodiedPlayer,
  playerId,
  onSetTargetId,
  onPickTarget,
  onPickOnMap,
  onRunAction,
}: GodModeIncarnateTabProps) {
  const [confirmPossessPid, setConfirmPossessPid] = useState<string | null>(null);
  const godSession = useGodSessionSnapshot();

  const cleanTarget = targetId.trim();
  const validTargetPid = /^p\d+$/i.test(cleanTarget);
  const currentHostQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `god_incarnate_cur:${playerId ?? "none"}`,
    { kind: "character_detail", person_id: null },
    hasEmbodiedPlayer,
  );
  const targetQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `god_incarnate_target:${validTargetPid ? cleanTarget : "none"}`,
    { kind: "character_detail", person_id: validTargetPid ? cleanTarget : null },
    validTargetPid,
  );

  const curHost = hasEmbodiedPlayer ? currentHostQuery.data : null;
  const targetChar = validTargetPid ? targetQuery.data : null;

  const blockedReason: string | null = !sandboxOn
    ? uiText(lang, "Enable Sandbox Mode first.", "Hãy bật Sandbox trước.", "请先开启沙盒模式。")
    : hasEmbodiedPlayer
      ? uiText(lang, "Detach to Observer Mode before possessing another vessel.", "Hãy tách sang Quan Sát trước khi nhập thể tu sĩ khác.", "请先脱离当前躯壳进入观想模式，再行降世夺舍。")
      : !validTargetPid || targetChar === null
        ? uiText(lang, "Select a living cultivator vessel.", "Chọn một tu sĩ còn sống làm phàm thân.", "请选择一名在世修士作为躯壳。")
        : !targetChar.alive
          ? uiText(lang, "Cannot possess a fallen cultivator.", "Không thể nhập thể tu sĩ đã vẫn lạc.", "无法附身已陨落修士。")
          : targetChar.person_id === playerId
            ? uiText(lang, "Already inhabiting this cultivator.", "Đang ở trong thân xác tu sĩ này.", "当前已附身于该修士。")
            : null;

  const targetPortrait =
    targetChar !== null
      ? resolvePortraitUrl({
          person_id: targetChar.person_id,
          name: targetChar.name,
          age: targetChar.age,
          realm_index: targetChar.realm_index,
          sect_id: targetChar.sect_id,
          sect_name: targetChar.sect_name,
          sex: targetChar.sex ?? null,
          portrait_path: targetChar.portrait_path ?? null,
        })
      : "/assets/icons/ui/win_character.png";

  const obsQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "god_incarnate_obs",
    { kind: "observer_dashboard" },
  );

  const mergedPriorHosts = useMemo(() => {
    const seen = new Set<string>();
    const out: Array<{ readonly personId: string; readonly name: string; readonly realmIndex: number; readonly detachedYear: number }> = [];
    for (const h of godSession.priorHosts) {
      if (seen.has(h.personId)) continue;
      seen.add(h.personId);
      out.push(h);
    }
    for (const h of obsQuery.data?.prior_hosts ?? []) {
      if (seen.has(h.person_id)) continue;
      seen.add(h.person_id);
      out.push({
        personId: h.person_id,
        name: h.name,
        realmIndex: h.realm_index,
        detachedYear: h.detached_year ?? currentYear,
      });
    }
    return out;
  }, [currentYear, godSession.priorHosts, obsQuery.data?.prior_hosts]);

  const prevHost = mergedPriorHosts[0] ?? null;
  const canPossess = blockedReason === null && targetChar !== null && !busyCmd;

  const handleDetach = (): void => {
    if (curHost !== null) {
      recordPriorHost({
        personId: curHost.person_id,
        name: curHost.name,
        realmIndex: curHost.realm_index,
        detachedYear: currentYear,
      });
    }
    setConfirmPossessPid(null);
    void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true }));
  };

  const handleConfirmPossess = (pid: string): void => {
    setConfirmPossessPid(null);
    void onRunAction(() => dispatchWindowCommand({ kind: "possess_npc", person_id: pid }), "breakthrough");
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="god-incarnate-tab">
      {/* Target Vessel Picker & Portrait Card */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: 8,
          borderRadius: 2,
          backgroundColor: "var(--ttd-lacquer-header)",
          border: "1px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-text)",
        }}
      >
        <img
          src={targetPortrait}
          alt=""
          width={44}
          height={54}
          style={{ flexShrink: 0, borderRadius: 2, objectFit: "cover", objectPosition: "top center", border: "1.5px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)" }}
        />
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-tab)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {targetChar !== null ? targetChar.name : validTargetPid ? cleanTarget : uiText(lang, "Target Vessel", "Phàm Thân Mục Tiêu", "目标躯壳")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {targetChar !== null
              ? `${formatRealm(targetChar.realm_index, lang)} · ${targetChar.sect_name ?? uiText(lang, "Rogue", "Tán tu", "散修")}`
              : uiText(lang, "Choose any living cultivator to possess.", "Chọn tu sĩ còn sống để nhập thể.", "选择在世修士进行附身降世。")}
          </span>
          <div style={{ display: "flex", gap: 4, flexWrap: "wrap", marginTop: 2 }}>
            <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-incarnate-pick" onClick={onPickTarget}>
              {uiText(lang, "Pick", "Chọn", "选择")}
            </button>
            <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-incarnate-pick-map" onClick={() => onPickOnMap("npc", "target")}>
              {uiText(lang, "Pick on Map", "Chọn bản đồ", "地图点选")}
            </button>
            {validTargetPid && (
              <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => navigateToWindow("character", cleanTarget)}>
                {uiText(lang, "View", "Xem", "查看")}
              </button>
            )}
          </div>
        </div>
      </div>

      {/* Host Comparison Card */}
      <section className="ttd-v1-inset" style={{ padding: 7, display: "flex", flexDirection: "column", gap: 4 }} data-testid="god-host-comparison-card">
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
          {uiText(lang, "Vessel Comparison (Current vs Target)", "So Sánh Phàm Thân (Hiện tại vs Mục tiêu)", "躯壳对比（当前 vs 目标）")}
        </strong>
        <div style={{ ...COMPARE_ROW_STYLE, fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
          <span>{uiText(lang, "Metric", "Chỉ số", "项目")}</span>
          <span>{curHost?.name ?? uiText(lang, "Observer", "Quan Sát", "观想态")}</span>
          <span>{targetChar?.name ?? "—"}</span>
          <span>Δ</span>
        </div>
        {[
          {
            label: uiText(lang, "Realm", "Cảnh giới", "境界"),
            cur: curHost ? formatRealm(curHost.realm_index, lang) : "—",
            tgt: targetChar ? formatRealm(targetChar.realm_index, lang) : "—",
            delta: curHost && targetChar ? formatSignedDelta(targetChar.realm_index - curHost.realm_index) : "—",
          },
          {
            label: uiText(lang, "Stones", "Linh thạch", "灵石"),
            cur: curHost ? formatLt(curHost.balance_lt, lang) : "—",
            tgt: targetChar ? formatLt(targetChar.balance_lt, lang) : "—",
            delta: curHost && targetChar ? formatSignedDelta(targetChar.balance_lt - curHost.balance_lt) : "—",
          },
          {
            label: uiText(lang, "Age/Span", "Tuổi/Thọ", "寿元"),
            cur: curHost ? `${Math.floor(curHost.age)}/${Math.floor(curHost.lifespan_max)}` : "—",
            tgt: targetChar ? `${Math.floor(targetChar.age)}/${Math.floor(targetChar.lifespan_max)}` : "—",
            delta: curHost && targetChar ? formatSignedDelta((targetChar.lifespan_max - targetChar.age) - (curHost.lifespan_max - curHost.age), "y") : "—",
          },
          {
            label: uiText(lang, "Ties", "Quan hệ", "羁绊"),
            cur: curHost ? String(curHost.ties.length) : "—",
            tgt: targetChar ? String(targetChar.ties.length) : "—",
            delta: curHost && targetChar ? formatSignedDelta(targetChar.ties.length - curHost.ties.length) : "—",
          },
          {
            label: uiText(lang, "Items", "Hành trang", "物品"),
            cur: curHost ? String(curHost.gear.filter((g) => g.item_id !== null).length) : "—",
            tgt: targetChar ? String(targetChar.gear.filter((g) => g.item_id !== null).length) : "—",
            delta:
              curHost && targetChar
                ? formatSignedDelta(
                    targetChar.gear.filter((g) => g.item_id !== null).length -
                      curHost.gear.filter((g) => g.item_id !== null).length,
                  )
                : "—",
          },
          {
            label: uiText(lang, "Natal", "Bản mệnh", "本命宝"),
            cur: curHost?.gear.find((g) => (g.slot.includes("natal") || g.slot === "weapon") && g.item_name !== null)?.item_name ?? "—",
            tgt: targetChar?.gear.find((g) => (g.slot.includes("natal") || g.slot === "weapon") && g.item_name !== null)?.item_name ?? "—",
            delta: "—",
          },
        ].map((r) => (
          <div key={r.label} style={COMPARE_ROW_STYLE}>
            <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 600 }}>{r.label}</span>
            <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{r.cur}</span>
            <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", fontWeight: 600 }}>{r.tgt}</span>
            <span style={{ fontVariantNumeric: "tabular-nums", color: r.delta.startsWith("+") ? "var(--ttd-delta-pos)" : r.delta.startsWith("-") ? "var(--ttd-cinnabar)" : "var(--ttd-ink-muted)" }}>{r.delta}</span>
          </div>
        ))}
      </section>

      {/* Blocked Reason Badge */}
      {blockedReason !== null && (
        <div
          data-testid="god-incarnate-blocked-badge"
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-sepia-line)",
            backgroundColor: "var(--ttd-parchment-tab)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          {blockedReason}
        </div>
      )}

      {/* Cancel-first Cinnabar Confirm for Possession */}
      {confirmPossessPid !== null && targetChar !== null && (
        <div
          role="alert"
          data-testid="god-possess-confirm"
          style={{
            padding: 8,
            borderRadius: 2,
            border: "1.5px solid var(--ttd-cinnabar)",
            backgroundColor: "var(--ttd-parchment-card)",
            color: "var(--ttd-ink-dark)",
            display: "flex",
            flexDirection: "column",
            gap: 6,
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <strong>{uiText(lang, `Possess ${targetChar.name}?`, `Nhập thể vào ${targetChar.name}?`, `确定附身 ${targetChar.name}？`)}</strong>
          <span>
            {uiText(
              lang,
              "You will assume direct mortal control of this cultivator's body, purse, ties, and fate.",
              "Bạn sẽ trực tiếp tiếp quản thân xác, linh thạch, quan hệ và vận mệnh của tu sĩ này.",
              "你将直接接管该修士的躯壳、灵石、人脉与后续命运。",
            )}
          </span>
          <div style={{ display: "flex", justifyContent: "flex-end", gap: 6 }}>
            <button type="button" className="ttd-wood-btn" data-testid="btn-god-possess-cancel" onClick={() => setConfirmPossessPid(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd} data-testid="btn-god-possess-confirm" onClick={() => handleConfirmPossess(confirmPossessPid)}>
              {uiText(lang, "Confirm Possession", "Xác Nhận Nhập Thể", "确认附身")}
            </button>
          </div>
        </div>
      )}

      {/* Primary Incarnate Actions */}
      <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
        <button
          type="button"
          className="ttd-btn-gold"
          disabled={!canPossess}
          data-testid="btn-god-possess"
          onClick={() => { if (targetChar !== null) setConfirmPossessPid(targetChar.person_id); }}
        >
          {uiText(lang, "Possess Cultivator", "Nhập Thể Tu Sĩ", "附身降世")}
        </button>

        {hasEmbodiedPlayer && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyCmd}
              data-testid="btn-god-return-mortal"
              onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: false, detach: false }))}
            >
              {uiText(lang, "Return to Mortal Play", "Về Phàm Trần", "返回凡尘")}
            </button>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyCmd}
              data-testid="btn-god-detach-observer"
              onClick={handleDetach}
            >
              {uiText(lang, "Detach to Observer", "Tách sang Quan Sát", "脱离至观想")}
            </button>
          </div>
        )}

        {prevHost !== null && !hasEmbodiedPlayer && (
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd || !sandboxOn}
            data-testid="btn-god-return-prev-host"
            onClick={() => {
              onSetTargetId(prevHost.personId);
              setConfirmPossessPid(prevHost.personId);
            }}
          >
            {uiText(lang, `Return to Previous Host (${prevHost.name})`, `Trở lại Tiền Thân (${prevHost.name})`, `返回前宿（${prevHost.name}）`)}
          </button>
        )}
      </div>

      {/* Prior Hosts List */}
      <section className="ttd-v1-inset" style={{ padding: 7, display: "flex", flexDirection: "column", gap: 4 }} data-testid="god-prior-hosts-list">
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
          {uiText(lang, `Prior Hosts (${mergedPriorHosts.length})`, `Các Tiền Thân (${mergedPriorHosts.length})`, `历代前宿 (${mergedPriorHosts.length})`)}
        </strong>
        {mergedPriorHosts.length === 0 ? (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No detached prior hosts recorded in this session.", "Chưa ghi nhận tiền thân nào trong phiên này.", "本局暂无脱离记录的前宿。")}
          </span>
        ) : (
          mergedPriorHosts.map((h) => (
            <div key={h.personId} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)", padding: "3px 5px", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)", border: "1px solid var(--ttd-parchment-border)" }}>
              <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                <strong>{h.name}</strong> · {formatRealm(h.realmIndex, lang)} · Y{h.detachedYear}
              </span>
              <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => onSetTargetId(h.personId)}>
                {uiText(lang, "Select", "Chọn", "选择")}
              </button>
              <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => navigateToWindow("character", h.personId)}>
                {uiText(lang, "View", "Xem", "查看")}
              </button>
            </div>
          ))
        )}
      </section>
    </div>
  );
}
