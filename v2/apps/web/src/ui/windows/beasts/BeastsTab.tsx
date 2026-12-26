/**
 * Spirit Beasts tab for the Song-Ming Beasts & Colonies window.
 *
 * Uses verified `/assets/portraits/beasts/*.webp` via `resolveBeastIcon`
 * (real painted art), loyalty/bond `bar_trough` meters, and live
 * hatch/tend/feed/advance/bind-natal/deploy/rename/release/breed actions.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { BeastDto, ItemCardDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  humanizeSlug,
  resolveBeastIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  BEAST_RENAME_MAX_CHARS,
  expandMaterialCounts,
  normalizeBeastRename,
  reconcileMaterialCounts,
} from "./beasts_logic.js";

export interface BeastsTabProps {
  readonly beasts: readonly BeastDto[];
  readonly eggItems: readonly ItemCardDto[];
  readonly feedItemIds: readonly string[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly itemNamesById?: ReadonlyMap<string, string>;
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
  ) => Promise<boolean>;
  readonly onToggleActive: (beast: BeastDto) => void;
}

function BeastRenameRow({
  beastId,
  beastName,
  lang,
  busy,
  onRename,
}: {
  readonly beastId: string;
  readonly beastName: string;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onRename: (nextName: string) => Promise<boolean>;
}) {
  const inputRef = useRef<HTMLInputElement | null>(null);
  const lastSubmittedRef = useRef(beastName);
  useEffect(() => {
    lastSubmittedRef.current = beastName;
  }, [beastId, beastName]);
  const submitRename = (raw: string): void => {
    if (busy) return;
    const clean = normalizeBeastRename(raw);
    if (clean.length === 0 || clean === lastSubmittedRef.current) return;
    void onRename(clean).then((ok) => {
      if (ok) lastSubmittedRef.current = clean;
    });
  };
  return (
    <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
      <UncontrolledTextInput
        key={`${beastId}:${beastName}`}
        inputRef={inputRef}
        className="ttd-input"
        defaultValue={beastName}
        disabled={busy}
        maxLengthCommit={BEAST_RENAME_MAX_CHARS}
        ariaLabel={`Rename ${beastName}`}
        placeholder={uiText(lang, "New name...", "Tên mới...", "新名字...")}
        onCommit={(val) => submitRename(val)}
      />
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busy}
        onMouseDown={(ev) => ev.preventDefault()}
        onClick={() => submitRename(inputRef.current?.value ?? beastName)}
      >
        {uiText(lang, "Rename", "Đổi tên", "改名")}
      </button>
    </div>
  );
}

/** Spirit Beasts tab with painted beast portraits and full lifecycle controls. */
export function BeastsTab({
  beasts,
  eggItems,
  feedItemIds,
  advanceMaterials = [],
  itemNamesById,
  selectedFeed,
  lang,
  busy,
  onSelectFeed,
  onBeastOp,
  onToggleActive,
}: BeastsTabProps) {
  const [selectedEggId, setSelectedEggId] = useState<string>("");
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [selectedAdvanceCounts, setSelectedAdvanceCounts] = useState<Readonly<Record<string, number>>>({});
  const activeEggId =
    selectedEggId.length > 0 && eggItems.some((e) => e.id === selectedEggId)
      ? selectedEggId
      : (eggItems[0]?.id ?? "");

  useEffect(() => {
    setArmedAction(null);
  }, [beasts]);

  useEffect(() => {
    setSelectedAdvanceCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials));
  }, [advanceMaterials]);

  const selectedAdvanceIds = useMemo(
    () => expandMaterialCounts(selectedAdvanceCounts),
    [selectedAdvanceCounts],
  );

  const adjustAdvanceMaterial = (id: string, maxQty: number, nextCount: number): void => {
    const clamped = Math.max(0, Math.min(Math.max(1, Math.floor(maxQty)), Math.floor(nextCount)));
    setSelectedAdvanceCounts((prev) => {
      if (clamped <= 0) {
        if (!(id in prev)) return prev;
        const copy = { ...prev };
        delete copy[id];
        return copy;
      }
      if (prev[id] === clamped) return prev;
      return { ...prev, [id]: clamped };
    });
  };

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
                  {eg.name}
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
              {uiText(lang, "Feed Core:", "Yêu đan cho ăn:", "投喂妖丹：")}
            </span>
            <select
              className="ttd-input"
              value={selectedFeed}
              disabled={busy}
              onChange={(ev) => onSelectFeed(ev.target.value)}
            >
              {feedItemIds.map((fid) => (
                <option key={fid} value={fid}>
                  {itemNamesById?.get(fid) ?? uiText(lang, "Spirit Core", "Yêu đan", "妖丹")}
                </option>
              ))}
            </select>
          </label>
        </section>
      )}

      {beasts.length > 0 && (
        <section style={PANEL_SECTION_STYLE} data-testid="beasts-advance-materials-section">
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginBottom: 4 }}>
            {uiText(
              lang,
              `Advancement Materials (${selectedAdvanceIds.length} selected):`,
              `Nguyên liệu tiến giai (đã chọn ${selectedAdvanceIds.length}):`,
              `进阶材料（已选 ${selectedAdvanceIds.length} 项）：`,
            )}
          </div>
          {advanceMaterials.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "No eligible materials/herbs in satchel.", "Chưa có nguyên liệu hoặc linh thảo phù hợp.", "行囊中暂无可用进阶材料。")}
            </div>
          ) : (
            <div style={{ ...FILTER_ROW_STYLE, maxHeight: 96, overflowY: "auto" }}>
              {advanceMaterials.map((mat) => {
                const maxQty = Math.max(1, Math.floor(mat.qty));
                const pickedQty = selectedAdvanceCounts[mat.id] ?? 0;
                const picked = pickedQty > 0;
                return (
                  <div
                    key={mat.id}
                    style={{ display: "inline-flex", alignItems: "center", gap: 3 }}
                  >
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${picked ? "ttd-btn-active" : ""}`}
                      disabled={busy}
                      aria-pressed={picked}
                      data-testid={`btn-beast-adv-mat-${mat.id}`}
                      onClick={() => adjustAdvanceMaterial(mat.id, maxQty, picked ? 0 : 1)}
                    >
                      {picked ? `✓ ${pickedQty}/${maxQty} ` : ""}{mat.name} (×{maxQty})
                    </button>
                    {maxQty > 1 && (
                      <>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty <= 0}
                          aria-label={`Decrease ${mat.name}`}
                          onClick={() => adjustAdvanceMaterial(mat.id, maxQty, pickedQty - 1)}
                        >
                          -
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty >= maxQty}
                          aria-label={`Increase ${mat.name}`}
                          onClick={() => adjustAdvanceMaterial(mat.id, maxQty, pickedQty + 1)}
                        >
                          +
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty >= maxQty}
                          aria-label={`Max ${mat.name}`}
                          onClick={() => adjustAdvanceMaterial(mat.id, maxQty, maxQty)}
                        >
                          {uiText(lang, "Max", "Tối đa", "全部")}
                        </button>
                      </>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </section>
      )}

      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/portraits/beasts/family_spirit_bird.webp" alt="" aria-hidden="true" width={18} height={18} style={{ borderRadius: 3, objectFit: "cover" }} />
            {uiText(lang, "Spirit Beasts", "Linh Thú")}
          </strong>
        </div>

        {beasts.length === 0 ? (
          <div style={NOTICE_STYLE} data-testid="beasts-empty">
            {uiText(lang, "No bonded spirit beasts currently owned.", "Hiện chưa sở hữu linh thú nào.")}
          </div>
        ) : (
          <div style={LIST_STACK_STYLE}>
            {beasts.map((beast) => {
              const loyaltyPct = Math.max(0, Math.min(100, beast.loyalty));
              const portraitUrl = resolveBeastIcon(beast.species || beast.name);
              const existingNatalOther = beasts.find((b) => b.is_natal && b.entity_id !== beast.entity_id) ?? null;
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
                        style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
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
                        {humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)}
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

                  <BeastRenameRow
                    beastId={beast.entity_id}
                    beastName={beast.name}
                    lang={lang}
                    busy={busy}
                    onRename={(nextName) => onBeastOp("rename_beast", beast.entity_id, nextName)}
                  />

                  <div style={FILTER_ROW_STYLE}>
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${beast.active_in_combat ? "ttd-btn-active" : ""}`}
                      disabled={busy || !beast.hatched}
                      title={
                        !beast.hatched
                          ? uiText(lang, "Unhatched eggs cannot be deployed.", "Trứng chưa nở không thể xuất chiến.", "未孵化的灵兽蛋无法出战。")
                          : undefined
                      }
                      onClick={() => onToggleActive(beast)}
                    >
                      {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi") : uiText(lang, "Deploy", "Xuất chiến")}
                    </button>
                    {beast.is_natal && armedAction === `unbind:${beast.entity_id}` ? (
                      <>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busy}
                          data-testid={`btn-confirm-unbind-natal-${beast.entity_id}`}
                          title={uiText(
                            lang,
                            "Peaceful unbind inflicts +5 Heart Demon (Tâm Ma).",
                            "Giải bản mệnh ôn hòa gây +5 Tâm Ma.",
                            "和平解除本命契约将增加 5 点心魔。",
                          )}
                          onClick={() => {
                            setArmedAction(null);
                            onBeastOp("unbind_natal_beast", beast.entity_id, null, false);
                          }}
                        >
                          {uiText(lang, "Confirm Unbind (+5 Tâm Ma)", "Xác nhận giải (+5 Tâm Ma)", "确认解契（+5心魔）")}
                        </button>
                        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
                          {uiText(lang, "Cancel", "Hủy")}
                        </button>
                      </>
                    ) : (
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || (!beast.is_natal && existingNatalOther !== null)}
                        data-testid={beast.is_natal ? `btn-unbind-natal-${beast.entity_id}` : `btn-bind-natal-${beast.entity_id}`}
                        title={
                          !beast.is_natal && existingNatalOther !== null
                            ? uiText(
                                lang,
                                `Natal slot occupied by ${existingNatalOther.name}. Peacefully Unbind Natal (+5 Tâm Ma) first.`,
                                `Vị trí bản mệnh đang gắn với ${existingNatalOther.name}. Hãy Giải bản mệnh ôn hòa (+5 Tâm Ma) trước.`,
                                `本命位置已被 ${existingNatalOther.name} 占用。请先和平解除其本命契约（+5心魔）。`,
                              )
                            : undefined
                        }
                        onClick={() => {
                          if (beast.is_natal) setArmedAction(`unbind:${beast.entity_id}`);
                          else onBeastOp("bind_natal_beast", beast.entity_id, null, true);
                        }}
                      >
                        {beast.is_natal ? uiText(lang, "Unbind Natal", "Giải bản mệnh") : uiText(lang, "Bind Natal", "Lập bản mệnh")}
                      </button>
                    )}
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || !beast.hatched || selectedFeed.length === 0}
                      title={
                        !beast.hatched
                          ? uiText(lang, "Wait until the beast hatches before feeding.", "Chờ linh thú nở rồi mới cho ăn.", "需待灵兽孵化后方可喂养。")
                          : undefined
                      }
                      onClick={() =>
                        onBeastOp("feed_beast_core", beast.entity_id, selectedFeed, null, [selectedFeed])
                      }
                    >
                      {uiText(lang, "Feed Core", "Cho ăn")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || !beast.hatched}
                      title={
                        !beast.hatched
                          ? uiText(lang, "Unhatched eggs cannot be tended.", "Trứng chưa nở không thể chăm sóc.", "未孵化灵兽无法照料。")
                          : undefined
                      }
                      onClick={() => onBeastOp("tend_beast", beast.entity_id)}
                    >
                      {uiText(lang, "Tend", "Chăm sóc")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || !beast.hatched || selectedAdvanceIds.length === 0}
                      data-testid={`btn-advance-beast-${beast.entity_id}`}
                      title={
                        !beast.hatched
                          ? uiText(lang, "Unhatched eggs cannot advance.", "Trứng chưa nở không thể tiến giai.", "未孵化灵兽无法进阶。")
                          : selectedAdvanceIds.length === 0
                            ? uiText(lang, "Select at least one advancement material above first.", "Chọn ít nhất một nguyên liệu tiến giai ở trên trước.", "请先在上方选择至少一种进阶材料。")
                            : undefined
                      }
                      onClick={() => void onBeastOp("advance_beast", beast.entity_id, null, null, selectedAdvanceIds)}
                    >
                      {uiText(lang, "Advance", "Tiến giai", "进阶")}
                    </button>
                    {armedAction === `release:${beast.entity_id}` ? (
                      <>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busy}
                          data-testid={`btn-confirm-release-${beast.entity_id}`}
                          title={
                            beast.is_natal
                              ? uiText(
                                  lang,
                                  "Releasing a natal beast causes violent severance (+15 Tâm Ma, -10% Tu Vi). Peacefully Unbind Natal (+5 Tâm Ma) first to avoid Tu Vi loss.",
                                  "Phóng sinh linh thú bản mệnh gây phản phệ mạnh (+15 Tâm Ma, -10% Tu Vi). Hãy Giải bản mệnh ôn hòa (+5 Tâm Ma) trước để tránh tổn Tu Vi.",
                                  "放生本命灵兽将触发剧烈反噬（+15心魔，-10%修为）。建议先和平解契（+5心魔）以免损毁修为。",
                                )
                              : undefined
                          }
                          onClick={() => {
                            setArmedAction(null);
                            onBeastOp("release_beast", beast.entity_id);
                          }}
                        >
                          {beast.is_natal
                            ? uiText(
                                lang,
                                "Confirm Release (+15 Tâm Ma, -10% Tu Vi)",
                                "Xác nhận thả (+15 Tâm Ma, -10% Tu Vi)",
                                "确认放生（+15心魔，-10%修为）",
                              )
                            : uiText(lang, "Confirm Release", "Xác nhận thả")}
                        </button>
                        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
                          {uiText(lang, "Cancel", "Hủy")}
                        </button>
                      </>
                    ) : (
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy}
                        data-testid={`btn-release-${beast.entity_id}`}
                        onClick={() => setArmedAction(`release:${beast.entity_id}`)}
                      >
                        {uiText(lang, "Release", "Phóng sinh")}
                      </button>
                    )}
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
