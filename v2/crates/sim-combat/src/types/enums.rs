//! Fixed limits, hashing helpers, and dense enums for the combat engine.

use sim_core::rng::{FNV1A_64_OFFSET_BASIS, fnv1a_32_str, fnv1a_64_str};

/// Maximum supported damage types.
pub const MAXDT: usize = 16;
/// Maximum supported elements.
pub const MAXEL: usize = 16;
/// Maximum supported statuses.
pub const MAXST: usize = 64;
/// Number of multiplicative offence layers (`L1..=L5`).
pub const MAX_LAYERS: usize = 5;
/// Inline tag capacity on stack-allocated [`super::Context`].
pub const MAX_CTX_TAGS: usize = 16;
/// Sentinel conversion target choosing the defender's least-resisted damage type.
pub const DT_LEAST_RESISTED: i32 = -2;
/// Sentinel for "no tag / no mark".
pub const TAG_NONE: i32 = i32::MIN;
/// Non-zero hash of the empty string (matches `fc::EMPTY_STR_HASH`).
pub const EMPTY_STR_HASH: u64 = FNV1A_64_OFFSET_BASIS;
/// Sentinel timestamp encoding a fight-long soul/curse charge.
pub const SOUL_CHARGE_FIGHT: i64 = 1_i64 << 62;
/// Maximum recursive effect firing depth ceiling (safety guard for cyclic graphs).
pub const MAX_EFFECT_DEPTH: i32 = 64;
/// Number of buff table columns.
pub const NBK: usize = 10;
/// Number of debuff table columns.
pub const NDK: usize = 8;
/// Number of [`EventId`] variants.
pub const EV_COUNT: usize = 38;
/// Number of [`ModKeyId`] variants.
pub const MK_COUNT: usize = 114;

/// Deterministic 32-bit FNV-1a hash cast to `i32` for extensible `Profile::life` keys.
#[must_use]
pub const fn life_key_hash(s: &str) -> i32 {
    fnv1a_32_str(s) as i32
}

/// Deterministic negative FNV-1a fallback tag ID in `[-2147483647, -1]`.
#[must_use]
pub const fn fnv1a_neg_tag(s: &str) -> i32 {
    let h = fnv1a_32_str(s);
    let neg = -((h & 0x7FFF_FFFF) as i32);
    if neg == 0 { -1 } else { neg }
}

/// Deterministic non-zero 64-bit FNV-1a hash (`0` is reserved for key absent).
#[must_use]
pub const fn fnv1a_64_nz(s: &str) -> u64 {
    let h = fnv1a_64_str(s);
    if h == 0 { 1 } else { h }
}

/// Buff stat column index (`B_SPEED..=B_CRIT`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(usize)]
pub enum BKey {
    Speed = 0,
    QiMax = 1,
    Dmg = 2,
    DmgPhys = 3,
    PhysDampen = 4,
    Regen = 5,
    HRegen = 6,
    Evade = 7,
    Acc = 8,
    Crit = 9,
}

/// Debuff stat column index (`D_COST_UP..=D_HEAL_TAKEN_DOWN`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(usize)]
pub enum DKey {
    CostUp = 0,
    PhysTaken = 1,
    CritDmgTaken = 2,
    CritTaken = 3,
    ChaosSoulTaken = 4,
    EvadeDown = 5,
    AccDown = 6,
    HealTakenDown = 7,
}

/// Resource pool spent by an art.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Pool {
    #[default]
    Qi = 0,
    TamMa = 1,
    ThanThuc = 2,
}

/// Extra ward billing model.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum WardModel {
    #[default]
    Drain = 0,
    PerHit = 1,
    Reserved = 2,
    Cast = 3,
}

/// Source hit classification.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum HitKind {
    Art = 0,
    Basic = 1,
    Companion = 2,
    Trigger = 3,
    PhuBao = 4,
}

impl HitKind {
    /// Returns the string label used in fight log rows and `art_id` fallback hashes.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Art => "art",
            Self::Basic => "basic",
            Self::Companion => "companion",
            Self::Trigger => "trigger",
            Self::PhuBao => "phu_bao",
        }
    }

    /// Converts a [`HitKind`] into its matching [`CtxKind`].
    #[must_use]
    pub const fn to_ctx_kind(self) -> CtxKind {
        match self {
            Self::Art => CtxKind::Art,
            Self::Basic => CtxKind::Basic,
            Self::Companion => CtxKind::Companion,
            Self::Trigger => CtxKind::Trigger,
            Self::PhuBao => CtxKind::PhuBao,
        }
    }
}

/// Fight log row kind (28 variants matching `fc::LogKind`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum LogKind {
    #[default]
    Pulse = 0,
    Art = 1,
    Hit = 2,
    Tick = 3,
    QiTick = 4,
    Stacks = 5,
    Status = 6,
    Soul = 7,
    Cleanse = 8,
    Effect = 9,
    Bank = 10,
    Cull = 11,
    Down = 12,
    Reflect = 13,
    Return = 14,
    Escape = 15,
    Step = 16,
    Empower = 17,
    Feed = 18,
    Movement = 19,
    Meter = 20,
    TalWard = 21,
    PbStart = 22,
    PbInterrupt = 23,
    Fatigue = 24,
    Evade = 25,
    Rhythm = 26,
    Miss = 27,
}

impl LogKind {
    /// Returns the canonical lowercase log row name matching `fight_core.cpp::row_to_array`.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Pulse => "pulse",
            Self::Art => "art",
            Self::Hit => "hit",
            Self::Tick => "tick",
            Self::QiTick => "qi_tick",
            Self::Stacks => "stacks",
            Self::Status => "status",
            Self::Soul => "soul",
            Self::Cleanse => "cleanse",
            Self::Effect => "effect",
            Self::Bank => "bank",
            Self::Cull => "cull",
            Self::Down => "down",
            Self::Reflect => "reflect",
            Self::Return => "return",
            Self::Escape => "escape",
            Self::Step => "step",
            Self::Empower => "empower",
            Self::Feed => "feed",
            Self::Movement => "movement",
            Self::Meter => "meter",
            Self::TalWard => "tal_ward",
            Self::PbStart => "pb_start",
            Self::PbInterrupt => "pb_interrupt",
            Self::Fatigue => "fatigue",
            Self::Evade => "evade",
            Self::Rhythm => "rhythm",
            Self::Miss => "miss",
        }
    }
}

/// Trigger event identifiers (38 variants fitting `u64` listener mask).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum EventId {
    #[default]
    Always = 0,
    FightStart = 1,
    Pulse = 2,
    ArtFired = 3,
    HitLanded = 4,
    Crit = 5,
    Evaded = 6,
    WasEvaded = 7,
    WasHit = 8,
    HitStopped = 9,
    TickDealt = 10,
    TickTaken = 11,
    HealRestored = 12,
    HealOverflow = 13,
    Overflow = 14,
    FoeWardPaid = 15,
    FoeCostExtra = 16,
    ShieldBroken = 17,
    StatusApplied = 18,
    Cleansed = 19,
    SoulHit = 20,
    BuffGained = 21,
    BatchEnded = 22,
    Blocked = 23,
    WardAbsorbed = 24,
    Wounded = 25,
    Broken = 26,
    EscapeFailed = 27,
    QiDrained = 28,
    Down = 29,
    Refused = 30,
    StepUnlocked = 31,
    Empowered = 32,
    Kill = 33,
    PillBurned = 34,
    SoulTaken = 35,
    DecoyStruck = 36,
    FoeArtFired = 37,
}

impl EventId {
    /// Returns the canonical event name matching `fc::event_id_cstr`.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Always => "always",
            Self::FightStart => "fight_start",
            Self::Pulse => "pulse",
            Self::ArtFired => "art_fired",
            Self::HitLanded => "hit_landed",
            Self::Crit => "crit",
            Self::Evaded => "evaded",
            Self::WasEvaded => "was_evaded",
            Self::WasHit => "was_hit",
            Self::HitStopped => "hit_stopped",
            Self::TickDealt => "tick_dealt",
            Self::TickTaken => "tick_taken",
            Self::HealRestored => "heal_restored",
            Self::HealOverflow => "heal_overflow",
            Self::Overflow => "overflow",
            Self::FoeWardPaid => "foe_ward_paid",
            Self::FoeCostExtra => "foe_cost_extra",
            Self::ShieldBroken => "shield_broken",
            Self::StatusApplied => "status_applied",
            Self::Cleansed => "cleansed",
            Self::SoulHit => "soul_hit",
            Self::BuffGained => "buff_gained",
            Self::BatchEnded => "batch_ended",
            Self::Blocked => "blocked",
            Self::WardAbsorbed => "ward_absorbed",
            Self::Wounded => "wounded",
            Self::Broken => "broken",
            Self::EscapeFailed => "escape_failed",
            Self::QiDrained => "qi_drained",
            Self::Down => "down",
            Self::Refused => "refused",
            Self::StepUnlocked => "step_unlocked",
            Self::Empowered => "empowered",
            Self::Kill => "kill",
            Self::PillBurned => "pill_burned",
            Self::SoulTaken => "soul_taken",
            Self::DecoyStruck => "decoy_struck",
            Self::FoeArtFired => "foe_art_fired",
        }
    }
}

/// Modifier key identifiers (113 variants fitting `[u64; 2]` bitmask).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum ModKeyId {
    #[default]
    L1 = 0,
    L2 = 1,
    L3 = 2,
    L4 = 3,
    L5 = 4,
    DmgMore = 5,
    Crit = 6,
    CritMult = 7,
    Evade = 8,
    Acc = 9,
    Resist = 10,
    Pen = 11,
    Pierce = 12,
    Block = 13,
    TickBlock = 14,
    Bypass = 15,
    WardBill = 16,
    ArtSpeed = 17,
    BasicSpeed = 18,
    OpeningHaste = 19,
    BasicCoef = 20,
    CostRed = 21,
    HpCostRed = 22,
    ArtCostHp = 23,
    BloodCast = 24,
    ShieldPays = 25,
    Regen = 26,
    NoRegen = 27,
    HRegen = 28,
    HRegenInc = 29,
    Healing = 30,
    HealTaken = 31,
    HealCap = 32,
    GainOnHit = 33,
    LeechQi = 34,
    LeechHp = 35,
    DampenTaken = 36,
    SoulRes = 37,
    FoeSoulRes = 38,
    XSoul = 39,
    StackGrant = 40,
    StackDur = 41,
    StatusDur = 42,
    StatusResist = 43,
    TimerResist = 44,
    CurseEffect = 45,
    CurseFast = 46,
    CompanionSpeed = 47,
    CompanionPower = 48,
    ShieldHold = 49,
    QiOnCrit = 50,
    CastWardDur = 51,
    Escape = 52,
    Lock = 53,
    TalismanFast = 54,
    WardPct = 55,
    NoBlock = 56,
    IgnoreBlock = 57,
    NoBodyShield = 58,
    NoEvade = 59,
    NoGainOnHit = 60,
    SureCrit = 61,
    CritCapTo = 62,
    SpeedLocked = 63,
    Overheat = 64,
    StatusImmune = 65,
    TickToHeal = 66,
    CountedCrit = 67,
    DelayImmune = 68,
    ReflectFirst = 69,
    StackMore = 70,
    Unmoved = 71,
    CountedCursePer = 72,
    NextArtCost = 73,
    WardFixed = 74,
    SoulReflect = 75,
    CurseReflect = 76,
    PillDouble = 77,
    CleanseResist = 78,
    StatusDurStack = 79,
    StatusChance = 80,
    TickEvade = 81,
    DoubleBlock = 82,
    ConvertLeastResisted = 83,
    SoulLockoutPerArt = 84,
    Untargetable = 85,
    CompanionSink = 86,
    BodyStopsChaos = 87,
    BodyStopsSoul = 88,
    ShieldFloor = 89,
    ShieldNoWear = 90,
    SweepWards = 91,
    MaxHitHpShare = 92,
    IgnoreDampen = 93,
    ImmuneFoeOnHit = 94,
    NoConditionalL5 = 95,
    EscapeInstant = 96,
    EscapeSure = 97,
    FoeLayerClip = 98,
    FoeNoRefusal = 99,
    BatchGrow = 100,
    BatchDecayFlat = 101,
    BatchDecayShare = 102,
    SnapCdToPulse = 103,
    CostOverPulse = 104,
    LeechOnTicks = 105,
    FoeDebuffAsOwnBuff = 106,
    CompanionToPlayerPct = 107,
    UntaughtVariantExtra = 108,
    DisableFullSet = 109,
    ProtectCounter = 110,
    DamageStaggerPct = 111,
    TriggerCanCrit = 112,
    ShieldDecayRate = 113,
    // Last variant index matches MK_COUNT = 114.
}

/// Readable expression key identifiers (56 variants matching `fc::ReadKeyId`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum ReadKeyId {
    #[default]
    Time = 0,
    Tag = 1,
    Event = 2,
    Cycle = 3,
    HpShare = 4,
    HpMissingShare = 5,
    QiShare = 6,
    QiMissingShare = 7,
    Buff = 8,
    Debuff = 9,
    Status = 10,
    Counter = 11,
    LostLast = 12,
    Composed = 13,
    ComposedTime = 14,
    Pressing = 15,
    FoePressed = 16,
    SinceAct = 17,
    FieldUp = 18,
    Broken = 19,
    Wounded = 20,
    CounterHours = 21,
    CounterThisHour = 22,
    DistinctStatuses = 23,
    Fired = 24,
    Curses = 25,
    Cleansable = 26,
    TechLayer = 27,
    WardPaid = 28,
    BodyShieldShare = 29,
    WardShare = 30,
    WardPeak = 31,
    WardOfPeak = 32,
    Boss = 33,
    TamMa = 34,
    BuffElements = 35,
    FiredWithin = 36,
    Since = 37,
    Evade = 38,
    SinceHit = 39,
    HpMaxLead = 40,
    State = 41,
    StateAny = 42,
    Step = 43,
    Layer = 44,
    HasTag = 45,
    Life = 46,
    DivineSenseLead = 47,
    WeaponCount = 48,
    SwordCount = 49,
    ActiveArtCount = 50,
    ArtSpeedDeficit = 51,
    OvercapRes = 52,
    QiMaxBonusPct = 53,
    IncompleteSets = 54,
    UntaughtVariant = 55,
}

/// Event payload field identifiers (22 variants matching `fc::EventFieldId`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum EventFieldId {
    #[default]
    None = 0,
    Amount = 1,
    Share = 2,
    Overflow = 3,
    Cost = 4,
    HpPaidShare = 5,
    Crit = 6,
    Stopped = 7,
    Emitted = 8,
    Stacks = 9,
    Qi = 10,
    Rekindled = 11,
    StanceWard = 12,
    TalismanWard = 13,
    Slot = 14,
    InTurn = 15,
    Movement = 16,
    Step = 17,
    Grade = 18,
    Failed = 19,
    Reflected = 20,
    Strip = 21,
}

/// Condition comparison operator.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum CondOp {
    #[default]
    Ge = 0,
    Gt = 1,
    Le = 2,
    Lt = 3,
    Eq = 4,
    Ne = 5,
}

/// Effect action verb identifiers (41 variants matching `fc::VerbId` + `PayHp`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum VerbId {
    Mod = 0,
    GainQi = 1,
    Heal = 2,
    FreeHit = 3,
    Stacks = 4,
    Status = 5,
    Cleanse = 6,
    Refund = 7,
    BurnQi = 8,
    Shield = 9,
    SelfHit = 10,
    Emit = 11,
    Counter = 12,
    #[default]
    Bank = 13,
    Timer = 14,
    State = 15,
    Summon = 16,
    FireArt = 17,
    Consume = 18,
    Strip = 19,
    Refresh = 20,
    Protect = 21,
    StoreDamage = 22,
    ReturnDamage = 23,
    Cull = 24,
    RefuseDown = 25,
    LastAct = 26,
    StopClock = 27,
    LastActWindow = 28,
    BurnPill = 29,
    BurnLife = 30,
    MoveOwnDebuffs = 31,
    Meter = 32,
    WardGrow = 33,
    ReleaseWard = 34,
    Decoy = 35,
    GroundTag = 36,
    SwapLoadout = 37,
    RemoveArt = 38,
    CopyFoeArt = 39,
    PayHp = 40,
}

/// Target selector for [`VerbId::Timer`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum TimerWhich {
    #[default]
    All = 0,
    Others = 1,
    Longest = 2,
    Next = 3,
}

/// Target selector for [`VerbId::FireArt`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FireArtWhich {
    #[default]
    Last = 0,
    Longest = 1,
    LastElem = 2,
    ById = 3,
}

/// Filter/event context kind (`CK_NONE = -1`, `CK_ART..=CK_PHU_BAO`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(i8)]
pub enum CtxKind {
    #[default]
    None = -1,
    Art = 0,
    Basic = 1,
    Companion = 2,
    Trigger = 3,
    Buff = 4,
    Debuff = 5,
    Curse = 6,
    Tick = 7,
    Pulse = 8,
    PhuBao = 9,
}

/// Match scope for [`ReadKeyId::FiredWithin`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FiredWithinWhat {
    #[default]
    All = 0,
    Tag = 1,
    Group = 2,
    Art = 3,
}

/// Field override operation kind inside [`super::ArtOverrideDef`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum OverrideFieldKind {
    #[default]
    C = 0,
    Statuses = 1,
    Buff = 2,
    Debuff = 3,
    Split = 4,
    Convert = 5,
    Bypass = 6,
    Heal = 7,
    QiRestore = 8,
    Cleanse = 9,
    SoulPart = 10,
    Dtype = 11,
    Tags = 12,
}

/// Clock entry kinds shifted by `stop_clock` and restored by `restart_clock`.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum ClockKind {
    #[default]
    Ready = 0,
    CompReady = 1,
    BasicReady = 2,
    SoulReady = 3,
    ArtSoulReady = 4,
    PbReady = 5,
    TalShieldUntil = 6,
    SummonNext = 7,
    SummonUntil = 8,
    BuffUntil = 9,
    DebuffUntil = 10,
    StatusUntil = 11,
    StatusEach = 12,
    StatusBaseUntil = 13,
    StatusDtypeUntil = 14,
    CastWardUntil = 15,
    CastWardReady = 16,
    PbWindupUntil = 17,
    ChannelUntil = 18,
    CounterTime = 19,
}
