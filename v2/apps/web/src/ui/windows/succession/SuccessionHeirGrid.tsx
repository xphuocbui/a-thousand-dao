/**
 * Extracted Heirloom preview and Eligible Heirs card grid for `succession/route.tsx`
 * (keeps `succession/route.tsx` well under 500 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { HeirCandidateDto, ItemCardDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import { resolveHeirloomIcon, resolveRealmRingFrame } from "./succession_helpers.js";

export type ExtendedItemCardDto = ItemCardDto & {
  readonly reserved?: boolean;
  readonly consigned?: boolean;
  readonly is_phu_bao?: boolean;
  readonly is_natal?: boolean;
  readonly planted?: boolean;
  readonly is_bt?: boolean;
  readonly lost?: boolean;
};

export type ExtendedHeirCandidateDto = HeirCandidateDto & {
  readonly karma_cost?: number;
};

export interface SuccessionHeirloomsProps {
  readonly items: readonly ExtendedItemCardDto[];
  readonly totalItems: number;
  readonly lockFlagsVerified?: boolean;
  readonly lang: UiLang;
}

/** Displays estate-transferable heirlooms eligible for legacy transfer (`estate.rs:83-102`). */
export function SuccessionHeirloomsSection({ items, totalItems, lockFlagsVerified = true, lang }: SuccessionHeirloomsProps) {
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Heirloom & Dao Legacy Preview", "Di Sản & Truyền Thừa Đạo Thống", "遗泽与道统传承")}</span>
        <span style={SUBTLE_LABEL_STYLE} data-testid="succession-heirlooms-count">
          {totalItems > items.length
            ? uiText(lang, `${items.length} eligible / ${totalItems} total`, `${items.length} hợp lệ / ${totalItems} tổng`, `${items.length} 可传 / 共 ${totalItems}`)
            : items.length}
        </span>
      </h3>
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
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(185px, 1fr))", gap: 8 }}>
          {items.slice(0, 12).map((item) => (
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
                  {item.is_phu_bao ? ` · ${uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")}` : ""}
                </span>
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

export interface SuccessionHeirsProps {
  readonly heirs: readonly ExtendedHeirCandidateDto[];
  readonly activeHeirId: string | null;
  readonly karmaTotal: number | null;
  readonly manifest: PortraitManifest | null;
  readonly lang: UiLang;
  readonly onSelectHeir: (personId: string) => void;
}

/** Renders eligible heir portrait cards with realm frames and Karma cost badges. */
export function SuccessionHeirsSection({
  heirs,
  activeHeirId,
  karmaTotal,
  manifest,
  lang,
  onSelectHeir,
}: SuccessionHeirsProps) {
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Eligible Heirs", "Ứng Viên Kế Thừa", "可选传承人")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{heirs.length}</span>
      </h3>
      {heirs.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(
            lang,
            "No eligible children or disciples found. Detach to Observer mode to continue watching the realm.",
            "Chưa có con cháu hoặc đệ tử hợp lệ. Có thể chuyển sang Quan Sát để tiếp tục dõi theo thế gian.",
            "暂无符合条件的子女或弟子。可转为观察模式继续见证天地变迁。",
          )}
        </div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(245px, 1fr))", gap: 8 }}>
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
                <div style={{ position: "relative", width: 39, height: 52, flexShrink: 0, overflow: "hidden", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-deep)" }}>
                  <img
                    src={portraitUrl}
                    alt={heir.name}
                    width={39}
                    height={52}
                    style={{
                      position: "absolute",
                      inset: 0,
                      width: "100%",
                      height: "100%",
                      objectFit: "cover",
                      objectPosition: "top center",
                      display: "block",
                    }}
                  />
                  <img
                    src={resolveRealmRingFrame(heir.realm_index)}
                    alt=""
                    aria-hidden="true"
                    width={39}
                    height={52}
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
                      {formatLt(heir.estate_lt)}
                    </span>
                    {heirCost !== null && (
                      <span
                        data-testid={`heir-karma-cost-${heir.person_id}`}
                        style={{
                          ...PILL_BADGE_STYLE,
                          borderColor: cantAffordKarma ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-line)",
                          color: cantAffordKarma ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-dark)",
                        }}
                      >
                        {uiText(lang, `Karma ${heirCost}`, `Nghiệp ${heirCost}`, `业力 ${heirCost}`)}
                      </span>
                    )}
                  </div>
                  <div style={FILTER_ROW_STYLE}>
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${selected ? "ttd-btn-active" : ""}`}
                      data-testid={`heir-select-${heir.person_id}`}
                      onClick={() => onSelectHeir(heir.person_id)}
                    >
                      {selected ? uiText(lang, "Selected", "Đã chọn", "已选") : uiText(lang, "Select", "Chọn", "选择")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      onClick={() => navigateToWindow("character", heir.person_id)}
                    >
                      {uiText(lang, "Inspect", "Xem", "查看")}
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
