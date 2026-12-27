//! Structured numeric breakdown exported to TypeScript via `ts-rs`.
//!
//! Mirrors Godot's `src/core/math/breakdown.gd` (`Breakdown`) for exact step
//! recording, clamping semantics, number formatting, and text rendering.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::gmath;

/// Operation performed by a [`BreakdownStep`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum BreakdownOp {
    /// Replaces the running total (`=`).
    Set,
    /// Adds a flat delta (`+`).
    #[default]
    Add,
    /// Multiplies the running total (`x`).
    Mul,
    /// Clamps the running total to `[lo, hi]` (`clamp`).
    Clamp,
}

impl BreakdownOp {
    /// Returns the short legacy symbol used by `breakdown.gd` (`"="`, `"+"`, `"x"`, `"clamp"`).
    #[must_use]
    pub const fn as_oracle_str(self) -> &'static str {
        match self {
            Self::Set => "=",
            Self::Add => "+",
            Self::Mul => "x",
            Self::Clamp => "clamp",
        }
    }
}

/// Single term inside a [`Breakdown`]. Keys are localization keys, never prose.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BreakdownStep {
    /// Localization key describing the contributor.
    pub label_key: String,
    /// Numeric delta, factor, or post-clamp value contributed by this step.
    pub value: f64,
    /// Optional detail key (for example source item or dao node).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub source_key: Option<String>,
    /// Operation applied by this step.
    #[serde(default)]
    pub op: BreakdownOp,
    /// Running total immediately after applying this step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub after: Option<f64>,
    /// Original percentage passed to [`Breakdown::add_pct`], when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pct: Option<f64>,
    /// Lower clamp bound when `op` is [`BreakdownOp::Clamp`] (`None` = unbounded below).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub lo: Option<f64>,
    /// Upper clamp bound when `op` is [`BreakdownOp::Clamp`] (`None` = unbounded above).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub hi: Option<f64>,
    /// Bound classification (`"floor"`, `"ceil"`, `"range"` or custom tag).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bound_kind: Option<String>,
    /// Which bound actually clamped the value (`"floor"` or `"ceil"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub clamped_side: Option<String>,
}

/// Explanation tree for a derived stat or cost calculation.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct Breakdown {
    /// Localization key for the headline metric.
    pub label_key: String,
    /// Final computed value.
    pub total: f64,
    /// Ordered contributor steps.
    pub steps: Vec<BreakdownStep>,
}

impl Breakdown {
    /// Creates an empty breakdown labeled with `label_key`.
    #[must_use]
    pub fn new(label_key: impl Into<String>) -> Self {
        Self {
            label_key: label_key.into(),
            total: 0.0,
            steps: Vec::new(),
        }
    }

    /// Sets the starting base value (`op = "="`).
    pub fn base(&mut self, step_label: impl Into<String>, value: f64) -> &mut Self {
        let v = gmath::norm_zero(value);
        self.total = v;
        self.steps.push(BreakdownStep {
            label_key: step_label.into(),
            value: v,
            source_key: None,
            op: BreakdownOp::Set,
            after: Some(self.total),
            pct: None,
            lo: None,
            hi: None,
            bound_kind: None,
            clamped_side: None,
        });
        self
    }

    /// Adds a flat amount (`op = "+"`).
    pub fn add(&mut self, step_label: impl Into<String>, value: f64) -> &mut Self {
        let v = gmath::norm_zero(value);
        self.total = gmath::norm_zero(self.total + v);
        self.steps.push(BreakdownStep {
            label_key: step_label.into(),
            value: v,
            source_key: None,
            op: BreakdownOp::Add,
            after: Some(self.total),
            pct: None,
            lo: None,
            hi: None,
            bound_kind: None,
            clamped_side: None,
        });
        self
    }

    /// Multiplies by a factor (`op = "x"`).
    pub fn mul(&mut self, step_label: impl Into<String>, factor: f64) -> &mut Self {
        let f = gmath::norm_zero(factor);
        self.total = gmath::norm_zero(self.total * f);
        self.steps.push(BreakdownStep {
            label_key: step_label.into(),
            value: f,
            source_key: None,
            op: BreakdownOp::Mul,
            after: Some(self.total),
            pct: None,
            lo: None,
            hi: None,
            bound_kind: None,
            clamped_side: None,
        });
        self
    }

    /// Multiplies by `(1 + pct / 100.0)`; skipped when `is_zero_approx(pct)`.
    pub fn add_pct(&mut self, step_label: impl Into<String>, pct: f64) -> &mut Self {
        if gmath::is_zero_approx(pct) {
            return self;
        }
        let p = gmath::norm_zero(pct);
        let factor = gmath::norm_zero(1.0 + p / 100.0);
        self.total = gmath::norm_zero(self.total * factor);
        self.steps.push(BreakdownStep {
            label_key: step_label.into(),
            value: factor,
            source_key: None,
            op: BreakdownOp::Mul,
            after: Some(self.total),
            pct: Some(p),
            lo: None,
            hi: None,
            bound_kind: None,
            clamped_side: None,
        });
        self
    }

    /// Clamps the running total to `[lo, hi]`, recording a step only when
    /// the clamp shifts the value by more than `1e-6`.
    pub fn clamp_to(
        &mut self,
        lo: f64,
        hi: f64,
        step_label: impl Into<String>,
        bound_kind: &str,
    ) -> &mut Self {
        let before = self.total;
        if before.is_nan() || !(lo < f64::INFINITY && hi > f64::NEG_INFINITY && lo <= hi) {
            return self;
        }
        let clamped = gmath::norm_zero(gmath::clamp_f64(before, lo, hi));
        self.total = clamped;
        if before != clamped && (clamped - before).abs() > 1e-6 {
            let resolved_kind = if bound_kind.is_empty() {
                if hi == f64::INFINITY && lo > f64::NEG_INFINITY {
                    "floor"
                } else if lo == f64::NEG_INFINITY && hi < f64::INFINITY {
                    "ceil"
                } else {
                    "range"
                }
            } else {
                bound_kind
            };
            let side = if before < lo { "floor" } else { "ceil" };
            self.steps.push(BreakdownStep {
                label_key: step_label.into(),
                value: self.total,
                source_key: None,
                op: BreakdownOp::Clamp,
                after: Some(self.total),
                pct: None,
                lo: finite_bound(lo),
                hi: finite_bound(hi),
                bound_kind: Some(resolved_kind.to_owned()),
                clamped_side: Some(side.to_owned()),
            });
        }
        self
    }

    /// Applies a lower bound only (`[lo, +inf)`).
    pub fn floor_to(&mut self, lo: f64, step_label: impl Into<String>) -> &mut Self {
        self.clamp_to(lo, f64::INFINITY, step_label, "")
    }

    /// Applies an upper bound only (`(-inf, hi]`).
    pub fn ceil_to(&mut self, hi: f64, step_label: impl Into<String>) -> &mut Self {
        self.clamp_to(f64::NEG_INFINITY, hi, step_label, "")
    }

    /// Adds a slice of flat modifiers in canonical sorted order so the resulting
    /// total and step list are invariant under any input permutation.
    pub fn add_modifiers_sorted(&mut self, modifiers: &[(&str, f64)]) -> &mut Self {
        let mut sorted: Vec<(&str, f64)> = modifiers.to_vec();
        sorted.sort_by(|a, b| a.0.cmp(b.0).then_with(|| a.1.total_cmp(&b.1)));
        for (label, value) in sorted {
            self.add(label, value);
        }
        self
    }

    /// Evaluates the logarithmic diminishing-return curve `k * ln(1 + raw / k)`.
    ///
    /// Matches `StatSheet.tree_breakthrough` and `StatSheet` `bonus_curves`.
    #[must_use]
    pub fn bonus_curve(raw: f64, k: f64) -> f64 {
        if raw <= 0.0 || k <= 0.0 {
            raw
        } else {
            k * gmath::ln(1.0 + raw / k)
        }
    }

    /// Returns a wire-safe copy with all non-finite `f64` values sanitized so JSON
    /// serialization never emits `null` for numeric `Breakdown.ts` / `BreakdownStep.ts` fields.
    ///
    /// Preserves internal NaN oracle semantics on the original [`Breakdown`].
    #[must_use]
    pub fn sanitized_for_wire(&self) -> Self {
        let finite_or_zero = |v: f64| {
            if v.is_finite() {
                gmath::norm_zero(v)
            } else {
                0.0
            }
        };
        let finite_opt = |opt: Option<f64>| opt.filter(|v| v.is_finite()).map(gmath::norm_zero);
        Self {
            label_key: self.label_key.clone(),
            total: finite_or_zero(self.total),
            steps: self
                .steps
                .iter()
                .map(|step| BreakdownStep {
                    label_key: step.label_key.clone(),
                    value: finite_or_zero(step.value),
                    source_key: step.source_key.clone(),
                    op: step.op,
                    after: finite_opt(step.after),
                    pct: finite_opt(step.pct),
                    lo: finite_opt(step.lo),
                    hi: finite_opt(step.hi),
                    bound_kind: step.bound_kind.clone(),
                    clamped_side: step.clamped_side.clone(),
                })
                .collect(),
        }
    }

    /// Formats a number matching Godot's `Breakdown.fmt(v, pct)`.
    #[must_use]
    pub fn fmt(value: f64, pct: bool) -> String {
        if value.is_nan() {
            return "nan".to_owned();
        }
        if value.is_infinite() {
            return if value > 0.0 {
                "inf".to_owned()
            } else {
                "-inf".to_owned()
            };
        }
        let nv = gmath::norm_zero(value);
        if pct {
            if nv == 0.0 {
                return "+0.0%".to_owned();
            }
            if nv.abs() < 0.05 {
                return format!("{nv:+.2}%");
            }
            return format!("{nv:+.1}%");
        }
        if nv.abs() >= 1000.0 {
            return format!("{nv:.0}");
        }
        let rounded = gmath::roundf(nv);
        if (nv - rounded).abs() <= 1e-6 {
            let ri = rounded as i64;
            return if ri == 0 {
                "0".to_owned()
            } else {
                ri.to_string()
            };
        }
        let formatted = format!("{nv:.2}");
        if formatted == "-0.00" {
            "0.00".to_owned()
        } else {
            formatted
        }
    }

    /// Renders plain-text explanation lines matching Godot's `Breakdown.lines()`.
    #[must_use]
    pub fn lines(&self) -> Vec<String> {
        let mut out = Vec::with_capacity(self.steps.len() + 1);
        if !self.label_key.is_empty() {
            out.push(format!(
                "{} = {}",
                self.label_key,
                Self::fmt(self.total, false)
            ));
        }
        for step in &self.steps {
            let after = step.after.unwrap_or(self.total);
            match step.op {
                BreakdownOp::Set => {
                    out.push(format!(
                        "    {:<34} = {}",
                        step.label_key,
                        Self::fmt(step.value, false)
                    ));
                }
                BreakdownOp::Add => {
                    let sv = step.value;
                    let mag = Self::fmt(sv.abs(), false);
                    let sign_prefix = if sv.is_nan() {
                        ""
                    } else if sv >= 0.0 || mag == "0" || mag == "0.00" {
                        "+"
                    } else {
                        "-"
                    };
                    out.push(format!(
                        "    {:<34} {sign_prefix}{mag}  -> {}",
                        step.label_key,
                        Self::fmt(after, false)
                    ));
                }
                BreakdownOp::Mul => {
                    let xlabel = match step.pct {
                        Some(p) => format!("{} ({})", step.label_key, Self::fmt(p, true)),
                        None => step.label_key.clone(),
                    };
                    out.push(format!(
                        "    {:<34} x{}  -> {}",
                        xlabel,
                        Self::fmt(step.value, false),
                        Self::fmt(after, false)
                    ));
                }
                BreakdownOp::Clamp => {
                    let clabel = match (step.lo, step.hi) {
                        (None, None) => step.label_key.clone(),
                        (lo, hi) => format!(
                            "{} [{}..{}]",
                            step.label_key,
                            Self::fmt(lo.unwrap_or(f64::NEG_INFINITY), false),
                            Self::fmt(hi.unwrap_or(f64::INFINITY), false)
                        ),
                    };
                    out.push(format!("    {:<34} -> {}", clabel, Self::fmt(after, false)));
                }
            }
        }
        out
    }
}

/// Clamp bound as stored on a step: JSON has no infinity, so an open side is `None`.
fn finite_bound(bound: f64) -> Option<f64> {
    bound.is_finite().then(|| gmath::norm_zero(bound))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_sided_clamps_store_open_sides_as_none() {
        let mut b = Breakdown::new("speed");
        b.base("base", -5.0)
            .floor_to(0.0, "floor_only")
            .add("haste", 99.0)
            .ceil_to(50.0, "ceil_only");
        assert_eq!((b.steps[1].lo, b.steps[1].hi), (Some(0.0), None));
        assert_eq!((b.steps[3].lo, b.steps[3].hi), (None, Some(50.0)));
        assert!(b.lines()[2].contains("floor_only [0..inf]"));
        assert!(b.lines()[4].contains("ceil_only [-inf..50]"));
    }

    #[test]
    fn breakdown_order_independent_modifier_sum() {
        let mut a = Breakdown::new("attack");
        a.base("base", 10.0).add_modifiers_sorted(&[
            ("sword", 25.0),
            ("ring", -10.0),
            ("aura", 3.5),
        ]);
        let mut b = Breakdown::new("attack");
        b.base("base", 10.0).add_modifiers_sorted(&[
            ("aura", 3.5),
            ("ring", -10.0),
            ("sword", 25.0),
        ]);
        assert_eq!(a.total.to_bits(), b.total.to_bits());
        assert_eq!(a.lines(), b.lines());
    }

    #[test]
    fn add_modifiers_sorted_orders_duplicate_labels_numerically() {
        let mut bd = Breakdown::new("dup");
        bd.add_modifiers_sorted(&[
            ("same", 10.0),
            ("same", -1.0),
            ("same", 1.0),
            ("same", -10.0),
        ]);
        let values: Vec<f64> = bd.steps.iter().map(|s| s.value).collect();
        assert_eq!(values, vec![-10.0, -1.0, 1.0, 10.0]);
    }

    #[test]
    fn sanitized_for_wire_coerces_non_finite_values_while_preserving_original() {
        let mut bd = Breakdown::new("wire_test");
        bd.base("nan_base", f64::NAN)
            .add("inf_add", f64::INFINITY)
            .add_pct("neg_inf_pct", f64::NEG_INFINITY);
        bd.steps[0].lo = Some(f64::NEG_INFINITY);
        bd.steps[0].hi = Some(f64::INFINITY);
        assert!(bd.total.is_nan());

        let clean = bd.sanitized_for_wire();
        assert_eq!(clean.total, 0.0);
        assert!(clean.total.is_sign_positive());
        assert_eq!(clean.steps.len(), 3);
        for step in &clean.steps {
            assert!(step.value.is_finite());
            assert!(step.after.is_none_or(f64::is_finite));
            assert!(step.pct.is_none_or(f64::is_finite));
            assert!(step.lo.is_none_or(f64::is_finite));
            assert!(step.hi.is_none_or(f64::is_finite));
        }
        assert!(clean.steps[0].after.is_none());
        assert!(clean.steps[0].lo.is_none() && clean.steps[0].hi.is_none());
        assert!(clean.steps[2].pct.is_none());
        // Original retains exact NaN oracle semantics.
        assert!(bd.total.is_nan());
    }

    #[test]
    fn breakdown_step_deserializes_with_omitted_source_key() {
        use serde::Deserialize;
        use serde::de::value::{Error as DeError, MapDeserializer};

        enum Val {
            Str(&'static str),
            F64(f64),
        }
        impl<'de> serde::de::IntoDeserializer<'de, DeError> for Val {
            type Deserializer = Self;
            fn into_deserializer(self) -> Self {
                self
            }
        }
        impl<'de> serde::Deserializer<'de> for Val {
            type Error = DeError;
            fn deserialize_any<V: serde::de::Visitor<'de>>(
                self,
                visitor: V,
            ) -> Result<V::Value, DeError> {
                match self {
                    Self::Str(s) => visitor.visit_str(s),
                    Self::F64(n) => visitor.visit_f64(n),
                }
            }
            serde::forward_to_deserialize_any! {
                bool i8 i16 i32 i64 u8 u16 u32 u64 f32 f64 char str string bytes byte_buf
                option unit unit_struct newtype_struct seq tuple tuple_struct map struct
                enum identifier ignored_any
            }
        }

        let de = MapDeserializer::<_, DeError>::new(
            [("label_key", Val::Str("base")), ("value", Val::F64(12.5))].into_iter(),
        );
        let step = BreakdownStep::deserialize(de).expect("deserialize without source_key");
        assert_eq!(step.label_key, "base");
        assert_eq!(step.value, 12.5);
        assert_eq!(step.source_key, None);
        assert_eq!(step.op, BreakdownOp::Add);
    }
}
