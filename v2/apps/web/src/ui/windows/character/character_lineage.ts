/**
 * Lineage tree graph builder extracted from `CharacterTabs.tsx` (`RC608-P2-27`, pre-edit LOC split).
 *
 * Maps both blood/family ties and Sư Môn ties (including `"su_do"`, `"master"`,
 * `"disciple"`, `"grandmaster"`) into `LineageTreeCanvas` nodes and directed edges.
 */

import type { CharacterView } from "@ttd/bridge-types";
import type {
  LineageEdge,
  LineageNode,
} from "../../widgets/LineageTreeCanvas.js";
import { humanizeSlug, resolvePortraitUrl, type UiLang } from "../../components/index.js";
import type { PortraitManifest } from "./portrait_resolver.js";
import { formatCharRealm, trChar } from "./character_helpers.js";
import { classifyLineageTie } from "./character_logic.js";

export { classifyLineageTie };

/** Builds nodes and directed edges for `LineageTreeCanvas` from a `CharacterView`. */
export function buildLineageGraph(
  data: CharacterView,
  lang: UiLang,
  manifest: PortraitManifest | null,
): { readonly nodes: LineageNode[]; readonly edges: LineageEdge[] } {
  const nodes: LineageNode[] = [
    {
      id: data.person_id,
      name: data.name,
      roleLabel: trChar(lang, "Self", "Bản thân", "本人"),
      realmIndex: data.realm_index,
      realmLabel: formatCharRealm(data.realm_index, lang),
      alive: data.alive,
      branch: "subject",
      generation: "self",
      portraitUrl: resolvePortraitUrl(data, manifest),
      isSubject: true,
    },
  ];
  const edges: LineageEdge[] = [];
  const seen = new Set<string>([data.person_id]);

  for (const tie of data.ties) {
    if (seen.has(tie.target_id)) continue;
    const classified = classifyLineageTie(tie.relation);
    if (classified === null) continue;
    const { branch, generation, parentToChild } = classified;
    seen.add(tie.target_id);
    const tieExt = tie as typeof tie & {
      readonly age?: number;
      readonly realm_index?: number;
      readonly alive?: boolean;
      readonly sex?: string | null;
      readonly lifespan_max?: number | null;
    };
    nodes.push({
      id: tie.target_id,
      name: tie.target_name,
      roleLabel: humanizeSlug(tie.relation),
      realmIndex: Math.max(0, tieExt.realm_index ?? data.realm_index),
      alive: tieExt.alive ?? true,
      branch,
      generation,
      portraitUrl: resolvePortraitUrl(
        {
          person_id: tie.target_id,
          name: tie.target_name,
          age: tieExt.age ?? 40,
          realm_index: tieExt.realm_index ?? data.realm_index,
          sect_id: data.sect_id,
          sect_name: data.sect_name,
          sex: tieExt.sex ?? null,
          ...(tieExt.lifespan_max !== undefined ? { lifespan_max: tieExt.lifespan_max } : {}),
        },
        manifest,
      ),
    });
    edges.push(
      parentToChild
        ? { fromId: tie.target_id, toId: data.person_id, branch }
        : { fromId: data.person_id, toId: tie.target_id, branch },
    );
  }
  return { nodes, edges };
}
