# UX Spec: Market, Pavilion, Barter & Auction House (Phường Thị, Vạn Bảo Lâu, Đổi Chác & Đấu Giá Hội)

> **Template**: UX Spec
> **Status**: **Approved 2026-11-30** *(independent Round 2 `/ux-review`: 0 blockers, 1 non-blocking advisory; 13/13 Round 1 issues closed; updated 2026-12-04 for backgroundless raw trade-good cutouts, `MarketWorldEconomyBtn`, and underlined cinnabar `Breakdown` term)*
> **Author**: ux-designer
> **Last Updated**: 2026-12-04
> **Journey Phase(s)**: Mid-Season Free Actions — Settlement Market Trading, Treasure Pavilion Appraisal & Pawn/Showcase, Direct NPC Barter, Staggered Auction Consignment & Live Turn-Stepped Bidding, Post-Auction Claim Pickup
> **Screen / Flow Name**: `MarketWindow` (Z6 Side Panel, width `0.62`) · `BarterWindow` (Z6 Side Panel, width `0.62`) · `AuctionHouse` (`FullScreenHost`)
> **Platform Target**: PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)
> **Accessibility Tier**: Standard (committed — `design/accessibility-requirements.md`; includes Reduced Motion and AccessKit menu/panel screen-reader support)
> **Source GDD**: `design/gdd/market.md` (#20)
> **Related ADRs**: ADR-0005, ADR-0006, ADR-0010, ADR-0011, ADR-0013, ADR-0014
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/inventory.md`, `design/ux/character-sheet.md`, `design/ux/province-panel.md`, `design/ux/game-menu.md`, `design/accessibility-requirements.md`
> **Visual Direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§1–4, 7.10–7.16, 8.7) — *"The world is painted, the furniture is carved, the numbers are printed."*

---

## 1. Purpose & Player Need

**What player need does this screen serve?**

Cultivators arrive at settlements carrying harvested Spirit Herbs (linh thảo), mined ores, forged artifacts, Talisman Treasures (Phù Bảo), and surplus Cultivation Technique (Công Pháp) manuals — and needing supplies, par manuals, storage gear, or bespoke treasures to push their build forward. Ordinary village stalls trade countable commodities at transparent local prices, whereas high-tier treasures deserve dignified valuation without flat-priced grocery stickers or hidden math. This unified UX spec covers the player's entire trading journey across three tightly coordinated surfaces: **`MarketWindow`** (Tier-1 Market Stalls (Phường Thị), Tier-2 Treasure Pavilion Desk (Vạn Bảo Lâu), Periodic Auction (Đấu Giá Hội) schedule/consignment, and the settlement's Place Claim Box), **`BarterWindow`** (Tier-2 Direct NPC Barter (Đổi Chác / Dĩ Vật Dịch Vật) with face-to-face item exchange and Spirit Stone (linh thạch) balancing), and **`AuctionHouse`** (the live turn-stepped Great Seat (Đại Thành / Tiên Thành) and Trade City bidding floor). Every price factor, slippage curve, tariff, pool liquidity cap, appraisal term, escrow lock, and bid increment is printed in plain ink so the player makes informed 0-season trade decisions with zero surprise refusals and zero fear of accidental irreversible losses.

**The player goal (unambiguous arrival statement):**

> **The player arrives wanting to** inspect local prices and supply, buy or sell countable goods in bulk without losing money to hidden slippage or tariffs, liquidate or acquire rare Tier-2 treasures through the Treasure Pavilion (Vạn Bảo Lâu) or Direct NPC Barter (Đổi Chác), consign or bid on coveted lots at Periodic Auctions (Đấu Giá Hội), and safely collect won or returned auction items from the settlement's Place Claim Box — all within the current season without accidentally selling a Natal Treasure (Bổn Mạng Pháp Bảo), forfeiting a deposit, or hitting an unexplained refusal.

**The game goal:**

Enforce the Two-Tier Market split, single-integer Spirit Stone (linh thạch) conservation (`MoneyLedger`), uniform outbound refusal guards (`Embargoed`/`Closed`, `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, spent Phù Bảo, forbidden Secret Heritage (Chân Truyền) manuals), `ADR-0006` read-only `GameQuery` purity, and `ADR-0005` transparent `Breakdown` visibility while keeping all trading responsive inside `1280×720` and `1920×1080` layouts.

---

## 2. Player Context on Arrival

| Question | Answer |
|---|---|
| **What was the player just doing?** | Either (a) just arrived at a settlement with `place.market == true` via travel, teleport, blink, or season rollover and clicked the **Map area bubble**, **Place panel**, or **Places (`P`)** action; (b) inspected an NPC in `CharacterWindow` and clicked the **Trade** verb to open `BarterWindow`; or (c) clicked a non-blocking **Z1a Alert** announcing an open Periodic Auction (`S_abs == fire_season`) or waiting Place Claim Box lots. |
| **What is their emotional state?** | **Analytical & opportunistic** at Tier-1 stalls and the Treasure Pavilion (comparing prices, tariffs, and margins); **cautiously negotiating** in Direct NPC Barter (weighing what an elder values against personal surplus); **excited and high-stakes** on the live Auction House floor (watching rival elders bid from real purses and sect coffers, with zero real-time clock panic). |
| **What cognitive load are they carrying?** | **Moderate to high.** The player is simultaneously tracking Spirit Stone (linh thạch) balance (Plain or Graded `100×` display), cargo weight (`used / max`), local commons pool liquidity, per-class sell slippage, provenance resale caps (`0.55×`, `0.79×`, `0.80×`), Rule 18 par-manual availability, and active auction escrow (`reserved_listing_fee`). |
| **What information do they already have?** | Current settlement name and season from HUD Z1; personal Spirit Stone balance in the Z1 resource box; whether a blocking event is waiting (Look-only lock). They do **not** yet know exact local `p_loc`, raw pool stock, remaining seasonal Pawn allowance, counterparty mirror-duel valuation `V_npc`, or live auction bidder rosters. |
| **What are they most likely trying to do?** | 1. Sell looted or crafted goods / buy raw materials & consumables in bulk (`Buy` / `Sell` tabs). 2. Check for a missing Rule 18 guaranteed par manual at a Great Seat. 3. Instantly pawn off-build Tier-2 loot or browse curated Showcase curiosities (`Pavilion` tab). 4. Swap an unequipped treasure face-to-face with a warm/friendly NPC (`BarterWindow`). 5. Consign a treasure before `T−1`, attend an `"open"` season-`T` auction (`AuctionHouse`), or pick up Claim Box lots. |
| **What are they likely afraid of?** | Accidentally selling/pawning an unbound Natal Treasure and losing `natal_seasons`; losing spirit stones to a pool-shortfall cap without warning; forfeiting a `2%` auction deposit on an unbiddable over-cap reserve; buying a manual without realizing `market_bought` caps resale at `0.55×`; passing season `T` without realizing an `"open"` auction will auto-resolve; or losing won auction items when cargo is full. |

**Emotional design target for this screen:**

Deliberate, ledger-like clarity backed by carved-rosewood gravitas — the player should feel like a shrewd merchant-cultivator reading an audited trade book at a Great Seat pavilion, never rushed by timers and never ambushed by hidden math.

---

## 3. Navigation Position

### Screen Hierarchy

```text
Map Screen (HUD Z1–Z5 + Painted Continent Map)
  ├── WindowHost (HUD Z6 Side Panel with History — width 0.62, map stays live on right)
  │     ├── Places Panel (P) / Place Panel ("Open Market") / Map Area Bubble / Z1a Alert
  │     │     └── MarketWindow (kind: "market", subject: place_id, width: 0.62)
  │     │           ├── Tab: Buy (Tier-1 Stalls + Rule 18 Par Manuals)
  │     │           ├── Tab: Sell (Tier-1 Inventory + 3-Branch Phù Bảo Collector Card)
  │     │           ├── Tab: Pavilion (Tier-2 Vạn Bảo Lâu Showcase + Instant Pawn Desk)
  │     │           ├── Tab: Auctions (Staggered Calendar, Consign Lot, Attend, End-of-T Warning)
  │     │           └── Inline Claim Box Inset (toggled via status-bar "Claim (N)" pill; max 2-level nesting)
  │     │                 └── FullScreenHost ──► AuctionHouse (kind: "auction", subject: auction_id)
  │     │                                        (Z1 top bar stays visible; Z1a alerts tooltip-only; Back to map confirm)
  │     └── CharacterWindow (kind: "character" / "person", width: 0.62) ──► Interact Tab ──► [Trade]
  │           └── BarterWindow (kind: "barter", subject: npc_id, width: 0.62)
  │                 ├── Tab: Tier-1 Spare Goods (Formula G + clamped #30 haggle)
  │                 └── Tab: Tier-2 Barter Tray (Item-for-Item + Bidirectional Boot + Async Appraisal)
  └── TooltipLayer (ADR-0005 — above Z6, Z7, and FullScreenHost; max depth 5; Wiki fallback)
```

### Host & Modal Behavior

- **`MarketWindow` & `BarterWindow` (`WindowHost`, Z6 Side Panel with History):** Non-modal overlay occupying `0.62` of layout width (`ui_windows.json` `"widths": {"market": 0.62, "barter": 0.62}` — `794 px` at `1280×720`, `1,190 px` at `1920×1080`). The continent map remains visible and live to the right. Stepping Back/Forward (`Alt+←/→`, mouse buttons 4/5, frame `<` / `>` arrows) traverses `WindowHost`'s `history_max = 20` stack. Opening `BarterWindow` from `CharacterWindow` replaces the Z6 panel (pushing one history entry), honoring `interaction-patterns.md`'s **max 2-level nesting** rule.
- **Stale-History Read-Only Guard (`window_host.gd:222`):** Stepping Back in `WindowHost` to a departed settlement's `MarketWindow` displays a top read-only banner (`"Not at <Place> — read-only"`), disabling all mutating controls while preserving price and `Breakdown` inspection. Stepping Back to a moved or deceased NPC's `BarterWindow` displays `"<Name> moved away — read-only"` or `"<Name> is deceased — read-only"` with all trade controls disabled.
- **`AuctionHouse` (`FullScreenHost`):** Replaces the map and HUD Z2–Z6 while keeping the **Z1 top bar** (`hud.md:219`) visible so the player always sees purse and season. Z1a alerts stay visible centered below Z1 but **degrade to tooltip-only** for panel-bound alerts (`hud.md:221–222`); rival bidder names inside the floor are **tooltip-only** (hover / `Q` / `F2` / click-to-lock, **never** navigating to Z6). Entering the floor goes through `MarketWindow` emitting `action_requested("auction_enter", [auction_id])` so `MapScreen` guards entry via `BackgroundCall` (`GameSession.auction_enter`) before calling `FullScreenHost.open("auction", auction_id)`. Leaving via `← Back to map` or `Esc` while lots remain open invokes `FullScreenHost.request_back()` → `AuctionHouse.ask_leave()`, displaying an explicit **leave confirmation**: confirming dispatches `action_requested("auction_leave", [auction_id])` via `MapScreen`'s `BackgroundCall` (resolving all remaining lots immediately via NPC-only clearing using `MoneyLedger.new(db, player)` and logging outcomes in Season Summary) and emits `leave_decided(true)` once settled; cancelling emits `leave_decided(false)` and stays on the auction floor. Once the auction reaches **Auction Concluded**, `ask_leave()` returns `false` so `← Back to map` / `Esc` exits immediately without prompting.
- **Zero Dedicated Z2 Button / No `M` Hotkey:** `MarketWindow` has **no** dedicated Z2 window button and **no** `M` hotkey (avoiding clash with `hud.md:817` Map Modes).
- **`EscRouter` Integration (`src/ui/hud/esc_router.gd`):** Every `Esc` press (or gamepad `B`) performs **exactly one** step and is consumed. When `MarketWindow`, `BarterWindow`, or `AuctionHouse` holds focus, `EscRouter.pick()` routes to `"panel"` (or `FullScreenHost.escape()`), executing the exact **5-step internal `Esc` priority stack** before closing:
  1. Close top locked `TooltipLayer` panel (one level per press, returning focus to parent or source).
  2. Disarm armed `Confirm in place` prompt (restoring focus to the triggering action button).
  3. Collapse active inline chooser / inline Claim Box inset OR blur focused `Ctrl+F` Search `LineEdit` / numeric input (`Reserve`, `Custom Bid`, `Barter Boot`, respecting Vietnamese IME composition first).
  4. Deselect the currently selected item row in `MarketWindow` (returning focus to that row) or clear active tray highlight in `BarterWindow`.
  5. Close `MarketWindow` / `BarterWindow` (returning focus to opener via `WindowHost.close_panel()`) OR trigger `AuctionHouse`'s `← Back to map` leave confirmation (if bidding is still active; immediate exit if auction is concluded).

---

## 4. Entry & Exit Points

### Entry Table

| Trigger | Source Screen / State | Transition Type | Data Passed In | Notes |
|---|---|---|---|---|
| Click / Enter on **Market area bubble** | Map Screen (Region zoom, current settlement) | Slide-in Z6 (`motion_fast`, `150 ms`) | `place_id` (current location) | Opens `MarketWindow` on last-used tab (default `Buy`), search empty, saved category filter restored. At a distant settlement bubble, opens Focus Comparison for Travel instead (`hud.md` Map bubbles). |
| Click **"Open Market"** button | Place Panel (Z6) or Places Panel (`P`) row for current settlement | Replace Z6 panel (`WindowHost` history push) | `place_id` | Enabled when `place.market == true` and player is co-located; greyed with reason if `place.market == false` or not co-located. |
| Click **Z1a Auction Open Alert** (current settlement) | HUD Z1a Alert Row (`guidance-layer.md`) | Slide-in Z6 (`MarketWindow` → `Auctions` tab) | `place_id`, `section = "auctions"` | Focuses `"Attend Auction"` button directly. On a remote consigned settlement alert, pans map to settlement and opens consignment summary (degrades to tooltip-only on Full Screens). |
| Click **Z1a Claim Box Alert** (co-located) | HUD Z1a Alert Row | Slide-in Z6 (`MarketWindow` → inline Claim Box open) | `place_id`, `section = "claim_box"` | Opens `MarketWindow` with the Claim Box inset expanded and first `[Collect]` button focused. |
| Click **Trade** verb | `CharacterWindow` (Z6, another NPC's `Interact` tab) | Replace Z6 panel (`WindowHost` history push) | `npc_id` | Launches `BarterWindow` (width `0.62`, max 2-level nesting). Default tab: `Tier-2 Barter Tray` if `att >= 10` and either side holds Tier-2 items, else `Tier-1 Spare Goods`. |
| Click **"Attend Auction"** (`status == "open"`, season `T`) | `MarketWindow` → `Auctions` tab (co-located, not Embargoed/Closed, not Look-only) | Fade/swap into `FullScreenHost` (`150 ms`) | `auction_id`, `place_id` | 0-season entry. Hides Z2–Z6 and map; keeps Z1 top bar visible. |
| **Window History** (`Alt+←/→`, `<` / `>`, mouse 4/5) | `WindowHost` history stack | Instant in-place swap | `{kind, subject, section}` | Restores tab/scroll; enters stale read-only state if departed (`market`) or moved/dead (`barter`). |

### Exit Table

| Exit Action | Destination | Transition Type | Data Returned / Saved | Notes |
|---|---|---|---|---|
| `×` button / final `Esc` / gamepad `B` (Z6) | Map Screen (previous focus / opener restored) | Slide-out Z6 (`150 ms`) | Active tab & category filter persisted per UI session; `spirit_stone_format` saved via `MapScreen`'s `player_settings` instance (`user://settings.cfg`) | Reversible; zero state loss. Closing `BarterWindow` (or stepping history) **never** synchronously joins `BackgroundCall.finish()` on the main thread (which would breach `16.7 ms`); `MapScreen` keeps its non-blocking busy guard until `_process()` reaps `is_done()` and discards stale results if closed or switched NPC (`ADR-0006`). Synchronous `finish()` is reserved strictly for `MapScreen`'s `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE` teardown. |
| `Alt+←` / `<` button / mouse 4 (Z6) | Previous `WindowHost` entry (e.g., `PlacePanel` or `CharacterWindow`) | In-place swap | Active tab/filter remembered | Returns to previous Z6 subject without closing `WindowHost`. Follows the same non-blocking `BackgroundCall` reap-and-discard rule on `BarterWindow`. |
| Click **`M2` Cargo readout** (`Cargo: 142 / 400 wt ›`), inline **`[Inventory ›]`** link beside a `Cargo full` refusal, or NPC/Place link in Z6 | Target Z6 window (`InventoryWindow` via `open_requested("inventory", "", "")`, or `CharacterWindow` / `PlacePanel` via `WindowHost` history push) | In-place swap | Current window pushed onto history stack | Clicking `M2` Cargo or the inline `[Inventory ›]` refusal link lets the player equip a storage ring or free cargo before returning via `Alt+←` (while keeping `MarketWindow`'s unused `GameWindow` bottom bar hidden to reclaim `~16 px`). `CharacterWindow` and `InventoryWindow` also remain accessible via HUD Z2, `C` / `I` hotkeys, or clicking the Z1 `Linh thạch` box (each pushing onto `WindowHost` history). |
| Click **`← Back to map`** or final `Esc` in `AuctionHouse` (while lots remain open) | `AuctionHouse.ask_leave()` Leave Confirmation prompt → `auction_leave` → `leave_decided(true)` → Map Screen | Inline/centre confirm → fade out (`150 ms`) | **One-way if confirmed:** remaining lots resolve immediately via NPC-only clearing (`MoneyLedger.new(db, player)`), logging outcomes in Season Summary and routing unsold/overflow lots to Claim Box | Cancelling emits `leave_decided(false)` and keeps player on the auction floor with current lot untouched. |
| Click **`[Finish Auction]`** after final lot settles | `MarketWindow` (`Auctions` tab, Claim Box pill updated if lots wait) or Map Screen | Fade out (`150 ms`) | Final auction state persisted in `WorldDB` `"auctions"` table | One-way — completed auction enters `status = "settled"` (`+16` season cycle). |
| Blocking **Event Card** fires / **Season Rollover** (`End Turn`) | Z7 Event Card / Season Summary | `TooltipLayer.close_all()` + Look-only lock or full refresh | If season `T` ends while an auction is still `"open"`, `GameSession._pass_season` auto-resolves before `season += 1` | `MarketWindow`/`BarterWindow` immediately display `🔒 Locked` on mutating actions while event waits. |

---

## 5. Layout Specification

### 5.1 ASCII Wireframes (1920×1080 Base Layout)

> **Wireframe Notation Note:** `"LT"` in the ASCII wireframes below is purely compact layout shorthand for `loc.fmt.stones(val, format_mode, show_sign, compact_z1)` (`Plain` grouped integers or `100×` `Graded` tiers per active locale — never hardcoded `"LT"` in shipped UI strings). Every active pane/footer carries strictly **one** primary gold `CommitButton` (marked `[● ...]` where applicable; secondary actions use carved wood plaques).

#### Wireframe A — `MarketWindow` (Z6 Side Panel, `0.62` width = `1,190 px` at `1920×1080`): Tier-1 `Buy` Tab

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Lạc Hà Tiên Thành · Great Seat (T0–T4) · Regional Market: Open                   [×] │ M1 Frame (WindowHost title)
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ Pool: 184,200 LT (Normal) │ Cargo: 142/400 wt › │ [Plain │ Graded*] │ [Claim (2)]             │ M2 Status Row (<= 32 px)
│ [● Buy (24)]  [Sell (19)]  [Pavilion (3)]  [Auctions (Open!)]                                 │ M3 Tab Bar (<= 32 px)
│ [🔍 Search items (Ctrl+F)…                             ]  18 of 24 match                      │ M4 Search (Buy/Sell only)
│ (All)(Pháp bảo)(Công pháp)(Trận đồ)(Đan dược)(Bảo vật)(Phù lục)(Trứng LT)(Trùng Noãn)(Linh thảo)(Tài liệu) │ M4 Chips (>=1500)
├────────────────────────────────────────────────────────────┬──────────────────────────────────┤
│ M5 Body (Scrollable List, wood ground + parchment insets)  │ M6 Selected Pane (use_side 290+) │
│ ┌────────────────────────────────────────────────────────┐ │ ┌──────────────────────────────┐ │
│ │ CÔNG PHÁP (2)                                          │ │ │ SELECTED                     │ │
│ │ [56px] Huyền Kim Chân Quyết  [Rule 18]  T2 · 1,420 LT  │ │ │ [72px] Tinh Thiết (Ore)      │ │
│ │        Thượng · Metal Main · Exempt Tier-1 Buy         │ │ │ Phàm · Material · Raw Pool   │ │
│ │ [56px] Thanh Phong Kiếm Pháp            T1 ·   210 LT  │ │ │ Origin: Lạc Hà (0% tariff)   │ │
│ └────────────────────────────────────────────────────────┘ │ │ Stock: 20 · Wt: 2 ea         │ │
│ ┌────────────────────────────────────────────────────────┐ │ │                              │ │
│ │ TÀI LIỆU — RAW POOL VIEW (4)                           │ │ │ Unit Price: 16 LT (Breakdown)│ │
│ │ ►[56px] Tinh Thiết ×20  [Local]         Phàm ·  16 LT  │ │ │ Pool Cap Rem: 120 units      │ │
│ │ [56px] Yêu Hồn Tinh ×1  [Hub Floor]     Thượng · 215 LT│ │ │                              │ │
│ │ [56px] Huyền Băng Tinh ×3               Thượng · 198 LT│ │ │ Quantity (max 20):           │ │
│ └────────────────────────────────────────────────────────┘ │ │ [-10] [-1] [ 5 ] [+1] [+10]  │ │
│ ┌────────────────────────────────────────────────────────┐ │ │ [Max (20)]  (HFlowContainer) │ │
│ │ ĐAN DƯỢC — REPEATABLE (4)                              │ │ │                              │ │
│ │ [56px] Hoàng Long Đan ×3                Hạ ·   135 LT  │ │ │ Total: 80 LT  (+10 wt)       │ │
│ │ [56px] Tụ Khí Đan ×2                    Phàm ·  18 LT  │ │ │ After: 1,160 LT · 152/400 wt │ │
│ └────────────────────────────────────────────────────────┘ │ │                              │ │
│                                                            │ │ [     Buy 5 (80 LT)     ]    │ │
│ (Sell tab adds Phù Bảo Collector card & refusal badges:    │ │                              │ │
│  [Bound] [Reserved] [Consigned] [Equipped] [Planted])      │ │ *Hover price / Q: Breakdown  │ │
│                                                            │ └──────────────────────────────┘ │
├────────────────────────────────────────────────────────────┴──────────────────────────────────┤
│ Reply strip: Bought 5× Tinh Thiết for 80 Spirit Stones (Pool: 184,280 · Cargo: 152/400)   [×] │ M7 Reply Strip (conditional)
└───────────────────────────────────────────────────────────────────────────────────────────────┘
(Note: Unused GameWindow bottom HSeparator + empty bar hidden on MarketWindow to reclaim ~16 px.)
```

#### Wireframe B — `MarketWindow`: Tier-2 `Pavilion` Tab (Vạn Bảo Lâu)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Lạc Hà Tiên Thành · Great Seat (T0–T4) · Regional Market: Open                   [×] │ M1 Frame
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ Pool: 184,200 LT (Normal) │ Cargo: 142/400 wt › │ [Plain │ Graded*] │ [Claim (2)]             │ M2 Status Row
│ [Buy (24)]  [Sell (19)]  [● Pavilion (3)]  [Auctions (Open!)]                                 │ M3 Tab Bar
│ Seasonal Pawn Cap Remaining: 46,050 / 46,050 LT (25% of start pool) · Showcase: 3 / 4 slots   │ M5a Pavilion Sub-Header
├────────────────────────────────────────────────────────────┬──────────────────────────────────┤
│ M5 Body (Search & Category Filter HIDDEN on Pavilion)      │ M6 Selected Pane (use_side 290+) │
│ ┌────────────────────────────────────────────────────────┐ │ ┌──────────────────────────────┐ │
│ │ VẠN BẢO LÂU — APPRAISED SHOWCASE (1.80× Appraisal)     │ │ │ SELECTED (PAWN OFFER)        │ │
│ │ [56px] Thanh Lam Phi Kiếm  [Curated]   T2 G2 · 2,462 LT│ │ │ [72px] Cửu Tiêu Trảm Yêu Kiếm│ │
│ │        Trung · Artifact · V_appraised 1,368 LT         │ │ │ Cực · Unique T3 G4 Artifact  │ │
│ │ [56px] Tử Vi Trận Đồ       [Pawned]    G2 ·    2,160 LT│ │ │ [Natal: 18s (+10.6%)]        │ │
│ │        Thượng · Formation · Held 2y before Auction     │ │ │                              │ │
│ │ [56px] Càn Khôn Giới       [Curated]   R3 ·    4,320 LT│ │ │ Appraisal (V): 46,400 LT     │ │
│ │        Thượng · Storage Ring (1,000 wt)                │ │ │ Pawn (0.55×):  25,520 LT     │ │
│ └────────────────────────────────────────────────────────┘ │ │ Cap Remaining: 10,000 LT     │ │
│ ┌────────────────────────────────────────────────────────┐ │ │ Payout Today:  10,000 LT ⚠   │ │
│ │ INSTANT PAWN DESK — YOUR TIER-2 ITEMS (0.55×, qty=1)   │ │ │ Shortfall:    -15,520 LT     │ │
│ │ ►[56px] Cửu Tiêu Trảm Yêu Kiếm [Unique][Natal]         │ │ │ Dest: Showcase (held 2y)     │ │
│ │         Cực · T3 G4 · Offer 10,000 LT (Capped!)        │ │ │                              │ │
│ │ [56px] Tẩy Tủy Đan ×3 [qty=1 split]    Thượng · 440 LT │ │ │ ┌─ CONFIRM IN PLACE ───────┐ │ │
│ │ [56px] Huyền Minh Chân Truyền [Sect Forbidden -40⚠]    │ │ │ │ ⚠ Breaks Natal (+10.6%)  │ │ │
│ │        Thượng · 0.825× iff !shelf & !market_bought;    │ │ │ │ ⚠ Unique item pawned     │ │ │
│ │        else 0.55× (Black-market absorbed, No Showcase) │ │ │ │ ⚠ Pool cap: forfeit 15.5k│ │ │
│ └────────────────────────────────────────────────────────┘ │ │ │ [● Cancel] [Confirm Pawn]  │ │ │
│ (Showcase Buy arms Confirm in place: 1.80× vs 0.55× Pawn │ │ │ └──────────────────────────┘ │ │
│  spread; cong_phap tooltip warns max 0.55× resale.)      │ │                                │ │
│ (At village/town: Showcase inset shows "0 Showcase slots │ │                                │ │
│  here — pawned treasures forward to Lạc Hà Vault.")      │ └──────────────────────────────┘ │
└────────────────────────────────────────────────────────────┴──────────────────────────────────┘
```

#### Wireframe C — `BarterWindow` (Z6 Side Panel, `0.62` width = `1,190 px` at `1920×1080`): Tier-2 Direct NPC Barter (Đổi Chác)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Barter — Lý Thanh Phong (Core Formation · Sword Elder)                           [×] │ B1 Frame
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ (o) Lý Thanh Phong · Attitude: Warm (+18) │ [✓ Will trade Tier-2] (Named/Unique needs +30)   │ B2 NPC Header + Will Badge
│ NPC Disposable Purse: 4,000 LT (Boot cap <= 30% received) │ Your Purse: 12,400 LT · 142/400wt│ B2b Liquidity & Cargo
│ [Tier-1 Spare Goods]  [● Tier-2 Barter Tray (Dĩ Vật Dịch Vật)]                                │ B3 Tab Bar (2 tabs)
├──────────────────────────────────────────────┬────────────────────────────────────────────────┤
│ B4 YOUR OFFER (Selected: 1 item)             │ B5 THEIR UNEQUIPPED SURPLUS (Selected: 1 item) │
│ Note: Tier-2 trades split qty=1 per slot     │ Note: Equipped items are never offered (#30 R9)│
│ ┌──────────────────────────────────────────┐ │ ┌────────────────────────────────────────────┐ │
│ │ [✓] [48px] Huyền Kim Phi Kiếm            │ │ │ [✓] [48px] Hàn Băng Hộ Tâm Kính            │ │
│ │     Cực · T2 G4 · V_npc: 7,388 LT (1.06×)│ │ │     Thượng · T2 G3 · Ask: 4,500 LT (1.25×) │ │
│ └──────────────────────────────────────────┘ │ └────────────────────────────────────────────┘ │
│ ┌──────────────────────────────────────────┐ │ ┌────────────────────────────────────────────┐ │
│ │ [ ] [48px] Tẩy Tủy Đan ×2 [0.79× Cap]    │ │ │ [ ] [48px] Thái Ất Kiếm Quyết [Warm +10 ✓] │ │
│ │     Thượng · Max-uses elixir (qty=1)     │ │ │     Thượng · Ask: 5,200 LT (0.55× resale!) │ │
│ └──────────────────────────────────────────┘ │ └────────────────────────────────────────────┘ │
│ ┌──────────────────────────────────────────┐ │ ┌────────────────────────────────────────────┐ │
│ │ [ ] [48px] Thanh Hỏa Đồ Phổ [0.55× Shelf]│ │ │ [🔒] [48px] Cửu Thiên Lôi Ấn [Needs +30]   │ │
│ │     Thượng · Shelf-origin (max 0.55×)    │ │ │      Cực · Unique · Friendly required      │ │
│ └──────────────────────────────────────────┘ │ └────────────────────────────────────────────┘ │
├──────────────────────────────────────────────┴────────────────────────────────────────────────┤
│ B6 FAIRNESS METER & SPIRIT STONE BOOT (Live — editing boot NEVER invalidates mirror cache!)   │
│ Direction: [You add] [● They add]   Boot: [ 2,216 ] (max 2,216)   [Match Balance]             │
│ Fairness:  [█████████████████████████───]  ✓ Will accept  (Offer 7,388 vs Ask 4,500 + 2,216)  │
│ Appraisal: ✓ Fresh (6 mirror duels · g_eval +0.60 · fit +0.75)   (or [⚠ Stale — Re-Appraise]) │
│ [Propose / Appraise Barter]   [● Commit Barter (Confirm in place)]               [Reset Tray] │
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ Reply strip: Barter complete — Received Hàn Băng Hộ Tâm Kính + 2,216 LT                   [×] │ B7 Reply Strip
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe C2 — `BarterWindow`: `Tier-1 Spare Goods` Tab (`#30` `_exec_trade`)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Barter — Lý Thanh Phong (Core Formation · Sword Elder)                           [×] │ B1 Frame
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ (o) Lý Thanh Phong · Attitude: Neutral (+2) │ [✓ Will trade Tier-1 (Neutral+)] (Tier-2: +10)  │ B2 NPC Header + Will Badge
│ NPC Disposable Purse: 4,000 LT │ Your Purse: 12,400 LT · Cargo: 142/400 wt ›                  │ B2b Liquidity & Cargo
│ [● Tier-1 Spare Goods]  [Tier-2 Barter Tray (Locked: needs Warm +10)]                         │ B3 Tab Bar (2 tabs)
├──────────────────────────────────────────────┬────────────────────────────────────────────────┤
│ B4t1 NPC SPARE GOODS (Buy from Lý Thanh Phong)│ B5t1 YOUR TIER-1 GOODS (Sell to NPC)          │
│ ┌──────────────────────────────────────────┐ │ ┌────────────────────────────────────────────┐ │
│ │ ►[48px] Hoàng Long Đan ×3 [Haggled]      │ │ │ [48px] Tinh Thiết ×10 [Raw — No Haggle]    │ │
│ │   Hạ · Pill · 122 LT (Clamped >= 0.84×)  │ │ │   Phàm · Formula G 0.90× (origin kept)     │ │
│ │ [48px] Huyền Thiết ×8 [Raw — No Haggle]  │ │ │ [48px] Linh Thạch Khoáng ×4 [Fixed 9/7]    │ │
│ │   Phàm · Formula G 1.10× (exempt haggle) │ │ │   Phàm · Fixed 7 LT sell everywhere        │ │
│ │ [48px] Linh Thạch Khoáng ×5 [Fixed 9/7]  │ │ │ [48px] Thanh Phong Kiếm [Haggled]          │ │
│ │   Phàm · Fixed 9 LT buy everywhere       │ │ │   Hạ · Clamped <= 0.792× (Rule 7 guards)   │ │
│ └──────────────────────────────────────────┘ │ └────────────────────────────────────────────┘ │
├──────────────────────────────────────────────┴────────────────────────────────────────────────┤
│ B6t1 SELECTED TIER-1 TRADE (Haggle clamped [0.84× buy, 0.792× sell]; Raw & Khoáng exempt)     │
│ Selected: Hoàng Long Đan (Buy from NPC) │ Unit: 122 LT (Breakdown) │ Qty: [-10][-1][ 2 ][+1][+10][Max] │
│ Total: 244 LT (+2 wt) │ After: 12,156 LT · 144/400 wt  (If over max: "Cargo full — free X wt" [Inventory ›]) │
│                                                               [● Buy 2 from NPC (244 LT)]     │
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ Reply strip: Bought 2× Hoàng Long Đan from Lý Thanh Phong for 244 LT                      [×] │ B7 Reply Strip
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe D — `MarketWindow`: `Auctions` Tab & Inline Place Claim Box Drawer

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Lạc Hà Tiên Thành · Great Seat (T0–T4) · Regional Market: Open                   [×] │ M1 Frame
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ Pool: 184,200 LT (Normal) │ Cargo: 142/400 wt › │ [Plain │ Graded*] │ [● Claim (2) ▾]         │ M2 Status Row (Claim open)
│ [Buy (24)]  [Sell (19)]  [Pavilion (3)]  [● Auctions (Open!)]                                 │ M3 Tab Bar
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ ┌─ PLACE CLAIM BOX — LẠC HÀ TIÊN THÀNH ("claim:lac_ha:player" · Safe, never decays) ────────┐ │ M2c Inline Claim Box Inset
│ │ Cargo Headroom: 258 wt free (142 / 400 wt)                         [Collect All Fitting]  │ │ (Toggled by Claim (2) pill)
│ │ • [48px] Bích Lân Giáp (Won · Year 14 Spring · 12 wt)                          [Collect]  │ │ (Works even when Embargoed!)
│ │ • [48px] Thiên Hỏa Phù Bảo (Unsold Return · Year 14 Spring · 4 wt)             [Collect]  │ │
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
├────────────────────────────────────────────────────────────┬──────────────────────────────────┤
│ M5 Body — PERIODIC AUCTIONS (Đấu Giá Hội)                  │ M6 Consign / Lot Detail Pane     │
│ ┌────────────────────────────────────────────────────────┐ │ ┌──────────────────────────────┐ │
│ │ LOCAL AUCTION — STATUS: OPEN (Season T · Year 14 Spr)  │ │ │ CONSIGN LOT (1 / 2 used)     │ │
│ │ ⚠ WARNING: Ending Season T before concluding will      │ │ │ Cutoff: T−1 (CLOSED — Open)  │ │
│ │   auto-resolve all remaining lots via NPC-only bidding │ │ │ (During T−4..T−1; qty=1 split│ │
│ │   (proceeds → purse; unsold/overflow → Claim Box).     │ │ │  on stacked Tier-2 items:)   │ │
│ │ [● Attend Auction (0 Seasons — Full Screen)  ]         │ │ │ Item: [Huyền Kim Phi Kiếm]   │ │
│ └────────────────────────────────────────────────────────┘ │ │ V_appraised: 6,960 LT        │ │
│ ┌────────────────────────────────────────────────────────┐ │ │ Reserve: [ 6,000 ]           │ │
│ │ CATALOG PREVIEW (6 Lots · 4 House · 1 NPC · 1 Yours)   │ │ │   Range: 139 .. 69,600 LT    │ │
│ │ Lot 1 [House]  Thiên Nguyên Đan (max_uses) Res: 13,800 │ │ │ ⚠ (If > cap×V: "Above max   │ │
│ │ Lot 2 [Yours]  Huyền Kim Phi Kiếm          Res:  6,000 │ │ │    NPC cap — risk 2% loss")  │ │
│ │        Escrow locked: 139 LT · [Cancel (Locked at T)]  │ │ │ Deposit: 139 LT (2%)         │ │
│ │ Lot 3 [NPC]    Hàn Ngọc Trữ Vật Giới (R4)  Res:  9,900 │ │ │ "2% deposit now · credited   │ │
│ └────────────────────────────────────────────────────────┘ │ │  to 10% fee if sold · refund │ │
│ ┌────────────────────────────────────────────────────────┐ │ │  if cancelled < T · forfeit  │ │
│ │ REGIONAL AUCTION CALENDAR (Next 4 Seasons, WorldDB)    │ │ │  if unsold"                  │ │
│ │ • Băng Tâm Thành (Great Seat) — T−2 (Year 14 Autumn)   │ │ │ [● Consign Lot (Confirm)]    │ │
│ │ • Nam Hải Thương Thành (City) — T−3 (Year 14 Winter)   │ │ └──────────────────────────────┘ │
│ │ • Nam Hải Thương Thành (City) — T−3 (Year 14 Winter)   │ │                                  │
│ └────────────────────────────────────────────────────────┘ │                                  │
└────────────────────────────────────────────────────────────┴──────────────────────────────────┘
```

#### Wireframe E — `AuctionHouse` (`FullScreenHost`, Z1 Top Bar Preserved): Live Turn-Stepped Bidding Floor

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ Z1 TOP BAR: (◆)12,261 LT │ (⧖)118y │ (☯)Kim Đan 2 45% │ (⚔)4,210 │ (★)680 │ ╒✿Xuân, y14╕ W ≡  │ Z1 Preserved (Z1a tooltip-only)
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ [← Back to map]             LẠC HÀ ĐẤU GIÁ HỘI — GREAT SEAT AUCTION             Lot 2 of 6    │ A1 FullScreenHost Header
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ ┌─ BANNER (Assertive): Outbid! Lý Thanh Phong raised to 6,300 LT (+300 min step) ───────────┐ │ A2 Live Status Banner
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
│ ┌─────────────────────────────────────────────┬─────────────────────────────────────────────┐ │
│ │ A3 CURRENT LOT CARD                         │ A4 RIVAL BIDDERS (Tooltip-only, never Z6!)  │ │
│ │ [96px] Huyền Kim Phi Kiếm (or Placeholder)  │ Finalists (4 active · 2 passed):            │ │
│ │ Cực · Unique T2 G4 Artifact · Set: Kim Kiếm │ • (o) **Lý Thanh Phong** [LEADING · 6,300]  │ │
│ │ Consignor: House (Lạc Hà Pavilion)          │       Core Formation · Elder [Sect-Backed]  │ │
│ │ Appraisal (V_appraised): 6,960 LT           │ • (o) **Trần Bạch Hạc**  [Active · 6,000]   │ │
│ │ Opening Reserve:         6,000 LT           │       Core Formation · Loose                │ │
│ │ [Tooltip: Full Item Stats & Breakdown (Q)]  │ • (o) **Mạc Vô Ngân**    [Passed]           │ │
│ │                                             │       Nascent Soul · Elder                  │ │
│ │ (If player's own lot:                       │ • (o) [PlaceholderArt] **Tô Minh** [Passed] │ │
│ │  [CONSIGNOR SPECTATOR — Self-bid disabled]) │       *Hover/Q bidder for build & relation  │ │
│ ├─────────────────────────────────────────────┴─────────────────────────────────────────────┤ │
│ │ A5 BIDDING & ESCROW CONSOLE (Turn-Stepped — ZERO Real-Time Timers)                        │ │
│ │ Current Bid: 6,300 LT (Leader: Lý Thanh Phong)   │ Next Min Bid: 6,615 LT (+315, 5% step) │ │
│ │ Spendable Purse: 12,261 LT  (Locked Escrow: 139 LT for Lot 4 — released at Lot 4 settle)  │ │
│ │                                                                                           │ │
│ │ [● Bid Min: 6,615 LT (+315)]   Custom: [ 6,615 ] [Place Custom Bid]   [Pass Lot]          │ │
│ │ [All-In Bid (disabled — purse >= min step)]   (or [Opening Bid: 6,000] when no leader)    │ │
│ ├───────────────────────────────────────────────────────────────────────────────────────────┤ │
│ │ A6 LOT BIDDING LOG (Newest top, collapsible):                                             │ │
│ │ • Lý Thanh Phong bid 6,300 LT  ·  You bid 6,000 LT (Opening)  ·  Lot 2 opened at 6,000 LT │ │
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe E2 — `AuctionHouse`: Lot Settled Interstitial (`A2` / `A3` / `A5` Post-Hammer)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ ┌─ BANNER (Assertive): Hammer! Lot 2 Sold to Lý Thanh Phong for 7,560 LT ───────────────────┐ │ A2 Hammer / Unsold Banner
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
│ ┌───────────────────────────────────────────────────────────────────────────────────────────┐ │
│ │ LOT 2 SETTLEMENT — Huyền Kim Phi Kiếm (Your Consigned Lot · or Won / Passed Lot)          │ │ A3s Lot Settled Card
│ │ Outcome:     Sold to Lý Thanh Phong (or "Won by You" / "Unsold — reserve not met")        │ │
│ │ Hammer:      7,560 LT   │  Effective Fee (fee_eff, 10%): −756 LT (Breakdown)              │ │
│ │ Seller Net: +6,804 LT   │  Escrow (139 LT deposit): Released & credited toward fee_eff    │ │
│ │                          │  (If Unsold: "139 LT deposit forfeited · Item returned")       │ │
│ │ Delivery:    Credited to Purse (If Won/Returned & cargo full:                             │ │
│ │              "⚠ Cargo full — routed to Lạc Hà Place Claim Box (safe, never decays)")      │ │
│ │                                                                                           │ │
│ │                                    [● Next Lot (3 of 6)]  (or [● View Final Summary])     │ │ A5s Single Primary Advance
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe E3 — `AuctionHouse`: Auction Concluded (Final Settlement Summary)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ [← Back to map]             LẠC HÀ ĐẤU GIÁ HỘI — AUCTION CONCLUDED (6 of 6)                   │ A1 Header (immediate exit)
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ ┌─ FINAL SETTLEMENT SUMMARY (Scrollable vertically when > 4 lots) ──────────────────────────┐ │ A3f Final Summary Table
│ │ Lot 1 · Thiên Nguyên Đan       · Passed   · Hammer: 15,200 LT · Winner: Mạc Vô Ngân       │ │
│ │ Lot 2 · Huyền Kim Phi Kiếm     · Sold     · Hammer:  7,560 LT · Fee: −756 · Net: +6,804 LT│ │
│ │          Escrow: 139 LT released & credited to fee_eff · Purse credited                   │ │
│ │ Lot 3 · Hàn Ngọc Trữ Vật Giới  · Won      · Hammer: 11,000 LT · Delivery: Place Claim Box │ │
│ │          ⚠ Cargo full (396/400 wt) — collect anytime at Lạc Hà Claim Box (never decays)   │ │
│ │ Lot 4 · Thanh Hỏa Phù Bảo      · Unsold   · Reserve: 9,000 LT · Escrow: 180 LT forfeited  │ │
│ │          Returned to Lạc Hà Place Claim Box (safe, never decays)                          │ │
│ ├───────────────────────────────────────────────────────────────────────────────────────────┤ │
│ │ TOTALS: Spent −11,000 LT │ Net Proceeds +6,804 LT │ Fees −756 LT │ Escrow Forfeited 180 LT│ │
│ │ Claim Box Notice: 2 lots waiting in Lạc Hà Place Claim Box ("claim:lac_ha:player")        │ │
│ │                                                            [● Finish Auction]             │ │ A5f Single Primary Finish
│ └───────────────────────────────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

### 5.2 Compact Layout & `UiScale` Adaptation (`1280×720` Floor & `< 1500 px` `compact_width`)

Per `hud.md:761–778`, `src/ui/hud/ui_scale.gd`, and `market.md:685–691`, the layout area **never** drops below `1280×720` layout pixels (`compact = viewport_layout_width < 1500`, triggered at `1280×720 @ 100%` and `1920×1080 @ 150%`):

- **`MarketWindow` `1280×720` Height Budget (`370–401 px` live `WindowHost` inner height):**
  1. **Title Bar (`0 px` inner height):** Settlement Name, Tier badge (`T0–T4`), and Regional Market/Embargo status sit in `WindowHost`'s frame title (`window_title(v)`).
  2. **Status Row (`<= 32 px`):** Single compact row: `Pool: 184k | Cargo: 142/400 › | [Plain/Graded] | [Claim (N)]`. Remaining seasonal Pawn allowance moves to the Pool hover tooltip and the Pavilion tab's sub-header.
  3. **Tab Bar (`<= 32 px`):** Single horizontal row (`Buy / Sell / Pavilion / Auctions`).
  4. **Search & Category (`<= 34 px`, Buy/Sell tabs ONLY):** Below `compact_width = 1500 px`, the 2-row `HFlowContainer` of category chips is replaced by a **single-row inline `OptionButton` beside Search**: `[🔍 Search…            ] [All ▾]`. Hidden completely on `Pavilion` and `Auctions` tabs. *(**Prerequisite:** move `TooltipLayer` onto a high `CanvasLayer` above Godot's `OptionButton` popup window before shipping the `< 1500 px` `OptionButton`, and strictly ban `Control.tooltip_text` / `PopupMenu.set_item_tooltip` per `ADR-0005`.)*
  5. **Hidden Unused Bottom Bar (`+16 px` reclaimed):** `MarketWindow` hides `GameWindow`'s unused bottom `HSeparator` + empty `bar` (`game_window.gd:99–100`) inside `show_view()`, keeping the header `HSeparator` untouched.
  6. **Pinned Selected Pane (`GameWindow.use_side(290)`):** At `1280×720` (`794 px` wide `0.62` panel), the list takes `~448 px` beside the `290 px` right-hand `Selected` pane (`_side_scroll.horizontal_scroll_mode = SCROLL_MODE_DISABLED`). Bulk steppers (`−10 / −1 / +1 / +10 / Max`) wrap inside an `HFlowContainer` (2 rows) and collapse completely when `stack.qty == 1`, keeping every button `>= 32×32 layout px` with zero horizontal overflow. If a localized string or narrow aspect forces `< 740 px` panel width, `Selected` collapses cleanly into the top of the scrolling body (matching `inventory_window.gd:188–189`).
  7. **Guaranteed Scrollable Row Viewport & `M2c` Claim Box Compact Height Cap:** Total sticky chrome stays `<= 110 px`, guaranteeing **`>= 260 px`** scrollable item-row viewport inside `370–401 px` inner height. Below `compact_width = 1500 px`, expanding the **`M2c` Claim Box Inset** caps its height at **`<= 130–140 px`** (max `136 px`) **or temporarily swaps `M5`** while the Claim Box is open so `M5` is never squeezed to an unusable `12–80 px` strip at `1280×720`.
- **`BarterWindow` Compact (`< 1500 px`, `794 px` panel):** Both `Tier-2 Barter Tray` and `Tier-1 Spare Goods` tabs use 2-line stacked item cards in a compact 2-column layout (`~328 px` per column) — or collapse to a 1-column stacked layout (`Your Offer` above `Their Unequipped Surplus` / `NPC Spare Goods` above `Your Tier-1 Goods` with Section Jumps) whenever `en_PSEUDO` `+40%` expansion would clip card text — with zero horizontal scroll.
- **`AuctionHouse` Compact (`1280×720`):** `FullScreenHost` parchment column caps at `min(column_width(), viewport_w - 80)` (`1,200 px` max at `1280×720`); Current Lot Card (`A3`) and Rival Bidders (`A4`) keep side-by-side 50/50 split (`~580 px` each) with Bidding Console (`A5`) pinned immediately below and Bid Log (`A6`) scrolling vertically; Lot Settled (`A3s`) and Final Settlement Summary (`A3f`) scroll vertically with `[Next Lot]` / `[Finish Auction]` pinned below.
- **`UiScale` Test Matrix (`ui_scale.gd:27–37`):** `1280×720` tested at `75%` and `100%` (capped at `100%`); `1920×1080` tested at `75%`, `100%`, and `150%`. Text size floors (`>= 16 px` panel text/badges, `>= 14 px` tooltip detail) are strictly enforced at `UiScale >= 100%`.

### 5.3 Layout Zones

| Zone | Screen | Description & Contents | Approx. Size (1920×1080 / 1280×720) | Scrollable? | Overflow Behavior |
|---|---|---|---|---|---|
| **M1 / B1 Frame** | `MarketWindow` / `BarterWindow` | `WindowHost` title bar: `<` `>` history, settlement/tier/embargo or NPC name, `×` close | `100% × 38 px` | No | Title truncates with `…`; full text in tooltip |
| **M2 Status Row** | `MarketWindow` | Commons Pool (tooltip stop), clickable Cargo link (`used/max ›` → `open_requested("inventory", "", "")` + Carry Breakdown tooltip), **`MarketWorldEconomyBtn`** (`"World Economy ›"`, `>= 32×32 px` wood button emitting `open_requested("economy", market_id, "")` with `TooltipLayer` summary), `Plain/Graded` toggle, conditional `Claim (N)` pill | `100% × 32 px` | No | Compact abbreviates pool (`184k`) with full Breakdown in tooltip |
| **M2c Claim Box Inset** | `MarketWindow` | Conditional collapsible parchment inset listing `"claim:<place_id>:<player_id>"` lots + Collect controls | `100% × max 180 px` (`>= 1500`) / **`<= 136 px` compact (`<= 130–140 px`, or swaps `M5`)** | Yes (V) | Scrolls vertically when `> 3` lots; never squeezes `M5` below usable height at `1280×720` |
| **M3 / B3 Tab Bar** | `MarketWindow` / `BarterWindow` | Horizontal toggle tab bar (`Buy / Sell / Pavilion / Auctions` or `Tier-1 Spare Goods / Tier-2 Barter Tray`) | `100% × 32 px` | No | Wraps labels or tightens padding cleanly under `+40%` |
| **M4 Search & Filter** | `MarketWindow` (Buy/Sell only) | `Ctrl+F` diacritic-folding search + category chips (`>= 1500`) or inline `OptionButton` (`< 1500`) | `100% × 70 px` / `34 px` | No | Absent category chips hidden (`>= 1500`); `OptionButton` menu scrolls |
| **M5 Body List** | `MarketWindow` | Dark wood ground with parchment section insets (grouped by `ui_windows.json` `kind_order`), 56 px rarity-framed item tiles | `~68%` (`~58%` compact) × expand | Yes (V) | Vertical scroll only (`SCROLL_MODE_SHOW_NEVER` H) |
| **M6 Selected Pane** | `MarketWindow` | Pinned right-hand `GameWindow.use_side(290)` (`360 px` at `>= 1500`, `290 px` compact) with trade/pawn/consign controls & `Confirm in place` | `360 px` / `290 px` × expand | Yes (V) | Independent vertical scroll; `HFlowContainer` wraps bulk steppers |
| **B2 NPC Header** | `BarterWindow` | 56 px medallion, NPC name link/realm, `#30` `Will / won't badge` (`neutral` Tier-1 / `warm +10` Tier-2 / `friendly +30` unique) + attitude lever, NPC disposable purse & clickable Cargo (`used/max ›`) | `100% × 68 px` | No | Wraps lever line up to 2 lines |
| **B4 & B5 (`B4t1`/`B5t1`) Trade Columns** | `BarterWindow` | On `Tier-2 Barter Tray`: `Your Offer` & `Their Unequipped Surplus` (`2-line stacked`). On `Tier-1 Spare Goods`: `NPC Spare Goods (Buy)` & `Your Tier-1 Goods (Sell)` with haggle/exempt badges | `50% / 50%` (or stacked `< 1500`) × expand | Yes (V) | Each column scrolls vertically independently |
| **B6 (`B6t1`) Trade / Fairness Footer** | `BarterWindow` | On `Tier-2`: `You add / They add` toggle, boot `SpinBox`, `Match Balance`, recessed-trough colorblind fairness bar, Appraisal status, action buttons. On `Tier-1`: selected item price Breakdown, qty stepper, cargo/purse preview, `[Buy / Sell]` commit | `100% × 124 px` (`B6`) / `108 px` (`B6t1`) | No | Pinned bottom; `Confirm in place` expands upward cleanly |
| **M7 / B7 Reply Strip** | `MarketWindow` / `BarterWindow` | Conditional 3-line action result strip with `×` dismiss (and inline `[Inventory ›]` link on `Cargo full` refusal) | `100% × <= 68 px` | No | Auto-wraps up to 3 lines; hides when empty |
| **A1–A2 Auction Header & Banner** | `AuctionHouse` | `← Back to map`, venue title, `Lot i of N` (or `Concluded`), live assertive status/outbid/hammer/unsold banner | `100% × 96 px` | No | Banner wraps up to 2 lines |
| **A3 & A4 Lot Card & Rival Bidders** | `AuctionHouse` | Active bidding: 96 px item card + appraisal/reserve left; up to 8 tooltip-only bold relation-colored rival bidders right. Post-hammer (`A3s`): Lot Settled card. Concluded (`A3f`): Final Settlement Summary table | `50% / 50%` (bidding) / `100%` (settled/summary) × expand | Yes (V) | Bidder list (`> 5`) and Final Settlement Summary (`> 4` lots) scroll vertically |
| **A5 & A6 Bidding Console & Log** | `AuctionHouse` | Active bidding: Turn-stepped bid buttons, Custom Bid input, Spendable/Escrow readout (tooltip stop), collapsible newest-first bid log. Settled/Concluded (`A5s`/`A5f`): pinned `[Next Lot]` / `[Finish Auction]` primary button | `100% × 220 px` (bidding) / `56 px` (settled/summary) | Log Yes (V) | Console/advance button pinned; bid log scrolls vertically |

### 5.4 Component Inventory

> **Tooltip, `Breakdown` & Button-Tier Invariants (`ADR-0005`, `ADR-0010`, `ADR-0013`):**
> - **Structured `Breakdown.to_dict().steps` ONLY:** Every price, fee, pool, escrow, and valuation tooltip renders strictly from structured `Breakdown.to_dict().steps` formatted via dependency-injected `loc.fmt` / `loc.t()`. Calls to `Breakdown._fmt()`, `Breakdown.lines()`, and legacy `GameWindow.breakdown_tip()` (`src/ui/windows/game_window.gd:399–402`) are **strictly prohibited** in `MarketWindow`, `BarterWindow`, and `AuctionHouse`.
> - **No Built-In Godot Tooltips:** `Control.tooltip_text` and `PopupMenu.set_item_tooltip` are **strictly banned** (`ADR-0005`); all tooltips register via `TooltipLayer.set_tip()`. Moving `TooltipLayer` onto a high `CanvasLayer` is a prerequisite before shipping the `< 1500 px` `OptionButton`.
> - **First-Use Tooltip Hint & Comparison-First `Item tooltip`:** First few tooltips display a dismissible footer hint (*"Middle-click or rest to pin; hover highlighted terms"*, `market.md:695`, rereadable in the in-game wiki per `accessibility-requirements.md:144`). Hovering any unequipped `artifact` across all 4 channels renders a **comparison-first `Item tooltip`** showing the currently equipped piece in a compatible slot with per-stat `▲ / ▼` deltas above full text (**explicit `Alt` advanced-view deviation from `design/ux/inventory.md:108`**: no `Alt` tier/roll-range view because item records do not expose roll ranges yet).
> - **Pre-Purchase `0.55×` Manual Warning Across ALL 4 Channels:** Every purchasable `cong_phap` manual displays `"Market-bought manual (max 0.55× resale)"` in its pre-purchase tooltip across **(1) Tier-1 Buy (incl. Rule 18 par manuals)**, **(2) Pavilion Showcase**, **(3) Direct NPC Barter** (`Tier-1 Spare Goods` and `Tier-2 Barter Tray`), and **(4) Auction House lot cards** (and catalog preview).
> - **Single Primary Gold `CommitButton` Rule:** Strictly **one** primary gold `CommitButton` is active per pane/footer at any time (`M6` action, `B6` `Commit Barter`, `B6t1` `Buy/Sell`, `A5` `Opening Bid`/`Bid Min`/`Next Lot`/`Finish Auction`); companion actions (`Propose / Appraise Barter`, `Reset Tray`, `Place Custom Bid`, `All-In Bid`, `Pass Lot`, `Cancel`) use carved wood secondary plaques.

| Component Name | Type | Zone | Content / Purpose | Interactive? | Reuses Existing Pattern (`interaction-patterns.md`)? |
|---|---|---|---|---|---|
| **Frame Title & History Arrows** | `WindowHost` chrome | M1 / B1 | `<` `>` history, Settlement + Tier + Embargo/Open or NPC Title, `×` close | Yes | Yes — **Side panel with history** |
| **Commons Pool Readout, Cargo Link & `MarketWorldEconomyBtn`** | Underlined stat label + `TextButton` link + wood `Button` | M2 / B2b | Pool liquidity (`184,200 LT`, tooltip-only Pool/Pawn-cap structured Breakdown); Cargo (`142 / 400 wt ›`, clickable `TextButton` emitting `open_requested("inventory", "", "")` + Carry Breakdown on hover/`Q`/`F2`); **`MarketWorldEconomyBtn`** (`"World Economy ›"`, `>= 32×32 px`, emitting `open_requested("economy", market_id, "")` to inspect regional trade-good prices & producers in `EconomyWindow`) | Yes (tooltip + link) | Yes — **Link styles**, **Breakdown**, **Nested lockable tooltip**, `TextButton` link |
| **Plain / Graded Quick-Toggle** | Toggle button (`Button`) | M2 | Emits `setting_changed("spirit_stone_format", mode)` handled by `MapScreen` via `player_settings.set_value(...)` (synced with `GameMenu` Settings; wood rectangle, brass rim) | Yes | Yes — **Settings controls (toggle)** (`interaction-patterns.md` Gaps) |
| **Inline Claim Pill (`Claim (N)`)** | Pill button (`Button`) | M2 | Shown strictly when `N >= 1` unclaimed lots wait here; toggles `M2c` Claim Box inset | Yes | **NEW — Inline Claim Pill & Claim Box Inset** (flagged in §15) |
| **Panel Tab Bar** | Toggle row (`HBoxContainer`) | M3 / B3 | `Buy / Sell / Pavilion / Auctions` (`MarketWindow`); `Tier-1 Spare Goods / Tier-2 Barter Tray` (`BarterWindow`); `Ctrl+Tab` / `LT`/`RT` | Yes | Yes — **Tab bar** |
| **Search Field (`Ctrl+F`)** | `LineEdit` + match count | M4 | Diacritic-folding (`TextNorm.fold()`) search highlighting matches in place; IME-safe | Yes | Yes — **Searchable list** |
| **Category Chips / Inline Dropdown** | `HFlowContainer` (`>= 1500`) / `OptionButton` (`< 1500`) | M4 | Verbatim `ui_windows.json:35` `kind_order` (`Trận đồ` 3rd, standalone `Trứng Linh Thú`/`Trùng Noãn`, 3 folded sub-kinds); requires `TooltipLayer` on high `CanvasLayer` | Yes | Yes — **Searchable list** |
| **Market / Pavilion Item Row** | Button + `56 px` tile / raw cutout (`44 px` compact Selected, `60 px` desktop Selected, `36 px` Claim) | M5 | **Raw trade goods (`kind in ["herb", "material"]`)** resolve via `_trade_good_cutout_path()` to backgroundless `128×128` RGBA cutouts (`res://assets/icons/trade_goods/<id>.png`, `_load_trade_texture` with headless fallback) inside a transparent `TradeGoodIconSlot` carrying only a crisp `3 px` left rarity bar (`_rarity_colour(rarity, "paper")`, zero opaque dark-brown square); **non-raw items** (artifacts, manuals, pills, talismans, etc.) use the dark rosewood `Rarity-framed item tile` (`PlaceholderArt` if missing). Regular-weight rarity-colored name + rarity word, **`_add_breakdown_row`** (`RichTextLabel` keeping price value in `#2B2118` ink and rendering `(Breakdown)` as an **underlined cinnabar `#84191B`** inspectable term `[color=#84191b][u](...)[/u][/color]` with `RosewoodTheme.focus_ring` & `TooltipLayer` steps), comparison-first `Item tooltip` (`▲/▼` on gear; `0.55×` warning on `cong_phap`), `16 px` text-pill badges (`Rule 18`, `Origin`, `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, `0.55×`, `0.79×`, `0.80×`) | Yes | Yes — **Rarity-framed item tile**, **Item tooltip**, **Link styles**, **`Person card` `16 px` text-pill badges** (proposed shared **Text Status Pill** in §15) |
| **Phù Bảo Collector Card** | Parchment inset card | M5 (Sell) | Dedicated 3-branch `0.60×` collector offer for unbound `charges >= 1` *Phù Bảo* with read-only `slip_eff` structured `Breakdown` | Yes | Yes — **Wood ground and parchment inset**, **Breakdown** |
| **Compact Bulk Stepper Cluster** | `HFlowContainer` of 5 buttons + qty label | M6 / B6t1 | `−10 / −1 / +1 / +10 / Max` (`>= 32×32 px`), hidden when `stack.qty == 1`, live iterative slippage total | Yes | **NEW — Compact Inline Bulk Stepper Cluster** (flagged in §15) |
| **Primary Commit & Action Buttons** | Gold `CommitButton` (1 per pane/footer) + secondary wood plaques | M6 / B6 / B6t1 / A5 | Strictly 1 gold `CommitButton` per active pane (`Buy`, `Sell`, `Pawn`, `Buy Showcase`, `Commit Barter`, `Buy/Sell NPC`, `Consign`, `Attend`, `Opening Bid`/`Bid Min`, `Next Lot`, `Finish Auction`, `Collect`); secondary actions use carved wood (**never** Cinnabar `#84191B`) | Yes | Yes — **Window sizes** / Weak-point button tiers (`CommitButton` gold, secondary wood, `TextButton` link) |
| **Merged Confirm in Place** | Dynamic inline confirm container | M6 / B6 / B6t1 / A5 | Cancel-focused (`[● Cancel]` left, `[Confirm]` right — matching Tab order; zero timeout) prompt merging `>= 2` simultaneous triggers across all 7 mandatory triggers (§6.1) | Yes | Yes — **Confirm in place** (extended with dynamic multi-warning merge) |
| **Look-Only Lock Badge (`🔒`)** | `GameWindow.lock_badge` pill (`16 px`) | M6 / B6 / B6t1 / A5 / M2c | Rosewood + brass `Locked` badge beside every disabled mutating control during blocking events/mercy (**Prerequisite:** update `GameWindow.lock_badge()` at `src/ui/windows/game_window.gd:362` from `12 px → 16 px`) | Yes (tooltip) | Yes — **Look-only lock** |
| **Reply Strip & Refusal Note** | Pinned strip / inline error text | M7 / B7 / beside control | 3-line polite result strip; 2.0 s inline refusal note beside disabled/refused controls (appends clickable inline `[Inventory ›]` `TextButton` on `Cargo full` refusal) | Dismiss (`×`) / Link | Yes — **Reply strip**, **Refusal note**, `TextButton` link |
| **NPC Medallion & Will/Won't Badge** | Round medallion + badge | B2 / A4 | `56 px` portrait medallion (`PlaceholderArt` if missing), bold relation-colored name, `✓ Will trade` / `✗ Won't trade` + attitude lever + **decline-consequence text in tooltip** (e.g., `"Declining or backing out costs nothing"`) | Yes (tooltip) | Yes — **Portrait frame and round medallion**, **Will / won't badge** |
| **Tier-1 Spare Goods Buy/Sell Rows & Quantity Selector** | Dual buy/sell lists + qty footer | B4t1–B6t1 | `#30` `_exec_trade` NPC spare goods & player Tier-1 sell rows (`neutral` gate), clamped `#30` `haggle_prices` structured `Breakdown` (`[0.84×, 0.792×]` finished goods), explicit non-haggled on-continent raw (`1.10×/0.90×`) & fixed `9 / 7` `linh_thach_khoang` exemption copy, `0.55×` manual tooltip, `AC-TG-45` cargo-cap refusal + `[Inventory ›]` link | Yes | Yes — **Searchable list**, **Breakdown**, **Compact Inline Bulk Stepper Cluster** |
| **Two-Sided Barter Tray & Fairness Meter** | Dual item lists + boot + recessed-trough meter | B4–B6 | `Your Offer` / `Their Unequipped Surplus` (`#30` Rule 9 note), `You add / They add` toggle, boot `SpinBox`, `Match Balance`, colorblind `✓/✗` fairness bar over **dark recessed trough (`#1B120C`/`#2A1A12`)**, `"Appraising…"` & `#6E4600` `Stale` badge | Yes | **NEW — Two-Sided Barter Tray & Live Fairness Meter** (flagged in §15) |
| **Turn-Stepped Auction Floor, Lot Settled & Final Summary** | `FullScreenHost` view | A1–A6 | Active lot card (`96 px` icon / `PlaceholderArt`, `0.55×` manual tooltip), tooltip-only rival bidders, `Consignor Spectator` banner, `Opening Bid`, `+Min Step`, `Custom Bid`, `All-In Bid`, `Pass`, Spendable/Escrow structured Breakdown, collapsible `Log list`; **Lot Settled (`A3s`/`A5s`)** & **Final Settlement Summary (`A3f`/`A5f`)** showing hammer, `fee_eff`, `seller_net`, escrow release/forfeit, Claim Box overflow notice, and `[Next Lot]`/`[Finish Auction]` | Yes | **NEW — Turn-Stepped English Auction Floor** (reuses **Log list**, **Breakdown**, **Portrait medallion**, **Confirm in place**) |

**Primary focus element on open:**
- `MarketWindow`: Search `LineEdit` on `Buy` / `Sell` tabs (matching `InventoryWindow.first_focus()`); first Showcase/Pawn item row on `Pavilion` tab; `[Attend Auction]` (if open) or first `[Consign]` / `[Collect]` control on `Auctions` / `Claim Box` deep links; active tab button if empty/embargoed.
- `BarterWindow`: First eligible item card in `Your Offer` (on `Tier-2 Barter Tray`) or first buy/sell spare-goods row (on `Tier-1 Spare Goods`), else active tab button if empty.
- `AuctionHouse`: `[Opening Bid]` (when no leader), `[Bid Min]` (when leader exists and affordable), `[Pass Lot]` (if unaffordable), `[Next Lot]` / `[Finish Auction]` (in Lot Settled / Auction Concluded states), or `← Back to map` (in `Consignor Spectator` mode).

### 5.5 Information Hierarchy

1. **Immediate Decision Context (Seen First):** Where am I and can I trade? (Frame title settlement/tier/Embargo status; NPC Will/Won't & attitude in Barter; Current Lot + Current Bid + Spendable/Escrow Purse in Auction House).
2. **Resource & Constraint Ceilings (Seen Second):** Commons Pool liquidity, Cargo (`used / max`), `Plain / Graded` format, `Claim (N)` alert pill, Seasonal Pawn Cap remaining, and active `🔒` Look-only locks.
3. **Actionable Choices & Commitments (Seen Third):** Categorized item rows (`Buy`/`Sell`/`Pavilion`/`Barter` trays), Selected-pane bulk steppers & live total / fairness meter / bid buttons, and Cancel-focused `Confirm in place` warnings before irreversible commits.
4. **Causal Depth on Demand (Discovered via Hover / `Q` / `F2`):** Full nested `Breakdown` tooltips (`V`, `p_loc`, `sf`, `ch`, `st`, `m_buy`/`m_sell`, `0.792×` saturation, `tar_in`, `slip`, `V_appraised`, `fit_raw`, `g_eval`, `0.55×`/`0.79×`/`0.80×` provenance/elixir caps), rival bidder build tooltips, and Auction bid history log.

---

## 6. States & Variants

| State / Variant | Trigger | What Changes Visually | What Changes Behaviorally | Duration / Notes |
|---|---|---|---|---|
| **Populated (Village vs Great Seat)** | Normal open at stocked `place.market == true` | Village shows lean `<= 4` Tier-1 rows, `0` Showcase slots (vault forwarding note), no Auctions; Great Seat shows `T0–T4` shelves, `Rule 18` badges, `1–4` Showcase slots, and Auction schedule/status | Full Tier-1 & Tier-2 interactions enabled per settlement tier | Re-reads on open, commit, and End Turn |
| **Empty — No Local Market** | Navigating to or viewing `place.market == false` | Centered parchment notice: *"There is no market at \<Place\>. Visit a settlement with a market, or barter directly with a co-located cultivator."* | All public tabs show empty read-only state; mutating buttons absent; `CharacterWindow` → `Trade` Barter remains available | Zero state mutation |
| **Empty — Stall / Filter / Showcase / Spare Goods / Auction / Claim Box** | Zero items on stall, zero search matches (`0 of N match`), `0` Showcase slots, `0` NPC Tier-1 spare goods, no upcoming local auction, or `0` Claim Box lots | Explicit plain-ink empty copy per container: *"No items match your search"*, *"No items to sell"*, *"0 Showcase slots here — pawned treasures forward to \<Hub\> Vault"*, *"\<Name\> has no Tier-1 spare goods to trade this season"*, *"No local auction scheduled within 4 seasons (see Regional Calendar below)"*, and `Claim (N)` pill hidden completely when `N == 0` | Clear-filter shortcut `[Show All]` shown on filtered empty state; zero crash on empty arrays | Sections never silently collapse without text (`interaction-patterns.md`) |
| **Loading / Busy — Off-Thread `BackgroundCall`** | Clicking `Propose / Appraise Barter` (`GameQuery.appraise_barter`, 6 mirror duels, `~74–140 ms`) OR any active `GameSession.run(...)` job via `MapScreen`'s single `BackgroundCall` `_job` (`ADR-0006` Decision 6) | `"Appraising…"` inline spinner + disabled `Propose` / `Commit` buttons on `BarterWindow`; `TooltipLayer.busy = true` (no new tooltips read game state mid-job) | **Strict one-job guard:** blocks concurrent session reads/actions until `MapScreen._process()` reaps `BackgroundCall.is_done()`. Results are memoized strictly inside non-serialized `GameSession._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`. On `BarterWindow` close or history step, **never** synchronously join `finish()` on the main thread (keep non-blocking busy guard and discard stale result on reap); reserve synchronous `finish()` strictly for `MapScreen`'s `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE` teardown | Typical `74–140 ms` Barter appraisal; non-blocking UI frame (`<= 16.7 ms`) |
| **Stale Appraisal (`BarterWindow`)** | Player adds or removes an item in either Barter tray after running `Propose / Appraise Barter` | On-parchment amber (`#6E4600`, Art Bible §4 — never wood-only `#E0A040`) badge `"⚠ Appraisal out of date — re-appraise"` beside Fairness Meter; `Commit Barter` disabled | Editing Spirit Stone Boot (`You add` / `They add` / `Match Balance`) updates the fairness meter **live WITHOUT marking appraisal stale**; changing items requires clicking `Propose / Appraise Barter` | Prevents committing stale mirror-duel results |
| **Tier-1 Spare Goods (`BarterWindow` Tab 1)** | Opening `BarterWindow` on `Tier-1 Spare Goods` (`#30` `_exec_trade`) at `neutral` (`att >= 0`) or higher | Shows `✓ Will trade Tier-1 (Neutral+)` gate badge, NPC spare-goods buy rows + player Tier-1 sell rows, quantity selector, clamped `#30` `haggle_prices` structured `Breakdown` (`[0.84×, 0.792×]` finished goods), explicit non-haggled on-continent raw (`1.10×/0.90×`) & fixed `9 / 7` `linh_thach_khoang` exemption copy | Enforces `AC-TG-45` cargo-cap refusal (with inline `[Inventory ›]` link), preserves `origin_market`, applies Rule 7 outbound guards (`Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`), and stamps `market_bought` on manuals | Accessible even when `att < 10` locks `Tier-2 Barter Tray` |
| **Error — Embargoed / Closed Market (`market.md:47`)** | Controlling sect `openness == 0` (non-member) or sect `Closed` | Frame title appends `· Embargoed` / `· Closed`; prominent parchment notice banner at top of `Buy`, `Sell`, `Pavilion`, and `Auctions` tabs | All public Buy/Sell/Collector/Pawn/Showcase/Consign/Attend buttons disabled with refusal reason (`market_embargoed` / `market_closed`). **Exceptions:** controlling-sect members still trade when `Embargoed`; **Claim Box `[Collect]`** and private **`BarterWindow`** remain unlocked! | `origin_market` tags left untouched |
| **Error — Insufficient Funds / Cargo Full / Raw Cap / Atomic Pool Exhaustion** | `total > spendable`, weight `> max` (`AC-TG-45`), `buy_pl + qty×V > v_g` (`AC-TG-51b`), OR `cap_avail < 1` OR `pool_balance < total_payout` on **ANY raw-good sale** or **ANY `qty > 1` bulk sale** | Primary action button disabled (flat faint outline, readable muted text) + inline `Refusal note` beside control naming exact shortfall (`"Need 120 more LT"`, `"Cargo full — free 8 wt"` + inline `[Inventory ›]` link, `"Regional raw pool cap reached"`, `"Pool cannot pay 600 LT — lower qty or visit a larger market"`) | **Atomic refusal** (distinct from single-unit shortfall confirmation below) — zero stones or items mutated | `Refusal note` displays for **`refusal_seconds = 2.0 s`** beside control, stays in tooltip until state changes |
| **Pool-Capped Shortfall Confirmation State (`1 <= cap_avail < offer_raw`)** | Strictly when `1 <= cap_avail < offer_raw` on (a) **`qty == 1` ordinary crafted sales** (`ctx.k != ""` and `not ctx.raw`), (b) ***Phù Bảo* Branch 3 Collector resale**, or (c) **Tier-2 Pavilion Pawn** (`cap_avail = min(floor(pool_balance), pawn_cap_rem)`) | Selected pane stays enabled and highlights `Payout Today: <cap_avail> ⚠` and `Shortfall: −<offer_raw - cap_avail>` in on-parchment amber `#6E4600`; clicking the action button arms Trigger #2 of `Confirm in place` (§6.1) | Distinct from atomic refusal on raw sales and `qty > 1` bulk sales: player may accept capped payout `cap_avail` explicitly via Cancel-focused `Confirm in place` or cancel with zero mutation | Zero timeout; merges cleanly if Natal/Unique/Forbidden triggers also apply |
| **Error — Over-Cap Reserve Warning (`Auctions`)** | Player enters `player_reserve > floor(effective_npc_cap × V_appraised)` (`0.55` provenance, `0.79` `max_uses` pill, `1.35` standard) | Non-blocking inline on-parchment amber (`#6E4600`, never `#E0A040`) warning below Reserve input: *"⚠ Above maximum NPC bidding cap (\<X\> LT) — likely unsold, forfeiting your 2% deposit."* | Does **not** hard-block submission (player may still consign intentionally), but warns clearly before `Confirm in place` | Zero timeout |
| **Error — Outbid / Expired / Fallen-Sect Cancelled Auction** | Rival raises bid (`AuctionHouse`); player passes season `T` without concluding; or holding sect falls before fire `T` | Assertive live banner `"Outbid! <Name> bid <X> LT"` (persists until player acts); fallen-sect auction shows `"Cancelled — holding sect fell (2% deposit refunded, items returned)"` | Outbid updates `Next Min Bid` and `All-In` eligibility immediately; passing season `T` auto-resolves via `MoneyLedger.new(db, player)` and logs in Season Summary | Outbid/Hammer banners have **zero auto-dismiss** (stay until player bids/passes/advances) |
| **Auction Lot Settled (`AuctionHouse` Post-Hammer)** | Final bidder wins Lot `i` or all bidders pass (unsold) inside `AuctionHouse` | Assertive Hammer / Unsold banner (`A2`) + Lot Settled Card (`A3s`, Wireframe E2) showing winner/unsold outcome, hammer price, `fee_eff`, `seller_net`/net payout, per-lot escrow release/credit/forfeit outcome, and Claim Box overflow routing notice (`#6E4600`) if cargo full | Bidding console swaps to single primary gold `[Next Lot (i+1 of N)]` (or `[View Final Summary]` on lot `N`); leaving mid-auction via `← Back to map` still asks leave confirmation while `i < N` | Persists until player explicitly advances |
| **Auction Concluded — Final Settlement Summary (`AuctionHouse`)** | Player advances past final Lot `N` (or opens concluded settlement view) | Header updates to `AUCTION CONCLUDED`; scrollable Final Settlement Summary (`A3f`, Wireframe E3) lists every lot's outcome, hammer price, `fee_eff`, net payout/spent, escrow release/forfeit status, delivery destination (`Inventory` vs `Place Claim Box`), and aggregate totals | Single primary gold `[Finish Auction]` button returns to `MarketWindow` (`Auctions` tab, Claim Box pill refreshed) or Map Screen; `ask_leave()` returns `false` so `← Back to map` / `Esc` exits immediately without leave confirmation | Auction transitions to `status = "settled"` (`+16` season cycle) |
| **Disabled — Look-Only Lock (`🔒`)** | Blocking event card or mercy decision pending (`hud.md:36–43`, `_guard(true)` / `_guard_mutating()`) | Themed `GameWindow.lock_badge` (`🔒 Locked`, `16 px` prerequisite per `game_window.gd:362`) beside every mutating button (`Buy`, `Sell`, `Collector`, `Pawn`, `Buy Showcase`, `Propose`, `Commit Barter`, `Buy/Sell NPC`, `Consign`, `Cancel`, `Attend`, `Bid`, `Collect`) | All mutating calls return `{ok: false, reason: "event_waiting"}` in 0 seasons; read-only browsing, tabs, search, filters, and `Breakdown` tooltips stay 100% live | Lifts automatically when blocking event resolves |
| **Disabled — Refused Item / Consignor Spectator / Stale History** | Item is `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, spent *Phù Bảo*, or owner-sect forbidden manual; player owns active Auction lot; or stepped Back to departed place / moved / dead NPC | Explicit `16 px` printed text badge on row + disabled button with reason tooltip; `CONSIGNOR SPECTATOR` banner on `AuctionHouse`; `"Not at <Place> — read-only"` / `"Moved away"` / `"Deceased"` banner on stale `WindowHost` entry | Outbound actions and self-bidding strictly disabled; read-only inspection & `Breakdown` stay live | Zero state mutation |
| **Armed `Confirm in place` (All 7 Mandatory Triggers — §6.1)** | First click on any of the 7 lossy/irreversible actions enumerated in §6.1 | Button transforms in place into dynamically expanding confirmation block listing ALL triggered consequences (multi-warning merge) with **`[● Cancel]`** (left, initial focus) and `[Confirm]` (right) | Second press on `[Confirm]` commits; `[Cancel]` or `Esc` disarms cleanly | **Zero timeout** (never auto-dismisses; `accessibility-requirements.md:130`) |
| **Timed Feedback (Toasts, Refusals, Tooltips)** | Free-action summary on map, refused action, hover/lock tooltip | Non-modal overlays with screen-reader live announcements; first few tooltips show dismissible footer hint *"Middle-click or rest to pin; hover highlighted terms"* (rereadable in wiki) | Never carries a choice or blocks input | **Toast**: `3.0 s` (`toast_seconds`, player-adjustable `2–6 s`); **Refusal**: `2.0 s` (`refusal_seconds`); **Tooltip**: open `0.3 s` (`0–2 s`), lock `1.0 s` (`0.5–3 s`), close grace `0.3 s` (`0.3–2 s`) |

### 6.1 Seven Mandatory `Confirm in place` Triggers (Self-Contained)

Every trigger below transforms its triggering button in place into a dynamically expanding Cancel-focused prompt (**`[● Cancel]`** left and initially focused, **`[Confirm]`** right; **zero timeout**). Whenever an action hits **`>= 2` triggers simultaneously** (for example, pawning an unbound Unique Natal Treasure into a pool-capped shortfall, or consigning an unbound Natal *Chân Truyền* manual outside owner territory), **all triggered lines merge into ONE dynamically expanding `Confirm in place` prompt** with zero text clipping:

| # | Trigger | Channels Where It Fires | Mandatory Printed Consequence Copy | Outcome on Confirm / Cancel |
|---|---|---|---|---|
| **1** | **Unbound Natal Treasure outbound transfer** (`item_id == c.natal_item_id`, fallback `c.nurtured_id`) | Tier-1 Sell, Pavilion Pawn, Direct NPC Barter, Auction Consignment | Exact `natal_seasons` accumulated and exact `+X.X%` Natal bonus permanently lost (no heart-demon penalty; bond breaks immediately at consignment commit for Auctions) | Confirm clears Natal bond (`natal_item_id = ""`, `natal_seasons = 0`) and commits; Cancel keeps bond & item |
| **2** | **Pool-capped shortfall payout (`1 <= cap_avail < offer_raw`)** | Strictly: **`qty == 1` ordinary crafted sales** (`ctx.k != ""` & `not ctx.raw`), ***Phù Bảo* Branch 3 Collector resale**, and **Tier-2 Pavilion Pawn** (`cap_avail = min(floor(pool_balance), pawn_cap_rem)`) | Exact `cap_avail` paid today vs `offer_raw` and exact forfeited shortfall (`"Pool can pay <cap_avail> of <offer_raw> — forfeit <shortfall>?"`) | Confirm pays `cap_avail` (distinct from **atomic refusal** on `cap_avail < 1`, all raw-good sales, and all `qty > 1` bulk sales); Cancel keeps item |
| **3** | **Pawning any Unique / Signature item** (`unique == true` or `named != ""`) | Tier-2 Pavilion Pawn | Warns that a Unique / Signature heirloom leaves player possession (held in Showcase/vault for 2 years before Auction/expiry; Showcase re-buy costs `1.80×`) | Confirm pawns at `0.55×` (subject to cap); Cancel keeps item |
| **4** | **Committing a Tier-2 Direct NPC Barter trade** | `BarterWindow` (`Tier-2 Barter Tray`) | Summarizes player items given, NPC items received, bidirectional Spirit Stone boot (`You add` / `They add`), and final net appraisal verdict (plus `"Market-bought manual (max 0.55× resale)"` if receiving a `cong_phap`) | Confirm executes atomic swap & `MoneyLedger` boot transfer; Cancel keeps tray intact |
| **5** | **Committing an Auction Consignment** | `MarketWindow` (`Auctions` tab, `T−4..T−1`) | Exact `2%` deposit terms (`"2% deposit now · credited to 10% fee if sold · refunded if cancelled before T · forfeited if unsold"`), escrow lock until fire season `T`, `qty == 1` split notice if stacked, and over-cap reserve warning if `player_reserve > floor(effective_npc_cap × V_appraised)` | Confirm escrows `reserved_listing_fee` & moves `qty == 1` lot to `"auction:<id>"`; Cancel leaves purse & item unchanged |
| **6** | **Outside-territory sect-forbidden *Chân Truyền* manual outbound transfer** (`sect_owner_id != ""` and `sect_owner_id != current_market_sect_or_holder`) | **All 3 outside-territory outbound channels:** **Pavilion Pawn**, **Direct NPC Barter**, and **Auction Consignment** *(hard-refused inside owner territory)* | Prints **`-40` standing F16 leak risk** (`sects.md` F16) with owning sect name; on Pavilion Pawn also states black-market absorption (`destroyed_year = year`, never entering Showcase) and pricing rate: **`0.825×` (`1.5×` black-market bonus) ONLY when `not shelf_origin and not market_bought`, otherwise `0.55×`** | Confirm completes transfer & arms F16 leak discovery; Cancel keeps manual with zero standing risk |
| **7** | **Buying from the *Vạn Bảo Lâu* Appraised Showcase** | `MarketWindow` (`Pavilion` tab — Appraised Showcase) | Prints the **`1.80×` Showcase buy price vs `0.55×` instant Pawn resale spread** (plus `"Market-bought manual (max 0.55× resale)"` if `cong_phap`) so the player cannot accidentally incur a `69%` immediate spread loss | Confirm pays `1.80× V_appraised` into `"pool:<market_sect>"` and transfers item; Cancel leaves purse & Showcase unchanged |

---

## 7. Interaction Map

*Target input methods resolved from Platform Target: **Keyboard + Mouse (primary)** and **Gamepad (Partial)**; Touch is unsupported (PC desktop only). Every key binding below is the default and is rebindable via `GameMenu` (`design/ux/game-menu.md`, `hud.md` Platform Adaptation).*

### 7.1 Navigation Inputs

| Input | Platform | Action | Visual Response | Audio Cue (deferred `#38` + visual backup) | Notes |
|---|---|---|---|---|---|
| `Tab` / `Shift+Tab` | Keyboard | Move focus forward / backward within active zone | Double focus ring (`>= 3:1` contrast) moves to next control | Subtle wooden tick (visual focus ring backup) | Wraps inside locked tooltip; linear within Z6 / FullScreenHost |
| `F6` / `Shift+F6` | Keyboard | Jump between HUD zones (Z1 ↔ Z6 ↔ Map) | Focus ring moves to target zone's first control | — | Suspended inside locked tooltip or blocking event modal |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Keyboard | Cycle `MarketWindow` tabs (`Buy → Sell → Pavilion → Auctions`) or `BarterWindow` tabs (`Tier-1 ↔ Tier-2`) | Active tab plaque gains lit brass rim; body rebuilds immediately | Crisp page flip (active tab highlight + AccessKit `", selected"`) | Wraps around; syncs `WindowHost` title |
| `LT` / `RT` | Gamepad | Cycle `MarketWindow` / `BarterWindow` tabs (or jump section headings when on single-tab views) | Same as `Ctrl+Tab` | Crisp page flip | **`LB` / `RB` remain strictly reserved for HUD Z2 window buttons** (`hud.md:823`, `game_window.gd:219`) |
| `Up` / `Down` / `D-Pad` / Left Stick | Keyboard / Gamepad | Move selection between item rows, bidder cards, or stepper buttons | Focused row highlights with gold border; scroll container auto-scrolls to keep focused row visible | Soft parchment rustle | Spatial row-major navigation in 2-column Barter tray |
| `Home` / `End` | Keyboard | Jump to first / last section heading in body (`Section jumps`) | Scrolls body and focuses section heading | — | Suppressed when `LineEdit` / `SpinBox` has text focus |
| `Alt+←` / `Alt+→` / Mouse 4 / Mouse 5 | Keyboard / Mouse | Step backward / forward in `WindowHost` history | Replaces Z6 panel with adjacent history entry | — | Restores scroll; shows read-only stale banner if departed/moved/dead |
| `Ctrl+F` | Keyboard | Focus Search `LineEdit` (on `Buy` / `Sell` tabs) | Focus ring + text caret in Search field; selects existing query | — | No-op on `Pavilion`, `Auctions`, `BarterWindow`, `AuctionHouse` |
| `Q` / `F2` / Gamepad `Y` | Keyboard / Gamepad | Open locked `TooltipLayer` (`tooltip_open`) on focused item, price, pool, or bidder and move focus inside | Locked tooltip opens beside target with pin mark; focus enters links | Soft chime (visible tooltip + AccessKit announce) | `Q` suppressed while typing in `LineEdit`/`SpinBox` (IME-safe); **`F2` always works** |
| Right-Stick Click (`R3`) | Gamepad | Toggle **Inspect Mode** on `AuctionHouse` (`FullScreenHost`) | Spatial focus ring visits every lot stat, escrow line, and rival bidder tooltip | — | Reuses `interaction-patterns.md` **Inspect mode** |
| Mouse Wheel / Right Stick | Mouse / Gamepad | Scroll hovered/focused vertical scroll zone (`M5` list, `M6` Selected pane, `B4`/`B5` trays, `A4` bidders, `A6` log) | Antique-brass scrollbar tracks position smoothly | — | Never scrolls horizontally |

### 7.2 Action Inputs

| Input | Platform | Context (What must be focused) | Action | Immediate Feedback & Outcome | Animation | Audio Cue (visual backup) |
|---|---|---|---|---|---|---|
| Left Click / `Enter` / `Space` / Gamepad `A` | Mouse / KB / Pad | Item row in `Buy`, `Sell`, or `Pavilion` | Select item into pinned `M6` Selected pane | Row border turns light gold; `M6` populates price, `Breakdown` link, bulk steppers (if `qty > 1`), and action button; keyboard moves focus to first usable control in `M6` | Instant (`0 ms`) | Soft wood tap (gold border) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | Bulk stepper (`−10`, `−1`, `+1`, `+10`, `Max`) in `M6` | Adjust quantity within `[1 .. stack.qty]` (clamped by `Max`) | Updates qty label, exact iterative `sell_bulk` / `buy_bulk` total, cargo delta, and post-trade purse preview on the **same frame** | Instant (`0 ms`) | Light abacus click (live numbers) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Buy]` / `[Sell]` / `[Sell to Collector]` / `[Pawn]` / `[Buy Showcase]` | Commit safe Tier-1 trade immediately, OR arm Cancel-focused `Confirm in place` on any of the 7 triggers (§6.1: Natal, `1 <= cap_avail < offer_raw` shortfall on `qty == 1` crafted / *Phù Bảo* Branch 3 / Pawn, Unique Pawn, Showcase Buy `1.80× vs 0.55×`, outside-territory *Chân Truyền* `-40` F16 leak) | Safe trade runs `session.run(...)` via `MapScreen`'s `BackgroundCall`, refreshes view + Z1 purse same frame, shows `Reply strip`. Lossy trade expands merged `Confirm in place` with `[● Cancel]` focused left of `[Confirm]` | Reply strip slide-up `150 ms` (instant RM) | Jade clink on success; muffled refusal thud on error (Reply strip / Refusal note backup) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | **`M2` Cargo link (`Cargo: 142/400 wt ›`)** or inline **`[Inventory ›]`** link beside a `Cargo full` refusal | Emit `open_requested("inventory", "", "")` | Pushes `InventoryWindow` onto `WindowHost` history so player can equip a storage ring or free cargo and return via `Alt+←` | Instant swap (`0 ms`) | Soft page turn |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Plain │ Graded]` toggle in `M2` | Emit `setting_changed("spirit_stone_format", mode)` (`"plain"` ↔ `"graded"`) | `MapScreen` persists via `player_settings.set_value(...)` (`user://settings.cfg`), syncs `GameMenu` Settings, and losslessly re-renders all Spirit Stone numbers across `MarketWindow`, `BarterWindow`, `AuctionHouse`, and HUD Z1 top bar | Instant (`0 ms`) | Soft switch click (visual label swap) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Claim (N)]` pill in `M2` | Toggle inline Place Claim Box inset (`M2c`) | Expands/collapses `M2c` below tab bar (`<= 136 px` compact or swaps `M5`); focuses first `[Collect]` button on open | Slide-down `150 ms` (instant RM) | Soft latch click |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Collect]` / `[Collect All Fitting]` in `M2c` | Transfer claimed auction lot(s) from `"claim:<place_id>:<player_id>"` to player inventory | Checks `AC-TG-45` cargo cap atomically (showing `[Inventory ›]` link on refusal); updates `Claim (N)` count & cargo readout same frame; hides pill if `N == 0` | Instant (`0 ms`) | Jade clink / refusal thud |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | Spare-goods row, qty stepper, & `[Buy / Sell NPC]` in `BarterWindow` (`Tier-1 Spare Goods`, `B4t1–B6t1`) | Select spare good, adjust quantity, and execute `#30` `_exec_trade` via `action_requested("barter_tier1", ...)` | Applies clamped `#30` `haggle_prices` (`[0.84×, 0.792×]` finished goods), skips haggle on on-continent raw goods (`1.10×/0.90×`) & fixed `9 / 7` `linh_thach_khoang`, enforces `AC-TG-45` cargo cap (inline `[Inventory ›]` on refusal), and updates purse/cargo same frame | Reply strip `150 ms` (instant RM) | Jade clink / refusal thud |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | Item card checkbox in `BarterWindow` (`B4`/`B5` `Tier-2 Barter Tray`) | Toggle item in/out of Barter offer (`qty == 1` split on Tier-2) | Marks card `[✓]`, flags appraisal `⚠ Stale` (`#6E4600`), disables `Commit Barter` until re-appraised | Instant (`0 ms`) | Soft tap (checkbox + Stale badge) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[You add]` / `[They add]` / Boot `SpinBox` / `[Match Balance]` in `B6` | Adjust Spirit Stone boot (`0..purse` or `0..boot_max`) | Recomputes fairness bar over dark recessed trough (`✓ Will accept` / `✗ Short by X`) **live on the same frame without invalidating mirror appraisal cache** | Bar ease `120 ms` (instant RM) | Soft tick (live meter & text) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Propose / Appraise Barter]` in `B6` | Launch `MapScreen`'s single `BackgroundCall` running stateless `GameQuery.appraise_barter(s, ...)` (`N_mirror = 6` / Stage-2B, memoized in `GameSession._read_cache`) | Shows `"Appraising…"` busy state (`ADR-0006` one-job guard), then reveals `V_npc`, `g_eval`, `fit_raw`, and `✓/✗` fairness verdict when `_process()` reaps `is_done()`; enables `Commit Barter` if accepted | Spinner while running (static text in RM) | Chime on verdict (Fairness badge + AccessKit polite announce) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Commit Barter]` in `B6` | Arm Cancel-focused `Confirm in place` (§6.1 Trigger #4, merged with Natal Trigger #1 and/or outside-territory *Chân Truyền* `-40` F16 Trigger #6 if applicable) | Second press on `[Confirm]` dispatches `commit_barter`, transfers items & boot via `MoneyLedger`, stamps `market_bought` on manuals, and refreshes same frame | Reply strip `150 ms` | Jade clink (Reply strip backup) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Consign Lot]` / `[Cancel Consignment]` in `Auctions` tab | Arm `Confirm in place` (§6.1 Trigger #5: `2%` deposit terms, `qty == 1` split on stacked Tier-2, merged with Natal #1 and/or outside-territory *Chân Truyền* `-40` F16 #6) or cancel pre-`T` consignment at `0` penalty | Escrows/restores `reserved_listing_fee` on player side, updates `"auctions"` table & `Inventory` `Consigned` projection (`0 wt`) | Reply strip `150 ms` | Stamp/clink (Reply strip backup) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Opening Bid]`, `[Bid Min]`, `[Place Custom Bid]`, `[All-In Bid]`, `[Pass Lot]` in `A5` | Submit turn-stepped bid or pass on current Auction lot | Resolves deterministic NPC counter-bids immediately; updates leader, next min bid, spendable/escrow readout, Bid Log, and assertive Outbid/Hammer banner (transitioning to Lot Settled `A3s`) | Banner fade `150 ms` (instant RM) | Gavel tap on hammer; resonant chime on bid (Assertive banner backup) |
| Left Click / `Enter` / Gamepad `A` | Mouse / KB / Pad | `[Next Lot]` / `[View Final Summary]` (`A5s`) or `[Finish Auction]` (`A5f`) | Advance from Lot Settled interstitial to Lot `i+1` or Final Settlement Summary, or exit concluded AuctionHouse | Swaps to next lot's bidding floor, displays Final Settlement Summary (`A3f`), or closes `FullScreenHost` cleanly to `MarketWindow` (`Auctions` tab, Claim Box pill updated) | Cross-fade `150 ms` (instant RM) | Soft page turn / gavel close |
| `Ctrl+C` | Keyboard | Focused item row, focused price readout, or open `Breakdown` tooltip | Copy plain-text item summary or full formatted `Breakdown` to OS clipboard (`market.md:704`) | Brief non-blocking `Reply strip` / tooltip notice `"Copied to clipboard"` | Instant (`0 ms`) | None (text confirmation) |
| Right Click | Mouse | Any control inside `MarketWindow`, `BarterWindow`, `AuctionHouse` | Explicit **no-op** inside market/auction panels (except right-click on Z1a alert snoozes non-blocking alert per `hud.md:820`, and right-click on an NPC name link in `BarterWindow` opens their `CharacterWindow` Interact verbs) | Never opens undefined OS context menus | None | None |
| Middle Click / Hover / Click-on-static-text | Mouse | Any underlined price, item name, bidder name, pool, or term | Open/lock `TooltipLayer` nested `Breakdown` or `Item tooltip` | Shows lock bar along top edge during `tooltip_lock_delay`; clicks outside locked chain close & consume | Fade `100 ms` (instant RM) | None |
| `Esc` / Gamepad `B` | Keyboard / Gamepad | Any state inside these 3 screens | Executes 5-step internal `Esc` stack (§3) via `EscRouter` | Performs strictly one dismiss/disarm/blur/deselect/close step per press | Slide/fade `150 ms` (instant RM) | Soft back tap |

### 7.3 State-Specific Input Restrictions

| State | Input Restriction | Reason |
|---|---|---|
| **Text / Numeric Input Focused** (`Search`, `Reserve`, `Custom Bid`, `Barter Boot`) | All single-letter hotkeys (`C`, `I`, `P`, `Q`, `V`, `M`, `+`, `−`) suppressed via `InputGuards.is_text_input_active()` (guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`) | Vietnamese IME composition safety (`ADR-0010`, `hud.md:806`); `F2` (tooltip) and `Esc` (blur/cancel) remain active |
| **Off-Thread `BackgroundCall` Running** (Barter appraisal or session commit) | All mutating buttons disabled; `TooltipLayer.busy = true`; live locale switch blocked (`loc.t("err.busy.season_resolving")`) | `ADR-0006` Decision 6 strict single-job concurrency guard |
| **Look-Only Lock (`event_waiting`)** | All Tier-1, Pavilion, Barter, Auction, and Claim Box mutating actions disabled with `🔒` badge | Prevents state manipulation while a blocking event or mercy choice waits (`hud.md:36–43`, `_guard(true)`) |
| **Embargoed / Closed Market (Non-Member)** | All public Buy/Sell/Collector/Pawn/Showcase/Consign/Attend actions disabled | `regional-economy-trade.md` Rule 16 (`AC-RE-24`); Claim Box & private Barter remain open |
| **Consignor Spectator (`AuctionHouse`)** | `Opening Bid`, `+Min Step`, `Custom Bid`, `All-In Bid` disabled; `Pass` becomes `Advance Bidding` / `Watch Lot` | Hard ban on shill self-bidding (`market.md` Rule 10 Ch. 2C / F8) |
| **`FullScreenHost` (`AuctionHouse`)** | Clicking rival bidder names or Z1 resource boxes / panel-bound Z1a alerts does **not** navigate to Z6 | Z6 is hidden on Full Screens (`hud.md:219–222, 283`); names and alerts stay tooltip-only |

---

## 8. Data Requirements

> **Strict `ADR-0006` & `ADR-0013` Architectural Rules:** `MarketWindow`, `BarterWindow`, and `AuctionHouse` **NEVER** own game state, **NEVER** import or read `WorldDB` directly, **NEVER** call `session.rng`, **NEVER** call static `PlayerSettings.get()`/`set()` or perform direct `ConfigFile` I/O, and **NEVER** mutate state directly. All reads arrive as deep copies (`duplicate(true)`) from stateless `GameQuery` / `StateSnapshot` static functions; `StatSheet` builds **once per view refresh** inside `GameQuery.market_view` (`O(1)` vs `O(N_items)`), never per hover frame; and every `Breakdown` payload arrives as structured **`Breakdown.to_dict()`** (`{label, total, steps}`) formatted via dependency-injected `loc.fmt` / `loc.t()` (**strictly prohibiting** `Breakdown._fmt()`, `Breakdown.lines()`, and legacy `GameWindow.breakdown_tip()` at `src/ui/windows/game_window.gd:399–402`). All writes (and heavy read-only Barter mirror appraisals) execute off-thread through `MapScreen`'s single `BackgroundCall` `_job`.

| Data Element | Source System | Owner (NEVER UI) | `GameQuery` / `StateSnapshot` Read Method | Update Trigger (Specific) | Format / Shape | Null / Missing Handling |
|---|---|---|---|---|---|---|
| **Settlement Identity, Tier (`T0–T4`), Market Access (`Open`/`Embargoed`/`Closed`), & Stale Check** | Travel & Map (`#25`), Sects (`#26`), Regional Economy (`#43`) | Regional Economy (`#43`) / Sects (`#26`) | `GameQuery.market_view(s, place_id)` (`place`, `access`) | On open, after any committed job, on `End Turn`, on `WindowHost` history step | `{id, name, kind, max_tier, has_market, co_located, access_state, is_member, holding_sect_name}` | If `place_id` missing/invalid → `{"gone": true}` stale read-only view; if `not has_market` → Empty No-Market view |
| **Player Purse, Cargo Capacity, & `spirit_stone_format` Display Pref** | Character Stats (`#7`), Trade Goods (`#45`), Settings (`#34`) | Character (`#7`) / `MapScreen`'s `PlayerSettings` instance (`user://settings.cfg`, registered in `assets/data/ui_windows.json` `"settings"` as `"spirit_stone_format": {"default": "plain", "options": ["plain", "graded"]}`) | `GameQuery.market_view(s, place_id)` (`player`) + `MapScreen` injects `player_settings.value("spirit_stone_format")` into view (synced with `GameMenu` Settings) | On open, **same-frame** after every trade/commit (`AC-TG-50`), on `setting_changed` / `PlayerSettings.changed`, on `End Turn` | `{linh_thach: int, locked_escrow: int, spendable: int, cargo_wt: float, cargo_max: float, spirit_stone_format: "plain" \| "graded"}` | Missing setting defaults `"plain"`; `0` stones formats `"0 Hạ"` / `"0 Lower"` / `"0"` (never `""`) |
| **Commons Pool Liquidity & Seasonal Pawn Cap** | Regional Economy (`#43`), Market (`#20`) | Regional Economy (`#43`) (`MoneyLedger`, `m.player.pawn_paid_season`) | `GameQuery.market_view(s, place_id)` (`pool`) | On open, **same-frame** after every trade/pawn/showcase buy, on `End Turn` | `{balance: int, start_of_season: int, pawn_cap_total: int, pawn_cap_rem: int, is_off_continent: bool, breakdown: Breakdown.to_dict()}` | Off-continent displays `"Direct Purse (No regional pool cap)"`; `balance <= 0` displays `"0 LT (Pool Empty)"` |
| **Tier-1 Buy Shelf, Raw Pool View, & Rule 18 Par Manuals** | Market (`#20`), Item DB (`#13`), Công Pháp (`#9`), Trade Goods (`#45`) | Market (`#20`) / Item DB (`#13`) | `GameQuery.market_view(s, place_id)` (`buy_items[]`) | On open, after buy/sell commit, on `End Turn` (after `ensure_stock` / `restock_raw` post-secret-realm) | `[{id, kind, sub_kind, name, rarity, rarity_word, qty, wt, unit_price, breakdown: Breakdown.to_dict(), raw_cap_rem, shelf_protected, market_bought_manual_warning, origin_market, icon_path}]` | Empty `[]` → `"No goods on stall this season"`; empty `icon_path` → `PlaceholderArt`; `market_bought_manual_warning == true` on all `cong_phap` (incl. Rule 18) |
| **Player Sellable Inventory, Refusal States, & Phù Bảo Collector Offers** | Item DB (`#13`), Market (`#20`), Talismans (`#18`), Artifact Refining (`#16`) | Item DB (`#13`) / Market (`#20`) | `GameQuery.market_view(s, place_id)` (`sell_items[]`, `collector_offers[]`) | On open, **same-frame** after every sell/pawn/consign/collect, on `End Turn` | `[{id, kind, name, rarity, qty, wt, unit_price, bulk_preview_fn_params, breakdown: Breakdown.to_dict(), disabled_reason, badges[], is_natal, natal_seasons, natal_bonus_pct, is_phu_bao, charges, max_charges, collector_offer}]` | Empty `[]` → `"You carry nothing to sell"`; `disabled_reason != ""` grays button & prints reason |
| **Tier-2 Pavilion Showcase & Instant Pawn List** | Market (`#20`), Item DB (`#13`), Sects (`#26`) | Market (`#20`) (`"showcase:<place_id>"`, `"vault:<place_id>"`) | `GameQuery.market_view(s, place_id)` (`pavilion`) | On open, same-frame after pawn/showcase buy, on yearly `ensure_stock` | `{max_slots: int, vault_dest_name: String, showcase_items[{..., breakdown: Breakdown.to_dict(), market_bought_manual_warning}], pawn_items[{..., breakdown: Breakdown.to_dict(), shelf_origin, market_bought, black_market_mult}]}` | `max_slots == 0` prints vault forwarding note (`vault_dest_name` or `"nearest city"`); empty list prints `"None"` |
| **Direct NPC Barter View & Async Appraisal Result** | NPC Interaction (`#30`), Market (`#20`), Combat (`#21`), Relationships (`#46`) | Interaction (`#30`) / Market (`#20`) | `GameQuery.barter_view(s, npc_id)` + stateless **`GameQuery.appraise_barter(s, npc_id, player_ids, npc_ids)`** executed via `MapScreen`'s single `BackgroundCall` `_job`, memoized strictly inside non-serialized **`GameSession._read_cache`** keyed by **`(state_revision, npc_id, item_id, build_sig)`** | On open, on tray toggle (local UI selection), when `MapScreen._process()` reaps `BackgroundCall.is_done()` (discarded if closed or switched NPC), on commit, on `End Turn` | `{npc: {id, name, realm, portrait, attitude, band, will_tier1, will_tier2, will_unique, lever, decline_consequence, cash_max, co_located, alive}, tier1_buy[], tier1_sell[], player_t2[], npc_t2[{..., market_bought_manual_warning}], appraisal: {fresh, g_eval, fit_raw, v_npc_map, ask_total, boot_max, verdict, breakdown: Breakdown.to_dict()}}` | Missing portrait → `PlaceholderArt`; `cash_max == 0` prints `"0 disposable Spirit Stones — item-for-item only"`; `!alive`/`!co_located` → stale read-only banner |
| **Staggered Periodic Auctions & Live Bidding State (21st `WorldDB` Table `"auctions"`)** | Market (`#20`), Sects (`#26`), Time & Turn (`#4`) | Market (`#20`) (`WorldDB` `"auctions": "c"` table) | `GameQuery.market_view(s, place_id)` (`auctions`) & `GameQuery.auction_view(s, auction_id)` | On open, on consign/cancel, on entering season `T` (`status = "open"`), after each bid/pass/lot-settle step, on `End Turn` | `{local_auction: {id, status, fire_season, seasons_left, consign_open, player_lots_count, consign_max, lots[{..., market_bought_manual_warning, breakdown: Breakdown.to_dict(), settlement}], active_lot_idx, phase: "bidding" \| "lot_settled" \| "concluded", current_bid, leader_id, next_min_bid, bidders[], log[], final_summary}, regional_calendar[]}` | Off-continent or no scheduled auction → `"No Periodic Auctions scheduled here"`; missing bidder medallion → `PlaceholderArt` |
| **Place Claim Box Contents (`"claim:<place_id>:<player_id>"`)** | Market (`#20`), Item DB (`#13`) | Market (`#20`) / Item DB (`#13`) | `GameQuery.market_view(s, place_id)` (`claim_box[]`) & `GameQuery.claim_box(s, place_id)` | On open, after auction settle, after `[Collect]`, on `End Turn` | `[{id, name, kind, rarity, wt, source_reason, source_year, source_season, fits_cargo, icon_path}]` | Empty `[]` → hides `Claim (N)` pill in `M2`; inset shows `"No unclaimed lots waiting here"` |
| **Projected `Consigned` Inventory Rows (`0 wt`)** | Market (`#20`), Item DB (`#13`) | Market (`#20`) / Item DB (`#13`) | `GameQuery.inventory(s)` (`items[]` with `consigned: true, carried_wt: 0.0`) | On Inventory open, after `consign`/`cancel_consignment`/auction settle | Existing `Inventory` item schema + `{consigned: true, auction_place_name, carried_wt: 0.0}` | Omitted when player has `0` consigned lots; never double-counts cargo |
| **Blocking Event / Mercy Lock State** | Time & Turn (`#4`), Event Engine (`#23`) | `GameSession` (`TurnController`) | `StateSnapshot.is_look_only(s)` / `WindowHost.is_locked` | On open, on event arrival/resolution, on `End Turn` | `bool` + `blocker_title: String` | Defaults `false` if no blocker; `true` applies `🔒` across all mutating controls |

---

## 9. Events Fired & Session Actions

> **Strict `ADR-0006` Event & Mutation Contract:** `src/ui/` **never** connects to `GameSession` signals. Windows emit UI-layer signals (`action_requested`, `open_requested`, `setting_changed`, `back_requested`, `leave_decided`) to `MapScreen` / `WindowHost` / `FullScreenHost`, which executes `GameSession.run(...)` or read-only `GameQuery.appraise_barter(...)` off-thread via `MapScreen`'s single `BackgroundCall` `_job` (one job at a time), reaps completion non-blockingly in `MapScreen._process()` via `is_done()`, consumes the returned `Dictionary` (`{ok, reason, lines, events}`), updates `Reply strip` / `Refusal note` / Z1 HUD, and calls `refresh()`. Persistent state mutations are flagged **`[PERSISTENT]`**.

| Player Action | UI Signal Fired | `GameSession` Action / Job (`BackgroundCall`) | Payload / Args | Returned `result.events` / Notes |
|---|---|---|---|---|
| **Tier-1 Buy / Buy Bulk** `[PERSISTENT]` | `action_requested("buy_bulk", [place_id, item_id, qty])` | `GameSession.buy_bulk(item_id, qty)` (`_guard_mutating`) | `{place_id, item_id, qty}` | Consumes `market_bought` event (`lines`, `bought_id`, new purse/pool/cargo); refreshes same frame (`AC-TG-50`). |
| **Tier-1 Sell / Sell Bulk** `[PERSISTENT]` | `action_requested("sell_bulk", [place_id, item_id, qty, confirmed_flags])` | `GameSession.sell_bulk(item_id, qty, confirmed)` (`_guard_mutating`) | `{place_id, item_id, qty, confirmed_flags}` | Consumes `market_sold` event; updates iterative `q_sold` slippage & `Reply strip`; `confirmed_flags` records Natal / `qty == 1` shortfall confirmations. |
| **Phù Bảo Private Collector Resale** `[PERSISTENT]` | `action_requested("sell_phu_bao_collector", [place_id, item_id, confirmed])` | `GameSession.sell_phu_bao_collector(item_id, confirmed)` (`_guard_mutating`) | `{place_id, item_id, confirmed}` | Consumes `collector_sold` event; zero mutation to `(talisman, 4)` `sell_pl`/`S`/`q_sold`. |
| **Tier-2 Pavilion Pawn** `[PERSISTENT]` | `action_requested("pawn_item", [place_id, item_id, confirmed_flags])` | `GameSession.pawn_item(item_id, confirmed_flags)` (`_guard_mutating`) | `{place_id, item_id, confirmed_flags}` | Consumes `pavilion_pawned` event (`dest`: showcase / vault / black_market; `0.825×` iff outside-territory forbidden manual with `not shelf_origin and not market_bought`, else `0.55×`); updates `pawn_cap_rem`. |
| **Tier-2 Pavilion Showcase Buy** `[PERSISTENT]` | `action_requested("buy_showcase", [place_id, item_id, confirmed])` | `GameSession.buy_showcase(item_id, confirmed)` (`_guard_mutating`) | `{place_id, item_id, confirmed}` | Consumes `showcase_bought` event; transfers item from `"showcase:<place_id>"` to player (`Confirm in place` prints `1.80×` vs `0.55×` spread). |
| **Direct Barter — Tier-1 Trade** `[PERSISTENT]` | `action_requested("barter_tier1", [npc_id, side, item_id, qty])` | `GameSession.interact(npc_id, "trade_t1", {...})` (`_guard_mutating`) | `{npc_id, side, item_id, qty}` | Consumes `npc_traded` event; enforces clamped Tier-1 finished haggle (`[0.84×, 0.792×]`), raw (`1.10×/0.90×`) & `linh_thach_khoang` (`9 / 7`) exemptions, `AC-TG-45` cargo cap, and `origin_market` preservation. |
| **Direct Barter — Appraise (Mirror Duels)** | `action_requested("appraise_barter", [npc_id, player_ids, npc_ids])` | Stateless **`GameQuery.appraise_barter(s, npc_id, player_ids, npc_ids)`** via `MapScreen`'s single `BackgroundCall` `_job` (`ADR-0006` one-job guard; memoized strictly in non-serialized `GameSession._read_cache`) | `{npc_id, player_item_ids[], npc_item_ids[]}` | **No persistent write.** Cached by `(state_revision, npc_id, item_id, build_sig)`. Reaped non-blockingly in `MapScreen._process()` via `is_done()` (discarded if `BarterWindow` closed or switched NPC — never synchronously joined on close; synchronous `finish()` strictly on `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE`). Updates Fairness Meter politely via AccessKit. |
| **Direct Barter — Commit Tier-2 Trade** `[PERSISTENT]` | `action_requested("commit_barter", [npc_id, player_ids, npc_ids, boot_dir, boot_amt, confirmed])` | `GameSession.commit_barter(...)` (`_guard_mutating`) | `{npc_id, player_item_ids[], npc_item_ids[], boot_dir, boot_amt, confirmed}` | Consumes `barter_completed` event; transfers items (`qty == 1` split) & boot via `MoneyLedger` (`gap == 0`), stamps `market_bought` on manuals, arms `-40` F16 if outside-territory *Chân Truyền*. |
| **Auction — Consign Lot** `[PERSISTENT]` | `action_requested("auction_consign", [auction_id, item_id, reserve, confirmed])` | `GameSession.auction_consign(auction_id, item_id, reserve)` (`_guard_mutating`) | `{auction_id, item_id, reserve, confirmed}` | Consumes `auction_consigned` event; splits `qty == 1` on stacked Tier-2 items, escrows `reserved_listing_fee` on player side, moves item to `"auction:<id>"`, arms `-40` F16 if outside-territory *Chân Truyền*, and schedules late `WorkerThreadPool` mirror precompile if `T−2`/`T−1`. |
| **Auction — Cancel Consignment** `[PERSISTENT]` | `action_requested("auction_cancel_consign", [auction_id, lot_id])` | `GameSession.auction_cancel_consign(auction_id, lot_id)` (`_guard_mutating`) | `{auction_id, lot_id}` | Consumes `auction_consign_cancelled` event; refunds `reserved_listing_fee` (`0` penalty) & returns item before fire `T`. |
| **Auction — Attend Open Auction** | **`action_requested("auction_enter", [auction_id])`** (never raw `open_requested`) | `GameSession.auction_enter(auction_id)` via `MapScreen`'s `BackgroundCall` (`_guard_mutating`) | `{auction_id}` | `MapScreen` guards entry via `BackgroundCall` first; on `{ok: true}`, opens `AuctionHouse` in `FullScreenHost` (`0` seasons). |
| **Auction — Place Bid / All-In / Pass / Leave** `[PERSISTENT]` | `action_requested("auction_bid" \| "auction_pass" \| "auction_leave", [...])`; on `← Back to map` / `Esc` while active, `FullScreenHost` calls **`AuctionHouse.ask_leave()`** → `action_requested("auction_leave", [auction_id])` → **`leave_decided(true)`** | `GameSession.auction_bid(auction_id, amount)` / `auction_pass(auction_id)` / `auction_leave(auction_id)` (`_guard_mutating`) | `{auction_id, lot_idx, bid_amount}` | Consumes `auction_stepped` / `auction_lot_settled` / `auction_concluded` events (`MoneyLedger.new(db, player)` 4-leg settlement, `gap == 0`, Claim Box overflow). On `auction_leave` confirm completion, emits `leave_decided(true)` so `FullScreenHost` closes cleanly (cancel emits `leave_decided(false)`). |
| **Place Claim Box — Collect Lot(s)** `[PERSISTENT]` | `action_requested("collect_claim_box", [place_id, item_ids])` | `GameSession.collect_claim_box(place_id, item_ids)` (`_guard_mutating`) | `{place_id, item_ids[]}` | Consumes `claim_collected` event; checks `AC-TG-45` cargo cap atomically; works even if market is Embargoed/Closed. |
| **Toggle `Plain / Graded` Format** | `MarketWindow` emits **`setting_changed("spirit_stone_format", mode)`** (never static `PlayerSettings.set()` or direct `ConfigFile` I/O from the view) | **Null** (no `GameSession` action — pure presentation setting handled by `MapScreen` via instance **`player_settings.set_value("spirit_stone_format", mode)`**) | `{key: "spirit_stone_format", value: "plain" \| "graded"}` | Backed by `assets/data/ui_windows.json` `"settings"` registration (`{"default": "plain", "options": ["plain", "graded"]}`); persists to `user://settings.cfg`, syncs `GameMenu` Settings via `PlayerSettings.changed`, triggers presentation refresh across Z1 & open panels; zero `WorldDB` or `rng` touch. |
| **UI-Only Navigation / Inspection** (Tab switch, Search, Filter, Select Row, Boot Adjust, Open/Pin Tooltip, `Ctrl+C` Copy, `Claim (N)` Drawer Toggle, `M2` Cargo `[Inventory ›]` Link, **`MarketWorldEconomyBtn`**) | Local UI state / `TooltipLayer` / `open_requested("inventory", "", "")` / **`open_requested("economy", market_id, "")`** | **Null** (deliberately no gameplay event or state write) | N/A | Zero `WorldDB` writes and zero `session.rng` draws (`ADR-0006`). |

---

## 10. Transitions & Animations

All animations route strictly through `hud.md:870`'s **central motion helper** so the Reduced Motion setting governs every transition uniformly. No logic, test, or input waits on an animation to finish.

| Transition / Animation | Trigger | Direction / Type | Duration (ms) | Easing | Interruptible? | Reduced Motion Behavior |
|---|---|---|---|---|---|---|
| **Z6 Panel Enter** (`MarketWindow` / `BarterWindow`) | Open from map bubble, panel, or Z1a alert | Slide in from left (`WindowHost` `motion_fast`) | `150 ms` | Ease-out cubic | Yes | **Instant (`0 ms`)** — snaps directly to open position |
| **Z6 Panel Exit** | Close (`×` / `Esc` / `B`) | Slide out to left (`motion_fast`) | `150 ms` | Ease-in cubic | Yes | **Instant (`0 ms`)** — snaps closed |
| **Full Screen Enter / Exit** (`AuctionHouse`) | `Attend Auction` / `Finish` / `Back to map` confirm | Cross-fade over `#1A0F0A` opaque rosewood backdrop (`motion_fast`) | `150 ms` | Ease-in-out | Yes | **Instant (`0 ms`)** — immediate cut |
| **Tab Switch / Item Selection** | `Ctrl+Tab`, `LT`/`RT`, or clicking item row | Instant layout swap + gold border highlight | `0 ms` | None | Yes | Instant (`0 ms`) |
| **Inline Claim Box Drawer (`M2c`)** | Click `Claim (N)` pill | Vertical reveal slide | `150 ms` | Ease-out | Yes | **Instant (`0 ms`)** — snaps open/closed |
| **Reply Strip Reveal** (`M7` / `B7`) | Action completion | Slide up above bottom edge (`motion_fast`) | `150 ms` | Ease-out | Yes | **Instant (`0 ms`)** — appears immediately |
| **Barter Fairness Meter Fill** (`B6`) | Boot `SpinBox` change or Appraisal verdict | Horizontal bar ease (`interaction-patterns.md` Stat bar) | `120 ms` | Ease-out | Yes | **Instant (`0 ms`)** — snaps to exact fill |
| **Barter `"Appraising…"` Busy Indicator** | Off-thread `BackgroundCall` active | Subtle rotating brass seal icon beside `"Appraising…"` | Continuous (`1,200 ms`/rev) while job runs | Linear | Auto-stops on finish | **Static icon + printed `"Appraising…"` text** (zero rotation) |
| **Auction Outbid / Hammer Banner** (`A2`) | Rival bid or lot settlement | Opacity fade-in (`motion_fast`); **zero flash > 1/s** (Harding FPA `<= 3/s` safe) | `150 ms` | Ease-out | Yes | **Instant (`0 ms`)** — banner swaps immediately |
| **Z1 Purse Number Tick & Loss Flash** (shared with `hud.md:863–870`) | Trade / Pawn / Auction settlement | Number tick + brief loss flash | `150 ms` | Ease-out | Yes | **Instant (`0 ms`)** — immediate value + printed `"−X"` change text |
| **Tooltip Open / Lock Bar** (`ADR-0005`) | Hover / `tooltip_delay` / `tooltip_lock_delay` | Fade (`100 ms`) + top-edge lock progress bar (`tooltip_lock_delay`) | `100 ms` / `1,000 ms` | Linear | Yes | **Instant (`0 ms`)** fade; static `"Locked"` mark once timer elapses |

---

## 11. Input Method Completeness Checklist

*Matching Platform Target: **PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)** (`project.yaml` / `hud.md` Platform Adaptation). Touch is intentionally omitted as unsupported on PC Desktop.*

**Keyboard**
- [x] All interactive elements across `MarketWindow`, `BarterWindow`, and `AuctionHouse` are reachable using `Tab`, `Shift+Tab`, `Ctrl+Tab`, `F6`, and arrow keys alone (§7.1, §12.3).
- [x] Tab order follows visual reading order (frame → status row → tab bar → search/filters → body rows → pinned Selected/Consign pane → reply strip; left-to-right, top-to-bottom within each zone, §12.3).
- [x] Every action achievable by mouse (buy/sell bulk, tooltip `Breakdown` via `Q`/`F2`, copy via `Ctrl+C`, Claim Box toggle, Barter tray toggle & boot adjustment, Auction bidding) is achievable by keyboard (§7.1–7.2).
- [x] Focus is visible at all times with a `>= 3:1` contrast double focus ring (`RosewoodTheme.focus_ring`, §12.1).
- [x] Focus does not escape a locked tooltip or an armed `Confirm in place` / leave-confirmation prompt until dismissed or resolved (§3, §7.1).
- [x] `Esc` follows the exact 5-step internal priority stack via `EscRouter` and never quits the game from within these screens (§3, §7.2).

**Mouse**
- [x] Hover states defined for all interactive elements (rosewood-to-lit-brass rim on buttons/tabs, gold border on rows, underline cue on tooltip links; information readouts never have button frames or hover-button cues).
- [x] Clickable hit targets are at minimum `32×32 layout px` (`>= 24×24 screen px` at `75%` `UiScale`), including all 5 bulk steppers (`−10 / −1 / +1 / +10 / Max`) kept out of table rows inside `M6` (`HFlowContainer`, §5.2, §5.4).
- [x] Right-click behavior explicitly defined (no-op on market/auction controls; opens NPC verbs on NPC links in `BarterWindow`; snoozes non-blocking Z1a alerts per `hud.md`, §7.2).
- [x] Scroll wheel behavior defined in every scrollable zone (`M5`, `M6`, `M2c`, `B4`, `B5`, `A4`, `A6` vertical-only, §5.3, §7.1).

**Gamepad (Partial)**
- [x] All interactive elements reachable with D-Pad and left stick; `AuctionHouse` Full Screen adds `R3` **Inspect mode** so dense lot stats and rival bidder tooltips remain 100% reachable (§7.1).
- [x] Face button mapping documented and consistent with platform conventions (`A` activate/confirm, `B` `Esc`/back, `Y` locked tooltip, `X` snooze alert / NPC verbs, §7.1–7.2).
- [x] No action requires analog stick precision or mouse-only drag-and-drop (all Barter tray additions use click/press checkboxes and `SpinBox`/button steppers, §7.2).
- [x] Trigger and bumper shortcuts documented consistently (`LT`/`RT` cycle panel tabs/sections; `LB`/`RB` stay strictly reserved for HUD Z2 window buttons, §7.1).
- [x] Controller disconnection while any screen is open is handled gracefully: game state is turn-based with zero real-time timers, inputs switch seamlessly to keyboard/mouse at any moment (`accessibility-requirements.md:125`), and HUD displays the standard controller-disconnect `Toast` (`interaction-patterns.md:70`) without dropping active Barter trays or Auction lot state.

**Touch**
- *N/A — Touch is not a supported platform input for Ten Thousand Daos (PC Desktop only).*

---

## 12. Accessibility Requirements

*Committed project tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support** (`design/accessibility-requirements.md:37`, WCAG 2.1 Level AA).*

### 12.1 Text & Non-Text Contrast Requirements (Art Bible §4 & Accessibility Standards)

| Element | Surface / Background | Required Ratio | Target Palette (Art Bible §4) | Pass? |
|---|---|---|---|---|
| **Primary body text, item prices, numbers** (`>= 16 px` at `>= 100%` `UiScale`) | Parchment (`#E3D4AE`, darkest `#D8C7A0`) | `>= 4.5:1` (WCAG AA) | Iron-gall ink `#2B2118` (`10.0:1` / `9.4:1`) | Pass |
| **Tooltip secondary / Breakdown lines** (`>= 14 px` at `>= 100%` `UiScale`) | Parchment (`#E3D4AE`) | `>= 4.5:1` | Iron-gall ink `#2B2118` (`9.4:1+`); Gilt `#5E4316` (`5.5–6.0:1`) — **never** `#C9A25A` (`1.5:1` banned) | Pass |
| **Button labels, tab labels, frame titles, `🔒 Locked` badge** (`>= 16 px`) | Carved Rosewood (`#2A1A12`, lightest `#40291B`) | `>= 4.5:1` | Bone `#E8D9B5` (`12.0:1` / `9.7:1`); Brass headings `#C9A25A` (`7.0:1` / `5.7:1`). **Prerequisite:** update `GameWindow.lock_badge()` (`src/ui/windows/game_window.gd:362`) from `12 px → 16 px` before shipping `MarketWindow`/`BarterWindow`/`AuctionHouse` | Pass |
| **On-parchment amber warnings (`Stale Appraisal`, `Over-Cap Reserve`, `Pool Shortfall`, `End-of-T Auto-Resolve`, Claim Box overflow)** (`>= 16 px`) | Parchment (`#E3D4AE`, darkest `#D8C7A0`) | `>= 4.5:1` | Art Bible §4 on-parchment amber **`#6E4600`** strictly — **never** wood-only `#E0A040` on parchment | Pass |
| **Underlined concept / Breakdown terms** | Parchment (`#E3D4AE`) vs Rosewood (`#2A1A12`) | `>= 4.5:1` | Cinnabar `#84191B` (`5.8:1+`) on parchment ONLY; Light Cinnabar `#E88A78` (`6.7:1` / `5.4:1`) on wood — **never** `#84191B` on wood (`1.9:1` banned) | Pass |
| **Commit buttons (`Buy`, `Sell`, `Pawn`, `Commit Barter`, `Bid`)** | Carved Rosewood / Gold `CommitButton` plaque | `>= 4.5:1` text / `>= 3:1` rim | **Cinnabar `#84191B` strictly excluded** (reserved solely for `End turn`, event choices, and parchment terms per `art-bible.md:182` & `market.md:668`); strictly **one** gold `CommitButton` per active pane/footer | Pass |
| **Barter Fairness Meter fill** | **Dark recessed trough (`#1B120C` / `#2A1A12`)** (NEVER directly on parchment) | `>= 3:1` (WCAG 1.4.11) | Green (`#5BD66B`), amber (`#E0A040`), and red (`#E5384F`) fills sit strictly inside a dark recessed trough (`#1B120C` / `#2A1A12`) so all three fills exceed `3:1` against the trough — **forbidding light green `#5BD66B` directly on `#E3D4AE` parchment** | Pass |
| **Focus ring, rarity frames on `#1B120C` tile ground, scrollbars** | Adjacent parchment / dark wood | `>= 3:1` (WCAG 1.4.11) | Double focus ring (`Bone` + inner contrast stroke); rarity frames verified `>= 3:1` against `#1B120C` | Pass |
| **Disabled controls & search-dimmed rows** | Parchment / Rosewood | `>= 4.5:1` text | Flat faint outline with muted readable ink/bone (never dimmed below `4.5:1`) | Pass |

*(Implementation prerequisites gated before Phase C1 visual sign-off: [1] update `GameWindow.lock_badge()` at `src/ui/windows/game_window.gd:362` from `12 px → 16 px`; [2] move `TooltipLayer` onto a high `CanvasLayer` before shipping the `< 1500 px` `OptionButton` category selector.)*

### 12.2 Colorblind-Safe Non-Color Backups (Protanopia / Deuteranopia — Coblis Verified)

| Element | Color Signal | Non-Color Redundant Indicator |
|---|---|---|
| **Item Rarity** (`Phàm`..`Thánh`) | 6 rarity colors (`LinkStyle`) on regular-weight item name & `56 px` tile rim | Printed rarity word (`Phàm`, `Hạ`, `Trung`, `Thượng`, `Cực`, `Thánh`) on every row, tooltip header, and accessible name (`AC-ID-82`) |
| **NPC Relation & Bidder Names** | Relation color (`Friend` blue / `Neutral` ink / `Hostile` warm rust) | **Bold** weight (distinguishing people from regular-weight items) + explicit band word (`Warm +18`, `Hostile -50`) in header/tooltip |
| **Barter Fairness Meter & Will/Won't Badge** | Green/amber/red meter fill over **dark recessed trough (`#1B120C` / `#2A1A12`)** | Explicit glyph + printed words: **`✓ Will accept`** vs **`✗ Short by <X> LT`** and **`✓ Will trade Tier-2`** vs **`✗ Attitude too low`** |
| **Price / Purse / Stat Deltas** | Green gain / red loss marks | Explicit **`▲` / `▼`** arrows and **`+` / `−`** signs with numeric values; numbers stay in iron-gall ink |
| **Item & Channel Restrictions** | `Person card` text-pill tint / disabled row | Printed `16 px` text-pill badges: `Rule 18`, `Local`, `Origin: <M>`, `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, `0.55× Shelf`, `0.79× Elixir`, `0.80× Auction`, `Natal`, `Pool Low`, `🔒 Locked` (`16 px`) |
| **Over-Cap Reserve / Pool Shortfall / Stale / Auto-Resolve Warnings** | On-parchment amber **`#6E4600`** (never `#E0A040` on parchment) | Triangle warning glyph **`⚠`** + explicit sentence stating exact numbers forfeited or auto-resolved |
| **Missing Art / Icons / Medallions** | Magenta stripes | `PlaceholderArt` diagonal stripes + explicit printed `PLACEHOLDER` tooltip (never an ambiguous empty frame) |

### 12.3 Exact Focus Order (Tab Sequence)

- **`MarketWindow` (`WindowHost`):**
  1. `M1` Frame controls: `< Back` → `> Forward` → `× Close`
  2. `M2` Status row: `Commons Pool` (tooltip stop) → **`Cargo` (`Cargo: 142/400 wt ›` clickable `TextButton` link emitting `open_requested("inventory", "", "")` + Carry Breakdown tooltip)** → `[Plain / Graded]` toggle → `[Claim (N)]` pill (when visible)
  3. `M2c` Claim Box inset (when expanded): `[Collect All Fitting]` → each lot's `[Collect]` button top-to-bottom (plus inline `[Inventory ›]` link on `Cargo full` refusal)
  4. `M3` Tab bar: `Buy` → `Sell` → `Pavilion` → `Auctions`
  5. `M4` Search & Filter (`Buy`/`Sell` only): `Search LineEdit` → Category chips left-to-right (`>= 1500 px`) OR inline `Category OptionButton` (`< 1500 px`)
  6. `M5` Body list: Section headings (`Section jumps`) interleaved with item rows (and `Phù Bảo Collector` / `Attend Auction` / `Cancel Consignment` buttons) top-to-bottom
  7. `M6` Selected / Consign pane: Price `Breakdown` link → Bulk steppers (`−10`, `−1`, `+1`, `+10`, `Max`, when `qty > 1`) OR Reserve `SpinBox` → Primary action button → inline `[Inventory ›]` link (when `Cargo full` refusal is active) → armed `Confirm in place` (**visual left-to-right order matches Tab order: `[● Cancel]` left and initially focused → `[Confirm]` right**)
  8. `M7` Reply strip (when visible): `× Dismiss` button
  *(Decorative `56 px` item tiles and `PlaceholderArt` frames have `focus_mode = FOCUS_NONE`; the enclosing row button carries the full accessible name.)*
- **`BarterWindow` (`WindowHost`):**
  - **Shared Header (`B1–B3`):** `B1` Frame (`<`, `>`, `×`) → `B2` NPC name link + `Will / won't` tooltip stop + clickable `Cargo` (`used/max ›` → `open_requested("inventory", "", "")`) → `B3` Tabs (`Tier-1 Spare Goods`, `Tier-2 Barter Tray`).
  - **`Tier-1 Spare Goods` Tab (`B4t1–B6t1`):** `B4t1` `NPC Spare Goods (Buy)` rows top-to-bottom → `B5t1` `Your Tier-1 Goods (Sell)` rows top-to-bottom → `B6t1` Selected Price `Breakdown` tooltip stop → Quantity stepper (`−10`, `−1`, `Qty`, `+1`, `+10`, `Max` when `qty > 1`) → `[● Buy / Sell NPC]` primary button (plus inline `[Inventory ›]` link on `Cargo full` refusal, or armed `[● Cancel]` → `[Confirm]` if Natal/forbidden) → `B7` Reply strip `×`.
  - **`Tier-2 Barter Tray` Tab (`B4–B6`):** `B4` `Your Offer` cards top-to-bottom → `B5` `Their Unequipped Surplus` cards top-to-bottom → `B6` `[You add]` / `[They add]` → Boot `SpinBox` → `[Match Balance]` → `[Propose / Appraise Barter]` → `[● Commit Barter]` (or armed `[● Cancel]` → `[Confirm]`) → `[Reset Tray]` → `B7` Reply strip `×`.
- **`AuctionHouse` (`FullScreenHost`):**
  1. Z1 Top bar (tooltip-only on Full Screen) → 2. Z1a Alert row (tooltip-only) → 3. `A1` `← Back to map` → 4. `A3` Lot Card tooltip stop (or `A3s`/`A3f` Settlement Summary rows when settled/concluded) → 5. `A4` Rival Bidder tooltip stops top-to-bottom (during active bidding) → 6. `A5` **`Spendable / Locked Escrow` Breakdown tooltip stop** → `[● Opening Bid]` / `[● Bid Min]` → `Custom Bid SpinBox` → `[Place Custom Bid]` → `[All-In Bid]` → `[Pass Lot]` (or `[● Next Lot]` / `[● View Final Summary]` / `[● Finish Auction]` when settled/concluded) → 7. `A6` Bid Log toggle & rows.

### 12.4 AccessKit Screen Reader Announcements (Godot 4.7 `AccessibilityServer.AccessibilityLiveMode`)

> **Godot 4.7.1 Engine Compliance (`control-manifest.md:152, 210`):** Every live region sets `Control.accessibility_live` strictly via **`AccessibilityServer.LIVE_POLITE`** or **`AccessibilityServer.LIVE_ASSERTIVE`** (never deprecated `DisplayServer.AccessibilityLiveMode`). Tri-state OS queries (`accessibility_screen_reader_active()`, `accessibility_should_reduce_animation()`) compare strictly against `== 1`.

| State Change / Control | Accessible Name / Announcement Text | Live Mode & Timing |
|---|---|---|
| **Item Row Focus** (`Market` / `Pavilion` / `Barter`) | `"<Name>, <Kind>, <Rarity Word>, <Tier/Grade>, <Formatted Price> Spirit Stones, <Badges e.g. Rule 18, Bound — cannot be sold>"` (for Z1 / Graded mode, appends exact integer + full 4-tier breakdown) | On focus (`LIVE_OFF`) |
| **Active Tab Focus** | `"Buy, selected"` / `"Pavilion, selected"` / `"Auctions — Open, selected"` | On focus (`LIVE_OFF`) |
| **Search Match Count Update** | `"18 of 24 items match"` (or `"0 of 24 items match"`) | `AccessibilityServer.LIVE_POLITE` (debounced `250 ms` after typing pauses) |
| **`Reply strip` Action Result** | `"Bought 5 Tinh Thiết for 80 Spirit Stones. Purse 1,160."` | `AccessibilityServer.LIVE_POLITE` (on job completion) |
| **Barter Appraisal Complete** | `"Appraisal ready: Will accept. Your offer valued at 7,388 Spirit Stones."` (or `"Short by 680 Spirit Stones."`) | `AccessibilityServer.LIVE_POLITE` (when `MapScreen._process()` reaps `BackgroundCall.is_done()`) |
| **`Plain / Graded` Format Switched** | `"Spirit Stone display set to Graded (100×)"` / `"set to Plain integers"` | `AccessibilityServer.LIVE_POLITE` (on toggle press) |
| **Armed `Confirm in place`** | `"Confirm required: Pawning Cửu Tiêu Trảm Yêu Kiếm breaks Natal bond (+10.6%), pawns a Unique item, and forfeits 15,520 Spirit Stones due to pool cap. Focus on Cancel."` | `AccessibilityServer.LIVE_ASSERTIVE` (on arm) |
| **`Refusal note` / Blocked Action** | `"Cannot buy: Cargo full — free 8 weight first."` / `"Locked while an event waits (look only)."` | `AccessibilityServer.LIVE_ASSERTIVE` (on refused attempt) |
| **Auction Outbid / Hammer / Auto-Resolve Warning** | `"Outbid! Lý Thanh Phong bid 6,300 Spirit Stones. Next minimum bid 6,615."` / `"Hammer! Sold to Lý Thanh Phong for 7,560 Spirit Stones."` | `AccessibilityServer.LIVE_ASSERTIVE` (immediately on step/settle) |

### 12.5 Cognitive Load Assessment

At any moment, the player tracks **5 primary streams** (within the `7 ± 2` working-memory bound): (1) Purse & Escrow, (2) Cargo Headroom, (3) Local Pool / Counterparty Liquidity, (4) Active Item/Lot Value, and (5) Action Consequence (`Confirm in place` / Fairness verdict). Secondary complexity (`p_loc`, `sf`, `st`, `ch`, `m_buy`/`m_sell`, `tar_in`, `slip`, `g_eval`, `fit_raw`) is progressively disclosed inside nested `Breakdown` tooltips (`ADR-0005`), and the 4 trading modes are partitioned into clean tabs (`Buy`, `Sell`, `Pavilion`, `Auctions`) plus dedicated `BarterWindow` and `AuctionHouse` views so unrelated rules never compete on one screen.

---

## 13. Localization Considerations

*Aligned with `ADR-0010` (`Loc` / `LocaleFormat` dependency-injected; **zero** bare `tr()` or `TranslationServer.translate()` in new UI code; `assets/l10n/ui/<locale>.po` loaded into `&"game_ui"` domain; lazy Tier-2 overlays in `assets/data/l10n/<locale>/`; `en_PSEUDO` `««...»»` `+40%` expansion test).*

### General Localization Rules
- **Terminology Standard:** English first with Vietnamese Hán-Việt in parentheses on first use in English-locale prose/wiki; native Vietnamese terms in `vi` locale; **Đạo Đồ** remains Hán-Việt first in both locales.
- **Locale-Aware Numbers & `decompose_lt` (F5):** All numbers route through `loc.fmt.stones(val, format_mode, show_sign, compact_z1)` (`1.234.567` VI vs `1,234,567` EN; `1,2Th` VI vs `1.2H` EN; wireframe `"LT"` is ASCII shorthand only, never hardcoded). Zero 2-branch `if locale == "vi"` checks in `src/` — driven strictly by `assets/data/l10n_config.json:locale_profiles`.
- **Structured `Breakdown.to_dict().steps` Rendering (`ADR-0013`) & `ADR-0005` Tooltip Ban:** Every price, fee, pool, escrow, and valuation tooltip MUST render structured `Breakdown.to_dict().steps` via dependency-injected `loc.fmt` / `loc.t()`, explicitly **prohibiting** `Breakdown._fmt()`, `Breakdown.lines()`, and legacy `GameWindow.breakdown_tip()` (`src/ui/windows/game_window.gd:399–402`). Built-in `Control.tooltip_text` and `PopupMenu.set_item_tooltip` are strictly banned (`ADR-0005`); all tooltips route through `TooltipLayer.set_tip()`.
- **Search & IME Safety:** Search folds diacritics via Foundation **`TextNorm.fold()`** (`"tinh thiet"` matches `"Tinh Thiết"`, `"huyen kim"` matches `"Huyền Kim"`). `InputGuards.is_text_input_active()` (guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`) suppresses single-letter hotkeys during Vietnamese IME composition on Search, Auction Reserve, Custom Bid, and Barter Boot fields.
- **Diacritic Line-Height Invariant (`ADR-0010`):** All labels enforce `1.35 <= effective_line_height / px <= 1.55` so double-diacritic Vietnamese uppercase (`ĐẤU GIÁ HỘI`, `PHƯỜNG THỊ`, `TẨY TỦY ĐAN`) never clips ascenders or descenders.
- **RTL & CJK Notes:** RTL (Arabic/Hebrew) is out of scope for PC launch (`vi`/`en` locales); CJK strings (`20–30%` shorter) center cleanly inside fixed minimum-width plaques (`>= 32 px` tall).

### Layout-Critical Text Budget Table (`+40%` `en_PSEUDO` Expansion Audit)

| Text Element | `Loc.t()` Key Pattern | EN Baseline | Max Chars | Expansion Budget | Overflow Behavior | Priority / Risk |
|---|---|---|---|---|---|---|
| **Window Frame Title** | `market.title.frame` | `Lạc Hà · Great Seat (T0–T4) · Open` (34) | 56 | `+40%` | `clip_text` with `…`; full text in title tooltip | Medium |
| **Tab Labels** (`Buy`, `Sell`, `Pavilion`, `Auctions`) | `market.tab.{buy,sell,pavilion,auctions}` | `Auctions (Open!)` (16) | 24 | `+40%` | Horizontal expand; drops `(N)` count into tooltip first if tight at `1280×720` | **HIGH PRIORITY** |
| **Status Bar Compact Pills** (`Pool`, `Cargo`, `Plain/Graded`, `Claim (N)`) | `market.status.{pool,cargo,format,claim}` | `Claim (2)` (9) / `Plain/Graded` (12) | 18 | `+40%` | Abbreviates pool to `184k` below `1500 px`; `Claim (N)` never truncates number | **HIGH PRIORITY** |
| **Category Filter Chips / `OptionButton`** | `item.kind.<kind>` (`ui_windows.json:35`) | `Spirit Beast Eggs` (17) / `Trứng Linh Thú` (14) | 26 | `+40%` | `HFlowContainer` wraps (`>= 1500 px`); `OptionButton` truncates display with full text in dropdown (`< 1500 px`) | Medium |
| **Bulk Stepper Buttons** (`-10`, `-1`, `+1`, `+10`, `Max`) | `market.bulk.max` | `Max (20)` (8) | 12 | `+40%` | Wrapped in `HFlowContainer` (2 rows inside `290 px` pane); never shrinks below `32×32 px` | **HIGH PRIORITY** |
| **Barter Boot Direction Toggle** (`You add` / `They add`) | `barter.boot.{you_add,they_add}` | `They add` (8) | 14 | `+40%` | Single-line plaque; `Match Balance` wraps to second row below `1500 px` | **HIGH PRIORITY** |
| **Barter Fairness Verdict** | `barter.verdict.{accept,short}` | `✓ Will accept` (13) / `✗ Short by 1,240 LT` (19) | 32 | `+40%` | `AUTOWRAP_WORD_SMART` up to 2 lines; numbers never truncate | Medium |
| **Auction Bid Buttons** (`Opening Bid`, `Bid Min`, `All-In Bid`, `Pass`) | `auction.bid.{open,min,custom,all_in,pass}` | `Bid Min: 6,615 LT (+315)` (24) | 36 | `+40%` | `HFlowContainer` wraps buttons onto 2 rows at `1280×720` without clipping | **HIGH PRIORITY** |
| **Auction Deposit & Auto-Resolve Warning Copy** | `auction.deposit.terms`, `auction.warn.auto_resolve` | ~110–145 chars | 220 | `+40%` | `AUTOWRAP_WORD_SMART` inside parchment inset (vertical expansion, zero clipping) | Low |
| **Merged `Confirm in place` Warnings** | `market.confirm.{natal,shortfall,unique,forbidden,showcase,consign,barter}` | ~48 chars per line | 90/line | `+40%` | Dynamic vertical expansion (never fixed height; zero clipping) | Medium |
| **Item Row Badges** (`Rule 18`, `Bound`, `0.55× Shelf`, `0.79× Elixir`) | `market.badge.<id>` | `0.79× Elixir` (12) | 20 | `+40%` | Wraps onto row's second line inside `HFlowContainer` | Medium |

---

## 14. Acceptance Criteria

*Every criterion below is self-contained, binary (Pass/Fail), and verifiable by a QA tester or automated GdUnit4 test without consulting any external design document.*

### Performance & Architecture Purity (`ADR-0006`, `ADR-0010`)
- [ ] **AC-UX-MK-01 [Performance]:** Opening `MarketWindow` at a stocked Great Seat with `200` combined shelf and inventory items renders its first frame within `200 ms`, completes `GameQuery.market_view` + UI build in `<= 50 ms` headless, and maintains `<= 16.7 ms` main-thread frame time (zero `> 33 ms` hitch) while scrolling, filtering, or hovering tooltips.
- [ ] **AC-UX-MK-02 [ADR-0006 Purity & Non-Blocking `BackgroundCall` Lifecycle]:** Opening `MarketWindow`, `BarterWindow`, and `AuctionHouse`, cycling all tabs, searching, and opening nested `Breakdown` tooltips leaves `GameSession.to_dict()` and `session.rng` bit-identical before and after. Barter appraisal executes stateless `GameQuery.appraise_barter(s, ...)` via `MapScreen`'s single `BackgroundCall` `_job` and memoizes strictly inside non-serialized `GameSession._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`. While running (`"Appraising…"` visible), concurrent session actions and tooltip reads are blocked (`TooltipLayer.busy == true`). Closing `BarterWindow` or stepping `WindowHost` history mid-appraisal **never** synchronously joins `finish()` on the main thread (main thread stays `<= 16.7 ms`); `MapScreen` keeps its non-blocking busy guard until `_process()` reaps `is_done()` and discards stale results if closed or switched NPC, reserving synchronous `finish()` strictly for `MapScreen`'s `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE` teardown.

### Layout, Resolutions & `UiScale` Matrix
- [ ] **AC-UX-MK-03 [1280×720 & 1920×1080 Resolution / `UiScale` & Compact `M2c` Budget]:** Retained screenshots in `production/qa/evidence/` confirm zero clipping, zero horizontal scrollbars, and zero text overlap across `1280×720` (`UiScale` `75%` and `100%`) and `1920×1080` (`UiScale` `75%`, `100%`, and `150%`) plus `16:10` and `21:9` aspect ratios. At `1280×720` (`100%`), `MarketWindow`'s sticky chrome stays `<= 110 px`, the scrollable item-row viewport is `>= 260 px`, the unused `GameWindow` bottom bar is hidden (while `M2` Cargo `used/max ›` and inline `Cargo full` `[Inventory ›]` links open `InventoryWindow` via `open_requested("inventory", "", "")`), category chips collapse into the inline `[Search…] [Category ▾]` row (with `TooltipLayer` on a high `CanvasLayer`), expanding `M2c` Claim Box caps at `<= 130–140 px` (or swaps `M5`) so `M5` is never squeezed to `12–80 px`, bulk steppers wrap cleanly inside the `290 px` right-hand `Selected` pane with `>= 32×32 layout px` hit targets, strictly one primary gold `CommitButton` appears per active pane/footer, and Z1's compact Spirit Stone box renders `9,999` (`99Tr`/`99M`), `999,999` (`99Th`/`99H`), and `999,999,999` (`999C`/`999S`) with `▲` visible and zero right-clipping.

### Tier-1 Regular Market, Search, Embargo & `Plain / Graded` Toggle
- [ ] **AC-UX-MK-04 [Tier-1 Structured `Breakdown`, Rule 18 Indicator & Pre-Purchase `0.55×` Manual Warning]:** Hovering or pressing `Q`/`F2` on any Buy or Sell price opens a lockable nested `Breakdown` tooltip rendered strictly from structured `Breakdown.to_dict().steps` via dependency-injected `loc.fmt` / `loc.t()` (zero calls to `Breakdown._fmt()`, `Breakdown.lines()`, legacy `GameWindow.breakdown_tip()`, `Control.tooltip_text`, or `PopupMenu.set_item_tooltip`), listing every active factor (`V`, `p_loc`, `sf`, settlement margin, Presence charm, live sect standing, `buy_price_pct`/`sell_price_pct`, `"Capped at 0.792× max retail ratio"` when saturated, import tariff, iterative `slip`, and `"0.79× private-elixir NPC cap"` on permanent `max_uses` pills). All purchasable `cong_phap` manuals on Tier-1 Buy (including unbought Rule 18 par manuals carrying a printed `Rule 18` badge) display the pre-purchase `"Market-bought manual (max 0.55× resale)"` tooltip line; unequipped artifacts render comparison-first `▲ / ▼` gear tooltips; first-use tooltips show the dismissible pinning hint; and committing any trade refreshes purse, cargo weight, commons pool, and next-unit slippage on the **same frame**.
- [ ] **AC-UX-MK-05 [Diacritic Search, Category Order & Bulk Steppers]:** Pressing `Ctrl+F` focuses Search; typing `"tinh thiet"` highlights `"Tinh Thiết"` in place via `TextNorm.fold()` and updates `"n of m match"` politely. Categories appear in exact order (`All`, `Pháp bảo`, `Công pháp`, `Trận đồ` 3rd, `Đan dược`, `Bảo vật`, `Phù lục`, `Trứng Linh Thú`, `Trùng Noãn`, `Linh thảo`, `Tài liệu`), hiding empty chips at `>= 1500 px`. Bulk steppers (`−10 / −1 / +1 / +10 / Max`) appear strictly when `stack.qty > 1` (hidden when `qty == 1`), and `sell_bulk` total matches sequential single-unit slippage identically.
- [ ] **AC-UX-MK-06 [Embargo / Closed Refusal Gates & Uniform Refusals]:** At an `Embargoed` (`openness == 0`) or `Closed` settlement visited by a non-member, the frame title and tab banner display the refusal state and every public Buy/Sell/Collector/Pawn/Showcase/Consign/Attend button is disabled with an explicit reason — while a controlling-sect member can still execute public trades under `Embargoed`, and Claim Box `[Collect]` plus private `BarterWindow` remain usable. `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, spent *Phù Bảo* (`charges == 0`), and owner-sect forbidden manuals display printed badges and disabled Sell/Pawn/Consign buttons with reasons; unbound `charges >= 1` *Phù Bảo* display the dedicated `0.60×` Private Collector Offer card.
- [ ] **AC-UX-MK-07 [Lossless `Plain / Graded` Toggle & `PlayerSettings` Instance API]:** `assets/data/ui_windows.json` `"settings"` registers `"spirit_stone_format": {"default": "plain", "options": ["plain", "graded"]}`. Clicking the `Plain / Graded` toggle in `MarketWindow`'s status row emits `setting_changed("spirit_stone_format", mode)` handled by `MapScreen` via instance `player_settings.set_value("spirit_stone_format", mode)` and read into views via `player_settings.value("spirit_stone_format")` (zero static `PlayerSettings.get()`/`set()` calls or direct `ConfigFile` I/O in views). Toggling switches all Spirit Stone readouts across `MarketWindow`, `BarterWindow`, `AuctionHouse`, and HUD Z1 between Plain grouped integers and lossless `100×` Graded tiers (`0` renders `"0 Hạ"` / `"0 Lower"`, never `""`), syncs bidirectionally with `GameMenu` Settings, persists in `user://settings.cfg`, shows both exact integer and full 4-tier breakdown in tooltips, and leaves `c.linh_thach` untouched.

### Tier-2 Pavilion Desk & Direct NPC Barter (`BarterWindow`)
- [ ] **AC-UX-MK-08 [Pavilion Showcase, Pawn Cap & All 7 Mandatory `Confirm in place` Triggers]:** The `Pavilion` tab displays remaining seasonal Pawn allowance (`25%` of start-of-season pool), `0–2` (`city`) or `1–4` (`great_seat`) Showcase slots priced at `1.80× V_appraised` (or a regional vault forwarding notice at `0`-slot villages/towns), structured `Breakdown.to_dict().steps` tooltips, `"Market-bought manual (max 0.55× resale)"` pre-purchase tooltip on Showcase `cong_phap` manuals, and `qty == 1` unit splitting on stacked Tier-2 Pawn items. All **7 mandatory `Confirm in place` triggers** (§6.1) arm with visual left-to-right `[● Cancel]` (initially focused) then `[Confirm]` and zero timeout: **(1)** unbound Natal Treasure (`natal_seasons` & `+X.X%` lost) across Sell/Pawn/Barter/Consign; **(2)** `1 <= cap_avail < offer_raw` pool-capped shortfall strictly on `qty == 1` ordinary crafted sales, *Phù Bảo* Branch 3, and Pavilion Pawn (distinct from atomic refusal on `cap_avail < 1`, all raw sales, and all `qty > 1` bulk sales); **(3)** Unique/Signature Pavilion Pawn; **(4)** Tier-2 Barter commit; **(5)** Auction Consignment (`2%` deposit terms); **(6)** outside-territory sect-forbidden *Chân Truyền* manual `-40` standing F16 leak across **all three** channels (Pavilion Pawn — paying `0.825×` **only when `not shelf_origin and not market_bought`**, else `0.55×` — Direct NPC Barter, and Auction Consignment); and **(7)** *Vạn Bảo Lâu* Showcase Buy (`1.80×` Showcase vs `0.55×` Pawn spread). Triggering `>= 2` warnings simultaneously merges all lines into **one** dynamically expanding prompt; pressing `Esc` or `[Cancel]` aborts with zero mutation.
- [ ] **AC-UX-MK-09 [Direct NPC Barter — `Tier-1 Spare Goods` & `Tier-2 Barter Tray`]:** Launching `Trade` from `CharacterWindow` opens `BarterWindow` as a 2-level-max Z6 panel (`0.62` width) with `#30`'s `Will / won't badge` enforcing exact criteria (`neutral` `att >= 0` for `Tier-1 Spare Goods`; `warm` `att >= 10` for Tier-2 non-unique unequipped surplus; `friendly` `att >= 30` for Tier-2 named/unique unequipped surplus; `close` for all unequipped treasures — with attitude lever and decline-consequence copy in tooltip), 2 tabs (`Tier-1 Spare Goods` vs `Tier-2 Barter Tray`), structured `Breakdown.to_dict().steps` tooltips, and `"Market-bought manual (max 0.55× resale)"` pre-purchase tooltips on `cong_phap` manuals. On **`Tier-1 Spare Goods`**: NPC spare-goods buy rows and player Tier-1 sell rows open at `neutral` with quantity selector, clamped `#30` `haggle_prices` `Breakdown` (`[0.84× buy floor, 0.792× sell ceiling]` on Tier-1 finished goods), explicit non-haggled on-continent raw (`1.10×/0.90×`) & fixed `9 / 7` `linh_thach_khoang` exemption copy, `AC-TG-45` cargo-cap refusal with `[Inventory ›]` link, and full keyboard Tab focus order (§12.3). On **`Tier-2 Barter Tray`**: `"Equipped items are never offered"` prints above the NPC tray; clicking `Propose / Appraise Barter` runs off-thread (`"Appraising…"`) and updates the recessed-trough colorblind Fairness Meter (`✓ Will accept` / `✗ Short by <X>`); adjusting `You add` / `They add`, Boot `SpinBox`, or `Match Balance` updates the Fairness Meter live **without** marking appraisal stale; adding/removing any tray item shows the `#6E4600` `⚠ Stale` badge and disables `Commit Barter` until re-appraised; and an NPC with `cash_max == 0` displays `"NPC has 0 disposable Spirit Stones — item-for-item barter only"`.

### Periodic Auctions (`AuctionHouse`) & Place Claim Box
- [ ] **AC-UX-MK-10 [Auction Calendar, Consignment, `Inventory` `Consigned` (`0 wt`) & End-of-`T` Warning]:** The `Auctions` tab reads the 21st `WorldDB` table `"auctions"` strictly via `GameQuery`, displays the staggered countdown (`T−4..T`) and regional calendar, enforces `<= 2` player lots, `qty == 1` splitting on stacked Tier-2 items, and the `T−1` cutoff, prints the exact `2%` deposit terms, displays a non-blocking inline `#6E4600` warning whenever `player_reserve > floor(effective_npc_cap × V_appraised)` (where `effective_npc_cap` is **`0.55`** for `shelf_origin`/`market_bought` provenance-capped items, **`0.79`** for player-consigned permanent `max_uses` pills, and **`1.35`** for standard Tier-2 items), projects player-consigned lots into `InventoryWindow` (`GameQuery.inventory(s)`) as read-only `Consigned` rows carrying **`0 wt`** carried weight (never double-counted in cargo), and during season `T` (`status == "open"`) displays both `[Attend Auction]` (emitting `action_requested("auction_enter", [auction_id])` so `MapScreen` guards via `BackgroundCall` before opening `FullScreenHost`) and an explicit warning that passing season `T` before concluding will auto-resolve remaining lots via NPC-only bidding with unsold/overflow lots routed to the Place Claim Box.
- [ ] **AC-UX-MK-11 [Live Turn-Stepped Auction Floor, Lot-Settled & Final Settlement Summary]:** `AuctionHouse` opens inside `FullScreenHost` with Z1 top bar visible, zero real-time timers, structured `Breakdown.to_dict().steps` tooltips (including `A5` Spendable vs Locked Escrow focus stop and `"Market-bought manual (max 0.55× resale)"` pre-purchase tooltip on `cong_phap` lot cards), `Opening Bid` (when no leader), `+Min Step`, `Custom Bid`, `All-In Bid` (enabled strictly when `current_bid < spendable < current_bid + step`), `Pass Lot`, and `Consignor Spectator` mode (self-bid disabled on own lot). Clicking or pressing `Q`/`F2` on rival bidder names opens nested tooltips without navigating to Z6; receiving an outbid raises an assertive non-auto-dismissing banner. Settling any lot enters the **Lot Settled** state displaying hammer price, `fee_eff`, `seller_net`/net payout, per-lot escrow release/credit/forfeit outcome, Claim Box overflow routing notice if cargo full, and `[Next Lot]` / `[View Final Summary]`. Concluding all lots enters **Auction Concluded (Final Settlement Summary)** with per-lot outcomes, totals, Claim Box notice, and `[Finish Auction]` (exiting immediately without leave confirmation). Clicking `← Back to map` or `Esc` mid-auction invokes `AuctionHouse.ask_leave()` → `auction_leave` → `leave_decided(true)` only after confirmation.
- [ ] **AC-UX-MK-12 [Place Claim Box Pickup & Non-Decay Guarantee]:** When `>= 1` lots sit in `"claim:<place_id>:<player_id>"`, `MarketWindow`'s status row displays the inline `Claim (N)` pill (hidden when `N == 0`). Opening the Claim Box inset (`<= 136 px` compact or swapping `M5` below `1500 px`) lists each held lot with its non-decay notice, weight, and cargo headroom; `[Collect]` transfers fitting items immediately (even under `Embargoed`/`Closed` market status), refuses atomically with `"Cargo full — free <X> wt first"` + inline `[Inventory ›]` link if over carry capacity, and removes the `Claim (N)` pill once `N == 0`.

### Look-Only Lock, Input, Accessibility & Localization
- [ ] **AC-UX-MK-13 [Look-Only Lock & Stale History Parity]:** While a blocking event card or mercy choice is pending, every mutating control across Tier-1, Pavilion, Barter, Auction Consign/Cancel/Attend/Bid, and Claim Box displays `🔒 Locked`, refuses in `0` seasons (`event_waiting`), and keeps browsing/tooltips live. Stepping Back (`Alt+←`) in `WindowHost` to a departed settlement or moved/deceased NPC displays the read-only stale banner with all mutating buttons disabled.
- [ ] **AC-UX-MK-14 [Keyboard-Only, Gamepad Partial & 5-Step `Esc` Stack]:** A QA tester completes a full Tier-1 bulk trade, Pavilion Pawn, Barter trade, Auction bid, and Claim Box collection using keyboard only (`Tab`, `Ctrl+Tab`, `Ctrl+F`, `Q`/`F2`, `Ctrl+C`, `Enter`, `Esc`) and verifies gamepad navigation (`D-Pad`, `A`/`B`/`Y`, `LT`/`RT` tab cycling with `LB`/`RB` untouched, `R3` Inspect mode on `AuctionHouse`). Pressing `Esc` peels exactly one layer per press in strict order: `1. top tooltip → 2. armed Confirm in place → 3. Claim Box / Search / numeric input → 4. selected row → 5. close panel / leave Auction confirm`.
- [ ] **AC-UX-MK-15 [Accessibility — Contrast, Recessed Meter, `#6E4600` Amber, `16 px` Lock Badge, Colorblind, Reduced Motion, AccessKit & `PlaceholderArt`]:** Automated/screenshot checks confirm `>= 4.5:1` body text contrast (`>= 16 px` panel — including updated `GameWindow.lock_badge()` at `src/ui/windows/game_window.gd:362` raised from `12 px → 16 px` — and `>= 14 px` tooltip detail at `UiScale >= 100%`), `>= 3:1` control/focus-ring/rarity-frame contrast, Barter Fairness Meter fills rendered over a dark recessed trough (`#1B120C` / `#2A1A12`) achieving `>= 3:1` contrast (zero light green `#5BD66B` directly on `#E3D4AE` parchment), all on-parchment amber warnings strictly using Art Bible §4 `#6E4600` (zero wood-only `#E0A040` on parchment), zero Cinnabar `#84191B` on non-End-turn buttons or dark wood, zero `#C9A25A` brass text on parchment, Coblis red-green readability via non-color backups, instant (`0 ms`) transitions under Reduced Motion (static `"Appraising…"` icon), `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE`/`LIVE_ASSERTIVE`) announcements in NVDA, and `PlaceholderArt` stripes on any missing item icon or bidder medallion.
- [ ] **AC-UX-MK-16 [Localization & `+40%` `en_PSEUDO` Expansion]:** Switching to `en_PSEUDO` (`««...»»` `+40%` expansion) and `vi` produces zero clipped tabs, zero clipped bulk steppers, zero truncated numbers, zero double-diacritic ascender clipping (`1.35–1.55` line height), zero hardcoded display strings outside `Loc.t()`/`loc.fmt.*`, and full Vietnamese IME typing inside Search, Reserve, Custom Bid, and Barter Boot fields without triggering single-letter hotkeys.
- [ ] **AC-UX-MK-17 [Trade-Good Cutouts, `MarketWorldEconomyBtn` & Underlined Cinnabar Breakdown (`2026-12-04`)]:** Raw trade goods (`herb` / `material`) render backgroundless `TradeGoodIconSlot` cutouts (`res://assets/icons/trade_goods/<id>.png`) with a `3 px` left rarity bar (zero opaque dark-brown square), while non-raw items keep the rosewood rarity frame; `MarketWorldEconomyBtn` (`>= 32×32 px`) renders in `M2` using `ui.economy.title_world` and emits `open_requested("economy", market_id, "")`; and `_add_breakdown_row` keeps unit/offer values in `#2B2118` ink while rendering `(Breakdown)` as underlined cinnabar (`#84191B`) inside `RichTextLabel` with `TooltipLayer` metadata.

---

## 15. Open Questions & New Pattern Proposals

### New Patterns Flagged for `design/ux/interaction-patterns.md`

The following five patterns are genuinely new to the studio library and should be added to `design/ux/interaction-patterns.md` before Phase C UI implementation begins:

| Proposed Pattern Name | Category | Used In | Why Existing Patterns Do Not Cover It |
|---|---|---|---|
| **Compact Inline Bulk Stepper Cluster** | Input | `MarketWindow` (`M6` Selected pane), `BarterWindow` (`B6t1`), future crafting batch screens | Existing `Inline chooser` handles one-parameter selection inside a list row; table rows cannot fit 5 `>= 32×32 px` steppers (`−10 / −1 / +1 / +10 / Max`) at `1280×720`. This pattern defines an `HFlowContainer` stepper cluster inside `GameWindow.use_side()` coupled to iterative slippage totals and auto-hidden when `qty == 1`. |
| **Two-Sided Barter Tray & Live Fairness Meter** | Input / Data display | `BarterWindow` (`B4–B6`) | Existing `Searchable list` and `Will / won't badge` do not cover paired two-sided item selection with bidirectional currency boot (`You add`/`They add` + `Match Balance`), async off-thread appraisal (`"Appraising…"` + stale-on-tray-change / live-on-boot-change split), and a colorblind-safe accept/shortfall meter rendered over a dark recessed trough (`#1B120C`/`#2A1A12`). |
| **Turn-Stepped English Auction Floor** | Layout / Input | `AuctionHouse` (`FullScreenHost` `A1–A6`) | Existing full screens (`Abode`, `Đạo Đồ`, `Fight`) do not define a zero-timer sequential lot bidding floor with spendable-vs-escrow purse visibility, `Opening Bid` / `+Min Step` / `Custom Bid` / `All-In Bid` mutual-exclusivity rules, `Consignor Spectator` mode, tooltip-only rival bidder lists, Lot Settled interstitials, and a Final Settlement Summary. |
| **Inline Claim Pill & Non-Decaying Claim Box Inset** | Feedback / Container | `MarketWindow` (`M2` + `M2c`) | Existing `Alert row` handles map-level notices and `Side panel with history` caps nesting at 2 levels. This pattern lets a settlement window surface waiting overflow/post-auction deliveries via a `0 px`-extra-height status-bar `Claim (N)` pill expanding an in-panel pickup inset (`<= 136 px` compact or swapping `M5`) without spawning a 3rd nested window. |
| **Text Status Pill** *(generalized from `Person card` `16 px` text-pill badges)* | Data display | `MarketWindow`, `BarterWindow`, `InventoryWindow`, `RelationshipsWindow` | Existing `Status chip` is a fight-screen icon-only buff/debuff pip; word-bearing item/channel restriction tags (`Rule 18`, `Bound`, `Reserved`, `Consigned`, `Equipped`, `Planted`, `0.55× Shelf`, `0.79× Elixir`, `0.80× Auction`, `Natal`, `Pool Low`) need a shared `>= 16 px` text-pill pattern with bone/ink contrast and wrapping inside `HFlowContainer`. |

*(Extension note on existing **Confirm in place** in `interaction-patterns.md:258`: recommend adding a 1-sentence **multi-warning merge** addendum stating that simultaneous lossy triggers merge into a single dynamically expanding Cancel-focused prompt.)*

### Open Questions

| # | Question | Owner | Deadline | Status / Resolution Path |
|---|---|---|---|---|
| 1 | **Phase C2 Spec Split (`barter-window.md` / `auction-house.md`):** Keep `BarterWindow` and `AuctionHouse` unified inside `design/ux/market-window.md` (this spec covers all three screens completely), or extract standalone pointer/addendum files for Phase C2 sprint epics? | `producer` / `ux-designer` | Before Phase C1 `/create-epics` | Open — unified here to avoid fragmentation; can split cleanly at epic creation if separate programmers own Phase C1 vs C2. |
| 2 | **Paired `hud.md` / `ResourceBox` Compact Width Sync (`market.md:417`):** Confirm syncing `assets/data/ui_hud.json:7` `"resource_box_width_compact": 100 → 112` with direct `32×32` compact socket override (`52 px` text budget for Z1 Compact Graded `"9,9Th"` / `"999C"`) vs widening the `Linh thạch` box alone to `124 px`. | `ux-designer` / `ui-programmer` | Phase C1 Story 1 | Open — `market.md` F5 recommends `112 px` + direct `32×32` socket (`+10 px` safety margin); queued in `market.md` OQ #3(g). |
| 3 | **Final Art-Bible Red-Green Swap Palette & Coblis Audit:** Confirm final protanopia/deuteranopia swap hex values for rarity frames and Barter fairness meter fills once `design/accessibility-requirements.md` OQ #2 is closed by `art-director`. | `art-director` / `ux-designer` | Before Phase C1 Visual QA | Open — non-color word/glyph backups (`Phàm..Thánh`, `✓/✗`, `▲/▼`) are mandatory regardless of final palette. |
| 4 | **AccessKit Pronunciation of Hán-Việt Terms in NVDA:** Verify whether English-locale AccessKit names should read Vietnamese Hán-Việt terms in parentheses or plain English first (e.g., `"Spirit Stone"` vs `"Linh thạch"`) during the first NVDA screen-reader pass (`accessibility-requirements.md` OQ #4). | `ux-designer` / `localization-lead` | Before Alpha Accessibility Audit | Open — `Loc.t()` separates visible label and accessible name where needed so adjustment requires zero code changes. |
