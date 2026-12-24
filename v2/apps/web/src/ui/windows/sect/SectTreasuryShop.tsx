/**
 * Sect Scripture Pavilion (`sect_learn_manual`) & Treasury Shop (`sect_buy_item`)
 * panels rendered inside the Sect `Treasury & Works` tab.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { dispatchWindowCommand, humanizeSlug, type UiLang, type WindowCommandResult } from "../../components/index.js";
import { trSect } from "./sect_helpers.js";

interface TeachingEntry {
  readonly id: string;
  readonly rank: string;
}

const SHOP_ITEMS: ReadonlyArray<{
  readonly itemId: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}> = [
  { itemId: "ngung_khi_thao", en: "Qi Condensing Herb", vi: "Ngưng Khí Thảo", zh: "凝气草", icon: "/assets/icons/trade_goods/ngung_khi_thao.png" },
  { itemId: "hoang_tinh_sam", en: "Yellow Essence Ginseng", vi: "Hoàng Tinh Sâm", zh: "黄精参", icon: "/assets/icons/trade_goods/hoang_tinh_sam.png" },
  { itemId: "thanh_tam_lien", en: "Clear Heart Lotus", vi: "Thanh Tâm Liên", zh: "清心莲", icon: "/assets/icons/trade_goods/thanh_tam_lien.png" },
  { itemId: "truc_co_dan", en: "Foundation Pill", vi: "Trúc Cơ Đan", zh: "筑基丹", icon: "/assets/icons/items/pill_truc_co_dan.png" },
];

let teachingPromise: Promise<Record<string, readonly TeachingEntry[]>> | null = null;

function loadTeachingMap(): Promise<Record<string, readonly TeachingEntry[]>> {
  if (teachingPromise !== null) return teachingPromise;
  teachingPromise = fetch("/assets/data/sects_teaching.json")
    .then(async (res) => {
      if (!res.ok) return {};
      const json = (await res.json()) as { sects?: unknown };
      if (typeof json.sects !== "object" || json.sects === null) return {};
      const out: Record<string, readonly TeachingEntry[]> = {};
      for (const [k, v] of Object.entries(json.sects as Record<string, unknown>)) {
        if (!Array.isArray(v)) continue;
        out[k] = v
          .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null && typeof (row as Record<string, unknown>)["id"] === "string")
          .map((row) => ({
            id: String(row["id"]),
            rank: typeof row["rank"] === "string" ? row["rank"] : "ngoai_mon",
          }));
      }
      return out;
    })
    .catch(() => ({}));
  return teachingPromise;
}

export interface SectTreasuryShopProps {
  readonly sectKey: string;
  readonly isMember: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Scripture Pavilion manuals (`sect_learn_manual`) and Treasury Shop (`sect_buy_item`). */
export function SectTreasuryShop({
  sectKey,
  isMember,
  busy,
  lang,
  onRunAction,
}: SectTreasuryShopProps) {
  const [manuals, setManuals] = useState<readonly TeachingEntry[]>([]);

  useEffect(() => {
    let cancelled = false;
    void loadTeachingMap().then((map) => {
      if (!cancelled) setManuals(map[sectKey.toLowerCase()] ?? []);
    });
    return () => {
      cancelled = true;
    };
  }, [sectKey]);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
      {/* Scripture Pavilion — sect_learn_manual */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-teaching-section">
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "SCRIPTURE PAVILION", "TÀNG KINH CÁC", "藏经阁")} ({manuals.length})
        </div>
        {manuals.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trSect(lang, "No teaching manuals cataloged for this sect.", "Chưa có bí tịch truyền thừa.", "此宗暂无收录典籍。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {manuals.slice(0, 12).map((m) => (
              <div
                key={m.id}
                style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: 11 }}
              >
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{humanizeSlug(m.id)}</div>
                  <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{humanizeSlug(m.rank)}</div>
                </div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy || !isMember}
                  data-testid={`btn-sect-learn-${m.id}`}
                  onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_learn_manual", manual_id: m.id }))}
                >
                  {trSect(lang, "Learn", "Học", "研习")}
                </button>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* Treasury Shop — sect_buy_item */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-shop-section">
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "SECT TREASURY SHOP", "BẢO KHỐ TÔNG MÔN", "宗门宝库")}
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
          {SHOP_ITEMS.map((item) => (
            <div
              key={item.itemId}
              style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: 11 }}
            >
              <img src={item.icon} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span style={{ flex: 1, minWidth: 0, fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {trSect(lang, item.en, item.vi, item.zh)}
              </span>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                disabled={busy || !isMember}
                data-testid={`btn-sect-buy-${item.itemId}`}
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_buy_item", item_id: item.itemId, qty: 1 }))}
              >
                {trSect(lang, "Buy", "Đổi", "兑换")}
              </button>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
