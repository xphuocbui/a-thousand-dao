/**
 * Multi-generation Lineage tree graph builder for `CharacterBiographyTab` (`RC608-P2-27`):
 * - Preserves 5-generation parentage edges:
 *   `grandparent → parent → subject → child → grandchild`
 *   `grandmaster → master → subject → disciple → granddisciple`
 * - Preserves `sectName` and `roleKey` on every `LineageNode` for tooltips and micro-pips.
 * - Deterministically deduplicates relative portraits when multiple relatives share a pool.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { CharacterTieSummaryDto, CharacterView } from "@ttd/bridge-types";
import type { LineageEdge, LineageNode } from "../../widgets/LineageTreeCanvas.js";
import { humanizeSlug, resolvePortraitUrl, type UiLang } from "../../components/index.js";
import type { PortraitManifest } from "./portrait_resolver.js";
import { formatCharRealm, trChar } from "./character_helpers.js";
import { classifyLineageTie } from "./character_logic.js";

export { classifyLineageTie };

export type ExtendedLineageTieDto = CharacterTieSummaryDto & {
  readonly lifespan_max?: number | null;
  readonly sect_name?: string | null;
  readonly parent_id?: string | null;
  readonly parent_ids?: readonly string[];
  readonly master_id?: string | null;
  readonly master_ids?: readonly string[];
  readonly via_id?: string | null;
};

interface InternalNodeMeta {
  readonly id: string;
  readonly branch: "blood" | "su_mon";
  readonly generation: "grand" | "parent" | "self" | "child" | "grandchild";
  readonly parentIds: readonly string[];
  readonly masterIds: readonly string[];
}

function collectLinkIds(tie: ExtendedLineageTieDto, kind: "parent" | "master"): readonly string[] {
  const out: string[] = [];
  const add = (val: string | null | undefined): void => {
    const clean = (val ?? "").trim();
    if (clean.length > 0 && !out.includes(clean)) out.push(clean);
  };
  if (kind === "parent") {
    add(tie.parent_id);
    add(tie.via_id);
    for (const p of tie.parent_ids ?? []) add(p);
  } else {
    add(tie.master_id);
    add(tie.via_id);
    for (const m of tie.master_ids ?? []) add(m);
  }
  return out;
}

function pickDeduplicatedPortrait(
  person: {
    readonly person_id: string;
    readonly name: string;
    readonly age: number;
    readonly realm_index: number;
    readonly sect_id: string | null;
    readonly sect_name: string | null;
    readonly sex: string | null;
    readonly lifespan_max?: number | null;
  },
  manifest: PortraitManifest | null,
  usedUrls: Set<string>,
): string {
  const primary = resolvePortraitUrl(person, manifest);
  if (!usedUrls.has(primary) || manifest === null || manifest.typeList.length <= 1) {
    usedUrls.add(primary);
    return primary;
  }
  for (let salt = 1; salt <= 5; salt += 1) {
    const candidate = resolvePortraitUrl(
      { ...person, person_id: `${person.person_id}#v${salt}` },
      manifest,
    );
    if (!usedUrls.has(candidate)) {
      usedUrls.add(candidate);
      return candidate;
    }
  }
  usedUrls.add(primary);
  return primary;
}

/** Builds multi-generation nodes and directed parentage edges for `LineageTreeCanvas` from `CharacterView`. */
export function buildLineageGraph(
  data: CharacterView,
  lang: UiLang,
  manifest: PortraitManifest | null,
): { readonly nodes: LineageNode[]; readonly edges: LineageEdge[] } {
  const usedPortraits = new Set<string>();
  const subjectPortrait = resolvePortraitUrl(data, manifest);
  usedPortraits.add(subjectPortrait);

  const nodes: LineageNode[] = [
    {
      id: data.person_id,
      name: data.name,
      roleLabel: trChar(lang, "Self", "Bản thân", "本人"),
      roleKey: "subject",
      realmIndex: data.realm_index,
      realmLabel: formatCharRealm(data.realm_index, lang),
      sectName: data.sect_name,
      alive: data.alive,
      branch: "subject",
      generation: "self",
      portraitUrl: subjectPortrait,
      isSubject: true,
    },
  ];

  const metas: InternalNodeMeta[] = [];
  const seen = new Set<string>([data.person_id]);

  for (const rawTie of data.ties) {
    const tie = rawTie as ExtendedLineageTieDto;
    if (seen.has(tie.target_id)) continue;
    const classified = classifyLineageTie(tie.relation);
    if (classified === null) continue;
    seen.add(tie.target_id);
    const { branch, generation } = classified;
    const realmIdx = Math.max(0, Math.min(4, tie.realm_index ?? data.realm_index));
    const sectName = tie.sect_name !== undefined ? tie.sect_name : data.sect_name;
    const roleKey =
      branch === "su_mon"
        ? generation === "grand"
          ? "grandmaster"
          : generation === "parent"
            ? "master"
            : generation === "grandchild"
              ? "granddisciple"
              : generation === "child"
                ? "disciple"
                : "su_do"
        : generation === "grand"
          ? "grandparent"
          : generation === "parent"
            ? "parent"
            : generation === "grandchild"
              ? "grandchild"
              : generation === "child"
                ? "child"
                : "kin";

    nodes.push({
      id: tie.target_id,
      name: tie.target_name,
      roleLabel: humanizeSlug(tie.relation),
      roleKey,
      realmIndex: realmIdx,
      realmLabel: formatCharRealm(realmIdx, lang),
      sectName,
      alive: tie.alive ?? true,
      branch,
      generation,
      portraitUrl: pickDeduplicatedPortrait(
        {
          person_id: tie.target_id,
          name: tie.target_name,
          age: tie.age ?? (generation === "grand" ? 95 : generation === "parent" ? 65 : generation === "grandchild" ? 16 : 36),
          realm_index: realmIdx,
          sect_id: data.sect_id,
          sect_name: sectName ?? null,
          sex: tie.sex ?? null,
          ...(tie.lifespan_max !== undefined ? { lifespan_max: tie.lifespan_max } : {}),
        },
        manifest,
        usedPortraits,
      ),
    });

    metas.push({
      id: tie.target_id,
      branch,
      generation,
      parentIds: collectLinkIds(tie, "parent"),
      masterIds: collectLinkIds(tie, "master"),
    });
  }

  const edges: LineageEdge[] = [];
  const edgeKeys = new Set<string>();
  const addEdge = (fromId: string, toId: string, branch: "blood" | "su_mon"): void => {
    if (fromId === toId) return;
    const key = `${fromId}->${toId}:${branch}`;
    if (edgeKeys.has(key)) return;
    edgeKeys.add(key);
    edges.push({ fromId, toId, branch });
  };

  const byBranchGen = (
    branch: "blood" | "su_mon",
    gen: InternalNodeMeta["generation"],
  ): readonly InternalNodeMeta[] => metas.filter((m) => m.branch === branch && m.generation === gen);

  for (const branch of ["blood", "su_mon"] as const) {
    const grands = byBranchGen(branch, "grand");
    const parents = byBranchGen(branch, "parent");
    const peers = byBranchGen(branch, "self");
    const children = byBranchGen(branch, "child");
    const grandchildren = byBranchGen(branch, "grandchild");

    const parentIdsSet = new Set(parents.map((p) => p.id));
    const childIdsSet = new Set(children.map((c) => c.id));

    // 1. Grandparents/Grandmasters -> matching Parents/Masters (only infer when a single intermediate exists; never Cartesian all-to-all)
    for (const g of grands) {
      let linked = false;
      for (const p of parents) {
        const pLinks = branch === "su_mon" ? p.masterIds : p.parentIds;
        if (pLinks.includes(g.id)) {
          addEdge(g.id, p.id, branch);
          linked = true;
        }
      }
      if (!linked) {
        if (parents.length === 1) {
          addEdge(g.id, parents[0]!.id, branch);
        } else if (parents.length === 0) {
          addEdge(g.id, data.person_id, branch);
        }
      }
    }

    // 2. Parents/Masters -> Subject
    for (const p of parents) {
      addEdge(p.id, data.person_id, branch);
    }

    // 3. Same-generation ties (siblings/spouse/su_do) -> linked to Subject
    for (const peer of peers) {
      const links = branch === "su_mon" ? peer.masterIds : peer.parentIds;
      const matchedParent = links.find((lid) => parentIdsSet.has(lid));
      if (matchedParent !== undefined) {
        addEdge(matchedParent, peer.id, branch);
      } else {
        addEdge(data.person_id, peer.id, branch);
      }
    }

    // 4. Subject -> Children/Disciples
    for (const c of children) {
      addEdge(data.person_id, c.id, branch);
    }

    // 5. Children/Disciples -> Grandchildren/Granddisciples (preferring explicit parent_id/master_id; never Cartesian all-to-all)
    for (const gc of grandchildren) {
      const links = branch === "su_mon" ? gc.masterIds : gc.parentIds;
      const explicitMatches = links.filter((lid) => childIdsSet.has(lid));
      if (explicitMatches.length > 0) {
        for (const srcId of explicitMatches) addEdge(srcId, gc.id, branch);
      } else if (children.length === 1) {
        addEdge(children[0]!.id, gc.id, branch);
      } else if (children.length === 0) {
        addEdge(data.person_id, gc.id, branch);
      }
    }
  }

  return { nodes, edges };
}
