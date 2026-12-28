/**
 * Extracted Sect 64x64 SVG Formation Diagram Thumbnail, Beast Hall (dynamic price,
 * standing gate, claimed state, tooltips, Cancel-first confirm), and Talisman Hall
 * link card (`sect_window.gd:2269-2418, 2604-2833`).
 */

import { useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatNum,
  navigateToWindow,
  resolveBuildingIcon,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trSect } from "./sect_helpers.js";
import type { DiagramThumbLink, DiagramThumbNode } from "./sect_teaching_loader.js";

/** Renders a 64x64 SVG Formation Board diagram thumbnail from `crafting_diagrams.json` geometry. */
export function SectDiagramThumbnail({
  diagramId,
  nodes = [],
  links = [],
}: {
  readonly diagramId: string;
  readonly nodes?: readonly DiagramThumbNode[];
  readonly links?: readonly DiagramThumbLink[];
}) {
  const safeNodes: readonly DiagramThumbNode[] = nodes.length > 0
    ? nodes
    : [
        { x: 0, y: 0, polarity: "+", unlock: 1 },
        { x: 1, y: 0.4, polarity: "+", unlock: 1 },
        { x: 2, y: -0.2, polarity: "-", unlock: 2 },
      ];
  let minX = Infinity;
  let maxX = -Infinity;
  let minY = Infinity;
  let maxY = -Infinity;
  for (const nd of safeNodes) {
    if (nd.x < minX) minX = nd.x;
    if (nd.x > maxX) maxX = nd.x;
    if (nd.y < minY) minY = nd.y;
    if (nd.y > maxY) maxY = nd.y;
  }
  const spanX = Math.max(0.5, maxX - minX);
  const spanY = Math.max(0.5, maxY - minY);
  const pad = 12;
  const inner = 64 - pad * 2;
  const pts = safeNodes.map((nd) => ({
    cx: safeNodes.length === 1 ? 32 : pad + ((nd.x - minX) / spanX) * inner,
    cy: safeNodes.length === 1 ? 32 : pad + ((nd.y - minY) / spanY) * inner,
    polarity: nd.polarity,
  }));

  const effectiveLinks: readonly DiagramThumbLink[] = links.length > 0
    ? links
    : pts.slice(0, -1).map((_, i) => ({ from: i, to: i + 1 }));

  return (
    <svg
      width={64}
      height={64}
      viewBox="0 0 64 64"
      role="img"
      aria-hidden="true"
      data-testid={`sect-diagram-thumb-${diagramId}`}
      style={{
        flexShrink: 0,
        borderRadius: 3,
        border: "1px solid var(--ttd-brass-line)",
        backgroundColor: "var(--ttd-lacquer-deep)",
      }}
    >
      <circle cx={32} cy={32} r={24} fill="none" stroke="var(--ttd-sepia-line)" strokeWidth={0.8} strokeDasharray="2 2" />
      {effectiveLinks.map((lk, idx) => {
        const a = pts[lk.from];
        const b = pts[lk.to];
        if (!a || !b) return null;
        return (
          <line
            key={`${lk.from}-${lk.to}-${idx}`}
            x1={a.cx}
            y1={a.cy}
            x2={b.cx}
            y2={b.cy}
            stroke="var(--ttd-brass-bright)"
            strokeWidth={1.4}
            strokeOpacity={0.8}
          />
        );
      })}
      {pts.map((p, idx) => (
        <circle
          key={idx}
          cx={p.cx}
          cy={p.cy}
          r={4}
          fill={p.polarity === "-" ? "var(--ttd-rarity-bar-2)" : p.polarity === "?" ? "var(--ttd-rarity-bar-3)" : "var(--ttd-brass-bright)"}
          stroke="var(--ttd-gold-tab)"
          strokeWidth={0.9}
        />
      ))}
    </svg>
  );
}

export interface SectBeastAndTalismanHallsProps {
  readonly sectId: string;
  readonly isMember: boolean;
  readonly atSectHq: boolean;
  readonly playerStanding: number | null;
  readonly playerBalanceLt: number | null;
  readonly starterPriceLt?: number;
  readonly starterMinStanding?: number;
  readonly starterAlreadyClaimed?: boolean;
  readonly talismanHallLevel?: number;
  readonly busy: boolean;
  readonly locked: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Renders Beast Hall (uses live `SectView` price/standing, defaulting to Rust live 50 LT / 0 standing) and Talisman Hall link card. */
export function SectBeastAndTalismanHalls({
  sectId,
  isMember,
  atSectHq,
  playerStanding,
  playerBalanceLt,
  starterPriceLt = 50,
  starterMinStanding = 0,
  starterAlreadyClaimed = false,
  talismanHallLevel = 1,
  busy,
  locked,
  lang,
  onRunAction,
}: SectBeastAndTalismanHallsProps) {
  const [companionKind, setCompanionKind] = useState<"beast_egg" | "insect_brood">("beast_egg");
  const [armedClaim, setArmedClaim] = useState(false);

  const stNow = playerStanding ?? 0;
  const standingOk = stNow + 1e-9 >= starterMinStanding;
  const stonesOk = playerBalanceLt === null || playerBalanceLt + 1e-6 >= starterPriceLt;
  const claimDisabled = busy || locked || !isMember || !atSectHq || starterAlreadyClaimed || !standingOk || !stonesOk;

  const claimReason = !isMember
    ? trSect(lang, "Join this sect to access the Beast Hall.", "Cần gia nhập tông môn để vào Linh Thú Đường.", "须拜入本宗方可进入灵兽堂。")
    : !atSectHq
      ? trSect(lang, "Visit the sect HQ to claim a starter companion.", "Hãy tới tổng đàn tông môn để nhận linh sủng nhập môn.", "须前往宗门总坛方可领取入门灵宠。")
      : starterAlreadyClaimed
        ? trSect(lang, "Starter companion already claimed in this life.", "Đã nhận linh sủng nhập môn trong kiếp này.", "今生已领取过宗门入门灵宠。")
        : !standingOk
          ? trSect(lang, `Requires Standing ≥ ${starterMinStanding} (current: ${formatNum(stNow, 0)}).`, `Cần Uy tín ≥ ${starterMinStanding} (hiện tại: ${formatNum(stNow, 0)}).`, `须声望 ≥ ${starterMinStanding}（当前：${formatNum(stNow, 0)}）。`)
          : !stonesOk
            ? trSect(lang, `Requires ${formatNum(starterPriceLt, 0)} LT (purse: ${formatNum(playerBalanceLt ?? 0, 0)} LT).`, `Cần ${formatNum(starterPriceLt, 0)} LT (túi: ${formatNum(playerBalanceLt ?? 0, 0)} LT).`, `须 ${formatNum(starterPriceLt, 0)} 灵石（持有：${formatNum(playerBalanceLt ?? 0, 0)}）。`)
            : trSect(lang, `Claim a sect-raised ${companionKind === "beast_egg" ? "Spirit Beast Egg" : "Spirit Insect Brood"} once per life for ${formatNum(starterPriceLt, 0)} LT.`, `Nhận một ${companionKind === "beast_egg" ? "Trứng Linh Thú" : "Ấu Trùng Linh"} nhập môn (1 lần/kiếp) với giá ${formatNum(starterPriceLt, 0)} LT.`, `以 ${formatNum(starterPriceLt, 0)} 灵石领取本宗培育之${companionKind === "beast_egg" ? "灵兽卵" : "灵虫卵"}（限一次）。`);

  const beastTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:sect:beast_hall",
    inlineFallback: buildInlineTooltip("ui:sect:beast_hall", trSect(lang, "Beast Hall Offer", "Linh Thú Đường", "灵兽堂"), claimReason, `${formatNum(starterPriceLt, 0)} LT`),
  });
  const talismanTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:sect:talisman_hall",
    inlineFallback: buildInlineTooltip(
      "ui:sect:talisman_hall",
      trSect(lang, "Sect Talisman Hall", "Phù Lục Đường Tông Môn", "宗门符箓堂"),
      trSect(lang, `Level ${talismanHallLevel} Talisman Hall grants +${talismanHallLevel * 3}% draw success when crafting at sect headquarters.`, `Phù Lục Đường cấp ${talismanHallLevel} tăng +${talismanHallLevel * 3}% tỷ lệ vẽ phù tại tổng đàn.`, `${talismanHallLevel}级符箓堂在宗门总坛制符时提供 +${talismanHallLevel * 3}% 成功率加成。`),
    ),
  });

  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
      {/* Beast Hall Card */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-beast-hall">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
            {trSect(lang, "BEAST HALL", "LINH THÚ ĐƯỜNG", "灵兽堂")}
          </strong>
          {starterAlreadyClaimed && (
            <span data-testid="sect-beast-claimed-badge" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", fontWeight: 700 }}>
              {trSect(lang, "Claimed", "Đã nhận", "已领")}
            </span>
          )}
        </div>
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
          <SpiritStoneAmount amount={starterPriceLt} size={13} />
          <span>· {trSect(lang, `Standing ≥ ${starterMinStanding}`, `Uy tín ≥ ${starterMinStanding}`, `声望 ≥ ${starterMinStanding}`)}</span>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
          <select
            className="ttd-input"
            style={{ flex: 1, minWidth: 112, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
            value={companionKind}
            disabled={claimDisabled}
            aria-label={trSect(lang, "Starter companion kind", "Loại linh sủng nhập môn", "入门灵宠类型")}
            data-testid="sect-starter-companion-kind"
            onChange={(ev) => { setCompanionKind(ev.currentTarget.value === "insect_brood" ? "insect_brood" : "beast_egg"); setArmedClaim(false); }}
          >
            <option value="beast_egg">{trSect(lang, "Beast Egg", "Trứng Linh Thú", "灵兽卵")}</option>
            <option value="insect_brood">{trSect(lang, "Insect Brood", "Ấu Trùng Linh", "灵虫卵")}</option>
          </select>
          <span style={{ display: "inline-flex" }} {...beastTip}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={claimDisabled}
              data-testid="btn-sect-buy-starter-companion"
              onClick={() => setArmedClaim(true)}
            >
              {starterAlreadyClaimed
                ? trSect(lang, "Claimed", "Đã nhận", "已领取")
                : trSect(lang, `Claim (${formatNum(starterPriceLt, 0)} LT)`, `Nhận (${formatNum(starterPriceLt, 0)} LT)`, `领取 (${formatNum(starterPriceLt, 0)} 灵石)`)}
            </button>
          </span>
        </div>
        {armedClaim && (
          <div role="alertdialog" data-testid="sect-beast-claim-confirm" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4, padding: "4px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-row-paper-sel)", fontSize: "var(--ttd-text-xs)" }}>
            <span>{trSect(lang, `Spend ${formatNum(starterPriceLt, 0)} LT?`, `Chi ${formatNum(starterPriceLt, 0)} LT?`, `花费 ${formatNum(starterPriceLt, 0)} 灵石？`)}</span>
            <span style={{ display: "inline-flex", gap: 4 }}>
              <button type="button" className="ttd-wood-btn" autoFocus onClick={() => setArmedClaim(false)}>{trSect(lang, "Cancel", "Hủy", "取消")}</button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                data-testid="btn-sect-beast-claim-confirm"
                onClick={() => {
                  setArmedClaim(false);
                  void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "buy_sect_starter_companion", target_id: sectId, aux_id: companionKind, flag: null }));
                }}
              >
                {trSect(lang, "Confirm", "Xác nhận", "确认")}
              </button>
            </span>
          </div>
        )}
      </section>

      {/* Talisman Hall Link Card (`sect_window.gd:2381-2418`) */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-talisman-hall">
        <div style={{ display: "flex", alignItems: "center", gap: 5, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <img src={resolveBuildingIcon("talisman_hall")} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
            {trSect(lang, "TALISMAN HALL", "PHÙ LỤC ĐƯỜNG", "符箓堂")}
          </strong>
        </div>
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
          {trSect(
            lang,
            `Hall Lv.${talismanHallLevel} · +${talismanHallLevel * 3}% draw success at sect seat.`,
            `Cấp ${talismanHallLevel} · +${talismanHallLevel * 3}% tỷ lệ vẽ phù tại sơn môn.`,
            `${talismanHallLevel}级符堂 · 山门制符成功率 +${talismanHallLevel * 3}%。`,
          )}
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ alignSelf: "flex-start" }}
          data-testid="btn-sect-open-talisman-workshop"
          {...talismanTip}
          onClick={() => navigateToWindow("talismans")}
        >
          <img src={resolveBuildingIcon("talisman_hall")} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {trSect(lang, "Open Talisman Workshop ›", "Mở Phù Lục Đài ›", "打开符箓工坊 ›")}
        </button>
      </section>
    </div>
  );
}
