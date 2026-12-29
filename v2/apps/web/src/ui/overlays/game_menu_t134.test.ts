/**
 * T-134 (`RC24-015`) unit tests for `GameMenuOverlay`, `GameMenuMainPage`, and `GameMenuSaveList`:
 * - Save & Quit aborts quit and keeps session open when exit save fails (no `.finally(quit)`).
 * - Save & Quit writes strictly to `autosave_exit` and never clobbers `quicksave`.
 * - Chronological newest-first save slot sorting & metadata merge (character, realm, year/season, mode, timestamp).
 * - Full typed metadata rendering + inline overwrite/delete confirmation guards.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const {
  GameMenuMainPage,
  executeSaveAndQuitFlow,
  formatSaveAndQuitAbortedMessage,
} = await import("./GameMenuMainPage.js");
const {
  EXIT_AUTOSAVE_SLOT_ID,
  GameMenuSaveList,
  formatSlotRealmLabel,
  formatSlotTimestamp,
  mergeSaveSlotMeta,
  sortSaveSlotsNewestFirst,
} = await import("./GameMenuSaveList.js");

const noop = (): void => undefined;

describe("T-134 — Desktop Save & Quit safety and quicksave isolation", () => {
  it("never calls quitDesktop when exit save fails or throws, and quits only when save succeeds", async () => {
    let quitCount = 0;
    let failedCount = 0;

    // 1. Save returns false -> stays open, quitDesktop NOT called.
    const failRes = await executeSaveAndQuitFlow({
      saveExitSlot: async () => false,
      quitDesktop: () => { quitCount += 1; },
      onSaveFailed: () => { failedCount += 1; },
    });
    assert.deepEqual(failRes, { saved: false, quitCalled: false });
    assert.equal(quitCount, 0);
    assert.equal(failedCount, 1);

    // 2. Save throws -> stays open, quitDesktop NOT called.
    const throwRes = await executeSaveAndQuitFlow({
      saveExitSlot: async () => { throw new Error("ENOSPC"); },
      quitDesktop: () => { quitCount += 1; },
      onSaveFailed: () => { failedCount += 1; },
    });
    assert.deepEqual(throwRes, { saved: false, quitCalled: false });
    assert.equal(quitCount, 0);
    assert.equal(failedCount, 2);

    // 3. Save succeeds -> quits cleanly without calling onSaveFailed.
    const okRes = await executeSaveAndQuitFlow({
      saveExitSlot: async () => true,
      quitDesktop: () => { quitCount += 1; },
      onSaveFailed: () => { failedCount += 1; },
    });
    assert.deepEqual(okRes, { saved: true, quitCalled: true });
    assert.equal(quitCount, 1);
    assert.equal(failedCount, 2);

    // Localized error banners mention autosave_exit and error detail.
    const enMsg = formatSaveAndQuitAbortedMessage("en", EXIT_AUTOSAVE_SLOT_ID, "disk full");
    const viMsg = formatSaveAndQuitAbortedMessage("vi", EXIT_AUTOSAVE_SLOT_ID, "đầy đĩa");
    const zhMsg = formatSaveAndQuitAbortedMessage("zh_CN", EXIT_AUTOSAVE_SLOT_ID, "磁盘已满");
    assert.ok(enMsg.includes("Save & Quit aborted") && enMsg.includes("autosave_exit") && enMsg.includes("disk full"));
    assert.ok(viMsg.includes("Lưu & Thoát") && viMsg.includes("autosave_exit") && viMsg.includes("đầy đĩa"));
    assert.ok(zhMsg.includes("保存并退出") && zhMsg.includes("autosave_exit") && zhMsg.includes("磁盘已满"));
  });

  it("wires GameMenuOverlay to autosave_exit without .finally(quit) and guards disabled Save & Quit button", () => {
    const overlaySrc = fs.readFileSync(path.join(HERE, "GameMenuOverlay.tsx"), "utf8");
    assert.equal(overlaySrc.includes('handleSaveSlot("quicksave")'), false, "Save & Quit must never clobber quicksave");
    assert.equal(overlaySrc.includes(".finally(() => quitDesktop())"), false, "must never quit unconditionally in .finally()");
    assert.ok(overlaySrc.includes("EXIT_AUTOSAVE_SLOT_ID"), "Save & Quit must target dedicated autosave_exit");
    assert.ok(overlaySrc.includes("executeSaveAndQuitFlow"), "Save & Quit must route through guarded flow");
    assert.ok(overlaySrc.includes("sortSaveSlotsNewestFirst"), "GameMenuOverlay must sort slots newest-first");

    const disabledQuitHtml = renderToStaticMarkup(
      createElement(GameMenuMainPage, {
        lang: "en", busy: false, hasWorld: true, hasEmbodiedPlayer: true, canMutateWorld: false,
        obsActive: false, confirmRetire: false, confirmDetach: false, confirmQuit: true, hasDesktopQuit: true,
        detachTestId: "btn-game-menu-detach-observer", onResume: noop, onOpenSave: noop, onOpenLoad: noop,
        onToggleObserver: noop, onDetachObserver: noop, onCancelDetach: noop, onOpenSettings: noop,
        onOpenWiki: noop, onOpenHelp: noop, onRetire: noop, onCancelRetire: noop, onNewGame: noop,
        onQuitDesktop: noop, onCancelQuit: noop,
      }),
    );
    assert.match(disabledQuitHtml, /disabled=""[^>]*data-testid="btn-game-menu-save-and-quit"/);
    assert.doesNotMatch(disabledQuitHtml, /disabled=""[^>]*data-testid="btn-game-menu-quit-nosave"/);
  });
});

describe("T-134 — Newest-first sorting, metadata merge, and Save List card rendering", () => {
  it("sorts slots newest-first by updated_at_ms with year/season/slot_id fallback and merges metadata", () => {
    const s1 = {
      slot_id: "slot_1", label: "Early Run", year: 1205, season: 0, seed: "7",
      byte_len: 1024, schema_version: 1, is_autosave: false, updated_at_ms: 1_750_000_100_000,
    };
    const s2 = {
      slot_id: "slot_2", label: "Latest Manual", year: 1210, season: 2, seed: "7",
      byte_len: 2048, schema_version: 1, is_autosave: false, updated_at_ms: 1_750_000_300_000,
    };
    const exitSlot = {
      slot_id: EXIT_AUTOSAVE_SLOT_ID, label: "Exit Autosave", year: 1211, season: 1, seed: "7",
      byte_len: 2096, schema_version: 1, is_autosave: true, updated_at_ms: 1_750_000_500_000,
    };
    const noTsNewerYear = {
      slot_id: "slot_9", label: "Legacy Y1300", year: 1300, season: 3, seed: "7",
      byte_len: 900, schema_version: 1, is_autosave: false,
    };
    const noTsOlderYear = {
      slot_id: "slot_8", label: "Legacy Y1200", year: 1200, season: 1, seed: "7",
      byte_len: 900, schema_version: 1, is_autosave: false,
    };

    const sorted = sortSaveSlotsNewestFirst([noTsOlderYear, s1, noTsNewerYear, s2, exitSlot]);
    assert.deepEqual(
      sorted.map((s) => s.slot_id),
      [EXIT_AUTOSAVE_SLOT_ID, "slot_2", "slot_1", "slot_9", "slot_8"],
    );

    const merged = mergeSaveSlotMeta(
      {
        slot_id: "slot_2", label: "Latest Manual", year: 1210, season: 2, seed: "7",
        byte_len: 2048, schema_version: 1, is_autosave: false,
        playthrough_mode: "one_life", sandbox_mode: false, realm_index: 2, stage: 2,
      },
      {
        slot_id: "slot_2", label: "Latest Manual", year: 1210, season: 2, seed: "7",
        byte_len: 2048, schema_version: 1, is_autosave: false,
        playthrough_mode: "continue",
        character_name: "Lâm Phong", updated_at_ms: 1_750_000_300_000,
      },
    );
    assert.equal(merged.character_name, "Lâm Phong");
    assert.equal(merged.playthrough_mode, "one_life", "authoritative remote one_life must not be clobbered by local continue");
    assert.equal(merged.realm_index, 2);
    assert.equal(merged.stage, 2);
    assert.equal(merged.updated_at_ms, 1_750_000_300_000);
    assert.equal(formatSlotRealmLabel(merged, "en"), "Golden Core · S3");
    assert.equal(formatSlotRealmLabel(merged, "vi"), "Kết Đan · T3");
    assert.equal(formatSlotRealmLabel(merged, "zh_CN"), "结丹 · 3层");
    assert.match(formatSlotTimestamp(merged.updated_at_ms) ?? "", /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/);

    // GameMenuOverlay reads authoritative playthrough_mode from title_state and deletes storage before Rust registry.
    const overlaySrc = fs.readFileSync(path.join(HERE, "GameMenuOverlay.tsx"), "utf8");
    assert.ok(overlaySrc.includes('"menu_title_state"') && overlaySrc.includes("titleQuery.data?.playthrough_mode"));
    const delDiskAt = overlaySrc.indexOf("await deleteOpfsSlot(slotId)");
    const delRustAt = overlaySrc.indexOf('postCommand({ kind: "delete_save_slot", slot_id: slotId })', delDiskAt);
    assert.ok(delDiskAt > 0 && delRustAt > delDiskAt, "handleDeleteSlot must delete disk/OPFS storage before Rust slot_registry");
  });

  it("renders character, realm, mode, Exit Auto badge, timestamp, and armed overwrite/delete confirmations", () => {
    const slotList = [
      {
        slot_id: EXIT_AUTOSAVE_SLOT_ID, label: "Exit Autosave", year: 1247, season: 2, seed: "11",
        byte_len: 4096, schema_version: 1, is_autosave: true,
        character_name: "Trần Thanh", realm_index: 2, stage: 2,
        playthrough_mode: "one_life", sandbox_mode: false, updated_at_ms: 1_750_000_500_000,
      },
      {
        slot_id: "slot_1", label: "Peak Run", year: 1240, season: 1, seed: "11",
        byte_len: 3072, schema_version: 1, is_autosave: false,
        character_name: "Lâm Phong", realm_index: 1, stage: 3,
        playthrough_mode: "continue", sandbox_mode: false, updated_at_ms: 1_750_000_100_000,
      },
    ];
    const htmlOverwrite = renderToStaticMarkup(
      createElement(GameMenuSaveList, {
        mode: "save",
        slotList,
        localIdSet: new Set([EXIT_AUTOSAVE_SLOT_ID, "slot_1"]),
        memoryKeys: new Set<string>(),
        busy: false,
        canSave: true,
        hasActiveWorld: true,
        lang: "en",
        confirmSlotAction: { kind: "overwrite", slotId: "slot_1" },
        onSetConfirm: noop,
        onSave: noop,
        onLoad: noop,
        onExport: noop,
        onDelete: noop,
      }),
    );
    assert.ok(htmlOverwrite.includes('data-testid="save-slot-char-autosave_exit"') && htmlOverwrite.includes("Trần Thanh"));
    assert.ok(htmlOverwrite.includes('data-testid="save-slot-realm-autosave_exit"') && htmlOverwrite.includes("Golden Core · S3"));
    assert.ok(htmlOverwrite.includes('data-testid="save-slot-time-autosave_exit"'));
    assert.ok(htmlOverwrite.includes("Exit Auto"));
    assert.ok(htmlOverwrite.includes("One Life"));
    assert.ok(htmlOverwrite.includes("Confirm Overwrite?") && htmlOverwrite.includes('data-testid="btn-cancel-slot-slot_1"'));
    assert.match(htmlOverwrite, /disabled=""[^>]*data-testid="btn-save-overwrite-autosave_exit"/);
    assert.match(htmlOverwrite, /disabled=""[^>]*data-testid="btn-delete-slot-autosave_exit"/);
    assert.doesNotMatch(htmlOverwrite, /disabled=""[^>]*data-testid="btn-delete-slot-slot_1"/);

    const htmlDelete = renderToStaticMarkup(
      createElement(GameMenuSaveList, {
        mode: "load",
        slotList,
        localIdSet: new Set([EXIT_AUTOSAVE_SLOT_ID, "slot_1"]),
        memoryKeys: new Set<string>(),
        busy: false,
        canSave: true,
        hasActiveWorld: true,
        lang: "en",
        confirmSlotAction: { kind: "delete", slotId: "slot_1" },
        onSetConfirm: noop,
        onSave: noop,
        onLoad: noop,
        onExport: noop,
        onDelete: noop,
      }),
    );
    assert.ok(htmlDelete.includes("Confirm Delete?") && htmlDelete.includes('data-testid="btn-cancel-slot-slot_1"'));
  });
});
