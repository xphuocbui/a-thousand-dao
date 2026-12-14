/**
 * Cultivation World Compendium — Path-of-Building Analytical Build Planner Engine.
 *
 * Pure, deterministic, zero-DOM JavaScript calculation engine implementing the
 * canonical game formulas from:
 *   - src/gameplay/character/stat_sheet.gd
 *   - src/gameplay/character/character_rules.gd
 *   - src/gameplay/cultivation/cong_phap.gd
 *   - src/gameplay/items/equip_slots.gd & item_factory.gd
 *   - src/gameplay/combat/combat_power.gd
 *   - src/gameplay/combat/fight/fighter_compiler.gd & build_file_compiler.gd
 *   - src/gameplay/crafting/diagrams.gd
 *   - native/fight_core/src/defence_path.hpp & fight_engine.hpp
 *
 * Dual-environment UMD export: attaches `window.PlannerEngine` in browsers and
 * exports via `module.exports` in Node for automated verification tests.
 */
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.PlannerEngine = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  const THIEN_PHU_IDS = ["ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc"];
  const BASE_ELEMENTS = ["kim", "moc", "thuy", "hoa", "tho"];
  const VARIANT_ELEMENTS = ["phong", "huyet", "hu_khong", "loi", "am", "hon_don", "quang", "bang"];
  const ARTIFACT_LOCAL_STATS = new Set([
    "artifact_attack_pct",
    "artifact_defense_pct",
    "element_affinity_pct",
    "artifact_slots"
  ]);

  let _wasmBenchmarkBackend = null;
  let _wasmBenchmarkBackendName = "";

  function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v);
  }

  function deepClone(obj) {
    return JSON.parse(JSON.stringify(obj));
  }

  function base64UrlEncode(str) {
    if (typeof Buffer !== "undefined") {
      return Buffer.from(str, "utf8")
        .toString("base64")
        .replace(/\+/g, "-")
        .replace(/\//g, "_")
        .replace(/=+$/, "");
    }
    const bytes = new TextEncoder().encode(str);
    let bin = "";
    for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function base64UrlDecode(b64u) {
    let b64 = String(b64u || "").replace(/-/g, "+").replace(/_/g, "/");
    while (b64.length % 4) b64 += "=";
    if (typeof Buffer !== "undefined") {
      return Buffer.from(b64, "base64").toString("utf8");
    }
    const bin = atob(b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new TextDecoder().decode(bytes);
  }

  function b64ToBytes(b64u) {
    let b64 = String(b64u || "").replace(/-/g, "+").replace(/_/g, "/");
    while (b64.length % 4) b64 += "=";
    if (typeof Buffer !== "undefined") {
      return Uint8Array.from(Buffer.from(b64, "base64"));
    }
    const bin = atob(b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return bytes;
  }

  function bytesToB64Url(bytes) {
    if (typeof Buffer !== "undefined") {
      return Buffer.from(bytes)
        .toString("base64")
        .replace(/\+/g, "-")
        .replace(/\//g, "_")
        .replace(/=+$/, "");
    }
    let bin = "";
    for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function shortEffectName(raw) {
    return String(raw || "").split(" (")[0].trim();
  }

  /* ========================================================================
   * 1. Catalog Indexing (Fast O(1) lookups over all sibling bundles)
   * ======================================================================== */
  function createCatalog(plannerData, codexData, daoData, daoDoData) {
    const P = plannerData || {};
    const C = (codexData && codexData.tabs) || {};
    const D = daoData || {};
    const DD = daoDoData || {};

    const artsById = new Map();
    const artsList = Array.isArray(C.arts) ? C.arts : [];
    const artExtras = P.art_extras || {};
    for (const a of artsList) {
      const ext = artExtras[a.id] || {};
      artsById.set(a.id, Object.assign({}, a, ext));
    }

    const namedById = new Map();
    const namedList = (C.items && Array.isArray(C.items.named)) ? C.items.named : [];
    const itemCombat = P.item_combat || {};
    for (const it of namedList) {
      const ic = itemCombat[it.id] || {};
      namedById.set(it.id, Object.assign({}, it, {
        combatWards: ic.wards || [],
        combatReserves: ic.reserve_arts || []
      }));
    }

    const basesById = new Map();
    const basesList = (C.items && Array.isArray(C.items.bases)) ? C.items.bases : [];
    for (const b of basesList) basesById.set(b.id, b);

    const setsById = new Map();
    const pieceToSets = new Map();
    const setsList = Array.isArray(C.sets) ? C.sets : [];
    for (const s of setsList) {
      setsById.set(s.id, s);
      for (const pc of (s.pieces || [])) {
        const pid = typeof pc === "string" ? pc : pc.id;
        if (!pieceToSets.has(pid)) pieceToSets.set(pid, []);
        pieceToSets.get(pid).push(s);
      }
    }

    const cpById = new Map();
    const cpList = (C.cong_phap && Array.isArray(C.cong_phap.templates)) ? C.cong_phap.templates : [];
    for (const cp of cpList) cpById.set(cp.id, cp);

    const diagramsById = new Map();
    const diagramsList = (C.formations && Array.isArray(C.formations.diagrams)) ? C.formations.diagrams : [];
    for (const dg of diagramsList) diagramsById.set(dg.id, dg);

    const talismansById = new Map();
    const talismansList = (C.formations && Array.isArray(C.formations.talismans)) ? C.formations.talismans : [];
    for (const tl of talismansList) talismansById.set(tl.id, tl);

    const traitsById = new Map();
    const traitsList = (C.traits && Array.isArray(C.traits.list)) ? C.traits.list : [];
    for (const tr of traitsList) traitsById.set(tr.id, tr);

    const beastFamiliesById = new Map();
    const beastFamiliesList = (C.creatures && Array.isArray(C.creatures.beast_families)) ? C.creatures.beast_families : [];
    for (const bf of beastFamiliesList) beastFamiliesById.set(bf.id, bf);

    const insectsById = new Map();
    const insectsList = (C.creatures && Array.isArray(C.creatures.insects)) ? C.creatures.insects : [];
    for (const ins of insectsList) insectsById.set(ins.id, ins);

    const waysById = new Map();
    const waysList = Array.isArray(D.ways) ? D.ways : [];
    for (const w of waysList) waysById.set(w.id, w);

    const castById = new Map();
    const castList = Array.isArray(P.cast) ? P.cast : [];
    for (const c of castList) castById.set(c.id, c);

    const beltPillsById = new Map();
    const beltPillsList = Array.isArray(P.combat_belt_pills) ? P.combat_belt_pills : [];
    for (const bp of beltPillsList) {
      if (bp && bp.id) beltPillsById.set(bp.id, bp);
    }

    const sideTreesRaw = (P.side_trees && typeof P.side_trees === "object") ? P.side_trees : {};
    const sideTreeTemplatesById = new Map();
    for (const [tid, tmpl] of Object.entries(sideTreesRaw.templates || {})) {
      if (tmpl && typeof tmpl === "object") {
        const nodesById = new Map();
        for (const nd of (tmpl.nodes || [])) {
          if (nd && nd.id) nodesById.set(nd.id, nd);
        }
        sideTreeTemplatesById.set(tid, Object.assign({}, tmpl, { id: tmpl.id || tid, nodesById }));
      }
    }

    // Đạo Đồ index & adjacency list for BFS pathing
    const ddNodes = Array.isArray(DD.nodes) ? DD.nodes : [];
    const ddN = ddNodes.length;
    const ddIdxByNid = new Map();
    const ddAdj = Array.from({ length: ddN }, () => []);
    for (let i = 0; i < ddN; i++) {
      ddIdxByNid.set(ddNodes[i][0], i);
    }
    const ddEdges = Array.isArray(DD.edges) ? DD.edges : [];
    for (let i = 0; i < ddEdges.length; i += 2) {
      const a = ddEdges[i];
      const b = ddEdges[i + 1];
      if (a >= 0 && a < ddN && b >= 0 && b < ddN) {
        ddAdj[a].push(b);
        ddAdj[b].push(a);
      }
    }
    const ddStartByKey = new Map();
    for (const st of (DD.starts || [])) {
      ddStartByKey.set(st.key, st);
    }
    const ddKinds = DD.kinds || ["start", "road", "small", "notable", "keystone", "capability"];
    const ddKeystoneIdxs = [];
    const ddCapIdxs = [];
    const ddNotableIdxs = [];
    const kindKs = ddKinds.indexOf("keystone");
    const kindCap = ddKinds.indexOf("capability");
    const kindNot = ddKinds.indexOf("notable");
    const kindRoad = ddKinds.indexOf("road");
    for (let i = 0; i < ddN; i++) {
      const k = ddNodes[i][3];
      if (k === kindKs) ddKeystoneIdxs.push(i);
      else if (k === kindCap) ddCapIdxs.push(i);
      else if (k === kindNot) ddNotableIdxs.push(i);
    }

    const capByNid = new Map();
    for (const cap of (DD.capabilities || [])) {
      capByNid.set(cap.nid, cap);
    }

    // Cluster Masteries index (19 groups, 863 non-keystone clusters, budgetByRealm [0,1,2,4,8])
    const ddMastRaw = DD.masteries || {};
    const ddMastBudget = Array.isArray(ddMastRaw.budgetByRealm) && ddMastRaw.budgetByRealm.length
      ? ddMastRaw.budgetByRealm.map(Number)
      : [0, 1, 2, 4, 8];
    const ddMastGroups = Array.isArray(ddMastRaw.groups) ? ddMastRaw.groups : [];
    const ddMastGroupById = new Map();
    const ddMastOptionById = new Map();
    for (let gi = 0; gi < ddMastGroups.length; gi++) {
      const grp = ddMastGroups[gi];
      if (!grp || !grp.id) continue;
      ddMastGroupById.set(grp.id, grp);
      const opts = Array.isArray(grp.options) ? grp.options : [];
      for (let oi = 0; oi < opts.length; oi++) {
        const opt = opts[oi];
        if (opt && opt.id) {
          ddMastOptionById.set(opt.id, { groupIdx: gi, optIdx: oi, group: grp, opt });
        }
      }
    }
    const ddMetaObj = DD.meta || {};
    const ddMastClusters = [];
    const ddMastClusterById = new Map();
    for (const rawCl of (Array.isArray(ddMastRaw.clusters) ? ddMastRaw.clusters : [])) {
      if (!rawCl || rawCl.id == null) continue;
      const cid = Number(rawCl.id);
      const grp = ddMastGroups[rawCl.groupIdx] || null;
      const notableIds = Array.isArray(rawCl.notableIds) ? rawCl.notableIds.map(Number) : [];
      const nodeIds = Array.isArray(rawCl.nodeIds) ? rawCl.nodeIds.map(Number) : [];
      const notableIdxs = [];
      for (const nid of notableIds) {
        const ni = ddIdxByNid.get(nid);
        if (ni != null) notableIdxs.push(ni);
      }
      const nodeIdxs = [];
      for (const nid of nodeIds) {
        const ni = ddIdxByNid.get(nid);
        if (ni != null) nodeIdxs.push(ni);
      }
      let firstNotableName = "";
      for (const ni of notableIdxs) {
        const mn = ddMetaObj[String(ni)] && ddMetaObj[String(ni)].n;
        if (mn) {
          firstNotableName = mn;
          break;
        }
      }
      const clObj = {
        id: cid,
        groupIdx: Number(rawCl.groupIdx),
        cx: Number(rawCl.cx || 0),
        cy: Number(rawCl.cy || 0),
        notableIds,
        nodeIds,
        notableIdxs,
        nodeIdxs,
        group: grp,
        label: firstNotableName || (grp ? grp.en : `Cluster #${cid}`)
      };
      ddMastClusters.push(clObj);
      ddMastClusterById.set(cid, clObj);
    }

    return {
      P,
      C,
      D,
      DD,
      artsById,
      artsList,
      namedById,
      namedList,
      basesById,
      basesList,
      setsById,
      setsList,
      pieceToSets,
      cpById,
      cpList,
      diagramsById,
      diagramsList,
      talismansById,
      talismansList,
      traitsById,
      traitsList,
      beastFamiliesById,
      beastFamiliesList,
      insectsById,
      insectsList,
      waysById,
      waysList,
      castById,
      castList,
      beltPillsById,
      beltPillsList,
      sideTrees: {
        raw: sideTreesRaw,
        templatesById: sideTreeTemplatesById,
        techBindings: sideTreesRaw.tech_bindings || {},
        itemBindings: sideTreesRaw.item_bindings || {},
        itemFamilyTemplates: sideTreesRaw.item_family_templates || {},
        itemBaseTemplates: sideTreesRaw.item_base_templates || {},
        minItemGrade: Number(sideTreesRaw.min_item_grade_for_tree != null ? sideTreesRaw.min_item_grade_for_tree : 2),
        freeMasteryAllowance: sideTreesRaw.free_mastery_allowance || {}
      },
      daoDo: {
        nodes: ddNodes,
        n: ddN,
        adj: ddAdj,
        idxByNid: ddIdxByNid,
        startByKey: ddStartByKey,
        starts: DD.starts || [],
        kinds: ddKinds,
        kindKs,
        kindCap,
        kindNot,
        kindRoad,
        areas: DD.areas || [],
        stats: DD.stats || [],
        scopes: DD.scopes || [],
        grants: DD.grants || [],
        effects: DD.effects || [],
        meta: ddMetaObj,
        rules: DD.rules || {},
        realms: DD.realms || [],
        capabilities: DD.capabilities || [],
        capByNid,
        keystoneIdxs: ddKeystoneIdxs,
        capIdxs: ddCapIdxs,
        notableIdxs: ddNotableIdxs,
        masteries: {
          budgetByRealm: ddMastBudget,
          groups: ddMastGroups,
          groupById: ddMastGroupById,
          optionById: ddMastOptionById,
          clusters: ddMastClusters,
          clusterById: ddMastClusterById
        }
      }
    };
  }

  /* ========================================================================
   * 2. Đạo Đồ Tree Encoding / Decoding & BFS Shortest Path
   *    (100% bit-compatible with site/dao-do/index.html!)
   * ======================================================================== */
  function encodeDaoDoAllocation(startKey, realmIdx, allocatedIdxs, catalog) {
    const st = catalog.daoDo.startByKey.get(startKey);
    const startIdx = st ? st.idx : 0;
    const idxs = Array.from(new Set(allocatedIdxs))
      .filter((i) => Number.isInteger(i) && i >= 0 && i < catalog.daoDo.n && i !== startIdx)
      .sort((a, b) => a - b);
    if (!idxs.length) return `v1.${startKey}.${realmIdx}`;
    const bytes = [];
    let prev = 0;
    for (const v of idxs) {
      let d = v - prev;
      prev = v;
      while (d >= 0x80) {
        bytes.push((d & 0x7f) | 0x80);
        d >>>= 7;
      }
      bytes.push(d);
    }
    const b64 = bytesToB64Url(new Uint8Array(bytes));
    return `v1.${startKey}.${realmIdx}.${b64}`;
  }

  function decodeDaoDoAllocation(str, catalog) {
    if (!str || typeof str !== "string") return null;
    const parts = str.split(".");
    if (parts[0] !== "v1" || parts.length < 2) return null;
    const st = catalog.daoDo.startByKey.get(parts[1]);
    if (!st) return null;
    const realmIdx = parts.length >= 3 ? parseInt(parts[2], 10) : 2;
    const allocated = new Set([st.idx]);
    if (parts.length >= 4 && parts[3]) {
      try {
        const bytes = b64ToBytes(parts[3]);
        let acc = 0;
        let shift = 0;
        let val = 0;
        for (let i = 0; i < bytes.length; i++) {
          const b = bytes[i];
          val |= (b & 0x7f) << shift;
          if ((b & 0x80) === 0) {
            acc += val;
            if (acc >= 0 && acc < catalog.daoDo.n) allocated.add(acc);
            val = 0;
            shift = 0;
          } else {
            shift += 7;
          }
        }
      } catch (_) {
        return null;
      }
    }
    return {
      startKey: st.key,
      realmIdx: Number.isInteger(realmIdx) && realmIdx >= 0 && realmIdx <= 4 ? realmIdx : 2,
      allocated: Array.from(allocated).sort((a, b) => a - b)
    };
  }

  function bfsDaoDoPath(allocatedSet, targetIdx, catalog) {
    if (targetIdx < 0 || targetIdx >= catalog.daoDo.n) return [];
    if (allocatedSet.has(targetIdx)) return [];
    const n = catalog.daoDo.n;
    const adj = catalog.daoDo.adj;
    const parent = new Int32Array(n);
    parent.fill(-1);
    const queue = new Int32Array(n);
    let qh = 0;
    let qt = 0;
    for (const s of allocatedSet) {
      if (s >= 0 && s < n) {
        parent[s] = s;
        queue[qt++] = s;
      }
    }
    let found = false;
    while (qh < qt) {
      const u = queue[qh++];
      const nb = adj[u];
      for (let i = 0; i < nb.length; i++) {
        const v = nb[i];
        if (parent[v] === -1) {
          parent[v] = u;
          if (v === targetIdx) {
            found = true;
            break;
          }
          queue[qt++] = v;
        }
      }
      if (found) break;
    }
    if (!found) return [];
    const path = [];
    let cur = targetIdx;
    while (!allocatedSet.has(cur) && cur !== -1) {
      path.push(cur);
      if (parent[cur] === cur) break;
      cur = parent[cur];
    }
    path.reverse();
    return path;
  }

  const REALM_DAO_DO_BUDGET = [51, 120, 216, 357, 566];
  const ARCHETYPE_FOCUS_ELS = {
    kiem_tu: ["kim"],
    dan_su: ["hoa", "moc"],
    the_tu: ["tho"],
    tran_su: ["tho", "kim"],
    linh_thuc_su: ["moc", "thuy"],
    phap_tu: ["thuy", "hoa"],
    tan_tu: []
  };
  const _defaultTreeCache = new WeakMap();

  function getRealmDaoDoBudget(realmIdx, catalog) {
    const r = clamp(Number.isFinite(Number(realmIdx)) ? Math.round(Number(realmIdx)) : 2, 0, 4);
    const realms = catalog && catalog.daoDo && Array.isArray(catalog.daoDo.realms) ? catalog.daoDo.realms : null;
    if (realms && realms[r] && Number(realms[r].points) > 0) {
      return Math.round(Number(realms[r].points));
    }
    return REALM_DAO_DO_BUDGET[r] || 216;
  }

  function _heapPush(heap, item) {
    heap.push(item);
    let i = heap.length - 1;
    while (i > 0) {
      const p = (i - 1) >> 1;
      const a = heap[i];
      const b = heap[p];
      if (a[0] > b[0] || (a[0] === b[0] && a[1] < b[1])) {
        heap[i] = b;
        heap[p] = a;
        i = p;
      } else {
        break;
      }
    }
  }

  function _heapPop(heap) {
    const top = heap[0];
    const last = heap.pop();
    const len = heap.length;
    if (len > 0) {
      heap[0] = last;
      let i = 0;
      while (true) {
        const l = (i << 1) + 1;
        const r = l + 1;
        let best = i;
        if (l < len && (heap[l][0] > heap[best][0] || (heap[l][0] === heap[best][0] && heap[l][1] < heap[best][1]))) {
          best = l;
        }
        if (r < len && (heap[r][0] > heap[best][0] || (heap[r][0] === heap[best][0] && heap[r][1] < heap[best][1]))) {
          best = r;
        }
        if (best === i) break;
        const tmp = heap[i];
        heap[i] = heap[best];
        heap[best] = tmp;
        i = best;
      }
    }
    return top;
  }

  function allocateDaoDoTargets(startKey, targetNids, catalog, opts) {
    const dd = catalog && catalog.daoDo;
    if (!dd) return { startKey: startKey || "kim", allocated: [] };
    const st = dd.startByKey.get(startKey) || dd.starts[0];
    if (!st) return { startKey: startKey || "kim", allocated: [] };

    const options = opts && typeof opts === "object" ? opts : null;
    const budget = options && Number(options.budget) > 0 ? Math.round(Number(options.budget)) : 0;
    const alloc = new Set([st.idx]);

    // Phase 1: BFS-connect startKey to every authored targetNid (clamped to budget if provided)
    for (const nid of (targetNids || [])) {
      if (budget > 0 && alloc.size - 1 >= budget) break;
      const idx = dd.idxByNid.get(Number(nid));
      if (idx == null || alloc.has(idx)) continue;
      const path = bfsDaoDoPath(alloc, idx, catalog);
      for (let i = 0; i < path.length; i++) {
        if (budget > 0 && alloc.size - 1 >= budget) break;
        alloc.add(path[i]);
      }
    }

    // Backwards-compatible early exit when no budget expansion was requested
    if (budget <= 0 || alloc.size - 1 >= budget) {
      return {
        startKey: st.key,
        allocated: Array.from(alloc).sort((a, b) => a - b)
      };
    }

    // Phase 2: Deterministic cluster-guided + priority-frontier expansion up to full realm budget
    const realmIdx = options.realm != null ? clamp(Math.round(Number(options.realm)), 0, 4) : 2;
    const capRealmMin = (dd.rules && dd.rules.cap_realm_min != null) ? Number(dd.rules.cap_realm_min) : 2;
    const rootEls = options.rootElements || {};
    const rootVars = options.rootVariants || {};
    const archId = String(options.archetype || "");

    const focusWeights = Object.create(null);
    let ownedBaseCount = 0;
    for (const [el, pur] of Object.entries(rootEls)) {
      const p = Number(pur);
      if (p > 0) {
        ownedBaseCount++;
        focusWeights[el] = 0.5 + 0.5 * Math.min(1.0, p / 100.0);
      }
    }
    for (const [vl, pur] of Object.entries(rootVars)) {
      const p = Number(pur);
      if (p > 0) {
        focusWeights[vl] = 0.5 + 0.5 * Math.min(1.0, p / 100.0);
      }
    }
    for (const af of (ARCHETYPE_FOCUS_ELS[archId] || [])) {
      if (!focusWeights[af]) focusWeights[af] = 0.65;
    }
    if (!Object.keys(focusWeights).length) {
      focusWeights[st.key] = 0.85;
    }
    const chaosAllowed = Boolean(focusWeights.hon_don || ownedBaseCount >= 5);

    const isBody = archId === "the_tu";
    const isSword = archId === "kiem_tu";
    const isFormation = archId === "tran_su";
    const STAT_NORM = {
      attack_pct:             { w: isBody ? 3.6 : 5.5, div: 6.0 },
      crit_chance_pct:        { w: 3.2, div: 4.0 },
      crit_damage_pct:        { w: 3.0, div: 10.0 },
      art_speed_pct:          { w: 3.2, div: 4.0 },
      basic_speed_pct:        { w: 1.5, div: 6.0 },
      resist_pen_pct:         { w: 1.6, div: 35.0 },
      pierce_pct:             { w: 2.2, div: 4.0 },
      artifact_power_pct:     { w: isSword ? 3.5 : 2.2, div: 4.0 },
      stack_effect_pct:       { w: 2.0, div: 8.0 },
      stack_grant:            { w: 2.0, div: 1.0 },
      khi_huyet_pct:          { w: isBody ? 4.5 : 2.2, div: 5.0 },
      linh_luc_pct:           { w: isBody ? 1.2 : 2.0, div: 5.0 },
      defense_pct:            { w: isBody ? 3.2 : 1.8, div: 4.0 },
      resist_pct:             { w: isBody ? 2.2 : 1.3, div: 30.0 },
      ward_efficiency_pct:    { w: 1.5, div: 4.0 },
      block_rating:           { w: isBody ? 2.5 : 1.2, div: 6.0 },
      body_shield_pct:        { w: isBody ? 3.0 : 1.2, div: 4.0 },
      linh_luc_regen_pct:     { w: 1.4, div: 0.4 },
      linh_luc_regen_inc_pct: { w: 1.2, div: 6.0 },
      health_regen_pct:       { w: isBody ? 2.2 : 1.0, div: 0.4 },
      health_regen_inc_pct:   { w: isBody ? 1.8 : 0.9, div: 6.0 },
      healing_pct:            { w: 0.8, div: 5.0 },
      evade_pct:              { w: 1.1, div: 2.0 },
      than_thuc_pct:          { w: 1.0, div: 4.0 },
      formation_power_pct:    { w: isFormation ? 3.0 : 0.6, div: 5.0 }
    };

    const ddAreas = dd.areas;
    const ddNodes = dd.nodes;
    const ddStats = dd.stats;
    const ddAdj = dd.adj;
    const areaScaleCache = new Float64Array(ddAreas.length);
    const areaMatchCache = new Uint8Array(ddAreas.length);
    for (let ai = 0; ai < ddAreas.length; ai++) {
      const a = String(ddAreas[ai] || "exact");
      if (!a || a === "exact" || a === "center" || a === "neutral") {
        areaScaleCache[ai] = 1.0;
        areaMatchCache[ai] = 0;
      } else if (a === "chaos" || a === "hon_don") {
        areaScaleCache[ai] = chaosAllowed ? 1.0 : 0.25;
        areaMatchCache[ai] = chaosAllowed ? 1 : 0;
      } else if (a.startsWith("el:")) {
        const el = a.slice(3);
        const fw = focusWeights[el] || 0;
        areaScaleCache[ai] = fw > 0 ? fw : 0.25;
        areaMatchCache[ai] = fw > 0 ? 1 : 0;
      } else if (a.startsWith("var:")) {
        const vl = a.slice(4);
        const fw = focusWeights[vl] || 0;
        areaScaleCache[ai] = fw > 0 ? fw : 0.25;
        areaMatchCache[ai] = fw > 0 ? 1 : 0;
      } else if (a.startsWith("border:")) {
        let best = 0.25;
        let matched = 0;
        const parts = a.slice(7).split(":");
        for (let pi = 0; pi < parts.length; pi++) {
          const fw = focusWeights[parts[pi]] || 0;
          if (fw > 0) {
            matched = 1;
            if (fw > best) best = fw;
          }
        }
        areaScaleCache[ai] = best;
        areaMatchCache[ai] = matched;
      } else {
        areaScaleCache[ai] = 0.5;
        areaMatchCache[ai] = 0;
      }
    }

    function canAutoTake(idx) {
      const nd = ddNodes[idx];
      if (!nd) return false;
      const kind = nd[3];
      // Do not auto-pick unauthored Keystones (may impose harsh drawbacks like no_ward / single_artifact)
      if (kind === dd.kindKs) return false;
      if (kind === dd.kindCap && realmIdx < capRealmMin) return false;
      return true;
    }

    function nodeStatScore(idx) {
      const nd = ddNodes[idx];
      if (!nd || !Array.isArray(nd[9])) return 0.0;
      const payload = nd[9];
      let sum = 0.0;
      for (let i = 0; i < payload.length; i++) {
        const mod = payload[i];
        const stInfo = ddStats[mod[0]];
        if (!stInfo) continue;
        const cfg = STAT_NORM[stInfo[0]];
        if (!cfg) continue;
        sum += cfg.w * clamp(Math.abs(Number(mod[1])) / cfg.div, 0.4, 2.5);
      }
      return sum * (areaScaleCache[nd[4]] || 1.0);
    }

    // Single BFS from Phase-1 allocation for cluster distance ranking
    const n = dd.n;
    const dist = new Int32Array(n);
    dist.fill(-1);
    const bq = new Int32Array(n);
    let qh = 0;
    let qt = 0;
    for (const s of alloc) {
      if (s >= 0 && s < n) {
        dist[s] = 0;
        bq[qt++] = s;
      }
    }
    while (qh < qt) {
      const u = bq[qh++];
      const nb = ddAdj[u];
      const du = dist[u] + 1;
      for (let i = 0; i < nb.length; i++) {
        const v = nb[i];
        if (dist[v] === -1) {
          dist[v] = du;
          bq[qt++] = v;
        }
      }
    }

    // Phase 2a: Rank matching-element combat clusters and connect top Notables + cluster nodes
    const clusters = (dd.masteries && Array.isArray(dd.masteries.clusters)) ? dd.masteries.clusters : [];
    const rankedClusters = [];
    for (let ci = 0; ci < clusters.length; ci++) {
      const cl = clusters[ci];
      if (!cl.notableIdxs || !cl.notableIdxs.length) continue;
      const n0 = cl.notableIdxs[0];
      const nd0 = ddNodes[n0];
      if (!nd0) continue;
      if ((areaScaleCache[nd0[4]] || 0) < 0.5) continue;
      // Avoid over-targeting dedicated penetration clusters (keeps realistic Ward mitigation ratios)
      if (cl.group && cl.group.id === "penetration") continue;
      let clVal = 0.0;
      for (let ni = 0; ni < cl.nodeIdxs.length; ni++) {
        clVal += nodeStatScore(cl.nodeIdxs[ni]);
      }
      if (clVal <= 2.5) continue;
      const d = dist[n0] >= 0 ? dist[n0] : 999;
      const eff = clVal / (Math.max(1.0, d * 0.7) + cl.nodeIdxs.length * 0.55);
      rankedClusters.push({ cl, eff, notableIdx: n0 });
    }
    rankedClusters.sort((a, b) => (b.eff - a.eff) || (a.cl.id - b.cl.id));

    const clusterPhaseCap = Math.floor(budget * 0.88);
    for (let ri = 0; ri < rankedClusters.length; ri++) {
      if (alloc.size - 1 >= clusterPhaseCap) break;
      const rc = rankedClusters[ri];
      if (!alloc.has(rc.notableIdx)) {
        const path = bfsDaoDoPath(alloc, rc.notableIdx, catalog);
        if (!path.length || (alloc.size - 1 + path.length) > budget) continue;
        // Skip paths that would forcibly pass through an unauthored Keystone
        let safePath = true;
        for (let pi = 0; pi < path.length; pi++) {
          if (!canAutoTake(path[pi])) {
            safePath = false;
            break;
          }
        }
        if (!safePath) continue;
        for (let pi = 0; pi < path.length; pi++) alloc.add(path[pi]);
      }
      // Allocate valuable connected nodes inside this cluster
      let progressed = true;
      while (progressed && alloc.size - 1 < budget) {
        progressed = false;
        for (let ni = 0; ni < rc.cl.nodeIdxs.length; ni++) {
          const idx = rc.cl.nodeIdxs[ni];
          if (alloc.has(idx) || alloc.size - 1 >= budget) continue;
          if (!canAutoTake(idx)) continue;
          if (nodeStatScore(idx) <= 0.4 && ddNodes[idx][3] !== dd.kindNot) continue;
          const nb = ddAdj[idx];
          for (let j = 0; j < nb.length; j++) {
            if (alloc.has(nb[j])) {
              alloc.add(idx);
              progressed = true;
              break;
            }
          }
        }
      }
    }

    // Phase 2b: Deterministic Max-Heap frontier fill for remaining budget
    const kindBase = [1.0, 0.8, 1.0, 4.5, 1.5, 2.0];
    const seen = new Uint8Array(n);
    const heap = [];
    for (const u of alloc) seen[u] = 1;

    function frontierScore(idx) {
      const nd = ddNodes[idx];
      const base = kindBase[nd[3]] || 1.0;
      const ai = nd[4];
      const sc = areaScaleCache[ai] || 1.0;
      const focusMult = areaMatchCache[ai] ? 2.0 : 1.0;
      return (base * focusMult + nodeStatScore(idx) * 2.2) * sc;
    }

    for (const u of alloc) {
      const nb = ddAdj[u];
      for (let i = 0; i < nb.length; i++) {
        const v = nb[i];
        if (!seen[v] && canAutoTake(v)) {
          seen[v] = 1;
          _heapPush(heap, [frontierScore(v), v]);
        }
      }
    }

    while (alloc.size - 1 < budget && heap.length > 0) {
      const best = _heapPop(heap);
      const u = best[1];
      if (alloc.has(u)) continue;
      alloc.add(u);
      const nb = ddAdj[u];
      for (let i = 0; i < nb.length; i++) {
        const v = nb[i];
        if (!seen[v] && canAutoTake(v)) {
          seen[v] = 1;
          _heapPush(heap, [frontierScore(v), v]);
        }
      }
    }

    return {
      startKey: st.key,
      allocated: Array.from(alloc).sort((a, b) => a - b)
    };
  }

  function autoPickDaoDoMasteries(allocatedIdxs, realmIdx, catalog, opts) {
    const budget = getMasteryBudget(realmIdx, false, catalog);
    if (budget <= 0 || !catalog || !catalog.daoDo) return {};
    const dd = catalog.daoDo;
    const unlocked = getUnlockedClusters(allocatedIdxs, catalog);
    if (!unlocked.length) return {};
    const allocSet = allocatedIdxs instanceof Set ? allocatedIdxs : new Set(allocatedIdxs || []);
    const options = opts && typeof opts === "object" ? opts : {};
    const rootEls = options.rootElements || {};
    const rootVars = options.rootVariants || {};
    const archId = String(options.archetype || "");

    const focusGroups = new Set();
    for (const el of [...Object.keys(rootEls), ...Object.keys(rootVars)]) {
      if (el === "hoa") focusGroups.add("fire_offense");
      else if (el === "thuy" || el === "bang") focusGroups.add("water_ice");
      else if (el === "moc" || el === "phong") focusGroups.add("wood_wind");
      else if (el === "tho") focusGroups.add("earth_weight");
      else if (el === "kim") focusGroups.add("metal_blade");
      else if (el === "loi" || el === "quang" || el === "am" || el === "hon_don") focusGroups.add("variant_chaos");
    }
    if (archId === "kiem_tu") focusGroups.add("metal_blade");

    const OFF_STATS = new Set([
      "attack_pct", "crit_damage_pct", "crit_chance_pct", "art_speed_pct",
      "artifact_power_pct", "stack_effect_pct", "stack_grant", "basic_speed_pct"
    ]);
    const DEF_STATS = new Set([
      "khi_huyet_pct", "linh_luc_pct", "defense_pct", "resist_pct",
      "body_shield_pct", "resist_pen_pct", "pierce_pct", "ward_efficiency_pct", "block_rating"
    ]);

    const cands = [];
    for (let ci = 0; ci < unlocked.length; ci++) {
      const cl = unlocked[ci];
      const grp = cl.group;
      if (!grp || !Array.isArray(grp.options)) continue;
      let inv = 0;
      for (let ni = 0; ni < cl.nodeIdxs.length; ni++) {
        if (allocSet.has(cl.nodeIdxs[ni])) inv++;
      }
      let gBase = 0.8;
      if (focusGroups.has(grp.id)) gBase = 4.0;
      else if (["crit_precision", "art_tempo", "metal_blade", "vitality_regen", "guard_ward", "linh_luc_flow", "ailment_curse"].includes(grp.id)) gBase = 2.8;
      else if (grp.id === "penetration") gBase = 2.1;
      else if (["fire_offense", "water_ice", "wood_wind", "earth_weight", "variant_chaos"].includes(grp.id)) gBase = 1.4;

      for (let oi = 0; oi < grp.options.length; oi++) {
        const opt = grp.options[oi];
        if (!opt || !opt.id) continue;
        let sc = gBase;
        if (Number(opt.amp || opt.cluster_amp_pct || 0) > 0) {
          sc += Math.min(3.5, inv * 0.55);
        }
        const mods = Array.isArray(opt.mods) ? opt.mods : [];
        for (let mi = 0; mi < mods.length; mi++) {
          const stInfo = dd.stats[mods[mi][0]];
          if (!stInfo) continue;
          const sk = stInfo[0];
          if (OFF_STATS.has(sk)) sc += 1.8;
          else if (DEF_STATS.has(sk)) sc += 1.0;
        }
        cands.push({ cid: cl.id, optIdx: oi, optId: opt.id, score: sc });
      }
    }

    cands.sort((a, b) => (b.score - a.score) || (a.cid - b.cid) || (a.optIdx - b.optIdx));
    const picks = {};
    const seenOptIds = new Set();
    let count = 0;
    for (let i = 0; i < cands.length && count < budget; i++) {
      const c = cands[i];
      const ck = String(c.cid);
      if (picks[ck] != null || seenOptIds.has(c.optId)) continue;
      seenOptIds.add(c.optId);
      picks[ck] = c.optIdx;
      count++;
    }
    return picks;
  }

  /* ========================================================================
   * 2b. Đạo Đồ Cluster Mastery Helpers (wire-compatible with site/dao-do/index.html)
   * ======================================================================== */
  function getMasteryBudget(realmIdx, freeform, catalog) {
    if (freeform) return Infinity;
    const arr = (catalog && catalog.daoDo && catalog.daoDo.masteries && catalog.daoDo.masteries.budgetByRealm)
      || [0, 1, 2, 4, 8];
    const r = clamp(Number.isFinite(Number(realmIdx)) ? Math.round(Number(realmIdx)) : 0, 0, arr.length - 1);
    return Number(arr[r] || 0);
  }

  function getUnlockedClusters(allocatedIdxs, catalog) {
    const mast = catalog && catalog.daoDo && catalog.daoDo.masteries;
    if (!mast || !Array.isArray(mast.clusters)) return [];
    const allocSet = allocatedIdxs instanceof Set ? allocatedIdxs : new Set(allocatedIdxs || []);
    if (!allocSet.size) return [];
    const out = [];
    for (const cl of mast.clusters) {
      if (!cl.group) continue;
      for (let i = 0; i < cl.notableIdxs.length; i++) {
        if (allocSet.has(cl.notableIdxs[i])) {
          out.push(cl);
          break;
        }
      }
    }
    return out;
  }

  function normalizeDaoDoMasteries(rawMap, catalog) {
    const out = {};
    if (!rawMap || typeof rawMap !== "object") return out;
    const mast = catalog && catalog.daoDo && catalog.daoDo.masteries;
    const clusterById = mast ? mast.clusterById : null;
    const optionById = mast ? mast.optionById : null;
    const entries = Object.entries(rawMap).sort((a, b) => Number(a[0]) - Number(b[0]));
    for (const [rawCid, rawVal] of entries) {
      const cid = parseInt(rawCid, 10);
      if (!Number.isInteger(cid) || cid < 0) continue;
      let optIdx = -1;
      if (typeof rawVal === "number" && Number.isInteger(rawVal)) {
        optIdx = rawVal;
      } else if (typeof rawVal === "string") {
        const trimmed = rawVal.trim();
        if (/^\d+$/.test(trimmed)) {
          optIdx = parseInt(trimmed, 10);
        } else if (optionById && optionById.has(trimmed)) {
          const hit = optionById.get(trimmed);
          const cl = clusterById ? clusterById.get(cid) : null;
          if (!cl || !cl.group || cl.group.id === hit.group.id) {
            optIdx = hit.optIdx;
          }
        }
      }
      if (optIdx < 0) continue;
      if (clusterById) {
        const cl = clusterById.get(cid);
        if (!cl || !cl.group || optIdx >= (cl.group.options || []).length) continue;
      }
      out[String(cid)] = optIdx;
    }
    return out;
  }

  function encodeDaoDoMasteries(masteries) {
    if (!masteries || typeof masteries !== "object") return "";
    const pairs = [];
    for (const [k, v] of Object.entries(masteries)) {
      const cid = parseInt(k, 10);
      const optIdx = parseInt(v, 10);
      if (Number.isInteger(cid) && cid >= 0 && Number.isInteger(optIdx) && optIdx >= 0) {
        pairs.push([cid, optIdx]);
      }
    }
    if (!pairs.length) return "";
    pairs.sort((a, b) => a[0] - b[0]);
    return pairs.map(([cid, optIdx]) => `${cid}:${optIdx}`).join(",");
  }

  function decodeDaoDoMasteries(str, allocatedIdxs, catalog) {
    const out = {};
    if (!str || typeof str !== "string") return out;
    const mast = catalog && catalog.daoDo && catalog.daoDo.masteries;
    if (!mast) return out;
    const checkUnlock = allocatedIdxs != null;
    const unlockedSet = checkUnlock
      ? new Set(getUnlockedClusters(allocatedIdxs, catalog).map((c) => c.id))
      : null;
    const seenOptIds = new Set();
    for (const token of str.split(",")) {
      const t = token.trim();
      if (!t) continue;
      const sep = t.indexOf(":");
      if (sep <= 0) continue;
      const cid = parseInt(t.slice(0, sep), 10);
      const optIdx = parseInt(t.slice(sep + 1), 10);
      const cl = mast.clusterById.get(cid);
      if (!cl || !cl.group) continue;
      if (!Number.isInteger(optIdx) || optIdx < 0 || optIdx >= cl.group.options.length) continue;
      if (checkUnlock && !unlockedSet.has(cid)) continue;
      const opt = cl.group.options[optIdx];
      if (!opt || seenOptIds.has(opt.id)) continue;
      seenOptIds.add(opt.id);
      out[String(cid)] = optIdx;
    }
    return out;
  }

  /* ========================================================================
   * 3. Default Build & Preset Hydration (Cast, Đạo Way, Tree, Share Code)
   * ======================================================================== */
  const DEFAULT_CONFIG_BASE = {
    targetKind: "typical",
    targetRealm: 2,
    customTarget: {
      ward_pts: 615,
      body_pts: 0,
      resist: 0,
      block: 16.4,
      evade: 0,
      hp_mult: 1.0,
      dps_mult: 1.0
    },
    wardActive: true,
    targetBurning: false,
    targetPoisoned: false,
    targetSundered: false,
    targetExposed: false,
    stance: "composed",
    elementResonance: false,
    formationSituation: "laid",
    freeformMasteries: false
  };

  const DEFAULT_THIEN_PHU = {
    ngo_tinh: 68,
    can_cot: 64,
    than_hon: 66,
    khi_van: 55,
    dao_tam: 65,
    mi_luc: 52
  };

  function createDefaultBuild(catalog) {
    const st = catalog && catalog.daoDo && catalog.daoDo.startByKey.get("kim");
    const kiemWay = catalog && catalog.waysById.get("kiem");
    const defaultWayNodes = kiemWay ? pickWayNodesByBudget(kiemWay, 18, "") : [0];
    const defaultRootEls = { kim: 78, tho: 55 };

    // Allocate full Core Formation (R2 = 216 pts) Đạo Đồ budget + 2 Cluster Masteries (cached per catalog)
    let defaultDaoDo = { startKey: st ? st.key : "kim", allocated: st ? [st.idx] : [] };
    let defaultMasteries = {};
    if (catalog && catalog.daoDo && catalog.daoDo.adj) {
      let cached = _defaultTreeCache.get(catalog);
      if (!cached) {
        const budget = getRealmDaoDoBudget(2, catalog);
        const res = allocateDaoDoTargets(st ? st.key : "kim", [], catalog, {
          budget,
          realm: 2,
          rootElements: defaultRootEls,
          archetype: "kiem_tu"
        });
        const mast = autoPickDaoDoMasteries(res.allocated, 2, catalog, {
          rootElements: defaultRootEls,
          archetype: "kiem_tu"
        });
        cached = { daoDo: res, masteries: mast };
        _defaultTreeCache.set(catalog, cached);
      }
      defaultDaoDo = { startKey: cached.daoDo.startKey, allocated: cached.daoDo.allocated.slice() };
      defaultMasteries = Object.assign({}, cached.masteries);
    }

    return {
      name: "Core Formation Sword Cultivator",
      castId: "",
      realm: 2,
      stage: 1,
      root: {
        elements: Object.assign({}, defaultRootEls),
        variants: {}
      },
      thienPhu: Object.assign({}, DEFAULT_THIEN_PHU),
      perk: "",
      traits: [],
      mainTech: { id: "dia_kim", layer: 9 },
      secondTech: { id: "", layer: 1 },
      auxTechs: [{ id: "afterimage-sword-canon", layer: 8 }],
      gear: [
        { kind: "named", id: "blade-thousand-cut-sword", slot: "weapon" },
        { kind: "named", id: "blade-edge-hiding-robe", slot: "armour" },
        { kind: "custom", id: "starter_ward_bell", name: "Bronze Ward Bell (Hộ Thân Chung)", base: "chuong", tier: 2, grade: 3, element: "kim", affixes: [{ stat: "artifact_defense_pct", value: 20 }], slot: "extra" }
      ],
      arts: [
        { id: "blade-thousand-cut-return", enabled: true },
        { id: "phantom-sword", enabled: true },
        { id: "triple-draw", enabled: true },
        { id: "flying-sword", enabled: true }
      ],
      primaryArtId: "blade-thousand-cut-return",
      diagram: { id: "truong_xa", level: 2, skill: 2, slotArts: [] },
      talismans: [],
      companions: { beast: null, insect: null },
      daoDo: defaultDaoDo,
      daoDoMasteries: defaultMasteries,
      daoWays: [{ id: "kiem", nodes: defaultWayNodes }],
      sideTrees: {},
      combatBelt: [],
      config: Object.assign({}, DEFAULT_CONFIG_BASE, {
        customTarget: Object.assign({}, DEFAULT_CONFIG_BASE.customTarget)
      })
    };
  }

  function normalizeSideTrees(raw) {
    const out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) return out;
    for (const [k, v] of Object.entries(raw)) {
      if (!k || !v || typeof v !== "object") continue;
      const tmplId = String(v.templateId || v.template_id || v.template || "");
      const rawRanks = (v.ranks && typeof v.ranks === "object") ? v.ranks : {};
      const ranks = {};
      for (const [nid, rk] of Object.entries(rawRanks)) {
        const rv = Math.max(0, Math.round(Number(rk) || 0));
        if (nid && rv > 0) ranks[String(nid)] = rv;
      }
      if (tmplId || Object.keys(ranks).length) {
        out[String(k)] = { templateId: tmplId, ranks };
      }
    }
    return out;
  }

  function normalizeCombatBelt(raw) {
    if (!raw) return [];
    const arr = Array.isArray(raw) ? raw : [raw];
    const out = [];
    for (const ent of arr) {
      if (!ent) continue;
      if (typeof ent === "string") {
        if (ent.trim()) out.push({ id: ent.trim(), quality: 0 });
      } else if (typeof ent === "object" && (ent.id || ent.recipe_id)) {
        out.push({
          id: String(ent.id || ent.recipe_id),
          quality: clamp(Math.round(Number(ent.quality) || 0), 0, 3)
        });
      }
    }
    return out;
  }

  function resolveSideTreeTemplate(kind, target, catalog) {
    const st = catalog && catalog.sideTrees;
    if (!st || !st.templatesById) return null;
    if (kind === "template") {
      return st.templatesById.get(String(target || "")) || null;
    }
    if (kind === "tech") {
      const tid = typeof target === "string" ? target : (target && target.id ? String(target.id) : "");
      if (!tid) return null;
      const tdef = catalog.cpById && catalog.cpById.get(tid);
      if (tdef && tdef.side_tree_template && st.templatesById.has(String(tdef.side_tree_template))) {
        return st.templatesById.get(String(tdef.side_tree_template));
      }
      if (st.techBindings[tid] && st.templatesById.has(st.techBindings[tid])) {
        return st.templatesById.get(st.techBindings[tid]);
      }
      if (tdef && tdef.tech_id && st.techBindings[tdef.tech_id] && st.templatesById.has(st.techBindings[tdef.tech_id])) {
        return st.templatesById.get(st.techBindings[tdef.tech_id]);
      }
      if (tdef && String(tdef.tech_kind || "main") === "body" && st.templatesById.has("tech_body")) {
        return st.templatesById.get("tech_body");
      }
      if (tdef) {
        const rawEls = Array.isArray(tdef.elements) && tdef.elements.length
          ? tdef.elements
          : (Array.isArray(tdef.names) && tdef.names.length
            ? tdef.names
            : (tdef.element ? [tdef.element] : []));
        for (const rawEl of rawEls) {
          const byEl = `tech_${String(rawEl)}`;
          if (st.templatesById.has(byEl)) return st.templatesById.get(byEl);
        }
      }
      return st.templatesById.get("tech_general") || null;
    }
    if (kind === "item") {
      const itemId = typeof target === "string" ? target : (target && target.id ? String(target.id) : "");
      if (itemId && st.itemBindings[itemId] && st.templatesById.has(st.itemBindings[itemId])) {
        return st.templatesById.get(st.itemBindings[itemId]);
      }
      const ndef = itemId && catalog.namedById ? catalog.namedById.get(itemId) : null;
      const grade = (target && target.grade != null) ? Number(target.grade) : (ndef && ndef.grade != null ? Number(ndef.grade) : 0);
      if (grade < st.minItemGrade && !ndef) return null;
      const base = (target && target.base) || (ndef && ndef.base) || "";
      const baseTmpl = (base && st.itemBaseTemplates[base]) ? st.itemBaseTemplates[base] : "";
      if ((baseTmpl === "item_blade" || baseTmpl === "item_defence") && st.templatesById.has(baseTmpl)) {
        return st.templatesById.get(baseTmpl);
      }
      const family = (target && target.family) || (ndef && ndef.family) || "";
      if (family && st.itemFamilyTemplates[family] && st.templatesById.has(st.itemFamilyTemplates[family])) {
        return st.templatesById.get(st.itemFamilyTemplates[family]);
      }
      if (baseTmpl && st.templatesById.has(baseTmpl)) {
        return st.templatesById.get(baseTmpl);
      }
      return st.templatesById.get("item_vessel") || null;
    }
    return null;
  }

  function compileCombatBeltPill(entry, catalog, pillEffectPct, slotIdx = 0, multiSlot = false) {
    if (!entry || !catalog || !catalog.beltPillsById) return null;
    const rid = typeof entry === "string" ? entry : String(entry.id || entry.recipe_id || "");
    const rec = catalog.beltPillsById.get(rid);
    if (!rec || !rec.combat_belt) return null;
    const cb = rec.combat_belt;
    const cfg = (catalog.P && catalog.P.rules && catalog.P.rules.combat_belt) || {};
    const qStep = Number(cfg.quality_step != null ? cfg.quality_step : 0.15);
    const pctFloor = Number(cfg.pill_effect_pct_floor != null ? cfg.pill_effect_pct_floor : 0.5);
    const triggers = cfg.triggers || {
      hp_below: { read: "own.hp_share", op: "<=" },
      qi_below: { read: "own.qi_share", op: "<=" },
      debuffs_gte: { read: "own.cleansable", op: ">=" }
    };
    const trigSpec = triggers[cb.trigger];
    if (!trigSpec) return null;
    const quality = clamp(Math.round(Number(entry.quality) || 0), 0, 3);
    const scale = (1.0 + qStep * quality) * Math.max(pctFloor, 1.0 + (Number(pillEffectPct) || 0) / 100.0);
    let effVal = Math.max(0.0, Number(cb.value || 0) * scale);
    if (cb.effect === "cleanse_debuffs") {
      effVal = Math.max(1, Math.floor(effVal + 0.5));
    }
    const conds = [{ read: trigSpec.read, op: trigSpec.op, value: Number(cb.threshold || 0) }];
    if (multiSlot) {
      conds.push({ read: "tag.belt_pill_cd", op: "==", value: 0 });
    }
    if (slotIdx > 0 && cb.effect === "soul_shield_pct") {
      conds.push({ read: "own.body_shield_share", op: "<=", value: 0.05 });
    }
    const doActions = [];
    if (slotIdx === 0 && cb.effect !== "soul_shield_pct") {
      doActions.push({ burn_pill: { belt_effect: cb.effect, value: effVal } });
    } else {
      switch (cb.effect) {
        case "heal_hp_pct":
          doActions.push({ heal: { share: effVal } });
          break;
        case "gain_qi_pct":
          doActions.push({ gain_qi: { share: effVal } });
          break;
        case "cleanse_debuffs":
          doActions.push({ cleanse: { n: effVal } });
          doActions.push({ cleanse: { curses: 1 } });
          break;
        case "soul_shield_pct":
          doActions.push({ shield: { body: effVal } });
          doActions.push({
            mod: {
              for: 8.0,
              body_stops_soul: Math.min(0.30, effVal),
              soul_res: Math.round(effVal * 100.0)
            }
          });
          break;
        default:
          return null;
      }
    }
    if (multiSlot) {
      doActions.push({ ground_tag: { tag: "belt_pill_cd", for: 3.0 } });
    }
    const inlineEffect = {
      id: `combat_belt:${rid}`,
      on: "pulse",
      limit: { per_fight: 1 },
      if: conds,
      do: doActions
    };
    return {
      id: rid,
      name: rec.name || rid,
      quality,
      trigger: cb.trigger,
      threshold: Number(cb.threshold || 0),
      effectKind: cb.effect,
      beltPillMode: Number(cb.belt_pill_mode || 0),
      value: effVal,
      danDoc: Number(cb.dan_doc || 0),
      inlineEffect
    };
  }

  function normalizeBuild(raw, catalog) {
    if (!raw || typeof raw !== "object") return createDefaultBuild(catalog);
    const b = {
      name: raw.name != null ? String(raw.name) : "Build",
      castId: raw.castId ? String(raw.castId) : "",
      realm: clamp(Number.isFinite(Number(raw.realm)) ? Math.round(Number(raw.realm)) : 2, 0, 4),
      stage: clamp(Number.isFinite(Number(raw.stage)) ? Math.round(Number(raw.stage)) : 0, 0, 3),
      root: {
        elements: Object.assign({}, (raw.root && raw.root.elements) || {}),
        variants: Object.assign({}, (raw.root && raw.root.variants) || {})
      },
      thienPhu: Object.assign({}, DEFAULT_THIEN_PHU, raw.thienPhu || {}),
      perk: raw.perk ? String(raw.perk) : "",
      traits: Array.isArray(raw.traits) ? raw.traits.slice() : [],
      mainTech: raw.mainTech && raw.mainTech.id ? { id: String(raw.mainTech.id), layer: Number(raw.mainTech.layer) || 1 } : { id: "", layer: 1 },
      secondTech: raw.secondTech && raw.secondTech.id ? { id: String(raw.secondTech.id), layer: Number(raw.secondTech.layer) || 1 } : { id: "", layer: 1 },
      auxTechs: Array.isArray(raw.auxTechs) ? raw.auxTechs.filter((x) => x && x.id).map((x) => ({ id: String(x.id), layer: Number(x.layer) || 1 })) : [],
      gear: Array.isArray(raw.gear) ? raw.gear.map((g) => deepClone(g)) : [],
      arts: Array.isArray(raw.arts)
        ? raw.arts.filter((a) => a && a.id).map((a) => {
          const entry = { id: String(a.id), enabled: a.enabled !== false };
          const fk = a.free_slot_kind != null ? String(a.free_slot_kind).trim() : "";
          if (fk) entry.free_slot_kind = fk;
          return entry;
        })
        : [],
      primaryArtId: raw.primaryArtId ? String(raw.primaryArtId) : "",
      diagram: Object.assign({ id: "", level: 1, skill: 1, slotArts: [] }, raw.diagram || {}),
      talismans: Array.isArray(raw.talismans) ? raw.talismans.slice() : [],
      companions: Object.assign({ beast: null, insect: null }, raw.companions || {}),
      daoDo: Object.assign({ startKey: "kim", allocated: [] }, raw.daoDo || {}),
      daoDoMasteries: normalizeDaoDoMasteries(raw.daoDoMasteries || (raw.daoDo && raw.daoDo.masteries) || {}, catalog),
      daoWays: Array.isArray(raw.daoWays) ? raw.daoWays.map((w) => ({ id: String(w.id), nodes: Array.isArray(w.nodes) ? w.nodes.slice() : [0], facet: w.facet || "" })) : [],
      sideTrees: normalizeSideTrees(raw.sideTrees || raw.side_trees),
      combatBelt: normalizeCombatBelt(raw.combatBelt || raw.combat_belt),
      config: Object.assign({}, DEFAULT_CONFIG_BASE, raw.config || {})
    };
    b.config.customTarget = Object.assign({}, DEFAULT_CONFIG_BASE.customTarget, (raw.config && raw.config.customTarget) || {});
    return b;
  }

  function autoCollectArts(build, catalog) {
    const candidates = [];
    const seen = new Set();
    const maxSlots = (catalog.P.engine && catalog.P.engine.lib_constants.slots_by_realm[build.realm]) || 5;

    function addCandidate(aid, orderBias) {
      if (!aid || seen.has(aid) || !catalog.artsById.has(aid)) return;
      seen.add(aid);
      candidates.push({ id: aid, def: catalog.artsById.get(aid), seq: candidates.length, orderBias });
    }

    const techEntries = [build.mainTech, build.secondTech, ...(build.auxTechs || [])];
    for (const te of techEntries) {
      if (!te || !te.id) continue;
      const tdef = catalog.cpById.get(te.id);
      if (!tdef) continue;
      for (const ab of (tdef.abilities || [])) {
        if ((te.layer || 1) >= (ab.unlock_layer || 1)) {
          addCandidate(ab.id || ab.ability_id, 0);
        }
      }
    }

    for (const g of (build.gear || [])) {
      if (g.kind === "named") {
        const nd = catalog.namedById.get(g.id);
        if (nd) {
          for (const a of (nd.arts || [])) {
            addCandidate(typeof a === "string" ? a : a.id, 1);
          }
        }
      } else if (g.base) {
        const bd = catalog.basesById.get(g.base);
        if (bd && (bd.roles || []).includes("weapon") && bd.common_art) {
          addCandidate(bd.common_art, 1);
        }
      }
    }

    for (const dw of (build.daoWays || [])) {
      if (!dw || !dw.id) continue;
      const wdef = catalog.waysById.get(dw.id);
      if (wdef && Array.isArray(wdef.arts)) {
        for (const a of wdef.arts) {
          addCandidate(typeof a === "string" ? a : a.id, 2);
        }
      }
    }

    const rootEls = (build.root && build.root.elements) || {};
    const rootVars = (build.root && build.root.variants) || {};
    function artPriority(cand) {
      const a = cand.def || {};
      const cArt = Number(a.c_art || 0);
      if (cArt <= 0) return -1;
      const cd = Math.max(1.0, Number(a.cooldown != null ? a.cooldown : 3.0));
      const elPur = Number(rootEls[a.element] || rootVars[a.element] || 0);
      const elMult = elPur > 0 ? (1.0 + 0.35 * Math.min(1.0, elPur / 100.0)) : 1.0;
      return (cArt / cd + cArt * 0.35) * elMult;
    }

    // Prioritize damaging arts (c_art > 0) first by element match & DPS coefficient, then utility/ward/heal arts
    candidates.sort((a, b) => {
      const da = (a.def && Number(a.def.c_art || 0) > 0) ? 1 : 0;
      const db = (b.def && Number(b.def.c_art || 0) > 0) ? 1 : 0;
      if (da !== db) return db - da;
      if (da === 1) {
        const pa = artPriority(a);
        const pb = artPriority(b);
        if (Math.abs(pb - pa) > 1e-6) return pb - pa;
      }
      return a.seq - b.seq;
    });

    return candidates.slice(0, maxSlots).map((c) => ({ id: c.id, enabled: true }));
  }

  function fromCast(castId, catalog) {
    const preset = catalog.castById.get(castId);
    if (!preset) return null;

    const tp = {};
    for (let i = 0; i < THIEN_PHU_IDS.length; i++) {
      tp[THIEN_PHU_IDS[i]] = (preset.tp && preset.tp[i] != null) ? preset.tp[i] : 45;
    }

    const gear = [];
    for (const g of (preset.gr || [])) {
      if (typeof g === "string") {
        gear.push({ kind: "named", id: g });
      } else if (Array.isArray(g)) {
        const bdef = catalog.basesById.get(g[0]);
        gear.push({
          kind: "custom",
          id: `rolled_${g[0]}_${gear.length}`,
          name: bdef ? bdef.name : g[0],
          base: g[0],
          tier: preset.r,
          grade: g[1] || 0,
          element: g[2] || "",
          affixes: []
        });
      }
    }

    const traits = [];
    for (const tr of (preset.trs || [])) {
      if (typeof tr === "string") traits.push(tr);
      else if (Array.isArray(tr)) traits.push({ id: tr[0], tier: tr[1] || 1 });
    }

    const rootElements = (preset.rt && preset.rt.e) || {};
    const rootVariants = (preset.rt && preset.rt.v) || {};
    const realmBudget = getRealmDaoDoBudget(preset.r, catalog);
    let startKey = "kim";
    let targetNids = [];
    if (Array.isArray(preset.tr) && preset.tr.length >= 2) {
      startKey = preset.tr[0];
      targetNids = preset.tr[1] || [];
    } else {
      const topEl = Object.entries(rootElements).sort((a, b) => b[1] - a[1])[0];
      startKey = (topEl && catalog.daoDo.startByKey.has(topEl[0])) ? topEl[0] : "kim";
    }
    const daoDo = allocateDaoDoTargets(startKey, targetNids, catalog, {
      budget: realmBudget,
      realm: preset.r,
      rootElements,
      rootVariants,
      archetype: preset.ar || ""
    });

    const hasAuthoredMasteries = preset.ms && typeof preset.ms === "object" && Object.keys(preset.ms).length > 0;
    const daoDoMasteries = hasAuthoredMasteries
      ? preset.ms
      : autoPickDaoDoMasteries(daoDo.allocated, preset.r, catalog, {
          rootElements,
          rootVariants,
          archetype: preset.ar || ""
        });

    const daoWays = [];
    const wayIds = [];
    if (preset.dao && catalog.waysById.has(preset.dao)) wayIds.push(preset.dao);
    for (const wid of (preset.ws || [])) {
      if (catalog.waysById.has(wid) && !wayIds.includes(wid) && wayIds.length < 4) wayIds.push(wid);
    }
    // Allocate representative nodes along the character's canonical Đạo Way scaled by realm
    const targetDepthNodes = [4, 10, 18, 28, 40][preset.r] || 10;
    for (let wi = 0; wi < wayIds.length; wi++) {
      const wid = wayIds[wi];
      const wdef = catalog.waysById.get(wid);
      const count = wi === 0 ? targetDepthNodes : Math.max(3, Math.floor(targetDepthNodes * 0.45));
      const picked = pickWayNodesByBudget(wdef, count, wi === 0 ? (preset.df || "") : "");
      daoWays.push({ id: wid, nodes: picked, facet: wi === 0 ? (preset.df || "") : "" });
    }

    const build = normalizeBuild(
      {
        name: preset.n,
        castId: preset.id,
        realm: preset.r,
        stage: preset.st || 0,
        root: {
          elements: rootElements,
          variants: rootVariants
        },
        thienPhu: tp,
        perk: "",
        traits,
        mainTech: preset.mt ? { id: preset.mt[0], layer: preset.mt[1] } : { id: "", layer: 1 },
        secondTech: { id: "", layer: 1 },
        auxTechs: (preset.ax || []).map((a) => ({ id: a[0], layer: a[1] })),
        gear,
        arts: [],
        primaryArtId: "",
        diagram: { id: "", level: 1, skill: (preset.sk && preset.sk.tran_phap) || 1, slotArts: [] },
        talismans: [],
        companions: { beast: null, insect: null },
        daoDo,
        daoDoMasteries,
        daoWays,
        config: {
          targetKind: "typical",
          targetRealm: preset.r
        }
      },
      catalog
    );

    build.arts = autoCollectArts(build, catalog);
    if (build.arts.length) {
      // Pick highest c_art damaging art as primary
      let bestId = build.arts[0].id;
      let bestC = -1;
      for (const a of build.arts) {
        const ad = catalog.artsById.get(a.id);
        if (ad && (ad.c_art || 0) > bestC) {
          bestC = ad.c_art || 0;
          bestId = a.id;
        }
      }
      build.primaryArtId = bestId;
    }
    return build;
  }

  function pickWayNodesByBudget(wayDef, budget, facetHint) {
    if (!wayDef || !Array.isArray(wayDef.nodes) || !wayDef.nodes.length) return [];
    const n = wayDef.nodes.length;
    const startId = wayDef.startId || 0;
    const adj = Array.from({ length: n }, () => []);
    const edges = wayDef.edges || [];
    for (let i = 0; i < edges.length; i += 2) {
      const u = edges[i];
      const v = edges[i + 1];
      if (u >= 0 && u < n && v >= 0 && v < n) {
        adj[u].push(v);
        adj[v].push(u);
      }
    }
    // Prefer nodes belonging to matching facet if hint given
    let preferredFacet = -1;
    if (facetHint && Array.isArray(wayDef.facets)) {
      const low = facetHint.toLowerCase();
      preferredFacet = wayDef.facets.findIndex((f) => {
        const fn = `${f.name || ""} ${f.gloss || ""}`.toLowerCase();
        return fn.trim() && (low.includes(fn.trim()) || fn.includes(low.split(" ")[0]));
      });
    }
    // BFS outward from startId up to budget
    const visited = new Set([startId]);
    const queue = [startId];
    const cap = clamp(budget, 1, n);
    while (queue.length && visited.size < cap) {
      const u = queue.shift();
      const nbs = adj[u].slice().sort((a, b) => {
        const fa = wayDef.nodes[a][3];
        const fb = wayDef.nodes[b][3];
        const pa = preferredFacet >= 0 && fa === preferredFacet ? 0 : 1;
        const pb = preferredFacet >= 0 && fb === preferredFacet ? 0 : 1;
        if (pa !== pb) return pa - pb;
        return a - b;
      });
      for (const v of nbs) {
        if (!visited.has(v)) {
          visited.add(v);
          queue.push(v);
          if (visited.size >= cap) break;
        }
      }
    }
    return Array.from(visited).sort((a, b) => a - b);
  }

  function fromDaoWay(wayId, catalog) {
    const wdef = catalog.waysById.get(wayId);
    if (!wdef) return createDefaultBuild(catalog);
    const b = createDefaultBuild(catalog);
    b.name = `${wdef.name} Theorycraft`;
    b.castId = "";
    b.realm = 2;
    b.stage = 1;
    // Align root elements to Way's elements
    const els = {};
    const vars = {};
    for (const el of (wdef.elements || [])) {
      if (BASE_ELEMENTS.includes(el)) els[el] = 80;
      else if (VARIANT_ELEMENTS.includes(el)) {
        vars[el] = 75;
        const reqs = (catalog.P.rules.elements.variants_requires || {})[el] || [];
        for (const rq of reqs) els[rq] = Math.max(els[rq] || 0, 70);
      }
    }
    if (!Object.keys(els).length) els.kim = 75;
    b.root = { elements: els, variants: vars };
    const stKey = Object.keys(els)[0];
    const stObj = catalog.daoDo.startByKey.get(stKey) || catalog.daoDo.starts[0];
    const resolvedStartKey = stObj ? stObj.key : "kim";
    b.daoDo = allocateDaoDoTargets(resolvedStartKey, [], catalog, {
      budget: getRealmDaoDoBudget(2, catalog),
      realm: 2,
      rootElements: els,
      rootVariants: vars,
      archetype: wayId === "kiem" ? "kiem_tu" : ""
    });
    b.daoDoMasteries = autoPickDaoDoMasteries(b.daoDo.allocated, 2, catalog, {
      rootElements: els,
      rootVariants: vars,
      archetype: wayId === "kiem" ? "kiem_tu" : ""
    });
    b.daoWays = [{ id: wayId, nodes: pickWayNodesByBudget(wdef, 18, ""), facet: "" }];
    b.config.targetKind = "typical";
    b.config.targetRealm = 2;
    // Slot Way's arts if any (prioritizing damaging arts first)
    if (Array.isArray(wdef.arts) && wdef.arts.length) {
      const wayArts = wdef.arts
        .map((a) => (typeof a === "string" ? a : a.id))
        .filter((aid) => catalog.artsById.has(aid));
      wayArts.sort((a, c) => {
        const ca = Number((catalog.artsById.get(a) || {}).c_art || 0);
        const cc = Number((catalog.artsById.get(c) || {}).c_art || 0);
        return (cc > 0 ? 1 : 0) - (ca > 0 ? 1 : 0) || cc - ca;
      });
      b.arts = wayArts.slice(0, 5).map((id) => ({ id, enabled: true }));
      if (b.arts.length) b.primaryArtId = b.arts[0].id;
    }
    return b;
  }

  function encodeBuild(build) {
    const compact = {
      n: build.name,
      c: build.castId || undefined,
      r: build.realm,
      s: build.stage,
      rt: build.root,
      tp: THIEN_PHU_IDS.map((k) => build.thienPhu[k] || 45),
      pk: build.perk || undefined,
      tr: build.traits && build.traits.length ? build.traits : undefined,
      mt: build.mainTech && build.mainTech.id ? [build.mainTech.id, build.mainTech.layer] : undefined,
      st: build.secondTech && build.secondTech.id ? [build.secondTech.id, build.secondTech.layer] : undefined,
      ax: build.auxTechs && build.auxTechs.length ? build.auxTechs.map((a) => [a.id, a.layer]) : undefined,
      gr: build.gear,
      ar: (Array.isArray(build.arts) ? build.arts : [])
        .filter((a) => a && a.id)
        .map((a) => {
          const fk = a.free_slot_kind != null ? String(a.free_slot_kind).trim() : "";
          const en = a.enabled !== false;
          if (fk) return [String(a.id), en ? 1 : 0, fk];
          return en ? String(a.id) : [String(a.id), 0];
        }),
      pa: build.primaryArtId || undefined,
      dg: build.diagram && build.diagram.id ? build.diagram : undefined,
      tl: build.talismans && build.talismans.length ? build.talismans : undefined,
      cp: (build.companions && (build.companions.beast || build.companions.insect)) ? build.companions : undefined,
      dd: build.daoDo,
      ms: build.daoDoMasteries && Object.keys(build.daoDoMasteries).length ? build.daoDoMasteries : undefined,
      dw: build.daoWays,
      stt: build.sideTrees && Object.keys(build.sideTrees).length ? build.sideTrees : undefined,
      cb: build.combatBelt && build.combatBelt.length ? build.combatBelt : undefined,
      cf: build.config
    };
    return "b1." + base64UrlEncode(JSON.stringify(compact));
  }

  function decodeBuild(code, catalog) {
    if (!code || typeof code !== "string") return null;
    const raw = code.startsWith("b1.") ? code.slice(3) : code;
    try {
      const obj = JSON.parse(base64UrlDecode(raw));
      if (!obj || typeof obj !== "object" || Array.isArray(obj)) return null;
      const tp = {};
      if (Array.isArray(obj.tp)) {
        for (let i = 0; i < THIEN_PHU_IDS.length; i++) tp[THIEN_PHU_IDS[i]] = Number(obj.tp[i]) || 45;
      }
      const arts = Array.isArray(obj.ar)
        ? obj.ar
            .map((a) => {
              if (Array.isArray(a)) {
                if (a[0] == null || a[0] === "") return null;
                const entry = { id: String(a[0]), enabled: Boolean(a[1]) };
                const fk = a.length >= 3 && a[2] != null ? String(a[2]).trim() : "";
                if (fk) entry.free_slot_kind = fk;
                return entry;
              }
              if (a && typeof a === "object") {
                if (!a.id) return null;
                const entry = { id: String(a.id), enabled: a.enabled !== false };
                const fk = a.free_slot_kind != null ? String(a.free_slot_kind).trim() : "";
                if (fk) entry.free_slot_kind = fk;
                return entry;
              }
              if (a == null || a === "") return null;
              return { id: String(a), enabled: true };
            })
            .filter(Boolean)
        : [];
      return normalizeBuild(
        {
          name: obj.n || "Imported Build",
          castId: obj.c || "",
          realm: obj.r,
          stage: obj.s,
          root: obj.rt || { elements: { kim: 75 }, variants: {} },
          thienPhu: tp,
          perk: obj.pk || "",
          traits: obj.tr || [],
          mainTech: Array.isArray(obj.mt) ? { id: obj.mt[0], layer: obj.mt[1] } : { id: "", layer: 1 },
          secondTech: Array.isArray(obj.st) ? { id: obj.st[0], layer: obj.st[1] } : { id: "", layer: 1 },
          auxTechs: Array.isArray(obj.ax) ? obj.ax.map((a) => ({ id: a[0], layer: a[1] })) : [],
          gear: obj.gr || [],
          arts,
          primaryArtId: obj.pa || (arts[0] ? arts[0].id : ""),
          diagram: obj.dg || { id: "", level: 1, skill: 1, slotArts: [] },
          talismans: obj.tl || [],
          companions: obj.cp || { beast: null, insect: null },
          daoDo: obj.dd || { startKey: "kim", allocated: [] },
          daoDoMasteries: obj.ms || {},
          daoWays: obj.dw || [],
          sideTrees: obj.stt || {},
          combatBelt: obj.cb || [],
          config: obj.cf || {}
        },
        catalog
      );
    } catch (_) {
      return null;
    }
  }

  /* ========================================================================
   * 4. Core Mathematical Engine (`calculate`)
   * ======================================================================== */
  function evalOffenceM(layersIn, caps, l1Soft, l1Floor) {
    const x1 = Math.max(l1Floor, layersIn[0] || 0);
    const x1e = x1 <= l1Soft[0] ? x1 : l1Soft[0] + l1Soft[1] * (x1 - l1Soft[0]);
    const eff = [
      Math.min(x1e, caps[0]),
      Math.min(Math.max(0, layersIn[1] || 0), caps[1]),
      Math.min(Math.max(0, layersIn[2] || 0), caps[2]),
      Math.min(Math.max(0, layersIn[3] || 0), caps[3]),
      Math.min(Math.max(0, layersIn[4] || 0), caps[4])
    ];
    let m = 1.0;
    const factors = [];
    for (let i = 0; i < 5; i++) {
      const f = 1.0 + eff[i] / 100.0;
      factors.push(f);
      m *= f;
    }
    return { M: m, eff, factors, x1SoftApplied: x1 > l1Soft[0] };
  }

  function evalDefenceLayers(yIn, caps) {
    let m = 1.0;
    for (let i = 0; i < 4; i++) {
      m *= 1.0 + Math.min(Math.max(0, yIn[i] || 0), caps[i]) / 100.0;
    }
    return m;
  }

  function matchesContext(filt, ctx, elemType) {
    if (!filt) return true;
    const extraEls = Array.isArray(ctx.extra_elements) ? ctx.extra_elements : [];
    if (filt.element) {
      if (ctx.element !== filt.element && !extraEls.includes(filt.element)) return false;
    }
    if (filt.dtype) {
      const got = ctx.dtype;
      const mapped = got === "elem" ? elemType[ctx.element] : got;
      let okDt = (got === filt.dtype || mapped === filt.dtype);
      if (!okDt && got === "elem" && extraEls.length) {
        for (const eel of extraEls) {
          if (elemType[eel] === filt.dtype) { okDt = true; break; }
        }
      }
      if (!okDt) return false;
    }
    if (filt.kind && ctx.kind !== filt.kind) return false;
    if (filt.art_id && ctx.art_id !== filt.art_id) return false;
    if (filt.group && ctx.group !== filt.group) return false;
    if (Array.isArray(filt.tags) && filt.tags.length) {
      const has = new Set(ctx.tags || []);
      let ok = false;
      for (const tg of filt.tags) {
        if (has.has(tg) || (tg === "art" && ctx.kind === "art")) {
          ok = true;
          break;
        }
      }
      if (!ok) return false;
    }
    if (Array.isArray(filt.not_tags) && filt.not_tags.length) {
      const has = new Set(ctx.tags || []);
      for (const tg of filt.not_tags) {
        if (has.has(tg) || (tg === "art" && ctx.kind === "art")) return false;
      }
    }
    return true;
  }

  function calculate(rawBuild, catalog) {
    const build = normalizeBuild(rawBuild, catalog);
    const P = catalog.P;
    const ENG = P.engine;
    const K = ENG.K;
    const LC = ENG.lib_constants;
    const FD = LC.file_defaults;
    const CM = ENG.CHARACTER_MODS;
    const RULES = P.rules;
    const realmIdx = build.realm;
    const stageIdx = build.stage;
    const realmObj = RULES.realms[realmIdx];
    const stageMult = Math.pow(1.0 + RULES.stage_power_step, stageIdx);
    const typicalBuild = ENG.typical[realmIdx];
    const scopeEl = CM.scope_element || {};
    const scopeDt = CM.scope_dtype || {};
    const passiveMap = CM.passive || {};
    const staticSet = new Set(CM.static || []);
    const outOfFightSet = new Set(CM.out_of_fight || []);
    const elemType = ENG.ELEM_TYPE || {};

    // --- 1. Modifier Ledger (Plain & Scoped with full source tracking) ---
    const plainMods = Object.create(null); // stat -> [{source, value, kind}]
    const scopedMods = []; // [{source, stat, value, kind, scope}]
    const activeEffects = []; // [{name, source, rule, conditional, notRun, applied}]
    const seenEffectNames = new Set();

    function addMod(source, stat, value, kind, scope) {
      if (!stat || !Number.isFinite(value) || Math.abs(value) < 1e-9) return;
      const sc = Array.isArray(scope) ? scope.filter(Boolean) : [];
      if (sc.length > 0) {
        scopedMods.push({ source, stat, value, kind: kind || "", scope: sc });
        return;
      }
      if (!plainMods[stat]) plainMods[stat] = [];
      plainMods[stat].push({ source, value, kind: kind || "" });
    }

    function total(stat) {
      const arr = plainMods[stat];
      if (!arr) return 0.0;
      let sum = 0.0;
      for (let i = 0; i < arr.length; i++) sum += arr[i].value;
      return sum;
    }

    function totalExceptKind(stat, excludeKind) {
      const arr = plainMods[stat];
      if (!arr) return 0.0;
      let sum = 0.0;
      for (let i = 0; i < arr.length; i++) {
        if (arr[i].kind !== excludeKind) sum += arr[i].value;
      }
      return sum;
    }

    function multStat(stat) {
      return Math.max(0.0, 1.0 + total(stat) / 100.0);
    }

    function registerEffect(rawName, source, fallbackRule, origin) {
      const short = shortEffectName(rawName);
      if (!short || seenEffectNames.has(short)) return;
      seenEffectNames.add(short);
      const fxDef = (P.effects && P.effects[short]) || null;
      activeEffects.push({
        name: rawName,
        short,
        source,
        origin: origin || "",
        rule: (fxDef && fxDef.rule) || fallbackRule || "",
        conditional: Boolean(fxDef && fxDef.conditional),
        notRun: Boolean(fxDef && fxDef.not_run),
        def: fxDef
      });
    }

    // --- 2. Spiritual Root & Birth Perk Purity ---
    const birthPurityAll = (() => {
      if (!build.perk) return 0;
      const pk = (RULES.perks || []).find((x) => x.id === build.perk);
      return (pk && pk.birth && pk.birth.purity_all) ? Number(pk.birth.purity_all) : 0;
    })();

    const rootElements = {};
    for (const [el, val] of Object.entries(build.root.elements || {})) {
      if (Number(val) > 0) rootElements[el] = clamp(Number(val) + birthPurityAll, 1, 100);
    }
    const rootVariants = {};
    for (const [vl, val] of Object.entries(build.root.variants || {})) {
      if (Number(val) > 0) rootVariants[vl] = clamp(Number(val) + birthPurityAll, 1, 100);
    }

    // Generating pairs (+3% cultivation_speed_pct each)
    const cycle = RULES.elements.cycle || [];
    const pairBonus = RULES.linh_can.pair_bonus_pct || 3.0;
    const generatingPairs = [];
    for (let i = 0; i < cycle.length; i++) {
      const a = cycle[i];
      const b = cycle[(i + 1) % cycle.length];
      if (rootElements[a] > 0 && rootElements[b] > 0) {
        generatingPairs.push([a, b]);
        addMod(`Root Pair (${a}→${b})`, "cultivation_speed_pct", pairBonus, "root");
      }
    }

    // Variant root innate effects
    const varEffects = RULES.elements.variant_effects || {};
    for (const [vid, pur] of Object.entries(rootVariants)) {
      for (const ln of (varEffects[vid] || [])) {
        addMod(`Variant Root: ${vid}`, ln.stat, ln.per_purity * pur, "root");
      }
    }

    // --- 3. Đạo Đồ Tree Nodes, Road Purity, Keystones & Capabilities ---
    const roadPurity = {};
    const ddAllocSet = new Set(build.daoDo.allocated || []);
    const ddNodes = catalog.daoDo.nodes;
    const ddStats = catalog.daoDo.stats;
    const ddScopes = catalog.daoDo.scopes;
    const ddAreas = catalog.daoDo.areas;
    const ddGrants = catalog.daoDo.grants;
    const ddEffects = catalog.daoDo.effects;
    const ddRules = catalog.daoDo.rules;
    const ddMeta = catalog.daoDo.meta;
    const activeCapabilities = new Set();
    const activeKeystones = [];

    // First pass: road purity
    for (const idx of ddAllocSet) {
      const nd = ddNodes[idx];
      if (!nd) continue;
      if (nd[3] === catalog.daoDo.kindRoad) {
        const g = ddGrants[nd[9]];
        if (g) {
          const rp = ddRules.road_purity || 0.5;
          for (const [ek, sh] of Object.entries(g)) {
            roadPurity[ek] = (roadPurity[ek] || 0) + rp * sh;
          }
        }
      }
    }

    function effectivePurity(el) {
      return (rootElements[el] || 0) + (rootVariants[el] || 0) + (roadPurity[el] || 0);
    }

    function ownsRoot(el) {
      return (rootElements[el] || 0) > 0 || (rootVariants[el] || 0) > 0;
    }

    // Chaos gate: avg purity across owned base elements > 30 (and all 5 owned or hon_don)
    const ownedBaseKeys = Object.keys(rootElements).filter((k) => rootElements[k] > 0);
    const chaosGateOpen = rootVariants.hon_don > 0 || (ownedBaseKeys.length >= 5 && ownedBaseKeys.reduce((a, k) => a + effectivePurity(k), 0) / 5 > 30);

    function treeNodeScale(areaIdx) {
      const areaName = String(ddAreas[areaIdx] || "exact");
      if (!areaName || areaName === "exact" || areaName === "center" || areaName === "neutral") return 1.0;
      if (areaName === "chaos" || areaName === "hon_don") return chaosGateOpen ? 1.0 : 0.25;
      const efCfg = RULES.elements.element_effects || {};
      const baseScale = efCfg.tree_scale_base != null ? efCfg.tree_scale_base : 0.5;
      const absScale = efCfg.absent_element_tree_scale != null ? efCfg.absent_element_tree_scale : 0.25;
      if (areaName.startsWith("el:")) {
        const el = areaName.slice(3);
        if (!ownsRoot(el) && !(roadPurity[el] > 0)) return absScale;
        return baseScale + (1.0 - baseScale) * Math.min(1.0, effectivePurity(el) / 100.0);
      }
      if (areaName.startsWith("border:")) {
        const parts = areaName.slice(7).split(":");
        const scales = parts.map((el) =>
          (ownsRoot(el) || roadPurity[el] > 0)
            ? baseScale + (1.0 - baseScale) * Math.min(1.0, effectivePurity(el) / 100.0)
            : absScale
        );
        return Math.max(...scales);
      }
      if (areaName.startsWith("var:")) {
        const vl = areaName.slice(4);
        if (ownsRoot(vl) || roadPurity[vl] > 0) {
          return baseScale + (1.0 - baseScale) * Math.min(1.0, effectivePurity(vl) / 100.0);
        }
        const parents = (RULES.linh_can.variant_parents || {})[vl] || [];
        if (parents.length && parents.every((p) => ownsRoot(p))) {
          const avgP = parents.reduce((acc, p) => acc + effectivePurity(p), 0) / parents.length;
          return baseScale + (1.0 - baseScale) * Math.min(1.0, avgP / 100.0) * 0.8;
        }
        return absScale;
      }
      return 1.0;
    }

    // Second pass: Đạo Đồ stat mods, Keystones & Capabilities
    for (const idx of ddAllocSet) {
      const nd = ddNodes[idx];
      if (!nd) continue;
      const nid = nd[0];
      const kind = nd[3];
      const areaIdx = nd[4];
      const scale = treeNodeScale(areaIdx);
      const mInfo = ddMeta[String(idx)] || {};
      const nodeLabel = mInfo.n || `Đạo Đồ #${nid}`;

      if (kind === catalog.daoDo.kindCap) {
        const cap = catalog.daoDo.capByNid.get(nid);
        if (cap) activeCapabilities.add(cap.id);
      }
      if (kind === catalog.daoDo.kindKs) {
        activeKeystones.push({ idx, nid, name: nodeLabel, effectIdx: mInfo.e });
      }

      const payload = nd[9];
      if (Array.isArray(payload)) {
        for (const mod of payload) {
          const stInfo = ddStats[mod[0]];
          if (!stInfo) continue;
          const stKey = stInfo[0];
          const val = Number(mod[1]) * scale;
          const sc = (mod[2] || [])
            .map((si) => {
              const sv = ddScopes[si];
              return Array.isArray(sv) ? String(sv[0]) : (sv != null ? String(sv) : "");
            })
            .filter(Boolean);
          addMod(`Đạo Đồ: ${nodeLabel}`, stKey, val, "tree", sc);
        }
      }
      if (typeof mInfo.e === "number" && ddEffects[mInfo.e]) {
        const efObj = ddEffects[mInfo.e];
        const efKey = efObj.k || efObj.en || nodeLabel;
        registerEffect(efKey, kind === catalog.daoDo.kindKs ? "Đạo Đồ Keystone" : "Đạo Đồ Crown", efObj.rule || "", "tree");
      }
    }

    // Pass 2b: Đạo Đồ Cluster Masteries (exact DaoDoMastery parity: direct mods + effect + cluster_amp_pct)
    const mastCatalog = catalog.daoDo.masteries || { budgetByRealm: [0, 1, 2, 4, 8], groups: [], clusters: [], clusterById: new Map() };
    const unlockedClusters = getUnlockedClusters(ddAllocSet, catalog);
    const unlockedClusterSet = new Set(unlockedClusters.map((c) => c.id));
    const masteryBudget = getMasteryBudget(realmIdx, Boolean(build.config && build.config.freeformMasteries), catalog);
    const activeMasteries = [];
    const seenMasteryOptIds = new Set();
    const rawMasteryEntries = Object.entries(build.daoDoMasteries || {}).sort((a, b) => Number(a[0]) - Number(b[0]));

    for (const [rawCid, rawOptIdx] of rawMasteryEntries) {
      if (activeMasteries.length >= masteryBudget) break;
      const cid = parseInt(rawCid, 10);
      const optIdx = parseInt(rawOptIdx, 10);
      if (!Number.isInteger(cid) || !unlockedClusterSet.has(cid)) continue;
      const cl = mastCatalog.clusterById.get(cid);
      if (!cl || !cl.group || !Array.isArray(cl.group.options)) continue;
      if (!Number.isInteger(optIdx) || optIdx < 0 || optIdx >= cl.group.options.length) continue;
      const opt = cl.group.options[optIdx];
      if (!opt || seenMasteryOptIds.has(opt.id)) continue;
      seenMasteryOptIds.add(opt.id);

      const mSrc = `Đạo Đồ Mastery: ${opt.en || opt.id}`;
      for (const mod of (opt.mods || [])) {
        const stInfo = ddStats[mod[0]];
        if (!stInfo) continue;
        const stKey = stInfo[0];
        const val = Number(mod[1]);
        const sc = (mod[2] || [])
          .map((si) => {
            const sv = ddScopes[si];
            return Array.isArray(sv) ? String(sv[0]) : (sv != null ? String(sv) : "");
          })
          .filter(Boolean);
        addMod(mSrc, stKey, val, "tree", sc);
      }

      if (opt.effect) {
        registerEffect(opt.effect, "Đạo Đồ Mastery", opt.desc_en || "", "mastery");
      }

      const ampPct = Number(opt.amp || opt.cluster_amp_pct || 0);
      if (ampPct !== 0) {
        const ampFactor = ampPct / 100.0;
        for (const ni of cl.nodeIdxs) {
          if (!ddAllocSet.has(ni)) continue;
          const nd = ddNodes[ni];
          if (!nd) continue;
          const payload = nd[9];
          if (!Array.isArray(payload)) continue;
          const scale = treeNodeScale(nd[4]);
          for (const mod of payload) {
            const stInfo = ddStats[mod[0]];
            if (!stInfo) continue;
            const stKey = stInfo[0];
            const val = Number(mod[1]) * scale * ampFactor;
            const sc = (mod[2] || [])
              .map((si) => {
                const sv = ddScopes[si];
                return Array.isArray(sv) ? String(sv[0]) : (sv != null ? String(sv) : "");
              })
              .filter(Boolean);
            addMod(mSrc, stKey, val, "tree", sc);
          }
        }
      }

      activeMasteries.push({
        cid,
        optIdx,
        groupId: cl.group.id,
        optId: opt.id,
        amp: ampPct,
        opt,
        cl
      });
    }

    // Capabilities stat lines (StatSheet._add_capability_mods)
    if (activeCapabilities.has(2)) {
      addMod("Capability #2: Thần Thức Phân Hóa", "than_thuc_pct", 20.0, "cap");
    }
    if (activeCapabilities.has(13)) {
      addMod("Capability #13: Phù Lục Bất Tận", "talisman_keep_pct", 30.0, "cap");
    }
    if (activeCapabilities.has(17)) {
      addMod("Capability #17: Thú Hồn Hợp Thể", "bonus_slots", -1.0, "cap");
    }

    // --- 4. Đạo Ways (301 Live Ways) ---
    // dao.data.js node tuple: [x, y, kind("S"|"R"|"s"|"N"|"K"), facetIdx, modPaletteIdx, name?, effectIdx?, tierCode?, closing?, arts?]
    const daoEffects = (catalog.D && catalog.D.effects) || {};
    for (const wEntry of (build.daoWays || []).slice(0, 4)) {
      const wdef = catalog.waysById.get(wEntry.id);
      if (!wdef || !Array.isArray(wdef.nodes)) continue;
      const palette = Array.isArray(wdef.modPalette) ? wdef.modPalette : [];
      for (const nIdx of (wEntry.nodes || [])) {
        const nd = wdef.nodes[nIdx];
        if (!nd) continue;
        const nodeName = nd[5] || `${wdef.name} #${nIdx}`;
        const palIdx = nd[4];
        if (typeof palIdx === "number" && palIdx >= 0 && Array.isArray(palette[palIdx])) {
          for (const mod of palette[palIdx]) {
            const stKey = String(mod[0] || "");
            const val = Number(mod[1]);
            const sc = Array.isArray(mod[2]) ? mod[2].map(String) : [];
            if (stKey) addMod(`Đạo Way (${wdef.name}): ${nodeName}`, stKey, val, "way", sc);
          }
        }
        const efIdx = nd[6];
        if (typeof efIdx === "number" && efIdx >= 0) {
          const efTuple = daoEffects[String(efIdx)] || daoEffects[efIdx];
          if (Array.isArray(efTuple)) {
            const efShort = String(efTuple[0] || nodeName);
            const efRule = efTuple[2] || "";
            registerEffect(efShort, `Đạo Way: ${wdef.name}`, efRule, "way");
          }
        }
      }
    }

    // --- 4b. Đạo Đồ Side-Trees (Technique & Item Mini-Trees) ---
    const sideTreeDetails = [];
    let sideTreePointsSpent = 0;
    if (build.sideTrees && catalog.sideTrees && catalog.sideTrees.templatesById) {
      for (const [tKey, stEntry] of Object.entries(build.sideTrees)) {
        if (!stEntry || typeof stEntry !== "object") continue;
        let tmpl = stEntry.templateId ? catalog.sideTrees.templatesById.get(stEntry.templateId) : null;
        if (!tmpl && tKey.startsWith("tech:")) {
          tmpl = resolveSideTreeTemplate("tech", tKey.slice(5), catalog);
        } else if (!tmpl && tKey.startsWith("item:")) {
          tmpl = resolveSideTreeTemplate("item", tKey.slice(5), catalog);
        } else if (!tmpl && tKey.startsWith("template:")) {
          tmpl = resolveSideTreeTemplate("template", tKey.slice(9), catalog);
        } else if (!tmpl) {
          tmpl = catalog.sideTrees.templatesById.get(tKey) || null;
        }
        if (!tmpl) continue;
        let treeSpent = 0;
        const activeNodes = [];
        for (const [nid, rawRk] of Object.entries(stEntry.ranks || {})) {
          const nd = tmpl.nodesById.get(nid);
          if (!nd) continue;
          const rk = clamp(Math.round(Number(rawRk) || 0), 0, Number(nd.max_rank || 1));
          if (rk <= 0) continue;
          treeSpent += rk;
          activeNodes.push({ id: nid, name: nd.name || nid, rank: rk, maxRank: Number(nd.max_rank || 1) });
          for (const mod of (nd.mods || [])) {
            const stKey = String(mod.stat || "");
            const val = Number(mod.value || 0) * rk;
            const sc = Array.isArray(mod.scope) ? mod.scope.map(String) : [];
            if (stKey && Math.abs(val) > 1e-12) {
              addMod(`Side-Tree (${tmpl.id}): ${nd.name || nid}`, stKey, val, "side_tree", sc);
            }
          }
        }
        if (treeSpent > 0) {
          sideTreePointsSpent += treeSpent;
          sideTreeDetails.push({ key: tKey, templateId: tmpl.id, title: tmpl.title || tmpl.id, kind: tmpl.kind || "", spent: treeSpent, nodes: activeNodes });
        }
      }
    }

    // --- 5. Destiny Perk & Traits ---
    if (build.perk) {
      const pk = (RULES.perks || []).find((x) => x.id === build.perk);
      if (pk) {
        for (const ef of (pk.effects || [])) {
          addMod(`Perk: ${pk.name}`, ef.stat, Number(ef.value), "perk");
        }
      }
    }

    const traitRowsMap = P.trait_rows || {};
    for (const tr of (build.traits || [])) {
      const tid = typeof tr === "string" ? tr : tr.id;
      const tier = typeof tr === "object" && tr.tier ? Number(tr.tier) : 1;
      const trMeta = catalog.traitsById.get(tid);
      const tLabel = trMeta ? (typeof trMeta.name === "string" ? trMeta.name : (trMeta.name.en || tid)) : tid;
      const rowDef = traitRowsMap[tid];
      if (!rowDef) continue;
      if (Array.isArray(rowDef.tiers)) {
        const td = rowDef.tiers[clamp(tier - 1, 0, rowDef.tiers.length - 1)];
        if (td) {
          for (const [sk, sv] of Object.entries(td.talent || {})) {
            addMod(`Trait: ${tLabel} T${tier}`, sk, Number(sv), "trait");
          }
          for (const r of (td.rows || [])) {
            addMod(`Trait: ${tLabel} T${tier}`, r.stat, Number(r.value), "trait", r.scope);
          }
        }
      } else if (Array.isArray(rowDef.rows)) {
        for (const r of rowDef.rows) {
          addMod(`Trait: ${tLabel}`, r.stat, Number(r.value), "trait", r.scope);
        }
      }
    }

    // --- 6. Effective Thiên Phú (before Công Pháp, matching StatSheet build order) ---
    const tMin = RULES.derived.effective_talent_min || 1;
    const tMax = RULES.derived.effective_talent_max || 150;
    const effTalent = {};
    for (const tid of THIEN_PHU_IDS) {
      effTalent[tid] = clamp((Number(build.thienPhu[tid]) || 45) + total(tid), tMin, tMax);
    }

    // --- 7. Công Pháp Bonuses, Passives, Harmony & Tech Power ---
    const cpCfg = RULES.cong_phap;
    const compStrength = 1.0 + (effTalent.ngo_tinh - cpCfg.strength_comp_mean) / cpCfg.strength_comp_divisor;
    const bodyCompStrength = 1.0 + (compStrength - 1.0) * cpCfg.strength_comp_body_share;

    function cpUsable(def) {
      const names = def.elements || [];
      if (!names.length) return true;
      return names.some((id) => ownsRoot(id));
    }

    function cpAvgPurity(def) {
      const names = def.elements || [];
      if (!names.length) {
        if (def.tech_kind === "body") return 0.0;
        let best = 0;
        for (const el of BASE_ELEMENTS) best = Math.max(best, effectivePurity(el));
        return best;
      }
      const owned = names.filter((id) => ownsRoot(id));
      if (!owned.length) return 0.0;
      return owned.reduce((acc, id) => acc + effectivePurity(id), 0) / owned.length;
    }

    function cpHarmony(artNames, mainNames) {
      if (!artNames.length || !mainNames.length) return cpCfg.harmony.neutral;
      let worst = Infinity;
      const expandEl = (id) => (BASE_ELEMENTS.includes(id) ? [id] : ((RULES.elements.variants_requires || {})[id] || []));
      for (const aId of artNames) {
        for (const mId of mainNames) {
          for (const a of expandEl(aId)) {
            for (const m of expandEl(mId)) {
              const ia = cycle.indexOf(a);
              const im = cycle.indexOf(m);
              if (ia < 0 || im < 0) continue;
              const d = ((ia - im) % cycle.length + cycle.length) % cycle.length;
              let h = cpCfg.harmony.neutral;
              if (d === 1) h = cpCfg.harmony.main_generates;
              else if (d === 2 || d === 3) h = cpCfg.harmony.overcoming;
              worst = Math.min(worst, h);
            }
          }
        }
      }
      return worst === Infinity ? cpCfg.harmony.neutral : worst;
    }

    let techPower = cpCfg.no_tech_power;
    const mainDef = build.mainTech && build.mainTech.id ? catalog.cpById.get(build.mainTech.id) : null;
    const mainUsable = Boolean(mainDef && cpUsable(mainDef));
    const mainNames = mainUsable ? (mainDef.elements || []) : [];

    if (mainUsable) {
      const tTier = cpCfg.tiers[clamp(mainDef.tier || 0, 0, cpCfg.tiers.length - 1)];
      const depth = Math.max(0, Math.min(1, ((build.mainTech.layer || 1) - 1) / Math.max(1, (mainDef.layers || 1) - 1)));
      const pRaw = (tTier ? tTier.power_mult : 1.0) * (cpCfg.power_layer_floor + (1.0 - cpCfg.power_layer_floor) * depth) * compStrength;
      techPower = Math.max(cpCfg.no_tech_power, pRaw);
    }

    const techDetails = [];
    const slottedTechList = [];
    if (mainDef) slottedTechList.push({ slot: "main", def: mainDef, layer: build.mainTech.layer || 1 });
    if (build.secondTech && build.secondTech.id && catalog.cpById.has(build.secondTech.id) && mainUsable) {
      slottedTechList.push({ slot: "second", def: catalog.cpById.get(build.secondTech.id), layer: build.secondTech.layer || 1 });
    }
    for (const ax of (build.auxTechs || [])) {
      if (ax.id && catalog.cpById.has(ax.id)) {
        slottedTechList.push({ slot: "aux", def: catalog.cpById.get(ax.id), layer: ax.layer || 1 });
      }
    }

    for (const te of slottedTechList) {
      const def = te.def;
      const usable = cpUsable(def);
      const tName = typeof def.name === "string" ? def.name : (def.name.en || def.id);
      const isBody = def.tech_kind === "body";
      const depth = clamp(((te.layer || 1) - 1) / Math.max(1, (def.layers || 1) - 1), 0, 1);
      const bFac = cpCfg.bonus_layer_floor + (1.0 - cpCfg.bonus_layer_floor) * depth;
      const fFac = isBody
        ? Math.min(cpCfg.body_factor_cap, 0.5 + effTalent.can_cot / 100.0)
        : (0.5 + cpAvgPurity(def) / 100.0);
      const hFac = def.tech_kind === "secret" ? cpHarmony(def.elements || [], mainNames) : 1.0;
      const cStr = isBody ? bodyCompStrength : compStrength;
      const scale = bFac * fFac * hFac * cStr;

      techDetails.push({
        id: def.id,
        slot: te.slot,
        name: tName,
        usable,
        layer: te.layer,
        maxLayers: def.layers,
        harmony: hFac,
        scale
      });

      if (!usable) continue;

      for (const bon of (def.bonuses || [])) {
        addMod(`Công Pháp: ${tName}`, bon.stat, Number(bon.value) * scale, "tech");
      }
      for (const pas of (def.passives || [])) {
        addMod(`Công Pháp Passive: ${tName}`, pas.key || pas.stat, Number(pas.value), "tech", pas.scope);
      }
      for (const ef of (def.tech_effects || [])) {
        const uLyr = typeof ef === "object" ? (ef.unlock_layer || 1) : 1;
        if (te.layer >= uLyr) {
          const eName = typeof ef === "string" ? ef : (ef.name || "");
          registerEffect(eName, `Công Pháp: ${tName}`, (typeof ef === "object" && ef.rule) || "", "tech");
        }
      }
    }

    // Recompute effective Thiên Phú after Công Pháp bonuses
    for (const tid of THIEN_PHU_IDS) {
      effTalent[tid] = clamp((Number(build.thienPhu[tid]) || 45) + total(tid), tMin, tMax);
    }

    // Apply static lines of held tree/way/tech effects BEFORE EquipSlots (matches StatSheet Phase 1-6)
    for (const ef of activeEffects) {
      if (!ef.def || ef.notRun) continue;
      for (const ln of (ef.def.lines || [])) {
        addMod(`Effect: ${ef.short}`, ln.key, Number(ln.value), "effect", ln.scope);
      }
    }

    // --- 8. Equipment Slots (`EquipSlots`), Controlled Artifacts & Item Sets ---
    const eqCfg = RULES.artifacts.equip;
    const baseSlots = Object.assign({}, eqCfg.base_slots); // weapon:1, armour:1, ring:2, necklace:1
    const slotRoles = eqCfg.slot_roles;
    const freeSlots = Object.assign({}, baseSlots);
    const slotNames = Object.keys(baseSlots);

    function resolveGearRecord(g, idx) {
      if (g.kind === "named") {
        const nd = catalog.namedById.get(g.id);
        if (!nd) return null;
        const bdef = catalog.basesById.get(nd.base) || {};
        const gradeObj = RULES.artifacts.grades[clamp(nd.grade || 0, 0, RULES.artifacts.grades.length - 1)];
        const tierIdx = g.tier != null ? clamp(g.tier, 0, 4) : realmIdx;
        const tierObj = RULES.artifacts.tiers[tierIdx];
        const scale = (gradeObj ? gradeObj.power_mult : 1.0) * (tierObj ? tierObj.power_scale : 1.0);
        const nameEn = typeof nd.name === "string" ? nd.name : (nd.name.en || nd.id);
        return {
          idx,
          kind: "named",
          id: nd.id,
          named: nd.id,
          name: nameEn,
          base: nd.base,
          roles: nd.role ? [nd.role] : (bdef.roles || []),
          grade: nd.grade || 0,
          tier: tierIdx,
          element: nd.element || "",
          baseAttack: (bdef.attack || 0) * scale,
          baseDefense: (bdef.defense || 0) * scale,
          modifiers: nd.modifiers || [],
          affixes: [],
          effects: nd.effects || [],
          combatWards: nd.combatWards || [],
          combatReserves: nd.combatReserves || [],
          pinSlot: g.slot || ""
        };
      }
      const bdef = catalog.basesById.get(g.base) || {};
      const gradeObj = RULES.artifacts.grades[clamp(g.grade || 0, 0, RULES.artifacts.grades.length - 1)];
      const tierIdx = g.tier != null ? clamp(g.tier, 0, 4) : realmIdx;
      const tierObj = RULES.artifacts.tiers[tierIdx];
      const scale = (gradeObj ? gradeObj.power_mult : 1.0) * (tierObj ? tierObj.power_scale : 1.0);
      const commonWard = P.base_wards && P.base_wards[g.base] ? [{ name: bdef.name || g.base, fields: P.base_wards[g.base] }] : [];
      return {
        idx,
        kind: "custom",
        id: g.id || `custom_${idx}`,
        named: "",
        name: g.name || bdef.name || g.base,
        base: g.base || "",
        roles: bdef.roles || [],
        grade: g.grade || 0,
        tier: tierIdx,
        element: g.element || "",
        baseAttack: (bdef.attack || 0) * scale,
        baseDefense: (bdef.defense || 0) * scale,
        modifiers: [],
        affixes: g.affixes || [],
        effects: [],
        combatWards: commonWard,
        combatReserves: [],
        pinSlot: g.slot || ""
      };
    }

    function pieceFitsSlot(rec, slotName) {
      if (slotName === "extra") return true;
      const allowed = slotRoles[slotName] || [];
      return (rec.roles || []).some((r) => allowed.includes(r));
    }

    const gearRecords = (build.gear || []).map((g, i) => resolveGearRecord(g, i)).filter(Boolean);
    const assignedSlot = new Map();

    // Pinned base slots first
    for (const rec of gearRecords) {
      if (rec.pinSlot && rec.pinSlot !== "extra" && (freeSlots[rec.pinSlot] || 0) > 0 && pieceFitsSlot(rec, rec.pinSlot)) {
        assignedSlot.set(rec.idx, rec.pinSlot);
        freeSlots[rec.pinSlot]--;
      }
    }
    // Unpinned fill fitting base slot first, else extra
    for (const rec of gearRecords) {
      if (assignedSlot.has(rec.idx)) continue;
      let placed = "extra";
      if (rec.pinSlot !== "extra") {
        for (const sn of slotNames) {
          if ((freeSlots[sn] || 0) > 0 && pieceFitsSlot(rec, sn)) {
            placed = sn;
            freeSlots[sn]--;
            break;
          }
        }
      }
      assignedSlot.set(rec.idx, placed);
    }

    // Extra slot limit from Thần Thức + base-slot bonuses (EquipSlots.extra_limit)
    let baseSlotArtSlots = 0;
    let baseSlotThanThucPct = 0;
    for (const rec of gearRecords) {
      if (assignedSlot.get(rec.idx) === "extra") continue;
      for (const m of rec.modifiers) {
        if ((m.key || m.stat) === "artifact_slots" && !(m.scope && m.scope.length)) baseSlotArtSlots += Number(m.value);
        if ((m.key || m.stat) === "than_thuc_pct" && !(m.scope && m.scope.length)) baseSlotThanThucPct += Number(m.value);
      }
      for (const a of rec.affixes) {
        if (a.stat === "artifact_slots" && !(a.scope && a.scope.length)) baseSlotArtSlots += Number(a.value);
        if (a.stat === "than_thuc_pct" && !(a.scope && a.scope.length)) baseSlotThanThucPct += Number(a.value);
      }
    }

    const perPtTT = RULES.derived.than_thuc_per_than_hon || 1.0;
    const senseRef = eqCfg.sense_ref_talent * perPtTT * realmObj.than_thuc_mult;
    const senseStep = eqCfg.artifact_slot_sense_step * senseRef;
    const dsBase = effTalent.than_hon * perPtTT * realmObj.than_thuc_mult * stageMult;
    const slotTTPct = totalExceptKind("than_thuc_pct", "item") + baseSlotThanThucPct;
    const slotThanThuc = dsBase * Math.max(0.0, 1.0 + slotTTPct / 100.0);

    let extraLimit = (eqCfg.extra_slots_by_realm[realmIdx] || 2) + Math.floor(total("artifact_slots")) + baseSlotArtSlots;
    if (senseStep > 0) extraLimit += Math.floor(slotThanThuc / senseStep + 1e-9);
    if (activeCapabilities.has(2)) extraLimit += 1;
    if (activeCapabilities.has(3)) extraLimit += 1;
    extraLimit = Math.max(0, extraLimit);

    const singleArtifact = total("single_artifact") > 0;
    const usedGear = [];
    const overflowGear = [];
    let extraUsed = 0;

    for (const rec of gearRecords) {
      const sl = assignedSlot.get(rec.idx) || "extra";
      if (sl !== "extra") {
        usedGear.push(Object.assign({}, rec, { assignedSlot: sl, active: true }));
      } else {
        const capExtra = singleArtifact ? Math.min(extraLimit, 1) : extraLimit;
        if (extraUsed < capExtra) {
          extraUsed++;
          usedGear.push(Object.assign({}, rec, { assignedSlot: "extra", active: true }));
        } else {
          overflowGear.push(Object.assign({}, rec, { assignedSlot: "overflow", active: false }));
        }
      }
    }

    // Compute artifact effective attack & defense (`CombatPower.artifact_numbers`)
    const elMatchPct = RULES.artifacts.element_match_bonus_pct || 15.0;
    const singleMult = eqCfg.single_artifact_keystone_mult || 2.5;
    const artPowerBaseMult = 1.0 + total("artifact_power_pct") / 100.0;
    const baseCounts = {};
    for (const rec of usedGear) {
      if (rec.base) baseCounts[rec.base] = (baseCounts[rec.base] || 0) + 1;
    }

    let totalArtAtk = 0;
    let totalWardGearDef = 0;
    let totalBodyGearDef = 0;
    const extraWards = [];
    let totalReserved = 0;
    const wornNamedSet = new Set();

    for (const rec of usedGear) {
      if (rec.named) wornNamedSet.add(rec.named);
      let localAtkPct = 0;
      let localDefPct = 0;
      let localElAff = 0;
      const allLines = [
        ...rec.modifiers.map((m) => ({ stat: m.key || m.stat, value: Number(m.value), scope: m.scope || [] })),
        ...rec.affixes.map((a) => ({ stat: a.stat || a.key, value: Number(a.value), scope: a.scope || [] }))
      ];
      for (const ln of allLines) {
        if (!ln.scope.length && ARTIFACT_LOCAL_STATS.has(ln.stat)) {
          if (ln.stat === "artifact_attack_pct") localAtkPct += ln.value;
          else if (ln.stat === "artifact_defense_pct") localDefPct += ln.value;
          else if (ln.stat === "element_affinity_pct") localElAff += ln.value;
        } else {
          addMod(`Item: ${rec.name}`, ln.stat, ln.value, "item", ln.scope);
        }
      }

      let mult = artPowerBaseMult;
      if (rec.element && ownsRoot(rec.element)) {
        mult += (elMatchPct + localElAff) / 100.0;
      }
      if (singleArtifact && rec.assignedSlot === "extra") {
        mult *= singleMult;
      }
      if (activeCapabilities.has(1) && rec.base && (baseCounts[rec.base] || 0) >= 2) {
        mult += 15.0 / 100.0;
      }
      rec.effectiveAttack = rec.baseAttack * (1.0 + localAtkPct / 100.0) * mult;
      rec.effectiveDefense = rec.baseDefense * (1.0 + localDefPct / 100.0) * mult;
      totalArtAtk += rec.effectiveAttack;

      const isBodyGear = (rec.roles || []).includes("body_gear");
      if (isBodyGear) totalBodyGearDef += rec.effectiveDefense;
      else totalWardGearDef += rec.effectiveDefense;

      for (const w of (rec.combatWards || [])) {
        extraWards.push({ source: rec.name, ownSlot: isBodyGear, name: w.name, fields: w.fields });
      }
      for (const ra of (rec.combatReserves || [])) {
        totalReserved += Number(ra.reserve || 0);
        for (const gr of (ra.grants || [])) {
          addMod(`Reserve (${rec.name})`, gr.key || gr.stat, Number(gr.value), "item", gr.scope);
        }
      }
      for (const ef of (rec.effects || [])) {
        const eName = typeof ef === "string" ? ef : (ef.name || "");
        const eRule = typeof ef === "object" ? (ef.rule || "") : "";
        registerEffect(eName, `Item: ${rec.name}`, eRule, "item");
      }
    }

    // --- 9. Live Item Set Detection (166 Sets) ---
    const activeSets = [];
    for (const s of catalog.setsList) {
      const pieces = (s.pieces || []).map((pc) => (typeof pc === "string" ? pc : pc.id));
      let equippedCount = 0;
      const equippedIds = [];
      for (const pid of pieces) {
        if (wornNamedSet.has(pid)) {
          equippedCount++;
          equippedIds.push(pid);
        }
      }
      if (equippedCount === 0) continue;
      const setName = typeof s.name === "string" ? s.name : (s.name.en || s.id);
      const unlockedBonuses = [];
      for (const b of (s.bonuses || [])) {
        const reqPieces = Number(b.pieces || 2);
        const isUnlocked = equippedCount >= reqPieces;
        unlockedBonuses.push({ pieces: reqPieces, unlocked: isUnlocked, modifiers: b.modifiers || [], effect: b.effect || null });
        if (isUnlocked) {
          for (const m of (b.modifiers || [])) {
            addMod(`Set: ${setName} (${equippedCount}/${pieces.length})`, m.key || m.stat, Number(m.value), "item", m.scope);
          }
          if (b.effect) {
            const efName = typeof b.effect === "string"
              ? b.effect
              : (typeof b.effect.name === "string" ? b.effect.name : (b.effect.name && b.effect.name.en) || "");
            const efRule = typeof b.effect === "object" ? (b.effect.rule || "") : "";
            registerEffect(efName, `Set: ${setName} (${equippedCount}/${pieces.length})`, efRule, "set");
          }
        }
      }
      activeSets.push({
        id: s.id,
        name: s.name,
        equippedCount,
        totalPieces: pieces.length,
        equippedIds,
        pieces: s.pieces || [],
        bonuses: unlockedBonuses
      });
    }
    activeSets.sort((a, b) => (b.equippedCount / b.totalPieces) - (a.equippedCount / a.totalPieces) || b.equippedCount - a.equippedCount);

    // --- 10. Post-Item `sheet_from` & Static/Always-On Effects from `combat_effects.json` ---
    let poolMoreBody = 1.0;
    let poolMoreQi = 1.0;
    let noWard = false;
    let bodyAsL3 = false;
    const engineAlwaysMods = []; // [{source, mod}]

    for (const ef of activeEffects) {
      const def = ef.def;
      if (!def || ef.notRun) continue;
      for (const sf of (def.sheet_from || [])) {
        const val = total(sf.from) * Number(sf.factor);
        addMod(`Effect: ${ef.short}`, sf.key, val, "effect_sheet_from");
      }
      for (const stLn of (def.static || [])) {
        addMod(`Effect: ${ef.short}`, stLn.key, Number(stLn.value), "effect", stLn.scope);
      }
      if (def.pool_more) {
        if (def.pool_more.n_body) poolMoreBody *= Number(def.pool_more.n_body);
        if (def.pool_more.n_qi) poolMoreQi *= Number(def.pool_more.n_qi);
      }
      if (def.no_ward) noWard = true;
      if (def.body_as_L3) bodyAsL3 = true;
      if (def.reserve) totalReserved += Number(def.reserve);

      // Compute compile-time count multiplier if present
      let countMult = 1.0;
      if (def.count && typeof def.count === "object") {
        if (def.count.of === "root_elements") {
          countMult = ownedBaseKeys.length;
        } else if (def.count.of === "empty_extra_slots") {
          countMult = Math.max(0, extraLimit - extraUsed);
        } else if (def.count.of === "empty_art_slots") {
          const maxAS = Math.max(1, (LC.slots_by_realm[realmIdx] || 5) + Math.round(total("bonus_slots")));
          countMult = Math.max(0, maxAS - build.arts.filter((a) => a.enabled).length);
        } else if (def.count.role) {
          let cnt = 0;
          for (const rec of usedGear) if ((rec.roles || []).includes(def.count.role)) cnt++;
          countMult = Math.max(0, cnt - (def.count.minus || 0));
        }
        if (def.count.cap != null) countMult = Math.min(countMult, Number(def.count.cap));
      }

      for (const am of (def.always_mods || [])) {
        const scaled = {};
        const mult = am._fixed ? 1.0 : countMult;
        if (mult <= 0 && !am._fixed) continue;
        for (const [mk, mv] of Object.entries(am)) {
          if (mk === "_fixed") continue;
          if (typeof mv === "number" && !["for", "stack"].includes(mk)) {
            scaled[mk] = mv * mult;
          } else {
            scaled[mk] = mv;
          }
        }
        engineAlwaysMods.push({ source: `Effect: ${ef.short}`, mod: scaled });
      }
    }

    // Re-sync effective Thiên Phú one final time
    for (const tid of THIEN_PHU_IDS) {
      effTalent[tid] = clamp((Number(build.thienPhu[tid]) || 45) + total(tid), tMin, tMax);
    }

    // --- 11. Convert StatSheet Lines -> Engine Modifiers (matching BuildFileCompiler._passive_effect) ---
    function convertStatToEngineMod(source, stat, val, scope) {
      if (staticSet.has(stat) || outOfFightSet.has(stat)) return;
      const spec = passiveMap[stat];
      if (!spec) return;
      const mk = spec[0];
      const factor = Number(spec[1]);
      const mObj = { [mk]: val * factor };
      if (scope && scope.length) {
        for (const tg of scope) {
          if (scopeEl[tg]) mObj.element = scopeEl[tg];
          else if (scopeDt[tg]) mObj.dtype = scopeDt[tg];
          else if ((tg === "buff" || tg === "debuff") && mk === "stack_grant") mObj.kind = tg;
          else {
            if (!mObj.tags) mObj.tags = [];
            mObj.tags.push(tg);
          }
        }
      }
      engineAlwaysMods.push({ source, mod: mObj });
    }

    for (const [stat, arr] of Object.entries(plainMods)) {
      for (const m of arr) convertStatToEngineMod(m.source, stat, m.value, []);
    }
    for (const sm of scopedMods) {
      convertStatToEngineMod(sm.source, sm.stat, sm.value, sm.scope);
    }

    // --- 11b. Optional Combat & Fight-Start Prep Talismans (Phù Lục) ---
    const PREP_BASE_PTS = [12, 16, 20, 25, 30];
    const talismanPowerMult = Math.max(0.5, 1.0 + total("talisman_power_pct") / 100.0);
    const fightStockCap = Math.max(1, 3 + Math.max(0, Math.floor(total("talisman_stock"))));
    const prepPts = PREP_BASE_PTS[realmIdx] * talismanPowerMult;
    const activeTalismans = Array.isArray(build.talismans) ? build.talismans : [];
    let talismanBodyB4 = 0;
    let talismanShieldW4 = 0;
    let talismanDotMult = 1.0;
    let hasSlottedKimCuong = false;
    let hasSlottedHoaCau = false;

    for (const tid of activeTalismans) {
      if (tid === "liet_hoa_phu") {
        engineAlwaysMods.push({ source: "Prep: Raging Flame Talisman", mod: { L4: prepPts, element: "fire" } });
      } else if (tid === "canh_kim_phu") {
        engineAlwaysMods.push({ source: "Prep: Geng-Metal Talisman", mod: { L4: prepPts, element: "metal" } });
      } else if (tid === "doc_sat_phu") {
        engineAlwaysMods.push({ source: "Prep: Venom-Bane Talisman", mod: { L4: prepPts, tags: ["over_time"] } });
        talismanDotMult *= (1.0 + prepPts / 100.0);
      } else if (tid === "thiet_cot_phu") {
        talismanBodyB4 += prepPts;
      } else if (tid === "huyen_thuan_phu") {
        talismanShieldW4 += prepPts;
      } else if (tid === "kim_cuong") {
        hasSlottedKimCuong = true;
      } else if (tid === "hoa_cau") {
        hasSlottedHoaCau = true;
      }
    }

    // Helper to sum an engine mod key matching a context (with source ledger!)
    function queryMod(mk, ctx) {
      let sum = 0.0;
      const sources = [];
      for (let i = 0; i < engineAlwaysMods.length; i++) {
        const entry = engineAlwaysMods[i];
        const m = entry.mod;
        if (m[mk] == null) continue;
        if (ctx && !matchesContext(m, ctx, elemType)) continue;
        if (!ctx && (m.element || m.dtype || (m.tags && m.tags.length) || m.not_tags || m.art_id || m.group || m.kind)) continue;
        const v = Number(m[mk]);
        if (Number.isFinite(v) && Math.abs(v) > 1e-12) {
          sum += v;
          sources.push({ source: entry.source, value: v });
        }
      }
      return { total: sum, sources };
    }

    // --- 12. Pools (CharacterRules + FighterCompiler.pool_sizes + FightEngine.init_side) ---
    const fpCfg = RULES.combat_rules.fighter_pools;
    const perCanCot = RULES.derived.khi_huyet_per_can_cot || 10.0;
    const khiHuyetBase = Math.max(1.0, effTalent.can_cot * perCanCot * realmObj.khi_huyet_mult * stageMult);
    const khiHuyetMaxChar = khiHuyetBase * multStat("khi_huyet_pct");
    let linhLucBase = realmObj.linh_luc_base * stageMult * techPower;
    if (activeCapabilities.has(4)) {
      const conv = (RULES.derived.linh_luc_conversion || 0.2) * khiHuyetMaxChar;
      const llPctM = multStat("linh_luc_pct");
      linhLucBase += llPctM > 0 ? conv / llPctM : 0;
    }
    const refBody = fpCfg.ref_talent * perCanCot * realmObj.khi_huyet_mult;
    const refQi = realmObj.linh_luc_base * fpCfg.ref_tech_power;
    const nBodyPre = clamp(khiHuyetBase / refBody, fpCfg.n_min, fpCfg.n_max);
    const nQiPre = clamp(linhLucBase / refQi, fpCfg.n_min, fpCfg.n_max);
    const nBody = nBodyPre * (1.0 + total("khi_huyet_pct") / 100.0) * poolMoreBody;
    const nQi = nQiPre * (1.0 + total("linh_luc_pct") / 100.0) * poolMoreQi;

    const U = ENG.U[realmIdx];
    const uAtt = U * stageMult;
    const gRealm = K.realm_def[realmIdx];
    const hpMax = K.health_units * U * nBody * K.health_mult * gRealm;
    const qiMax = K.qi_units * U * nQi;

    // --- 13. Formation Diagram Calculation (`Diagrams` Formulas F1, F6) ---
    const diagCfg = RULES.diagrams;
    let activeDiagram = null;
    const diagNodeModsByArtIndex = new Map();
    const diagFeedSavingByArtIndex = new Map();

    if (build.diagram && build.diagram.id && catalog.diagramsById.has(build.diagram.id)) {
      const dg = catalog.diagramsById.get(build.diagram.id);
      const effLevel = clamp(build.diagram.level || 1, 1, dg.max_level || 3);
      const formPowerPct = total("formation_power_pct");
      const gMult = diagCfg.strength.grade_mult[clamp(dg.grade || 0, 0, diagCfg.strength.grade_mult.length - 1)] || 1.0;
      const rawS = gMult * Math.pow(diagCfg.strength.level_growth, effLevel - 1) * (1.0 + formPowerPct / 100.0);
      const S = clamp(rawS, diagCfg.strength.s_min, diagCfg.strength.s_max);
      const sit = build.config.formationSituation || "laid";
      const share = diagCfg.share[sit] != null ? diagCfg.share[sit] : 1.0;
      const diagRes = (dg.reserve_share || 0) * (1.0 - Math.min(total("ward_efficiency_pct"), 50.0) / 100.0);
      totalReserved += diagRes;

      const openNodes = (dg.nodes || []).map((nd, idx) => Object.assign({}, nd, { nodeIndex: idx + 1 }))
        .filter((nd) => (nd.unlock || 1) <= effLevel);
      const openLinks = (dg.links || []).filter((lk) => (lk.unlock || 1) <= effLevel);

      activeDiagram = {
        id: dg.id,
        name: dg.name,
        grade: dg.grade || 0,
        level: effLevel,
        maxLevel: dg.max_level || 3,
        S,
        share,
        reserved: diagRes,
        openNodes,
        openLinks
      };

      // Map open nodes to slotted arts (1-to-1 in order)
      for (let ni = 0; ni < openNodes.length; ni++) {
        const nd = openNodes[ni];
        const rule = nd.rule || {};
        if (rule.type === "mod" && rule.key && rule.value != null) {
          const scaledVal = nd.polarity === "-" ? Number(rule.value) * share : Number(rule.value) * S * share;
          diagNodeModsByArtIndex.set(ni, {
            polarity: nd.polarity,
            key: rule.key,
            value: scaledVal,
            scope: rule.scope || []
          });
        }
      }
      // Feed links: reduce target node cooldown proportionally
      for (const lk of openLinks) {
        if (lk.kind === "feed" && lk.to && lk.seconds) {
          const tIdx = Number(lk.to) - 1;
          const cur = diagFeedSavingByArtIndex.get(tIdx) || 0;
          diagFeedSavingByArtIndex.set(tIdx, cur + Number(lk.seconds) * share * 0.5);
        }
      }
    }

    const reservedClamped = Math.min(K.reserve_cap, Math.max(0, totalReserved));
    const qiUsable = qiMax * (1.0 - reservedClamped);

    // --- 14. Defence, Ward & EHP (`FighterCompiler.gear_defence` + `BuildFileCompiler._to_build`) ---
    const fgCfg = RULES.combat_rules.fighter_gear;
    const realmPowerUnit = realmObj.power_base * Math.sqrt(Math.max(1e-9, stageMult));
    const aW = totalWardGearDef / realmPowerUnit;
    const aB = totalBodyGearDef / realmPowerUnit;
    const wLayers = [40.0, 100.0 * fgCfg.layer_gear_scale * aW, 20.0, 10.0];
    if (bodyAsL3 && usedGear.length === 0) {
      wLayers[1] = Math.max(wLayers[1], K.body_as_l3_pts[realmIdx]);
    }
    const wsBase = 100.0 * fgCfg.ward_gear_scale * aW + total("defense_pct");
    const weMain = 100.0 * fgCfg.ward_gear_scale * aW + total("ward_efficiency_pct");
    const mW = evalDefenceLayers(wLayers, LC.defence_layer_caps);
    const wsMult = Math.max(FD.ws_floor, 1.0 + wsBase / 100.0) * mW / LC.w_ref;
    const wardPctMod = queryMod("ward_pct", null).total;
    const mainWardPts = noWard ? 0.0 : LC.common_ward * wsMult * Math.max(0.0, 1.0 + wardPctMod / 100.0);
    const mainDrain = noWard ? 0.0 : FD.drain_base / LC.drain_44 / Math.max(0.01, wsMult * Math.max(0.1, 1.0 + weMain / 100.0));

    // Extra wards from items
    let extraWardPts = 0;
    let extraWardBlock = 0;
    let extraWardShieldHp = 0;
    let extraWardDrainSum = 0;
    const resolvedExtraWards = [];
    if (!noWard) {
      const dsRatio = slotThanThuc / Math.max(1.0, senseRef);
      let freeWard = (LC.ward_slots_by_realm[realmIdx] || 1) + Math.min(2, Math.floor(dsRatio / LC.ward_slot_sense_step)) - 1;
      for (const ew of extraWards) {
        if (!ew.ownSlot && freeWard <= 0) continue;
        if (!ew.ownSlot) freeWard--;
        const f = ew.fields || {};
        const eff = Math.max(0.1, 1.0 + weMain / 100.0);
        const payAll = Number((f.payload && f.payload.all) || 0) * wsMult;
        const payPhys = Number((f.payload && f.payload.phys) || 0) * wsMult;
        const avgPts = payAll + payPhys * 0.5;
        extraWardPts += avgPts;
        if (f.block) extraWardBlock += Number(f.block) * wsMult;
        if (f.shield) extraWardShieldHp += Number(f.shield) * wsMult * qiMax * (1.0 + talismanShieldW4 / 100.0);
        if (f.model === "drain" && f.drain_base) {
          extraWardDrainSum += Number(f.drain_base) / LC.drain_44 / Math.max(0.01, wsMult * eff);
        }
        resolvedExtraWards.push({ name: ew.name, source: ew.source, model: f.model || "drain", pts: avgPts });
      }
      if (hasSlottedKimCuong) {
        // Slotted Diamond-Body Talisman: W4_tal shield ward (s_tal=4.5, duration=4s / cd=6s)
        const talShield = 4.5 * U * talismanPowerMult * (1.0 + talismanShieldW4 / 100.0) * (4.0 / 6.0);
        extraWardShieldHp += talShield;
        resolvedExtraWards.push({ name: "Diamond-Body Talisman (W4_tal)", source: "Talisman", model: "cast_ward", pts: 0 });
      }
    }

    const bLayers = [0.0, 100.0 * fgCfg.layer_gear_scale * aB, 0.0, talismanBodyB4];
    if (bodyAsL3 && usedGear.length === 0) {
      bLayers[1] = Math.max(bLayers[1], K.body_as_l3_pts[realmIdx]);
    }
    const bsMult = aB > 0 || talismanBodyB4 > 0 || (bodyAsL3 && usedGear.length === 0) ? evalDefenceLayers(bLayers, LC.defence_layer_caps) : 1.0;
    const bodyBlock = fgCfg.gear_block * aB * bsMult;
    const bodyShieldFrac = Math.max(0, total("body_shield_pct") / 100.0);
    const bodyShieldHp = hpMax * bodyShieldFrac;
    const baseBlock = fgCfg.flesh_block * nBody + fgCfg.gear_block * Math.min(aW, 1.0);
    const blockMod = queryMod("block", null).total;
    const totalBlockRating = baseBlock + blockMod + bodyBlock + extraWardBlock;
    const blockHp = ENG.BLOCK_UNIT[realmIdx] * stageMult * totalBlockRating;
    const evadeChance = clamp(queryMod("evade", null).total / 100.0, 0.0, K.evade_cap);
    const unscopedResist = queryMod("resist", null).total;

    // --- 15. Resolve Benchmark Target ---
    const tRealm = clamp(build.config.targetRealm != null ? build.config.targetRealm : realmIdx, 0, 4);
    let target;
    if (build.config.targetKind === "custom") {
      const ct = build.config.customTarget || {};
      const refBench = P.benchmarks.typical[tRealm];
      target = Object.assign({}, refBench, {
        name: `Custom Target (Realm ${tRealm})`,
        realm: tRealm,
        ward_pts: Number(ct.ward_pts != null ? ct.ward_pts : refBench.ward_pts),
        body_pts: Number(ct.body_pts || 0),
        block: Number(ct.block != null ? ct.block : refBench.block),
        evade: clamp(Number(ct.evade || 0) / 100.0, 0, 0.4),
        resist: { all: Number(ct.resist || 0) },
        _hpMult: Number(ct.hp_mult || 1.0),
        _dpsMult: Number(ct.dps_mult || 1.0)
      });
    } else {
      const bArr = P.benchmarks[build.config.targetKind] || P.benchmarks.typical;
      target = Object.assign({}, bArr[tRealm] || P.benchmarks.typical[0], { _hpMult: 1.0, _dpsMult: 1.0 });
    }

    const targetU = ENG.U[target.realm];
    const targetG = K.realm_def[target.realm];
    const targetHpMax = K.health_units * targetU * target.n_body * K.health_mult * targetG * (target._hpMult || 1.0);
    const targetBlockHp = ENG.BLOCK_UNIT[target.realm] * (target.stage_mult || 1.0) * ((target.block || 0) + (target.body_block || 0) * (target.bs_mult || 1.0));

    // Estimate target's incoming average hit & DPS (for our EHP block factor and Ward Qi drain!)
    const tCritFac = 1.0 + (target.crit || 0.15) * ((target.crit_mult || 1.7) - 1.0);
    const tSupp = 1.0 - ENG.SUPP[clamp(realmIdx - target.realm, 0, 4)];
    const tSpeed = Math.max(0.1, 1.0 + (target.art_speed_pct || 0) / 100.0);
    let targetRawDps = (targetU * (target.stage_mult || 1.0) * 1.0 * target.M * tCritFac * tSupp) / K.basic_cooldown;
    let targetHitSum = targetU * (target.stage_mult || 1.0) * 1.0 * target.M * tCritFac * tSupp;
    let targetHitCount = 1;
    for (const ta of (target.arts || [])) {
      if (!ta.c) continue;
      const tHit = targetU * (target.stage_mult || 1.0) * ta.c * target.M * (ta.m_mult || 1.0) * tCritFac * tSupp;
      const tCd = Math.max(K.cooldown_min, (ta.cd || 3.0) / tSpeed);
      targetRawDps += tHit / tCd;
      targetHitSum += tHit;
      targetHitCount++;
    }
    targetRawDps *= (target._dpsMult || 1.0);
    const targetAvgRawHit = (targetHitSum / targetHitCount) * (target._dpsMult || 1.0);

    // Self EHP vs Target
    const activeWardPts = (build.config.wardActive && !noWard) ? (mainWardPts + extraWardPts) : 0.0;
    const totalSelfResistPts = activeWardPts + unscopedResist;
    const selfMitRatio = totalSelfResistPts >= 0 ? 100.0 / (100.0 + totalSelfResistPts) : (1.0 + Math.abs(totalSelfResistPts) / 100.0);
    const selfMitPct = (1.0 - selfMitRatio) * 100.0;
    const postMitIncomingHit = targetAvgRawHit * selfMitRatio;
    const postBlockIncomingHit = Math.max(K.min_hit, postMitIncomingHit - blockHp);
    const blockEhpMult = clamp(postMitIncomingHit / Math.max(1.0, postBlockIncomingHit), 1.0, 3.0);
    const resistEhpMult = totalSelfResistPts >= 0 ? (100.0 + totalSelfResistPts) / 100.0 : (1.0 / (1.0 + Math.abs(totalSelfResistPts) / 100.0));
    const evadeEhpMult = 1.0 / Math.max(0.2, 1.0 - evadeChance);
    const totalShieldHp = bodyShieldHp + extraWardShieldHp;
    const ehp = (hpMax + totalShieldHp) * resistEhpMult * evadeEhpMult * blockEhpMult;

    // Ward Qi Drain/s under target incoming DPS
    const preventedPerSec = targetRawDps * (1.0 - selfMitRatio) * (1.0 - evadeChance);
    const mainWardShare = (activeWardPts > 0 && mainWardPts > 0) ? (mainWardPts / Math.max(1.0, totalSelfResistPts)) : 0.0;
    const wardDrainPerSec = (build.config.wardActive && !noWard)
      ? preventedPerSec * mainWardShare * mainDrain * K.drain_scale / gRealm
      : 0.0;

    // --- 16. Offence Layers, Active Arts DPS, DoTs & Companions ---
    const l3GearPts = 100.0 * totalArtAtk / realmPowerUnit;
    const baseL3 = (bodyAsL3 && usedGear.length === 0) ? Math.max(l3GearPts, K.body_as_l3_pts[realmIdx]) : l3GearPts;
    const unscopedL1 = queryMod("L1", null);
    const unscopedL2 = queryMod("L2", null);
    const ownUnscopedL2 = unscopedL2.total;
    const typicalL2StandIn = Math.max(0.0, (typicalBuild.layers[1] || 40.0) - ownUnscopedL2);
    const baseL4 = (typicalBuild.layers[3] || 20.0) + queryMod("L4", null).total + (build.config.elementResonance ? 12.0 : 0.0);
    const baseL5 = (typicalBuild.layers[4] || 10.0) + queryMod("L5", null).total + (build.config.stance === "pressing" ? 10.0 : 0.0);

    // Condition flags from Config panel
    let targetShred = 0;
    if (build.config.targetSundered) targetShred += Math.abs(ENG.STATUS.sundered.res_pts || 150);
    if (build.config.targetExposed) targetShred += Math.abs(ENG.STATUS.exposed.res_all || 100);

    // Element stack power helper (`StackMath.stack_power`)
    const purityEngine = {};
    for (const [hv, engEl] of Object.entries(scopeEl)) {
      const p = effectivePurity(hv);
      if (p > 0) purityEngine[engEl] = p;
    }

    function stackPowerFor(el, kind) {
      let p = purityEngine[el] || 0;
      if (el === "water") p += K.water_ice_share * (purityEngine.ice || 0);
      else if (el === "ice") p += K.water_ice_share * (purityEngine.water || 0);
      let extra = total("stack_effect_pct");
      for (const sm of scopedMods) {
        if (sm.stat !== "stack_effect_pct") continue;
        const sc = sm.scope || [];
        const matchEl = sc.some((t) => scopeEl[t] === el) || !sc.some((t) => Boolean(scopeEl[t]));
        const matchKd = sc.includes(kind) || (!sc.includes("buff") && !sc.includes("debuff"));
        if (matchEl && matchKd) extra += sm.value;
      }
      return (1.0 + K.purity_stack_power * p) * (1.0 + extra / 100.0);
    }

    const maxArtSlots = Math.max(1, (LC.slots_by_realm[realmIdx] || 5) + Math.round(total("bonus_slots")));
    const enabledArts = (build.arts || []).filter((a) => a.enabled && catalog.artsById.has(a.id));
    const usingTypicalFallback = enabledArts.length === 0;
    const artsToEval = usingTypicalFallback
      ? (typicalBuild.arts || []).map((ta) => ({
          id: ta.id,
          name: { en: `Typical ${ta.id}`, vi: `Chiêu Mẫu (${ta.id})` },
          c_art: ta.c_art,
          cooldown: ta.cooldown,
          cost_share: ta.cost_share,
          element: "",
          kind: "phys",
          tags: [],
          _typical: true
        }))
      : enabledArts.map((a) => catalog.artsById.get(a.id));

    const artBreakdowns = [];
    let totalArtsDps = 0;
    let totalRawArtsDps = 0;
    let totalDotDps = 0;
    let totalRawDotDps = 0;
    let totalArtQiPerSec = 0;
    let totalHitsPerSec = 0;
    let totalCritsPerSec = 0;
    let totalQiRestorePerSec = 0;
    let peakSingleHit = 0;

    // Collect `art_tag_grant` rules & `free_slots` / `free_slots_min_cd` from active Effects (FP-50 & Council P1 #5 parity with build_file_compiler.gd)
    const artTagGrants = [];
    let freeBeltPillSlots = 0;
    const freeSlotsByKind = {};
    const freeSlotCdThresholds = {};
    for (const ef of activeEffects) {
      const def = ef && ef.def;
      if (!def) continue;
      if (Array.isArray(def.art_tag_grant)) {
        for (const rule of def.art_tag_grant) {
          if (rule && rule.if_tag) artTagGrants.push(rule);
        }
      }
      if (def.free_slots && typeof def.free_slots === "object") {
        const minCdRule = Number(def.free_slots_min_cd || 0) || 0;
        for (const [fk, rawCnt] of Object.entries(def.free_slots)) {
          const cnt = Math.round(Number(rawCnt) || 0);
          if (cnt <= 0) continue;
          freeSlotsByKind[fk] = (freeSlotsByKind[fk] || 0) + cnt;
          if (!freeSlotCdThresholds[fk]) freeSlotCdThresholds[fk] = [];
          for (let ci = 0; ci < cnt; ci++) freeSlotCdThresholds[fk].push(minCdRule);
          if (fk === "pill") freeBeltPillSlots += cnt;
        }
      }
    }
    for (const fk of Object.keys(freeSlotCdThresholds)) {
      freeSlotCdThresholds[fk].sort((a, b) => a - b);
    }

    // Combat Belt Pills (1 base slot + free_slots.pill from Way effects like Pill Belt / Nine Furnaces)
    const beltSlotCap = 1 + freeBeltPillSlots;
    const pillEffectPct = total("pill_effect_pct");
    const compiledBeltPills = [];
    let beltTotalDanDoc = 0;
    const validBeltEntries = (build.combatBelt || []).slice(0, beltSlotCap).filter((bEnt) => {
      if (!bEnt || !catalog || !catalog.beltPillsById) return false;
      const rid = typeof bEnt === "string" ? bEnt : String(bEnt.id || bEnt.recipe_id || "");
      const rec = catalog.beltPillsById.get(rid);
      return Boolean(rec && rec.combat_belt);
    });
    const multiBeltSlot = validBeltEntries.length > 1;
    for (let bi = 0; bi < validBeltEntries.length; bi++) {
      const comp = compileCombatBeltPill(validBeltEntries[bi], catalog, pillEffectPct, bi, multiBeltSlot);
      if (comp) {
        compiledBeltPills.push(comp);
        beltTotalDanDoc += comp.danDoc;
      }
    }

    for (let ai = 0; ai < artsToEval.length; ai++) {
      const a = artsToEval[ai];
      const engEl = scopeEl[a.element] || a.element || "";
      const effTags = Array.isArray(a.tags) ? a.tags.slice() : [];
      const extraElements = Array.isArray(a.extra_elements) ? a.extra_elements.slice() : [];
      if (artTagGrants.length) {
        for (const rule of artTagGrants) {
          const ifTag = String(rule.if_tag || "");
          if (!ifTag) continue;
          const ifEl = scopeEl[ifTag] || ifTag;
          if (engEl === ifTag || engEl === ifEl || a.element === ifTag || effTags.includes(ifTag)) {
            for (const tg of (rule.add_tags || [])) {
              const ts = String(tg);
              if (ts && !effTags.includes(ts) && effTags.length < 24) effTags.push(ts);
            }
            const rawAlso = String(rule.also_element || "");
            const alsoEl = scopeEl[rawAlso] || rawAlso;
            if (alsoEl && alsoEl !== engEl && !extraElements.includes(alsoEl)) {
              extraElements.push(alsoEl);
            }
          }
        }
      }
      const dtype = a.kind === "elem" ? (elemType[engEl] || "elem") : "phys";
      const ctx = {
        dtype: a.kind === "elem" ? "elem" : "phys",
        element: engEl,
        extra_elements: extraElements,
        tags: effTags,
        kind: "art",
        art_id: a.id,
        group: a.group || ""
      };

      const mL1 = queryMod("L1", ctx);
      const mL2 = queryMod("L2", ctx);
      const mL3 = queryMod("L3", ctx);
      const mL4 = queryMod("L4", ctx);
      const mL5 = queryMod("L5", ctx);
      const mDmgMore = queryMod("dmg_more", ctx);
      const mCrit = queryMod("crit", ctx);
      const mCritMult = queryMod("crit_mult", ctx);
      const mSpeed = queryMod("art_speed", ctx);
      const mCostRed = queryMod("cost_red", ctx);
      const mPen = queryMod("pen", ctx);
      const mPierce = queryMod("pierce", ctx);
      const mBypass = queryMod("bypass", ctx);

      // Formation diagram node modifier on slot ai
      let nodeDmgPct = 0;
      let nodeSpeedPct = 0;
      let nodeCostPct = 0;
      const dNode = diagNodeModsByArtIndex.get(ai);
      if (dNode) {
        const scOk = !dNode.scope.length || dNode.scope.every((tg) => (a.tags || []).includes(tg));
        if (scOk) {
          if (dNode.key === "damage_pct") nodeDmgPct = dNode.value;
          else if (dNode.key === "art_speed_pct") nodeSpeedPct = dNode.value;
          else if (dNode.key === "art_cost_pct") nodeCostPct = Math.max(diagCfg.node_cost_min_pct || -50, dNode.value);
        }
      }
      const feedSaving = diagFeedSavingByArtIndex.get(ai) || 0;

      // Combine 5 offence layers (exact BuildFileCompiler._offence_m)
      const artX = Array.isArray(a.x) ? a.x : [0, 0, 0, 0, 0];
      const layersVec = [
        mL1.total + (artX[0] || 0) + nodeDmgPct,
        mL2.total + typicalL2StandIn + (artX[1] || 0),
        baseL3 + mL3.total + (artX[2] || 0),
        baseL4 + (mL4.total - queryMod("L4", null).total) + (artX[3] || 0),
        baseL5 + (mL5.total - queryMod("L5", null).total) + (artX[4] || 0)
      ];
      const offRes = evalOffenceM(layersVec, K.layer_caps, K.l1_soft, FD.l1_floor);

      const critChance = clamp((FD.crit[0] || 0.15) + mCrit.total / 100.0, 0.0, K.crit_cap);
      const critMult = clamp((FD.crit[1] || 1.70) + mCritMult.total / 100.0, 1.0, 4.0);
      const expectedCrit = 1.0 + critChance * (critMult - 1.0);
      const moreMult = Math.max(0.05, 1.0 + mDmgMore.total);
      const pierceFrac = clamp(mPierce.total / 100.0, 0.0, K.pierce_cap);
      const suppFactor = 1.0 - ENG.SUPP[clamp(target.realm - realmIdx, 0, 4)] * (1.0 - pierceFrac);

      const artSpeed = Math.max(0.01, 1.0 + (mSpeed.total + nodeSpeedPct) / 100.0);
      const baseCd = Number(a.cooldown != null ? a.cooldown : FD.cooldown);
      const effCd = Math.max(K.cooldown_min, baseCd / artSpeed - feedSaving);

      const cArt = Number(a.c_art || 0);
      const rawAvgHit = cArt > 0 ? uAtt * cArt * offRes.M * expectedCrit * moreMult * suppFactor : 0.0;
      const rawCritHit = cArt > 0 ? uAtt * cArt * offRes.M * critMult * moreMult * suppFactor : 0.0;

      // Target mitigation (resistance + penetration + block + split sub-hits)
      const tTypedRes = Number((target.resist && (target.resist[dtype] || target.resist.all)) || 0);
      const tRawR = (target.ward_pts || 0) + (target.body_pts || 0) * (target.bs_mult || 1.0) + tTypedRes - targetShred;
      const tEffR = tRawR - mPen.total;
      const tMit = tEffR >= 0 ? 100.0 / (100.0 + tEffR) : (1.0 + Math.abs(tEffR) / 100.0);

      let effAvgHit = 0;
      let effCritHit = 0;
      if (cArt > 0) {
        if (Array.isArray(a.split) && a.split.length > 1) {
          for (const sh of a.split) {
            effAvgHit += Math.max(K.min_hit, rawAvgHit * sh * tMit - targetBlockHp);
            effCritHit += Math.max(K.min_hit, rawCritHit * sh * tMit - targetBlockHp);
          }
        } else {
          effAvgHit = Math.max(K.min_hit, rawAvgHit * tMit - targetBlockHp);
          effCritHit = Math.max(K.min_hit, rawCritHit * tMit - targetBlockHp);
        }
      }

      const rawArtDps = rawAvgHit / effCd;
      const artDps = effAvgHit / effCd;
      peakSingleHit = Math.max(peakSingleHit, effCritHit);

      // Elemental Burn/Poison & Bleed DoT contribution
      let dotDps = 0;
      let rawDotDps = 0;
      if (Array.isArray(a.debuff) && a.debuff.length >= 2 && (engEl === "fire" || engEl === "wood")) {
        const stacksPerCast = Number(a.debuff[0]) || 0;
        const dur = Number(a.debuff[1]) || 4;
        const steadyStacks = (stacksPerCast * dur) / effCd;
        const tickCoef = engEl === "fire" ? ENG.DEBUFF.fire.burn : ENG.DEBUFF.wood.poison;
        const sp = stackPowerFor(engEl, "debuff");
        const dotRaw = steadyStacks * tickCoef * sp * uAtt * offRes.M * suppFactor;
        rawDotDps += dotRaw;
        dotDps += dotRaw * tMit;
      }
      for (const st of (a.statuses || [])) {
        if (st && st.id === "bleed") {
          const stDef = ENG.STATUS.bleed;
          const steady = Math.min(stDef.cap || 5, ((st.stacks || 1) * (st.dur || stDef.dur)) / effCd);
          const bleedRaw = steady * stDef.c_tick * uAtt * offRes.M * suppFactor;
          rawDotDps += bleedRaw;
          dotDps += bleedRaw * tMit;
        }
      }

      // Art Qi Cost (`fight_engine.hpp` line 2956: cost_share * (1 - min(0.95, cost_red)) * qi_base * (1 + node_cost_pct/100))
      const costRed = clamp(mCostRed.total, -0.5, K.cost_red_cap);
      const qiCost = Number(a.cost_share != null ? a.cost_share : FD.cost_share) * qiMax * (1.0 - costRed) * (1.0 + nodeCostPct / 100.0);
      const qiPerSec = qiCost / effCd;
      if (a.qi_restore) totalQiRestorePerSec += (Number(a.qi_restore) * qiMax) / effCd;

      totalArtsDps += artDps;
      totalRawArtsDps += rawArtDps;
      totalDotDps += dotDps;
      totalRawDotDps += rawDotDps;
      totalArtQiPerSec += qiPerSec;
      if (cArt > 0) {
        totalHitsPerSec += 1.0 / effCd;
        totalCritsPerSec += critChance / effCd;
      }

      artBreakdowns.push({
        id: a.id,
        name: a.name || a.id,
        element: a.element || "",
        engEl,
        extraElements,
        tags: effTags,
        dtype,
        cArt,
        baseCd,
        effCd,
        artSpeed,
        layersVec,
        offRes,
        critChance,
        critMult,
        expectedCrit,
        moreMult,
        suppFactor,
        pen: mPen.total,
        bypass: clamp((a.bypass || 0) + mBypass.total, 0, K.bypass_cap),
        targetEffR: tEffR,
        targetMit: tMit,
        rawAvgHit,
        rawCritHit,
        effAvgHit,
        effCritHit,
        rawDps: rawArtDps,
        dps: artDps,
        rawDotDps,
        dotDps,
        qiCost,
        qiPerSec,
        nodeBonus: dNode ? `${dNode.key} ${dNode.value >= 0 ? "+" : ""}${dNode.value.toFixed(1)}%` : "",
        sources: {
          L1: mL1.sources,
          L2: mL2.sources,
          L4: mL4.sources,
          L5: mL5.sources,
          crit: mCrit.sources,
          critMult: mCritMult.sources,
          speed: mSpeed.sources,
          pen: mPen.sources
        }
      });
    }

    // Condition checkboxes for baseline Burning / Poisoned target DoT preview
    if (build.config.targetBurning && !artBreakdowns.some((x) => x.engEl === "fire" && x.dotDps > 0)) {
      const sp = stackPowerFor("fire", "debuff");
      const baseOff = evalOffenceM([unscopedL1.total, ownUnscopedL2 + typicalL2StandIn, baseL3, baseL4, baseL5], K.layer_caps, K.l1_soft, FD.l1_floor);
      const tR = Math.max(0, (target.ward_pts || 0) - targetShred);
      const burnRaw = 5 * ENG.DEBUFF.fire.burn * sp * uAtt * baseOff.M;
      totalRawDotDps += burnRaw;
      totalDotDps += burnRaw * (100 / (100 + tR));
    }
    if (build.config.targetPoisoned && !artBreakdowns.some((x) => x.engEl === "wood" && x.dotDps > 0)) {
      const sp = stackPowerFor("wood", "debuff");
      const baseOff = evalOffenceM([unscopedL1.total, ownUnscopedL2 + typicalL2StandIn, baseL3, baseL4, baseL5], K.layer_caps, K.l1_soft, FD.l1_floor);
      const tR = Math.max(0, (target.ward_pts || 0) - targetShred);
      const poisRaw = 5 * ENG.DEBUFF.wood.poison * sp * uAtt * baseOff.M;
      totalRawDotDps += poisRaw;
      totalDotDps += poisRaw * (100 / (100 + tR));
    }

    // Basic Attack DPS
    const basicCoef = 1.0 + queryMod("basic_coef", null).total;
    const basicSpeed = Math.max(0.01, 1.0 + queryMod("basic_speed", null).total / 100.0);
    const basicCd = Math.max(K.cooldown_min, K.basic_cooldown / basicSpeed);
    const basicCtx = { dtype: "phys", element: "", tags: ["basic"], kind: "basic", art_id: "basic", group: "" };
    const bOff = evalOffenceM(
      [queryMod("L1", basicCtx).total, queryMod("L2", basicCtx).total + typicalL2StandIn, baseL3, baseL4, baseL5],
      K.layer_caps,
      K.l1_soft,
      FD.l1_floor
    );
    const bCritC = clamp(FD.crit[0] + queryMod("crit", basicCtx).total / 100.0, 0, K.crit_cap);
    const bCritM = clamp(FD.crit[1] + queryMod("crit_mult", basicCtx).total / 100.0, 1, 4);
    const bSupp = 1.0 - ENG.SUPP[clamp(target.realm - realmIdx, 0, 4)] * (1.0 - clamp(queryMod("pierce", basicCtx).total / 100.0, 0, K.pierce_cap));
    const bTR = Math.max(0, (target.ward_pts || 0) + (target.body_pts || 0) - targetShred - queryMod("pen", basicCtx).total);
    const bRawHit = uAtt * basicCoef * bOff.M * (1 + bCritC * (bCritM - 1)) * bSupp;
    const bMit = 100.0 / (100.0 + bTR);
    const bHit = Math.max(K.min_hit, bRawHit * bMit - targetBlockHp);
    const rawBasicDps = bRawHit / basicCd;
    const basicDps = bHit / basicCd;
    totalHitsPerSec += 1.0 / basicCd;
    totalCritsPerSec += bCritC / basicCd;

    // Companion DPS (Beast + Insect Colony)
    let companionDps = 0;
    let rawCompanionDps = 0;
    let companionPowerShare = 0;
    const compPowerMult = Math.max(0.0, 1.0 + queryMod("companion_power", null).total / 100.0);
    const compSpeedMult = Math.max(0.01, 1.0 + queryMod("companion_speed", null).total / 100.0);
    const compList = [];

    if (build.companions && build.companions.beast && build.companions.beast.familyId) {
      const cb = build.companions.beast;
      const bRealm = clamp(cb.realm != null ? cb.realm : realmIdx, 0, 4);
      const bStage = clamp(cb.stage || 0, 0, 3);
      const uRatio = ENG.U[bRealm] / Math.max(1e-9, U);
      const stRatio = Math.pow(1.0 + RULES.stage_power_step, bStage) / stageMult;
      const baseShare = 0.35 * (activeCapabilities.has(17) ? 2.0 : 1.0);
      const natalPct = cb.isNatal ? 15.0 + (activeCapabilities.has(17) ? 20.0 : 0.0) : 0.0;
      const loyMult = 0.85 + 0.15 * clamp(((cb.loyalty != null ? cb.loyalty : 80) - 30) / 70, 0, 1);
      const cComp = Math.max(0, uRatio * stRatio * baseShare * (1.0 + natalPct / 100.0) * loyMult) * compPowerMult;
      const cdBase = K.basic_cooldown / Math.max(0.01, (1.0 + (cb.isNatal ? 0.15 : 0.0)) * compSpeedMult);
      const cRawHit = uAtt * Math.min(1.0, cComp) * bOff.M * bSupp;
      const cHit = Math.max(K.min_hit, cRawHit * bMit);
      const effCompCd = Math.max(K.cooldown_min, cdBase);
      const cDps = cHit / effCompCd;
      rawCompanionDps += cRawHit / effCompCd;
      companionDps += cDps;
      companionPowerShare += cComp;
      compList.push({ kind: "beast", id: cb.familyId, cComp, cd: cdBase, dps: cDps });
    }
    if (build.companions && build.companions.insect && build.companions.insect.speciesId) {
      const ci = build.companions.insect;
      const cnt = Math.max(1, Number(ci.count) || 50);
      const cComp = Math.min(0.65, 0.08 * Math.log2(1 + cnt / 10)) * compPowerMult;
      const cdBase = K.basic_cooldown / compSpeedMult;
      const cRawHit = uAtt * cComp * bOff.M * bSupp;
      const cHit = Math.max(K.min_hit, cRawHit * bMit);
      const effCompCd = Math.max(K.cooldown_min, cdBase);
      const cDps = cHit / effCompCd;
      rawCompanionDps += cRawHit / effCompCd;
      companionDps += cDps;
      companionPowerShare += cComp;
      compList.push({ kind: "insect", id: ci.speciesId, count: cnt, cComp, cd: cdBase, dps: cDps });
    }

    let talismanDps = 0;
    let rawTalismanDps = 0;
    if (hasSlottedHoaCau) {
      // Slotted Fireball Talisman: 0-qi Fire hit scaled on U_r[tier] (c_art=2.6, cd=3.0s)
      const talFireCtx = { dtype: "fire", element: "fire", tags: ["talisman", "hoa", "fire", "hit"], kind: "attack", art_id: "hoa_cau", group: "" };
      const tOff = evalOffenceM(
        [queryMod("L1", talFireCtx).total, queryMod("L2", talFireCtx).total + typicalL2StandIn, baseL3, baseL4 + queryMod("L4", talFireCtx).total, baseL5],
        K.layer_caps, K.l1_soft, FD.l1_floor
      );
      const tR = Math.max(0, (target.ward_pts || 0) - targetShred - queryMod("pen", talFireCtx).total);
      const tRawHit = U * 2.6 * talismanPowerMult * tOff.M * bSupp;
      const tHit = Math.max(K.min_hit, tRawHit * (100 / (100 + tR)));
      rawTalismanDps = tRawHit / 3.0;
      talismanDps = tHit / 3.0;
    }

    const scaledDotDps = totalDotDps * talismanDotMult;
    const scaledRawDotDps = totalRawDotDps * talismanDotMult;
    const totalDps = totalArtsDps + basicDps + scaledDotDps + companionDps + talismanDps;
    const rawTotalDps = totalRawArtsDps + rawBasicDps + scaledRawDotDps + rawCompanionDps + rawTalismanDps;

    // --- 17. Linh Lực Economy & Sustain (`fight_engine.hpp` line 1430) ---
    const regenBonus = queryMod("regen", null).total;
    const regenRate = K.regen_base + K.regen_k * Math.log(1.0 + Math.max(0.0, regenBonus) / K.regen_k);
    const qiRegenPerSec = qiMax * regenRate;
    const gainOnHitPct = queryMod("gain_on_hit", null).total;
    const qiOnCritPct = queryMod("qi_on_crit", null).total;
    const leechQiPct = queryMod("leech_qi", null).total;
    const qiRecoveryPerSec =
      totalQiRestorePerSec +
      (gainOnHitPct / 100.0) * qiMax * totalHitsPerSec +
      (qiOnCritPct / 100.0) * qiMax * totalCritsPerSec +
      (leechQiPct / 100.0) * (totalArtsDps + basicDps);
    const totalQiDrainPerSec = totalArtQiPerSec + wardDrainPerSec;
    const netQiPerSec = qiRegenPerSec + qiRecoveryPerSec - totalQiDrainPerSec;
    const timeToDry = netQiPerSec < -1e-6 ? qiUsable / (-netQiPerSec) : Infinity;

    // HP Regen & Leech
    const hregenRate = queryMod("hregen", null).total;
    const hregenInc = queryMod("hregen_inc", null).total;
    const leechHpPct = queryMod("leech_hp", null).total;
    const hpRegenPerSec = hpMax * hregenRate * bsMult * (1.0 + hregenInc / 100.0) + (leechHpPct / 100.0) * (totalArtsDps + basicDps);

    // --- 18. Chiến Lực (CombatPower.compute) & Benchmark Ratios ---
    const cpwCfg = RULES.combat_rules.power;
    const basePwr = realmObj.power_base * stageMult;
    let cpOff = basePwr * cpwCfg.base_offense_share;
    let cpDef = basePwr * cpwCfg.base_defense_share;
    if (mainUsable) cpOff += basePwr * cpwCfg.cong_phap_share * techPower;
    cpOff += totalArtAtk + basePwr * cpwCfg.base_offense_share * companionPowerShare;
    cpDef += totalWardGearDef + totalBodyGearDef;
    cpOff *= 1.0 + total("attack_pct") / 100.0;
    cpDef *= 1.0 + total("defense_pct") / 100.0;
    const charLinhLuc = realmObj.linh_luc_base * stageMult * techPower * multStat("linh_luc_pct") + (activeCapabilities.has(4) ? (RULES.derived.linh_luc_conversion || 0.2) * khiHuyetMaxChar : 0);
    cpDef += khiHuyetMaxChar * cpwCfg.khi_huyet_weight;
    cpOff += charLinhLuc * cpwCfg.linh_luc_weight;
    const combatPower = Math.max(1, Math.round(cpOff + cpDef));

    // Benchmark target effective DPS & EHP for gauge ratio
    const benchDps = targetRawDps * selfMitRatio;
    const benchEhp = targetHpMax * ((100.0 + (target.ward_pts || 0)) / 100.0);
    const dpsVsTargetRatio = totalDps / Math.max(1.0, benchDps);
    const ehpVsTargetRatio = ehp / Math.max(1.0, benchEhp);
    const ttKill = targetHpMax / Math.max(0.1, totalDps);
    const ttDie = ehp / Math.max(0.1, targetRawDps);
    const powerScore = Math.sqrt(Math.max(0.01, dpsVsTargetRatio * ehpVsTargetRatio));
    const winChance = clamp(Math.pow(powerScore, 2) / (Math.pow(powerScore, 2) + 1.0), 0.02, 0.98);

    // Primary art selection for headline KPIs
    const primaryArt =
      artBreakdowns.find((a) => a.id === build.primaryArtId) ||
      artBreakdowns.slice().sort((a, b) => b.dps - a.dps)[0] ||
      null;
    const primaryDmgArt = (primaryArt && primaryArt.cArt > 0)
      ? primaryArt
      : (artBreakdowns.find((a) => a.cArt > 0) || null);
    const refTargetMit = primaryDmgArt ? primaryDmgArt.targetMit : bMit;
    const targetMitPct = (1.0 - refTargetMit) * 100.0;

    return {
      build,
      summary: {
        totalDps,
        rawTotalDps,
        artsDps: totalArtsDps,
        rawArtsDps: totalRawArtsDps,
        basicDps,
        rawBasicDps,
        dotDps: scaledDotDps,
        rawDotDps: scaledRawDotDps,
        talismanDps,
        rawTalismanDps,
        companionDps,
        rawCompanionDps,
        targetMitPct,
        mainArtDps: primaryArt ? primaryArt.dps : basicDps,
        singleHit: primaryArt ? primaryArt.effAvgHit : bHit,
        rawSingleHit: primaryArt ? primaryArt.rawAvgHit : bRawHit,
        critBurst: Math.max(peakSingleHit, primaryArt ? primaryArt.effCritHit : bHit),
        ehp,
        hpMax,
        totalShieldHp,
        wardPts: activeWardPts,
        mainWardPts,
        extraWardPts,
        mitPct: selfMitPct,
        blockHp,
        blockRating: totalBlockRating,
        evadeChance,
        hpRegenPerSec,
        qiMax,
        qiUsable,
        reservedPct: reservedClamped * 100.0,
        qiRegenPerSec,
        qiRecoveryPerSec,
        artQiPerSec: totalArtQiPerSec,
        wardDrainPerSec,
        totalQiDrainPerSec,
        netQiPerSec,
        timeToDry,
        critChance: primaryArt ? primaryArt.critChance : bCritC,
        critMult: primaryArt ? primaryArt.critMult : bCritM,
        castSpeed: primaryArt ? primaryArt.artSpeed : basicSpeed,
        combatPower,
        offensePower: Math.round(cpOff),
        defensePower: Math.round(cpDef),
        winChance,
        dpsVsTargetRatio,
        ehpVsTargetRatio,
        ttKill,
        ttDie,
        usingTypicalFallback
      },
      character: {
        realmIdx,
        stageIdx,
        stageMult,
        U,
        gRealm,
        effTalent,
        rootElements,
        rootVariants,
        roadPurity,
        purityEngine,
        ownedBaseKeysCount: ownedBaseKeys.length,
        generatingPairs,
        chaosGateOpen,
        khiHuyetMaxChar,
        khiHuyetMult: multStat("khi_huyet_pct"),
        charLinhLuc,
        slotThanThuc,
        senseStep,
        nextSlotThanThuc: (Math.floor(slotThanThuc / Math.max(1, senseStep) + 1e-9) + 1) * senseStep,
        techPower,
        compStrength,
        bodyCompStrength,
        nBodyPre,
        nQiPre,
        nBody,
        nQi,
        maxArtSlots
      },
      layers: {
        L1: unscopedL1.total,
        L2: ownUnscopedL2 + typicalL2StandIn,
        L2Own: ownUnscopedL2,
        L2StandIn: typicalL2StandIn,
        L3: baseL3,
        L3Raw: l3GearPts,
        L4: baseL4,
        L5: baseL5,
        unscopedOffence: evalOffenceM([unscopedL1.total, ownUnscopedL2 + typicalL2StandIn, baseL3, baseL4, baseL5], K.layer_caps, K.l1_soft, FD.l1_floor)
      },
      defence: {
        aW,
        aB,
        wsBase,
        weMain,
        wLayers,
        mW,
        wsMult,
        mainWardPts,
        mainDrain,
        resolvedExtraWards,
        bsMult,
        bodyBlock,
        bodyShieldHp,
        extraWardShieldHp,
        noWard,
        unscopedResist,
        blockEhpMult,
        resistEhpMult,
        evadeEhpMult
      },
      gear: {
        used: usedGear,
        overflow: overflowGear,
        extraUsed,
        extraLimit,
        singleArtifact,
        totalArtAtk,
        totalWardGearDef,
        totalBodyGearDef,
        activeSets
      },
      techDetails,
      diagram: activeDiagram,
      arts: artBreakdowns,
      primaryArt,
      companions: compList,
      talismans: {
        active: activeTalismans,
        prepPts,
        talismanPowerMult,
        talismanBodyB4,
        talismanShieldW4,
        hasSlottedKimCuong,
        hasSlottedHoaCau,
        fightStockCap
      },
      combatBelt: {
        slotCap: beltSlotCap,
        pills: compiledBeltPills,
        totalDanDoc: beltTotalDanDoc
      },
      freeSlots: {
        totals: freeSlotsByKind,
        cdThresholds: freeSlotCdThresholds
      },
      sideTrees: {
        spent: sideTreePointsSpent,
        trees: sideTreeDetails
      },
      daoDo: {
        spent: Math.max(0, ddAllocSet.size - 1),
        activeCapabilities: Array.from(activeCapabilities).sort((a, b) => a - b),
        activeKeystones,
        masteries: {
          budget: masteryBudget,
          spent: activeMasteries.length,
          active: activeMasteries,
          unlocked: unlockedClusters,
          takenOptIds: Array.from(seenMasteryOptIds)
        }
      },
      target: {
        name: target.name,
        realm: target.realm,
        hpMax: targetHpMax,
        wardPts: target.ward_pts || 0,
        blockHp: targetBlockHp,
        rawDps: targetRawDps,
        avgRawHit: targetAvgRawHit
      },
      effects: activeEffects.map((e) => ({
        name: e.name,
        short: e.short,
        source: e.source,
        origin: e.origin,
        rule: e.rule,
        conditional: e.conditional,
        notRun: e.notRun
      })),
      plainMods,
      scopedMods
    };
  }

  /* ========================================================================
   * 4b. Compile Planner Build -> Canonical `build_file` JSON for `fight_core.wasm`
   *     Exact parity with `FighterCompiler.character_build_file` & `BuildFileCompiler`.
   * ======================================================================== */
  const SWORD_BASES = new Set([
    "phi_kiem", "kiem", "truong_kiem", "song_kiem", "thuan_kiem", "doan_kiem", "trong_kiem"
  ]);

  function appendBuildFileModLine(lines, key, value, scope) {
    if (!key || !Number.isFinite(value) || Math.abs(value) < 1e-9) return;
    const sc = Array.isArray(scope) && scope.length ? scope.slice() : null;
    if (key === "art_cost_pct" && Math.abs(value) > 95.0) {
      let rem = value;
      while (Math.abs(rem) > 95.0) {
        const chunk = rem > 0 ? 95.0 : -95.0;
        const ln = { key, value: chunk };
        if (sc) ln.scope = sc.slice();
        lines.push(ln);
        rem -= chunk;
      }
      if (Math.abs(rem) > 1e-9) {
        const tail = { key, value: rem };
        if (sc) tail.scope = sc.slice();
        lines.push(tail);
      }
      return;
    }
    const ln = { key, value };
    if (sc) ln.scope = sc;
    lines.push(ln);
  }

  function toBuildFile(rawBuild, catalog) {
    const calc = calculate(rawBuild, catalog);
    const build = calc.build;
    const P = catalog.P;
    const ENG = P.engine;
    const K = ENG.K;
    const LC = ENG.lib_constants;
    const CM = ENG.CHARACTER_MODS || {};
    const RULES = P.rules;
    const fgCfg = RULES.combat_rules.fighter_gear;
    const realmIdx = calc.character.realmIdx;
    const typicalBuild = ENG.typical[realmIdx];
    const combatKeySet = new Set([
      ...Object.keys(CM.passive || {}),
      ...(CM.static || [])
    ]);

    // 1. Collect all non-item, non-effect combat modifier lines (Đạo Đồ + Cluster Masteries +
    //    cluster_amp_pct + Đạo Ways + Công Pháp + Traits + Perk + Root + Capabilities + sheet_from)
    const lines = [];
    for (const [stat, arr] of Object.entries(calc.plainMods || {})) {
      if (!combatKeySet.has(stat)) continue;
      let sum = 0.0;
      for (const m of arr) {
        if (m.kind === "item" || m.kind === "effect") continue;
        sum += m.value;
      }
      if (Math.abs(sum) > 1e-9) {
        appendBuildFileModLine(lines, stat, sum, null);
      }
    }
    for (const sm of (calc.scopedMods || [])) {
      if (!combatKeySet.has(sm.stat)) continue;
      if (sm.kind === "item" || sm.kind === "effect") continue;
      appendBuildFileModLine(lines, sm.stat, sm.value, sm.scope);
    }

    // 2. Named items + custom gear affixes & common wards
    const items = [];
    const customWards = [];
    let carriedSword = 0;
    for (const rec of (calc.gear.used || [])) {
      if (rec.base && SWORD_BASES.has(rec.base)) carriedSword++;
      if (rec.kind === "named" && rec.named) {
        items.push(rec.named);
      } else {
        for (const af of (rec.affixes || [])) {
          const stKey = af.stat || af.key;
          if (combatKeySet.has(stKey)) {
            appendBuildFileModLine(lines, stKey, Number(af.value), af.scope);
          }
        }
        const roles = rec.roles || [];
        const bWard = P.base_wards && rec.base ? P.base_wards[rec.base] : null;
        if (bWard && roles.length && (roles[0] === "body_gear" || roles[0] === "ward_gear")) {
          customWards.push({
            name: rec.name || rec.base,
            fields: deepClone(bWard),
            source: `item ${rec.name || rec.id}`,
            own_slot: roles[0] === "body_gear"
          });
        }
      }
    }

    // 3. L2 stand-in adjustment (match FighterCompiler lines 358-368: no double-counting)
    let ownUnscopedL2 = 0.0;
    for (const ln of lines) {
      if (ln.key === "damage_more" && (!ln.scope || !ln.scope.length)) {
        ownUnscopedL2 += Number(ln.value || 0);
      }
    }
    for (const iid of items) {
      const nd = catalog.namedById.get(iid);
      for (const m of (nd && nd.modifiers) || []) {
        if ((m.key || m.stat) === "damage_more" && (!m.scope || !m.scope.length)) {
          ownUnscopedL2 += Number(m.value || 0);
        }
      }
    }

    const baseLayers = Array.isArray(typicalBuild.layers)
      ? typicalBuild.layers.map(Number)
      : [0.0, 40.0, 40.0, 20.0, 10.0];
    const layers = [
      0.0,
      Math.max(0.0, baseLayers[1] - ownUnscopedL2),
      calc.layers.L3Raw,
      baseLayers[3],
      baseLayers[4]
    ];

    // 4. Ward & Body gear defence (pre-sheet gear terms; defense_pct/ward_efficiency_pct come via modifiers)
    const aW = calc.defence.aW;
    const aB = calc.defence.aB;
    const wsGear = 100.0 * fgCfg.ward_gear_scale * aW;
    const wardObj = {
      ws_base: wsGear,
      we: wsGear,
      layers: [40.0, 100.0 * fgCfg.layer_gear_scale * aW, 20.0, 10.0],
      block: fgCfg.flesh_block * (calc.character.nBodyPre * calc.character.khiHuyetMult) + fgCfg.gear_block * Math.min(aW, 1.0)
    };
    const tal = calc.talismans || {};
    if (tal.talismanShieldW4 > 0) {
      wardObj.shield_prep_pts = tal.talismanShieldW4;
    }

    // 5. Slotted Arts (+ overflow free_slots honoring free_slots_min_cd + Slotted Combat Talismans, else realm typical fallback)
    const maxSlots = calc.character.maxArtSlots;
    const remFreeSlotThresholds = {};
    const srcThresholds = (calc.freeSlots && calc.freeSlots.cdThresholds) || {};
    for (const [fk, arr] of Object.entries(srcThresholds)) {
      remFreeSlotThresholds[fk] = Array.isArray(arr) ? arr.slice().sort((a, b) => a - b) : [];
    }
    const artMatchesFreeSlotKind = (artDef, kind) => {
      const tgs = Array.isArray(artDef && artDef.tags) ? artDef.tags : [];
      if (kind === "talisman") return Boolean(artDef && artDef.is_talisman) || tgs.includes("talisman");
      if (kind === "escape") return Number(artDef && artDef.escape || 0) > 0 || tgs.includes("escape");
      return tgs.includes(kind);
    };
    const tryClaimFreeSlot = (artDef, preferredKind) => {
      const cd = Number(artDef && artDef.cooldown != null ? artDef.cooldown : (LC.cooldown || 6.0));
      const tryKinds = preferredKind ? [preferredKind] : Object.keys(remFreeSlotThresholds);
      for (const kind of tryKinds) {
        if (kind === "pill") continue;
        const arr = remFreeSlotThresholds[kind];
        if (!Array.isArray(arr) || !arr.length) continue;
        if (!artMatchesFreeSlotKind(artDef, kind)) continue;
        // Pick strictest min_cd <= cd (parity with fighter_compiler.gd:262-280)
        let bestIdx = -1;
        for (let i = arr.length - 1; i >= 0; i--) {
          if (cd + 1e-6 >= Number(arr[i])) {
            bestIdx = i;
            break;
          }
        }
        if (bestIdx >= 0) {
          arr.splice(bestIdx, 1);
          return kind;
        }
      }
      return "";
    };
    const arts = [];
    const seenArts = new Set();
    let ordArtCount = 0;
    for (const a of (build.arts || [])) {
      if (!a || !a.enabled || !a.id || seenArts.has(a.id)) continue;
      const artDef = catalog.artsById.get(a.id);
      if (!artDef) continue;
      if (a.free_slot_kind) {
        const claimed = tryClaimFreeSlot(artDef, String(a.free_slot_kind));
        if (!claimed) continue;
        seenArts.add(a.id);
        arts.push({ lib: a.id, free_slot_kind: claimed });
        continue;
      }
      if (ordArtCount < maxSlots) {
        seenArts.add(a.id);
        arts.push({ lib: a.id });
        ordArtCount++;
      } else {
        const claimed = tryClaimFreeSlot(artDef, "");
        if (!claimed) continue;
        seenArts.add(a.id);
        arts.push({ lib: a.id, free_slot_kind: claimed });
      }
    }
    if (!arts.length) {
      for (const ta of (typicalBuild.arts || []).slice(0, maxSlots)) {
        arts.push(deepClone(ta));
      }
    }
    const hasWorldInSleeve = (calc.effects || []).some((ef) => ef && ef.short === "World in a Sleeve");
    const hasThousandTalismans = (calc.effects || []).some((ef) => ef && ef.short === "Thousand Talismans");
    const talismanStock = Math.max(
      1,
      (Number.isFinite(Number(tal.fightStockCap)) ? Math.floor(Number(tal.fightStockCap)) : 3)
        + (hasWorldInSleeve ? 1 : 0)
        + (hasThousandTalismans ? 2 : 0)
    );
    if (tal.hasSlottedHoaCau) {
      arts.push({
        id: `tal:hoa_cau:t${realmIdx}`,
        c_art: 2.6,
        cost_share: 0.0,
        cooldown: 3.0,
        element: "fire",
        kind: "elem",
        tags: ["talisman", "hoa", "fire", "hit"],
        is_talisman: true,
        talisman_tier: realmIdx,
        talisman_stock: talismanStock,
        talisman_template: "hoa_cau",
        talisman_free_slot: true
      });
    }
    if (tal.hasSlottedKimCuong) {
      arts.push({
        id: `tal:kim_cuong:t${realmIdx}`,
        c_art: 0.0,
        cost_share: 0.0,
        cooldown: 6.0,
        element: "",
        kind: "phys",
        tags: ["talisman", "ward"],
        is_talisman: true,
        talisman_tier: realmIdx,
        talisman_stock: talismanStock,
        talisman_ward_s: 4.5,
        talisman_ward_dur: 4.0,
        talisman_template: "kim_cuong",
        talisman_free_slot: true
      });
    }

    // 6. Công Pháp layers & Effects, Đạo Đồ / Cluster Mastery / Đạo Way tree_effects
    const techLayers = {};
    for (const td of (calc.techDetails || [])) {
      if (td.usable && td.id) techLayers[td.id] = Math.max(1, Math.round(td.layer || 1));
    }
    const techEffects = [];
    const treeEffects = [];
    const seenTechEf = new Set();
    const seenTreeEf = new Set();
    for (const ef of (calc.effects || [])) {
      if (!ef || !ef.short || !P.effects || !P.effects[ef.short]) continue;
      if (ef.origin === "tech") {
        if (!seenTechEf.has(ef.short)) {
          seenTechEf.add(ef.short);
          techEffects.push(ef.short);
        }
      } else if (ef.origin === "tree" || ef.origin === "way" || ef.origin === "mastery") {
        if (!seenTreeEf.has(ef.short)) {
          seenTreeEf.add(ef.short);
          treeEffects.push(ef.short);
        }
      }
    }

    // 7. Inline effects (Capability #16 + Fight-Start Prep offensive talismans)
    const inlineEffects = [];
    const activeCaps = new Set(calc.daoDo.activeCapabilities || []);
    if (activeCaps.has(16)) {
      inlineEffects.push({
        id: "cap:16:closes",
        on: "always",
        do: [
          { mod: { dmg_more: -0.15, kind: "art" } },
          { mod: { dmg_more: -0.15, kind: "basic" } },
          { mod: { cost_red: -0.15 } }
        ]
      });
    }
    for (const tid of (tal.active || [])) {
      const pPts = Number(tal.prepPts || 0);
      if (pPts <= 0) continue;
      if (tid === "liet_hoa_phu") {
        inlineEffects.push({
          id: "prep:liet_hoa_phu",
          on: "always",
          do: [{ mod: { L4: pPts, element: "fire" } }]
        });
      } else if (tid === "canh_kim_phu") {
        inlineEffects.push({
          id: "prep:canh_kim_phu",
          on: "always",
          do: [{ mod: { L4: pPts, element: "metal" } }]
        });
      } else if (tid === "doc_sat_phu") {
        inlineEffects.push({
          id: "prep:doc_sat_phu",
          on: "always",
          do: [{ mod: { L4: pPts, tags: ["over_time"] } }]
        });
      }
    }
    const seenBeltIds = new Set();
    for (let bi = 0; bi < ((calc.combatBelt && calc.combatBelt.pills) || []).length; bi++) {
      const bp = calc.combatBelt.pills[bi];
      if (!bp || !bp.inlineEffect) continue;
      const eff = deepClone(bp.inlineEffect);
      if (seenBeltIds.has(eff.id)) eff.id = `${eff.id}#${bi + 1}`;
      seenBeltIds.add(eff.id);
      inlineEffects.push(eff);
    }

    // 8. Companions (strictly allowed keys: c, dtype, cd, tags, comp_id, comp_name, comp_kind, count)
    const companions = [];
    for (const cp of (calc.companions || [])) {
      if (!cp || !(cp.cComp > 0)) continue;
      if (cp.kind === "beast") {
        const bf = catalog.beastFamiliesById.get(cp.id);
        const dt = (bf && bf.default_dtype) || "phys";
        companions.push({
          c: Math.min(1.0, cp.cComp),
          dtype: dt,
          cd: Math.max(K.cooldown_min, cp.cd || K.basic_cooldown),
          tags: ["companion", "beast", `beast:${cp.id}`],
          comp_id: `beast:${cp.id}`,
          comp_name: bf ? (typeof bf.name === "string" ? bf.name : (bf.name.en || cp.id)) : cp.id,
          comp_kind: "beast",
          count: 1
        });
      } else if (cp.kind === "insect") {
        const ins = catalog.insectsById.get(cp.id);
        companions.push({
          c: Math.min(1.0, cp.cComp),
          dtype: "phys",
          cd: Math.max(K.cooldown_min, cp.cd || K.basic_cooldown),
          tags: ["companion", "insect", `insect:${cp.id}`],
          comp_id: `insect:${cp.id}`,
          comp_name: ins ? (typeof ins.name === "string" ? ins.name : (ins.name.en || cp.id)) : cp.id,
          comp_kind: "insect",
          count: Math.max(1, Math.round(cp.count || 50))
        });
      }
    }

    // Assemble canonical build_file dictionary (strictly allowed BuildFileCompiler keys!)
    const out = {
      name: String(build.name || "Planner Build"),
      realm: realmIdx,
      layers,
      n_body: calc.character.nBodyPre,
      n_qi: calc.character.nQiPre,
      ward: wardObj,
      arts,
      items,
      modifiers: lines,
      purity: Object.assign({}, calc.character.purityEngine || {}),
      stage_mult: calc.character.stageMult,
      life: {
        dao_tam: Number((calc.character.effTalent && calc.character.effTalent.dao_tam) || 50),
        dan_doc: 0.0,
        age_years: 60.0
      }
    };

    if (aB > 0 || tal.talismanBodyB4 > 0) {
      out.body = {
        layers: [0.0, 100.0 * fgCfg.layer_gear_scale * aB, tal.talismanBodyB4 || 0.0, 0.0],
        block: fgCfg.gear_block * aB
      };
    }
    if (customWards.length) out.wards = customWards;
    if (Object.keys(techLayers).length) out.tech_layers = techLayers;
    if (techEffects.length) out.tech_effects = techEffects;
    if (treeEffects.length) {
      out.tree_effects = treeEffects;
      out.tree_lines_on_sheet = false;
      out.counts = {
        empty_extra_slots: Math.max(0, calc.gear.extraLimit - calc.gear.extraUsed),
        carried_sword: carriedSword,
        root_elements: calc.character.ownedBaseKeysCount
      };
    }
    const bonusSlots = Math.round(
      (calc.plainMods.bonus_slots || []).reduce((acc, m) => acc + Number(m.value || 0), 0)
    );
    if (bonusSlots !== 0) out.bonus_slots = bonusSlots;
    if (inlineEffects.length) out.effects = inlineEffects;
    if (companions.length) {
      out.companions = activeCaps.has(17) ? companions.slice(0, 1) : companions;
      if (activeCaps.has(17)) out.max_companions = 1;
    }

    // Optional Combat Formation Diagram payload (`apply_diagram_payload`)
    if (calc.diagram && calc.diagram.id && catalog.diagramsById.has(calc.diagram.id)) {
      const dg = catalog.diagramsById.get(calc.diagram.id);
      const openCount = (calc.diagram.openNodes || []).length;
      if (openCount > 0 && openCount <= maxSlots) {
        const placement = [];
        for (let i = 0; i < openCount; i++) {
          const aRec = arts[i];
          placement.push(aRec ? (aRec.lib || aRec.id || "") : "");
        }
        const wardEffTotal = (calc.plainMods.ward_efficiency_pct || [])
          .reduce((acc, m) => acc + Number(m.value || 0), 0);
        out.diagram = {
          record: {
            id: dg.id,
            grade: dg.grade || 0,
            max_level: dg.max_level || 3,
            reserve_share: dg.reserve_share || 0,
            nodes: dg.nodes || [],
            links: dg.links || []
          },
          level: calc.diagram.level || 1,
          slots: maxSlots,
          eff: wardEffTotal,
          s: calc.diagram.S,
          share: calc.diagram.share,
          placement
        };
      }
    }

    return out;
  }

  function diff(baseRes, candRes) {
    if (!baseRes || !candRes) return null;
    const a = baseRes.summary;
    const b = candRes.summary;
    const pct = (nv, ov) => (Math.abs(ov) > 1e-9 ? ((nv - ov) / Math.abs(ov)) * 100.0 : (nv > 0 ? 100.0 : 0.0));
    return {
      dpsDelta: b.totalDps - a.totalDps,
      dpsPct: pct(b.totalDps, a.totalDps),
      rawDpsDelta: (b.rawTotalDps || 0) - (a.rawTotalDps || 0),
      rawDpsPct: pct(b.rawTotalDps || 0, a.rawTotalDps || 0),
      mainArtDelta: b.mainArtDps - a.mainArtDps,
      mainArtPct: pct(b.mainArtDps, a.mainArtDps),
      singleHitDelta: b.singleHit - a.singleHit,
      singleHitPct: pct(b.singleHit, a.singleHit),
      ehpDelta: b.ehp - a.ehp,
      ehpPct: pct(b.ehp, a.ehp),
      qiDelta: b.netQiPerSec - a.netQiPerSec,
      powerDelta: b.combatPower - a.combatPower,
      powerPct: pct(b.combatPower, a.combatPower),
      critDelta: (b.critChance - a.critChance) * 100.0,
      speedDelta: (b.castSpeed - a.castSpeed) * 100.0
    };
  }

  /* Extension seam for headless WASM fight_core dummy benchmark */
  function registerBenchmarkBackend(nameOrBackend, maybeBackend) {
    if (typeof nameOrBackend === "string") {
      _wasmBenchmarkBackendName = nameOrBackend;
      _wasmBenchmarkBackend = maybeBackend || null;
    } else {
      _wasmBenchmarkBackendName = nameOrBackend ? "default" : "";
      _wasmBenchmarkBackend = nameOrBackend || null;
    }
  }

  function getBenchmarkBackend(name) {
    if (name && _wasmBenchmarkBackendName && name !== _wasmBenchmarkBackendName) {
      return null;
    }
    return _wasmBenchmarkBackend;
  }

  function bfsDaoWayPath(wayDef, allocatedSet, targetIdx) {
    if (!wayDef || !Array.isArray(wayDef.nodes)) return [];
    const n = wayDef.nodes.length;
    if (targetIdx < 0 || targetIdx >= n || allocatedSet.has(targetIdx)) return [];
    const adj = Array.from({ length: n }, () => []);
    const edges = wayDef.edges || [];
    for (let i = 0; i < edges.length; i += 2) {
      const u = edges[i];
      const v = edges[i + 1];
      if (u >= 0 && u < n && v >= 0 && v < n) {
        adj[u].push(v);
        adj[v].push(u);
      }
    }
    const parent = new Int32Array(n);
    parent.fill(-1);
    const q = [];
    for (const s of allocatedSet) {
      if (s >= 0 && s < n) {
        parent[s] = s;
        q.push(s);
      }
    }
    let found = false;
    while (q.length) {
      const u = q.shift();
      for (const v of adj[u]) {
        if (parent[v] === -1) {
          parent[v] = u;
          if (v === targetIdx) {
            found = true;
            break;
          }
          q.push(v);
        }
      }
      if (found) break;
    }
    if (!found) return [];
    const path = [];
    let cur = targetIdx;
    while (!allocatedSet.has(cur) && cur !== -1) {
      path.push(cur);
      if (parent[cur] === cur) break;
      cur = parent[cur];
    }
    path.reverse();
    return path;
  }

  return {
    THIEN_PHU_IDS,
    BASE_ELEMENTS,
    VARIANT_ELEMENTS,
    createCatalog,
    createDefaultBuild,
    normalizeBuild,
    autoCollectArts,
    fromCast,
    fromDaoWay,
    pickWayNodesByBudget,
    bfsDaoWayPath,
    encodeDaoDoAllocation,
    decodeDaoDoAllocation,
    bfsDaoDoPath,
    getRealmDaoDoBudget,
    allocateDaoDoTargets,
    autoPickDaoDoMasteries,
    getMasteryBudget,
    getUnlockedClusters,
    normalizeDaoDoMasteries,
    encodeDaoDoMasteries,
    decodeDaoDoMasteries,
    encodeBuild,
    decodeBuild,
    calculate,
    toBuildFile,
    diff,
    registerBenchmarkBackend,
    getBenchmarkBackend,
    resolveSideTreeTemplate,
    compileCombatBeltPill
  };
});
