/**
 * Spirit Beasts tab for the Song-Ming Beasts & Colonies window.
 *
 * Uses verified `/assets/portraits/beasts/*.webp` via `resolveBeastIcon`
 * (real painted art), loyalty/bond `bar_trough` meters, and live
 * hatch/tend/feed/advance/bind-natal/deploy/rename/release/breed actions.
 */

import { useState } from "react";
import type { BeastDto, ItemCardDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  resolveBeastIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";

export interface BeastsTabProps {
  readonly beasts: readonly BeastDto[];
  readonly eggItems: readonly ItemCardDto[];
  readonly feedItemIds: readonly string[];
  readonly selectedFeed: string;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelectFeed: (feedId: string) => void;
  readonly onBeastOp: (
    op: string,
    entityId: string,
    targetId?: string | null,
    valueBool?: boolean | null,
    materialIds?: readonly string[],
  ) => void;
  readonly onToggleActive: (beast: BeastDto) => void;
}

/** Spirit Beasts tab with painted beast portraits and full lifecycle controls. */
export function BeastsTab({
  beasts,
  eggItems,
  feedItemIds,
  selectedFeed,
  lang,
  busy,
  onSelectFeed,
  onBeastOp,
  onToggleActive,
}: BeastsTabProps) {
  const [renameDrafts, setRenameDrafts] = useState<Readonly<Record<string, string>>>({});
  const [selectedEggId, setSelectedEggId] = useState<string>("");
  const [orderShift, setOrderShift] = useState<number>(0);
  const activeEggId = selectedEggId.length > 0 ? selectedEggId : (eggItems[0]?.id ?? "");

  const orderedBeasts =
    orderShift === 0 || beasts.length < 2
      ? beasts
      : [...beasts.slice(orderShift % beasts.length), ...beasts.slice(0, orderShift % beasts.length)];

  return (
    <div style={LIST_STACK_STYLE} data-testid="beasts-tab-panel">
      {eggItems.length > 0 && (
        <section style={PANEL_SECTION_STYLE} data-testid="beasts-egg-hatch-section">
          <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-compact)" }}>
            <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
              {uiText(lang, "Beast Eggs:", "Trứng linh thú:")}
            </span>
            <select
              className="ttd-input"
              value={activeEggId}
              data-testid="beasts-egg-select"
              onChange={(ev) => setSelectedEggId(ev.target.value)}
            >
              {eggItems.map((eg) => (
                <option key={eg.id} value={eg.id}>
                  {eg.name} ({eg.id})
                </option>
              ))}
            </select>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy || activeEggId.length === 0}
              data-testid="btn-hatch-beast-egg"
              onClick={() => onBeastOp("hatch_beast", activeEggId)}
            >
              {uiText(lang, "Hatch Egg", "Ấp Trứng")}
            </button>
          </div>
        </section>
      )}

      {feedItemIds.length > 0 && (
        <section style={PANEL_SECTION_STYLE}>
          <label style={{ display: "flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
            <img src="/assets/icons/trade_goods/yeu_dan.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
            <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
              {uiText(lang, "Feed Core:", "Yêu đan cho ăn:")}
            </span>
            <select
              className="ttd-input"
              value={selectedFeed}
              onChange={(ev) => onSelectFeed(ev.target.value)}
            >
              {feedItemIds.map((fid) => (
                <option key={fid} value={fid}>
                  {fid}
                </option>
              ))}
            </select>
          </label>
        </section>
      )}

      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/portraits/beasts/family_spirit_bird.webp" alt="" aria-hidden="true" width={18} height={18} style={{ borderRadius: 3, objectFit: "cover" }} />
            {uiText(lang, "Spirit Beasts", "Linh Thú")}
          </strong>
          {beasts.length > 1 && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setOrderShift((s) => (s + 1) % beasts.length)}
            >
              {uiText(lang, "Reorder", "Đổi thứ tự")}
            </button>
          )}
        </div>

        {orderedBeasts.length === 0 ? (
          <div style={NOTICE_STYLE} data-testid="beasts-empty">
            {uiText(lang, "No bonded spirit beasts currently owned.", "Hiện chưa sở hữu linh thú nào.")}
          </div>
        ) : (
          <div style={LIST_STACK_STYLE}>
            {orderedBeasts.map((beast) => {
              const loyaltyPct = Math.max(0, Math.min(100, beast.loyalty));
              const portraitUrl = resolveBeastIcon(beast.species || beast.name);
              return (
                <article
                  key={beast.entity_id}
                  style={{
                    ...PANEL_CARD_STYLE,
                    borderColor: beast.is_natal ? "var(--ttd-brass-bright)" : beast.active_in_combat ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                  }}
                  data-testid={`beast-card-${beast.entity_id}`}
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                    <div
                      style={{
                        width: 54,
                        height: 54,
                        borderRadius: 4,
                        overflow: "hidden",
                        flexShrink: 0,
                        border: `2px solid ${beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
                        backgroundColor: "var(--ttd-lacquer-deep)",
                      }}
                    >
                      <img
                        src={portraitUrl}
                        alt={beast.name}
                        width={54}
                        height={54}
                        style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                      />
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                        <strong style={{ color: beast.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
                          {beast.name}
                        </strong>
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: beast.active_in_combat ? "var(--ttd-jade)" : "var(--ttd-parchment-border)" }}>
                          {!beast.hatched
                            ? uiText(lang, "Egg", "Trứng")
                            : beast.active_in_combat
                              ? uiText(lang, "Active", "Xuất chiến")
                              : uiText(lang, "Rest", "Nghỉ")}
                        </span>
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
                        {beast.species} · {formatRealm(beast.realm_index, lang)}
                        {beast.is_natal ? ` · ${uiText(lang, "Natal", "Bản mệnh")}` : ""}
                      </div>

                      <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 4 }}>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
                          {uiText(lang, "Bond", "Trung thành")} {formatNum(beast.loyalty, 0)}%
                        </span>
                        <div className="ttd-kit-bar-trough" style={{ flex: 1, height: 7 }}>
                          <div
                            style={{
                              width: `${loyaltyPct}%`,
                              height: "100%",
                              backgroundColor: loyaltyPct >= 60 ? "var(--ttd-jade)" : loyaltyPct >= 30 ? "var(--ttd-brass)" : "var(--ttd-cinnabar-light)",
                            }}
                          />
                        </div>
                      </div>
                    </div>
                  </div>

                  <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
                    <UncontrolledTextInput
                      className="ttd-input"
                      defaultValue={beast.name}
                      ariaLabel={`Rename ${beast.name}`}
                      placeholder={uiText(lang, "New name...", "Tên mới...")}
                      onCommit={(val) =>
                        setRenameDrafts((prev) => ({ ...prev, [beast.entity_id]: val }))
                      }
                    />
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() =>
                        onBeastOp("rename_beast", beast.entity_id, renameDrafts[beast.entity_id] ?? beast.name)
                      }
                    >
                      {uiText(lang, "Rename", "Đổi tên")}
                    </button>
                  </div>

                  <div style={FILTER_ROW_STYLE}>
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${beast.active_in_combat ? "ttd-btn-active" : ""}`}
                      disabled={busy}
                      onClick={() => onToggleActive(beast)}
                    >
                      {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi") : uiText(lang, "Deploy", "Xuất chiến")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() =>
                        onBeastOp(
                          beast.is_natal ? "unbind_natal_beast" : "bind_natal_beast",
                          beast.entity_id,
                          null,
                          !beast.is_natal,
                        )
                      }
                    >
                      {beast.is_natal ? uiText(lang, "Unbind Natal", "Giải bản mệnh") : uiText(lang, "Bind Natal", "Lập bản mệnh")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || selectedFeed.length === 0}
                      onClick={() =>
                        onBeastOp("feed_beast_core", beast.entity_id, selectedFeed, null, [selectedFeed])
                      }
                    >
                      {uiText(lang, "Feed Core", "Cho ăn")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() => onBeastOp("tend_beast", beast.entity_id)}
                    >
                      {uiText(lang, "Tend", "Chăm sóc")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy}
                      onClick={() => onBeastOp("advance_beast", beast.entity_id)}
                    >
                      {uiText(lang, "Advance", "Tiến giai")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() => onBeastOp("release_beast", beast.entity_id)}
                    >
                      {uiText(lang, "Release", "Phóng sinh")}
                    </button>
                  </div>
                </article>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
