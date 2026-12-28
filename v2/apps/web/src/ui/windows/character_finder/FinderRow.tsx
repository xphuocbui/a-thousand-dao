/**
 * Virtualized directory row for Character Finder (`W21-12-01`, `W21-12-13`, `W21-12-17`).
 *
 * Restores v1 parity: `age / lifespan`, `momentum_reason` subtitle, `Active Arc` pill,
 * `Memories` badge, enriched row hover tooltip (`place_name`, `memories`, `lifespan`,
 * `momentum_reason`), and `Watch` gated strictly on Observer / Sandbox mode.
 */

import type { CSSProperties } from "react";
import { formatRealm, navigateToWindow, resolvePortraitUrl, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  FINDER_COL_WIDTHS, FINDER_ROW_HEIGHT, finderRealmRingVar, formatAgeWithLifespan,
  formatRealmStage, resolveFinderRealmCrest, resolveRowDramaInfo,
  resolveRowMemoryCount, resolveRowMomentumReason,
  type ExtendedFinderRowDto, type FinderSortMode,
} from "./finder_helpers.js";

export interface FinderRowProps {
  readonly row: ExtendedFinderRowDto;
  readonly rowIndex?: number;
  readonly lang: UiLang;
  readonly watched: boolean;
  readonly locked?: boolean;
  readonly compact?: boolean;
  readonly canWatch?: boolean;
  readonly showIntervene?: boolean;
  readonly sortMode?: FinderSortMode;
  readonly onToggleWatch: (personId: string) => void;
  readonly onLocate?: (row: ExtendedFinderRowDto) => void;
  readonly onIntervene?: (row: ExtendedFinderRowDto) => void;
}

const ACTION_BTN_BASE: CSSProperties = { height: 26, padding: "2px 6px", gap: 4, fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap" };
const NAME_BTN_BASE: CSSProperties = { flex: 1, display: "flex", alignItems: "center", padding: 0, border: "none", background: "transparent", textAlign: "left", cursor: "pointer", color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)" };
const ELLIPSIS_STYLE: CSSProperties = { overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" };
const FALLEN_PILL_STYLE: CSSProperties = { padding: "0 5px", borderRadius: 2, backgroundColor: "var(--ttd-finder-fallen-bg)", border: "1px solid var(--ttd-brass-dim)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600, flexShrink: 0 };

/** Compact painted directory row tuned for smooth 60 FPS virtualization over 5,000+ NPCs. */
export function FinderRow({
  row, rowIndex = 0, lang, watched, locked = false, compact = false,
  canWatch = false, showIntervene = false, sortMode = "rating",
  onToggleWatch, onLocate, onIntervene,
}: FinderRowProps) {
  const portrait = resolvePortraitUrl({
    person_id: row.person_id, name: row.name, age: row.age, realm_index: row.realm_index,
    sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null,
  });
  const bgColor = watched
    ? "var(--ttd-row-paper-sel)"
    : rowIndex % 2 === 0
      ? "var(--ttd-parchment-card)"
      : "var(--ttd-parchment-base)";
  const portraitSize = compact ? 24 : FINDER_COL_WIDTHS.portrait;
  const ringColor = row.alive ? finderRealmRingVar(row.realm_index) : "var(--ttd-cinnabar)";
  const sectLabel = row.sect_name?.trim() || uiText(lang, "Rogue Cultivator", "Tán Tu", "散修");
  const realmWithStage = `${formatRealm(row.realm_index, lang)} ${formatRealmStage(row.stage, lang)}`;
  const ageLabel = formatAgeWithLifespan(row.age, row.lifespan);
  const placeLabel = (row.place_name ?? "").trim() || uiText(lang, "Unknown location", "Chưa rõ vị trí", "行踪不明");
  const powerLabel = row.rating !== null && Number.isFinite(row.rating) ? Math.round(row.rating).toLocaleString("en-US") : "—";
  const drama = resolveRowDramaInfo(row, lang);
  const memoryCount = resolveRowMemoryCount(row);
  const momentumReason = resolveRowMomentumReason(row, sortMode, lang);
  const actionsWidth = showIntervene ? FINDER_COL_WIDTHS.actionsObs : FINDER_COL_WIDTHS.actionsMortal;

  const tipLines = [
    `${realmWithStage} · ${sectLabel}`,
    `${uiText(lang, "Age", "Tuổi", "年龄")}: ${ageLabel} · ${uiText(lang, "Power", "Chiến Lực", "战力")}: ${powerLabel}`,
    `${uiText(lang, "Location", "Vị trí", "地点")}: ${placeLabel} · ${uiText(lang, "Memories", "Ký ức", "记忆")}: ${memoryCount}`,
  ];
  if (drama.hasDrama) tipLines.push(`${uiText(lang, "Active Arc", "Cơ duyên", "活跃弧光")}: ${drama.label}`);
  if (momentumReason.length > 0) tipLines.push(`${uiText(lang, "Momentum", "Đà tiến", "势头")}: ${momentumReason}`);

  const personTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: row.person_id,
    inlineFallback: buildInlineTooltip(
      row.person_id,
      row.name,
      tipLines.join("\n"),
      row.alive ? null : uiText(lang, "Fallen", "Đã mất", "已故"),
    ),
  });
  const watchDisabled = locked || !canWatch;
  const watchTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:finder:watch:${row.person_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:finder:watch:${row.person_id}`,
      !canWatch
        ? uiText(lang, "Watch (Observer / Sandbox Only)", "Theo dõi (Chỉ Quan Sát / Sa Bàn)", "关注（仅观世/沙盘）")
        : watched
          ? uiText(lang, "Remove from Watchlist", "Bỏ khỏi danh sách theo dõi", "移出关注名单")
          : uiText(lang, "Add to Watchlist", "Thêm vào danh sách theo dõi", "加入关注名单"),
      !canWatch
        ? uiText(
            lang,
            "Switch to Observer or Sandbox mode to watch cultivators across the continent.",
            "Chuyển sang chế độ Quan Sát hoặc Sa Bàn để theo dõi tu sĩ toàn lục địa.",
            "切换至观世或沙盘模式后方可关注天下修士。",
          )
        : uiText(
            lang,
            "Watched cultivators keep their full life chronicle and trigger watchlist alerts.",
            "Tu sĩ đang theo dõi sẽ lưu biên niên trọn đời và bật cảnh báo.",
            "关注的修士会保留完整生平编年并触发关注提醒。",
          ),
    ),
  });
  const locateTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:finder:locate:${row.person_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:finder:locate:${row.person_id}`,
      uiText(lang, "Locate on Map", "Định vị trên bản đồ", "在地图定位"),
      row.location_id !== null
        ? `${placeLabel} — ${uiText(lang, "Center the world map and open this cultivator's location.", "Đưa bản đồ tới và mở địa điểm hiện tại của tu sĩ.", "将世界地图居中并打开该修士当前所在地。")}`
        : uiText(lang, "Location currently unknown.", "Hiện chưa rõ vị trí.", "目前行踪不明。"),
    ),
  });
  const interveneTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:finder:intervene:${row.person_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:finder:intervene:${row.person_id}`,
      uiText(lang, "Intervene (Thiên Đạo)", "Can thiệp (Thiên Đạo)", "天道干预"),
      uiText(lang, "Open the Thiên Đạo drawer targeting this cultivator.", "Mở bảng Thiên Đạo hướng tới tu sĩ này.", "打开天道抽屉并锁定该修士。"),
    ),
  });

  const portraitNode = (
    <span
      style={{
        width: portraitSize, height: portraitSize, borderRadius: "50%", overflow: "hidden", flexShrink: 0,
        border: `2px solid ${ringColor}`, backgroundColor: "var(--ttd-lacquer-deep)", opacity: row.alive ? 1 : 0.65, display: "block",
      }}
    >
      <img
        src={portrait}
        alt={row.name}
        width={portraitSize}
        height={portraitSize}
        decoding="sync"
        style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
      />
    </span>
  );

  const fallenBadge = !row.alive ? <span style={FALLEN_PILL_STYLE}>{uiText(lang, "Fallen", "Đã mất", "已故")}</span> : null;

  const handleLocate = () => {
    if (onLocate !== undefined) onLocate(row);
    else if (row.location_id !== null) navigateToWindow("places", row.location_id);
  };

  return (
    <div
      role="row"
      data-testid={`finder-row-${row.person_id}`}
      data-person-id={row.person_id}
      style={{
        width: "100%", height: FINDER_ROW_HEIGHT, display: "flex", alignItems: "center", gap: 8, padding: "0 10px",
        borderBottom: "1px solid var(--ttd-parchment-border)", backgroundColor: bgColor,
        boxShadow: watched ? "inset 0 0 0 1px var(--ttd-brass-bright)" : undefined,
        color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums", boxSizing: "border-box",
      }}
    >
      {compact ? (
        <button type="button" aria-label={`${row.name} (${row.person_id})`} onClick={() => navigateToWindow("character", row.person_id)} style={{ ...NAME_BTN_BASE, minWidth: 0, gap: 6 }} {...personTip}>
          {portraitNode}
          <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column" }}>
            <span style={{ display: "flex", alignItems: "center", gap: 4, minWidth: 0 }}>
              <strong style={{ ...ELLIPSIS_STYLE, color: row.alive ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>{row.name}</strong>
              {fallenBadge}
            </span>
            <span style={{ ...ELLIPSIS_STYLE, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {realmWithStage} · {ageLabel} · {momentumReason || (drama.hasDrama ? drama.label : sectLabel)}
            </span>
          </span>
        </button>
      ) : (
        <>
          <button type="button" aria-label={`${row.name} (${row.person_id})`} onClick={() => navigateToWindow("character", row.person_id)} style={{ ...NAME_BTN_BASE, minWidth: 148 + FINDER_COL_WIDTHS.portrait + 8, gap: 8 }} {...personTip}>
            {portraitNode}
            <span style={{ flex: 1, minWidth: 148, display: "flex", flexDirection: "column", overflow: "hidden" }}>
              <span style={{ display: "flex", alignItems: "center", gap: 5, minWidth: 0 }}>
                <strong style={{ ...ELLIPSIS_STYLE, color: row.alive ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>{row.name}</strong>
                {fallenBadge}
              </span>
              {momentumReason.length > 0 && (
                <span
                  data-testid={`finder-momentum-${row.person_id}`}
                  style={{ ...ELLIPSIS_STYLE, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", fontWeight: 600 }}
                >
                  {momentumReason}
                </span>
              )}
            </span>
          </button>

          <span style={{ width: FINDER_COL_WIDTHS.realm, flexShrink: 0, display: "inline-flex", alignItems: "center", gap: 5, overflow: "hidden" }}>
            <img src={resolveFinderRealmCrest(row.realm_index)} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
            <span style={ELLIPSIS_STYLE}>{realmWithStage}</span>
          </span>

          <span style={{ ...ELLIPSIS_STYLE, width: FINDER_COL_WIDTHS.sect, flexShrink: 0, color: row.sect_name ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
            {sectLabel}
          </span>

          <span style={{ width: FINDER_COL_WIDTHS.age, flexShrink: 0, textAlign: "right", fontWeight: 600 }} data-testid={`finder-age-${row.person_id}`}>
            {ageLabel}
          </span>

          <span style={{ width: FINDER_COL_WIDTHS.arc, flexShrink: 0, overflow: "hidden" }} data-testid={`finder-arc-${row.person_id}`}>
            {drama.hasDrama ? (
              <span
                style={{
                  display: "inline-flex", alignItems: "center", maxWidth: "100%", padding: "1px 6px",
                  borderRadius: 2, border: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: "var(--ttd-finder-drama-bg)", color: "var(--ttd-delta-warn)",
                  fontSize: "var(--ttd-text-xs)", fontWeight: 600,
                }}
              >
                <span style={ELLIPSIS_STYLE}>{drama.label}</span>
              </span>
            ) : (
              <span style={{ color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-xs)" }}>—</span>
            )}
          </span>

          <span
            data-testid={`finder-memories-${row.person_id}`}
            style={{ width: FINDER_COL_WIDTHS.memories, flexShrink: 0, display: "inline-flex", justifyContent: "flex-end" }}
          >
            <span
              style={{
                display: "inline-flex", alignItems: "center", gap: 3, padding: "1px 6px", borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: memoryCount > 0 ? "var(--ttd-lacquer-bg)" : "var(--ttd-parchment-well)",
                color: memoryCount > 0 ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)",
                fontSize: "var(--ttd-text-xs)", fontWeight: 600,
              }}
            >
              {memoryCount}
            </span>
          </span>
        </>
      )}

      <div style={{ width: compact ? (showIntervene ? 104 : 68) : actionsWidth, flexShrink: 0, display: "flex", justifyContent: "flex-end", gap: 4 }}>
        <span style={{ display: "inline-flex" }} {...watchTip}>
          <button
            type="button" className="ttd-wood-btn" disabled={watchDisabled}
            data-testid={`btn-finder-watch-${row.person_id}`}
            onClick={() => { if (!watchDisabled) onToggleWatch(row.person_id); }}
            style={{ ...ACTION_BTN_BASE, minWidth: compact ? 28 : 80, borderColor: watched ? "var(--ttd-brass-bright)" : undefined }}
          >
            <img src={watched ? "/assets/icons/ui/badge_watch_star_double.png" : "/assets/icons/ui/badge_watch_star.png"} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", display: "block" }} />
            {!compact && (watched ? uiText(lang, "Watched", "Đang dõi", "已关注") : uiText(lang, "Watch", "Theo dõi", "关注"))}
          </button>
        </span>

        <span style={{ display: "inline-flex" }} {...locateTip}>
          <button
            type="button" className="ttd-wood-btn" disabled={row.location_id === null}
            onClick={handleLocate}
            style={{ ...ACTION_BTN_BASE, minWidth: compact ? 28 : 74 }}
          >
            <img src="/assets/icons/ui/badge_observer_eye.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", display: "block" }} />
            {!compact && uiText(lang, "Locate", "Định vị", "定位")}
          </button>
        </span>

        {showIntervene && (
          <span style={{ display: "inline-flex" }} {...interveneTip}>
            <button
              type="button" className="ttd-wood-btn" disabled={locked}
              onClick={() => onIntervene?.(row)}
              style={{ ...ACTION_BTN_BASE, minWidth: compact ? 28 : 94 }}
            >
              <img src="/assets/icons/ui/seal_thien_dao.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", display: "block" }} />
              {!compact && uiText(lang, "Intervene", "Can thiệp", "干预")}
            </button>
          </span>
        )}
      </div>
    </div>
  );
}
