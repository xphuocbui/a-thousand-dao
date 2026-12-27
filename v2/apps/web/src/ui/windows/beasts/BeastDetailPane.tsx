/**
 * v1-faithful 4-inset Spirit Beast detail inspector (`BST-09`).
 *
 * Sections:
 * 1. `Selected Spirit Beast` (`96x118` framed portrait, species/realm, inline rename).
 * 2. `Growth & Loyalty` (loyalty meter, hatched state, honest DTO-bounded notes).
 * 3. `Combat & Contract` (active/rest status, natal bond status).
 * 4. `Actions` (renders action verbs, feed core picker & advancement material picker).
 */

import { useEffect, useRef, type CSSProperties, type ReactNode } from "react";
import type { BeastDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  formatNum,
  formatRealm,
  humanizeSlug,
  resolveBeastIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { BEAST_RENAME_MAX_CHARS, normalizeBeastRename } from "./beasts_logic.js";

export interface BeastDetailPaneProps {
  readonly beast: BeastDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onRename: (nextName: string) => Promise<boolean>;
  readonly actionsSlot: ReactNode;
  readonly materialsSlot?: ReactNode;
}

const INSET_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
};

const INSET_TITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  color: "var(--ttd-ink-dark)",
};

const MINI_TILE_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 2,
  padding: "6px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
};

function RenameInlineRow({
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
  const submit = (raw: string): void => {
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
        onCommit={(val) => submit(val)}
      />
      <button
        type="button"
        className="ttd-wood-btn"
        disabled={busy}
        onMouseDown={(ev) => ev.preventDefault()}
        onClick={() => submit(inputRef.current?.value ?? beastName)}
      >
        {uiText(lang, "Rename", "Đổi tên", "改名")}
      </button>
    </div>
  );
}

/** 4-inset right-hand inspector for the currently selected Spirit Beast. */
export function BeastDetailPane({
  beast,
  lang,
  busy,
  onRename,
  actionsSlot,
  materialsSlot,
}: BeastDetailPaneProps) {
  const loyaltyPct = Math.max(0, Math.min(100, beast.loyalty));
  const portraitUrl = resolveBeastIcon(beast.species || beast.name);

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }}
      data-testid={`beast-detail-${beast.entity_id}`}
    >
      {/* Inset 1: Selected Spirit Beast */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Selected Spirit Beast", "Linh Thú Đang Chọn", "已选灵兽")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
          <div
            style={{
              width: 96,
              height: 118,
              borderRadius: 2,
              overflow: "hidden",
              flexShrink: 0,
              border: `2px solid ${beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`,
              backgroundColor: "var(--ttd-lacquer-deep)",
            }}
          >
            <img
              src={portraitUrl}
              alt={beast.name}
              width={96}
              height={118}
              decoding="sync"
              style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
            />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 6 }}>
            <h3
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-heading)",
                fontWeight: 700,
                color: "var(--ttd-ink-dark)",
              }}
            >
              {beast.name}
            </h3>
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
              {humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)}
            </div>
            <RenameInlineRow
              beastId={beast.entity_id}
              beastName={beast.name}
              lang={lang}
              busy={busy}
              onRename={onRename}
            />
          </div>
        </div>
      </section>

      {/* Inset 2: Growth & Loyalty */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Growth & Loyalty", "Trưởng Thành & Trung Thành", "成长与忠诚")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Stage", "Trạng thái", "状态")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {beast.hatched ? uiText(lang, "Hatched", "Đã nở", "已孵化") : uiText(lang, "Egg", "Trứng", "未孵化")}
            </strong>
          </div>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Loyalty", "Trung thành", "忠诚度")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {formatNum(beast.loyalty, 0)}%
            </strong>
          </div>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
          <div
            style={{
              width: `${loyaltyPct}%`,
              height: "100%",
              backgroundColor:
                loyaltyPct >= 60
                  ? "var(--ttd-meter-good)"
                  : loyaltyPct >= 30
                    ? "var(--ttd-meter-warn)"
                    : "var(--ttd-meter-bad)",
            }}
          />
        </div>
      </section>

      {/* Inset 3: Combat & Contract */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Combat & Contract", "Xuất Chiến & Khế Ước", "出战与契约")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Deployment", "Vị trí", "部署")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {beast.active_in_combat ? uiText(lang, "Active in Combat", "Xuất chiến", "出战中") : uiText(lang, "Resting", "Nghỉ ngơi", "休整中")}
            </strong>
          </div>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Natal Bond", "Bản mệnh", "本命契约")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {beast.is_natal ? uiText(lang, "Bound", "Đã lập", "已缔结") : uiText(lang, "Not Bound", "Chưa lập", "未缔结")}
            </strong>
          </div>
          {(() => {
            const opt = beast as BeastDto & Partial<{
              readonly atk: number;
              readonly def: number;
              readonly hp: number;
              readonly element: string;
              readonly upkeep_lt: number;
            }>;
            const hasExtra =
              typeof opt.atk === "number" ||
              typeof opt.def === "number" ||
              typeof opt.hp === "number" ||
              typeof opt.element === "string";
            if (!hasExtra) return null;
            return (
              <>
                {typeof opt.hp === "number" && (
                  <div style={MINI_TILE_STYLE}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Health", "Khí huyết", "气血")}</span>
                    <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{formatNum(opt.hp, 0)}</strong>
                  </div>
                )}
                {typeof opt.atk === "number" && (
                  <div style={MINI_TILE_STYLE}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Attack", "Công kích", "攻击")}</span>
                    <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{formatNum(opt.atk, 0)}</strong>
                  </div>
                )}
                {typeof opt.def === "number" && (
                  <div style={MINI_TILE_STYLE}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Defence", "Phòng ngự", "防御")}</span>
                    <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{formatNum(opt.def, 0)}</strong>
                  </div>
                )}
                {typeof opt.element === "string" && opt.element.length > 0 && (
                  <div style={MINI_TILE_STYLE}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Element", "Ngũ hành", "五行")}</span>
                    <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{humanizeSlug(opt.element)}</strong>
                  </div>
                )}
              </>
            );
          })()}
        </div>
      </section>

      {/* Inset 4: Actions */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Actions", "Thao Tác", "操作")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {actionsSlot}
        {materialsSlot}
      </section>
    </div>
  );
}
