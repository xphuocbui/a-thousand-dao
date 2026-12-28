/**
 * 18 per-alert-kind non-blocking notification mute toggles ported from v1 `game_menu.gd:62-81`
 * (`MUTABLE_ALERT_KINDS`) with localStorage persistence.
 */

import { useState } from "react";
import { playUiCue } from "../../audio/index.js";

export interface MutableAlertKindSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** Exact v1 18 mutable non-blocking alert kinds (`game_menu.gd:62-81`). */
export const MUTABLE_ALERT_KINDS: readonly MutableAlertKindSpec[] = [
  { id: "lifespan", en: "Lifespan warnings", vi: "Cảnh báo thọ nguyên", zh: "寿元预警" },
  { id: "health", en: "Health & injury", vi: "Thương tích & sức khỏe", zh: "伤势与健康" },
  { id: "toxicity", en: "Pill toxicity", vi: "Đan độc", zh: "丹毒警告" },
  { id: "heart_demon", en: "Heart demon (tâm ma)", vi: "Tâm ma", zh: "心魔预警" },
  { id: "breakthrough", en: "Breakthrough readiness", vi: "Sẵn sàng đột phá", zh: "破境就绪" },
  { id: "field", en: "Spirit field & herbs", vi: "Linh điền & thảo dược", zh: "灵田与药草" },
  { id: "alchemy", en: "Alchemy & brewing", vi: "Luyện đan", zh: "炼丹提醒" },
  { id: "abode", en: "Cave abode upkeep & works", vi: "Duy trì động phủ", zh: "洞府维护" },
  { id: "market_auction", en: "Auction announcements", vi: "Thông báo đấu giá", zh: "拍卖会公告" },
  { id: "claim_box", en: "Claim box lots", vi: "Hòm nhận đấu giá", zh: "待领拍品" },
  { id: "companion", en: "Spirit beasts & colonies", vi: "Linh thú & linh trùng", zh: "灵兽与虫群" },
  { id: "formation", en: "Formation diagram presets", vi: "Trận đồ chiến đấu", zh: "阵图配置" },
  { id: "dao", en: "The Way & Đạo Đồ", vi: "Đại Đạo & Đạo Đồ", zh: "大道与道图" },
  { id: "tribulation", en: "Heavenly Tribulation", vi: "Thiên Kiếp", zh: "天劫提醒" },
  { id: "sect", en: "Sect duties & threats", vi: "Sự vụ tông môn", zh: "宗门事务" },
  { id: "quest", en: "Quest deadlines", vi: "Hạn nhiệm vụ", zh: "任务期限" },
  { id: "gear", en: "Gear & Natal Treasure", vi: "Pháp bảo & Bản mệnh", zh: "法宝与本命" },
  { id: "money", en: "Spirit stone reserves", vi: "Linh thạch dự trữ", zh: "灵石储备" },
];

const MUTE_STORAGE_KEY = "ttd2_muted_alert_kinds_v1";

export function readMutedAlertKinds(): ReadonlySet<string> {
  if (typeof window === "undefined") return new Set();
  try {
    const raw = window.localStorage.getItem(MUTE_STORAGE_KEY);
    if (raw === null) return new Set();
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return new Set();
    return new Set(parsed.filter((s): s is string => typeof s === "string"));
  } catch {
    return new Set();
  }
}

export function writeMutedAlertKinds(muted: ReadonlySet<string>): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(MUTE_STORAGE_KEY, JSON.stringify(Array.from(muted)));
    window.dispatchEvent(new CustomEvent("ttd:alert-mutes-changed"));
  } catch {
    // Ignore storage denial.
  }
}

export interface SettingsAlertMuteGridProps {
  readonly busy: boolean;
  readonly tx: (en: string, vi: string, zh: string) => string;
}

/** Compact 2-column grid of all 18 per-alert-kind mute toggles inside Settings. */
export function SettingsAlertMuteGrid({ busy, tx }: SettingsAlertMuteGridProps) {
  const [muted, setMuted] = useState<ReadonlySet<string>>(readMutedAlertKinds);

  const toggleKind = (kindId: string): void => {
    playUiCue("tab_switch");
    setMuted((prev) => {
      const next = new Set(prev);
      if (next.has(kindId)) next.delete(kindId);
      else next.add(kindId);
      writeMutedAlertKinds(next);
      return next;
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 4, paddingTop: 4 }} data-testid="settings-alert-mutes">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        <span>{tx("Mute advisory alert kinds (click to mute):", "Tắt thông báo cảnh báo theo loại:", "按类别静音非阻塞提醒：")}</span>
        <span>{muted.size}/{MUTABLE_ALERT_KINDS.length}</span>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 3, maxHeight: 132, overflowY: "auto", paddingRight: 2 }}>
        {MUTABLE_ALERT_KINDS.map((kind) => {
          const isMuted = muted.has(kind.id);
          return (
            <button
              key={kind.id}
              type="button"
              disabled={busy}
              aria-pressed={isMuted}
              data-testid={`toggle-alert-mute-${kind.id}`}
              className={`ttd-wood-btn ${isMuted ? "ttd-btn-commit" : ""}`}
              style={{
                justifyContent: "space-between",
                padding: "2px 6px",
                fontSize: 11,
                opacity: isMuted ? 0.72 : 1,
                textDecoration: isMuted ? "line-through" : "none",
              }}
              onClick={() => toggleKind(kind.id)}
            >
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {tx(kind.en, kind.vi, kind.zh)}
              </span>
              <span style={{ fontSize: 10, flexShrink: 0 }}>
                {isMuted ? tx("Muted", "Tắt", "静音") : tx("On", "Bật", "开")}
              </span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
