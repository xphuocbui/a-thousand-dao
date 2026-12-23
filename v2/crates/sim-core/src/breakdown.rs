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
    pub source_key: Option<String>,
    /// Operation applied by this step.
    #[serde(default)]
    pub op: BreakdownOp,
    /// Running total immediately after applying this step.
    #[serde(default)]
    pub after: Option<f64>,
    /// Original percentage passed to [`Breakdown::add_pct`], when applicable.
    #[serde(default)]
    pub pct: Option<f64>,
    /// Lower clamp bound when `op` is [`BreakdownOp::Clamp`].
    #[serde(default)]
    pub lo: Option<f64>,
    /// Upper clamp bound when `op` is [`BreakdownOp::Clamp`].
    #[serde(default)]
    pub hi: Option<f64>,
    /// Bound classification (`"floor"`, `"ceil"`, `"range"` or custom tag).
    #[serde(default)]
    pub bound_kind: Option<String>,
    /// Which bound actually clamped the value (`"floor"` or `"ceil"`).
    #[serde(default)]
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
                lo: Some(gmath::norm_zero(lo)),
                hi: Some(gmath::norm_zero(hi)),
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
        sorted.sort_by(|a, b| a.0.cmp(b.0).then_with(|| a.1.to_bits().cmp(&b.1.to_bits())));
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
                        (Some(lo), Some(hi)) => format!(
                            "{} [{}..{}]",
                            step.label_key,
                            Self::fmt(lo, false),
                            Self::fmt(hi, false)
                        ),
                        _ => step.label_key.clone(),
                    };
                    out.push(format!("    {:<34} -> {}", clabel, Self::fmt(after, false)));
                }
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
}
