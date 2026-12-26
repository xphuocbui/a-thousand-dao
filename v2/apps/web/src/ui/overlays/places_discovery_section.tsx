/**
 * Discovery & Rumor actions panel (`search`, `corroborate_discovery_clue`,
 * `discard_discovery_clue`, `track_set_rumor`) extracted from `PlacesPanelOverlay.tsx`
 * (`RC15-8A-P1-11`, `C04-01`). Named exports only so `overlay_registry.ts` skips it.
 */

import { useRef, useState } from "react";
import type { Command, PlaceResidentSummaryDto } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import { buildDiscoveryCommand } from "./hud_overlays_helpers.js";

export { buildDiscoveryCommand };

export interface DiscoveryClueCard {
  readonly id: string;
  readonly label?: string;
  readonly corroborated?: boolean;
}

export interface PlacesDiscoverySectionProps {
  readonly placeId: string;
  readonly placeKind: string;
  readonly playerAtPlace: boolean;
  readonly residents: readonly PlaceResidentSummaryDto[];
  readonly clues?: readonly DiscoveryClueCard[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onResult?: (res: WindowCommandResult) => void;
  readonly onDispatch?: (cmd: Command) => Promise<WindowCommandResult>;
}

/** Places & Discovery section exposing Search Wilds, Track Set Rumor, and Discovery Clue actions. */
export function PlacesDiscoverySection({
  placeId,
  placeKind,
  playerAtPlace,
  residents,
  clues = [],
  busy,
  lang,
  onResult,
  onDispatch,
}: PlacesDiscoverySectionProps) {
  const [localBusy, setLocalBusy] = useState(false);
  const [selectedContactId, setSelectedContactId] = useState<string>(residents[0]?.person_id ?? "");
  const [clueIdDraft, setClueIdDraft] = useState("");
  const [rumorSetDraft, setRumorSetDraft] = useState("");
  const clueInputRef = useRef<HTMLInputElement | null>(null);
  const rumorInputRef = useRef<HTMLInputElement | null>(null);

  const effectiveContactId =
    residents.some((r) => r.person_id === selectedContactId)
      ? selectedContactId
      : (residents[0]?.person_id ?? "");

  const runDiscoveryOp = async (
    op: "search" | "corroborate_discovery_clue" | "discard_discovery_clue" | "track_set_rumor",
    targetId: string | null,
    auxId: string | null = null,
  ): Promise<void> => {
    setLocalBusy(true);
    const cmd = buildDiscoveryCommand(op, targetId, auxId);
    const res = await (onDispatch !== undefined ? onDispatch(cmd) : dispatchWindowCommand(cmd));
    setLocalBusy(false);
    if (res.ok) playUiCue("button_click");
    else playUiCue("refusal");
    onResult?.(res);
  };

  const disabled = busy || localBusy;
  const activeClueId = (clueInputRef.current?.value ?? clueIdDraft).trim();
  const activeRumorSet = (rumorInputRef.current?.value ?? rumorSetDraft).trim();
  const isCity = placeKind.toLowerCase().includes("city");

  return (
    <section style={SECTION_STYLE} data-testid="places-discovery-section">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" width={14} height={14} />
          {uiText(lang, "Discovery & Rumors", "Khám Phá & Tin Đồn", "探索与传闻")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{clues.length}</span>
      </h3>

      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={disabled || !playerAtPlace || isCity}
          data-testid="btn-places-search-wilds"
          onClick={() => void runDiscoveryOp("search", placeId)}
        >
          {uiText(lang, "Search Wilds", "Lục Tìm Hoang Dã", "搜寻荒野")}
        </button>

        <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flex: 1, minWidth: 180 }}>
          <UncontrolledTextInput
            id="places-rumor-set-input"
            inputRef={rumorInputRef}
            className="ttd-input"
            ariaLabel={uiText(lang, "Relic set ID to track", "Mã bộ pháp bảo theo dõi", "追踪套装编号")}
            placeholder={uiText(lang, "Set ID (rumor)...", "Mã bộ tin đồn...", "套装编号...")}
            debounceMs={60}
            onRawInput={(raw) => setRumorSetDraft(raw.trim())}
            onCommit={(v) => setRumorSetDraft(v.trim())}
          />
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={disabled || activeRumorSet.length === 0}
            data-testid="btn-places-track-rumor"
            onClick={() => void runDiscoveryOp("track_set_rumor", activeRumorSet)}
          >
            {uiText(lang, "Track Rumor", "Theo Tin Đồn", "追踪传闻")}
          </button>
        </div>
      </div>

      {residents.length > 0 && (
        <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Corroborate contact:", "Người đối chiếu:", "核验联系人：")}
          </span>
          <select
            className="ttd-input"
            aria-label={uiText(lang, "Corroborate contact", "Người đối chiếu", "核验联系人")}
            value={effectiveContactId}
            data-testid="select-places-clue-contact"
            onChange={(ev) => setSelectedContactId(ev.currentTarget.value)}
          >
            {residents.map((r) => (
              <option key={r.person_id} value={r.person_id}>
                {r.name}
              </option>
            ))}
          </select>
        </label>
      )}

      {clues.length > 0 ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="places-clue-list">
          {clues.map((clue) => (
            <div
              key={clue.id}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
                padding: "4px 6px",
                borderRadius: 3,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
              }}
            >
              <span style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-dark)" }}>
                {clue.label ?? clue.id}
                {clue.corroborated === true && (
                  <span style={{ ...PILL_BADGE_STYLE, marginLeft: 6 }}>
                    {uiText(lang, "Verified", "Đã xác thực", "已核验")}
                  </span>
                )}
              </span>
              <div style={{ display: "flex", gap: 4 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled || clue.corroborated === true || effectiveContactId.length === 0}
                  data-testid={`btn-clue-corroborate-${clue.id}`}
                  onClick={() => void runDiscoveryOp("corroborate_discovery_clue", clue.id, effectiveContactId)}
                >
                  {uiText(lang, "Corroborate", "Đối Chiếu", "核验")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-clue-discard-${clue.id}`}
                  onClick={() => void runDiscoveryOp("discard_discovery_clue", clue.id)}
                >
                  {uiText(lang, "Discard", "Hủy Bỏ", "丢弃")}
                </button>
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div style={FILTER_ROW_STYLE}>
          <UncontrolledTextInput
            id="places-clue-id-input"
            inputRef={clueInputRef}
            className="ttd-input"
            ariaLabel={uiText(lang, "Discovery clue ID", "Mã manh mối", "线索编号")}
            placeholder={uiText(lang, "Clue ID...", "Mã manh mối...", "线索编号...")}
            debounceMs={60}
            onRawInput={(raw) => setClueIdDraft(raw.trim())}
            onCommit={(v) => setClueIdDraft(v.trim())}
          />
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={disabled || activeClueId.length === 0 || effectiveContactId.length === 0}
            data-testid="btn-places-corroborate-clue"
            onClick={() => void runDiscoveryOp("corroborate_discovery_clue", activeClueId, effectiveContactId)}
          >
            {uiText(lang, "Corroborate", "Đối Chiếu", "核验")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={disabled || activeClueId.length === 0}
            data-testid="btn-places-discard-clue"
            onClick={() => void runDiscoveryOp("discard_discovery_clue", activeClueId)}
          >
            {uiText(lang, "Discard", "Hủy Bỏ", "丢弃")}
          </button>
        </div>
      )}
    </section>
  );
}
