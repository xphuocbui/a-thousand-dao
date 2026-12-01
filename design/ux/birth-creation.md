# UX Spec: Birth & Succession Destiny Perk Picker (*Thiên Mệnh*)

> **Status**: **Approved (m2-pe-006 Concise Implementation Spec)**
> **Author**: Antigravity (`ux-designer` + `godot-specialist`)
> **Last Updated**: 2026-12-01
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial, touch None
> **Accessibility Tier**: Standard + Reduced Motion + Godot 4.7.1 AccessKit live regions (`AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`)
> **Related ADRs**: `ADR-0005`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`
> **GDDs**: `design/gdd/progression-edges.md` (`#11`, Rules 4, 8c–d, `PE-B01..PE-B03`, `AC-PE-08`, `AC-PE-10a`, `AC-PE-10b`), `design/gdd/codex-karmic-carryover.md` (`#12`, Rules 5–6)
> **Built**: `src/ui/windows/perk_picker_overlay.gd` (`PerkPickerOverlay`), `src/ui/windows/game_menu.gd`, `src/ui/windows/succession_screen.gd`, `src/ui/windows/character_window.gd`, `src/ui/greybox/map_screen.gd`

---

## 1. Purpose & Player Need

Every protagonist life — at initial Birth or after Continue-mode Succession (Heir or Rebirth) — begins by choosing one **Destiny Perk (*Thiên Mệnh*)** from the rolled offer before the first season begins. The picker restores genuine player agency without allowing save-scum rerolling:
- **Birth — Fated (*Thiên Định*)**: Choose `1` of **`3`** distinct rolled cards.
- **Birth — Self-made (*Tự Định*)**: Choose `1` of all **`8`** catalogue cards in stable order.
- **Continue Succession (Heir or Rebirth)**: Choose `1` of **`min(unheld, 3 + perk_extra)`** distinct unheld cards (or all unheld cards in Self-made). Already-held heir perks are never re-offered and are summarized in the header; when `unheld == 0`, the picker skips cleanly.
- **Reload-Safe Resume**: Saving and reloading while a pick is pending reopens the exact persisted `pending_perk_offer` immediately on load with an explicit resume banner and zero reroll.

---

## 2. Entry, Exit & `EscRouter` Contract

| Trigger | Context (`pending_perk_context`) | Resume Banner | Behavior |
|---|---|---|---|
| `GameMenu` New Game (`defer_perk_pick: true`) | `"birth"` | Hidden | Opens immediately after world generation finishes if `pending_blocker().kind == "perk_pick"` |
| `SuccessionScreen` Heir / Rebirth (`defer_perk_pick: true`) | `"heir"` or `"rebirth"` | Hidden | Opens immediately after `succeed_heir` / `succeed_rebirth` succeeds; skipped cleanly if `unheld == 0` (`pending_perk_offer == []`) |
| `MapScreen._on_load_done()` | Persisted (`"birth"` / `"heir"` / `"rebirth"`) | **Visible** | Reopens immediately when `session.pending_blocker().kind == "perk_pick"`, restoring the exact saved offer with zero reroll |
| Confirming a selected card (`commit_perk(perk_id)`) | Cleared (`""`) | — | Dispatches `session.run(session.commit_perk.bind(perk_id))` off-thread via `BackgroundCall`, calls `TooltipLayer.close_all()`, routes `newly_earned_achievements` into `consume_newly_earned_achievements()`, closes overlay, refreshes HUD/`TurnController`, and unlocks normal play |

**`EscRouter` Unwind Precedence (when `PerkPickerOverlay` is open)**:
1. Active text input / Vietnamese IME composition (`FEATURE_IME`-guarded) → cancel/blur text input.
2. Open `TooltipLayer` chain (`_tips.is_open()`) → `EscRouter.pick()` returns `"tooltip"` → `_tips.close_top()`.
3. No tooltip open → `EscRouter.pick({"modal_open": true, ...})` returns `"modal"` → opens `GameMenu` so the player can **Save** (for reload-safe resume), Load, adjust Settings, or Quit without illegally bypassing the mandatory perk pick. Closing `GameMenu` returns focus to `PerkPickerOverlay`.

---

## 3. Layout Specification & Dual-Resolution Geometry

Rendered as a Z7 centred modal (`WindowPanel`, carved hardwood & antique-brass frame over `_dim` scrim) constrained strictly inside the HUD safe corridor (`y >= 76 px` below Z1 top bar, `y <= viewport_h - 68 px` above Z4 bottom bar; zero overlap with Z1–Z5).

```text
+------------------------------------------------------------------------------+
|  CHOOSE YOUR DESTINY PERK (THIÊN MỆNH)             [Fated · 3 offered]       |  Header
|  Lâm Phong · Luyện Khí · Tán tu                                              |  Subtitle (+ held perks for Heir)
|  [!] Resumed saved Destiny Perk offer — original rolled options preserved.   |  Resume Banner (reload only)
|------------------------------------------------------------------------------|
|  +----------------------+  +----------------------+  +--------------------+  |
|  | Đạo Cốt Thiên Sinh   |  | Bất Diệt Đạo Tâm     |  | Tổ Truyền Linh Điền|  |  Card Grid:
|  | [Selected ✓]         |  |                      |  |                    |  |   3 cols (3..6 cards)
|  | • +12% Breakthrough  |  | • Safe failure       |  | • +1 Field plot    |  |   4 cols (7..8 cards)
|  |   (pill attempts)    |  | • +10 Dao heart      |  | • +40% Herb growth |  |  ScrollContainer:
|  |                      |  |                      |  |                    |  |   SCROLL_MODE_SHOW_NEVER
|  | Born with Dao bones: |  | An unbreakable heart:|  | An ancestral spirit|  |   (never horizontal bar)
|  | every breakthrough   |  | failed breakthrough  |  | field: one more    |  |
|  | comes easier.        |  | costs no tu vi...    |  | plot, herbs age... |  |
|  +----------------------+  +----------------------+  +--------------------+  |
|------------------------------------------------------------------------------|
|  Selected: Đạo Cốt Thiên Sinh  (Q/F2 inspect · Enter confirm · Esc menu)     |  Live status (LIVE_POLITE)
|  [Game Menu (Esc)]                              [Confirm Destiny Perk ✓]     |  Pinned Footer Bar
+------------------------------------------------------------------------------+
```

- **Width Bounds**: `min(1160, viewport_w - 80)` for `7..8` cards (`4` columns); `min(1060, viewport_w - 80)` for `1..6` cards (`3` columns, or `min(count, 3)` when `< 3`).
- **Height Bounds**: Clamped strictly to `viewport_h - 148 px` (`<= 572 px` at `1280×720`, `<= 932 px` at `1920×1080`). Card body sits in a `ScrollContainer` with `horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER` and styled antique-brass vertical scrollbar (only active when 6–8 cards exceed the 720p corridor).
- **Typography & Contrast**: Carved parchment cards (`#E3D4AE` / `#D9C9A3`) with dark ink (`#2B2118`, contrast `> 10:1`), antique-brass default borders (`#7A5C38`), cinnabar `3 px` selected borders (`#84191B`), and `>= 14 px` secondary / `>= 15 px` body text.

---

## 4. Interaction, Keyboard/Gamepad & Accessibility

- **Focus Trap**: `Tab` / `Shift+Tab` wraps cleanly across visible perk cards, `[Game Menu]`, and `[Confirm Destiny Perk]`. Opening focuses the first card.
- **Grid Navigation**: `Left` / `Right` / `Up` / `Down` (and Gamepad D-pad) step focus directly across the card grid by column count.
- **Selection & Commit**: Clicking or pressing `Enter` / `Space` (Gamepad `A`) on a card selects it and updates the `AccessibilityServer.LIVE_POLITE` status bar; clicking or pressing `Enter` on `[Confirm Destiny Perk]` emits `perk_confirmed(perk_id)` (disabled until a card is selected or while busy).
- **Structured Tooltips (`ADR-0005`)**: Every card and button registers its tooltip exclusively via `TooltipLayer.set_tip()` (zero built-in `tooltip_text`). Pressing `Q` / `F2` opens the focused card's locked tooltip detailing exact stat modifiers, birth effects, and cross-system rules (e.g., outside `q_extras_ceiling_pp`, curve note, Q1 three-channel `co_duyen_pct`).
- **Godot 4.7.1 Accessibility Guards**:
  - `Control.accessibility_live` uses `AccessibilityServer.LIVE_POLITE` (selection/resume) and `AccessibilityServer.LIVE_ASSERTIVE` (refusal/error).
  - Any `DisplayServer.accessibility_*()` query compares strictly against `== 1` (never GDScript truthiness).
  - Reduced Motion (`reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1`) disables hover transform nudges (`offset_transform_*`).
  - Text-input guards check `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` before reading `ime_get_text()`.

---

## 5. Character Sheet *Fate & life* Tab & Breakthrough Breakdown Delta

Extends `design/ux/character-sheet.md` (*Fate & life* tab and *Overview -> Bottleneck*):
1. **Fate Inset (`_build_fate`)**:
   - When `fate.edge_on == true` and `is_player == true` at realms `r ∈ {0..3}`:
     - **Protagonist gate bonus**: Displays `+18 pp` (QR) / `+9 pp` (FE) / `+2 pp` (CF) / `+4 pp` (NS) for the next pill breakthrough, with `TooltipLayer.set_tip()` explaining `"Thiên mệnh: nhân vật chính"` outside `q_extras_ceiling_pp`.
     - **Fortuitous encounters (*Cơ duyên*)**: Displays `<co_duyen_left> / <co_duyen_limit>` remaining in the current realm (e.g. `3 / 3`), with `TooltipLayer.set_tip()` explaining grant-time consumption.
   - At `r = 4` (Deity Transformation, `gate_bonus_pp == 0` and `co_duyen_limit == 0`), on any NPC sheet (`is_player == false`), or on `edge == false` runs (`edge_on == false`): both protagonist rows are **omitted**.
2. **Breakthrough Preview Tooltip (`BreakthroughAttemptRow`)**:
   - Renders strictly from structured `Breakdown.to_dict().steps` via `TooltipLayer.set_tip()` (never `Breakdown._fmt()` or `Breakdown.lines()`), preserving itemized per-source `KIND_PERK` rows (`"Thiên mệnh: <perk name>"` and `"Thiên mệnh: nhân vật chính"`) alongside pill base, extras ceiling, failure insight, *Phá Cảnh Phù*, heavenly suppression, and bounds clamp.
