#!/usr/bin/env node
/* global process, console, performance */
/**
 * Wave 2 Lane 2D unit tests: real `.po` catalogs, `L10nStore`, `markup.ts`,
 * `text_norm.ts` (60/60 `fold_cases` + 45/45 `safe_slot_stem_cases`),
 * `input_guards.ts`, 5-bus `AudioBusEngine`, `MusicDirector` (9 pools),
 * `AmbienceDirector` (5 pools), `AudioBufferLruCache` (`<= 48 MiB`), `VoicePool`,
 * `AudioCueRouter`, and 4-layer `CombatSfxMixer`.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

// Resolve TypeScript sibling `.js` specifiers to `.ts` under Node 22 type-stripping.
moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const candidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(candidate)) {
        return nextResolve(specifier.slice(0, -3) + ".ts", context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const { parsePo, validateCatalogAgainstBase } = await import("../src/l10n/po_parser.ts");
const { L10nStore, PSEUDO_LOCALE, pseudoTransform, substituteTokens } = await import("../src/l10n/l10n.ts");
const { extractMarkupLinks, parseMarkup, stripMarkup } = await import("../src/l10n/markup.ts");
const { fold, isWindowsReserved, safeSlotStem, toNfc } = await import("../src/l10n/text_norm.ts");
const { handleEscapeBlurFirst, isImeComposingEvent, isTextInputActive, shouldSuppressHotkey } =
  await import("../src/ui/input/input_guards.ts");
const {
  COMBAT_VOICE_CAP, SFX_CACHE_MAX_BYTES, SFX_VOICE_CAP, UI_VOICE_CAP,
  createPrivateRng, dbToGain, parseAudioConfig, parseSfxRecipes, percentToDb,
} = await import("../src/audio/audio_types.ts");
const { AudioBusEngine, scheduleGainTarget } = await import("../src/audio/audio_engine.ts");
const { AmbienceDirector, MusicDirector, resolveAmbiencePool } = await import("../src/audio/music_director.ts");
const { AudioBufferLruCache, AudioCueRouter, CombatSfxMixer, VoicePool } = await import("../src/audio/sfx_mixer.ts");

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const poDir = path.join(repoRoot, "assets/l10n/ui");
const audioConfigPath = path.join(repoRoot, "assets/data/audio_config.json");
const sfxRecipesPath = path.join(repoRoot, "assets/data/sfx_recipes.json");
const uiContractPath = path.join(repoRoot, "v2/tests/sim-oracle-tests/fixtures/ui_contract.json");
const primitivesPath = path.join(repoRoot, "v2/tests/sim-oracle-tests/fixtures/primitives_vectors.json");

function createTestAudioContext() {
  const ops = [];
  const makeParam = (name, initial = 1) => ({
    value: initial,
    ops: [],
    setValueAtTime(v, t) { this.value = v; this.ops.push({ op: "setValueAtTime", v, t }); ops.push({ name, op: "setValueAtTime", v, t }); },
    linearRampToValueAtTime(v, t) { this.value = v; this.ops.push({ op: "linearRamp", v, t }); ops.push({ name, op: "linearRamp", v, t }); },
    setTargetAtTime(v, t, tc) { this.value = v; this.ops.push({ op: "setTarget", v, t, tc }); ops.push({ name, op: "setTarget", v, t, tc }); },
    cancelScheduledValues(t) { this.ops.push({ op: "cancelScheduled", t }); ops.push({ name, op: "cancelScheduled", t }); },
    cancelAndHoldAtTime(t) { this.ops.push({ op: "cancelAndHold", t }); ops.push({ name, op: "cancelAndHold", t }); },
  });
  let seq = 0;
  return {
    currentTime: 10.0, state: "running", ops, gainNodes: [], compressors: [],
    destination: { id: "destination", connect() {}, disconnect() {} },
    createGain() {
      const id = `gain_${seq++}`;
      const node = { id, connectedTo: [], gain: makeParam(`${id}.gain`, 1), connect(d) { this.connectedTo.push(d); }, disconnect() {} };
      this.gainNodes.push(node);
      return node;
    },
    createDynamicsCompressor() {
      const id = `comp_${seq++}`;
      const node = {
        id, connectedTo: [],
        threshold: makeParam(`${id}.threshold`, -24), knee: makeParam(`${id}.knee`, 30),
        ratio: makeParam(`${id}.ratio`, 12), attack: makeParam(`${id}.attack`, 0.003),
        release: makeParam(`${id}.release`, 0.25),
        connect(d) { this.connectedTo.push(d); }, disconnect() {},
      };
      this.compressors.push(node);
      return node;
    },
    async resume() { this.state = "running"; },
    async suspend() { this.state = "suspended"; },
    async close() { this.state = "closed"; },
  };
}

function createTestStreamDeck() {
  return {
    src: "", loop: false, paused: true, currentTime: 0, duration: 180, volume: 1, fadeLog: [], onEnded: null,
    async play() { this.paused = false; },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; this.src = ""; },
    setGain(gain, fadeSec) { this.volume = gain; this.fadeLog.push({ gain, fadeSec }); },
    dispose() { this.onEnded = null; this.stop(); },
  };
}

function testPoParserSyntax() {
  const sample = [
    'msgid ""', 'msgstr ""', '"Language: en\\n"', '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"', "",
    "# comment", 'msgctxt "realm_layer"', 'msgid "layer.label"',
    'msgstr "Line 1\\n"', '"Line 2\\t\\"quoted\\" \\\\ end"', "",
    'msgid "items.count"', 'msgid_plural "items.count.plural"',
    'msgstr[0] "{n} item"', 'msgstr[1] "{n} items"',
  ].join("\n");
  const cat = parsePo(sample);
  assert.equal(cat.language, "en");
  assert.equal(cat.pluralForms.nplurals, 2);
  assert.equal(cat.count, 2);
  assert.equal(cat.msgctxtCount, 1);
  assert.equal(cat.pluralCount, 1);
  assert.equal(cat.missingCount, 0);
  assert.equal(cat.entries.get("realm_layer\u0004layer.label").msgstr, 'Line 1\nLine 2\t"quoted" \\ end');
  assert.deepEqual([...cat.entries.get("items.count").msgstrPlural], ["{n} item", "{n} items"]);
  assert.throws(() => parsePo('msgid "dup"\nmsgstr "a"\n\nmsgid "dup"\nmsgstr "b"\n'), /duplicate entry/);
  const distinct = parsePo('msgctxt "a"\nmsgid "same"\nmsgstr "A"\n\nmsgctxt "b"\nmsgid "same"\nmsgstr "B"\n');
  assert.equal(distinct.count, 2);
  assert.equal(distinct.msgctxtCount, 2);
  console.log("[PASS] po_parser syntax, escapes, multiline, duplicates");
}

function testRealL10nCatalogs() {
  const contract = JSON.parse(fs.readFileSync(uiContractPath, "utf8"));
  const enSrc = fs.readFileSync(path.join(poDir, "en.po"), "utf8");
  const viSrc = fs.readFileSync(path.join(poDir, "vi.po"), "utf8");
  const zhSrc = fs.readFileSync(path.join(poDir, "zh_CN.po"), "utf8");
  const enCat = parsePo(enSrc);
  const viCat = parsePo(viSrc);
  const zhCat = parsePo(zhSrc);

  assert.ok(enCat.count >= contract.l10n.en.total_entries);
  // +18 Living Fighters keys (8784) + 31 T-118 missing map/tooltip/hud/common keys (8815).
  assert.equal(enCat.count, 8815);
  assert.equal(enCat.missingCount, 0);
  assert.equal(enCat.msgctxtCount, 19);
  assert.equal(enCat.pluralCount, 6);

  assert.ok(viCat.count >= contract.l10n.vi.total_entries);
  assert.equal(viCat.count, enCat.count);
  assert.equal(viCat.missingCount, 0);
  assert.equal(viCat.msgctxtCount, 19);
  assert.equal(viCat.pluralCount, 6);
  const viDiff = validateCatalogAgainstBase(viCat, enCat);
  assert.equal(viDiff.missingVsBase.length, 0);
  assert.equal(viDiff.extraVsBase.length, 0);

  assert.equal(zhCat.count, contract.l10n.zh_CN.total_entries);
  assert.equal(zhCat.count, 5012);
  assert.equal(zhCat.missingCount, 0);
  assert.equal(zhCat.msgctxtCount, 19);
  assert.equal(zhCat.pluralCount, 6);
  const zhDiff = validateCatalogAgainstBase(zhCat, enCat);
  assert.equal(zhDiff.missingVsBase.length, enCat.count - zhCat.count);
  assert.equal(zhDiff.extraVsBase.length, 0);

  const store = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
  store.registerPoSource("en", enSrc);
  store.registerPoSource("vi", viSrc);
  store.registerPoSource("zh_CN", zhSrc);

  const t0 = performance.now(); store.setLocale("en"); const enMs = performance.now() - t0;
  const t1 = performance.now(); store.setLocale("vi"); const viMs = performance.now() - t1;
  const t2 = performance.now(); store.setLocale("zh_CN"); const zhMs = performance.now() - t2;
  const t3 = performance.now();
  store.setLocale("en"); store.setLocale("vi"); store.setLocale("zh_CN");
  const warmMs = performance.now() - t3;
  assert.ok(warmMs < 50, `warm locale switch too slow: ${warmMs} ms`);

  for (const entry of enCat.entries.values()) {
    const out = entry.msgidPlural !== null
      ? store.tn(entry.msgid, 2, { n: 2 }, entry.ctx)
      : store.t(entry.msgid, {}, entry.ctx);
    assert.ok(!out.startsWith("[MISSING:"), `zh_CN leaked missing marker for ${entry.ctx}|${entry.msgid}`);
  }
  assert.equal(store.tn("cal.seasons_away", 3), "还有 3 季");
  assert.ok(!store.tn("cal.seasons_away", 3).includes("{n}"));

  store.setLocale("en");
  assert.equal(store.pluralIndex("en", 1), 0);
  assert.equal(store.pluralIndex("en", -1), 0);
  assert.equal(store.pluralIndex("en", 0), 1);
  assert.equal(store.pluralIndex("en", 1.4), 1);
  assert.equal(store.pluralIndex("en", 2), 1);
  assert.equal(store.tn("cal.seasons_away", 1), "1 season away");
  assert.equal(store.tn("cal.seasons_away", 1.4), "1.4 seasons away");
  assert.equal(store.tn("ui.abode.material", 1.4), "1.4 materials");
  assert.equal(store.tn("ui.dao_do.point", 1.0), "1 point");
  assert.equal(store.tn("ui.dao_do.point", 1.0001), "1.0001 points");
  assert.equal(substituteTokens("{a} -> {b}", { a: "{b}", b: "SAFE" }), "{b} -> SAFE");
  assert.equal(substituteTokens("keep {unknown} {a}", { a: "X" }), "keep {unknown} X");
  assert.equal(store.t("layer.label", { n: 3 }, "realm_layer"), "Qi Refining Layer 3");

  store.setLocale("vi");
  assert.equal(store.pluralIndex("vi", 1), 0);
  assert.equal(store.pluralIndex("vi", 1.4), 0);
  assert.equal(store.tn("cal.seasons_away", 1.4), "Còn 1.4 mùa");

  const pseudo = pseudoTransform("Read [i]{name}[/i] in [[linh_thach|spirit stones]] or [[dao]]", 0.4);
  assert.ok(pseudo.startsWith("««") && pseudo.endsWith("»»"));
  assert.ok(pseudo.includes("{name}") && pseudo.includes("[i]") && pseudo.includes("[/i]"));
  assert.ok(pseudo.includes("[[linh_thach|") && pseudo.includes("[[dao]]"));
  assert.ok(!pseudo.includes("spirit stones"));
  assert.equal(pseudoTransform("[MISSING:foo]"), "[MISSING:foo]");

  store.setLocale(PSEUDO_LOCALE);
  const pOut = store.tn("cal.seasons_away", 5);
  assert.ok(pOut.startsWith("««") && pOut.endsWith("»»") && pOut.includes("5") && !pOut.includes("{n}"));
  const pUi = store.t("ui.audio.player_title");
  assert.ok(pUi.startsWith("««") && pUi.endsWith("»»"));

  console.log(`[PASS] Real PO catalogs: en=${enCat.count}, vi=${viCat.count}, zh_CN=${zhCat.count} (ms: en=${enMs.toFixed(1)}, vi=${viMs.toFixed(1)}, zh=${zhMs.toFixed(1)}, warm=${warmMs.toFixed(2)})`);
}

function testMarkupParser() {
  const ast = parseMarkup("Spend [[linh_thach|spirit stones]] for [i]calm [[dao|Way]][/i] and [[tu_vi]] <script>x</script>");
  assert.equal(ast.length, 7);
  assert.deepEqual(ast[0], { kind: "text", text: "Spend " });
  assert.deepEqual(ast[1], { kind: "link", key: "linh_thach", shown: "spirit stones" });
  assert.deepEqual(ast[2], { kind: "text", text: " for " });
  assert.equal(ast[3].kind, "italic");
  assert.deepEqual(ast[3].children, [{ kind: "text", text: "calm " }, { kind: "link", key: "dao", shown: "Way" }]);
  assert.deepEqual(ast[4], { kind: "text", text: " and " });
  assert.deepEqual(ast[5], { kind: "link", key: "tu_vi", shown: "tu_vi" });
  assert.deepEqual(ast[6], { kind: "text", text: " <script>x</script>" });
  assert.equal(stripMarkup("[[a|Alpha]] [i]beta[/i] [unclosed [[bad"), "Alpha beta [unclosed [[bad");
  assert.deepEqual(extractMarkupLinks(ast).map((n) => n.key), ["linh_thach", "dao", "tu_vi"]);
  console.log("[PASS] markup.ts safe AST parser (links, [i], nested, literal HTML)");
}

function testTextNormParity() {
  const vectors = JSON.parse(fs.readFileSync(primitivesPath, "utf8")).text_norm;
  assert.equal(vectors.fold_cases.length, 60);
  for (const c of vectors.fold_cases) {
    assert.equal(toNfc(c.input), c.to_nfc, `toNfc mismatch on ${c.id}`);
    assert.equal(fold(c.input), c.fold, `fold mismatch on ${c.id}`);
    assert.equal(isWindowsReserved(c.input), c.is_windows_reserved, `isWindowsReserved mismatch on ${c.id}`);
  }
  assert.equal(vectors.safe_slot_stem_cases.length, 45);
  for (const c of vectors.safe_slot_stem_cases) {
    assert.equal(safeSlotStem(c.input, c.max_bytes), c.stem, `safeSlotStem mismatch on ${c.id}`);
  }
  console.log("[PASS] text_norm.ts parity: 60/60 fold_cases + 45/45 safe_slot_stem_cases");
}

function testInputGuards() {
  let blurred = 0, prevented = 0, cancelled = 0;
  const inputEl = { tagName: "INPUT", blur() { blurred += 1; } };
  const textareaEl = { tagName: "TEXTAREA", blur() {} };
  const editableEl = { tagName: "DIV", isContentEditable: true, blur() {} };
  const divEl = { tagName: "DIV" };

  assert.equal(isImeComposingEvent({ isComposing: true }), true);
  assert.equal(isImeComposingEvent({ keyCode: 229 }), true);
  assert.equal(isImeComposingEvent({ key: "a", keyCode: 65 }), false);
  assert.equal(isTextInputActive({ key: "a" }, inputEl), true);
  assert.equal(isTextInputActive({ key: "a" }, textareaEl), true);
  assert.equal(isTextInputActive({ key: "a" }, editableEl), true);
  assert.equal(isTextInputActive({ key: "a" }, divEl), false);
  assert.equal(isTextInputActive({ isComposing: true }, divEl), true);
  assert.equal(isTextInputActive({ keyCode: 229 }, divEl), true);

  assert.equal(shouldSuppressHotkey({ key: "m" }, inputEl), true);
  assert.equal(shouldSuppressHotkey({ key: "Escape" }, inputEl), false);
  assert.equal(shouldSuppressHotkey({ key: "k", ctrlKey: true, altKey: true }, inputEl), false);
  assert.equal(shouldSuppressHotkey({ key: "k", ctrlKey: true, altKey: true, isComposing: true }, divEl), true);
  assert.equal(shouldSuppressHotkey({ key: "m" }, divEl), false);

  // Mid-IME composition: cancel preedit without ripping focus (`RC608-P1-04`).
  const consumedComposing = handleEscapeBlurFirst(
    { key: "Escape", isComposing: true, preventDefault() { prevented += 1; } },
    inputEl,
    () => { cancelled += 1; },
  );
  assert.equal(consumedComposing, true);
  assert.equal(blurred, 0);
  assert.equal(prevented, 0);
  assert.equal(cancelled, 1);

  // Non-composing Escape blurs the text input and prevents default.
  const consumedBlur = handleEscapeBlurFirst(
    { key: "Escape", isComposing: false, preventDefault() { prevented += 1; } },
    inputEl,
    () => { cancelled += 1; },
  );
  assert.equal(consumedBlur, true);
  assert.equal(blurred, 1);
  assert.equal(prevented, 1);
  assert.equal(handleEscapeBlurFirst({ key: "Escape" }, divEl), false);
  console.log("[PASS] input_guards.ts IME/Unikey suppression & first-Esc blur");
}

function testAudioBusEngine() {
  assert.equal(percentToDb(0), -80);
  assert.equal(percentToDb(100), 0);
  assert.equal(dbToGain(-80), 0);
  assert.ok(Math.abs(dbToGain(-6) - 0.501187) < 0.001);

  const ctx = createTestAudioContext();
  const engine = new AudioBusEngine({
    context: ctx, autoAttachBrowserListeners: false,
    initialVolumes: { Master: 100, Music: 80, Ambience: 80, SFX: 80, UI: 80 },
  });
  const limiter = engine.getMasterLimiter();
  const glue = engine.getSfxGlueCompressor();
  assert.equal(limiter.threshold.value, -1.0);
  assert.equal(limiter.ratio.value, 20.0);
  assert.equal(limiter.attack.value, 0.001);
  assert.equal(limiter.release.value, 0.05);
  assert.equal(glue.threshold.value, -14.0);
  assert.equal(glue.ratio.value, 2.5);
  assert.equal(glue.attack.value, 0.008);
  assert.equal(glue.release.value, 0.16);

  engine.duckMusic(-9.0, 1.0);
  assert.equal(engine.currentMusicDuckDb(), -9.0);
  engine.stepDuck(0.6);
  assert.equal(engine.currentMusicDuckDb(), -9.0);
  engine.stepDuck(0.2);
  assert.ok(Math.abs(engine.currentMusicDuckDb() - -4.5) < 1e-6);
  engine.stepDuck(0.25);
  assert.equal(engine.currentMusicDuckDb(), 0);

  const p = ctx.gainNodes[0].gain;
  p.ops.length = 0;
  scheduleGainTarget(p, 12.5, 0.5, 0.2, "target");
  assert.equal(p.ops[0].op, "cancelAndHold");
  assert.equal(p.ops[1].op, "setTarget");
  assert.equal(engine.snapshot().Master.mute, false);
  engine.setMasterMute(true);
  assert.equal(engine.snapshot().Master.mute, true);
  assert.equal(engine.snapshot().Master.gain, 0);
  engine.dispose();
  console.log("[PASS] AudioBusEngine 5-bus graph, limiter/glue, click-free ducking");
}

function testMusicAndAmbienceDirectors() {
  const cfg = parseAudioConfig(JSON.parse(fs.readFileSync(audioConfigPath, "utf8")));
  assert.equal(Object.keys(cfg.music.pools).length, 9);
  assert.equal(Object.keys(cfg.ambience.pools).length, 5);
  assert.equal(cfg.music.defaultMinRepeatGap, 5);
  assert.equal(cfg.sfx.poolSize, 8);
  assert.equal(cfg.ui.poolSize, 4);

  const ctx = createTestAudioContext();
  const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
  const decks = [];
  const director = new MusicDirector({
    config: cfg, engine, rng: createPrivateRng(42), useTimers: false,
    deckFactory: (bus, slot) => { const d = createTestStreamDeck(); d.bus = bus; d.slot = slot; decks.push(d); return d; },
  });
  assert.equal(decks.length, 2);
  assert.equal(director.selectActivePool({ inMenu: true, inFight: true }), "menu");
  assert.equal(director.selectActivePool({ specialEvent: true, inTribulation: true }), "event_special");
  assert.equal(director.selectActivePool({ inTribulation: true, atWar: true }), "tribulation");
  assert.equal(director.selectActivePool({ inCalamity: true, atWar: true }), "calamity");
  assert.equal(director.selectActivePool({ atWar: true }), "war");

  const peaceTracks = director.tracksForPool("map_peace");
  assert.ok(peaceTracks.length >= 10);
  const recent = [];
  for (let i = 0; i < 200; i += 1) {
    const tr = director.pickNextTrack("map_peace");
    assert.ok(tr !== null && !recent.includes(tr.id), `repeat within gap=5 at ${i}`);
    recent.push(tr.id);
    if (recent.length > 5) recent.shift();
  }

  assert.equal(director.evaluateContext({}).action, "switch_immediate");
  assert.ok(director.state().currentTrack !== null);
  director.setSimulatedRemainingSec(25);
  assert.equal(director.evaluateContext({ atWar: true }).action, "defer_until_end");
  director.setSimulatedRemainingSec(120);
  assert.equal(director.evaluateContext({ atWar: true }).action, "long_fade");
  assert.equal(director.evaluateContext({ inTribulation: true }).action, "interrupt_fade");
  assert.equal(director.state().activePool, "tribulation");

  director.notifyTrackEnded();
  assert.equal(director.state().currentTrack, null);
  assert.equal(director.state().inSilenceGap, true);
  assert.equal(director.displayTrackTitle("en"), "");

  assert.equal(director.triggerSpecialStinger("dawn_of_a_new_realm", 0), true);
  assert.equal(director.state().activePool, "event_special");
  assert.equal(director.state().currentTrack.id, "dawn_of_a_new_realm");
  assert.equal(director.displayTrackTitle("vi"), "Tân Cảnh Sơ Khai");
  director.dispose();

  assert.equal(resolveAmbiencePool({ onTitleScreen: true }), "");
  assert.equal(resolveAmbiencePool({ inTribulation: true }), "tribulation_storm");
  assert.equal(resolveAmbiencePool({ inAbode: true }), "abode_sanctum");
  assert.equal(resolveAmbiencePool({ inMarket: true }), "market_auction");
  assert.equal(resolveAmbiencePool({ placeName: "Thánh Thành" }), "map_default");
  assert.equal(resolveAmbiencePool({ placeName: "Hall of Justice" }), "map_default");
  assert.equal(resolveAmbiencePool({ placeName: "Băng Cốc" }), "winter_peaks");
  assert.equal(resolveAmbiencePool({ biome: "snow ridge" }), "winter_peaks");
  assert.equal(resolveAmbiencePool({ season: 3 }), "winter_peaks");

  const amb = new AmbienceDirector({
    config: cfg, engine, rng: createPrivateRng(99), deckFactory: () => createTestStreamDeck(),
    poolFiles: { map_default: ["res://assets/audio/ambience/map_default/a.ogg", "res://assets/audio/ambience/map_default/b.ogg"] },
  });
  assert.equal(amb.setAmbience("map_default"), true);
  assert.equal(amb.stepRotation(119), false);
  assert.equal(amb.stepRotation(2), true);
  assert.equal(amb.getRotationCount(), 1);
  amb.setFightDuck(true, 0.01); assert.equal(engine.currentAmbienceDuckDb(), -6);
  amb.setFightDuck(false, 0.01); assert.equal(engine.currentAmbienceDuckDb(), 0);
  amb.dispose();
  engine.dispose();
  console.log("[PASS] MusicDirector (9 pools, gap=5, crossfades) & AmbienceDirector (5 pools, 120s, -6 dB)");
}

function testSfxLruAndCombatMixer() {
  const cfg = parseAudioConfig(JSON.parse(fs.readFileSync(audioConfigPath, "utf8")));
  const recipes = parseSfxRecipes(JSON.parse(fs.readFileSync(sfxRecipesPath, "utf8")));
  assert.equal(Object.keys(recipes.arts).length, 668);
  assert.equal(Object.keys(recipes.wards).length, 57);
  assert.equal(Object.keys(recipes.special).length, 8);
  assert.equal(Object.keys(recipes.companions).length, 26);

  const cache = new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
  const makeBuf = (samples) => ({ length: samples, numberOfChannels: 2, duration: 1 });
  assert.equal(cache.set("oversize", makeBuf(1024 * 1024)), false);
  assert.equal(cache.set("a", makeBuf(256 * 1024)), true);
  assert.equal(cache.set("b", makeBuf(256 * 1024)), true);
  assert.equal(cache.set("c", makeBuf(256 * 1024)), true);
  cache.get("a");
  assert.equal(cache.set("d", makeBuf(256 * 1024)), true);
  assert.ok(cache.getBytesUsed() <= SFX_CACHE_MAX_BYTES);
  assert.deepEqual([...cache.keysOldestFirst()], ["c", "a", "d"]);
  assert.equal(cache.stats().evictions, 1);

  const sfxPool = new VoicePool(SFX_VOICE_CAP);
  for (let i = 0; i < 15; i += 1) {
    sfxPool.acquire(10 + i, { remainingSec: 1, key: `k${i}`, role: "sfx", stem: `s${i}`, pitchScale: 1, gainDb: 0, lowpassHz: 0 });
  }
  assert.equal(sfxPool.activeCount(), 8);
  const uiPool = new VoicePool(UI_VOICE_CAP);
  for (let i = 0; i < 9; i += 1) {
    uiPool.acquire(10, { remainingSec: 1, key: `u${i}`, role: "ui", stem: `u${i}`, pitchScale: 1, gainDb: 0, lowpassHz: 0 });
  }
  assert.equal(uiPool.activeCount(), 4);

  const router = new AudioCueRouter(cfg, { cache, rng: createPrivateRng(7) });
  const r1 = router.playUi("button_click");
  assert.equal(r1.played, true);
  assert.equal(r1.virtualVoice, true);
  assert.equal(router.playUi("button_click").reason, "cooldown");
  router.step(0.04);
  assert.equal(router.playUi("button_click").played, true);

  const ctx = createTestAudioContext();
  const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
  const mixer = new CombatSfxMixer({ recipes, engine, cache, rng: createPrivateRng(12345), cooldownMs: 50 });
  const artIds = Object.keys(recipes.arts);
  const fourLayerId = artIds.find((id) => recipes.arts[id].layers.length === 4);
  assert.ok(fourLayerId !== undefined);
  const art1x = mixer.playArt(fourLayerId);
  assert.equal(art1x.played, true);
  assert.equal(art1x.layersScheduled, 4);
  assert.equal(art1x.virtualVoice, true);
  recipes.arts[fourLayerId].layers.forEach((layer, idx) => {
    const ratio = art1x.pitchScales[idx] / layer.pitchScale;
    assert.ok(ratio >= 0.9699 && ratio <= 1.0301, `jitter out of ±3%: ${ratio}`);
  });
  assert.equal(mixer.playArt(fourLayerId).reason, "cooldown");

  mixer.step(0.06); mixer.setSpeed(2);
  const art2x = mixer.playArt(fourLayerId);
  assert.ok(art2x.scheduledDelaysMs[3] <= Math.ceil(art1x.scheduledDelaysMs[3] / 2) + 1);
  mixer.step(0.06); mixer.setSpeed(4);
  const art4x = mixer.playArt(fourLayerId);
  assert.ok(art4x.scheduledDelaysMs[3] <= Math.ceil(art1x.scheduledDelaysMs[3] / 4) + 1);

  for (let i = 0; i < 20; i += 1) mixer.playArt(artIds[i]);
  assert.ok(mixer.voices.activeCount() <= COMBAT_VOICE_CAP);
  mixer.step(0.5);
  assert.ok(mixer.voices.activeCount() <= COMBAT_VOICE_CAP);

  mixer.stopAll(); mixer.setSpeed(1);
  assert.equal(mixer.playArt("tribulation_strike").duckDb, -9.0);
  assert.equal(engine.currentMusicDuckDb(), -9.0);

  mixer.setScrubbing(true);
  assert.equal(mixer.voices.activeCount(), 0);
  assert.equal(mixer.pendingLayerCount(), 0);
  assert.equal(engine.currentMusicDuckDb(), 0);
  assert.equal(mixer.playArt("tribulation_strike").reason, "scrubbing");

  mixer.setScrubbing(false); mixer.setSpeed(4);
  assert.equal(mixer.playArt("tribulation_strike").duckDb, -2.0);
  assert.equal(engine.currentMusicDuckDb(), -2.0);
  engine.dispose();
  console.log("[PASS] SFX LRU (<=6 MiB), VoicePool (8/4/6), AudioCueRouter, CombatSfxMixer (4-layer, ±3%, ducking, scrub)");
}

try {
  testPoParserSyntax();
  testRealL10nCatalogs();
  testMarkupParser();
  testTextNormParity();
  testInputGuards();
  testAudioBusEngine();
  testMusicAndAmbienceDirectors();
  testSfxLruAndCombatMixer();
  console.log("[PASS] All Lane 2D l10n, IME, and 5-bus Web Audio unit tests passed.");
} catch (err) {
  console.error("[FAIL]", err);
  process.exit(1);
}
