/**
 * Tier-2 locale overlays (`assets/data/l10n/<locale>/dao*.json`) for the Dao Do screen (`T-035`).
 *
 * The base catalogs and the host views carry the authoring language, so Way, node, mastery, capability and
 * side-tree text is replaced by record id. A record or field without a translation keeps its base text.
 * Way names and titles are Tier 1a: English shows the base Hán-Việt ones, never the plain-English overlay.
 */

import type {
  DaoDoClusterMasteryView,
  DaoDoNodeDetailView,
  DaoDoTopologyView,
  DaoDoView,
  DaoWayGraphView,
} from "@ttd/bridge-types";
import type { WayExtraMeta } from "./dao_catalog_extras.js";
import type { DaoUiCatalogs, MasteryGroupMeta } from "./dao_data_client.js";

type OverlayRecords = ReadonlyMap<string, Readonly<Record<string, string>>>;

export interface DaoLocaleOverlay {
  readonly ways: OverlayRecords;
  readonly nodes: OverlayRecords;
  /** Options by id; groups under `group:<id>`. */
  readonly masteries: OverlayRecords;
  readonly capabilities: OverlayRecords;
  readonly sideTrees: OverlayRecords;
}

const OVERLAY_FILES: Readonly<Record<keyof DaoLocaleOverlay, string>> = {
  ways: "dao.json",
  nodes: "dao_do_map.json",
  masteries: "dao_do_masteries.json",
  capabilities: "dao_do_capabilities.json",
  sideTrees: "dao_do_side_trees.json",
};

const NO_FIELDS: ReadonlySet<string> = new Set();
const EN_WAY_BASE_FIELDS: ReadonlySet<string> = new Set(["name", "title"]);

/** Parses one `{ records: { id: { field: text } } }` file without `omitFields`; anything malformed yields no records. */
export function parseOverlayRecords(rawText: string, omitFields: ReadonlySet<string> = NO_FIELDS): OverlayRecords {
  const out = new Map<string, Readonly<Record<string, string>>>();
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    return out;
  }
  if (typeof parsed !== "object" || parsed === null) return out;
  const records = (parsed as { readonly records?: unknown }).records;
  if (typeof records !== "object" || records === null) return out;
  for (const [id, raw] of Object.entries(records)) {
    if (typeof raw !== "object" || raw === null) continue;
    const fields: Record<string, string> = {};
    for (const [field, text] of Object.entries(raw as Record<string, unknown>)) {
      if (typeof text === "string" && text.trim().length > 0 && !omitFields.has(field)) fields[field] = text;
    }
    out.set(id, fields);
  }
  return out;
}

/** Loads the five Dao Do overlays; `en_PSEUDO` reads the English ones. */
export async function loadDaoLocaleOverlay(
  locale: string,
  fetchText: (url: string) => Promise<string>,
): Promise<DaoLocaleOverlay> {
  const folder = locale === "vi" || locale === "zh_CN" ? locale : "en";
  const read = async (file: string, omitFields?: ReadonlySet<string>): Promise<OverlayRecords> =>
    parseOverlayRecords(await fetchText(`/assets/data/l10n/${folder}/${file}`), omitFields);
  const [ways, nodes, masteries, capabilities, sideTrees] = await Promise.all([
    read(OVERLAY_FILES.ways, folder === "en" ? EN_WAY_BASE_FIELDS : undefined),
    read(OVERLAY_FILES.nodes), read(OVERLAY_FILES.masteries),
    read(OVERLAY_FILES.capabilities), read(OVERLAY_FILES.sideTrees),
  ]);
  return { ways, nodes, masteries, capabilities, sideTrees };
}

/** Returns `catalogs` with every overlaid text field replaced; ids, slugs and numbers are untouched. */
export function localizeDaoCatalogs(catalogs: DaoUiCatalogs, overlay: DaoLocaleOverlay): DaoUiCatalogs {
  const masteryGroups = catalogs.masteryGroups.map((g): MasteryGroupMeta => {
    const name = overlay.masteries.get(`group:${g.id}`)?.["name"] ?? g.name;
    return {
      ...g,
      ...(name !== undefined ? { name } : {}),
      options: g.options.map((o) => {
        const rec = overlay.masteries.get(o.id);
        return { ...o, name: rec?.["name"] ?? o.name, desc: rec?.["desc"] ?? o.desc };
      }),
    };
  });
  const capabilitiesById = new Map(catalogs.capabilitiesById);
  for (const [id, cap] of capabilitiesById) {
    const rec = overlay.capabilities.get(String(id));
    if (rec !== undefined) capabilitiesById.set(id, { name: rec["name"] ?? cap.name, desc: rec["desc"] ?? cap.desc });
  }
  const { extras } = catalogs;
  let localizedExtras = extras;
  if (extras !== undefined) {
    const wayExtrasById = new Map<string, WayExtraMeta>();
    for (const [id, way] of extras.wayExtrasById) {
      const rec = overlay.ways.get(id);
      wayExtrasById.set(id, { ...way, gloss: rec?.["gloss"] ?? way.gloss, daoQuote: rec?.["dao_quote"] ?? way.daoQuote });
    }
    const groupNameById = new Map(extras.masteryMeta.groupNameById);
    for (const g of masteryGroups) if (g.name !== undefined) groupNameById.set(g.id, g.name);
    localizedExtras = { ...extras, wayExtrasById, masteryMeta: { ...extras.masteryMeta, groupNameById } };
  }
  return {
    ...catalogs,
    masteryGroups,
    masteryGroupById: new Map(masteryGroups.map((g) => [g.id, g])),
    ways: catalogs.ways.map((w) => {
      const rec = overlay.ways.get(w.id);
      return { ...w, name: rec?.["name"] ?? w.name, title: rec?.["title"] ?? w.title, summary: rec?.["summary"] ?? w.summary };
    }),
    sideTrees: catalogs.sideTrees
      .map((t) => {
        const rec = overlay.sideTrees.get(t.id);
        return { ...t, title: rec?.["title"] ?? t.title, subtitle: rec?.["subtitle"] ?? t.subtitle };
      })
      .sort((a, b) => a.title.localeCompare(b.title)),
    capabilitiesById,
    ...(localizedExtras !== undefined ? { extras: localizedExtras } : {}),
    overlay,
  };
}

/** The host names an unnamed road "Road"; an empty name lets the UI show the localized kind label instead. */
function localizeNodeName(id: number | undefined, base: string, overlay: DaoLocaleOverlay): string {
  return overlay.nodes.get(String(id))?.["name"] ?? (base === "Road" ? "" : base);
}

export function localizeDaoTopology(topology: DaoDoTopologyView, overlay: DaoLocaleOverlay): DaoDoTopologyView {
  return {
    ...topology,
    node_names: topology.node_names.map((name, i) => localizeNodeName(topology.node_ids[i], name, overlay)),
  };
}

export function localizeDaoState(view: DaoDoView, overlay: DaoLocaleOverlay | undefined): DaoDoView {
  if (overlay === undefined) return view;
  return {
    ...view,
    side_trees: view.side_trees.map((t) => ({ ...t, title: overlay.sideTrees.get(t.template_id)?.["title"] ?? t.title })),
    unlocked_ways: view.unlocked_ways.map((w) => ({ ...w, name: overlay.ways.get(w.way_id)?.["name"] ?? w.name })),
    glimpse_offers: view.glimpse_offers.map((o) => {
      const rec = overlay.ways.get(o.way_id);
      return { ...o, name: rec?.["name"] ?? o.name, summary: rec?.["summary"] ?? o.summary };
    }),
  };
}

export function localizeWayGraph(view: DaoWayGraphView, overlay: DaoLocaleOverlay | undefined): DaoWayGraphView {
  const rec = overlay?.ways.get(view.way_id);
  if (rec === undefined) return view;
  return { ...view, name: rec["name"] ?? view.name, title: rec["title"] ?? view.title, summary: rec["summary"] ?? view.summary };
}

export function localizeNodeDetail(detail: DaoDoNodeDetailView, catalogs: DaoUiCatalogs): DaoDoNodeDetailView {
  const { overlay } = catalogs;
  if (overlay === undefined) return detail;
  const cap = detail.cap_id !== null ? overlay.capabilities.get(String(detail.cap_id)) : undefined;
  const hint = detail.cluster_mastery;
  const chosen = hint !== null && hint.chosen_mastery_id !== null ? overlay.masteries.get(hint.chosen_mastery_id) : undefined;
  // The hint lists option names without ids, in the catalog order of its group.
  const options = hint !== null ? catalogs.masteryGroupById.get(hint.group_id)?.options : undefined;
  return {
    ...detail,
    name: localizeNodeName(detail.node_id, detail.name, overlay),
    cap_name: cap?.["name"] ?? detail.cap_name,
    cap_desc: cap?.["desc"] ?? detail.cap_desc,
    cluster_mastery: hint === null ? null : {
      ...hint,
      group_name: overlay.masteries.get(`group:${hint.group_id}`)?.["name"] ?? hint.group_name,
      chosen_mastery_name: chosen?.["name"] ?? hint.chosen_mastery_name,
      chosen_mastery_desc: chosen?.["desc"] ?? hint.chosen_mastery_desc,
      option_names: options?.length === hint.option_names.length ? options.map((o) => o.name) : hint.option_names,
    },
  };
}

export function localizeClusterMastery(
  view: DaoDoClusterMasteryView,
  overlay: DaoLocaleOverlay | undefined,
): DaoDoClusterMasteryView {
  if (overlay === undefined) return view;
  const chosen = view.chosen_mastery_id !== null ? overlay.masteries.get(view.chosen_mastery_id) : undefined;
  return {
    ...view,
    group_name: overlay.masteries.get(`group:${view.group_id}`)?.["name"] ?? view.group_name,
    chosen_mastery_name: chosen?.["name"] ?? view.chosen_mastery_name,
    chosen_mastery_desc: chosen?.["desc"] ?? view.chosen_mastery_desc,
    options: view.options.map((o) => {
      const rec = overlay.masteries.get(o.id);
      return { ...o, name: rec?.["name"] ?? o.name, desc: rec?.["desc"] ?? o.desc };
    }),
  };
}
