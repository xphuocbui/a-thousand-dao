/**
 * `Tĩnh Tâm Điều Tức` (Heart-Demon Meditation) Card and Nearby Ancient Ruins List
 * for Cave Abode (`abode/`, audit #23, #24).
 */

import { useMemo } from "react";
import type { CharacterView, MapPlacePin, MapSnapshotView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  uiText,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

export interface AbodeTinhTamAndRuinsProps {
  readonly placeId: string | null;
  readonly knownRuinIds?: readonly string[] | undefined;
  readonly lang: UiLang;
  readonly busyCmd: boolean;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
  ) => Promise<void>;
}

export interface NearbyRuinRow {
  readonly id: string;
  readonly name: string;
  readonly grade: number;
  readonly isHere: boolean;
  readonly routeSeasons: number;
}

/** Computes nearby ruins from authoritative `nearby_ruins` IDs (when provided) or `MapSnapshotView.places`. */
export function selectNearbyRuins(
  places: readonly MapPlacePin[],
  originTile: readonly [number, number] | null,
  currentPlaceId: string | null,
  knownRuinIds?: readonly string[],
): readonly NearbyRuinRow[] {
  const allowSet = knownRuinIds !== undefined ? new Set(knownRuinIds) : null;
  const ruins = allowSet !== null
    ? places.filter((p) => allowSet.has(`l${p.id}`))
    : places.filter((p) => p.kind.trim().toLowerCase().includes("ruin"));
  const rows: NearbyRuinRow[] = ruins.map((r) => {
    const rid = `l${r.id}`;
    const isHere =
      (currentPlaceId !== null && rid === currentPlaceId) ||
      (originTile !== null && originTile[0] === r.tile[0] && originTile[1] === r.tile[1]);
    const dist = originTile !== null
      ? Math.hypot(r.tile[0] - originTile[0], r.tile[1] - originTile[1])
      : 4;
    return {
      id: rid,
      name: r.name,
      grade: r.is_famous ? 3 : r.is_seat ? 2 : 1,
      isHere,
      routeSeasons: isHere ? 0 : Math.max(0.5, Math.round((dist / 6) * 10) / 10),
    };
  });
  if (allowSet !== null) {
    const mapped = new Set(rows.map((r) => r.id));
    for (const rid of allowSet) {
      if (!mapped.has(rid)) {
        rows.push({ id: rid, name: rid, grade: 0, isHere: currentPlaceId === rid, routeSeasons: currentPlaceId === rid ? 0 : 1 });
      }
    }
  }
  return rows.sort((a, b) => (a.isHere === b.isHere ? a.routeSeasons - b.routeSeasons : a.isHere ? -1 : 1)).slice(0, 6);
}

/** Renders the Heart-Demon Meditation card and Nearby Ancient Ruins list. */
export function AbodeTinhTamAndRuins({
  placeId,
  knownRuinIds,
  lang,
  busyCmd,
  onRunAction,
}: AbodeTinhTamAndRuinsProps) {
  const charQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "abode_char_detail",
    { kind: "character_detail", person_id: null },
  );
  const mapQuery = useWindowQuery<MapSnapshotView & { readonly kind: "map_snapshot" }>(
    "abode_ruins_map",
    { kind: "map_snapshot", lens: "terrain" },
  );

  const tamMaBefore = Math.max(0, Math.round((charQuery.data?.tam_ma ?? 0) * 10) / 10);
  const estReduction = Math.min(tamMaBefore, 8);
  const tamMaAfter = Math.max(0, Math.round((tamMaBefore - estReduction) * 10) / 10);
  const recommended = tamMaBefore >= 10;
  const canMeditate = tamMaBefore > 0.05;

  const nearbyRuins = useMemo(
    () => selectNearbyRuins(mapQuery.data?.places ?? [], mapQuery.data?.player_tile ?? mapQuery.data?.abode_tile ?? null, placeId, knownRuinIds),
    [mapQuery.data?.places, mapQuery.data?.player_tile, mapQuery.data?.abode_tile, placeId, knownRuinIds],
  );

  return (
    <>
      {/* Tĩnh Tâm Điều Tức (Heart-Demon Meditation) Card */}
      <section className="ttd-abode-inset" data-testid="abode-tinh-tam-card">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
          <h3 className="ttd-abode-section-h3">
            <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
              <img src="/assets/icons/buildings/meditation_chamber.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
              {uiText(lang, "Tĩnh Tâm Điều Tức — Heart-Demon Meditation", "Tĩnh Tâm Điều Tức — Tẩy Tâm Ma", "静心调息——镇压心魔")}
            </span>
          </h3>
          {recommended && (
            <span
              data-testid="abode-tinh-tam-recommended"
              style={{
                ...PILL_BADGE_STYLE,
                borderColor: "var(--ttd-delta-neg)",
                backgroundColor: "var(--ttd-delta-neg)",
                color: "var(--ttd-bone)",
                fontWeight: 700,
              }}
            >
              {uiText(lang, "Recommended", "Khuyên dùng", "推荐")}
            </span>
          )}
        </div>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }} data-testid="abode-tinh-tam-projection">
          {tamMaBefore > 0.05
            ? uiText(
                lang,
                `1 season · 0 Tu Vi · -6..-10 Heart Demon (est. -${estReduction.toFixed(1)} · ${tamMaBefore.toFixed(1)} -> ${tamMaAfter.toFixed(1)})`,
                `1 quý · 0 Tu Vi · -6..-10 Tâm Ma (dự kiến -${estReduction.toFixed(1)} · ${tamMaBefore.toFixed(1)} -> ${tamMaAfter.toFixed(1)})`,
                `1季 · 0 修为 · -6..-10 心魔（预估 -${estReduction.toFixed(1)} · ${tamMaBefore.toFixed(1)} -> ${tamMaAfter.toFixed(1)}）`,
              )
            : uiText(
                lang,
                "1 season · 0 Tu Vi · -6..-10 Heart Demon (Heart clear)",
                `1 quý · 0 Tu Vi · -6..-10 Tâm Ma (Tâm cảnh thanh tịnh)`,
                `1季 · 0 修为 · -6..-10 心魔（道心澄明）`,
              )}
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps({
              entityKey: "ui:abode:tinh-tam",
              inlineFallback: buildInlineTooltip(
                "ui:abode:tinh-tam",
                uiText(lang, "Heart-Demon Meditation", "Tĩnh Tâm Điều Tức", "静心调息"),
                canMeditate
                  ? uiText(lang, "Spend 1 season calming inner turmoil to lower Heart Demon.", "Dành 1 quý điều tức để giảm Tâm Ma.", "耗费1季静坐调息以减轻心魔。")
                  : uiText(lang, "Your Heart Demon is already clear.", "Tâm Ma hiện đã thanh tịnh.", "当前心魔已清。"),
              ),
            })}
          >
            <button
              type="button"
              className={canMeditate ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
              disabled={busyCmd || !canMeditate}
              data-testid="btn-abode-meditate-heart-demon"
              onClick={() =>
                void onRunAction(async () => {
                  const res = await dispatchWindowCommand({ kind: "meditate_heart_demon" });
                  if (res.ok) charQuery.refetch();
                  return res;
                }, "abode_heal")
              }
            >
              {uiText(lang, "Meditate (1 Season)", "Tĩnh Tâm (1 Quý)", "静心调息 (1季)")}
            </button>
          </span>
        </div>
      </section>

      {/* Nearby Ancient Ruins List */}
      <section className="ttd-abode-inset" data-testid="abode-ruins-card">
        <h3 className="ttd-abode-section-h3">
          <span>{uiText(lang, "Nearby Ancient Ruins", "Di Tích Cổ Lân Cận", "附近古府遗迹")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{nearbyRuins.length}</span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        {nearbyRuins.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {uiText(lang, "No ancient ruins discovered nearby.", "Chưa phát hiện di tích cổ lân cận.", "附近暂未发现古府遗迹。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {nearbyRuins.map((ruin) => {
              const distLabel = ruin.isHere
                ? uiText(lang, "Here", "Tại đây", "此处")
                : uiText(lang, `~${ruin.routeSeasons.toFixed(1)} seasons away`, `cách ~${ruin.routeSeasons.toFixed(1)} quý`, `约 ${ruin.routeSeasons.toFixed(1)} 季路程`);
              return (
                <div
                  key={ruin.id}
                  data-testid={`abode-ruin-row-${ruin.id}`}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    padding: "6px 8px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-parchment-border)",
                    backgroundColor: "var(--ttd-parchment-base)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                >
                  <div style={{ minWidth: 0 }}>
                    <strong style={{ color: "var(--ttd-ink-dark)" }}>{ruin.grade > 0 ? `${ruin.name} (G${ruin.grade})` : ruin.name}</strong>
                    <div style={{ color: ruin.isHere ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }}>{distLabel}</div>
                  </div>
                  <span
                    style={{ display: "inline-flex" }}
                    {...createTooltipTriggerProps({
                      entityKey: `ui:abode:ruin:${ruin.id}`,
                      inlineFallback: buildInlineTooltip(
                        `ui:abode:ruin:${ruin.id}`,
                        ruin.name,
                        ruin.isHere
                          ? uiText(lang, "Scavenge this ancient ruin for relics and materials.", "Thám hiểm di tích cổ để tìm cổ vật và linh tài.", "探索此古府遗迹以搜寻宝物。")
                          : uiText(lang, `Travel to ${ruin.name} first to scavenge this ancient ruin.`, `Hãy hành trình đến ${ruin.name} trước khi khám phá.`, `请先前往 ${ruin.name} 再行搜寻。`),
                      ),
                    })}
                  >
                    <button
                      type="button"
                      className={ruin.isHere ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
                      disabled={busyCmd || !ruin.isHere}
                      data-testid={`btn-abode-scavenge-${ruin.id}`}
                      onClick={() =>
                        void onRunAction(() =>
                          dispatchWindowCommand({
                            kind: "world_misc_op",
                            op: "scavenge_ruin",
                            target_id: ruin.id,
                            aux_id: null,
                            flag: null,
                          }),
                        )
                      }
                    >
                      {uiText(lang, "Scavenge", "Khám Phá", "搜寻")}
                    </button>
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </>
  );
}
