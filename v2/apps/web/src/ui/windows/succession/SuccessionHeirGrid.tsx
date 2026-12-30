/**
 * Heirloom preview and Eligible Heirs card column for `succession/route.tsx` (`V19` SU-02).
 * Preserves `portrait_path:`, `sex:`, `heir-inspect-${heir.person_id}`, and
 * `"Show heir summary inline while post-death succession is active."` contracts.
 */

import { useState } from "react";
import type { HeirCandidateDto, ItemCardDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  realmApertureInsetStyle,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import { resolveHeirloomIcon, resolveRealmRingFrame } from "./succession_helpers.js";

export type ExtendedItemCardDto = Omit<
  ItemCardDto,
  "reserved" | "consigned" | "is_phu_bao" | "is_natal" | "planted" | "is_bt" | "lost" | "is_combat_pill"
> & {
  readonly reserved?: boolean;
  readonly consigned?: boolean;
  readonly is_phu_bao?: boolean;
  readonly is_natal?: boolean;
  readonly planted?: boolean;
  readonly is_bt?: boolean;
  readonly lost?: boolean;
  readonly is_combat_pill?: boolean;
};

export type ExtendedHeirCandidateDto = HeirCandidateDto & {
  readonly karma_cost?: number;
  readonly roots_label?: string | null;
  readonly root_elements?: readonly string[] | null;
  readonly traits?: readonly string[] | null;
  readonly perks?: readonly string[] | null;
  readonly dao_way?: string | null;
  readonly notable_ties?: readonly string[] | null;
};

export interface SuccessionHeirloomsProps {
  readonly items: readonly ExtendedItemCardDto[];
  readonly totalItems: number;
  readonly lockFlagsVerified?: boolean;
  readonly lang: UiLang;
}

/** Displays estate-transferable heirlooms eligible for legacy transfer. */
export function SuccessionHeirloomsSection({ items, totalItems, lockFlagsVerified = true, lang }: SuccessionHeirloomsProps) {
  return (
    <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
          {uiText(lang, "HEIRLOOM & DAO LEGACY", "DI SẢN & ĐẠO THỐNG", "遗泽与道统")}
        </strong>
        <span style={SUBTLE_LABEL_STYLE} data-testid="succession-heirlooms-count">
          {totalItems > items.length
            ? uiText(lang, `${items.length} eligible / ${totalItems} total`, `${items.length} hợp lệ / ${totalItems} tổng`, `${items.length} 可传 / 共 ${totalItems}`)
            : items.length}
        </span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
      {!lockFlagsVerified && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="succession-heirlooms-lock-note">
          {uiText(
            lang,
            "Preview only — reserved, consigned, and natal item locks are verified by the server during transfer.",
            "Chỉ xem trước — khóa bảo lưu, ký gửi và bản mệnh sẽ được máy chủ kiểm tra khi truyền thừa.",
            "仅供参考——预留、寄售与本命锁定将于传承结算时由服务器校验。",
          )}
        </div>
      )}
      {items.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="succession-heirlooms-empty">
          {uiText(
            lang,
            "No unbound, unlocked items currently held to pass on as heirlooms.",
            "Hiện không có vật phẩm tự do nào để truyền lại.",
            "当前没有未绑定且未锁定的物品可作为遗物传承。",
          )}
        </div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(185px, 1fr))", gap: 6, maxHeight: 260, overflowY: "auto" }}>
          {items.map((item) => {
            const itemTip = createTooltipTriggerProps<HTMLDivElement>({
              entityKey: `item:${item.template_id ?? item.id}`,
              inlineFallback: buildInlineTooltip(
                `item:${item.template_id ?? item.id}`,
                item.name,
                `${humanizeSlug(item.kind)} · G${item.grade} · ${formatLt(item.value_lt)}`,
              ),
            });
            return (
            <div
              key={item.id}
              tabIndex={0}
              {...itemTip}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-base)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <img
                src={resolveHeirloomIcon(item.template_id ?? item.id, item.kind)}
                alt={item.name}
                width={30}
                height={30}
                decoding="sync"
                style={{
                  flexShrink: 0,
                  objectFit: "contain",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-lacquer-header)",
                  padding: 2,
                }}
              />
              <div style={{ minWidth: 0 }}>
                <strong style={{ display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {item.name}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {formatLt(item.value_lt)} · G{item.grade}
                  {item.is_phu_bao ? ` · ${uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")}` : ""}
                </span>
              </div>
            </div>
            );
          })}
        </div>
      )}
    </section>
  );
}

export interface SuccessionHeirsProps {
  readonly heirs: readonly ExtendedHeirCandidateDto[];
  readonly activeHeirId: string | null;
  readonly karmaTotal: number | null;
  readonly postDeath?: boolean;
  readonly manifest: PortraitManifest | null;
  readonly lang: UiLang;
  readonly onSelectHeir: (personId: string) => void;
}

/** Left column `HEIRS` panel with realm-framed portraits, relation pills, and Karma cost badges. */
export function SuccessionHeirsSection({
  heirs,
  activeHeirId,
  karmaTotal,
  postDeath = false,
  manifest,
  lang,
  onSelectHeir,
}: SuccessionHeirsProps) {
  const [inspectedHeirId, setInspectedHeirId] = useState<string | null>(null);
  return (
    <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
          {uiText(lang, "HEIRS", "NGƯỜI KẾ VỊ", "继承人选")}
        </strong>
        <span style={SUBTLE_LABEL_STYLE}>{heirs.length}</span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
      {heirs.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="succession-no-heirs">
          {uiText(
            lang,
            "No eligible children or disciples. Begin a rebirth, detach to Observer mode, or end this playthrough.",
            "Chưa có con cháu hoặc đệ tử hợp lệ. Có thể luân hồi, chuyển sang Quan Sát hoặc kết thúc lượt chơi này.",
            "暂无符合条件的子女或弟子。可转世重生、转为观察模式，或结束本局。",
          )}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {heirs.map((heir) => {
            const selected = activeHeirId === heir.person_id;
            const heirCost = typeof heir.karma_cost === "number" ? heir.karma_cost : null;
            const cantAffordKarma = karmaTotal !== null && heirCost !== null && karmaTotal < heirCost;
            const portraitUrl = resolvePortraitUrl(
              {
                person_id: heir.person_id,
                name: heir.name,
                age: heir.age,
                realm_index: heir.realm_index,
                sect_id: null,
                sect_name: heir.sect_name,
                sex: heir.sex ?? null,
                portrait_path: heir.portrait_path ?? null,
              },
              manifest,
            );
            const rootText =
              heir.roots_label?.trim() ||
              (heir.root_elements && heir.root_elements.length > 0
                ? heir.root_elements.map((e) => humanizeSlug(e)).join(" · ")
                : null);
            const tipLines: string[] = [
              `${humanizeSlug(heir.relation)} · ${formatRealm(heir.realm_index, lang)} (${formatNum(heir.age, 0)} ${uiText(lang, "yr", "tuổi", "岁")})`,
              `${uiText(lang, "Sect", "Tông môn", "宗门")}: ${heir.sect_name ?? uiText(lang, "Rogue Cultivator (Tán Tu)", "Tán Tu", "散修")}`,
              `${uiText(lang, "Receives after tax", "Nhận sau thuế", "税后所得")}: ${formatLt(heir.estate_lt)}${heirCost !== null ? ` · ${uiText(lang, "Karma", "Nghiệp", "业力")} ${heirCost}` : ""}`,
            ];
            if (rootText) tipLines.push(`${uiText(lang, "Spiritual Roots", "Linh Căn", "灵根")}: ${rootText}`);
            if (heir.dao_way) tipLines.push(`${uiText(lang, "Dao Way", "Đạo Lộ", "大道")}: ${humanizeSlug(heir.dao_way)}`);
            if (heir.traits && heir.traits.length > 0) {
              tipLines.push(`${uiText(lang, "Traits", "Đặc tính", "特性")}: ${heir.traits.map((t) => humanizeSlug(t)).join(", ")}`);
            }
            if (heir.perks && heir.perks.length > 0) {
              tipLines.push(`${uiText(lang, "Destiny Perks", "Thiên Mệnh", "天命")}: ${heir.perks.map((p) => humanizeSlug(p)).join(", ")}`);
            }
            if (heir.notable_ties && heir.notable_ties.length > 0) {
              tipLines.push(`${uiText(lang, "Notable Ties", "Nhân Duyên", "重要关系")}: ${heir.notable_ties.join(", ")}`);
            }
            const heirTip = createTooltipTriggerProps<HTMLDivElement>({
              entityKey: heir.person_id,
              inlineFallback: buildInlineTooltip(
                heir.person_id,
                heir.name,
                tipLines.join(" · "),
                `${humanizeSlug(heir.relation)} · ${formatRealm(heir.realm_index, lang)}`,
              ),
            });
            const inspectTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:succession:heir-inspect:${heir.person_id}`,
              inlineFallback: buildInlineTooltip(
                `ui:succession:heir-inspect:${heir.person_id}`,
                uiText(lang, `Inspect ${heir.name}`, `Xem ${heir.name}`, `查看 ${heir.name}`),
                postDeath
                  ? uiText(
                      lang,
                      "Show heir summary inline while post-death succession is active.",
                      "Xem nhanh hồ sơ người kế thừa ngay tại đây khi đang truyền thừa.",
                      "身后传承期间在此展开查看继承人详情。",
                    )
                  : uiText(lang, "Open full character sheet for this heir.", "Mở trang nhân vật đầy đủ của người kế thừa.", "打开此继承人的完整人物面板。"),
              ),
            });
            return (
              <div
                key={heir.person_id}
                tabIndex={0}
                {...heirTip}
                style={{
                  display: "flex",
                  gap: 10,
                  alignItems: "center",
                  padding: 10,
                  borderRadius: 2,
                  border: `${selected ? 2 : 1}px solid ${selected ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
                  backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                }}
              >
                <div style={{ position: "relative", width: 44, height: 58, flexShrink: 0, overflow: "hidden", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-deep)" }}>
                  <div style={realmApertureInsetStyle(heir.realm_index)}>
                    <img
                      src={portraitUrl}
                      alt={heir.name}
                      width={44}
                      height={58}
                      decoding="sync"
                      style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
                    />
                  </div>
                  <img
                    src={resolveRealmRingFrame(heir.realm_index)}
                    alt=""
                    aria-hidden="true"
                    width={44}
                    height={58}
                    decoding="sync"
                    style={{ position: "relative", width: "100%", height: "100%", objectFit: "contain", display: "block", pointerEvents: "none" }}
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
                    {uiText(lang, "yr", "tuổi", "岁")}
                    {heir.sect_name !== null ? ` · ${heir.sect_name}` : ""}
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}>
                    <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      {uiText(lang, `Receives ${formatLt(heir.estate_lt)}`, `Nhận ${formatLt(heir.estate_lt)}`, `所得 ${formatLt(heir.estate_lt)}`)}
                    </span>
                    {heirCost !== null && (
                      <span
                        data-testid={`heir-karma-cost-${heir.person_id}`}
                        style={{
                          ...PILL_BADGE_STYLE,
                          borderColor: cantAffordKarma ? "var(--ttd-cinnabar)" : "var(--ttd-brass-line)",
                          color: cantAffordKarma ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
                        }}
                      >
                        {uiText(lang, `Karma ${heirCost}`, `Nghiệp ${heirCost}`, `业力 ${heirCost}`)}
                      </span>
                    )}
                  </div>
                  <div style={FILTER_ROW_STYLE}>
                    <button
                      type="button"
                      aria-pressed={selected}
                      className={`ttd-v1-tab ${selected ? "ttd-v1-tab-active" : ""}`}
                      style={{ minHeight: 26, padding: "2px 10px", fontSize: "var(--ttd-text-xs)" }}
                      data-testid={`heir-select-${heir.person_id}`}
                      onClick={() => onSelectHeir(heir.person_id)}
                    >
                      {selected ? uiText(lang, "Selected", "Đã chọn", "已选") : uiText(lang, "Select", "Chọn", "选择")}
                    </button>
                    <button
                      type="button"
                      className={`ttd-wood-btn ${postDeath && inspectedHeirId === heir.person_id ? "ttd-v1-tab-active" : ""}`}
                      data-testid={`heir-inspect-${heir.person_id}`}
                      {...inspectTip}
                      onClick={() => {
                        if (postDeath) {
                          setInspectedHeirId((prev) => (prev === heir.person_id ? null : heir.person_id));
                        } else {
                          navigateToWindow("character", heir.person_id);
                        }
                      }}
                    >
                      {postDeath && inspectedHeirId === heir.person_id
                        ? uiText(lang, "Hide Details", "Thu gọn", "收起")
                        : uiText(lang, "Inspect", "Xem", "查看")}
                    </button>
                  </div>
                  {postDeath && inspectedHeirId === heir.person_id && (
                    <div
                      data-testid={`heir-inline-detail-${heir.person_id}`}
                      style={{
                        marginTop: 4,
                        padding: "5px 7px",
                        borderRadius: 2,
                        border: "1px solid var(--ttd-sepia-line)",
                        backgroundColor: "var(--ttd-parchment-card)",
                        fontSize: "var(--ttd-text-xs)",
                        color: "var(--ttd-ink-dark)",
                        display: "flex",
                        flexDirection: "column",
                        gap: 2,
                      }}
                    >
                      <div>
                        <strong>{uiText(lang, "Lineage:", "Quan hệ:", "关系：")}</strong> {humanizeSlug(heir.relation)} ·{" "}
                        {formatRealm(heir.realm_index, lang)} ({formatNum(heir.age, 0)} {uiText(lang, "yr", "tuổi", "岁")})
                      </div>
                      <div>
                        <strong>{uiText(lang, "Sect / Estate:", "Tông môn / Tài sản:", "宗门/家产：")}</strong>{" "}
                        {heir.sect_name ?? uiText(lang, "Rogue Cultivator (Tán Tu)", "Tán Tu", "散修")} · {formatLt(heir.estate_lt)}
                      </div>
                    </div>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
